defmodule Logex.Runner.Start do
  @moduledoc false

  # Decision 515 (d), RV-25: a fresh start. Internal.
  # Two halves: the store read, judged and matched in the caller, before any process is
  # started (`store_read!/6`, for `Logex.Runner.Options`); and, in the runner's `init/1`,
  # its files claimed, the copy and the first write of its store made, its devices opened
  # and its state built (`held/2`, `running/2`), a start refused giving its files up.

  alias Logex.{Configuration, Declarations, Runtime}
  alias Logex.IO.Point
  alias Logex.Runner.{Devices, Files, Forces, Paths, Schedule, Stop, Store, Times, Writer}

  # A fresh start with `start: :cold`, or with no store file, writes the store before
  # any device is opened; a write that fails starts nothing, `{:error, {:retain,
  # reason}}`, the store as it was (decisions 271 and 291). The write is the runner's
  # own, in its init/1, once its name is registered and its files claimed, so that a
  # start refused writes nothing over a running runner's store; its text is made in the
  # write's own process within the write limit (text_of/2, decision 455).
  defp first_write(%{retain: %{at: path}, at: %DateTime{} = at, runtime: runtime} = start),
    do:
      Writer.written(
        path,
        fn -> Logex.Retain.encode(Runtime.retained(runtime), at, start.retain.by) end,
        start.write_limit
      )

  defp first_write(_start), do: :ok

  defp first_written(%{at: %DateTime{} = at, retain: retain} = start),
    do: %{start | retain: %{retain | written_at: at}}

  defp first_written(start), do: start

  # A fresh start that dropped anything from its store (decision 277's matching,
  # `status/1`'s `dropped`) copies the store, as it read it, before its first write over
  # it, here in its init/1, before any device is opened, so that a mistaken deploy's
  # drops can be taken back from the copy (decision 360). Each copy is a name of its
  # own, `<store>.dropped.<n>`, n one past the highest that stands, and none is replaced
  # (`Writer.copy/3`, decision 418); it stays until the host deletes it. The copy is a
  # write as every other, through `<store>.dropped.tmp`, limited to the write limit.
  # `status/1`'s `retain` names the copy the start made, `copy`, its path as the host
  # spelled the store, `plant.retain.dropped.2`, or nil where the start dropped nothing
  # (decision 412) or its write failed, the failure then `failed` as any failed write's.
  # A copy that fails is owed (decision 416), its text kept under `retain`'s `owed`, the
  # start going on, and every write over the store makes the copy first, numbered as it
  # is made, and writes the store only once it is made (`Writer.stored/4`, noted/3).
  defp dropped_copy(%{copy: text, retain: retain} = start) when is_binary(text) do
    copied = Writer.copied(retain.at, text, start.write_limit)
    %{start | copy: nil, retain: copy_made(copied, text, retain)}
  end

  defp dropped_copy(start), do: start

  defp copy_made({:ok, n}, _text, retain), do: Map.put(retain, :copy, Paths.copy(retain.path, n))

  # A copy past its limit may yet land, so it is owed as one that failed is and named
  # `unknown`, by the number it took, neither failed nor made, until a later write makes
  # it (decision 391); one killed before it took a number, which can land nowhere, is a
  # copy that failed, `:timeout` (decision 452).
  defp copy_made({:unknown, n}, text, retain),
    do: Store.unknown(Map.merge(retain, %{copy: nil, owed: text}), Paths.copy(retain.path, n))

  defp copy_made({:error, reason}, text, retain),
    do: Map.merge(retain, %{copy: nil, failed: reason, owed: text})

  # Decision 348's renewal: the one shared write by which the runner renews every
  # device's deadline while it writes a round's devices, the deadline and the time it
  # renewed at, made once at the start, kept by every restart and every edit, and never
  # written but by renew/2; a device takes a renewal only where it was made after the
  # refresh it last heard (`Logex.Runner.Device`), so one from before a trip or a
  # restart is never taken after it. Its time starts at the least an `:atomics` holds,
  # before every time on any clock.
  @never -9_223_372_036_854_775_808

  def beat do
    beat = :atomics.new(2, signed: true)
    :atomics.put(beat, 2, @never)
    beat
  end

  # Decision 356: the runner's files claimed, all or none, once its name is registered, a
  # file another runner of this VM holds refused before anything is written; then the
  # fresh start's write, M11's, and the devices opened. A start that ends here, refused or
  # unable to write or to open a device, gives its files up at once, so that a start made
  # right after it finds them free.
  def held({:held, path, holder, role}, start),
    do: {:error, {:held, Files.held_told(Files.named_entry(start.named, path), holder, role)}}

  def held(:ok, start), do: given_up(cold_begun(cold_copy(start)), start)

  defp cold_begun({:ok, start}), do: first_begun(first_write(start), dropped_copy(start))
  defp cold_begun({:cut, reason}), do: {:cut, {:error, {:retain, reason}}}
  defp cold_begun({:error, reason}), do: {:error, {:retain, reason}}

  defp first_begun(:ok, start),
    do: opened_or_cut(Devices.opening(start.devices, [], [], first_written(start)), start)

  defp first_begun({:error, :timeout}, _start), do: {:cut, {:error, {:retain, :timeout}}}
  defp first_begun({:error, reason}, _start), do: {:error, {:retain, reason}}

  # Decision 475 (RV-18): a start that ends with a write of its store cut at its limit, its
  # first write, its cold copy or its dropped copy (decision 391's `unknown`), and so
  # starts nothing, holds the store until that write has ended (given_up/2).
  defp opened_or_cut({:ok, _state} = opened, _start), do: opened
  defp opened_or_cut(failed, %{retain: %{unknown: at}}) when is_binary(at), do: {:cut, failed}
  defp opened_or_cut(failed, _start), do: failed

  # A cold start, `start: :cold`, over a store that stands and that a fresh start would
  # refuse, by any of the store's refusals or the image's (`Logex.Retain.decode!/2`,
  # `Logex.Runtime.start/2`), copies it first, under decision 418's next number, here in
  # its init/1 once its files are claimed, and writes the store only once the copy is
  # made, so that the readable part of a store a cut left is never lost (decision 417).
  # A copy that cannot be made, one past its limit and a store that stands but cannot be
  # read among them, starts nothing, as a cold start whose first write fails: `{:error,
  # {:retain, reason}}`, the store as it was and no device opened (decisions 291 and
  # 453). `status/1`'s `copy` names the copy, `dropped` empty. A cold start over a store
  # that reads whole makes no copy.
  defp cold_copy(%{copy: {:cold, text}, retain: retain} = start),
    do: cold_copied(Writer.copied(retain.at, text, start.write_limit), start)

  defp cold_copy(%{copy: {:unread, reason}}), do: {:error, reason}
  # Decision 603 (RV-34): a warm start whose match ran past the write limit starts nothing,
  # its files given up and the store as it was (store_text!/5).
  defp cold_copy(%{copy: {:unmatched, reason}}), do: {:error, reason}
  defp cold_copy(start), do: {:ok, start}

  defp cold_copied({:ok, n}, %{retain: retain} = start),
    do: {:ok, %{start | copy: nil, retain: %{retain | copy: Paths.copy(retain.path, n)}}}

  defp cold_copied({:unknown, _n}, _start), do: {:cut, :timeout}
  defp cold_copied({:error, reason}, _start), do: {:error, reason}

  defp given_up({:ok, _state} = opened, _start), do: opened

  defp given_up({:cut, failed}, start) do
    Stop.ended_files(start.files, [:retain])
    failed
  end

  defp given_up(failed, start) do
    Paths.release(start.files, self())
    failed
  end

  # The runner's state, once its devices are open, without what only the start reads,
  # the copy's text and the files' names as the host spelled them. Each key's reason is
  # its decision's in docs/organisation.md §7. Of the runner's clock: the anchor it
  # counts from and `logical`, the resource's `now`, the sum of the elapsed_ms it has
  # passed (§4.11). Of its devices: each with its points, an input point by its device
  # and address and each device's output points by address; the trigger every event task
  # samples that is an input point, whose change a device makes its own round; the next
  # round's inputs, `pending`; and what each device was last written. Each task's
  # watchdog. And these, each with what sets it; what is not named leaves it as it is:
  #
  # - `write_limit`, the option, for the runner's life (decision 400).
  # - `writing`, the force's write of the forces file that is out, its process, its
  #   timer, its limit's end, its callers, every request joined into it, and the set it
  #   holds, which `status/1`'s `forcing` reads, or nil (decisions 437, 465 and 466):
  #   set by a forcing request and nil once its answer is taken or it is cut at its
  #   limit, the set it holds becoming the runner's as it lands; a restart waits for it
  #   off the runner's path (decision 500), and a stop waits for it to its limit and
  #   answers its callers.
  # - `behind`, each forcing request that came while one was out or waited, its caller
  #   and its change, in the order asked, every one joined into the next write once the
  #   one out is answered and every restart that waited for it answered first (decisions
  #   465 and 500); a stop answers each as a runner that is not running.
  # - `restarting`, the restarts asked while the runner was tripped and a write of the
  #   forces file was out, each `{from, mode}`, in the order asked, [] from the start
  #   (decision 500): each taken out in turn once that write's answer is taken, and
  #   judged as the runner's status then stands (restarts_made/1); a trip that one of
  #   them meets in its first round refuses each still in it (refused_waiting/1), and a
  #   stop answers each as a runner that is not running.
  # - `slot_open`, whether the share's last slot found nothing queued and no request has
  #   taken it since, false from the start (decision 442): set by a slot that finds
  #   nothing queued, cleared by the request that takes it, by a slot that serves its
  #   queue and by an edit's step that begins the count again (recounted/2).
  # - `in_round`, nil but inside a round, and there, from its start to its plan of the
  #   next, the events of the steps it has run and not published, newest first, []
  #   before its first step and once its own events are published, so that a reading of
  #   the clock gone wrong in it trips at once and publishes the round as far as it ran
  #   (in_round/1, decision 441); a trip sets it nil.
  # - `forces_unread`, the forces file the start could not read, or nil (decision 390):
  #   set again by each restart that reads it, nil where it read the file or found none,
  #   and nil once a force's or an unforce's write of the file lands; a restart made
  #   while it stands reads no file, keeping the runner's set (decision 445).
  # - `forces_unknown`, every set a write of the forces file past its limit held, newest
  #   first and each once, [] at a start (decisions 391 and 600): emptied once a later
  #   write of the file lands or fails, a stop's own among them, and by no restart, the
  #   cut write able to land after its read (decision 502).
  # - `forces_cut`, whether the last write of the forces file that ended was cut at its
  #   limit, so that its calls may yet land, false from the start (decision 475):
  #   cleared by a later write of the file that ends by itself, every call before its
  #   own then answered; a stop reads it, the file handed to a holder of logex's own
  #   while it stands (ended_files/2).
  # - `turn`, the time on the runner's clock of its last look, a round's or a refresh's,
  #   that found its wake past its time by more than the idle watchdog, or of the end of
  #   a round's step that ran past it, or nil, none yet (decisions 461 and 486): read
  #   only by the look for a device not heard, which judges none within a poll period of
  #   it but one past decision 484's cap, and by a device's word that it is back, heard
  #   no earlier than it.
  # - `looked`, the time on the runner's clock of its last look for a device not heard,
  #   the trip's among them, of its last round's end, once its writes are made, or of a
  #   restart's release, every device read and heard then (released/2), whichever came
  #   last, the start's time at the start (decision 490): read only by the look, which
  #   names the runner's lateness where it comes more than decision 484's cap after it.
  #
  # Under `retain`, the store's:
  #
  # - `unknown`, set by a write over the store or its copy past its limit and gone once
  #   a later write lands or fails, a start having none (decision 391).
  # - `by`, the program the resource runs as every write of the store names it, made at
  #   the start from the configuration given and at every edit's step the one of the
  #   edit's two the step leaves running, a test's or an assemble's the candidate and an
  #   untest's or a cancel's the original, an accept leaving it (decision 517 (c)), so
  #   that the write after an assembled edit names the edited program and the next fresh
  #   start from files the edit never reached warns.
  # - `edit_by`, the edit's two, `%{original: by, candidate: by}`, made at accept, the
  #   original's the `by` it found and the candidate's made in the caller with accept's
  #   work, kept by a test and an untest and nil after an assemble and a cancel, so that
  #   no step makes a digest in the runner's process.
  # - `warning`, the fresh start's, which nothing changes, as `dropped`; each
  #   subscription is sent it as it takes `:retain` (serve/2's `:subscribe`, decisions
  #   528 and 533).
  def running(devices, start) do
    points = for {name, _pid, points} <- devices, point <- points, do: {name, point}
    inputs = for {name, %Point{direction: :input} = point} <- points, do: {name, point}
    at = Times.now(start)

    singles =
      MapSet.new(
        for %Configuration.Task{single: single} <- start.configuration.tasks,
            single != nil,
            do: single
      )

    Map.merge(Map.drop(start, [:retain_period, :taker, :copy, :named]), %{
      bindings:
        Map.new(start.devices, fn {name, module, opts, _points} -> {name, {module, opts}} end),
      devices: devices,
      pids: Map.new(devices, fn {name, pid, _points} -> {name, pid} end),
      anchor: at,
      logical: 0,
      rounds: 0,
      addresses:
        Map.new(inputs, fn {device, point} ->
          {{device, point.address}, {point.name, point.type}}
        end),
      down: MapSet.new(),
      unzeroed: MapSet.new(),
      heard: Map.new(devices, fn {name, _pid, _points} -> {name, Times.now(start)} end),
      looked: at,
      deadline: nil,
      outputs:
        Map.new(devices, fn {name, _pid, points} ->
          {name,
           for(%Point{direction: :output} = point <- points, do: {point.address, point.name})}
        end),
      triggers: MapSet.new(for {_device, point} <- inputs, point.name in singles, do: point.name),
      pending: %{},
      values:
        Map.new(inputs, fn {_device, point} ->
          {point.name, Runtime.get!(start.runtime, point.name)}
        end),
      places: Map.new(inputs, fn {device, point} -> {point.name, {device, point.address}} end),
      kick: [],
      in_round: nil,
      writing: nil,
      behind: :queue.new(),
      restarting: [],
      forces_cut: false,
      written: %{},
      stoppers: [],
      retain: Store.periodic(start.retain, start.retain_period, start.taker, at)
    })
    |> Schedule.scheduling(start.configuration)
  end

  # The store at a fresh start (decisions 271, 276, 277 and 285), read in the caller
  # after the forces file: none, nothing; warm, a file that does not exist the same, the
  # store written at once; one that cannot be read, that is no store, or of another
  # configuration, the host's mistake, every problem a line; and a store, laid over the
  # resource by decision 277's matching, what it drops reported, and one it dropped
  # anything from kept as it was read, the text the start copies (dropped_copy/1). The
  # read is raw and limited to the write limit of real time, so that a FIFO or a stalled
  # disk in the store's place refuses the start as a file that cannot be read (decision
  # 415).
  def store_read!({nil, nil}, _mode, _configuration, runtime, _clock, _ms),
    do: {runtime, nil, nil, nil}

  # `start: :cold` reads the store as a warm start does, raw and limited, and judges it,
  # so that one a fresh start would refuse is copied before it is written over
  # (cold_copy/1, decision 417): none, or one that reads whole, nothing to copy; one a
  # fresh start refuses, its text, `{:cold, text}`; one that stands but cannot be read,
  # its reason, `{:unread, reason}`, which no copy can be made of.
  def store_read!({_given, at} = path, :cold, configuration, runtime, clock, ms),
    do:
      {runtime, retained(path, nil, [], Logex.Retain.written_by(configuration), nil),
       Times.wall!(clock),
       cold_read(Writer.read(fn -> :file.read_file(at, [:raw]) end, ms), path, configuration, ms)}

  def store_read!({_given, at} = path, :warm, configuration, runtime, clock, ms),
    do:
      store_text!(
        Forces.timed_out(Writer.read(fn -> :file.read_file(at, [:raw]) end, ms), ms),
        path,
        configuration,
        runtime,
        {clock, ms}
      )

  defp cold_read({:error, :enoent}, _path, _configuration, _ms), do: nil

  # Decision 603 (RV-34): the judge is the warm match, made within the write limit as the
  # warm start's is (matched!/5); one past it is taken as refused, the store copied before
  # it is written over, a copy being harmless where it would have read (decision 661).
  defp cold_read({:ok, text}, {given, _at}, configuration, ms),
    do: cold_judged(Writer.read(fn -> refused?(text, given, configuration) end, ms), text)

  defp cold_read({:error, reason}, _path, _configuration, _ms), do: {:unread, reason}

  defp cold_judged(true, text), do: {:cold, text}
  defp cold_judged(false, _text), do: nil
  defp cold_judged({:error, :timeout}, text), do: {:cold, text}
  defp cold_judged({:error, {:down, reason}}, _text), do: exit(reason)

  # A store's text judged as a warm fresh start judges it, its refusal caught: refused or
  # not.
  defp refused?(text, given, configuration) do
    {image, _written_at} = Logex.Retain.decode!(text, {given, configuration.name})
    _started = Runtime.start(configuration, image)
    false
  rescue
    ArgumentError -> true
  end

  defp store_text!({:error, :enoent}, path, configuration, runtime, {clock, _ms}),
    do:
      {runtime, retained(path, nil, [], Logex.Retain.written_by(configuration), nil),
       Times.wall!(clock), nil}

  defp store_text!({:error, {:timeout, ms}}, {path, _at}, _configuration, _runtime, _clocked),
    do:
      raise(
        ArgumentError,
        "#{Logex.Refusal.path(path)}: the store cannot be read: the disk did not answer " <>
          "within " <> Files.limit_told(ms)
      )

  defp store_text!({:error, reason}, {path, _at}, _configuration, _runtime, _clocked),
    do:
      raise(
        ArgumentError,
        "#{Logex.Refusal.path(path)}: the store cannot be read: #{:file.format_error(reason)}"
      )

  # The program the store names as its writer laid beside the one the start was given
  # (`Logex.Retain.compared/3`), a warning where they differ (`Logex.Retain.warning/3`),
  # which changes nothing else: the image laid over the configuration as decision 277
  # has it. The store's text read back and its image laid over the configuration, the
  # warm match, is made in a process of its own within the write limit of real time
  # (decisions 603 and 660), no device open meanwhile: one past it starts nothing,
  # `{:error, {:retain, :timeout}}`, the store as it was; its refusals are raised here,
  # in the caller.
  defp store_text!({:ok, text}, {given, _at} = path, configuration, runtime, {_clock, ms}),
    do:
      matched!(
        Writer.read(fn -> matching(text, given, configuration) end, ms),
        text,
        path,
        configuration,
        runtime
      )

  defp matching(text, given, configuration) do
    {image, written_at, stored} = Logex.Retain.decoded!(text, {given, configuration.name})
    {runtime, dropped} = started!(configuration, image, given)
    {:matched, runtime, written_at, stored, dropped}
  rescue
    error in ArgumentError -> {:refused, error.message}
  end

  defp matched!({:matched, runtime, written_at, stored, dropped}, text, path, configuration, _),
    do:
      {runtime,
       %{
         matched_store(path, written_at, stored, dropped, configuration)
         | unchecked: unchecked(text)
       }, nil, copied(dropped, text)}

  defp matched!({:refused, message}, _text, _path, _configuration, _runtime),
    do: raise(ArgumentError, message)

  defp matched!({:error, :timeout}, _text, path, configuration, runtime),
    do:
      {runtime, retained(path, nil, [], Logex.Retain.written_by(configuration), nil), nil,
       {:unmatched, :timeout}}

  defp matched!({:error, {:down, reason}}, _text, _path, _configuration, _runtime),
    do: exit(reason)

  # Decision 669 (RV-35): no digest was checked in a store that reads and whose header is
  # not version 4's: one of version 3, 2 or 1, which holds none, a store of version 4
  # relabelled by hand with its `digest` line taken out among them. A store that reads has
  # its header as its first line, so that alone is read. The key and the versions that count
  # are decisions 691 and 692.
  defp unchecked("logex retain 4" <> _lines), do: false
  defp unchecked(_older), do: true

  defp matched_store({given, _at} = path, written_at, stored, dropped, configuration) do
    by = Logex.Retain.written_by(configuration)

    warning =
      Logex.Retain.warning(stored, Logex.Retain.compared(stored, by, configuration), given)

    retained(path, written_at, dropped, by, warning)
  end

  # Decision 360: the store's text kept for its copy where the start dropped anything,
  # whatever decision 277's matching dropped, the drop report itself the copy's trigger,
  # so that a drop of any kind is covered, one a later matching adds among them.
  defp copied([], _text), do: nil
  defp copied(_dropped, text), do: text

  # The image a store holds judged as `Logex.Runtime.start/2` judges any, each of its
  # refusals a line naming the store, bounded as the store's own refusal is, its first
  # 50 lines and then their count, each at most 1,000 bytes; the count takes in the
  # lines `Logex.Runtime.start/2` counted past its own hundred and did not list
  # (`Logex.Declarations.untold/1`, decision 610).
  defp started!(configuration, image, path) do
    Runtime.start(configuration, image)
  rescue
    error in ArgumentError ->
      {lines, more} = untold(Enum.map(String.split(error.message, "\n"), &Declarations.untold/1))
      reraise ArgumentError, Logex.Refusal.told(lines, path, more), __STACKTRACE__
  end

  defp untold(told) do
    {lines, counts} = Enum.split_with(told, &match?({:line, _line}, &1))
    {for({:line, line} <- lines, do: line), Enum.sum(for {:more, count} <- counts, do: count)}
  end

  # `status/1`'s `retain` (decisions 275 and 277), each key always there (decisions 412
  # and 440): the store's path, the time its last write was made at, nil before the
  # first, the reason the last write failed, nil where it did not, what the fresh start
  # dropped, the copy the start made, nil until it is made and where it made none
  # (dropped_copy/1), and `warning`, the fresh start's, nil where its store was written
  # by the program it was given or names none. And, kept from status/1: the path every
  # read and write of the store is made through, resolved once at the start; the copy of
  # the store a fresh start owes, its text, where its own write failed, nil otherwise;
  # and `by`, the program the resource runs as every write of the store names it
  # (`Logex.Retain.written_by/1`), made here from the configuration given and again at
  # every edit's step (edited/6).
  defp retained({path, at}, written_at, dropped, by, warning),
    do: %{
      path: path,
      at: at,
      written_at: written_at,
      failed: nil,
      dropped: dropped,
      copy: nil,
      unknown: nil,
      warning: warning,
      unchecked: false,
      owed: nil,
      by: by,
      edit_by: nil
    }
end
