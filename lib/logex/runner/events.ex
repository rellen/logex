defmodule Logex.Runner.Events do
  @moduledoc false

  # Decision 515 (d), RV-25: what a runner tells its host. Internal.
  # The events sent to the subscribers, each `{Logex.Runner, runner, event}`, a
  # subscription's warning, and `status/1`'s map.

  alias Logex.Runtime
  alias Logex.Runner.{Requests, Schedule, Store}

  def demonitor(nil), do: :ok
  def demonitor({ref, _kinds}), do: Process.demonitor(ref, [:flush])

  # Decision 440 (RV-16): `forces_unread` and `forces_unknown` always in the report, nil
  # where nothing stands, since decision 600 (RV-34) `forces_unknown` [], as decision 412
  # has the store's `copy`, where each was a key only while it stood.
  def status_of(state),
    do: %{
      status: state.status,
      now: state.logical,
      rounds: state.rounds,
      trip: state.trip,
      overlaps: Runtime.overlaps(state.runtime),
      forces: state.forces,
      forces_unread: state.forces_unread,
      forces_unknown: state.forces_unknown,
      forcing: forcing_of(state.writing),
      edit: Requests.stage(state.edit),
      runs:
        Map.new(state.longest, fn {task, ms} -> {task, {ms, Schedule.watchdog(task, state)}} end),
      latest_wake: state.latest_wake,
      refresh_gap: state.refresh_gap,
      unzeroed: Enum.sort(state.unzeroed),
      retain: Store.shown_store(state.retain)
    }

  # Decision 466 (RV-18): the set the write of the forces file that is out holds, the
  # runner's set as it will be once that write lands, nil where none is out.
  defp forcing_of(nil), do: nil
  defp forcing_of(%{forces: forces}), do: forces

  # Decision 528 (RV-26): the warning sent to a subscription taking `:retain` that did not
  # take it before (serve/2's `:subscribe`).
  def warned(%{warning: message}, false, true, pid) when is_binary(message),
    do: send(pid, {Logex.Runner, self(), {:retain, {:warning, message}}})

  def warned(_retain, _taken, _takes, _pid), do: :ok

  def taken?({_ref, kinds}), do: :retain in kinds
  def taken?(nil), do: false

  # Each event of a kind its subscriber named, sent, never awaited: what it gives, the
  # messages sent, is no answer, and each call drops it (decision 550).
  def published(%{subscribers: subscribers}, events),
    do:
      for(
        {pid, {_ref, kinds}} <- subscribers,
        event <- events,
        elem(event, 0) in kinds,
        do: send(pid, {Logex.Runner, self(), event})
      )
end
