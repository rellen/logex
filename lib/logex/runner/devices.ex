defmodule Logex.Runner.Devices do
  @moduledoc false

  # Decision 515 (d), RV-25: the runner's side of its devices. Internal; each device's
  # process is `Logex.Runner.Device`.
  # Opening and first reads, the changes a device passes on checked before they are taken,
  # a device's process gone down, and a call made of every device still up (decisions 114,
  # 120 and 143).

  alias Logex.Declarations
  alias Logex.Runner.{Device, Forcing, Rounds, Start, Trip}

  # Each device opened in device-name order, its process linked to the runner, and read
  # once; the first that cannot be opened closes every one opened before it.
  # Decision 398 (RV-11): each device's opening limited by its own `open:`, where every
  # device call was limited by the idle watchdog and a poll period (decision 128): no
  # device's heartbeat is at stake while one opens, none having heard a deadline yet.
  def opening([{name, module, opts, points} | rest], opened, read, start) do
    {:ok, pid} = device(name, {module, opts}, points, start, 0)

    device = {name, pid, points}
    timeout = Map.fetch!(start.opens, name)
    reading(asked(pid, &Device.open/2, timeout), device, rest, opened, read, start)
  end

  def opening([], opened, read, start) do
    state = Start.running(Enum.reverse(opened), start)
    first_read(Enum.find_value(read, &misread(&1, state)), read, state)
  end

  # Each device's process, given the count of restarts its notices carry: 0 at the start,
  # and a restart's own for one it opens again.
  def device(name, {module, opts}, points, start, restarts),
    do:
      Device.start_link(%{
        name: name,
        module: module,
        opts: opts,
        points: points,
        runner: self(),
        clock: start.clock,
        poll: start.poll,
        idle: start.idle,
        restarts: restarts,
        beat: start.beat
      })

  defp reading({:ok, values}, {name, _pid, _points} = device, rest, opened, read, start),
    do: opening(rest, [device | opened], [{name, values} | read], start)

  defp reading({:error, reason}, {name, _pid, _points}, _rest, opened, _read, start) do
    timeout = start.idle + start.poll

    for {_name, pid, _points} <- Enum.reverse(opened),
        do: asked(pid, &Device.close/2, timeout)

    {:error, {:io_init, name, reason}}
  end

  # The first reads, checked as every change is: a value that does not fit, or an address
  # that is no input point's, is a device that cannot be opened (decision 114).
  defp misread({device, values}, state), do: misfit(vetted(device, values, state), device)

  defp misfit({:ok, _changes}, _device), do: nil
  defp misfit({:fault, cause}, device), do: {device, shown(device, cause)}

  # Decision 399 (RV-11): an address a fault names is shown as the configuration writes
  # it, `panel.i.7`, a reading's being an input's, where the adapter's own list,
  # `{:unknown_address, ~c"\a"}`, printed as a charlist; one that is no list of whole
  # numbers, which no configuration writes, as the adapter gave it (decision 443). The
  # device is told its refusal by the adapter's own address, by which it holds the point.
  def shown(device, {:unknown_address, address}),
    do: {:unknown_address, written(fields?(address), device, address)}

  def shown(device, {:bad_value, address, value}),
    do: {:bad_value, written(fields?(address), device, address), value}

  defp written(true, device, address), do: Forcing.spelled(device, :input, address)
  defp written(false, _device, address), do: address

  defp fields?([field]) when is_integer(field) and field >= 0, do: true
  defp fields?([field | rest]) when is_integer(field) and field >= 0, do: fields?(rest)
  defp fields?(_other), do: false

  defp first_read(nil, read, state) do
    changes =
      Enum.flat_map(read, fn {device, values} -> elem(vetted(device, values, state), 1) end)

    {:ok, Rounds.rounded(merged(changes, state))}
  end

  defp first_read({device, cause}, _read, state) do
    each_live(state, &Device.close/2)
    {:error, {:io_init, device, cause}}
  end

  # A device's values checked, in address order, each against the device's input points
  # (decision 114): `{:ok, changes}`, each by its global's name, or `{:fault, cause}` for
  # the first address that is no input point's, `{:unknown_address, address}`, or value
  # that does not fit its point, `{:bad_value, address, value}`.
  # M9 (RV-4): each change taken onto the front, the list reversed once at the end, so that
  # the check is linear in the device's points, where an append made it quadratic.
  def vetted(device, values, state),
    do: in_order(Enum.reduce_while(Enum.sort(values), {:ok, []}, &check(device, &1, &2, state)))

  defp in_order({:ok, changes}), do: {:ok, :lists.reverse(changes)}
  defp in_order(fault), do: fault

  defp check(device, {address, value}, {:ok, changes}, state),
    do: fit(Map.fetch(state.addresses, {device, address}), address, value, changes)

  defp fit(:error, address, _value, _changes), do: {:halt, {:fault, {:unknown_address, address}}}

  defp fit({:ok, {name, type}}, address, value, changes),
    do: fitting(Declarations.fits?(type, value), name, address, value, changes)

  defp fitting(true, name, _address, value, changes),
    do: {:cont, {:ok, [{name, value} | changes]}}

  defp fitting(false, _name, address, value, _changes),
    do: {:halt, {:fault, {:bad_value, address, value}}}

  # A device's changes, merged into the next round's inputs and kept as each input point's
  # last value from its device, which an unforce puts back (decision 117).
  def merged(changes, state),
    do: %{
      state
      | pending: Enum.into(changes, state.pending),
        values: Enum.into(changes, state.values)
    }

  def changed(device, {:fault, cause}, state),
    do: Trip.tripped(state, {:io, device, shown(device, cause)})

  def changed(_device, {:ok, changes}, state) do
    {triggers, others} = Enum.split_with(changes, &unforced_trigger?(&1, state))

    Enum.reduce(triggers, merged(others, state), &Rounds.rounded(merged([&1], &2)))
  end

  # A trigger's change makes its round, but not one forced: what the controller reads
  # stays the force's (decision 117).
  defp unforced_trigger?({name, _value}, state),
    do: MapSet.member?(state.triggers, name) and not Map.has_key?(state.forces, name)

  # A device's process down: marked so, to be opened again at a restart, and the trip.
  def exited(pid, reason, state), do: exited(device_of(pid, state), pid, reason, state)

  defp exited(nil, _pid, _reason, state), do: state

  # Decision 394 (RV-11): a device gone down as its clock gave no time, the device's own read
  # of it, trips the runner naming the clock, as the runner's own read does, the device
  # opened again at the restart.
  defp exited(name, _pid, {:shutdown, {:clock, {kind, _answer} = cause}}, state)
       when kind in [:now_ms, :wall_ms],
       do: Trip.tripped(went_down(name, state), {:clock, cause})

  defp exited(name, _pid, reason, state),
    do: Trip.tripped(went_down(name, state), {:io, name, {:down, reason}})

  def device_of(pid, state),
    do:
      Enum.find_value(state.devices, fn {name, device, _} ->
        device == pid and live(name, state)
      end)

  defp live(name, %{down: down}), do: not MapSet.member?(down, name) and name

  # Decision 287: a device that goes down while the runner is tripped is named in status/1's
  # `unzeroed` until a restart opens it again, though its 0 was taken, as one down at the
  # trip is, since nothing reaches its outputs now; one that goes down while running is
  # named by the trip's zero it causes.
  def went_down(name, %{status: :tripped} = state),
    do: %{state | down: MapSet.put(state.down, name), unzeroed: MapSet.put(state.unzeroed, name)}

  def went_down(name, state), do: %{state | down: MapSet.put(state.down, name)}

  # A call to a device's process, answered within `timeout` ms: one that does not answer
  # in time is killed, `{:error, :timeout}`, and one that goes down meanwhile is
  # `{:error, {:down, reason}}` (decisions 114 and 125).
  def asked(pid, call, timeout) do
    call.(pid, timeout)
  catch
    :exit, {:timeout, _call} ->
      Process.exit(pid, :kill)
      {:error, :timeout}

    :exit, {reason, _call} ->
      {:error, {:down, reason}}
  end

  # Each device whose process is up, in device-name order, called with the runner's own
  # time to answer, the idle watchdog and a poll period (decision 128); one that does not
  # answer is marked down.
  def each_live(state, call) do
    timeout = state.idle + state.poll

    Enum.reduce(state.devices, state, fn {name, pid, _points}, state ->
      each_device(MapSet.member?(state.down, name), name, pid, call, timeout, state)
    end)
  end

  defp each_device(true, _name, _pid, _call, _timeout, state), do: state

  defp each_device(false, name, pid, call, timeout, state),
    do: device_answered(asked(pid, call, timeout), name, state)

  defp device_answered(:ok, _name, state), do: state

  # Decision 262: a device whose trip's 0 its adapter did not take.
  defp device_answered(:unzeroed, name, state),
    do: %{state | unzeroed: MapSet.put(state.unzeroed, name)}

  defp device_answered({:error, _reason}, name, state), do: went_down(name, state)

  # Every device that answers latched, its outputs written 0 once; and since decision 262
  # each device whose outputs are not known to be 0 named, one whose adapter did not take
  # its 0, until a poll's write of it is taken, and one down, which nothing reaches until a
  # restart opens it again.
  def zeroed(state) do
    state = each_live(%{state | unzeroed: MapSet.new()}, &Device.zero/2)
    %{state | unzeroed: MapSet.union(state.unzeroed, state.down)}
  end
end
