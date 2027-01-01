defmodule Logex.Runner.Requests do
  @moduledoc false

  # Decision 515 (d), RV-25: a host's requests, served between rounds. Internal.
  # Each is served at once where no round is owed and queued for the share's slot otherwise
  # (decisions 122 and 442); a host's mistake is given back to be raised in the caller; one
  # slower than the idle watchdog trips the runner (decision 128); an edit's steps are taken
  # here, and while the runner is tripped each that changes the resource writes the store
  # (decision 705), after a copy of it where it stops retaining a value (decision 714).

  alias Logex.Runtime
  alias Logex.Configuration.Edit
  alias Logex.Runner.{Events, Forces, Forcing, Rounds, Schedule, Store, Times, Trip}

  # A request served at once is refreshed at the time owed/1 read, where it read one, so
  # that the look for a due round costs no reading more (RV-11's review).
  # Decision 442 (RV-16): a request that comes while a round is owed takes the slot left
  # open, served at once, the slot closed behind it; and waits for the share's next slot
  # otherwise.
  def requested(:owed, request, %{slot_open: true} = state),
    do: answered(request, Schedule.refresh(%{state | slot_open: false}, :idle))

  def requested(:owed, request, state), do: %{state | queue: :queue.in(request, state.queue)}

  def requested({:free, at}, request, state),
    do: answered(request, Schedule.refresh(state, at, state.idle))

  def requested(:free, request, state), do: answered(request, Schedule.refresh(state, :idle))

  # Each request answered; one that took longer than the idle watchdog, served whole,
  # trips the runner once it is answered, `{:watchdog, {:idle, ms, work}}` (decision 128,
  # the work named since decision 352). A
  # restart is the tripped runner's own, its first round timed by its steps' watchdogs.
  # Decision 500 (RV-19): a tripped runner's restart asked while a write of the forces
  # file is out waits for that write off the runner's path, kept in `restarting`, the
  # runner answering `status/1` and every other request meanwhile, the line shown
  # tripped and the force being written in `forcing`; it is made, and its caller
  # answered, once the write has ended, landed, failed or cut (restarts_made/1), where
  # the runner waited on the write inside the restart and answered nothing meanwhile
  # (decision 468 as RV-18 built it).
  def answered({from, {:restart, _mode, :tripped} = request}, %{writing: nil} = state) do
    {reply, state} = served(request, state)
    GenServer.reply(from, reply)
    Forces.forces_joined(state)
  end

  def answered({from, {:restart, mode, :tripped}}, state),
    do: %{state | restarting: state.restarting ++ [{from, mode}]}

  def answered({from, {:restart, _mode, :running} = request}, state) do
    {reply, state} = served(request, state)
    GenServer.reply(from, reply)
    state
  end

  # Decision 473 (RV-18): a force, an unforce or an unforce_all is served as it is asked,
  # as every host's request is, whatever write of the forces file is out, so that a host's
  # mistake in it is raised in its caller at once, where it waited behind the write and
  # was raised only once the write ahead of it had ended (decision 437's queue, RV-16).
  def answered(asked, state), do: answered_now(asked, state)

  # Decision 437 (RV-16): a force's request is served once its write is begun, the rounds
  # running on while it is out, and answered when the write is (forces_landed/2): its
  # time, the idle watchdog's, is its own work alone, the disk's never among it, where
  # since decision 400 the runner waited on the disk inside it and left the wait out.
  defp answered_now({from, request}, state) do
    begun = Times.now(state)
    {reply, state} = served(request, state)
    took = Times.now(state) - begun
    idled(took, work_of(request), replied(reply, from, state))
  end

  # Decision 465 (RV-18): a well-formed forcing request, its change to the set, begun in a
  # write of its own where no write of the forces file is out and none waits, and
  # otherwise put behind the write that is out, in the order asked, every request behind
  # it joined into the next write (forces_joined/1), so that ten asked on a disk that
  # takes 3 s a write take two writes, where each was written in a write of its own and
  # ten took ten (decision 437's queue, RV-16). The order of decision 437's queue holds
  # within the joined write: each change applied in the order asked, the last asked the
  # last applied.
  defp replied({Logex.Runner, :forcing, change}, from, state),
    do: in_turn(state.writing == nil and :queue.is_empty(state.behind), {from, change}, state)

  defp replied(reply, from, state) do
    GenServer.reply(from, reply)
    state
  end

  # A force or unforce that changed what a trigger reads makes a round at once, before its
  # call returns, a force of a trigger being a change of it (decisions 117 and 120), since
  # decision 437 once its write has landed (forces_landed/2); each
  # trigger it changed its own round, in device-name and then address order, as a
  # device's changes are, each round reading the triggers before it at their new values
  # and those after it as they were; each round timed by its steps' watchdogs, not the
  # idle watchdog's.
  def kicked(%{kick: kick} = state), do: Enum.reduce(kick, %{state | kick: []}, &kick/2)

  defp kick(name, state),
    do:
      Rounds.rounded(%{state | pending: Enum.into(Map.take(state.values, [name]), state.pending)})

  defp in_turn(true, asked, state), do: Forces.writing([asked], state)
  defp in_turn(false, asked, state), do: %{state | behind: :queue.in(asked, state.behind)}

  # Decision 352 (RV-6): a trip met during the runner's own work names that work, the
  # request the host made, by the function it called, `:status`, `:get` or `:force` among
  # them, an edit's step `{:edit, :test}`, or the period's hand-off of the resource to its
  # writer, `:period` (period/2): `{:watchdog, {:idle, ms, work}}`, in the trip's event and
  # `status/1`, where it was `{:watchdog, {:idle, ms}}` and named nothing; one met during a
  # scan names its task already, `{:watchdog, {:task, ...}}` or `{:watchdog, {:round,
  # ...}}` (decisions 110 and 111) (decision 482: the work's names).
  def idled(took, work, %{status: :running, idle: idle} = state) when took > idle,
    do: Trip.tripped(state, {:watchdog, {:idle, took, work}})

  def idled(_took, _work, state), do: state

  defp work_of({:get, _path}), do: :get
  defp work_of({:get!, _path}), do: :get!
  defp work_of(:status), do: :status
  defp work_of({:subscribe, _pid, _kinds}), do: :subscribe
  defp work_of({:unsubscribe, _pid}), do: :unsubscribe
  defp work_of({:force, _name, _value}), do: :force
  defp work_of({:unforce, _name}), do: :unforce
  defp work_of(:unforce_all), do: :unforce_all
  defp work_of(:resource), do: :accept
  defp work_of({:accept, _edits, _edit, _forecast, _by}), do: :accept
  defp work_of({:edit, step}), do: {:edit, step}
  defp work_of(_other), do: :request

  # Each request, a host's mistake in it given back to be raised in the caller.
  def served(request, state) do
    serve(request, state)
  rescue
    error in ArgumentError -> {{:raise, error}, state}
  end

  defp serve({:get, path}, %{runtime: runtime} = state), do: {Runtime.get(runtime, path), state}
  defp serve({:get!, path}, %{runtime: runtime} = state), do: {Runtime.get!(runtime, path), state}
  defp serve(:status, state), do: {Events.status_of(state), state}

  # Decision 528 (RV-26): a subscription that takes `:retain` is sent the fresh start's
  # warning as it subscribes, `{:retain, {:warning, message}}`, while the warning stands,
  # which is the runner's life, as `status/1`'s does, before the subscription is answered;
  # once while a subscription takes `:retain`, so that subscribing again with `:retain`
  # among the kinds sends nothing more, where one that adds it hears it, one that took it
  # away by subscribing to other kinds among them, and one made after an unsubscribe is a
  # new one (decision 533: no subscriber exists before start_link/1 returns, decision 324,
  # so the start's own publishing reaches no one).
  defp serve({:subscribe, pid, kinds}, %{subscribers: subscribers} = state) do
    held = Map.get(subscribers, pid)
    Events.demonitor(held)
    Events.warned(state.retain, Events.taken?(held), :retain in kinds, pid)
    {:ok, %{state | subscribers: Map.put(subscribers, pid, {Process.monitor(pid), kinds})}}
  end

  defp serve({:unsubscribe, pid}, %{subscribers: subscribers} = state) do
    Events.demonitor(Map.get(subscribers, pid))
    {:ok, %{state | subscribers: Map.delete(subscribers, pid)}}
  end

  # Forcing (decisions 117 and 127): an input point held at a value, whatever its device
  # says, until it is unforced; each force and unforce writes the whole set to the forces
  # file before it returns, a write that fails changing nothing.
  defp serve({:force, name, value}, state) do
    Forcing.filed!(state)
    name = Forcing.by_value(name, state)
    Forcing.forcing(Forcing.input(name, state), name, value, state)
  end

  defp serve({:unforce, name}, state) do
    Forcing.filed!(state)
    name = Forcing.by_value(name, state)
    Forcing.unforcing(Forcing.input(name, state), name, state)
  end

  defp serve(:unforce_all, state) do
    Forcing.filed!(state)
    Forcing.kept(state, :clear)
  end

  # Decision 133: a restart asked while the runner runs is the host's mistake, judged as it
  # arrived (decision 354), whatever has come since.
  defp serve({:restart, _mode, :running}, _state),
    do:
      raise(
        ArgumentError,
        "the runner is running: restart/2 starts a runner again once it has tripped"
      )

  # An edit's steps (§4.11, "Edits"): accept's work is the caller's, against the resource
  # handed it with the count of steps the runner has taken, which the edit it accepted is
  # held by only where no step came between, a second accept superseding the first
  # (decision 66); each other step is taken here, between two rounds, on the edit held.
  defp serve(:resource, state),
    do: {{state.edits, state.runtime, step_time(state), state.retain != nil}, state}

  defp serve({:accept, edits, edit, forecast, by}, %{edits: edits} = state) do
    _ = Events.published(state, [{:edit, :accept, forecast}])
    {{:ok, forecast}, edit_named(%{state | edit: edit}, by)}
  end

  defp serve({:accept, _edits, _edit, _forecast, _by}, state), do: {:stale, state}

  defp serve({:edit, step}, %{edit: nil}),
    do:
      raise(
        ArgumentError,
        "the runner holds no edit: #{step}/1 is a step of the edit accept/2 accepts"
      )

  defp serve({:edit, step}, %{edit: edit} = state) when step in [:test, :untest] do
    {edit, runtime, report} = apply(Edit, step, [edit, state.runtime, step_time(state)])
    held = state.runtime
    state = edited(state, step, edit, Edit.running(edit), runtime, report)
    {{:ok, report}, stored(step, nil, held, state)}
  end

  defp serve({:edit, step}, %{edit: edit} = state) when step in [:assemble, :cancel] do
    from = Edit.stage(edit)
    {configuration, runtime, report} = apply(Edit, step, [edit, state.runtime])
    held = state.runtime
    state = edited(state, step, nil, configuration, runtime, report)
    {{:ok, report}, stored(step, from, held, state)}
  end

  # A restart reads the forces file again, as every start does (decision 127): a force it
  # cannot take is raised in the caller, the runner left tripped; a point no longer forced
  # reads its device's last value again. Since decision 353 the read is the runner's own
  # file call, limited as its writes are, since decision 400 to the write limit. It is
  # raw, so that the VM's file server, busy with every other process's calls, is not on
  # its way. Decision 390 (RV-11): a read that fails, one not made within the write limit
  # or one the file system refuses, a directory or a file it may not read in the file's
  # place, keeps the forces the runner holds, and the restart goes on, the line coming
  # back, the file it could not read reported in `status/1`, `forces_unread`, where the
  # restart answered `{:error, {:forces, :timeout}}`, or raised that the file cannot be
  # read, and left the runner tripped.
  defp serve({:restart, mode, :tripped}, state),
    do: Trip.mended(Times.clock_answer(state), mode, state)

  defp serve(other, _state),
    do:
      raise(
        ArgumentError,
        "Logex.Runner has no request #{Logex.Lexer.inspected(other)}: a runner is called through " <>
          "get/2, get!/2, status/1, subscribe/2, unsubscribe/1, force/3, unforce/2, " <>
          "unforce_all/1, accept/2, test/1, untest/1, assemble/1, cancel/1, restart/2 and " <>
          "stop/2"
      )

  # Decision 705: a tripped runner runs no period, so a step taken then writes the store,
  # of the resource as the step leaves it, synchronously and as a trip's write is made and
  # reported (Store.kept_store/2), so that what it changed, a count it newly retains among
  # it, survives a power cut; a write that fails or is cut changes neither the step, which
  # is taken, nor its answer (decision 718). A step that changes the resource writes: test,
  # untest, assemble, and a cancel from an untest, which prunes; a cancel from the accept
  # changes nothing and writes none (decision 718). While running the period writes, and a
  # step writes none; with no store there is none to write (Store.kept_store/2). Decision
  # 714: where the step stops retaining a value `held`, the resource before it, retained,
  # the store as it stands is owed a `.dropped.<n>` copy before the write
  # (Store.copy_owed/2).
  defp stored(:cancel, :accepted, _held, state), do: state

  defp stored(_step, _from, held, %{status: :tripped} = state) do
    state = Store.copy_owed(state, held)
    {_written, state} = Store.kept_store(state, state.runtime)
    state
  end

  defp stored(_step, _from, _held, state), do: state

  # A step taken: the edit held, or none once it ends, the resource the step returned,
  # which the next round runs, and, of the configuration it runs, each task's watchdog and
  # its untimed programs, which the rounds read from now on (decision 129); its points,
  # its tasks and its name no edit changes (§4.9); `{:edit, step, report}`
  # sent; and, running, the next round planned again from the last, a task whose interval
  # changed next due where decision 40 moved it, so that no round is lost or added.
  defp edited(state, step, edit, configuration, runtime, report) do
    state =
      %{
        state
        | edit: edit,
          runtime: runtime,
          edits: state.edits + 1
      }
      |> Map.merge(Schedule.timing(configuration))
      |> recounted(state.untimed)
      |> Schedule.longest()
      |> written_by(step)

    _ = Events.published(state, [{:edit, step, report}])
    replanned(state)
  end

  # Decision 517 (c), RV-21: the program the resource runs as an edit's two, the original's
  # the program the store names as the edit is accepted and the candidate's made in the
  # caller with accept's work (accepting/4), held with the edit; with no store, none.
  defp edit_named(%{retain: nil} = state, _by), do: state

  defp edit_named(%{retain: retain} = state, by),
    do: %{state | retain: %{retain | edit_by: %{original: retain.by, candidate: by}}}

  # After every step the program the resource runs, as the next write of the store names
  # it, so that a store written after a test or an assemble names the candidate and one
  # after an untest or a cancel the original, an assemble or a cancel ending the edit and
  # its two; since RV-21's review the one of the two the step leaves running, where
  # each step made the digest of the configuration it left running in the runner's
  # process, a print and an MD5 of every line of it, the rounds waiting.
  defp written_by(%{retain: nil} = state, _step), do: state

  defp written_by(%{retain: %{edit_by: by} = retain} = state, step),
    do: %{
      state
      | retain: %{retain | by: Map.fetch!(by, run_side(step)), edit_by: held_by(step, by)}
    }

  defp run_side(step) when step in [:test, :assemble], do: :candidate
  defp run_side(step) when step in [:untest, :cancel], do: :original

  defp held_by(step, by) when step in [:test, :untest], do: by
  defp held_by(step, _by) when step in [:assemble, :cancel], do: nil

  # Decision 396 (RV-11's review): the share's count is of the continuous task's rounds,
  # or with no untimed program of the periodic rounds whole, so a step that adds the
  # first untimed program or takes away the last begins it again, the rounds it counted
  # being of the other kind: a plant of timed rounds alone edited to add a continuous
  # program is served its first slot C ms of the continuous task's rounds after the
  # step, as before decision 396 (decision 442: as built), and closes a slot left open.
  defp recounted(%{untimed: same} = state, same), do: state
  defp recounted(state, _was), do: %{state | used: 0, slot_open: false}

  # Decision 139: a switch's time, decision 40's `now`, is the step's on the runner's clock,
  # the time since the last round, so that a cut served long after it is counted from the
  # edit, and none while tripped, the clock not counting the time it is stopped.
  defp step_time(%{status: :running, anchor: anchor, logical: logical} = state),
    do: max(Times.now(state) - anchor - logical, 0)

  defp step_time(_tripped), do: 0

  defp replanned(%{status: :running, last: {start, finish, again}} = state),
    do: Schedule.planned(state, start, finish, state.untimed or again)

  defp replanned(state), do: state

  def stage(nil), do: nil
  def stage(edit), do: Edit.stage(edit)
end
