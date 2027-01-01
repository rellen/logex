defmodule Logex.Runner.Trip do
  @moduledoc false

  # Decision 515 (d), RV-25: the trip and the restart. Internal.
  # A device not heard or latched, a failed callback, a watchdog and a clock gone wrong
  # trip the runner: every output written 0, the store written, the waiting requests
  # answered; a restart reads the forces file, writes a cold one's store and reads every
  # device again before any round (decisions 109, 133 and 142). `notice?/5` is the shape of
  # a device's notice, read by `Logex.Runner` and `Logex.Runner.Rounds` too.

  alias Logex.Runtime
  alias Logex.Runner.{Device, Devices, Events, Forces, Requests, Rounds, Schedule, Store, Times}

  # A device's notice, of the shape Logex.Runner.Device sends one; a message of any
  # other shape, from whatever process, is passed over as any message the runner does
  # not know.
  defguard notice?(pid, restarts, at, kind, name)
           when is_pid(pid) and is_integer(restarts) and is_integer(at) and
                  kind in [:back, :zeroed, :latched, :fault] and is_binary(name)

  # Decision 394 (RV-11): a restart once its clock answers a time again.
  def mended(:ok, mode, state) do
    Times.clock_notices_dropped()
    restarting_with(Forces.forces_at_restart(state), mode, state)
  end

  def mended({:error, cause}, _mode, state), do: {{:error, {:clock, cause}}, state}

  # M6-5 (decisions 271 and 291): a cold restart writes the store, of the resource as the
  # restart will start it, before it releases or reads any device; a write that fails
  # leaves the runner tripped as it was, `{:error, {:retain, reason}}`, the store as it was
  # and every output still 0. A warm restart writes none.
  defp cold_store(_mode, %{retain: nil} = state), do: {:ok, state}

  defp cold_store(:cold, state),
    do: Store.kept_store(state, Runtime.restart(state.runtime, :cold))

  defp cold_store(:warm, state), do: {:ok, state}

  defp restarting_with({forces, unread}, mode, state),
    do: restarting(cold_store(mode, state), mode, forces, unread)

  defp restarting({{:error, _reason}, _state} = failed, _mode, _forces, _unread), do: failed

  defp restarting({:ok, state}, mode, forces, unread) do
    unforced = Map.keys(state.forces) -- Map.keys(forces)

    restarted(mode, %{
      state
      | forces: forces,
        forces_unread: unread,
        pending: Enum.into(Map.take(state.values, unforced), state.pending)
    })
  end

  # A runner that wakes late, its own wake past its time by more than the idle watchdog,
  # was not run by the machine for that long, and its devices, which the same machine
  # runs, may not have been run either (decision 461). So it gives them their turn,
  # `turn` the time it woke, and judges none of them silent until a poll period has
  # passed since (silent/1), each device having then had its next poll; and a device's
  # word that it is back, taken after the wake, counts as heard no earlier than the wake
  # (notice/2). Only a device still silent after its turn trips the line, and a device
  # hung in its adapter still trips, at once once the runner wakes on time, and within
  # the turn once it has been unheard past decision 484's cap, however late every wake
  # is (judged/4). Logix, likewise, faults a module's connection only after it has
  # missed four of its requested packet intervals.
  #
  # The lateness is seen by the look itself, against the runner's own wake still to
  # come, whatever message brought the runner to the look: a wake, or a device's change,
  # a force or an edit's round that came before its overdue wake (decision 485).
  # `latest_wake` is the most the runner found itself past its wake's time at a look, a
  # refresh's or a round's, so that the runner's own lateness shows.
  defp overdue(now, %{wake: {_timer, _token, at}} = state),
    do: turned(now - at, now, %{state | latest_wake: max(state.latest_wake, now - at)})

  defp overdue(_now, state), do: state

  # A look is made only while running (rounded/1, wake/2), so no status is read here,
  # where the guard read one no tripped runner reaches (RV-6's review, its mutant r07).
  defp turned(late, now, %{idle: idle} = state) when late > idle,
    do: %{state | turn: now}

  defp turned(_late, _now, state), do: state

  # Every notice waiting is taken with the first, and each acted on in the order of the
  # time on the runner's clock its device raised it, ties in device-name order, so that
  # two devices that latch in one millisecond trip the runner for one reason, the same
  # on every run on the manual clock. Every notice taken is acted on before the trip,
  # which answers the host's requests that waited, every restart among them refused
  # (decision 354), so that a "back" taken with the trip's notice leaves its device
  # heard as late as it says for a restart asked after.
  #
  # Each notice carries the count of restarts its device had heard as it raised it: one
  # raised before the last restart's release, which may wait in the mailbox behind that
  # restart, never trips the restarted runner. A "back" is a fact whenever it was
  # raised, so it counts whatever its count.
  def noticed(taken, state) do
    receive do
      {Device, pid, restarts, at, {kind, name, _}} = notice
      when notice?(pid, restarts, at, kind, name) ->
        noticed([notice | taken], state)
    after
      0 ->
        taken
        |> Enum.reverse()
        |> Enum.sort_by(fn {Device, _pid, _restarts, at, {_kind, name, _detail}} ->
          {at, name}
        end)
        |> Enum.reduce({state, nil}, &notice/2)
        |> tripped_by()
    end
  end

  # Decision 461 (RV-6): a "back" taken once the runner has woken late is heard no earlier
  # than that wake, the device having run since it was sent (turned/3).
  defp notice({Device, pid, _restarts, at, {:back, name, nil}}, {%{pids: pids} = state, trip})
       when :erlang.map_get(name, pids) == pid,
       do: {%{state | heard: Map.put(state.heard, name, heard_at(at, state.turn))}, trip}

  # Decision 262: a latched device's 0 taken at last, by a poll's write of it.
  defp notice(
         {Device, pid, restarts, _at, {:zeroed, name, nil}},
         {%{pids: pids, restarts: restarts} = state, trip}
       )
       when :erlang.map_get(name, pids) == pid,
       do: {%{state | unzeroed: MapSet.delete(state.unzeroed, name)}, trip}

  defp notice({Device, _pid, _restarts, _at, {:zeroed, _name, nil}}, acc), do: acc

  defp notice(
         {Device, pid, restarts, _at, {_kind, name, _detail} = notice},
         {%{pids: pids, restarts: restarts} = state, nil}
       )
       when :erlang.map_get(name, pids) == pid,
       do: {state, reason(notice)}

  defp notice(_notice, acc), do: acc

  defp tripped_by({state, nil}), do: state
  defp tripped_by({state, reason}), do: tripped(state, reason)

  # A device hung inside its own adapter (decision 114): one is heard that has told the
  # runner it is back from its adapter, after a read or a report, by answering a round's
  # write in time or by answering a restart's read (released/2), within the idle
  # watchdog and a poll period, the time the runner gives any call of its own to a
  # device; the first in device-name order that has not, checked as a round begins and
  # at each wait's refresh, both while running, when no device is down, is killed, its
  # outputs left to what it does on losing its master, and trips the runner `{:io,
  # device, :timeout}`, the trip's zero finding it down. The look reads the clock once,
  # and first sees whether the runner is late (overdue/2), giving the state it leaves
  # with the device it found, if any.
  def silent(%{poll: poll, looked: looked} = state) do
    now = Times.now(state)
    %{turn: turn} = state = overdue(now, state)
    {late(judged(now, turn, poll, state), now, now - looked, state), %{state | looked: now}}
  end

  # A look that comes more than decision 484's cap after the runner's last look, or the
  # end of its last round (`looked`), the runner itself late, and finds every device
  # unheard past the cap, trips the line as the runner's own lateness, `{:watchdog,
  # {:late, ms}}`, `ms` the time since that look (decision 503: the gap the rule weighs
  # against the cap, not the wake's lateness `latest_wake` shows), every output 0 and no
  # device killed, so that the operator goes to the computer, not to a healthy card:
  # what was not heard, the machine ran no more than the runner (decision 490). A device
  # unheard past its limit at any other look is named, `{:io, device, :timeout}`, a late
  # look's among them where another device was heard within the cap, so that a card hung
  # beside healthy ones is named however late the look (decisions 484 and 489); and a
  # look that finds no device unheard past its limit trips nothing, however late.
  defp late(nil, _now, _gap, _state), do: nil

  defp late(device, now, gap, %{idle: idle, poll: poll} = state) when gap > 4 * idle + poll,
    do: lateness(heard_within(now, 4 * idle + poll, state), device, gap)

  defp late(device, _now, _gap, _state), do: device

  defp lateness(nil, _device, gap), do: {:late, gap}
  defp lateness(_heard, device, _gap), do: device

  # The first device, in name order, heard within `limit` of `now`, or nil.
  defp heard_within(now, limit, %{devices: devices, heard: heard}) do
    Enum.find_value(devices, fn {name, _pid, _points} ->
      given(now - Map.fetch!(heard, name) <= limit, name)
    end)
  end

  # No device is judged within a poll period of a late look, its turn (turned/3),
  # against the idle watchdog and a poll period (decision 461). Within a turn a device
  # is judged against a cap, 4 × idle + poll (decisions 484 and 491), counted from when
  # it was last heard, so that a turn spares only a device starved for less, and a hung
  # card trips at the first look past the cap however late every look of the runner is.
  # A trip by the cap is a silent device's, `{:io, device, :timeout}`, the device killed
  # (decision 489), but where the runner itself was late and every device is unheard
  # past the cap (late/4).
  defp judged(now, turn, poll, %{idle: idle} = state)
       when is_integer(turn) and now - turn < poll,
       do: unheard(now, 4 * idle + poll, state)

  defp judged(now, _turn, poll, %{idle: idle} = state), do: unheard(now, idle + poll, state)

  defp unheard(now, limit, %{devices: devices, heard: heard}) do
    Enum.find_value(devices, fn {name, pid, _points} ->
      given(now - Map.fetch!(heard, name) > limit, {name, pid})
    end)
  end

  # What a search of the devices gives for one: `value` where the test holds, or nil.
  defp given(true, value), do: value
  defp given(false, _value), do: nil

  defp heard_at(at, nil), do: at
  defp heard_at(at, turn), do: max(at, turn)

  def heard_from({nil, state}, go), do: go.(state)

  def heard_from({{:late, gap}, state}, _go), do: tripped(state, {:watchdog, {:late, gap}})

  def heard_from({{name, pid}, state}, _go) do
    Process.exit(pid, :kill)
    tripped(state, {:io, name, :timeout})
  end

  defp reason({:latched, name, ms}), do: {:watchdog, {:device, name, ms}}
  defp reason({:fault, name, cause}), do: {:io, name, cause}

  # A trip's one path, whatever caused it (decision 113): scheduling stopped, its wake
  # cancelled and any that comes stale; every restart that reached the mailbox before the
  # trip refused; every output written 0 once, through each device, in device-name order,
  # which latches; `{:trip, reason}` sent to the subscribers; and the host's requests that
  # waited answered, every one from now on served at once. The resource is kept as the
  # last round computed it, for get/2.
  def tripped(%{status: :tripped} = state, _reason), do: state

  def tripped(state, reason) do
    Schedule.cancel(state.wake, state.clock)

    state = %{
      state
      | status: :tripped,
        trip: reason,
        wake: nil,
        next_round: nil,
        written: %{},
        in_round: nil
    }

    state = refused_waiting(state)
    state = Devices.zeroed(state)
    _ = Events.published(state, [{:trip, reason}])
    {_written, state} = Store.kept_store(state, state.runtime)
    drained(:queue.out(state.queue), state)
  end

  # A restart is judged as it arrives, and every one in the mailbox as the runner trips
  # arrived while it ran, before the trip, so each is refused there and then in decision
  # 133's words (decision 354); one that arrives once the trip has begun is the trip's
  # own to serve. A restart taken from the mailbox before the trip, waiting in the queue
  # for the share's slot, keeps the status it was taken under and is refused as the
  # queue is drained. So is every restart that waited for a write of the forces file and
  # is still waiting, in `restarting`, as the one before it is made and that one's first
  # round trips: each is refused first, in the order asked, and then the mailbox's.
  defp refused_waiting(%{restarting: [{from, mode} | waiting]} = state) do
    {refusal, _state} = Requests.served({:restart, mode, :running}, state)
    GenServer.reply(from, refusal)
    refused_waiting(%{state | restarting: waiting})
  end

  defp refused_waiting(state) do
    receive do
      {:"$gen_call", from, {:restart, mode}} when mode in [:cold, :warm] ->
        {refusal, _state} = Requests.served({:restart, mode, :running}, state)
        GenServer.reply(from, refusal)
        refused_waiting(state)
    after
      0 -> state
    end
  end

  defp drained({:empty, _queue}, state), do: state

  defp drained({{:value, request}, queue}, state) do
    state = Requests.answered(request, %{state | queue: queue})
    drained(:queue.out(state.queue), state)
  end

  # A restart (decision 113): every latch released, a device that does not answer its
  # release killed and marked down, as one that hung or went down while the runner was
  # tripped; every device read once, in device-name order, as a start reads them (decision
  # 142), one down opened again and read as its opening reads it; the resource restarted,
  # which keeps its clock and its input image, the triggers logic writes sampled again,
  # the anchor moved so that the time stopped is not counted, and the first round run at
  # once.
  defp restarted(mode, state) do
    restarts = state.restarts + 1
    state = Devices.each_live(%{state | restarts: restarts}, &Device.release(&1, restarts, &2))
    reopened(read_again(state.devices, state), mode)
  end

  defp down?({name, _pid, _points}, state), do: MapSet.member?(state.down, name)

  # Each device read once, its values checked as a start's first reads are: one up read
  # by its process, one down opened again; the first that cannot be read or opened leaves
  # the runner tripped, the restart answered with its reason (decisions 136 and 142).
  defp read_again([], state), do: {:ok, state}

  defp read_again([device | rest], state),
    do: read_device(down?(device, state), device, rest, state)

  # A device opened again at a restart, or one up read again, is limited by its own
  # `open:`, as at a start, every device released then hearing no deadline until the
  # restart's first round, so that a gateway that stayed up and answers its reread in
  # 700 ms lets the restart through as it would its opening (decisions 398 and 439). The
  # release, which comes first, is limited by the heartbeat's idle watchdog and a poll
  # period.
  defp read_device(true, {name, _old, points}, rest, state) do
    {:ok, pid} =
      Devices.device(name, Map.fetch!(state.bindings, name), points, state, state.restarts)

    timeout = Map.fetch!(state.opens, name)
    reopen_read(Devices.asked(pid, &Device.open/2, timeout), name, pid, points, rest, state)
  end

  defp read_device(false, {name, pid, _points}, rest, state) do
    timeout = Map.fetch!(state.opens, name)
    reread(Devices.asked(pid, &Device.reread/2, timeout), name, pid, rest, state)
  end

  # A device up, read again: its values checked and, taken, told to the device as what it
  # last passed on, by a cast that comes before anything else the runner sends it, or,
  # refused, its cause told, so that the device drops the refused point's reading and
  # holds the rest, and a read refused leaves nothing in it to hide the same fault at a
  # later read; and
  # its fault, or no answer in time or its process gone down, the restart's answer; one
  # killed for no answer, or gone down, is marked down by its exit, which the runner
  # traps, and so opened again at the next restart.
  defp reread({:ok, values}, name, pid, rest, state),
    do: reread_checked(Devices.vetted(name, values, state), values, name, pid, rest, state)

  defp reread({_failed, cause}, name, _pid, _rest, state),
    do: {{:error, {:io_init, name, cause}}, state}

  defp reread_checked({:ok, changes}, values, _name, pid, rest, state) do
    Device.taken(pid, values)
    read_again(rest, Devices.merged(changes, state))
  end

  defp reread_checked({:fault, cause}, _values, name, pid, _rest, state) do
    Device.refused(pid, cause)
    {{:error, {:io_init, name, Devices.shown(name, cause)}}, state}
  end

  defp reopen_read({:ok, values}, name, pid, points, rest, state),
    do: reopen_checked(Devices.vetted(name, values, state), name, pid, points, rest, state)

  defp reopen_read({:error, reason}, name, _pid, _points, _rest, state),
    do: {{:error, {:io_init, name, reason}}, state}

  defp reopen_checked({:ok, changes}, name, pid, points, rest, state) do
    devices = List.keyreplace(state.devices, name, 0, {name, pid, points})

    read_again(rest, %{
      Devices.merged(changes, state)
      | devices: devices,
        pids: Map.put(state.pids, name, pid),
        down: MapSet.delete(state.down, name),
        heard: Map.put(state.heard, name, Times.now(state))
    })
  end

  defp reopen_checked({:fault, cause}, name, pid, _points, _rest, state) do
    Devices.asked(pid, &Device.close/2, state.idle + state.poll)
    {{:error, {:io_init, name, Devices.shown(name, cause)}}, state}
  end

  defp reopened({:ok, state}, mode), do: {:ok, released(mode, state)}

  # A device that cannot be opened leaves the runner tripped, every device that answers
  # latched again, its 0 written once more, as a restart that trips again does: one
  # released and one opened again before it alike. A cold restart so refused then writes
  # the store back, after those zeros, with the values the runner still holds, so that
  # the refusal changes nothing on disk or in memory (decision 317); a write-back that
  # fails is reported as any failed write, and the runner stays tripped either way, the
  # restart answered with the device's reason.
  defp reopened({error, state}, mode), do: {error, written_back(mode, Devices.zeroed(state))}

  defp written_back(:cold, state) do
    {_reply, state} = Store.kept_store(state, state.runtime)
    state
  end

  defp written_back(:warm, state), do: state

  # Every device the restart read, reread or opened again, answered that read before the
  # release, so each is heard at the restart's time (decision 512), and the restart's
  # first round's look finds none unheard by the time the runner stood tripped.
  defp released(mode, state) do
    runtime = Runtime.restart(state.runtime, mode)
    at = Times.now(state)

    state = %{
      state
      | runtime: runtime,
        status: :running,
        trip: nil,
        unzeroed: MapSet.new(),
        anchor: at - state.logical,
        refreshed: at,
        looked: at,
        heard: Map.new(state.heard, fn {name, _heard} -> {name, at} end),
        retain: Store.period_from(state.retain, at),
        logic: Map.new(state.logic, fn {name, _value} -> {name, Runtime.get!(runtime, name)} end)
    }

    _ = Events.published(state, [{:restart, mode}])
    Rounds.rounded(state)
  end
end
