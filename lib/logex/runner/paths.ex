defmodule Logex.Runner.Paths do
  @moduledoc false
  # Decision 356 (RV-4): the files each runner of this VM holds, so that a runner refuses
  # at its start a file another runner of the VM holds, which the two would write over
  # each other. Internal: the runner alone, its start and its end
  # (`Logex.Runner.Start`, `Logex.Runner.Stop`), claims and gives up its files, each path
  # expanded once at its start.
  #
  # - A runner's files are its store and its forces file, each with the `.tmp` beside it
  #   it is written through (`Logex.Retain.written/2`), and since decision 360 (RV-5) the
  #   copies a start keeps of its store, written through their own `.tmp`,
  #   `<store>.dropped.tmp`, each `{path, role}`, the role `:retain`, `:forces`, `{:tmp,
  #   :retain}`, `{:tmp, :forces}` or `{:tmp, :dropped}`; claimed all or none in its own
  #   process once its name is registered, before anything is written, and given up as it
  #   terminates, after its last write.
  # - Since decision 418 (RV-13) each copy is a name of its own, `<store>.dropped.<n>`,
  #   n one past the highest that stands (`Logex.Runner.Writer.copy/3`), none replaced,
  #   where decision 360 had one, `<store>.dropped`; a runner holds every copy's name of
  #   its store, which no row of the table can claim, so that a claim is checked against
  #   them once its rows are in: a file of the runner's that is a copy's name of a store
  #   another live runner holds, `x.dropped.3` beside the store `x`, and a store of the
  #   runner's one of whose copies' names another live runner holds as any file of its
  #   own, are each refused, `{:held, path, holder, role}`, as a row another holds is, the
  #   role `:dropped` for a copy's name, so that no runner of this VM writes at a name
  #   another's copies are made under. Every row is put in before the check, so that of two
  #   starts at once whose files cross so, one at least sees the other's and is refused
  #   (crossed/3). An unnumbered `<store>.dropped` an earlier runner left is no copy's name
  #   and no file a runner writes, kept as it stands (decision 450); a store or forces file
  #   named so is written through `<store>.dropped.tmp`, the copies' `.tmp`, and refused
  #   as that `.tmp`'s.
  # - A file is held by a runner whose process is alive, and given up as it ends. Since
  #   decision 475 (RV-18) a runner that ends, its terminate/2 run, whatever its reason, a
  #   stop's, a shutdown's or a crash's, with a write of a file it began cut at its write
  #   limit and not yet known to have ended, hands that file's claims to a process of
  #   logex's own (held_on/3), which holds them until every call of the file system that
  #   write made has been answered, and then gives them up, so that no runner of the VM
  #   starts on the file meanwhile, a start then refused naming the file held, the runner
  #   that ended and the holder. A cut write's process is killed at its limit, and a killed
  #   process makes no call after the one it is in: its raw calls run on in the kernel on
  #   its own `.tmp`, which every later write's exclusive open deletes first, and its rename
  #   or delete, which go through the VM's file server, wait in that server's queue,
  #   answered in the order asked, so that once the server has answered a call the holder
  #   asks after the kill, every call of the cut write has been answered.
  # - A runner killed, whose terminate/2 never runs, gives nothing up and hands nothing on:
  #   its claims stand under its pid, and its writes, linked to it, are killed with it,
  #   each doing no call after the one it is in, which, a rename or a delete waiting in
  #   the file server's queue, may yet land (RV-18's review, finding 1, RV-16's probe T5).
  #   So a claim whose pid is no longer alive, a killed runner's or a holder's that was
  #   killed, is told to a start's check as left, `{:left, path, pid, role}` (held/1),
  #   and the start takes the file only once the VM's file server has answered a look it
  #   makes then, within its write limit, every call the dead process's writes left in the
  #   queue answered before it, and is refused past that limit, the file named left
  #   (`Logex.Runner`); its claim in init/1 then takes the dead pid's over. A server that
  #   never answers holds the file for as long as it does not: a holder ends only once its
  #   call is answered, and one the host kills leaves its claims to that same look, so
  #   that no start meanwhile reads a file a late write changes under it (decision 495: no
  #   limit, the record saying "however long the disk takes"; decision 499: the start
  #   waits its write limit for the look, then is refused).
  # - The claims live in a public table of the VM's own, `{path, pid, role}`, made by a
  #   process of its own that the first claim starts, unlinked, which holds the table as
  #   long as the VM runs and does nothing else. Since RV-4's review its group leader is
  #   the VM's `init`, not that of the process that started it: an application stopped
  #   kills every process whose group leader is its own, and the keeper, started by
  #   whichever runner of an application first claimed a file, would otherwise go with it
  #   and every other runner's claims with the table. Each claim is one `:ets.insert_new/2`,
  #   and a dead holder's is taken over by one `:ets.select_replace/2` of exactly its
  #   object, so that two runners that start at once on one file never both hold it.
  # - Two VMs on one file are the host's to avoid: nothing here sees another VM, nor a
  #   file reached by two paths through a linked directory, each path expanded lexically,
  #   a store or forces file that is itself a link refused at the start (RV-5).

  @table __MODULE__

  # Every file claimed for `pid`, `:ok`, or the first of them another live runner holds,
  # `{:held, path, holder, role}`, the holder's role for the path, nothing claimed then.
  # `alive?` tells a holder alive, `Process.alive?/1` but in a test of the take-over's
  # race, which stands its own in, the one seam to the window between a claim's look-up
  # of a holder and its replace of that holder's claim.
  def claim(files, pid, alive? \\ &Process.alive?/1),
    do: crossed_claim(claimed(files, {pid, table(), alive?}, []), files, pid)

  defp crossed_claim(:ok, files, pid), do: uncrossed(crossed(files, pid, table()), files, pid)
  defp crossed_claim(held, _files, _pid), do: held

  defp uncrossed(:ok, _files, _pid), do: :ok

  defp uncrossed(held, files, pid) do
    release(files, pid)
    held
  end

  # The first of the files a live runner holds, `{:held, path, holder, role}`, or `:ok`,
  # claiming nothing: the check a start makes in its caller before it reads either file,
  # so that a file another runner holds is told as that, never as what is in it; the claim
  # in the runner's own process is the one that decides. Since RV-18's review a file none
  # holds whose claim stands under a pid no longer alive, a killed runner's or a killed
  # holder's, is `{:left, path, pid, role}`, the first such, where nothing is held: a
  # write of it that process began may still wait in the VM's file server's queue.
  def held(files), do: crossed_held(first_held(files, table(), :ok), files)

  defp crossed_held({:held, _path, _holder, _role} = held, _files), do: held

  defp crossed_held(free_or_left, files),
    do: left_crossed(crossed(files, nil, table()), free_or_left)

  defp left_crossed(:ok, free_or_left), do: free_or_left
  defp left_crossed(held, _free_or_left), do: held

  # Decision 418: a store's copy named, `<store>.dropped.<n>`, n in decimal.
  def copy(store, n), do: store <> ".dropped." <> Integer.to_string(n)

  # The number a path names as a copy of `store`, or nil: a path that is the store's name
  # read whole, then `.dropped.` and a whole number in decimal digits and nothing more,
  # `x.dropped.3` and `x.dropped.007` copies of `x`, the number by its value; `x.dropped`,
  # `x.dropped.tmp` and `x.dropped.3.tmp` none. The store's name is a prefix compared
  # whole, never a search for `.dropped.` in the path, so that a store whose own name ends
  # in `.dropped` counts its copies, `x.dropped.dropped.1` the first of `x.dropped`'s,
  # which a search's matches, never overlapping, read as none (the review of RV-13).
  def copy_of(path, store), do: numbered_after(path, store <> ".dropped.")

  defp numbered_after(path, prefix)
       when byte_size(path) > byte_size(prefix) and
              binary_part(path, 0, byte_size(prefix)) == prefix,
       do: number(binary_part(path, byte_size(prefix), byte_size(path) - byte_size(prefix)))

  defp numbered_after(_path, _prefix), do: nil

  defp number(text), do: whole(all_digits?(text), text)

  defp whole(true, digits), do: String.to_integer(digits)
  defp whole(false, _text), do: nil

  defp all_digits?(<<c, rest::binary>>) when c in ?0..?9, do: all_digits?(rest)
  defp all_digits?(<<>>), do: true
  defp all_digits?(_other), do: false

  # Decision 418: the runner's files against every copy's name of a store another live
  # runner holds, and its store's copies' names against every file another live runner
  # holds, after its rows are in where it claims (`pid` its own, nil for the caller's
  # check): the first that crosses, `{:held, path, holder, role}`, its own file a copy's
  # name with the role `:dropped`, or another's file at one of its store's copies' names
  # with that file's role, or `:ok`.
  defp crossed(files, pid, table) do
    others = for {_path, holder, _role} = row <- :ets.tab2list(table), holder != pid, do: row
    first_crossed(files, Enum.filter(others, &alive?/1))
  end

  defp alive?({_path, holder, _role}), do: Process.alive?(holder)

  defp first_crossed([], _others), do: :ok

  defp first_crossed([{path, role} | rest], others),
    do: crossing(copy_held(path, others), role, path, rest, others)

  defp crossing(nil, :retain, path, rest, others),
    do: copies_held(Enum.find(others, &copy_named?(&1, path)), rest, others)

  defp crossing(nil, _role, _path, rest, others), do: first_crossed(rest, others)
  defp crossing(held, _role, _path, _rest, _others), do: held

  defp copy_held(path, others), do: copy_holder(Enum.find(others, &copied_to?(&1, path)), path)

  defp copied_to?({store, _holder, :retain}, path), do: is_integer(copy_of(path, store))
  defp copied_to?(_row, _path), do: false

  defp copy_holder(nil, _path), do: nil
  defp copy_holder({_store, holder, :retain}, path), do: {:held, path, holder, :dropped}

  defp copy_named?({other, _holder, _role}, store), do: is_integer(copy_of(other, store))

  defp copies_held(nil, rest, others), do: first_crossed(rest, others)
  defp copies_held({other, holder, role}, _rest, _others), do: {:held, other, holder, role}

  defp first_held([], _table, left), do: left

  defp first_held([{path, _role} | rest], table, left),
    do: live_holder(:ets.lookup(table, path), rest, table, left)

  defp live_holder([{_path, holder, _role} = row], rest, table, left),
    do: live(Process.alive?(holder), row, rest, table, left)

  defp live_holder([], rest, table, left), do: first_held(rest, table, left)

  defp live(true, {path, holder, role}, _rest, _table, _left), do: {:held, path, holder, role}

  defp live(false, {path, gone, role}, rest, table, :ok),
    do: first_held(rest, table, {:left, path, gone, role})

  defp live(false, _row, rest, table, left), do: first_held(rest, table, left)

  # Decision 475 (RV-18): the files of a runner that ends, `runner` the calling process,
  # each still its own, handed to a holder of logex's own, made here and given the
  # runner's pid as its label, `{Logex.Runner, :ended, runner}`, before any is handed,
  # so that a refusal names both; the holder asks the VM's file server one call, a look at
  # `path` through it, and once it is answered, every call the runner's cut writes left
  # in the server's queue answered before it, gives the files up and ends, so that no
  # claim of a dead pid's is left behind it for a start to wait on (RV-18's review). Its
  # group leader is the VM's `init`, as the keeper's is, so that no application's stop
  # takes the claim with it. `[]`, nothing to hold, makes none.
  def held_on([], _runner, _path), do: :ok

  def held_on(files, runner, path) do
    table = table()
    ref = make_ref()
    holder = spawn(fn -> holding(runner, ref, path, files) end)

    receive do
      {^ref, :labelled} -> :ok
    end

    for {at, role} <- files,
        do: :ets.select_replace(table, [{{at, runner, role}, [], [{:const, {at, holder, role}}]}])

    send(holder, {ref, :held})
    :ok
  end

  # A runner killed before it has handed every file, its supervisor's shutdown past, ends
  # the holder, its rows the dead runner's, or the holder's where it was killed between
  # two hand-overs, each left to a start's look (held/1).
  defp holding(runner, ref, path, files) do
    watched = Process.monitor(runner)
    Process.group_leader(self(), Process.whereis(:init))
    Process.set_label({Logex.Runner, :ended, runner})
    send(runner, {ref, :labelled})

    receive do
      {^ref, :held} -> answered(path, files)
      {:DOWN, ^watched, :process, ^runner, _reason} -> :ok
    end
  end

  defp answered(path, files) do
    _ = :file.read_link_info(path)
    release(files, self())
  end

  # The runner that handed a holder its files, or nil for a holder that is a runner.
  def ended_runner(holder), do: ended_of(:proc_lib.get_label(holder))

  defp ended_of({Logex.Runner, :ended, runner}), do: runner
  defp ended_of(_label), do: nil

  # Every file of `pid`'s given up, where it is still `pid`'s.
  def release(files, pid) do
    table = table()
    for {path, role} <- files, do: :ets.match_delete(table, {path, pid, role})
    :ok
  end

  defp claimed([], _claim, _done), do: :ok

  defp claimed([{path, role} = file | rest], {pid, table, _alive?} = claim, done),
    do: claiming(:ets.insert_new(table, {path, pid, role}), file, rest, claim, done)

  defp claiming(true, file, rest, claim, done), do: claimed(rest, claim, [file | done])

  defp claiming(false, {path, _role} = file, rest, {_pid, table, _alive?} = claim, done),
    do: holder(:ets.lookup(table, path), file, rest, claim, done)

  # The file's holder: alive, the claim refused and every file claimed before it given up;
  # down, its claim taken over where it is still that holder's, and otherwise tried again.
  defp holder([{_path, holder, _role} = held], file, rest, {_pid, _table, alive?} = claim, done),
    do: holder_alive(alive?.(holder), held, file, rest, claim, done)

  defp holder([], file, rest, claim, done), do: claimed([file | rest], claim, done)

  defp holder_alive(true, {path, holder, role}, _file, _rest, {pid, _table, _alive?}, done) do
    release(done, pid)
    {:held, path, holder, role}
  end

  defp holder_alive(false, held, {path, role} = file, rest, {pid, table, _alive?} = claim, done) do
    taken = :ets.select_replace(table, [{held, [], [{:const, {path, pid, role}}]}])
    taken_over(taken, file, rest, claim, done)
  end

  defp taken_over(1, file, rest, claim, done), do: claimed(rest, claim, [file | done])
  defp taken_over(0, file, rest, claim, done), do: claimed([file | rest], claim, done)

  # The VM's table, made the first time a runner claims a file.
  defp table, do: made(:ets.whereis(@table))

  defp made(:undefined) do
    starter = self()
    {keeper, ref} = spawn_monitor(fn -> kept(own_table(away()), starter) end)

    receive do
      {@table, ^keeper, :made} -> Process.demonitor(ref, [:flush])
      {:DOWN, ^ref, :process, ^keeper, _another_made_it} -> :ok
    end

    made(:ets.whereis(@table))
  end

  defp made(table), do: table

  # The keeper's group leader the VM's own, before it makes the table, so that no
  # application's stop takes the table down.
  defp away, do: Process.group_leader(self(), Process.whereis(:init))

  # The keeper: the table made, or another keeper's made first, which this one leaves to it.
  defp own_table(true) do
    :ets.new(@table, [:named_table, :public, :set])
  rescue
    ArgumentError -> nil
  end

  defp kept(nil, _starter), do: :ok

  defp kept(_table, starter) do
    send(starter, {@table, self(), :made})
    Process.sleep(:infinity)
  end
end
