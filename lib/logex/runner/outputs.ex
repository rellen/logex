defmodule Logex.Runner.Outputs do
  @moduledoc false

  # Decision 515 (d), RV-25: a round's outputs written to the devices. Internal.
  # Each device written within what is left of its step's deadline, the heartbeat renewed
  # as the writes go, and a device that fails or does not answer taken down (decisions 125,
  # 348 and 470).

  alias Logex.Runner.{Device, Devices, Times}

  defp reached(%{in_round: [{:reached, outputs, devices} | events]} = state, name),
    do: %{state | in_round: [{:reached, outputs, [name | devices]} | events]}

  # Each device whose outputs changed written, in device-name order, its answer awaited
  # within a deadline of its own, the idle watchdog and a poll period from the start of
  # its own write (decision 348): a write that fails, or answers late, is an I/O fault,
  # and the devices after it are not written (decision 114).
  def written(%{devices: devices} = state, outputs),
    do:
      Enum.reduce_while(devices, {:ok, state}, fn device, {:ok, state} ->
        write(device, state, outputs)
      end)

  # Decision 474 (RV-18): the writes' reach begun, `{:reached, outputs, []}` at the head of
  # `in_round`, once the refresh before them has read the clock.
  def reaching(state, outputs),
    do: %{state | in_round: [{:reached, outputs, []} | state.in_round]}

  defp write({name, pid, _points}, state, outputs) do
    values =
      Map.new(Map.fetch!(state.outputs, name), fn {address, global} ->
        {address, Map.fetch!(outputs, global)}
      end)

    wrote(
      map_size(values) > 0 and Map.get(state.written, name) != values,
      name,
      pid,
      values,
      state
    )
  end

  defp wrote(false, name, _pid, _values, state), do: {:cont, {:ok, reached(state, name)}}

  # Decision 348: each device's write has the idle watchdog and a poll period from its own
  # start, on the runner's clock, and as long in real time, so that a device written after
  # a slow one that answered in time is not cut short by it. Where the clock has moved
  # since the refresh before the writes, so that the deadline it carried comes sooner than
  # that, every device is renewed first, at the write's start: the one written hears its
  # own deadline, and those written after it or not at all hear the runner well while it
  # waits on a slow device in time. A write in the millisecond of the last refresh needs
  # none, its deadline that refresh's. Since RV-4's review the renewal is one shared
  # write every device reads (renew/2), where a refresh sent to every device at every
  # write made a round's cost the square of its devices wherever writes take time.
  defp wrote(true, name, pid, values, state) do
    begun = Times.now(state)
    state = renewed(begun + state.idle + state.poll > state.deadline, begun, state)
    answer = Devices.asked(pid, &Device.write(&1, values, &2), max(state.deadline - begun, 0))
    state = took_write(answer, name, state)
    in_time(answer, Times.now(state), name, pid, values, state)
  end

  # Decision 474 (RV-18): a device that answered its write took the round's outputs, in the
  # writes' reach before the clock is read after it, so that a reading found wrong there
  # publishes them with the round.
  defp took_write(:ok, name, state), do: reached(state, name)
  defp took_write(_failed, _name, state), do: state

  defp renewed(true, begun, state), do: renew(state, begun)
  defp renewed(false, _begun, state), do: state

  # Every device's deadline the idle watchdog and a poll period from `at`, by the shared
  # write each device reads at its wake and its poll, the deadline written before the time
  # (`Logex.Runner.Device`): the runner's wait between two refreshes counts it as one.
  defp renew(%{beat: beat, refreshed: last} = state, at) do
    deadline = at + state.idle + state.poll
    :atomics.put(beat, 1, deadline)
    :atomics.put(beat, 2, at)
    %{state | refreshed: at, deadline: deadline, refresh_gap: max(state.refresh_gap, at - last)}
  end

  # A write answered in time: the device is back from its adapter, heard then.
  defp in_time(:ok, answered, name, _pid, values, %{deadline: deadline} = state)
       when answered < deadline,
       do:
         {:cont,
          {:ok,
           %{
             state
             | written: Map.put(state.written, name, values),
               heard: Map.put(state.heard, name, answered)
           }}}

  # One that answered after its own deadline on the runner's clock, a time that passed in
  # its write on the manual clock, answered all the same, so it is no hung device: it is
  # `:timeout`, and the trip's zero writes it its 0 as it does every device that answers,
  # each device's zero its own call with its own time to answer. One that did not answer
  # within its own deadline in real time was killed, as one gone down is lost, and the
  # trip's zero finds it down; since decision 348 that is only ever the device whose own
  # write was slow, every device written before it having answered in time and every one
  # after it not written, so each of them takes the trip's 0.
  defp in_time(:ok, _late, name, _pid, _values, state),
    do: {:halt, {:trip, {:io, name, :timeout}, state}}

  # Decision 394 (RV-11's review): a device that went down as its own read of the clock
  # gave no time, found so by the write, trips the runner naming the clock, as its exit
  # does (exited/4): one down inside the write by its reason, and one down before it, the
  # write told only that it is gone, by its exit's, which waits in the mailbox and is
  # taken here, and since decision 600 (RV-34) an exit for any other reason too, its reason
  # the trip's. So the trip names the clock whichever of the device's write and its poll
  # comes first in a millisecond, where a write first named the device gone down.
  defp in_time({:error, {:down, :noproc}}, _answered, name, pid, _values, state),
    do: downed(exit_of(pid), name, state)

  defp in_time({:error, {:down, reason}}, _answered, name, _pid, _values, state),
    do: downed(reason, name, state)

  defp in_time({:error, cause}, _answered, name, _pid, _values, state),
    do: {:halt, {:trip, {:io, name, cause}, state}}

  defp downed({:shutdown, {:clock, {kind, _} = cause}}, name, state)
       when kind in [:now_ms, :wall_ms],
       do: {:halt, {:trip, {:clock, cause}, Devices.went_down(name, state)}}

  defp downed(reason, name, state), do: {:halt, {:trip, {:io, name, {:down, reason}}, state}}

  # Decision 600 (RV-34): the device's exit taken whatever its reason, so that a helper its
  # adapter linked, which ended and took the device down with its reason, a helper of
  # init/3's ended while init/3 ran among them, is named by that reason, as `Logex.IO` has
  # it, `{:io, device, {:down, reason}}`, where only a clock's was taken and the trip read
  # `{:down, :noproc}`; `:noproc` where no exit waits, the device gone before the runner
  # could know why.
  defp exit_of(pid) do
    receive do
      {:EXIT, ^pid, reason} -> reason
    after
      0 -> :noproc
    end
  end
end
