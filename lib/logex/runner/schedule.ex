defmodule Logex.Runner.Schedule do
  @moduledoc false

  # Decision 515 (d), RV-25: when the runner does what. Internal.
  # Its tasks' timing and watchdogs, the next round's time and its timer, the share of the
  # time kept for requests and the store's period (decisions 121 and 122), and the refresh
  # each device is given.

  alias Logex.{Configuration, Runtime}
  alias Logex.Runner.{Device, Requests, Store, Times}

  # What the rounds' timing reads, once a configuration (decisions 108, 122 and 123):
  # whether it has untimed programs, which run under the continuous task's name, or
  # `:none` where none is declared, `continuous`, nil for none; the share's slots, C ms of
  # rounds and S ms of the runner's own work; the triggers logic writes, each event task's
  # single that is no input point, at their values as the first round finds them; and the
  # count the share keeps, the requests waiting for it, the subscribers with the kinds of
  # event each named, the next round, the one wake, each task's longest run, the latest
  # wake and the longest wait between two refreshes.
  def scheduling(%{configuration: configuration} = state, %Configuration{tasks: tasks}) do
    state
    |> Map.put(:longest, %{})
    |> Map.merge(timing(configuration))
    |> Map.merge(%{
      slots: slots(state.overhead),
      logic:
        Map.new(
          for(
            %Configuration.Task{single: single} <- tasks,
            single != nil,
            not MapSet.member?(state.triggers, single),
            do: {single, Runtime.get!(state.runtime, single)}
          )
        ),
      used: 0,
      slot_open: false,
      restarts: 0,
      status: :running,
      trip: nil,
      queue: :queue.new(),
      subscribers: %{},
      next_round: nil,
      wake: nil,
      token: 0,
      refreshed: state.anchor,
      refresh_gap: 0,
      latest_wake: 0,
      turn: nil,
      last: nil,
      edit: nil,
      edits: 0
    })
    |> longest()
  end

  # What the rounds' timing reads of the configuration the resource runs, at the start and
  # again after each step of an edit: whether it has untimed programs, which run under
  # the continuous task's name, or `:none` where none is declared, `continuous`, nil for
  # none; and each task's watchdog (decisions 111 and 129).
  def timing(%Configuration{tasks: tasks, instances: instances} = configuration) do
    named = Enum.find_value(tasks, :none, &continuous_name/1)
    timed = for %Configuration.Task{continuous: false, name: name} <- tasks, do: name
    untimed = Enum.any?(instances, &(&1.task not in timed))

    %{
      untimed: untimed,
      continuous: continuous(untimed, named),
      watchdogs: watchdogs(configuration)
    }
  end

  # Each task's longest run, 0 for one not yet timed, those timed before an edit's step
  # kept.
  def longest(%{configuration: %Configuration{tasks: tasks}, continuous: continuous} = state),
    do: %{
      state
      | longest:
          Map.merge(
            Map.new(
              for(%Configuration.Task{name: name} <- tasks, do: name) ++ List.wrap(continuous),
              &{&1, 0}
            ),
            state.longest
          )
    }

  # A continuous line that runs no instance times no round: its watchdog then times
  # nothing (decision 111), and a round of timed tasks alone is no round of its.
  defp continuous_name(%Configuration.Task{continuous: true, name: name}), do: name
  defp continuous_name(%Configuration.Task{}), do: nil

  defp continuous(false, _named), do: nil
  defp continuous(true, named), do: named

  # The conventional table's slots for a share of p percent: C = max(1, round((100 - p) /
  # p)) ms of the continuous task's rounds, then up to S = max(1, round(p / (100 - p))) ms
  # of the runner's own work, 4 and 1 at 20% (decision 122).
  defp slots(p), do: {max(1, round((100 - p) / p)), max(1, round(p / (100 - p)))}

  # Decision 122's slots: after C ms of the continuous task's rounds, at the end of the
  # round that completes them, the runner serves its own work for up to S ms, each request
  # whole, before the next round, and goes back to rounds at once where none waits; so on
  # the manual clock a slot comes in the advance that runs that round, never at a later one
  # (decision 131). A configuration with no untimed program served its requests whenever
  # it waited (decision 108); since decision 396 it is served so while no round is due,
  # and in the slot after C ms of its periodic rounds (below).
  def slot(%{untimed: true, used: used, slots: {c, s}, retain: nil} = state) when used >= c do
    state = refresh(state, :idle)
    %{popped(:queue.out(state.queue), Times.now(state) + s, opened(state)) | used: 0}
  end

  # M6-6: a runner given a store takes a period due out first in the slot, out of its S ms.
  def slot(%{untimed: true, used: used, slots: {c, s}} = state) when used >= c do
    state = refresh(state, :idle)
    now = Times.now(state)
    %{popped(:queue.out(state.queue), now + s, Store.period(opened(state), now)) | used: 0}
  end

  # Decision 396 (RV-11): with no untimed program the periodic rounds are the share's
  # count, each whole, so that the slot comes at the end of the round that completes C ms
  # of them, as the continuous task's does, and a plant whose rounds outrun their periods,
  # each due again at once, leaves the host's requests their S ms, never none and never
  # more (decision 442). A slot with no request waiting refreshes nothing and stays open
  # (opened/1): the requests that come while no round is due are served at once, and the
  # rest after the round that was due (freely/1), or at once where a slot is open.
  def slot(%{untimed: false, used: used, slots: {c, s}, queue: queue} = state)
      when used >= c,
      do: %{periodic_slot(:queue.is_empty(queue), s, state) | used: 0}

  def slot(state), do: state

  # Decision 442 (RV-16): a slot that finds nothing queued stays open until a request
  # takes it, so that a poller whose next call is still on its way as the round ends, sent
  # once its last was answered, is served at once as it comes, though a round be owed
  # (requested/3), where the slot was gone and the poller served every other slot; a slot
  # that finds requests queued serves them as ever, and closes. The count still begins
  # again at the slot (decision 471), so the share still holds requests to one a slot: the
  # next comes C ms of rounds on, whether or not a request took the open one, and with it
  # a queue that is empty again opens it again.
  defp opened(state), do: %{state | slot_open: :queue.is_empty(state.queue)}

  defp periodic_slot(true, _s, state), do: %{state | slot_open: true}

  defp periodic_slot(false, s, state) do
    state = refresh(state, :idle)
    popped(:queue.out(state.queue), Times.now(state) + s, state)
  end

  # Requests served while the time lasts, each whole, so the last may run over: up to a
  # slot's end, its first served whatever the time, or, after a round, in the rest of a
  # millisecond no round wants.
  defp serving(state, until), do: serve_next(Times.now(state) < until, until, state)

  defp serve_next(false, _until, state), do: state
  defp serve_next(true, until, state), do: popped(:queue.out(state.queue), until, state)

  defp popped({:empty, _queue}, _until, state), do: state

  defp popped({{:value, request}, queue}, until, state),
    do: going_on(Requests.answered(request, %{state | queue: queue}), until)

  # A request served may be an edit's step that leaves the configuration with no untimed
  # program, which no slot of the continuous task's comes for again: the requests that
  # waited behind it are then served in order as every request is from now on (decision
  # 108), at once where no round is due and, since decision 396, on to the slot's end, and
  # after it while no round is due (freely/1), where one is.
  defp going_on(%{untimed: false, next_round: nil} = state, _until), do: freely(state)
  defp going_on(state, until), do: serving(state, until)

  # A round is owed where the configuration has untimed programs and its time has come: a
  # host's request then waits for the share's slot. Decision 396 (RV-11): and with none,
  # where a periodic round's due time has come: the request then waits for that round,
  # which runs at its wake, and is served after it while no round is due (freely/1), so
  # that a host's requests are held to their share against a due periodic round as
  # against the continuous task, the time no due round needs, where a tight loop of
  # requests was served ahead of a due round with no bound and made a 10 ms task late
  # (c1-runner-rounds-2); on the manual clock the round comes in the advance that delivers
  # its wake, as an owed round's slot does (decision 131), the request that finds it due
  # waiting for that advance rather than running it (decision 444). Since
  # decision 396 it reads the clock at every request of a plant with a periodic task,
  # where it read none with no untimed program, and a request served at once is
  # refreshed at that reading (requested/3), so that it costs no reading more.
  def owed(%{next_round: at} = state) when at != nil, do: owed_at(Times.now(state), at)
  def owed(_state), do: :free

  defp owed_at(now, at) when now >= at, do: :owed
  defp owed_at(now, _at), do: {:free, now}

  # The next round: at the millisecond after the one this round began in, or at once where
  # it took a millisecond or more, while untimed programs exist or logic changed a trigger
  # (decisions 122 and 123); at the next periodic due time, on the runner's clock, which
  # counts from `anchor` (§4.11); the earlier, a wake either way.
  def planned(%{retain: nil} = state, start, finish, again) do
    next =
      earliest(
        back_to_back(again, start, finish),
        due(Runtime.next_due_in(state.runtime), state)
      )

    scheduled(%{state | next_round: next})
  end

  # M6-6: a runner given a store and no untimed program takes a period due out first, its
  # round's outputs written (see after_round/2).
  def planned(state, start, finish, again) do
    state = Store.after_round(state, finish)

    next =
      earliest(
        back_to_back(again, start, finish),
        due(Runtime.next_due_in(state.runtime), state)
      )

    scheduled(%{state | next_round: next})
  end

  defp back_to_back(false, _start, _finish), do: nil
  defp back_to_back(true, start, finish) when finish > start, do: finish
  defp back_to_back(true, start, _finish), do: start + 1

  defp due(:infinity, _state), do: nil
  defp due(ms, %{anchor: anchor, logical: logical}), do: anchor + logical + ms

  def earliest(nil, at), do: at
  def earliest(at, nil), do: at
  def earliest(one, other), do: min(one, other)

  # The one wake: the next round, or sooner the refresh a wait makes a poll period after
  # the last, its token making any earlier wake stale.
  # A trip cancels the wake and stops scheduling (decision 113): work that tripped the
  # runner on its way to scheduling the next wake, the period's hand-off past the idle
  # watchdog after a round (RV-6), schedules none.
  def scheduled(%{status: :tripped} = state), do: state

  def scheduled(%{clock: {module, clock}, token: token} = state) do
    cancel(state.wake, state.clock)

    at =
      Store.soonest(state.next_round, state.refreshed + state.poll, state.retain, state.untimed)

    token = token + 1

    %{
      state
      | token: token,
        wake:
          {Times.clocked(fn ->
             module.wake_at(clock, self(), {Logex.Runner, :wake, token}, at)
           end), token, at}
    }
  end

  def cancel(nil, _clock), do: :ok

  def cancel({timer, _token, _at}, {module, clock}),
    do: Times.clocked(fn -> module.cancel(clock, timer) end)

  # The requests that waited, served while no round is owed, every device refreshed first
  # where one waits, as before any of the runner's own work (decision 125).
  def freely(%{untimed: true, next_round: at, queue: queue} = state),
    do: free(:queue.is_empty(queue) or Times.now(state) >= at, at, state)

  # With no untimed program no round is owed but for a due time, so every request that
  # waited is served, in order, one an edit's step left waiting for a slot that no longer
  # comes among them (decision 108), and since decision 396 (RV-11) while no periodic
  # round is due, each whole, the rest waiting for the round that is due and served after
  # it: the time no due round needs.
  def freely(%{untimed: false, next_round: nil, queue: queue} = state),
    do: free(:queue.is_empty(queue), nil, state)

  def freely(%{untimed: false, next_round: at, queue: queue} = state),
    do: free(:queue.is_empty(queue) or Times.now(state) >= at, at, state)

  defp free(true, _at, state), do: state
  defp free(false, nil, state), do: released(refresh(state, :idle))
  defp free(false, at, state), do: serving(refresh(state, :idle), at)

  # Each served, the next where one waits: a step that brings an untimed program back
  # puts the rest under the share's slots again.
  defp released(state) do
    {{:value, request}, queue} = :queue.out(state.queue)
    freely(Requests.answered(request, %{state | queue: queue}))
  end

  def watchdog(task, %{watchdogs: watchdogs}), do: Map.fetch!(watchdogs, task)

  # Each task's watchdog by its name, the one rule's (decision 110), read once a
  # configuration; the untimed instances' under the continuous task's name, or `:none`
  # where none is declared, 500 ms then (decision 111).
  defp watchdogs(%Configuration{tasks: tasks}),
    do:
      Map.new(
        [%Configuration.Task{name: :none, continuous: true} | tasks],
        &{&1.name, Configuration.watchdog(&1)}
      )

  # Every device refreshed, without a wait, carrying its deadline: a step's, or `:idle`'s,
  # the idle watchdog and a poll period from now (decisions 125 and 128); the longest wait
  # between two refreshes kept for the status.
  def refresh(state, :idle), do: refresh(state, Times.now(state), state.idle)

  # Every device refreshed at `at`, its deadline `span` and a poll period on: a step's
  # watchdog from its start, or the idle watchdog from now (decisions 125 and 128).
  def refresh(%{status: :tripped} = state, _at, _span), do: state

  def refresh(%{devices: devices, refreshed: last} = state, at, span) do
    deadline = at + span + state.poll
    Enum.each(devices, fn {_name, pid, _points} -> Device.refresh(pid, deadline, at) end)
    now = Times.now(state)
    %{state | refreshed: now, deadline: deadline, refresh_gap: max(state.refresh_gap, now - last)}
  end
end
