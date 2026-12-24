defmodule Logex.Runner.Files do
  @moduledoc false

  # Decision 515 (d), RV-25: the store's and the forces file's paths as a start takes them.
  # Internal: `Logex.Runner.Options` calls it in the caller, `Logex.Runner.Start` and
  # `Logex.Runner.Forces` in the runner too.
  # Each path is expanded once, its links looked at, two files of one runner kept apart,
  # and a file another runner of this VM holds refused (`Logex.Runner.Paths` holds the
  # table), each file call within the write limit.

  alias Logex.Runner.{Forces, Paths, Writer}

  # Decision 356: the files a runner holds, each `{path, role, option, given}`, its store
  # and its forces file and then the `.tmp` beside each, so that a file another runner
  # holds is named before a `.tmp` that meets one; and since decision 360 (RV-5) the
  # `.tmp` the copies a start keeps of its store are written through, and since decision
  # 418 (RV-13) every copy's name, `<store>.dropped.<n>`, which `Logex.Runner.Paths`
  # checks against every other runner's files where no row could claim them, in place of
  # the one `<store>.dropped` decision 360 had.
  def held_files(store, store_at, forces, forces_at) do
    files = held_file(store, store_at, :retain) ++ held_file(forces, forces_at, :forces)

    files ++
      for({at, role, option, given} <- files, do: {at <> ".tmp", {:tmp, role}, option, given}) ++
      held_copy(store, store_at)
  end

  defp held_copy(nil, nil), do: []
  defp held_copy(given, at), do: [{at <> ".dropped.tmp", {:tmp, :dropped}, :retain, given}]

  # The runner's own file a holder's refusal names: one of its rows, or, where another
  # runner holds one of its store's copies' names (decision 418), that copy, as the host
  # spelled the store.
  def named_entry(named, path), do: named_or_copy(List.keyfind(named, path, 0), named, path)

  defp named_or_copy(nil, named, path) do
    {store, :retain, :retain, given} = List.keyfind(named, :retain, 1)
    true = is_integer(Paths.copy_of(path, store))

    {path,
     {:copy, given <> binary_part(path, byte_size(store), byte_size(path) - byte_size(store))},
     :retain, given}
  end

  defp named_or_copy(entry, _named, _path), do: entry

  defp held_file(nil, nil, _role), do: []
  defp held_file(given, at, role), do: [{at, role, role, given}]

  # Decision 356, checked in the caller before either file is read, so that a file another
  # runner holds is told as that, never as what it holds; where the name the runner is
  # started under is taken already, the start is `{:already_started, pid}`, OTP's, which
  # GenServer.start_link/3 gives before the runner's init/1 claims anything, and nothing is
  # checked here. The claim in init/1 decides, two starts at once among it.
  # Decision 475, a runner killed (RV-18's review, finding 1): a file whose claim stands
  # under a pid no longer alive, a runner killed, whose terminate/2 never ran, or a holder
  # killed, is left: a write of it that process began, killed with it, may still have its
  # rename or delete in the VM's file server's queue, which lands once the disk answers,
  # so the start takes it only once the file server has answered a look the start makes
  # now, in a process of its own within the write limit, every call before it answered,
  # the file then as the dead process's writes left it; one the server has not answered
  # by then refuses the start, the file named as left, as a holder's is named held, so
  # that no runner starts on a file a late write then changes under it. On a healthy disk
  # the look answers at once, and the next start takes the file, as before.
  def unheld!(true, _held, _named, _ms), do: :ok
  def unheld!(false, :ok, _named, _ms), do: :ok

  def unheld!(false, {:held, path, holder, role}, named, _ms),
    do: raise(ArgumentError, held_told(named_entry(named, path), holder, role))

  def unheld!(false, {:left, path, gone, role}, named, ms),
    do:
      left!(
        Forces.timed_out(Writer.read(fn -> :file.read_link_info(path) end, ms), ms),
        named_entry(named, path),
        gone,
        role
      )

  defp left!({:error, {:timeout, ms}}, entry, gone, role),
    do: raise(ArgumentError, left_told(entry, gone, role, ms))

  defp left!(_answered, _entry, _gone, _role), do: :ok

  # A file another runner of this VM holds, told by what it is to each: the option that
  # names it here, as the host spelled it, and the holder's file it meets.
  def held_told({_at, ours, option, given}, holder, theirs),
    do:
      "the runner's #{option}: #{Logex.Lexer.inspected(given)} #{meets(ours, given)}" <>
        "#{theirs(theirs, holder)}: two runners on one file write each over the other's"

  defp meets({:copy, copy}, _given), do: "is copied to #{Logex.Lexer.inspected(copy)}, "

  defp meets({:tmp, :dropped}, given),
    do: "is copied through #{Logex.Lexer.inspected(given <> ".dropped.tmp")}, "

  defp meets({:tmp, _role}, given),
    do: "is written through #{Logex.Lexer.inspected(given <> ".tmp")}, "

  defp meets(_role, _given), do: "names "

  defp theirs(role, holder), do: theirs(Paths.ended_runner(holder), role, holder)

  defp theirs(nil, {:tmp, role}, holder),
    do:
      "the `.tmp` another runner of this VM, #{Logex.Lexer.inspected(holder)}, writes its " <>
        "#{file_of(role)} through, which it holds until it stops"

  defp theirs(nil, role, holder),
    do:
      "the #{file_of(role)} of another runner of this VM, #{Logex.Lexer.inspected(holder)}, which holds " <>
        "it until it stops"

  # Decision 475 (RV-18): a file a runner that has ended still holds, a write of it cut at
  # its write limit not yet known to have ended, held for it by a process of logex's own.
  defp theirs(runner, {:tmp, role}, holder),
    do:
      "the `.tmp` a runner of this VM that has stopped, #{Logex.Lexer.inspected(runner)}, writes its " <>
        "#{file_of(role)} through, #{ended_hold(holder)}"

  defp theirs(runner, role, holder),
    do:
      "the #{file_of(role)} of a runner of this VM that has stopped, #{Logex.Lexer.inspected(runner)}, " <>
        ended_hold(holder)

  defp ended_hold(holder),
    do:
      "held by #{Logex.Lexer.inspected(holder)} until a write of it that runner cut at its write limit " <>
        "has ended, which may yet land"

  # RV-18's review, finding 1: a file left by a process killed with a write of it out,
  # which the VM's file server has not answered a look behind within the write limit.
  defp left_told({_at, ours, option, given}, gone, role, ms),
    do:
      "the runner's #{option}: #{Logex.Lexer.inspected(given)} #{meets(ours, given)}" <>
        "#{left_by(role, gone)}, a process of this VM that ended without giving it up: a " <>
        "write of it may still wait in the VM's file server, which has not answered a look " <>
        "behind it within " <> limit_told(ms) <> ", and may yet land"

  defp left_by({:tmp, role}, gone),
    do: "the `.tmp` #{Logex.Lexer.inspected(gone)} wrote its #{file_of(role)} through"

  defp left_by(role, gone), do: "the #{file_of(role)} of #{Logex.Lexer.inspected(gone)}"

  # RV-5 (b3-store-image-5): a store or forces file that is a symbolic link is the host's
  # mistake at start, told before either file is read: every write of either is a new file
  # renamed over it (`Logex.Retain.written/2`), which would put a file in the link's place
  # and leave the file it names as it was, so the next start from the place the link
  # pointed meets an old store. Looked at raw, off the VM's file server, as the files are
  # read (decision 413: refused, where the review found the link replaced at the first
  # write; one put there after the start is replaced so, as the documents say). A link at
  # either's `.tmp` or at the store's copy is logex's own name, and replaced. Since RV-5's
  # review the look is made as each file's read is, in a process of its own limited to
  # the write limit of real time (`Writer.read/2`, decision 400), where it was made
  # in the caller with no limit, so that a stalled disk refuses the start as a file that
  # cannot be read before either is read, as the reads do, and neither file is looked at
  # or read in the caller. (A relative path's expansion, once, at the start, reads the
  # directory the start is made in through the VM's file server, in the caller, RV-4's
  # c2-runner-persist-9; RV-5's review left it, PLAN.md.)
  def unlinked!(nil, nil, _option, _ms), do: :ok

  def unlinked!(given, at, option, ms),
    do:
      link!(
        Forces.timed_out(Writer.read(fn -> :file.read_link_info(at, [:raw]) end, ms), ms),
        given,
        option
      )

  def link!({:error, {:timeout, ms}}, given, option),
    do:
      raise(
        ArgumentError,
        "#{Logex.Refusal.path(given)}: the #{file_of(option)} cannot be read: the disk did " <>
          "not answer within " <> limit_told(ms)
      )

  def link!({:ok, info}, given, option) when elem(info, 2) == :symlink,
    do:
      raise(
        ArgumentError,
        "the runner's #{option}: #{Logex.Lexer.inspected(given)} is a symbolic link: the #{file_of(option)} " <>
          "is written whole beside it and renamed over it, which would put a file in the " <>
          "link's place and leave the file it names as it was: name that file itself"
      )

  def link!(_info, _given, _option), do: :ok

  defp file_of(:retain), do: "store"
  defp file_of(:forces), do: "forces file"
  defp file_of(:dropped), do: "store's copy, `.dropped.<n>`,"

  # The store and the forces file are two files however each is named, `./plant.retain`
  # and `plant.retain` one file, and neither is the `.tmp` the other is written through
  # (decisions 127 and 275), which each write would replace with its own text.
  # Decision 400 (RV-11): a path expanded against the working directory, which a relative
  # one is read against through the VM's file server, so that its expansion is made in a
  # process of its own within the write limit, as every file call of the start is (RV-5's
  # review left it in the caller). An expansion the disk does not answer in time, or a
  # working directory that cannot be read, is no read of the file, which decision 390
  # carries on past for the forces file: it leaves the start with no file to read, hold
  # as its own (decision 356), tell from the other (decision 325) or write, a file that
  # cannot be located, and refuses the start, the host's mistake, for either file
  # (decision 446). An absolute path is expanded by its words alone,
  # reading no file, and in the caller.
  def expanded!(nil, _option, _ms), do: nil
  def expanded!(path, option, ms), do: expanding!(Path.type(path), path, option, ms)

  defp expanding!(:absolute, path, _option, _ms), do: Path.expand(path)

  defp expanding!(_relative, path, option, ms),
    do: expanded_told!(Writer.read(fn -> Path.expand(path) end, ms), path, option, ms)

  defp expanded_told!(at, _path, _option, _ms) when is_binary(at), do: at

  defp expanded_told!({:error, :timeout}, path, option, ms),
    do:
      raise(
        ArgumentError,
        "#{Logex.Refusal.path(path)}: the #{file_of(option)} cannot be located: the " <>
          "working directory a relative path is read against did not answer within " <>
          limit_told(ms)
      )

  defp expanded_told!({:error, _down}, path, option, _ms),
    do:
      raise(
        ArgumentError,
        "#{Logex.Refusal.path(path)}: the #{file_of(option)} cannot be located: the " <>
          "working directory a relative path is read against cannot be read"
      )

  # Decision 400: a limit as a refusal names it, the option's and its time.
  def limit_told(ms), do: "the write limit, #{ms} ms (write_limit:)"

  def met(nil, _path), do: :apart

  def met(forces, path),
    do: copied_over(meeting(forces, path, forces <> ".tmp", path <> ".tmp"), forces, path)

  defp meeting(same, same, _forces_tmp, _path_tmp), do: {:one, same}
  defp meeting(_forces, path, path, _path_tmp), do: :store_through
  defp meeting(forces, _path, _forces_tmp, forces), do: :forces_through
  defp meeting(_forces, _path, _forces_tmp, _path_tmp), do: :apart

  # Decision 360 (RV-5): nor is the forces file the store's copy or the `.tmp` the copy is
  # written through, which a start that copies would write over with the store's text,
  # decision 325's rule for the copy; since decision 418 (RV-13) any of the store's
  # numbered copies, `<store>.dropped.<n>`, a copy's name, the store's name read whole
  # (`Logex.Runner.Paths.copy_of/2`), and `<store>.dropped`, which is no copy's name but
  # is written through the copies' `.tmp`, `<store>.dropped.tmp`; and since decision 417 a
  # cold start over a store a fresh start would refuse copies it too.
  defp copied_over(:apart, forces, path),
    do:
      copy_met(
        forces == path <> ".dropped.tmp" or is_integer(Paths.copy_of(forces, path)),
        forces == path <> ".dropped"
      )

  defp copied_over(met, _forces, _path), do: met

  defp copy_met(true, _through), do: :forces_copied
  defp copy_met(false, true), do: :forces_through_copies
  defp copy_met(false, false), do: :apart

  def apart!(:apart, _path, _forces), do: :ok

  def apart!({:one, expanded}, path, forces),
    do:
      raise(
        ArgumentError,
        "the runner's retain: #{Logex.Lexer.inspected(path)} and forces: #{Logex.Lexer.inspected(forces)} name one " <>
          "file, #{Logex.Lexer.inspected(expanded)}: the store and the forces file are two files"
      )

  def apart!(:store_through, path, forces),
    do:
      raise(
        ArgumentError,
        "the runner's retain: #{Logex.Lexer.inspected(path)} is the file its forces: #{Logex.Lexer.inspected(forces)} " <>
          "is written through, each written whole to the `.tmp` beside it and renamed over " <>
          "it: the store and the forces file are two files, neither the other's `.tmp`"
      )

  def apart!(:forces_copied, path, forces),
    do:
      raise(
        ArgumentError,
        "the runner's forces: #{Logex.Lexer.inspected(forces)} is a copy its retain: #{Logex.Lexer.inspected(path)} " <>
          "is copied to, `.dropped.<n>`, by a start that drops from it or a cold start " <>
          "over it where a fresh start would refuse it, or the `.tmp` the copies are " <>
          "written through: the store's copies and the forces file are apart"
      )

  def apart!(:forces_through_copies, path, forces),
    do:
      raise(
        ArgumentError,
        "the runner's forces: #{Logex.Lexer.inspected(forces)} is written through " <>
          "#{Logex.Lexer.inspected(forces <> ".tmp")}, the `.tmp` its retain: #{Logex.Lexer.inspected(path)} is copied " <>
          "through by a start that drops from it or a cold start over it where a fresh " <>
          "start would refuse it: the store's copies and the forces file are apart"
      )

  def apart!(:forces_through, path, forces),
    do:
      raise(
        ArgumentError,
        "the runner's forces: #{Logex.Lexer.inspected(forces)} is the file its retain: #{Logex.Lexer.inspected(path)} " <>
          "is written through, each written whole to the `.tmp` beside it and renamed over " <>
          "it: the store and the forces file are two files, neither the other's `.tmp`"
      )
end
