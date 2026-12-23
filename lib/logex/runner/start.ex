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

  # M6-5 (decisions 271 and 291): a fresh start with `start: :cold`, or with no store file,
  # writes the store before any device is opened; a write that fails starts nothing,
  # `{:error, {:retain, reason}}`, the store as it was. Since M11 (RV-4) the write is the
  # runner's own, in its init/1, once its name is registered and its files claimed, so
  # that a start refused, `{:already_started, pid}` or another runner's file, writes
  # nothing over the running runner's store.
  # Decision 455 (RV-6): its text, the retained image taken out and made the store's text,
  # made in the write's own process within the write limit, as every write of the store's
  # is (text_of/2), where the runner made it first, with no limit.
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

  # Decision 360 (RV-5): a fresh start that dropped anything from its store (decision
  # 277's matching, `status/1`'s `dropped`) copies the store, as it read it, before its
  # first write over it, here in its init/1, before any device is opened, so that a
  # mistaken deploy's drops can be taken back from the copy after the next write has made
  # the store the new configuration's. Since decision 418 (RV-13) each copy is a name of
  # its own, `<store>.dropped.<n>`, n one past the highest that stands, and none is
  # replaced, where one `<store>.dropped` was replaced at each start that dropped
  # (`Writer.copy/3`); a copy stays until the host deletes it, and a start that makes none
  # leaves every one as it is. The copy is a write as every other, through
  # `<store>.dropped.tmp`, the one `.tmp` of the copies (decision 392), synced and renamed
  # to its name, limited to the idle watchdog and a poll period of real time (decision
  # 353), since decision 400 to the write limit. `status/1`'s `retain` names the copy the
  # start made, `copy`, its path as the host spelled the store, `plant.retain.dropped.2`,
  # or nil where its write failed, the failure then `failed` as any failed write's, and the
  # start goes on; since decision 412 `copy` is always there, nil too where the start
  # dropped nothing, where it was a key only a start that dropped had. Since RV-5's review
  # a copy that fails is owed, its text kept under `retain`'s `owed`, and every write over
  # the store, the period's, a trip's, a stop's, a shutdown's and a cold restart's, makes
  # the copy first, numbered as it is made, and writes the store only once it is made
  # (`Writer.stored/4`, noted/3), so that no write replaces the store before its copy is
  # made, as decision 360 has it, where one did and the drops were lost; the start still
  # goes on, decision 275's rule for a failed write, decision 416's.
  defp dropped_copy(%{copy: text, retain: retain} = start) when is_binary(text) do
    copied = Writer.copied(retain.at, text, start.write_limit)
    %{start | copy: nil, retain: copy_made(copied, text, retain)}
  end

  defp dropped_copy(start), do: start

  defp copy_made({:ok, n}, _text, retain), do: Map.put(retain, :copy, Paths.copy(retain.path, n))

  # Decision 391 (RV-11): a copy past its limit may yet land, so it is owed as one that
  # failed is and named `unknown`, neither failed nor made, until a later write makes it;
  # since decision 418 by the number it took, and one killed before it took a number,
  # which can land nowhere, is a copy that failed, `:timeout` (decision 452).
  defp copy_made({:unknown, n}, text, retain),
    do: Store.unknown(Map.merge(retain, %{copy: nil, owed: text}), Paths.copy(retain.path, n))

  defp copy_made({:error, reason}, text, retain),
    do: Map.merge(retain, %{copy: nil, failed: reason, owed: text})

  # Decision 348's renewal (RV-4's review): the one shared write by which the runner renews
  # every device's deadline while it writes a round's devices, the deadline and the time
  # it renewed at, made once at the start, kept by every restart and every edit, as the
  # runner's devices are, and never written but by renew/2; a device takes a renewal only
  # where it was made after the refresh it last heard (`Logex.Runner.Device`), so one from
  # before a trip or a restart is never taken after it. Its time starts at the least an
  # `:atomics` holds, before every time on any clock.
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

  # Decision 417 (RV-13): a cold start, `start: :cold`, over a store that stands and that
  # a fresh start would refuse, cut short (decision 355) or refused by any of the store's
  # refusals or the image's (`Logex.Retain.decode!/2`, `Logex.Runtime.start/2`), copies it
  # first, as decision 360 copies a store a fresh start drops from, under decision 418's
  # next number, here in its init/1 once its files are claimed, and writes the store only
  # once the copy is made, so that the readable part of a store a cut left is never lost
  # to the start the refusal's remedy names; a copy that cannot be made is judged as
  # decision 291 judges a cold start whose first write fails, the runner not started,
  # `{:error, {:retain, reason}}`, the store as it was and no device opened, a copy past
  # its limit among them, `:timeout`, and a store that stands but cannot be read, which no
  # copy can be made of, the read's reason (decision 453). `status/1`'s `copy` names the
  # copy, `dropped` empty. A store that reads whole needs none: decision 360 copies only
  # what a start drops, and a cold start over a whole store makes no copy, as before.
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

  # The runner's state, once its devices are open, without what only the start reads: the
  # copy's text (decision 360) and the files' names as the host spelled them, which only a
  # claim's refusal reads (decision 356), where a round of a runner with a store paid a
  # reduction more for the copy's two names among them (RV-5); the anchor its clock counts
  # from and `logical`, the resource's `now`, the sum of the elapsed_ms it has passed
  # (§4.11); each device with its points, an input point by its device and address and
  # each device's output points by address; the trigger every event task samples that is
  # an input point, whose change a device makes its own round; the next round's inputs,
  # `pending`; what each device was last written; and each task's watchdog. Decision 400
  # (RV-11): `write_limit`, the option, kept for the runner's life, every round, trip,
  # restart/2, stop and edit's step leaving it as it is. Decision 437 (RV-16): `writing`,
  # the force's write of the forces file that is out, its process, its timer, its limit's
  # end, its callers, since decision 465 (RV-18) every request joined into it, and the set
  # it holds, or nil, set by a force's, an unforce's or an unforce_all's request and nil
  # once its answer is taken or it is cut at its limit; a round, a trip and an edit's step
  # leave it as it is, the set it holds becoming the runner's as it lands, as its answer
  # says, a restart waits for it since decision 468 (RV-18), off the runner's path since
  # decision 500 (RV-19), and a stop waits for it to
  # its limit and answers its callers; and `behind`, each forcing request that came while
  # one was out or while one waited, its caller and its change, in the order asked, every
  # one joined into the next write once the one out is answered (decision 465), a round, a
  # trip and an edit's step leaving them waiting, a restart joining them once it has read
  # the file, every restart that waited for the write answered first since decision 500,
  # and a stop answering each as a runner that is not running. Since decision
  # 466 (RV-18) `status/1`'s `forcing` reads the set `writing` holds. Decision 442
  # (RV-16): `slot_open`, whether the share's last slot found nothing queued and no
  # request has taken it since, false from the start; set by a slot that finds nothing
  # queued, cleared by the request that takes it and by a slot that serves its queue; a
  # trip and a restart leave it as they leave the share's count, an edit's step that
  # begins the count again (recounted/2) clears it, and a stop ends it. Decision 441
  # (RV-16): `in_round`, nil but inside a round, and there, from its start to its plan of
  # the next, the events of the steps it has run and not published, newest first, []
  # before its first step and once its own events are published, so that a reading of the
  # clock gone wrong in it trips at once and publishes the round as far as it ran
  # (in_round/1); a trip sets it nil, and a restart, a stop and an edit's step, none of
  # which is inside a round, find it nil. Decision 390 (RV-11): `forces_unread`, the
  # forces file the start could not read, or nil, set again by each restart that reads it,
  # one a device then refuses among them, as such a restart takes the file's forces, nil
  # where it read the file or found none, and nil once a force's or an unforce's write of
  # the file lands; since decision 445 (RV-16) a restart made while it stands reads no
  # file and leaves it as it is, keeping the runner's set; a round, a trip, a restart its
  # cold write refuses, a stop and an edit's step leave it as it is. Decision 391 (RV-11):
  # `forces_unknown`, the set a force's write past its limit held, or nil, set by such a
  # write, nil once a later write of the file lands or fails, a stop's own among them, nil
  # at a start, kept by a restart whose read fails, and since decision 502 (RV-19) by one
  # that reads the file or finds none, the cut write able to land after its read, where
  # such a restart set it nil; a round, a trip and an edit's step leave it as it is; since
  # decision 600 (RV-34) a list, every set such a write held, newest first and each once,
  # each cut write's set put first and [] where it was nil; and the
  # store's `unknown`, under `retain`, set by a write over the store or its copy past its
  # limit and gone once a later write lands or fails, a start having none; a round, an
  # edit's step and a restart refused write nothing of their own, and a trip's, a stop's
  # and a cold restart's write each set or clear it as any write does. Decision 475
  # (RV-18): `forces_cut`, whether the last write of the forces file that ended was cut at
  # its limit, its process killed, so that its calls may yet land, false from the start;
  # set by such a write, a force's or a stop's own, and cleared by a later write of the
  # file that ends by itself, landed or failed, every call before its own then answered;
  # a round, a trip, an edit's step and a restart leave it as it is, a restart's wait for
  # a write that is out (decision 468) setting or clearing it as that write ends, as
  # `forces_unknown` is since decision 502; and a stop reads it, the file handed to a
  # holder of logex's own while it stands (ended_files/2). Decision 500 (RV-19):
  # `restarting`, the restarts asked while the runner was tripped and a write of the
  # forces file was out, each `{from, mode}`, in the order asked, [] from the start; set
  # by such a restart, which waits there off the runner's path, and emptied once that
  # write's answer is taken, each then taken out in turn and judged as the runner's status
  # then stands (restarts_made/1), before the requests behind the write are joined; a
  # round runs none while the runner is tripped, a trip that finds the runner tripped
  # already leaves it, and since RV-19's review (finding 1) one that a restart made from
  # it meets, in its first round, refuses each still in it, asked before that trip
  # (refused_waiting/1); an edit's step leaves it, and a stop answers each as a runner
  # that is not running.
  # Decision 461 (RV-6): `turn`, the time on the runner's clock of its last look, a round's or
  # a refresh's, that found its wake past its time by more than the idle watchdog, or nil,
  # none yet; set by such a look, whatever brought the runner to it, a wake or a change, a
  # force or an edit's round before its overdue wake (RV-6's review), and since decision 486
  # (RV-18) by the end of a round's step that ran past the idle watchdog, and read only by the
  # look for a device not heard, which judges none within a poll period of it but one past
  # decision 484's cap, and by a device's word that it is back, heard no earlier than it; a
  # trip, a restart, a stop and an edit's step leave it as it is, a time past by then, which
  # judges by the cap alone until a poll period has gone. Decision 490 (RV-19): `looked`,
  # the time on the runner's clock of its last look for a device not heard, a round's or
  # a refresh's, or of its last round's end, once its writes are made, whichever came
  # last, the start's time at the start; set by each look, the trip's among them, and each
  # round's end, and by a restart's release, which reads every device, every device heard
  # then too (released/2); and read only by
  # the look, which names the runner's lateness where it comes more than decision 484's
  # cap after it; a trip, a stop and an edit's step leave it as it is, no look being made
  # while tripped. Decision 517 (c) (RV-21): the store's `by`, under `retain`, the program
  # the resource runs as every write of the store names it, made at the start from the
  # configuration given and at every edit's step the one of the edit's two the step leaves
  # running, a test's or an assemble's the candidate and an untest's or a cancel's the
  # original, an accept leaving it; and since RV-21's review `edit_by`, under
  # `retain` too, the edit's two, `%{original: by, candidate: by}`, made at accept, the
  # original's the `by` it found and the candidate's made in the caller with accept's work,
  # kept by a test and an untest and ended, nil, by an assemble and a cancel, so that no
  # step makes a digest in the runner's process; a round, a trip, a restart and a stop
  # leave both as they are, each write, the period's, a trip's, a cold restart's and a
  # stop's, naming `by`, so that the write after an assembled edit names the edited program
  # and the next fresh start from files the edit never reached warns; and `warning`, under
  # `retain` too, the fresh start's, which a round, a trip, a restart, an edit's step, the
  # store's next write and a stop leave as it is, as `dropped` is, and since decision 528
  # (RV-26) each subscription is sent as it takes `:retain`, none of them sending it again
  # (serve/2's `:subscribe`, decision 533).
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

  # The store at a fresh start (decisions 271, 276, 277 and 285), read in the caller after
  # the forces file: none, nothing; `start: :cold`, not read, the store written at once;
  # warm, a file that does not exist the same; one that cannot be read, that is no store,
  # or of another configuration, the host's mistake, every problem a line; and a store,
  # laid over the resource by decision 277's matching, what it drops reported. Since RV-5
  # the read is raw and limited to the write limit of real time (decision 400), as
  # the forces file's is since RV-4's review, so that a FIFO or a stalled disk in the
  # store's place refuses the start as a file that cannot be read where it hung the
  # caller for good (decision 415). Decision 360: a store it dropped anything from is kept
  # as it was read, the text the start copies, since decision 418 to the next of the
  # store's numbered copies, `<store>.dropped.<n>` (dropped_copy/1).
  def store_read!({nil, nil}, _mode, _configuration, runtime, _clock, _ms),
    do: {runtime, nil, nil, nil}

  # Decision 417 (RV-13): `start: :cold` reads the store as a warm start does, raw and
  # limited, and judges it, so that one a fresh start would refuse is copied before it is
  # written over (cold_copy/1): none, or one that reads whole, nothing to copy; one a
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

  # Decision 517 (c), RV-21: the program the store names as its writer laid beside the one
  # the start was given, a warning where they differ (`Logex.Retain.warning/3`), which
  # changes nothing else: the image laid over the configuration as decision 277 has it.
  # Since decision 530 (RV-26) a store of version 2 or 1 that names its program, RV-21's,
  # is laid beside the start's program digested by its texts' bytes, as it was written
  # (`Logex.Retain.compared/3`, decision 534), every write naming the program printed.
  # Decision 603 (RV-34): the store's text read back and its image laid over the
  # configuration, the warm match, made in a process of its own within the write limit
  # of real time, as the read before it is, so that a large store's match holds the caller
  # no longer than the limit, where 32,768 retained timers took 9.9 s in the caller and
  # 65,536 some 28 s, no device open meanwhile: one past it starts nothing, `{:error,
  # {:retain, :timeout}}`, as a store too big to write within the limit at a cold start
  # is, the store as it was (cold_copy/1); its refusals are raised here, in the caller, as
  # before (decision 660, the match given its own limit).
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
  # are provisional (PLAN.md's RV-35, questions 6 and 7).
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
  # refusals a line naming the store.
  # Since RV-5 bounded as the store's own refusal is, its first 50 lines and then their
  # count, each at most 1,000 bytes (b3-store-image-11); since decision 610 the count
  # takes in the lines `Logex.Runtime.start/2` counted past its own hundred and did not
  # list (`Logex.Declarations.untold/1`).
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

  # `status/1`'s `retain` (decisions 275 and 277): the store's path, the time its last
  # write was made at, nil before the first, the reason the last write failed, nil where
  # it did not, and what the fresh start dropped; since decision 412 (RV-13) the copy the
  # start made, always there, nil until it is made and where the start made none, as the
  # report's other keys are always there (dropped_copy/1); and, kept from status/1, the
  # path every read and write of the store is made through, resolved once at the start,
  # and since RV-5's review the copy of the store a fresh start owes, its text, where its
  # own write failed, nil otherwise (decision 360, dropped_copy/1). Decision 517 (c),
  # RV-21: and `warning`, the fresh start's, nil where its store was written by the program
  # it was given, by a program before RV-21 or by none, always there as decisions 412 and
  # 440 have the report's keys; and, kept from status/1, `by`, the program the resource
  # runs as every write of the store names it (`Logex.Retain.written_by/1`), made here
  # from the configuration given and again at every edit's step (edited/6).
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
