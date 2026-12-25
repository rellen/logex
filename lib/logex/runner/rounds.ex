defmodule Logex.Runner.Rounds do
  @moduledoc false

  # Decision 515 (d), RV-25: a round. Internal.
  # A wake that makes a round where one is due: the notices waiting taken first, the inputs
  # taken, each step run and its outputs delivered, the watchdogs held to, and the round's
  # events published (decisions 108 to 111 and 441).

  import Logex.Runner.Trip, only: [notice?: 5]

  alias Logex.{Fault, Runtime}
  alias Logex.Runner.{Device, Devices, Events, Outputs, Schedule, Store, Times, Trip}

  # A wake: a round where one is due, and otherwise the refresh a wait makes at least once
  # a poll period. How late it came is seen by the look for a device not heard that both
  # make (overdue/2).
  def woken(state), do: wake(due?(state.next_round, Times.now(state)), state)

  defp due?(nil, _now), do: false
  defp due?(at, now), do: now >= at

  defp wake(true, state), do: rounded(state)

  defp wake(false, %{retain: nil} = state),
    do: Trip.heard_from(Trip.silent(state), &Schedule.scheduled(Schedule.refresh(&1, :idle)))

  defp wake(false, state),
    do:
      Trip.heard_from(
        Trip.silent(state),
        &Schedule.scheduled(Store.waited(Schedule.refresh(&1, :idle)))
      )

  # One round: the inputs taken, each step of the cycle run and timed, every device
  # refreshed before each with that step's deadline, its task's watchdog and a poll period
  # from the step's start, and before the write with the idle watchdog's, and each device
  # whose outputs changed written, in device-name order, its answer awaited (decisions
  # 118, 125 and 128). Then the share's count, the next round planned, and the requests
  # that waited served in the rest of the millisecond. A tripped runner runs none
  # (decision 113); an exception out of the core, the cycle's steps, trips it
  # `{:internal, message}`, the resource kept as the last step that finished left it.
  def rounded(%{status: :tripped} = state), do: state

  # A device's notice that came while the runner was stuck is taken first, so that a
  # runner that comes back after its devices latched trips before it runs anything.
  def rounded(state) do
    receive do
      {Device, pid, restarts, at, {kind, name, _}} = notice
      when notice?(pid, restarts, at, kind, name) ->
        rounded(Trip.noticed([notice], state))
    after
      0 -> in_round(state)
    end
  end

  # Decision 441 (RV-16): a round whose reading of the clock is found wrong (decision 394)
  # stops there, nothing written after the reading, and trips naming the clock, so that,
  # for a reading before its writes, the trip's 0 is the first the devices are given after
  # it, as a Logix major fault stops the logic at once, where the round ran on as if no
  # time had passed and wrote its outputs before the trip zeroed them; a reading at a
  # write or at the round's end comes once some devices, or all, have the round's outputs
  # (decision 470), and since decision 474 (RV-18) publishes them in its round's event. A
  # round is so from its look for a device not heard, as it begins, to its plan of the
  # next, every reading of the runner's clock in it, its start's, which gives the timers
  # their `now`, each step's, each write's, its end's and the period's wall clock with no
  # untimed program: the reading is thrown with the state as it found it (whole/2,
  # period_stamped/3), `in_round` holding the events of the steps run so far, newest
  # first, and the trip is made from that state here, the round published as far as it
  # ran, as any round a trip stops is, its steps' runs kept in the resource (decision
  # 469); a device's own reading gone wrong, its exit waiting as the round comes to its
  # writes, stops it there too (unwritten/3). Outside a round `in_round` is nil and a
  # reading gone wrong is decision 394's, the work in hand finished and the trip taken as
  # the runner next takes a message.
  defp in_round(state) do
    Trip.heard_from(Trip.silent(%{state | in_round: []}), &a_round(%{&1 | in_round: []}))
  catch
    {Logex.Runner, :clock, cause, at} ->
      _ = Events.published(at, cut_round(at.in_round, at))
      Trip.tripped(%{at | in_round: nil}, {:clock, cause})
  end

  # Decision 474 (RV-18): a round cut once its writes have begun, by a reading of the clock
  # found wrong at or after a device's write or at its end (decision 441) or by a device's
  # write that fails, publishes its own event, `{:round, now, outputs}`, with the output
  # points of every device its writes reached, each written or holding them already, in
  # device-name order up to the cut, so that a log or an HMI that follows the rounds
  # matches the plant, where it published none though the devices took its outputs; one cut
  # before any device was reached publishes none. `in_round` holds the writes' reach at
  # its head, `{:reached, outputs, devices}`, from the refresh before the writes on.
  defp cut_round([{:reached, _outputs, []} | events], _state), do: Enum.reverse(events)

  defp cut_round([{:reached, outputs, devices} | events], state),
    do: Enum.reverse(events, [{:round, state.logical, reached_outputs(outputs, devices, state)}])

  defp cut_round(events, _state), do: Enum.reverse(events)

  defp reached_outputs(outputs, devices, state),
    do:
      Map.take(
        outputs,
        for(
          device <- devices,
          {_address, global} <- Map.fetch!(state.outputs, device),
          do: global
        )
      )

  defp a_round(%{anchor: anchor, logical: logical} = state) do
    start = Times.now(state)
    elapsed = max(start - anchor - logical, 0)
    steps = state.steps

    begun(
      core(fn -> steps.cycle_steps(state.runtime, elapsed, inputs(state)) end),
      start,
      elapsed,
      state
    )
  end

  # A round's inputs: the devices' changes since the last, and every force merged over
  # them, after the input latch, so that a forced input holds against its device (§5,
  # decision 117).
  defp inputs(%{pending: pending, forces: forces}), do: Map.merge(pending, forces)

  defp begun({:internal, _message} = reason, _start, _elapsed, state),
    do: Trip.tripped(state, reason)

  # The resource's clock has moved on and its image taken the inputs, so `logical` and
  # `pending` follow it whatever the round's end.
  defp begun({:ok, {runtime, steps}}, start, elapsed, state) do
    state = %{state | runtime: runtime, logical: state.logical + elapsed, pending: %{}}

    steps
    |> Enum.reduce_while({:ok, state, 0, [], []}, &stepped/2)
    |> computed(start)
  end

  defp stepped({kind, task, _run} = step, {:ok, state, timed, events, times}) do
    begun = Times.now(state)
    state = Schedule.refresh(state, begun, Schedule.watchdog(task, state))
    steps = state.steps

    stepped(
      core(fn -> steps.cycle_step(state.runtime, step) end),
      kind,
      task,
      begun,
      {state, timed, events, times}
    )
  end

  defp stepped({:internal, _message} = reason, _kind, _task, _begun, {state, _, events, _}),
    do: {:halt, {:trip, reason, state, events}}

  # A step that ran, timed and checked: a timed task's run that outlasts its watchdog trips
  # before the round's write, naming it (decision 110); the continuous task's programs are
  # its round's, checked as the round ends (decision 111). Since M5-9 a step whose run met a
  # major fault trips at its end, before the round's write and before any later step of
  # the round, naming the first, `{:fault, task, instance, fault}` (decisions 153 and 160),
  # the step's own run having scanned every instance it holds; a step that met one and
  # outlasted its watchdog too is tripped for the fault, which came first (decision 211).
  defp stepped({:ok, {runtime, ran}}, kind, task, begun, {state, timed, events, times}) do
    events = Enum.reverse(ran, events)
    state = %{state | runtime: runtime, in_round: events}
    ended = Times.now(state)
    took = ended - begun
    state = long_step(took, ended, ran(state, task, took))
    limit = Schedule.watchdog(task, state)

    checked(
      major(ran),
      kind == :timed and took > limit,
      {:watchdog, {:task, task, took, limit}},
      {:ok, state, timed + timed(kind, took), events, [{task, took} | times]}
    )
  end

  # Decision 486 (RV-18): a step that runs past the idle watchdog gives the devices a turn
  # from its end (decision 492: the step's end, where the next round's look would spare a
  # device longer after a step followed by others), a poll period, as a late look does
  # (turned/3), within decision 484's cap: the machine that kept the runner in its step
  # so long may not have run its devices either, so the next round's look judges none
  # within a poll period of the step's end but one unheard past the cap, and a device's
  # word taken after the step counts as heard no earlier than its end (notice/2), where
  # only a late look gave a turn and the next round's look tripped a healthy panel the
  # host had starved beside the step.
  defp long_step(took, ended, %{idle: idle} = state) when took > idle, do: %{state | turn: ended}
  defp long_step(_took, _ended, state), do: state

  defp checked(nil, over, reason, acc), do: checked(over, reason, acc)
  defp checked(fault, _over, _reason, acc), do: checked(true, fault, acc)

  # The first major fault among a step's events, as the trip's reason, or nil.
  defp major([]), do: nil
  defp major([{:fault, _task, _instance, %Fault{severity: :major}} = fault | _events]), do: fault
  defp major([_event | events]), do: major(events)

  defp checked(false, _reason, acc), do: {:cont, acc}

  defp checked(true, reason, {:ok, state, _timed, events, _times}),
    do: {:halt, {:trip, reason, state, events}}

  # A round that tripped is published as far as it ran, and then its trip; one whose
  # steps all ran is timed against the continuous task's watchdog, from its start to the
  # end of its last program's scan, the timed tasks' runs in it included, its trip naming
  # each step with its time (decisions 111 and 126), and its outputs computed and written.
  defp computed({:trip, reason, state, events}, _start) do
    _ = Events.published(state, Enum.reverse(events))
    Trip.tripped(state, reason)
  end

  defp computed({:ok, state, timed, events, times}, start) do
    took = Times.now(state) - start
    state = ran(state, state.continuous, took)
    over(round_over(state.continuous, took, times, state), {state, timed, events}, start)
  end

  defp round_over(nil, _took, _times, _state), do: nil

  defp round_over(task, took, times, state),
    do: round_over(took > Schedule.watchdog(task, state), task, took, times, state)

  defp round_over(false, _task, _took, _times, _state), do: nil

  defp round_over(true, task, took, times, state),
    do: {:watchdog, {:round, task, took, Schedule.watchdog(task, state), Enum.reverse(times)}}

  defp over(nil, {state, timed, events}, start) do
    steps = state.steps
    outputs(core(fn -> steps.cycle_outputs(state.runtime) end), start, timed, events, state)
  end

  defp over(reason, {state, _timed, events}, _start),
    do: computed({:trip, reason, state, events}, nil)

  defp outputs({:internal, _message} = reason, _start, _timed, events, state),
    do: computed({:trip, reason, state, events}, nil)

  defp outputs({:ok, outputs}, start, timed, events, state),
    do: delivered(unwritten(device_clock(), outputs, state), outputs, start, timed, events)

  # Decision 441 (RV-16): a device gone down by its own read of a bad clock, its exit
  # waiting in the mailbox as the round comes to its writes, stops the round there,
  # nothing written, the trip naming the clock (decision 394), as the runner's own reading
  # does; one that goes down while the round writes is found so by its write, the devices
  # after it not written. Any other device's notice or exit is taken after the round, as
  # ever.
  defp unwritten(nil, outputs, state),
    do: Outputs.written(Outputs.reaching(Schedule.refresh(state, :idle), outputs), outputs)

  defp unwritten({pid, cause}, outputs, state),
    do: device_clocked(Devices.device_of(pid, state), cause, outputs, state)

  defp device_clocked(nil, _cause, outputs, state),
    do: unwritten(device_clock(), outputs, state)

  defp device_clocked(name, cause, _outputs, state),
    do: {:trip, {:clock, cause}, Devices.went_down(name, state)}

  defp device_clock do
    receive do
      {:EXIT, pid, {:shutdown, {:clock, {kind, _answer} = cause}}}
      when kind in [:now_ms, :wall_ms] ->
        {pid, cause}
    after
      0 -> nil
    end
  end

  # Decision 474 (RV-18): a device's write that fails publishes the round as far as its
  # writes reached (cut_round/2) and then its trip (decision 497: the record names a cut
  # "wherever any device was written", which a failing write's round is read to be).
  defp delivered({:trip, reason, %{in_round: [{:reached, _, _} | _]} = state}, _, _, _, _) do
    _ = Events.published(state, cut_round(state.in_round, state))
    Trip.tripped(state, reason)
  end

  defp delivered({:trip, reason, state}, _outputs, _start, _timed, events),
    do: computed({:trip, reason, state, events}, nil)

  defp delivered({:ok, state}, outputs, start, timed, events) do
    finish = Times.now(state)
    {logic, again} = logic(state)

    state = %{
      state
      | rounds: state.rounds + 1,
        logic: logic,
        used: used(state, finish - start, timed),
        last: {start, finish, again},
        looked: finish
    }

    _ = Events.published(state, Enum.reverse(events, [{:round, state.logical, outputs}]))

    %{state | in_round: []}
    |> Schedule.planned(start, finish, state.untimed or again)
    |> Map.put(:in_round, nil)
    |> Schedule.slot()
    |> Schedule.freely()
  end

  # The core called, an exception out of it given back as the trip it causes: it cannot
  # happen through the host contract, so tripping rather than crashing keeps the state for
  # diagnosis, and zeroes the outputs either way (§4.11).
  defp core(fun) do
    {:ok, fun.()}
  rescue
    exception -> {:internal, Exception.message(exception)}
  catch
    kind, reason -> {:internal, Exception.format_banner(kind, reason)}
  end

  defp timed(:timed, took), do: took
  defp timed(:untimed, _took), do: 0

  # Each task's longest run, a timed task's step and the continuous task's round.
  defp ran(state, nil, _took), do: state

  defp ran(state, task, took),
    do: %{state | longest: Map.update!(state.longest, task, &max(&1, took))}

  # The share's count: a round of the continuous task's from its start to its end, a
  # millisecond at least, the timed tasks' runs in it left out (decision 122); and since
  # decision 396 (RV-11), with no untimed program, a round whole, its timed tasks' runs
  # being all it runs, so that the share holds against a due periodic round as against
  # the continuous task (decision 442: the count as built).
  defp used(%{untimed: true, used: used}, took, timed), do: used + max(took - timed, 1)
  defp used(%{used: used}, took, _timed), do: used + max(took, 1)

  # A trigger logic writes, an event task's single that is no input point: one that a round
  # changed makes the next round at the next millisecond (decision 123).
  defp logic(%{logic: logic, runtime: runtime}) do
    now = Map.new(logic, fn {name, _value} -> {name, Runtime.get!(runtime, name)} end)
    {now, now != logic}
  end
end
