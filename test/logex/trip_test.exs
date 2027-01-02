defmodule Logex.TripTest do
  @moduledoc """
  M4-4: the wall-clock runner's watchdogs and fault path (`docs/organisation.md` §4.11,
  decisions 110, 111, 113 to 115, 125, 126 and 128), every rule on the manual clock with
  simulated devices, a hung device's deadline in real time and short: a trip's one path,
  every output written 0 once through each device that answers and nothing after, the
  resource kept for `get/2`, and `restart/2`, cold and warm, with the first round at once
  and the clock not counting the stopped time; each trip's reason; and the hidden seam,
  `steps:`, through which a test reaches `{:internal, message}`.

  Not async (RV-30's review, F4): its plants need a short idle watchdog for their
  arithmetic on the manual clock, 50 or 100 ms with a poll period of 10, and the runner
  gives each call to a device that long in real time too. Beside the suite's other test
  cases a device waits its turn behind their processes, and on a machine that gives the
  VM a fraction of its cores that wait passed the 60 ms, the runner tripping `{:io,
  "panel", :timeout}` at its start or at a later write, four tests red once each in
  loaded gates. ExUnit runs this module once every async module is done, the VM's run
  queue its own, where no start tripped under the same load (decision 578).
  """
  use ExUnit.Case, async: false

  alias Logex.Configuration
  alias Logex.IO.Sim
  alias Logex.Runner
  alias Logex.Runner.Clock.Manual
  alias Logex.Runtime

  # The hidden seam's stand-in for Logex.Runtime's steps: each delegates to the core, and
  # the input `boom` says where an exception comes out of it, 1 in cycle_steps/3 (read
  # among the inputs given it), 2 a raise in a step, 3 a throw, 4 an exit, and 5 a raise in
  # cycle_outputs/1, each after the core has done its part.
  defmodule Boom do
    # A task named `first` never blows, so that a round's steps before the one that does
    # can be seen.
    def cycle_step(runtime, {_kind, "first", _run} = step), do: Runtime.cycle_step(runtime, step)

    def cycle_step(runtime, step) do
      {runtime, events} = Runtime.cycle_step(runtime, step)
      blow(Runtime.get!(runtime, "boom"), 2)
      {runtime, events}
    end

    def cycle_steps(runtime, elapsed, inputs) do
      blow(Map.get(inputs, "boom"), 1)
      Runtime.cycle_steps(runtime, elapsed, inputs)
    end

    def cycle_outputs(runtime) do
      outputs = Runtime.cycle_outputs(runtime)
      blow(Runtime.get!(runtime, "boom"), 5)
      outputs
    end

    defp blow(1, 1), do: raise("boom in the steps")
    defp blow(2, 2), do: raise("boom in a step")
    defp blow(3, 2), do: throw(:boom)
    defp blow(4, 2), do: exit(:boom)
    defp blow(5, 5), do: raise("boom in the outputs")
    defp blow(_value, _where), do: :ok
  end

  # A stand-in that makes time pass inside a task's run, where nothing else can on the
  # manual clock: after each step the core ran, the input `<task>_ms`, `none_ms` for the
  # untimed programs where no continuous task is declared, is passed on the runner's clock,
  # which the test put in this module's table beside the runner. And `<task>_stuck` is a
  # runner stuck in the step that long: the clock advanced from inside it, every timer on
  # the way delivered to the devices, which the runner cannot answer meanwhile, and what
  # each simulated device was written by then recorded in the table, `{runner, :seen}`.
  defmodule Slow do
    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)
    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    def cycle_step(runtime, {_kind, task, _run} = step) do
      {runtime, events} = Runtime.cycle_step(runtime, step)
      clock = :ets.lookup(Logex.TripTest, self())
      passed(clock, Runtime.get(runtime, "#{named(task)}_ms"))
      stuck(clock, Runtime.get(runtime, "#{named(task)}_stuck"))
      {runtime, events}
    end

    defp stuck([{runner, clock}], {:ok, ms}) when ms > 0 do
      Manual.advance(clock, ms)
      [{_key, sims}] = :ets.lookup(Logex.TripTest, {runner, :sims})
      :ets.insert(Logex.TripTest, {{runner, :seen}, Enum.map(sims, &Sim.writes/1)})
    end

    defp stuck(_clock, _ms), do: :ok

    defp named(:none), do: "none"
    defp named(task), do: task

    defp passed([{_runner, clock}], {:ok, ms}) when ms > 0, do: Manual.pass(clock, ms)
    defp passed(_clock, _ms), do: :ok
  end

  # The machine's clock, `Logex.Runner.Clock.Monotonic`, every callback its own, which counts
  # each poll a device arms on it, `{Logex.Runner.Device, :poll, at}`, in its term's counter
  # of this module's table: so that `Sleeps`, below, sees how many polls a device ran.
  defmodule Counted do
    @behaviour Logex.Runner.Clock

    alias Logex.Runner.Clock.Monotonic

    def polls(counter), do: :ets.lookup_element(Logex.TripTest, {counter, :polls}, 2, 0)

    @impl true
    def now_ms(_counter), do: Monotonic.now_ms(nil)

    @impl true
    def wake_at(counter, pid, {Logex.Runner.Device, :poll, _at} = message, at_ms) do
      :ets.update_counter(Logex.TripTest, {counter, :polls}, 1, {{counter, :polls}, 0})
      Monotonic.wake_at(nil, pid, message, at_ms)
    end

    def wake_at(_counter, pid, message, at_ms), do: Monotonic.wake_at(nil, pid, message, at_ms)

    @impl true
    def cancel(_counter, timer), do: Monotonic.cancel(nil, timer)

    @impl true
    def wall_ms(_counter), do: Monotonic.wall_ms(nil)
  end

  # A stand-in whose step of the task `e1` sleeps 200 ms on the real clock, and then lasts
  # until the panel has told the runner, within its last poll period, that it is back
  # (RV-7): on a loaded machine the panel's process may not run for the whole sleep, its
  # poll timers late, which no rule of the runner's is about (under `scripts/load.sh` one
  # run in 50 heard the panel 9 ms into the step and not again until the runner's next
  # round, 286 ms in, past the idle watchdog and a poll period, and tripped). The step
  # reads the mailbox of its own process, the runner's, and takes nothing from it; a panel
  # that tells nothing in 5 s ends the wait, its trip the test's failure.
  #
  # And the step counts what the rule is about, each poll the panel ran while it waited
  # (RV-7's review): the polls the panel armed on its clock, `Counted`, from the step's
  # start to its end, and the `back`s it sent the runner meanwhile, which stay in the
  # runner's mailbox while the step runs, recorded as `{runner, :step}` for the test. A
  # poll tells the runner and then arms the next, so each poll the panel ran in the step
  # sent a `back` in it, but the one running as the step began, whose `back` may have gone
  # before it: so the polls are at most one more than the `back`s, however few the machine
  # let the panel run, where a poll that tells nothing makes them more.
  defmodule Sleeps do
    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)
    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    def cycle_step(runtime, {:timed, "e1", _run} = step) do
      [{_key, counter}] = :ets.lookup(Logex.TripTest, {self(), :counted})
      backs = backs()
      polls = Counted.polls(counter)
      Process.sleep(200)
      now = System.monotonic_time(:millisecond)
      heard_since(now - 10, now + 5000)
      polled = Counted.polls(counter) - polls
      :ets.insert(Logex.TripTest, {{self(), :step}, polled, backs() - backs})
      Runtime.cycle_step(runtime, step)
    end

    def cycle_step(runtime, step), do: Runtime.cycle_step(runtime, step)

    defp backs do
      {:messages, messages} = Process.info(self(), :messages)
      Enum.count(messages, &back?/1)
    end

    defp heard_since(at, until) do
      {:messages, messages} = Process.info(self(), :messages)
      waited(Enum.any?(messages, &back_since?(&1, at)), at, until)
    end

    defp back_since?({Logex.Runner.Device, _pid, _restarts, raised, {:back, "panel", nil}}, at),
      do: raised >= at

    defp back_since?(_message, _at), do: false

    defp back?({Logex.Runner.Device, _pid, _restarts, _raised, {:back, "panel", nil}}), do: true
    defp back?(_message), do: false

    defp waited(true, _at, _until), do: :ok

    defp waited(false, at, until) do
      Process.sleep(1)
      gave_up(System.monotonic_time(:millisecond) >= until, at, until)
    end

    defp gave_up(true, _at, _until), do: :ok
    defp gave_up(false, at, until), do: heard_since(at, until)
  end

  # A clock whose every reading takes `ms`, the manual clock's: so that the runner's own
  # work takes time.
  defmodule Ticks do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms({clock, ms}) do
      Manual.pass(clock, ms)
      Manual.now_ms(clock)
    end

    @impl true
    def wake_at({clock, _ms}, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel({clock, _ms}, timer), do: Manual.cancel(clock, timer)
  end

  # The manual clock, whose every reading takes the milliseconds an agent holds, none until
  # the test sets some (stalled_disk_test.exs's): so that the runner's own work takes time
  # once it does, and not before.
  defmodule Ticking do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms({clock, ticks}) do
      Manual.pass(clock, Agent.get(ticks, & &1))
      Manual.now_ms(clock)
    end

    @impl true
    def wake_at({clock, _ticks}, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel({clock, _ticks}, timer), do: Manual.cancel(clock, timer)

    @impl true
    def wall_ms({_clock, _ticks}), do: 1_793_368_800_000
  end

  # The manual clock, as a machine that stops its processes sees it (decision 461): the
  # runner's next reading passes the milliseconds `stall` holds, once, so that its wake is
  # read that late and the devices' polls due meanwhile are not yet run; and while `lag`
  # holds some, every other process's reading, a device's, is that much behind, as a
  # device that read its clock before the machine stopped it and told the runner after.
  defmodule Stalled do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms({clock, agent}) do
      reader = self()
      read(Agent.get_and_update(agent, &taken(&1, reader)), clock)
    end

    defp taken(%{runner: runner, stall: stall} = state, runner),
      do: {{:pass, stall}, %{state | stall: 0}}

    defp taken(%{lag: lag} = state, _other), do: {{:lag, lag}, state}

    defp read({:pass, ms}, clock) do
      Manual.pass(clock, ms)
      Manual.now_ms(clock)
    end

    defp read({:lag, ms}, clock), do: Manual.now_ms(clock) - ms

    @impl true
    def wake_at({clock, _agent}, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel({clock, _agent}, timer), do: Manual.cancel(clock, timer)

    @impl true
    def wall_ms({clock, _agent}), do: Manual.wall_ms(clock)
  end

  # The hidden seam's steps, Logex.Runtime's, and a period's take-out that passes the time
  # the test sets on the manual clock, the runner's own work at a period where a seam takes
  # it out (decision 455).
  defmodule SlowTaker do
    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)
    def cycle_step(runtime, step), do: Runtime.cycle_step(runtime, step)
    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    # The test that started the runner, the first of its ancestors, holds the clock and
    # the time.
    def retained(runtime) do
      [{_key, clock, ms}] = :ets.lookup(Logex.TripTest, {hd(Process.get(:"$ancestors")), :slow})
      Manual.pass(clock, ms)
      Runtime.retained(runtime)
    end
  end

  # An adapter whose every write takes a millisecond of the manual clock, so that an untimed
  # plant's rounds use the share's time.
  defmodule SlowWrite do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, Map.new(opts)}

    @impl true
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(_values, %{clock: clock} = state) do
      Manual.pass(clock, 1)
      {:ok, state}
    end
  end

  # An adapter whose read gives what no callback of Logex.IO gives, and whose close raises.
  defmodule BadIO do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, Map.new(opts)}

    @impl true
    def read(%{read: :bad}), do: :nope
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(_values, state), do: {:ok, state}

    @impl true
    def close(_state), do: raise("no close")
  end

  # A stand-in whose cycle_steps/3 gives what the core never gives, where the input `boom`
  # is 6: the runner itself then crashes, outside any call of the core's.
  defmodule Garbage do
    def cycle_steps(_runtime, _elapsed, %{"boom" => 6}), do: :garbage
    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)
    def cycle_step(runtime, step), do: Runtime.cycle_step(runtime, step)
    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)
  end

  # An adapter that refuses to open and tells the test, the parent of the runner that
  # started the device's process, of any write or close it is given after.
  defmodule RefusingIO do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:error, {:refused, opts[:test]}}

    @impl true
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(values, state), do: told({:written, values}, {:ok, state})

    @impl true
    def close(_state), do: told(:closed, :ok)

    defp told(message, result) do
      [_runner, test | _] = Process.get(:"$ancestors")
      send(test, message)
      result
    end
  end

  # A manual clock that goes down as it is read from `at` on: an exit out of a call to it,
  # as a clock gone down while it is read gives.
  defmodule GoneClock do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms({clock, at}), do: gone(Manual.now_ms(clock), at)

    @impl true
    def wake_at({clock, _at}, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel({clock, _at}, timer), do: Manual.cancel(clock, timer)

    defp gone(now, at) when now >= at, do: exit(:gone)
    defp gone(now, _at), do: now
  end

  # The simulated device, its adapter's closes counted in this module's table by its sim.
  defmodule Closes do
    @behaviour Logex.IO

    @impl true
    def check(device, points, opts), do: Sim.check(device, points, opts)

    @impl true
    def init(device, points, opts), do: Sim.init(device, points, opts)

    @impl true
    def read(state), do: Sim.read(state)

    @impl true
    def write(values, state), do: Sim.write(values, state)

    @impl true
    def report(message, state), do: Sim.report(message, state)

    @impl true
    def close(%{sim: sim} = state) do
      :ets.update_counter(Logex.TripTest, {:closes, sim}, 1, {{:closes, sim}, 0})
      Sim.close(state)
    end
  end

  # An adapter whose every read gives the values it was bound with, `values:`.
  defmodule Values do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, Map.new(opts)}

    @impl true
    def read(%{values: values} = state), do: {:ok, values, state}

    @impl true
    def write(_values, state), do: {:ok, state}
  end

  # An adapter over an Agent, `agent:`, holding `inputs` and `next`: each read gives the
  # next of `next`, some points or all, and once none is left the inputs.
  defmodule Partial do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, Keyword.fetch!(opts, :agent)}

    @impl true
    def read(agent),
      do: {:ok, Agent.get_and_update(agent, &partial/1), agent}

    defp partial(%{next: [values | rest]} = state), do: {values, %{state | next: rest}}
    defp partial(%{inputs: inputs, next: []} = state), do: {inputs, state}

    # A report, `{:report, values}`, gives its values, which a test sends it.
    @impl true
    def report({:report, values}, agent), do: {:ok, values, agent}

    @impl true
    def write(_values, agent), do: {:ok, agent}
  end

  # An adapter over an Agent, `agent:`, holding `{value, slip}`: a read gives `value` at
  # [0], and where `slip` is a value the input changes to it just after the read's sample,
  # the agent set and a report of it, `{:report, values}`, sent to the device's own
  # process, as a message an adapter is sent while it reads.
  defmodule Slips do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, Keyword.fetch!(opts, :agent)}

    @impl true
    def read(agent) do
      {value, slip} = Agent.get(agent, & &1)
      slipped(slip, agent)
      {:ok, %{[0] => value}, agent}
    end

    defp slipped(nil, _agent), do: :ok

    defp slipped(slip, agent) do
      Agent.update(agent, fn _ -> {slip, nil} end)
      send(self(), {:report, %{[0] => slip}})
    end

    @impl true
    def report({:report, values}, agent), do: {:ok, values, agent}

    @impl true
    def write(_values, agent), do: {:ok, agent}
  end

  # An adapter of outputs alone over an Agent, `agent:`, holding `%{slow: how, writes: [...]}`:
  # a write of values other than the last it wrote takes `how` once, `{:sleep, ms}` in
  # real time or `:hang`, for ever, and then `nil`; every write recorded, newest first, so
  # that a poll's write again of the last values is never the slow one.
  defmodule SlowOnce do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, %{agent: Keyword.fetch!(opts, :agent), last: nil}}

    @impl true
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(values, %{last: values} = state), do: recorded(values, state)

    def write(values, %{agent: agent} = state) do
      agent |> Agent.get_and_update(&{&1.slow, %{&1 | slow: nil}}) |> taken()
      recorded(values, %{state | last: values})
    end

    defp taken(nil), do: :ok
    defp taken({:sleep, ms}), do: Process.sleep(ms)
    defp taken(:hang), do: Process.sleep(:infinity)

    defp recorded(values, %{agent: agent} = state) do
      Agent.update(agent, &%{&1 | writes: [values | &1.writes]})
      {:ok, state}
    end
  end

  # An adapter whose first write of a 1 tells the test, `{Held, pid}`, and waits for the
  # test's answer, `{Held, :ok}` or `{Held, {:error, reason}}`, which it gives as its own:
  # so that a test holds a round inside a device's write. Every other write is taken.
  defmodule Held do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, %{test: Keyword.fetch!(opts, :test), held: false}}

    @impl true
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(%{[0] => 1}, %{held: false, test: test} = state) do
      send(test, {Held, self()})

      receive do
        {Held, answer} -> answered(answer, %{state | held: true})
      end
    end

    def write(_values, state), do: {:ok, state}

    defp answered(:ok, state), do: {:ok, state}
    defp answered({:error, reason}, state), do: {:error, reason, state}
  end

  # The simulated device, whose next write after the test arms it, its agent holding the
  # test's pid, tells the test, `{HeldWrite, pid}`, and waits for `{HeldWrite, :go}`
  # before the sim takes it: so that a test holds a device's write, a trip's zero among
  # them, for as long as it needs, every write recorded by the sim as ever.
  defmodule HeldWrite do
    @behaviour Logex.IO

    @impl true
    def init(device, points, opts) do
      {:ok, sim} = Sim.init(device, points, sim: Keyword.fetch!(opts, :sim))
      {:ok, %{sim: sim, agent: Keyword.fetch!(opts, :agent)}}
    end

    @impl true
    def read(%{sim: sim} = state), do: read_as(Sim.read(sim), state)

    @impl true
    def write(values, %{sim: sim, agent: agent} = state) do
      agent |> Agent.get_and_update(&{&1, nil}) |> held()
      write_as(Sim.write(values, sim), state)
    end

    @impl true
    def close(%{sim: sim}), do: Sim.close(sim)

    defp held(nil), do: :ok

    defp held(test) do
      send(test, {__MODULE__, self()})

      receive do
        {__MODULE__, :go} -> :ok
      end
    end

    defp read_as({:ok, values, sim}, state), do: {:ok, values, %{state | sim: sim}}
    defp read_as({:error, reason, sim}, state), do: {:error, reason, %{state | sim: sim}}

    defp write_as({:ok, sim}, state), do: {:ok, %{state | sim: sim}}
    defp write_as({:error, reason, sim}, state), do: {:error, reason, %{state | sim: sim}}
  end

  setup_all do
    :ets.new(__MODULE__, [:named_table, :public, :set])
    :ok
  end

  # The growth test's bound, a fifth above the highest of 38 runs, 4.233, each beside a
  # mutation run's three suites (see "growth").
  @trip_bound 5.08

  # Decision 133's refusal of a restart asked while the runner runs.
  @running "the runner is running: restart/2 starts a runner again once it has tripped"

  # One var_input copied to one var_output, and a counter of its own runs.
  @relay "var_input in bool\nvar_output out bool\nxic in ote out"
  @count "var_output n dint\nadd n 1 n"

  defp program(source, name) do
    {:ok, program} = Logex.compile(source, name: name)
    program
  end

  # The relay on a 10 ms task, from the panel's `x` to its `y`, a count of the task's runs
  # in `runs`, and the panel's `boom`, which the stand-in reads.
  @relayed """
  task fast interval 10 priority 1

  var_global x    bool at panel.i.0
  var_global boom dint at panel.i.1
  var_global y    bool at panel.q.0
  var_global runs dint

  program r relay with fast
    r.in  x
    r.out y

  program c count with fast
    c.n runs
  """

  defp configured(text \\ @relayed) do
    {:ok, config} =
      Configuration.compile("plant", text, %{
        "relay" => program(@relay, "relay"),
        "count" => program(@count, "count")
      })

    config
  end

  # The panel that reports and the drive that does not, on one manual clock, the poll
  # period so long that no poll's write again (decision 130) comes in a test.
  defp rig(config \\ configured(), extra \\ []) do
    {:ok, clock} = Manual.start_link()
    {:ok, panel} = Sim.start_link(reports: true, clock: clock)
    {:ok, drive} = Sim.start_link(clock: clock)

    io = Map.take(%{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}}, devices(config))

    {:ok, runner} =
      Runner.start_link(
        Keyword.merge(
          [configuration: config, io: io, clock: {Manual, clock}, poll: 1_000_000, steps: Boom],
          extra
        )
      )

    %{runner: runner, clock: clock, panel: panel, drive: drive}
  end

  defp devices(config), do: Map.keys(Logex.IO.points(config))

  defp raises(message, fun), do: assert_raise(ArgumentError, message, fun)

  describe "a trip (decision 113), reached through the hidden seam" do
    test "an exception out of the core trips {:internal, message} before the round's " <>
           "write, every output written 0 once and nothing after, the resource kept" do
      %{runner: runner, clock: clock, panel: panel} = rig()
      Runner.subscribe(runner)
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}]

      # The round computes y = 1, and its outputs are never written: the panel is zeroed.
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 5})
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:internal, "boom in the outputs"}}}
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      assert Runner.get!(runner, "y") == 1
      assert Runner.get!(runner, "r.out") == 1

      assert %{status: :tripped, trip: {:internal, "boom in the outputs"}, rounds: 1} =
               Runner.status(runner)

      # Nothing after: no round, no write, whatever the clock or the inputs do.
      Manual.advance(clock, 1000)
      Sim.set(panel, "panel.i.0", 0)
      Manual.advance(clock, 1000)
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      assert %{status: :tripped, rounds: 1} = Runner.status(runner)
      refute Enum.any?(Manual.pending(clock), fn {_at, pid, _message} -> pid == runner end)
      refute_received {Runner, ^runner, _event}
    end

    test "each seam trips: cycle_steps/3, a step's raise, throw and exit, and " <>
           "cycle_outputs/1, each in its words" do
      for {boom, reason} <- [
            {1, "boom in the steps"},
            {2, "boom in a step"},
            {3, "** (throw) :boom"},
            {4, "** (exit) :boom"},
            {5, "boom in the outputs"}
          ] do
        %{runner: runner, clock: clock, panel: panel} = rig()
        Sim.set(panel, "panel.i.1", boom)
        Manual.advance(clock, 10)
        assert Runner.status(runner).trip == {:internal, reason}
        assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      end
    end

    test "a step's exception keeps the resource as the steps before it left it, and " <>
           "the round's events as far as it ran" do
      text =
        "task first interval 10 priority 1\ntask slow interval 10 priority 2\n" <>
          "var_global boom dint at panel.i.1\nvar_global a dint\nvar_global b dint\n" <>
          "program c count with first\n  c.n a\nprogram d count with slow\n  d.n b\n"

      %{runner: runner, clock: clock, panel: panel} = rig(configured(text))
      Runner.subscribe(runner, [:ran, :trip])
      Sim.set(panel, "panel.i.1", 2)
      Manual.advance(clock, 10)

      # The first task's step ran and is kept, its event sent; the slow task's raised, and
      # its run is lost with it.
      assert_receive {Runner, ^runner, {:ran, "first", "c", 10}}
      assert_receive {Runner, ^runner, {:trip, {:internal, "boom in a step"}}}
      refute_received {Runner, ^runner, {:ran, "slow", _, _}}
      assert {Runner.get!(runner, "a"), Runner.get!(runner, "b")} == {2, 1}
      assert Runner.status(runner).now == 10
    end

    test "while tripped a device's change is merged and makes no round, and a host's " <>
           "request is served at once" do
      %{runner: runner, clock: clock, panel: panel} = rig()
      Sim.set(panel, "panel.i.1", 5)
      Manual.advance(clock, 10)
      assert %{status: :tripped, rounds: 1} = Runner.status(runner)

      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 0})
      assert :sys.get_state(runner).pending == %{"x" => 1, "boom" => 0}
      assert Runner.get!(runner, "x") == 0
      assert %{rounds: 1} = Runner.status(runner)
    end

    test "a trip that no wake brought cancels the wake set, and a trigger's change while " <>
           "tripped makes no round" do
      text =
        @relayed <>
          "task e single t priority 0\nvar_global t bool at panel.i.2\nvar_global hits dint\n" <>
          "program h count with e\n  h.n hits\n"

      %{runner: runner, clock: clock, panel: panel} = rig(configured(text))
      assert Enum.any?(Manual.pending(clock), fn {_at, pid, _message} -> pid == runner end)

      # The trigger's round, at once, trips: the periodic task's wake at 10 is cancelled.
      Sim.set(panel, "panel.i.1", 5)
      Sim.set(panel, "panel.i.2", 1)
      assert %{status: :tripped, rounds: 1} = Runner.status(runner)
      refute Enum.any?(Manual.pending(clock), fn {_at, pid, _message} -> pid == runner end)

      Sim.set(panel, "panel.i.2", 0)
      Sim.set(panel, "panel.i.2", 1)
      Manual.advance(clock, 100)
      assert %{status: :tripped, rounds: 1} = Runner.status(runner)
      assert Runner.get!(runner, "hits") == 1
    end

    test "a host's request waiting for the share's slot is answered at the trip" do
      text =
        "task main continuous\nvar_global boom dint at panel.i.1\nvar_global a dint\n" <>
          "program c count\n  c.n a\n"

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 1_000_000,
          steps: Boom
        )

      # A round is owed at 1, so the request waits for its slot; the round trips first.
      Manual.pass(clock, 1)
      task = Task.async(fn -> Runner.get!(runner, "a") end)
      wait_queued(runner)
      Sim.set(panel, "panel.i.1", 2)
      Manual.advance(clock, 0)
      assert Task.await(task) == 1
      assert Runner.status(runner).trip == {:internal, "boom in a step"}
    end

    test "a latched device writes nothing again at its polls, and a tripped runner " <>
           "refreshes no device" do
      %{runner: runner, clock: clock, panel: panel} = rig(configured(), poll: 10)
      Manual.advance(clock, 30)
      assert length(Sim.writes(panel)) == 4
      Sim.set(panel, "panel.i.1", 5)
      Manual.advance(clock, 10)
      assert Runner.status(runner).status == :tripped
      device = :sys.get_state(runner).devices |> hd() |> elem(1)
      :erlang.trace(device, true, [:receive])
      written = Sim.writes(panel)
      assert List.last(written) == %{"panel.q.0" => 0}

      # Its polls go on, reading, and write nothing; and the runner sends no refresh,
      # whatever a host asks of it.
      reads = Sim.reads(panel)
      Manual.advance(clock, 100)
      Runner.status(runner)
      Runner.get(runner, "x")
      Manual.advance(clock, 100)
      assert Sim.writes(panel) == written
      assert Sim.reads(panel) == reads + 20
      :erlang.trace(device, false, [:receive])
      refute_received {:trace, ^device, :receive, {:"$gen_cast", {:refresh, _, _}}}
      flush_traces(device)
    end

    test "stop/2 after a trip writes no 0 again, and closes every device" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@relayed <> "var_global z bool at drive.q.0\n"))

      Sim.set(panel, "panel.i.1", 5)
      Manual.advance(clock, 10)
      zeroed = {Sim.writes(panel), Sim.writes(drive)}

      assert zeroed ==
               {[%{"panel.q.0" => 0}, %{"panel.q.0" => 0}],
                [%{"drive.q.0" => 0}, %{"drive.q.0" => 0}]}

      assert Runner.stop(runner) == :ok
      assert {Sim.writes(panel), Sim.writes(drive)} == zeroed
      assert Sim.closed?(panel) and Sim.closed?(drive)
    end

    test "a message shaped as a device's notice, from a process that is not that " <>
           "device's, is passed over" do
      text =
        "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
          "program r relay\n  r.in x\n  r.out y\n"

      %{runner: runner, clock: clock} =
        rig(configured(text), poll: 10, idle: 100, steps: Runtime)

      # A fault in its words trips nothing.
      send(runner, {Logex.Runner.Device, self(), 0, 0, {:fault, "panel", {:error, :forged}}})
      Manual.advance(clock, 20)
      assert Runner.status(runner).status == :running

      # Nor does a "back" keep a device heard: the panel held after its read at 20 is
      # silent from 131 whatever the forged notice says.
      send(runner, {Logex.Runner.Device, self(), 0, 1_000_000, {:back, "panel", nil}})
      Runner.status(runner)
      :sys.suspend(device_pid(runner, "panel"))
      Manual.advance(clock, 111)
      assert Runner.status(runner).trip == {:io, "panel", :timeout}
    end

    # c1-runner-rounds-9 (RV-4): a message that names Logex.Runner.Device but is of no
    # notice's shape crashed the runner, raised in the sort of the notices taken together.
    test "a message of no notice's shape, though it names Logex.Runner.Device, is passed " <>
           "over, alone or among the notices a trip takes" do
      text =
        "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
          "program r relay\n  r.in x\n  r.out y\n"

      %{runner: runner, clock: clock, panel: panel} =
        rig(configured(text), poll: 10, idle: 100, steps: Runtime)

      junk = [
        {Logex.Runner.Device, self(), 0, 0, :junk},
        {Logex.Runner.Device, self(), 0, 0, {:latched, "nope", 1}},
        {Logex.Runner.Device, :pid, :restarts, :at, {:back, "panel", nil}},
        {Logex.Runner.Device, self(), 0, 0, {:fault, :panel, :forged}}
      ]

      for message <- junk, do: send(runner, message)
      Manual.advance(clock, 20)
      assert %{status: :running} = Runner.status(runner)

      # The panel's own notice in the suspended runner's mailbox, and junk behind it, which
      # the trip that takes every notice waiting passes over.
      :sys.suspend(runner)
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      for message <- junk, do: send(runner, message)
      :sys.resume(runner)
      assert %{status: :tripped, trip: {:io, "panel", {:error, :eio}}} = Runner.status(runner)
    end

    # The notice's guard reads every field, so that one bearing its device's own pid but a
    # time, or a kind, that no device sends is passed over, where taken it would leave the
    # device heard at no time, or ask a trip's reason of a kind there is none for.
    test "a message bearing its device's own pid, with a field no notice holds, is passed " <>
           "over" do
      text =
        "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
          "program r relay\n  r.in x\n  r.out y\n"

      %{runner: runner, clock: clock} =
        rig(configured(text), poll: 10, idle: 100, steps: Runtime)

      panel = device_pid(runner, "panel")

      for message <- [
            {Logex.Runner.Device, panel, 0, :later, {:back, "panel", nil}},
            {Logex.Runner.Device, panel, 0, 0, {:stuck, "panel", nil}},
            {Logex.Runner.Device, panel, :first, 0, {:latched, "panel", 110}},
            {Logex.Runner.Device, :panel, 0, 0, {:fault, "panel", {:error, :forged}}},
            {Logex.Runner.Device, panel, 0, 0, {:fault, :panel, {:error, :forged}}}
          ],
          do: send(runner, message)

      Manual.advance(clock, 20)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      Manual.advance(clock, 200)
      assert %{status: :running, trip: nil} = Runner.status(runner)
    end

    test "the hidden option's mistake, raised in the caller" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      opts = [
        configuration: configured(),
        io: %{"panel" => {Sim, sim: panel}},
        clock: {Manual, clock}
      ]

      for steps <- [Enum, :no_such_module, "Boom"] do
        raises(
          "the runner's steps: is a module with cycle_steps/3, cycle_step/2 and " <>
            "cycle_outputs/1, standing in for Logex.Runtime's, got: #{inspect(steps)}",
          fn -> Runner.start_link(opts ++ [steps: steps]) end
        )
      end
    end
  end

  # A runner on the slow stand-in, its clock in the table for it.
  defp slow(text, extra \\ []) do
    rig = rig(configured(text), Keyword.merge([steps: Slow], extra))
    :ets.insert(__MODULE__, {rig.runner, rig.clock})
    :ets.insert(__MODULE__, {{rig.runner, :sims}, [rig.drive, rig.panel]})
    rig
  end

  defp seen(runner), do: :ets.lookup_element(__MODULE__, {runner, :seen}, 2)

  # Rounds of an untimed plant on the manual clock until the runner's state is as asked.
  defp rounds_until(runner, clock, ready?), do: rounds_until(runner, clock, ready?, 400)

  defp rounds_until(runner, clock, ready?, left) when left > 0 do
    ready?.(:sys.get_state(runner)) or
      (Manual.advance(clock, 0) == :ok and rounds_until(runner, clock, ready?, left - 1))
  end

  # Decision 396 (RV-11): with no untimed program a request made while a periodic round is
  # due waits for it, so a test calls from another process and moves the clock on until
  # the call is answered, as Logex.Runner's moduledoc shows.
  defp called(fun, clock), do: calling(Task.async(fun), clock)

  # The period's writer, once its first write is answered, 5 s at most.
  defp written_once(runner), do: written_once(runner, 500)

  defp written_once(runner, tries) when tries > 0,
    do: answered(:sys.get_state(runner).retain.period, runner, tries)

  defp answered(%{writer: writer, busy: false}, _runner, _tries) when is_pid(writer), do: writer

  defp answered(_period, runner, tries) do
    Process.sleep(10)
    written_once(runner, tries - 1)
  end

  defp calling(task, clock), do: called_back(Task.yield(task, 10), task, clock)

  defp called_back({:ok, value}, _task, _clock), do: value

  defp called_back(nil, task, clock) do
    Manual.advance(clock, 0)
    calling(task, clock)
  end

  describe "the major fault (decisions 153 and 160, M5-9)" do
    # The lamp shows the bit of the panel's `faults` word that its `sel` names; a counter of
    # its own runs beside it; and a second counter on a slower task.
    @lamp "var_input faults word\nvar_input sel int\nvar_output lamp bool\n" <>
            "xic faults.[sel] ote lamp"

    @lamped """
    task fast interval 10 priority 1
    task slow interval 10 priority 2

    var_global faults word at panel.i.0
    var_global sel    int  at panel.i.1
    var_global lamp   bool at panel.q.0
    var_global y      bool at panel.q.1
    var_global a      dint
    var_global b      dint

    program l lamp with fast
      l.faults faults
      l.sel    sel
      l.lamp   lamp
    program c count with fast
      c.n a
    program d count with slow
      d.n b
    program r relay with slow
      r.in  lamp
      r.out y
    """

    defp lamped(text \\ @lamped, poll \\ 1_000_000, extra \\ []) do
      {:ok, config} =
        Configuration.compile("plant", text, %{
          "lamp" => program(@lamp, "lamp"),
          "relay" => program(@relay, "relay"),
          "count" => program(@count, "count")
        })

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          [
            configuration: config,
            io: %{"panel" => {Sim, sim: panel}},
            clock: {Manual, clock},
            poll: poll
          ] ++ extra
        )

      %{runner: runner, clock: clock, panel: panel, config: config}
    end

    defp out_of_range(task, instance, line, read),
      do:
        {:fault, task, instance,
         %Logex.Fault{
           severity: :major,
           kind: :bit_out_of_range,
           instruction: :xic,
           path: nil,
           file: nil,
           line: line,
           read: read
         }}

    test "a bit number out of range trips at the end of its step, before the round's " <>
           "write, every output 0 once and nothing after, the trip naming it" do
      %{runner: runner, clock: clock, panel: panel} = lamped()
      Runner.subscribe(runner, [:ran, :fault, :trip, :round])
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}
      assert {Runner.get!(runner, "a"), Runner.get!(runner, "b")} == {2, 2}

      # At 16 in a word: the lamp's run, and the counter's after it in the same task, then
      # the trip; the slow task's step never runs.
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      fault = out_of_range("fast", "l", 4, 16)
      assert_receive {Runner, ^runner, {:ran, "fast", "l", 20}}
      assert_receive {Runner, ^runner, ^fault}
      assert_receive {Runner, ^runner, {:ran, "fast", "c", 20}}
      assert_receive {Runner, ^runner, {:trip, ^fault}}
      refute_received {Runner, ^runner, {:ran, "slow", _, 20}}
      refute_received {Runner, ^runner, {:round, 20, _}}
      assert %{status: :tripped, trip: ^fault} = Runner.status(runner)

      written = Sim.writes(panel)
      assert List.last(written) == %{"panel.q.0" => 0, "panel.q.1" => 0}
      Manual.advance(clock, 1000)
      Sim.set(panel, "panel.i.1", 3)
      Manual.advance(clock, 1000)
      assert Sim.writes(panel) == written

      # The faulting step's instances as its run left them, the later step's as the round
      # before: `a` counted, `b` not, and `r` never saw the lamp go off.
      assert {Runner.get!(runner, "a"), Runner.get!(runner, "b")} == {3, 2}
      assert Runner.get!(runner, "l.lamp") == 0
      assert Runner.get!(runner, "r.in") == 1
    end

    # M5-15's review, which the runner walk met: a device whose next write fails, the
    # round tripping on a major fault before its write, takes the failure with the trip's
    # 0; the runner keeps its first reason, the device the outputs it last took. Since
    # decision 262 status/1 names the device, whose outputs are not known to be 0, and its
    # poll tries the 0 again (below); with no poll in the time, nothing is written until a
    # restart's first round writes it, as before.
    test "a trip's 0 that fails names its device in status/1, the first reason kept, until a restart" do
      %{runner: runner, clock: clock, panel: panel} = lamped()
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}
      assert Runner.status(runner).unzeroed == []
      written = Sim.writes(panel)

      Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      fault = out_of_range("fast", "l", 4, 16)
      assert %{status: :tripped, trip: ^fault, unzeroed: ["panel"]} = Runner.status(runner)
      assert Sim.writes(panel) == written
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}

      Manual.advance(clock, 1000)
      assert %{status: :tripped, trip: ^fault, unzeroed: ["panel"]} = Runner.status(runner)
      assert Sim.writes(panel) == written

      Sim.set(panel, "panel.i.1", 0)
      assert Runner.restart(runner, :cold) == :ok
      assert %{status: :running, unzeroed: []} = Runner.status(runner)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 0, "panel.q.1" => 0}
      assert length(Sim.writes(panel)) == length(written) + 1
    end

    # Decision 262: while the runner is tripped, a device whose adapter did not take the
    # trip's 0 is written its 0 again at every poll, and nothing else, until one is taken,
    # status/1 naming it until then; the first reason is kept, and a restart releases and
    # writes as before.
    # c5-tests-4 (RV-4): a set past 32 members is in no order of its names, so status/1's
    # `unzeroed` is sorted: forty devices whose trip's 0 their adapters do not take, named
    # in device-name order.
    test "status/1 names the devices whose 0 was not taken in device-name order past 32" do
      names = for i <- 0..39, do: "d#{String.pad_leading("#{i}", 2, "0")}"

      text =
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global boom dint at panel.i.1\n" <>
          Enum.map_join(names, "", &"var_global y#{&1} bool at #{&1}.q.0\n") <>
          Enum.map_join(
            names,
            "",
            &"program r#{&1} relay with fast\n  r#{&1}.in x\n  r#{&1}.out y#{&1}\n"
          )

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)
      sims = Map.new(names, fn name -> {name, elem(Sim.start_link(clock: clock), 1)} end)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io:
            Map.new(sims, fn {name, sim} -> {name, {Sim, sim: sim}} end)
            |> Map.put("panel", {Sim, sim: panel}),
          clock: {Manual, clock},
          poll: 1_000_000,
          steps: Boom
        )

      # The next round, at 10, raises in its step, and the trip's 0 fails at every device.
      for {_name, sim} <- sims, do: Sim.fail(sim, :write, {:error, :gone})
      Sim.set(panel, "panel.i.1", 2)
      Manual.advance(clock, 10)
      assert %{status: :tripped, unzeroed: unzeroed} = Runner.status(runner)
      assert unzeroed == names
      Runner.stop(runner)
    end

    test "a trip's 0 that fails is tried again at every poll until it is taken" do
      # Polls at 7, 14, 21, …, apart from the fast task's rounds at 10, 20, ….
      %{runner: runner, clock: clock, panel: panel} = lamped(@lamped, 7)
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 15)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}

      # The trip's 0, at 20, and the polls' at 21 and 28 fail; the poll's at 35 is taken.
      for _ <- 1..3, do: Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 5)
      fault = out_of_range("fast", "l", 4, 16)
      assert %{status: :tripped, trip: ^fault, unzeroed: ["panel"]} = Runner.status(runner)
      written = Sim.writes(panel)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}

      Manual.advance(clock, 1)
      assert %{trip: ^fault, unzeroed: ["panel"]} = Runner.status(runner)
      assert Sim.writes(panel) == written

      Manual.advance(clock, 7)
      assert %{trip: ^fault, unzeroed: ["panel"]} = Runner.status(runner)
      assert Sim.writes(panel) == written

      Manual.advance(clock, 7)
      assert %{status: :tripped, trip: ^fault, unzeroed: []} = Runner.status(runner)
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0, "panel.q.1" => 0}]
      assert Sim.outputs(panel) == %{"panel.q.0" => 0, "panel.q.1" => 0}

      # Taken once, it is written nothing more, however the inputs change.
      Sim.set(panel, "panel.i.1", 3)
      Manual.advance(clock, 100)
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0, "panel.q.1" => 0}]
      assert %{status: :tripped, trip: ^fault, unzeroed: []} = Runner.status(runner)

      assert Runner.restart(runner, :cold) == :ok
      assert %{status: :running, unzeroed: []} = Runner.status(runner)
      assert length(Sim.writes(panel)) > length(written) + 1
    end

    # Decision 262: a restart refused latches every device again, its 0 written once more,
    # and status/1 names afresh the devices whose 0 that write does not take, so one named
    # before whose new 0 is taken is named no more.
    test "a restart refused whose 0 a device named before takes drops its name" do
      %{runner: runner, clock: clock, panel: panel} = lamped()
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      fault = out_of_range("fast", "l", 4, 16)
      assert %{status: :tripped, trip: ^fault, unzeroed: ["panel"]} = Runner.status(runner)
      written = Sim.writes(panel)

      Sim.fail(panel, :read, {:value, [7], 1})

      assert Runner.restart(runner, :cold) ==
               {:error, {:io_init, "panel", {:unknown_address, "panel.i.7"}}}

      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0, "panel.q.1" => 0}]
      assert %{status: :tripped, trip: ^fault, unzeroed: []} = Runner.status(runner)
    end

    # Decision 286: a stop of a tripped runner tries the 0 once more on each device whose
    # trip's 0 its adapter has not taken, the one status/1 names, and closes it, whether or
    # not that 0 is taken, as decision 116's every output 0 once; a device whose 0 was taken
    # is written nothing again (above, "stop/2 after a trip writes no 0 again").
    test "a stop of a tripped runner tries the 0 once more on a device still named, then " <>
           "closes it" do
      %{runner: runner, clock: clock, panel: panel} = lamped()
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)
      written = Sim.writes(panel)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}

      assert Runner.stop(runner) == :ok
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0, "panel.q.1" => 0}]
      assert Sim.outputs(panel) == %{"panel.q.0" => 0, "panel.q.1" => 0}
      assert Sim.closed?(panel)
    end

    test "a stop of a tripped runner whose device fails its last 0 too closes it anyway" do
      %{runner: runner, clock: clock, panel: panel, config: config} = lamped()
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      for _ <- 1..2, do: Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)
      written = Sim.writes(panel)

      assert Runner.stop(runner) == :ok
      assert Sim.writes(panel) == written
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}
      assert Sim.closed?(panel)

      # The review of decisions 286-289: Sim.writes/1 records only the writes taken, so the
      # last 0 is seen to be tried by the failure it used up: a runner opened on the panel
      # afterwards meets no failure left queued, and its first round's write is taken.
      Sim.set(panel, "panel.i.1", 15)

      {:ok, again} =
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 1_000_000
        )

      assert %{status: :running, trip: nil} = Runner.status(again)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 1, "panel.q.1" => 1}
      assert Runner.stop(again) == :ok
    end

    # The review of decisions 286-289: a last 0 that hangs is bounded as every close is, by
    # the device's deadline, the idle watchdog and a poll period in real time (decision
    # 116's close): the stop returns :ok once it passes, the device killed, its adapter's
    # close never called and its outputs as they were. Before decision 286 the close wrote
    # nothing and so closed at once.
    @tag :capture_log
    test "a stop of a tripped runner whose last 0 hangs returns once the device's deadline " <>
           "passes, the device killed and its adapter not closed" do
      %{runner: runner, clock: clock, panel: panel} = lamped(@lamped, 50, idle: 300)
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)
      written = Sim.writes(panel)

      device = Process.monitor(device_pid(runner, "panel"))
      Sim.fail(panel, :write, :hang)
      {took, :ok} = :timer.tc(fn -> Runner.stop(runner) end, :millisecond)
      assert took >= 350 and took < 3000
      assert_receive {:DOWN, ^device, :process, _, :killed}, 5000
      assert Sim.writes(panel) == written
      assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}
      refute Sim.closed?(panel)
    end

    # Decision 286 in the device's close at its runner's death (decision 115's "where it had
    # not"): a tripped runner killed, a device whose 0 was not taken tries it once more.
    @tag :capture_log
    test "a tripped runner killed: a device still named tries its 0 once more as it closes" do
      %{runner: runner, clock: clock, panel: panel} = lamped()
      Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 15})
      Manual.advance(clock, 10)
      Sim.fail(panel, :write, {:error, :eio})
      Sim.set(panel, "panel.i.1", 16)
      Manual.advance(clock, 10)
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)
      written = Sim.writes(panel)

      device = Process.monitor(device_pid(runner, "panel"))
      Process.unlink(runner)
      Process.exit(runner, :kill)
      assert_receive {:DOWN, ^device, :process, _, _}, 5000
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0, "panel.q.1" => 0}]
      assert Sim.closed?(panel)
    end

    test "a step that meets two major faults trips for the first, in the order its " <>
           "instances run" do
      text = """
      task fast interval 10 priority 1
      var_global faults word at panel.i.0
      var_global sel    int  at panel.i.1
      var_global sel2   int  at panel.i.2
      var_global lamp   bool at panel.q.0
      var_global lamp2  bool at panel.q.1
      program l lamp with fast
        l.faults faults
        l.sel    sel
        l.lamp   lamp
      program l2 lamp with fast
        l2.faults faults
        l2.sel    sel2
        l2.lamp   lamp2
      """

      %{runner: runner, clock: clock, panel: panel} = lamped(text)
      Runner.subscribe(runner, [:fault, :trip])
      Sim.set(panel, %{"panel.i.1" => 16, "panel.i.2" => -1})
      Manual.advance(clock, 10)
      first = out_of_range("fast", "l", 4, 16)
      second = out_of_range("fast", "l2", 4, -1)
      assert_receive {Runner, ^runner, ^first}
      assert_receive {Runner, ^runner, ^second}
      assert_receive {Runner, ^runner, {:trip, ^first}}
      assert Runner.status(runner).trip == first
    end

    test "a host driving the resource through cycle/3 runs every due step and sees the event" do
      {:ok, config} =
        Configuration.compile("plant", @lamped, %{
          "lamp" => program(@lamp, "lamp"),
          "relay" => program(@relay, "relay"),
          "count" => program(@count, "count")
        })

      {runtime, _outputs, _events} = Runtime.cycle(Runtime.start(config), 0, %{"sel" => 1})
      {runtime, outputs, events} = Runtime.cycle(runtime, 10, %{"sel" => 16})
      assert out_of_range("fast", "l", 4, 16) in events
      assert {:ran, "slow", "d", 10} in events
      assert Runtime.get!(runtime, "b") == 2
      assert outputs == %{"lamp" => 0, "y" => 0}
    end

    test "the untimed programs' step trips as a timed task's does, under the continuous task" do
      text =
        "task main continuous\nvar_global faults word at panel.i.0\n" <>
          "var_global sel int at panel.i.1\nvar_global lamp bool at panel.q.0\n" <>
          "program l lamp\n  l.faults faults\n  l.sel sel\n  l.lamp lamp\n"

      %{runner: runner, clock: clock, panel: panel} = lamped(text)
      Sim.set(panel, "panel.i.1", -1)
      Manual.advance(clock, 1)
      assert Runner.status(runner).trip == out_of_range("main", "l", 4, -1)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 0}
    end

    test "a minor fault trips nothing" do
      text =
        "task fast interval 10 priority 1\nvar_global z dint at panel.i.0\n" <>
          "var_global q dint at panel.q.0\nprogram v divide with fast\n  v.z z\n  v.q q\n"

      {:ok, config} =
        Configuration.compile("plant", text, %{
          "divide" => program("var_input z dint\nvar_output q dint\ndiv 10 z q", "divide")
        })

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 1_000_000
        )

      Manual.advance(clock, 30)
      assert %{status: :running, rounds: 4} = Runner.status(runner)
    end

    test "a restart, cold or warm, runs again once the number is back in range" do
      for mode <- [:cold, :warm] do
        %{runner: runner, clock: clock, panel: panel} = lamped()
        Sim.set(panel, %{"panel.i.0" => 0x8000, "panel.i.1" => 16})
        Manual.advance(clock, 10)
        assert Runner.status(runner).trip == out_of_range("fast", "l", 4, 16)

        Sim.set(panel, "panel.i.1", 15)
        assert :ok = Runner.restart(runner, mode)
        assert %{status: :running} = Runner.status(runner)
        Manual.advance(clock, 10)
        assert Sim.outputs(panel) == %{"panel.q.0" => 1, "panel.q.1" => 1}
      end
    end

    # A step that met a major fault and outlasted its watchdog is tripped for the fault,
    # which came first (decision 211).
    test "a fault and a watchdog on one step trip for the fault" do
      text =
        "task fast interval 10 priority 1 watchdog 50\nvar_global faults word at panel.i.0\n" <>
          "var_global sel int at panel.i.1\nvar_global fast_ms dint at panel.i.2\n" <>
          "var_global lamp bool at panel.q.0\n" <>
          "program l lamp with fast\n  l.faults faults\n  l.sel sel\n  l.lamp lamp\n"

      {:ok, config} =
        Configuration.compile("plant", text, %{"lamp" => program(@lamp, "lamp")})

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 1_000_000,
          steps: Slow
        )

      :ets.insert(__MODULE__, {runner, clock})
      Sim.set(panel, %{"panel.i.1" => 16, "panel.i.2" => 51})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == out_of_range("fast", "l", 4, 16)
    end
  end

  describe "the watchdogs (decisions 110, 111, 126 and 128)" do
    test "a timed task's run that outlasts its watchdog trips before its round's write, " <>
           "naming it; one that takes exactly its watchdog does not" do
      text =
        "task fast interval 10 priority 1 watchdog 50\nvar_global x bool at panel.i.0\n" <>
          "var_global fast_ms dint at panel.i.1\nvar_global y bool at panel.q.0\n" <>
          "program r relay with fast\n  r.in x\n  r.out y\n"

      %{runner: runner, clock: clock, panel: panel} = slow(text)
      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.1", 50)
      Manual.advance(clock, 10)

      # Decision 396 (RV-11): the round at 10 took 50 ms, so the round due at 20 is owed
      # and the call waits for it, which takes 50 ms too, where it was served at once.
      assert %{status: :running, runs: %{"fast" => {50, 50}}} =
               called(fn -> Runner.status(runner) end, clock)

      # The next round, late, takes 51 ms: y = 1 is computed and never written.
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 51})
      Manual.advance(clock, 50)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:task, "fast", 51, 50}}}}
      assert Runner.status(runner).trip == {:watchdog, {:task, "fast", 51, 50}}
      assert Runner.get!(runner, "y") == 1
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      assert Runner.status(runner).runs["fast"] == {51, 50}
    end

    test "an event task's run is watched as a periodic one's" do
      text =
        "task e single t priority 0 watchdog 20\nvar_global t bool at panel.i.0\n" <>
          "var_global e_ms dint at panel.i.1\nvar_global hits dint at panel.q.0\n" <>
          "program c count with e\n  c.n hits\n"

      %{runner: runner, panel: panel} = slow(text)
      Sim.set(panel, "panel.i.1", 20)
      Sim.set(panel, "panel.i.0", 1)
      assert Runner.status(runner).status == :running
      Sim.set(panel, %{"panel.i.0" => 0, "panel.i.1" => 21})
      Sim.set(panel, "panel.i.0", 1)
      assert Runner.status(runner).trip == {:watchdog, {:task, "e", 21, 20}}
      assert Runner.get!(runner, "hits") == 2
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 0}
    end

    test "a round that outlasts the continuous task's watchdog trips, naming each step " <>
           "with its time, a slow timed task's among them; one of exactly it does not" do
      text =
        "task main continuous watchdog 200\ntask fan interval 1000 priority 2 watchdog 2000\n" <>
          "var_global fan_ms dint at panel.i.0\nvar_global main_ms dint at panel.i.1\n" <>
          "var_global a dint\nvar_global b dint at panel.q.0\n" <>
          "program f count with fan\n  f.n a\nprogram m count\n  m.n b\n"

      %{runner: runner, clock: clock, panel: panel} = slow(text)
      Sim.set(panel, "panel.i.0", 150)
      Manual.advance(clock, 999)
      Sim.set(panel, "panel.i.1", 50)

      # At 1000 the fan's run, 150 ms, and the box counter's, 50, make the round's 200.
      # A round is owed, so a host's call would wait for the share's slot: the runner's
      # state is read through :sys.
      Manual.advance(clock, 1)

      assert %{status: :running, longest: %{"main" => 200, "fan" => 150}} =
               :sys.get_state(runner)

      # Back to back, 50 ms a round, to 2000, where the fan's run takes 151.
      Sim.set(panel, "panel.i.0", 151)
      Manual.advance(clock, 800)

      assert Runner.status(runner).trip ==
               {:watchdog, {:round, "main", 201, 200, [{"fan", 151}, {"main", 50}]}}

      assert Runner.status(runner).now == 2000

      # The round's count is never written: the panel's output is 0, written once after
      # the last count, and nothing after.
      Manual.advance(clock, 100)
      assert [%{"panel.q.0" => 0}, %{"panel.q.0" => last} | _] = Enum.reverse(Sim.writes(panel))
      assert last > 0
    end

    test "a round where no continuous task is declared is named :none, 500 ms" do
      text =
        "task fan interval 1000 priority 2\nvar_global none_ms dint at panel.i.0\n" <>
          "var_global b dint\nprogram m count\n  m.n b\n"

      %{runner: runner, clock: clock, panel: panel} = slow(text)
      Sim.set(panel, "panel.i.0", 500)
      Manual.advance(clock, 1)
      assert :sys.get_state(runner).status == :running
      Sim.set(panel, "panel.i.0", 501)
      Manual.advance(clock, 0)
      assert Runner.status(runner).trip == {:watchdog, {:round, :none, 501, 500, [{:none, 501}]}}
    end

    test "a host's request served whole that takes longer than the idle watchdog trips " <>
           "once answered; a restart is not timed by it" do
      start = fn idle ->
        {:ok, clock} = Manual.start_link()
        {:ok, panel} = Sim.start_link(clock: clock)

        {:ok, runner} =
          Runner.start_link(
            configuration: configured(),
            io: %{"panel" => {Sim, sim: panel}},
            clock: {Ticks, {clock, 3}},
            poll: 1_000_000,
            idle: idle
          )

        {runner, clock}
      end

      # Decision 396 (RV-11): every reading of this clock takes 3 ms, a round's among them,
      # so a round is due as each call comes, which waits for it, where it was served at
      # once: each call from another process, the clock moved on until it is answered.
      {runner, clock} = start.(3)
      assert called(fn -> Runner.get(runner, "x") end, clock) == {:ok, 0}
      assert called(fn -> Runner.status(runner) end, clock).status == :running

      {runner, clock} = start.(2)
      assert called(fn -> Runner.get(runner, "x") end, clock) == {:ok, 0}
      # Decision 352 (RV-6): the trip names the runner's own work it was met in, the get.
      assert Runner.status(runner).trip == {:watchdog, {:idle, 3, :get}}
      assert Runner.restart(runner, :cold) == :ok
      assert called(fn -> Runner.status(runner) end, clock).status == :running
    end
  end

  # Decision 352 (RV-6): a trip met during the runner's own work names that work,
  # `{:watchdog, {:idle, ms, work}}`, the request a host made by the function it called,
  # an edit's step, or the period's hand-off to its writer, where it was `{:watchdog,
  # {:idle, ms}}`; and a plant past the bound still trips, every output 0.
  # Decision 461 (RV-6): a runner that wakes late, its own wake past its time by more than
  # the idle watchdog, lets its devices run before it judges them, a poll period, their
  # word taken after the wake heard no earlier than it, so that only a device still silent
  # after its turn trips the line; a hung device still trips, at once once the runner is
  # on time; and the wake's lateness shows in `status/1`'s `latest_wake`, a refresh's as a
  # round's. The task runs once a second, so that the wakes are the refreshes'.
  describe "a runner that wakes late lets its devices run first (decision 461)" do
    # RV-30's review (F4): these plants need a poll period of 10 ms and an idle watchdog
    # of 50 for their arithmetic on the manual clock, and the runner gives each call to a
    # device that long in real time too, 60 ms, whatever its clock reads (decisions 125,
    # 128 and 348). The start's first round writes the panel inside `start_link/1`: on a
    # machine so loaded that the panel's process, or the simulated device's behind it, is
    # kept off a core past the 60 ms, the runner trips there, `{:io, "panel", :timeout}`,
    # before the test's first step, and the test failed at whatever it next looked at.
    # The set-up looks at the start, so that such a run names its cause; it changes what
    # a held machine does to the plant in nothing (decision 578).
    defp started!(runner) do
      status = Runner.status(runner)

      assert %{status: :running, trip: nil} = status,
             "the runner tripped at its start, #{inspect(status.trip)}, after " <>
               "#{status.rounds} rounds: its first write to a device has the idle " <>
               "watchdog and a poll period of real time, 60 ms in this plant, and the " <>
               "machine held the device longer; run the test again alone " <>
               "(PLAN.md, RV-30's review, F4)"

      runner
    end

    defp stalled do
      {:ok, clock} = Manual.start_link()
      {:ok, agent} = Agent.start_link(fn -> %{runner: nil, stall: 0, lag: 0} end)
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(String.replace(@relayed, "interval 10", "interval 1000")),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Stalled, {clock, agent}},
          poll: 10,
          idle: 50
        )

      started!(runner)
      Agent.update(agent, &%{&1 | runner: runner})
      :ok = Runner.subscribe(runner, [:trip])
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 1000)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      %{runner: runner, clock: clock, agent: agent, panel: panel}
    end

    defp stall(agent, ms, lag \\ 0), do: Agent.update(agent, &%{&1 | stall: ms, lag: lag})

    test "a wake late by more than the idle watchdog trips no device that then polls" do
      %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled()
      assert Runner.status(runner).latest_wake == 0

      # The runner's next wake read 100 ms late, the panel's polls not yet run: where the
      # runner judged the panel at once, 100 ms unheard against 50 + 10, and tripped
      # `{:io, "panel", :timeout}`, it waits a poll period for it.
      stall(agent, 100)
      Manual.advance(clock, 10)
      Manual.advance(clock, 200)
      refute_received {Runner, ^runner, {:trip, _reason}}
      assert %{status: :running, trip: nil, latest_wake: late} = Runner.status(runner)
      assert late >= 100
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      Sim.set(panel, "panel.i.0", 0)
      Manual.advance(clock, 1000)
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}
    end

    test "a device's word taken after the late wake is heard no earlier than the wake" do
      %{runner: runner, clock: clock, agent: agent} = stalled()

      # The panel's readings 100 ms behind the runner's as it polls after the wake, as a
      # device that read its clock before the machine stopped it: its word counts from the
      # wake, where it was 100 ms old and the runner tripped once its turn was over.
      stall(agent, 100, 100)
      Manual.advance(clock, 10)
      Manual.advance(clock, 30)
      stall(agent, 0, 0)
      Manual.advance(clock, 200)
      refute_received {Runner, ^runner, {:trip, _reason}}
      assert %{status: :running, trip: nil} = Runner.status(runner)
    end

    # RV-6's review: the test's name said "every output 0", which a hung device, killed,
    # never writes: its outputs are left to it, as every hung device's are (decision 114).
    test "a hung device still trips once its turn is over, killed, its outputs left to it" do
      %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled()
      hung = device_pid(runner, "panel")
      :sys.suspend(hung)

      # The late wake judges no device; the next on time, a poll period on, finds the
      # panel silent after its turn and trips.
      stall(agent, 100)
      Manual.advance(clock, 10)
      assert Runner.status(runner).status == :running
      Manual.advance(clock, 20)
      assert_receive {Runner, ^runner, {:trip, {:io, "panel", :timeout}}}

      assert %{status: :tripped, trip: {:io, "panel", :timeout}, unzeroed: ["panel"]} =
               Runner.status(runner)

      refute Process.alive?(hung)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
    end

    # RV-6's review: the thresholds, each pinned. A wake late by the idle watchdog exactly
    # is the runner's own lateness within its watchdog, and judges at once, as every wake
    # did before decision 461: only one later than that gives the devices a turn.
    test "a wake late by no more than the idle watchdog judges the devices at once" do
      %{runner: runner, clock: clock, agent: agent} = stalled()
      :sys.suspend(device_pid(runner, "panel"))

      # The panel last heard at 1000; at 1040 within 50 + 10 still.
      Manual.advance(clock, 40)
      assert Runner.status(runner).status == :running

      # The wake at 1050 read 50 ms late, at 1100: the panel 100 ms unheard trips.
      stall(agent, 50)
      Manual.advance(clock, 10)

      assert %{status: :tripped, trip: {:io, "panel", :timeout}, latest_wake: 50} =
               Runner.status(runner)
    end

    test "the devices' turn is one poll period: a hung one trips at the look a poll period " <>
           "after the late wake" do
      %{runner: runner, clock: clock, agent: agent} = stalled()
      :sys.suspend(device_pid(runner, "panel"))

      # The wake at 1010 read at 1110, the turn; the next wake, at 1120, a poll period on,
      # is the first look after it, and trips.
      stall(agent, 100)
      Manual.advance(clock, 10)
      assert %{status: :running, latest_wake: 100} = Runner.status(runner)
      Manual.advance(clock, 9)
      assert Runner.status(runner).status == :running
      Manual.advance(clock, 1)
      assert %{status: :tripped, trip: {:io, "panel", :timeout}} = Runner.status(runner)
    end

    test "a device's word taken in its turn counts from the late wake, and its silence " <>
           "after trips once the idle watchdog and a poll period have passed since" do
      %{runner: runner, clock: clock, agent: agent} = stalled()

      # The wake at 1010 read at 1110, the turn; the panel's polls due meanwhile run in
      # its turn, each reading its clock 100 ms behind, its word heard at 1110.
      stall(agent, 100, 100)
      Manual.advance(clock, 10)
      Manual.advance(clock, 0)
      stall(agent, 0, 0)

      # Then it hangs: heard at 1110, it is within 50 + 10 at 1170 and past it at 1180.
      :sys.suspend(device_pid(runner, "panel"))
      Manual.advance(clock, 60)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      Manual.advance(clock, 10)
      assert %{status: :tripped, trip: {:io, "panel", :timeout}} = Runner.status(runner)
    end

    # RV-6's review: the runner's lateness is seen by the look, whatever brought it there.
    # A runner the machine stopped took a device's change before its overdue wake, ran
    # the round the change made, and judged its devices at once, as though on time,
    # tripping a healthy drive whose polls were not yet run.
    test "a round a device's change makes before the runner's overdue wake lets the " <>
           "devices run first, as the wake would" do
      {:ok, clock} = Manual.start_link()
      {:ok, agent} = Agent.start_link(fn -> %{runner: nil, stall: 0, lag: 0} end)
      {:ok, panel} = Sim.start_link(clock: clock, reports: true)
      {:ok, drive} = Sim.start_link(clock: clock)

      text =
        String.replace(@relayed, "interval 10", "interval 1000") <>
          "var_global z bool at drive.i.0\ntask e single t priority 0\n" <>
          "var_global t bool at panel.i.2\nvar_global hits dint\n" <>
          "program h count with e\n  h.n hits\n"

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}},
          clock: {Stalled, {clock, agent}},
          poll: 10,
          idle: 50
        )

      Agent.update(agent, &%{&1 | runner: runner})
      :ok = Runner.subscribe(runner, [:trip])
      Manual.advance(clock, 1000)

      # The runner's next reading 100 ms late, at the panel's change, its wake at 1010 not
      # yet taken: the round runs, the drive unjudged, and the drive, heard in its turn,
      # never trips.
      stall(agent, 100)
      Sim.set(panel, "panel.i.2", 1)
      assert %{status: :running, trip: nil, latest_wake: late} = Runner.status(runner)
      assert late > 50
      assert Runner.get!(runner, "hits") == 1
      Manual.advance(clock, 200)
      refute_received {Runner, ^runner, {:trip, _reason}}
      assert %{status: :running, trip: nil} = Runner.status(runner)
    end
  end

  describe "a device unheard for four idle watchdogs and a poll period trips however late " <>
             "the runner (decision 484)" do
    # The panel that reports and an input card, the drive, on the stalled clock, idle 50
    # and a poll period of 10: the cap is 4 * 50 + 10 = 210 ms unheard.
    defp stalled_with_card do
      {:ok, clock} = Manual.start_link()
      {:ok, agent} = Agent.start_link(fn -> %{runner: nil, stall: 0, lag: 0} end)
      {:ok, panel} = Sim.start_link(clock: clock)
      {:ok, drive} = Sim.start_link(clock: clock)

      text =
        String.replace(@relayed, "interval 10", "interval 1000") <>
          "var_global z bool at drive.i.0\n"

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}},
          clock: {Stalled, {clock, agent}},
          poll: 10,
          idle: 50
        )

      started!(runner)
      Agent.update(agent, &%{&1 | runner: runner})
      :ok = Runner.subscribe(runner, [:trip])
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 1000)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      %{runner: runner, clock: clock, agent: agent, panel: panel}
    end

    # The review's probe (RV-6's review, question 3): every wake 100 ms late, a hung input
    # card. Each late look gives a turn of its own, so the line ran on the card's last
    # inputs, `status: :running`, until a wake came on time; now the card, last heard at
    # 1000, is judged against the cap at every look: 110 ms unheard at the wake at 1010
    # read at 1110, 220 ms at the next, at 1120 read at 1220, past the cap, and the line
    # trips there, every output 0, the card killed.
    # DOC-1's close (decision 605; RV-34), the 220 ms root-caused: the runner judges a
    # device only when it looks, at a wake it reads, and the looks here come 110 ms apart,
    # a poll period and the 100 ms each wake is late, so the card is found past the cap at
    # the first look after it, 220 ms unheard, where 210 ms is the cap; a trip "within the
    # cap" would need a look between, which a runner that is late takes none of. The name
    # says what the test holds, the first look past the cap; its bound is unchanged.
    test "a hung input card while every wake is late trips at the first look past the cap, " <>
           "every output 0" do
      %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled_with_card()
      hung = device_pid(runner, "drive")
      :sys.suspend(hung)

      stall(agent, 100)
      Manual.advance(clock, 10)
      assert %{status: :running, trip: nil, latest_wake: 100} = Runner.status(runner)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}

      stall(agent, 100)
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:io, "drive", :timeout}}}

      assert %{status: :tripped, trip: {:io, "drive", :timeout}, unzeroed: ["drive"]} =
               Runner.status(runner)

      refute Process.alive?(hung)
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}
    end

    # The cap pinned: a device unheard for four times the idle watchdog and a poll period
    # exactly is spared in a turn, and one a millisecond longer is not, at the late look
    # itself, counted from when it was last heard, at 1000.
    # Decision 490 (RV-19): the look at 1211 comes 211 ms after the round's at 1000, more
    # than the cap, and so names the runner's lateness, `{:watchdog, {:late, 211}}`, where
    # it named the panel `{:io, "panel", :timeout}` (decision 484); the panel, hung, takes
    # no 0 and is named in `unzeroed`. The cap a device is named by is pinned below at a
    # look that comes within the cap of the last.
    test "a turn spares a device unheard for the cap exactly, and not a millisecond longer" do
      %{runner: runner, clock: clock, agent: agent} = stalled()
      :sys.suspend(device_pid(runner, "panel"))

      # The wake at 1010 read at 1210: the panel 210 ms unheard, the cap.
      stall(agent, 200)
      Manual.advance(clock, 10)
      assert %{status: :running, trip: nil, latest_wake: 200} = Runner.status(runner)

      %{runner: runner, clock: clock, agent: agent} = stalled()
      :sys.suspend(device_pid(runner, "panel"))

      # The wake at 1010 read at 1211: 211 ms unheard, past the cap, trips at once, and
      # 211 ms after the last look, the runner's own lateness.
      stall(agent, 201)
      Manual.advance(clock, 10)

      assert %{status: :tripped, trip: {:watchdog, {:late, 211}}, latest_wake: 201} =
               Runner.status(runner)
    end

    # Decision 490 (RV-19): the cap pinned where a device is named, at a look that comes
    # within the cap of the last: the wake at 1010 read at 1110, the panel 110 ms unheard,
    # in its turn; the wake at 1120 read at 1210, 100 ms after that look, the panel 210 ms
    # unheard, the cap, spared; read at 1211, 211 ms, past it, the panel named and killed,
    # `{:io, "panel", :timeout}`, as decisions 484 and 489 have it.
    test "a look within the cap of the last names a device unheard past the cap, and spares " <>
           "one unheard for the cap exactly" do
      for {stall, trip} <- [{90, nil}, {91, {:io, "panel", :timeout}}] do
        %{runner: runner, clock: clock, agent: agent} = stalled()
        hung = device_pid(runner, "panel")
        :sys.suspend(hung)
        stall(agent, 100)
        Manual.advance(clock, 10)
        assert %{status: :running, trip: nil, latest_wake: 100} = Runner.status(runner)
        stall(agent, stall)
        Manual.advance(clock, 10)
        assert %{trip: ^trip, latest_wake: 100} = Runner.status(runner), "#{stall} ms late"
        assert Process.alive?(hung) == (trip == nil)
      end
    end
  end

  # Decision 490 (RV-19): a trip the runner's own lateness causes names the lateness, so
  # that the operator goes to the computer and not to a healthy card: a look that comes more
  # than decision 484's cap after the runner's last look, or the end of its last round,
  # finds every device unheard past the cap by that alone, and trips `{:watchdog, {:late,
  # ms}}`, `ms` the time since that look, every output 0, no device killed, where it named
  # the first device in name order, `{:io, "drive", :timeout}`, killed (RV-18's review,
  # its probe 484S). The cap 4 * 50 + 10 = 210 ms, as above.
  describe "a look more than the cap after the runner's last trips the runner's lateness " <>
             "(decision 490)" do
    # RV-18's review's probe 484S: one wake 211 ms late, every card healthy. The round at
    # 1000 is the last look, the wake at 1010 is read at 1221, 221 ms after it.
    test "one wake late past the cap, every card healthy, trips the lateness, every output " <>
           "0, no card killed" do
      %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled_with_card()
      cards = for name <- ["drive", "panel"], do: device_pid(runner, name)
      stall(agent, 211)
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:late, 221}}}}

      assert %{
               status: :tripped,
               trip: {:watchdog, {:late, 221}},
               latest_wake: 211,
               unzeroed: []
             } = Runner.status(runner)

      assert Enum.all?(cards, &Process.alive?/1)
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}

      # The cards' polls the stall held run, and the line comes back on a restart.
      Manual.advance(clock, 10)
      assert Runner.restart(runner, :warm) == :ok
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      Manual.advance(clock, 1000)
      assert %{status: :running, trip: nil} = Runner.status(runner)
    end

    # The threshold pinned, the hung panel unheard past the cap at both looks: the wake at
    # 1010 read at 1110, its turn, the last look; the wake at 1120 read 210 ms after it, at
    # 1320, names the panel, and read 211 ms after it, at 1321, names the lateness.
    test "a look the cap exactly after the last names the device, and one a millisecond " <>
           "later the lateness" do
      for {stall, trip} <- [{200, {:io, "panel", :timeout}}, {201, {:watchdog, {:late, 211}}}] do
        %{runner: runner, clock: clock, agent: agent} = stalled()
        :sys.suspend(device_pid(runner, "panel"))
        stall(agent, 100)
        Manual.advance(clock, 10)
        assert %{status: :running, trip: nil} = Runner.status(runner)
        stall(agent, stall)
        Manual.advance(clock, 10)
        assert %{status: :tripped, trip: ^trip} = Runner.status(runner), "#{stall} ms late"
      end
    end

    # RV-19's review, finding 2 (its probes P490a and P490g): the lateness is named only
    # where the look finds every device unheard past the cap. One wake read 201 ms late,
    # 211 ms after the round at 1000, past the cap: the panel and the drive polled at 1010
    # and were heard then, 201 ms before the look, within the cap, so nothing trips, as
    # the same wake 210 ms late, the cards 210 ms unheard, the cap; 211 ms late, the cards
    # 211 ms unheard, past it, is the probe 484S above, the lateness.
    test "a look past the cap that finds every card heard within it trips nothing" do
      for late <- [201, 210] do
        %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled_with_card()
        cards = for name <- ["drive", "panel"], do: device_pid(runner, name)
        stall(agent, late)
        Manual.advance(clock, 10)

        assert %{status: :running, trip: nil, latest_wake: ^late} = Runner.status(runner),
               "#{late} ms late"

        assert Enum.all?(cards, &Process.alive?/1)
        assert Sim.outputs(panel) == %{"panel.q.0" => 1}
        Manual.advance(clock, 1000)
        assert %{status: :running, trip: nil} = Runner.status(runner)
      end
    end

    # RV-19's review, finding 2: a card hung beside healthy ones is named however late the
    # look, the others heard within the cap, their polls run while the runner's were not:
    # the drive hung, one wake read 201 ms late, the look 211 ms after the round at 1000,
    # the drive 211 ms unheard and the panel 201, names the drive, killed, `{:io, "drive",
    # :timeout}`, where it named the lateness and sent the operator to the computer; so
    # does one read 210 ms late, the panel 210 ms unheard, the cap, heard within it; read
    # 211 ms late, the panel unheard 211 ms too, every device past the cap, the lateness,
    # the hung drive then killed by the trip's 0 it does not take, as any device that does
    # not answer it, and named in `unzeroed`.
    test "a card hung beside healthy ones is named however late the look, and the lateness " <>
           "only where every card is unheard past the cap" do
      for {late, trip} <- [
            {201, {:io, "drive", :timeout}},
            {210, {:io, "drive", :timeout}},
            {211, {:watchdog, {:late, 221}}}
          ] do
        %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled_with_card()
        hung = device_pid(runner, "drive")
        healthy = device_pid(runner, "panel")
        :sys.suspend(hung)
        stall(agent, late)
        Manual.advance(clock, 10)
        assert_receive {Runner, ^runner, {:trip, ^trip}}

        assert %{status: :tripped, trip: ^trip, latest_wake: ^late, unzeroed: ["drive"]} =
                 Runner.status(runner)

        refute Process.alive?(hung)
        assert Process.alive?(healthy)
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}
      end
    end

    # RV-19's review, mutation table's q04: only a look for a device not heard, and a
    # round's end, is the runner's last look; a host's request, which refreshes the
    # devices' deadlines, is none. The panel hung after the round at 1000; three status/1
    # requests each read 71 ms late, the last at 1213, the wake at 1010 not yet run: its
    # look at 1213 comes 213 ms after the round's, the panel unheard as long, the only
    # device, and names the runner's lateness, where counted from the last request's
    # refresh it named the panel, `{:io, "panel", :timeout}`.
    test "a host's requests between two looks are no look" do
      %{runner: runner, clock: clock, agent: agent} = stalled()
      hung = device_pid(runner, "panel")
      :sys.suspend(hung)

      for _request <- 1..3 do
        stall(agent, 71)
        assert %{status: :running, trip: nil} = Runner.status(runner)
      end

      assert Manual.now_ms(clock) == 1213
      :ok = Manual.advance(clock, 0)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:late, 213}}}}
      assert %{status: :tripped, trip: {:watchdog, {:late, 213}}} = Runner.status(runner)
    end

    # RV-19's review, finding 5: a restart's read hears every device, each having answered
    # it, so that the time the runner stood tripped is neither a device's silence nor the
    # runner's lateness. The panel trips the line at 1010 by a read that fails; the
    # restart's own reading of the clock passes 300 ms, the panel's polls not run
    # meanwhile (`Stalled`), and the panel answers the restart's read: its first round's
    # look finds it heard at the restart and the line runs, where the panel kept the time
    # it was last heard before the trip and was named, `{:io, "panel", :timeout}`, 0 ms
    # after the restart; and the gap counts from the restart, the release the runner's
    # last look, where counted from the round at 1000 it read `{:watchdog, {:late, 310}}`.
    test "a restart's read hears every device, the time stood tripped neither a device's " <>
           "silence nor the runner's lateness" do
      %{runner: runner, clock: clock, agent: agent, panel: panel} = stalled()
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert %{status: :tripped, trip: {:io, "panel", {:error, :eio}}} = Runner.status(runner)
      stall(agent, 300)
      assert Runner.restart(runner, :warm) == :ok
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      Manual.advance(clock, 1000)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
    end
  end

  describe "a step past the idle watchdog gives the devices a turn (decision 486)" do
    # One report changes both triggers: e1's step passes `e1_ms` on the manual clock, the
    # panel's polls not run meanwhile (`Slow`), and e2's round, at once after it, looks for
    # a device not heard, idle 50 and a poll period of 10.
    @long_step "task e1 single t1 priority 0 watchdog 1000\ntask e2 single t2 priority 1\n" <>
                 "var_global t1 bool at panel.i.0\nvar_global t2 bool at panel.i.1\n" <>
                 "var_global e1_ms dint at panel.i.2\n" <>
                 "var_global y bool at panel.q.0\nvar_global hits dint\n" <>
                 "program a count with e1\n  a.n hits\nprogram b relay with e2\n" <>
                 "  b.in t2\n  b.out y\n"

    defp long_step(ms) do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@long_step),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 10,
          idle: 50,
          steps: Slow
        )

      started!(runner)
      :ets.insert(__MODULE__, {runner, clock})
      :ok = Runner.subscribe(runner, [:trip])
      Sim.set(panel, "panel.i.2", ms)
      Manual.advance(clock, 1000)
      %{runner: runner, clock: clock, panel: panel}
    end

    # `long_step/1`'s plant on the stalled clock, so that the panel's readings can lag.
    defp lagged_step(ms) do
      {:ok, clock} = Manual.start_link()
      {:ok, agent} = Agent.start_link(fn -> %{runner: nil, stall: 0, lag: 0} end)
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@long_step),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Stalled, {clock, agent}},
          poll: 10,
          idle: 50,
          steps: Slow
        )

      started!(runner)
      Agent.update(agent, &%{&1 | runner: runner})
      :ets.insert(__MODULE__, {runner, clock})
      Sim.set(panel, "panel.i.2", ms)
      Manual.advance(clock, 1000)
      %{runner: runner, clock: clock, agent: agent, panel: panel}
    end

    # RV-6's question 5: e1's step 80 ms, past the idle watchdog, and the panel 80 ms
    # unheard at e2's look, where it was judged at once and the healthy panel tripped the
    # line `{:io, "panel", :timeout}`: the look comes within a poll period of the step's
    # end, the panel's turn, and e2's round runs; the panel, heard in its turn, never trips.
    test "a healthy device the step starved is not judged at the next round's look" do
      %{runner: runner, clock: clock, panel: panel} = long_step(80)
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.get!(runner, "hits") == 1
      assert Runner.get!(runner, "y") == 1
      Manual.advance(clock, 200)
      refute_received {Runner, ^runner, {:trip, _reason}}
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
    end

    # The threshold pinned, as decision 461's is: a step of the idle watchdog exactly is the
    # runner's own work within its watchdog and gives no turn; one a millisecond longer
    # does. The panel's readings 15 ms behind the runner's (`Stalled`'s lag), so that at
    # e2's look after a step of 50 ms it is 65 ms unheard, past the idle watchdog and a
    # poll period.
    test "a step of the idle watchdog exactly gives no turn, and one a millisecond longer does" do
      for {ms, trip} <- [{50, {:io, "panel", :timeout}}, {51, nil}] do
        %{runner: runner, clock: clock, agent: agent, panel: panel} = lagged_step(ms)
        stall(agent, 0, 15)
        Manual.advance(clock, 10)
        Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
        assert %{trip: ^trip} = Runner.status(runner), "a step of #{ms} ms"
      end
    end

    # Within decision 484's cap: e1's step 211 ms, the panel then unheard past four times
    # the idle watchdog and a poll period at e2's look, in the turn, trips there, e2's
    # round not run. Since decision 490 (RV-19) the look's gap is counted from the end of
    # e1's round, the runner's last, not from its look 211 ms before, so the step names the
    # panel and not the runner's lateness: the step is the runner's own work, timed by its
    # task's watchdog. The trip kills the panel's device inside its report's call
    # (decision 489), so `Sim.set/2`, which passes over a device that goes down, returns
    # while the runner is still handling that report; `status/1`, which the runner answers
    # only once it has, comes first, and the trip, published in that handling, is then in
    # the mailbox, where the test waited ExUnit's 100 ms for it (RV-29's review).
    test "a device the step left unheard past the cap trips at the next round's look" do
      %{runner: runner, panel: panel} = long_step(211)
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
      assert %{status: :tripped, trip: {:io, "panel", :timeout}} = Runner.status(runner)
      assert_received {Runner, ^runner, {:trip, {:io, "panel", :timeout}}}
      assert Runner.get!(runner, "hits") == 1
      assert Runner.get!(runner, "y") == 0
    end
  end

  describe "a trip met during the runner's own work names that work (decision 352)" do
    defp ticking(extra \\ []) do
      {:ok, clock} = Manual.start_link()
      {:ok, ticks} = Agent.start_link(fn -> 0 end)
      {:ok, panel} = Sim.start_link(clock: clock, reports: true)

      {:ok, runner} =
        Runner.start_link(
          [
            configuration: configured(),
            io: %{"panel" => {Sim, sim: panel}},
            clock: {Ticking, {clock, ticks}},
            poll: 1_000_000,
            idle: 2
          ] ++ extra
        )

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      %{runner: runner, clock: clock, ticks: ticks, panel: panel}
    end

    test "a host's request names its function" do
      for {work, call} <- [
            get: &Runner.get(&1, "runs"),
            get!: &Runner.get!(&1, "runs"),
            status: &Runner.status/1,
            subscribe: &Runner.subscribe(&1, [:trip]),
            unsubscribe: &Runner.unsubscribe/1
          ] do
        %{runner: runner, clock: clock, ticks: ticks, panel: panel} = ticking()
        Agent.update(ticks, fn _ -> 3 end)
        called(fn -> call.(runner) end, clock)
        Agent.update(ticks, fn _ -> 0 end)
        assert {:watchdog, {:idle, took, ^work}} = Runner.status(runner).trip
        assert took > 2
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}
      end
    end

    # RV-6's review: every name the moduledoc gives, each pinned, the forcing requests'
    # with a forces file as a host gives one.
    @tag :tmp_dir
    test "a forcing request names its function", %{tmp_dir: dir} do
      for {work, call} <- [
            force: &Runner.force(&1, "x", 1),
            unforce: &Runner.unforce(&1, "x"),
            unforce_all: &Runner.unforce_all/1
          ] do
        %{runner: runner, clock: clock, ticks: ticks, panel: panel} =
          ticking(forces: Path.join(dir, "#{work}.forces"))

        Agent.update(ticks, fn _ -> 3 end)
        called(fn -> call.(runner) end, clock)
        Agent.update(ticks, fn _ -> 0 end)
        assert {:watchdog, {:idle, took, ^work}} = Runner.status(runner).trip
        assert took > 2
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}
      end
    end

    test "an accept and each edit step after it name their own" do
      candidate = configured(String.replace(@relayed, "interval 10", "interval 20"))
      accept = &Runner.accept(&1, candidate)

      for {work, before, call} <- [
            {:accept, [], accept},
            {{:edit, :untest}, [accept, &Runner.test/1], &Runner.untest/1},
            {{:edit, :assemble}, [accept, &Runner.test/1], &Runner.assemble/1},
            {{:edit, :cancel}, [accept], &Runner.cancel/1}
          ] do
        %{runner: runner, clock: clock, ticks: ticks, panel: panel} = ticking()
        for step <- before, do: assert({:ok, _} = called(fn -> step.(runner) end, clock))
        Agent.update(ticks, fn _ -> 3 end)
        called(fn -> call.(runner) end, clock)
        Agent.update(ticks, fn _ -> 0 end)
        assert {:watchdog, {:idle, took, ^work}} = Runner.status(runner).trip
        assert took > 2
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}
      end
    end

    # An accept is two requests, the resource taken and the edit held, the edit made in the
    # caller between them (accept/2): the second, made here as accept/2 makes it, the only
    # one timed so, names accept too.
    test "an accept's hold of the edit names accept" do
      candidate = configured(String.replace(@relayed, "interval 10", "interval 20"))
      %{runner: runner, clock: clock, ticks: ticks, panel: panel} = ticking()
      {edits, runtime, elapsed, false} = GenServer.call(runner, :resource)
      {:ok, edit, forecast} = Logex.Configuration.Edit.accept(runtime, candidate, elapsed)
      Agent.update(ticks, fn _ -> 3 end)
      called(fn -> GenServer.call(runner, {:accept, edits, edit, forecast, nil}) end, clock)
      Agent.update(ticks, fn _ -> 0 end)
      assert {:watchdog, {:idle, took, :accept}} = Runner.status(runner).trip
      assert took > 2
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}
    end

    test "an edit's step names the step, the plant tripped with every output 0" do
      %{runner: runner, clock: clock, ticks: ticks, panel: panel} = ticking()
      :ok = Runner.subscribe(runner, [:trip])
      candidate = configured(String.replace(@relayed, "interval 10", "interval 20"))
      assert {:ok, _forecast} = Runner.accept(runner, candidate)
      Agent.update(ticks, fn _ -> 3 end)
      assert {:ok, _report} = called(fn -> Runner.test(runner) end, clock)
      Agent.update(ticks, fn _ -> 0 end)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:idle, took, {:edit, :test}}}}}
      assert took > 2

      assert %{status: :tripped, trip: {:watchdog, {:idle, ^took, {:edit, :test}}}} =
               Runner.status(runner)

      assert Sim.outputs(panel) == %{"panel.q.0" => 0}
    end

    @tag :tmp_dir
    test "the period's hand-off names the period, the plant tripped with every output 0",
         %{tmp_dir: dir} do
      {:ok, clock} = Manual.start_link(now: 1_793_368_800_000)
      {:ok, panel} = Sim.start_link(clock: clock)
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 0})

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 10,
          retain: Path.join(dir, "plant.retain"),
          retain_period: 100,
          steps: SlowTaker
        )

      :ok = Runner.subscribe(runner, [:trip])
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 600})
      Manual.advance(clock, 90)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:idle, 600, :period}}}}, 5000
      assert Runner.status(runner).trip == {:watchdog, {:idle, 600, :period}}
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}

      # The trip, met after the round, cancels the runner's wake, and none is scheduled
      # after it (decision 113), where the round's plan of its next wake came after the
      # period's hand-off and woke the tripped runner on.
      refute Enum.any?(Manual.pending(clock), fn {_at, pid, _message} -> pid == runner end)
    end

    # Decision 720: the round after which the hand-off tripped planned the next all the
    # same, a round owed that no wake ever brought, so that every request waited for it,
    # a status and a restart too.
    @tag :tmp_dir
    test "a runner its period's hand-off tripped answers, and restarts", %{tmp_dir: dir} do
      {:ok, clock} = Manual.start_link(now: 1_793_368_800_000)
      {:ok, panel} = Sim.start_link(clock: clock)
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 0})

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 10,
          retain: Path.join(dir, "plant.retain"),
          retain_period: 100,
          steps: SlowTaker
        )

      :ok = Runner.subscribe(runner, [:trip])
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 90)
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 600})
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:idle, 600, :period}}}}, 5000
      assert :sys.get_state(runner).next_round == nil
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 0})

      Manual.advance(clock, 50)
      assert Runner.status(runner).status == :tripped
      assert :ok = Runner.restart(runner, :warm)
      Manual.advance(clock, 20)
      assert Runner.status(runner).status == :running
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
    end

    # Decision 720: in the share's slot the queue was read before the hand-off that
    # tripped the runner and answered it, and its requests, an edit's steps among them,
    # then ran again.
    @tag :tmp_dir
    test "a request that waited for the slot whose period's hand-off trips is answered once",
         %{tmp_dir: dir} do
      {:ok, clock} = Manual.start_link(now: 1_793_368_800_000)
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 0})
      source = "var_output q bool\nvar retain n dint\nadd n 1 n\nxio q ote q\n"

      plant = fn source ->
        {:ok, program} = Logex.compile(source, name: "p")

        {:ok, config} =
          Configuration.compile(
            "plant",
            "var_global y bool at d.q.0\nprogram a p\n  a.q y\n",
            %{"p" => program}
          )

        config
      end

      {:ok, runner} =
        Runner.start_link(
          configuration: plant.(source),
          io: %{"d" => {SlowWrite, clock: clock}},
          clock: {Manual, clock},
          retain: Path.join(dir, "plant.retain"),
          retain_period: 100,
          steps: SlowTaker
        )

      candidate = plant.(String.replace(source, "add n 1 n", "add n 2 n"))
      accept = Task.async(fn -> Runner.accept(runner, candidate) end)
      subscribe = :gen_server.send_request(runner, {:subscribe, self(), [:edit, :trip]})
      rounds_until(runner, clock, &(&1.edit != nil and &1.subscribers != %{}))
      assert {:ok, _forecast} = Task.await(accept)
      assert {:reply, :ok} = :gen_server.receive_response(subscribe, 5000)

      # The round before the one whose slot comes with the period due: the slots are 4 ms
      # of rounds apart, each round a millisecond's write.
      rounds_until(runner, clock, fn state ->
        state.used == 3 and Manual.now_ms(clock) + 1 >= state.retain.period.next
      end)

      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 600})
      # The slot before stays open for one request, which a read takes.
      read = :gen_server.send_request(runner, {:get, "a.n"})
      steps = for step <- [:test, :untest], do: :gen_server.send_request(runner, {:edit, step})
      assert :queue.len(:sys.get_state(runner).queue) == 2
      Manual.advance(clock, 0)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:idle, 600, :period}}}}, 5000
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 0})

      assert {:reply, _n} = :gen_server.receive_response(read, 5000)

      for request <- steps,
          do: assert({:reply, {:ok, _report}} = :gen_server.receive_response(request, 5000))

      assert Runner.status(runner).edit == :untested
      assert_received {Runner, ^runner, {:edit, :test, _report}}
      assert_received {Runner, ^runner, {:edit, :untest, _report}}
      refute_received {Runner, ^runner, {:edit, :test, _report}}
      refute_received {Runner, ^runner, {:edit, :untest, _report}}
    end

    # RV-6's review: a period's image that waited for the writer, busy with the one
    # before, is handed to it once it answers, and that hand-off, the resource sent to
    # the writer as at the period, is timed and named as the period's own, where it went
    # untimed. The writer held, as a slow disk holds it, so that the third period waits.
    @tag :tmp_dir
    test "the hand-off of a period's image that waited for the writer names the period",
         %{tmp_dir: dir} do
      %{runner: runner, clock: clock, ticks: ticks, panel: panel} =
        ticking(retain: Path.join(dir, "plant.retain"), retain_period: 100)

      :ok = Runner.subscribe(runner, [:trip])
      Manual.advance(clock, 90)
      writer = written_once(runner)
      :sys.suspend(writer)
      Manual.advance(clock, 100)
      Manual.advance(clock, 100)
      assert %{busy: true, pending: {_at, _image}} = :sys.get_state(runner).retain.period
      Agent.update(ticks, fn _ -> 3 end)
      :sys.resume(writer)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:idle, took, :period}}}}, 5000
      Agent.update(ticks, fn _ -> 0 end)
      assert took > 2
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}
    end

    # RV-6's review: the hand-off is the runner's own work from when it found the period
    # due, not from the period's due time, which a late wake leaves behind it: here the
    # period due at 100, found at 120, its take-out 600 ms.
    @tag :tmp_dir
    test "the period's hand-off is timed from when the runner found it due",
         %{tmp_dir: dir} do
      {:ok, clock} = Manual.start_link(now: 1_793_368_800_000)
      {:ok, agent} = Agent.start_link(fn -> %{runner: nil, stall: 0, lag: 0} end)
      {:ok, panel} = Sim.start_link(clock: clock)
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 0})

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Stalled, {clock, agent}},
          poll: 10,
          retain: Path.join(dir, "plant.retain"),
          retain_period: 100,
          steps: SlowTaker
        )

      Agent.update(agent, &%{&1 | runner: runner})
      :ok = Runner.subscribe(runner, [:trip])
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 90)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      :ets.insert(Logex.TripTest, {{self(), :slow}, clock, 600})
      stall(agent, 20)
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:idle, 600, :period}}}}, 5000
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}
    end
  end

  # The conveyor on its 50 ms watchdog, with the panel and the drive: y on the panel, z
  # on the drive, each its output, and the input that says how long its step is stuck.
  @conveyor """
  task fast interval 10 priority 1 watchdog 50

  var_global x          bool at panel.i.0
  var_global fast_stuck dint at panel.i.1
  var_global fast_ms    dint at panel.i.2
  var_global y          bool at panel.q.0
  var_global z          bool at drive.q.0

  program r relay with fast
    r.in  x
    r.out y

  program s relay with fast
    s.in  x
    s.out z
  """

  describe "each device's deadline, carried by every refresh (decision 125)" do
    test "a runner stuck in the conveyor's 50 ms step leaves every device at 0 within 50 " <>
           "ms and a poll period of the step's start, not before" do
      for {stuck, zeroed} <- [{59, false}, {60, true}] do
        %{runner: runner, clock: clock, panel: panel, drive: drive} =
          slow(@conveyor, poll: 10)

        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 600)

        assert {Sim.outputs(panel), Sim.outputs(drive)} ==
                 {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}

        # The step at 610 is stuck, the devices polled and their deadlines met meanwhile:
        # each device's one wake has moved on, at 560, to the idle watchdog's deadline then,
        # 1060, and the step's refresh brings it sooner, to 670.
        Sim.set(panel, "panel.i.1", stuck)
        Manual.advance(clock, 10)
        [drive_seen, panel_seen] = seen(runner)

        assert {List.last(drive_seen), List.last(panel_seen)} ==
                 {%{"drive.q.0" => b(not zeroed)}, %{"panel.q.0" => b(not zeroed)}}

        # Either way the step outlasted its watchdog, and the runner trips once it is back,
        # each device written 0 once, by its latch or by the trip, and nothing after.
        assert Runner.status(runner).trip == {:watchdog, {:task, "fast", stuck, 50}}
        Manual.advance(clock, 1000)
        assert [%{"panel.q.0" => 0}, %{"panel.q.0" => 1} | _] = Enum.reverse(Sim.writes(panel))
        assert [%{"drive.q.0" => 0}, %{"drive.q.0" => 1} | _] = Enum.reverse(Sim.writes(drive))
      end
    end

    # Decision 348's renewal (RV-4's review): a renewal made while a round wrote, which a
    # device takes at its wake where it is newer than the refresh it last heard, is older
    # than every refresh after that round, and is never taken over one: the stuck step's
    # deadline stands, where the renewal's, the idle watchdog's from 5 ms into an earlier
    # round, would keep every device running through it.
    test "a renewal older than the step's refresh since is not taken: every device is at " <>
           "0 within the step's watchdog and a poll period" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} = slow(@conveyor, poll: 10)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 600)

      # A round whose drive takes 5 ms to write, so that the panel's write after it renews
      # every device's deadline; then a round with no time in its writes.
      Sim.fail(drive, :write, {:delay, 5})
      Sim.set(panel, "panel.i.0", 0)
      Manual.advance(clock, 10)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)

      assert {Sim.outputs(panel), Sim.outputs(drive)} ==
               {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}

      Sim.set(panel, "panel.i.1", 60)
      Manual.advance(clock, 10)
      [drive_seen, panel_seen] = seen(runner)

      assert {List.last(drive_seen), List.last(panel_seen)} ==
               {%{"drive.q.0" => 0}, %{"panel.q.0" => 0}}

      assert Runner.status(runner).trip == {:watchdog, {:task, "fast", 60, 50}}
    end

    test "a step that takes exactly its watchdog leaves a poll period's margin: no " <>
           "device latches, and the runner runs on" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} = slow(@conveyor, poll: 10)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.set(panel, "panel.i.1", 50)
      Manual.advance(clock, 10)
      [drive_seen, panel_seen] = seen(runner)

      assert {List.last(drive_seen), List.last(panel_seen)} ==
               {%{"drive.q.0" => 1}, %{"panel.q.0" => 1}}

      Sim.set(panel, "panel.i.1", 0)
      Manual.advance(clock, 1000)
      assert %{status: :running, runs: %{"fast" => {50, 50}}} = Runner.status(runner)
      refute %{"panel.q.0" => 0} in Enum.drop(Sim.writes(panel), 2)
      refute %{"drive.q.0" => 0} in Enum.drop(Sim.writes(drive), 2)
    end

    test "a runner stuck in its own work leaves every device at 0 within its idle " <>
           "watchdog and a poll period, and trips when it next runs, before any round" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), poll: 10, idle: 100, steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 20)
      %{rounds: rounds} = Runner.status(runner)

      # Its last refresh, the write's at 20, carried 20 + 100 + 10.
      :sys.suspend(runner)
      Manual.advance(clock, 109)

      assert {List.last(Sim.writes(panel)), List.last(Sim.writes(drive))} ==
               {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}

      Manual.advance(clock, 1)

      assert {List.last(Sim.writes(panel)), List.last(Sim.writes(drive))} ==
               {%{"panel.q.0" => 0}, %{"drive.q.0" => 0}}

      # Its wakes waited in its mailbox; it trips on the first device's notice, the drive's,
      # the first in device-name order, and runs no round.
      :sys.resume(runner)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:device, "drive", 110}}}}, 5000
      assert %{status: :tripped, rounds: ^rounds} = Runner.status(runner)
      assert [%{"panel.q.0" => 0}, %{"panel.q.0" => 1} | _] = Enum.reverse(Sim.writes(panel))
      assert [%{"drive.q.0" => 0}, %{"drive.q.0" => 1} | _] = Enum.reverse(Sim.writes(drive))
      refute_received {Runner, ^runner, {:trip, _}}
    end

    # Decision 262: a device that latches on its own deadline and whose own 0 fails is
    # named by status/1 once the runner trips on its notice, and its polls write its 0
    # again, and nothing else, until one is taken.
    test "a device latched on its deadline whose own 0 fails is named and written its 0 " <>
           "again at its polls" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), poll: 10, idle: 100, steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 20)
      :sys.suspend(runner)
      Manual.advance(clock, 109)
      written = Sim.writes(panel)
      assert List.last(written) == %{"panel.q.0" => 1}

      # Its latch at 130, the poll's 0 at 130 and the next poll's at 140 fail; 150's is taken.
      for _ <- 1..3, do: Sim.fail(panel, :write, {:error, :eio})
      Manual.advance(clock, 1)
      assert Sim.writes(panel) == written
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 0}

      :sys.resume(runner)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:device, "drive", 110}}}}, 5000
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)

      Manual.advance(clock, 10)
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)
      assert Sim.writes(panel) == written

      Manual.advance(clock, 10)
      assert %{trip: {:watchdog, {:device, "drive", 110}}, unzeroed: []} = Runner.status(runner)
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0}]

      Manual.advance(clock, 100)
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0}]
      assert Runner.status(runner).unzeroed == []
    end

    test "a device's wake that comes before the deadline its last refresh carried moves " <>
           "on to it, the device latching at its deadline's millisecond, not one before" do
      text =
        "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
          "program r relay\n  r.in x\n  r.out y\n"

      %{runner: runner, clock: clock, panel: panel} =
        rig(configured(text), poll: 10, idle: 100, steps: Runtime)

      # The round at 0 carried 110, the panel's wake set there; the round at 1, writing
      # y = 1, carried 111, a later deadline, which keeps that wake.
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 1)
      :sys.suspend(runner)
      Manual.advance(clock, 109)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 1}
      Manual.advance(clock, 1)
      zeroed_once(panel, "panel.q.0", 1)
      :sys.resume(runner)
      assert Runner.status(runner).trip == {:watchdog, {:device, "panel", 110}}
    end

    test "a poll's write again whose read ends at its deadline's millisecond writes nothing" do
      text =
        "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
          "program r relay\n  r.in x\n  r.out y\n"

      %{runner: runner, clock: clock, panel: panel} =
        rig(configured(text), poll: 10, idle: 100, steps: Runtime)

      # The deadline is 111, as above; the poll at 110 reads for 1 ms, to 111.
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 1)
      :sys.suspend(runner)
      Manual.advance(clock, 99)
      written = length(Sim.writes(panel))
      Sim.fail(panel, :read, {:delay, 1})
      Manual.advance(clock, 10)
      Manual.advance(clock, 1)
      assert Enum.drop(Sim.writes(panel), written) == [%{"panel.q.0" => 0}]
      :sys.resume(runner)
    end

    test "two devices that latch in one millisecond trip for the first in device-name " <>
           "order, whichever notice comes first" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), poll: 10, idle: 100, steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 20)

      # Both deadlines are 130; the drive's process is held, so the panel's notice comes
      # first, and the drive's, raised at 130 too, after it.
      :sys.suspend(runner)
      drive_device = device_pid(runner, "drive")
      :sys.suspend(drive_device)
      Manual.advance(clock, 110)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 0}
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 1}
      :sys.resume(drive_device)
      :sys.get_state(drive_device)
      zeroed_once(drive, "drive.q.0", 1)
      :sys.resume(runner)
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:device, "drive", 110}}}}, 5000
      refute_received {Runner, ^runner, {:trip, _}}

      # And a notice raised sooner comes first, whatever its device's name: the panel's
      # read fails at 30, the drive's at 40, both waiting as the runner comes back.
      read_both = @conveyor <> "var_global d bool at drive.i.0\n"

      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(read_both), poll: 10, steps: Runtime)

      Manual.advance(clock, 20)
      :sys.suspend(runner)
      Sim.fail(panel, :read, {:error, :first})
      Manual.advance(clock, 10)
      Sim.fail(drive, :read, {:error, :second})
      Manual.advance(clock, 10)
      :sys.resume(runner)
      assert Runner.status(runner).trip == {:io, "panel", {:error, :first}}
    end

    test "a restart after a device latched releases it, and its deadline is heard again" do
      %{runner: runner, clock: clock, panel: panel} =
        rig(configured(@conveyor), poll: 10, idle: 100, steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      :sys.suspend(runner)
      Manual.advance(clock, 200)
      :sys.resume(runner)
      assert {:watchdog, {:device, _, 110}} = Runner.status(runner).trip
      assert Runner.restart(runner, :cold) == :ok
      Manual.advance(clock, 1000)
      assert %{status: :running} = Runner.status(runner)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 1}

      # And a device that latches after the restart trips it, its notice carrying the
      # count of restarts its release gave it; so does a fault of its own after a second.
      :sys.suspend(runner)
      Manual.advance(clock, 200)
      :sys.resume(runner)
      assert {:watchdog, {:device, _, 110}} = Runner.status(runner).trip
      assert Runner.restart(runner, :cold) == :ok
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "panel", {:error, :eio}}
    end
  end

  # An e-stop's event task, whose round, at once, writes the drive and the panel.
  @stopped """
  task e single t priority 0

  var_global t bool at panel.i.0
  var_global y bool at panel.q.0
  var_global z bool at drive.q.0

  program r relay with e
    r.in  t
    r.out y

  program s relay with e
    s.in  t
    s.out z
  """

  # The e-stop's round writing the drive alone.
  @drive_stopped String.replace(@stopped, "var_global y bool at panel.q.0", "var_global y bool")

  # The conveyor with an input on the drive too, so that both devices are read.
  @read_both @conveyor <> "var_global d bool at drive.i.0\n"

  defp device_pid(runner, name),
    do: :sys.get_state(runner).devices |> List.keyfind(name, 0) |> elem(1)

  # A device monitored, and then called, so that its monitor is in place before anything
  # this process does next (RV-7): a monitor and the runner's exit reach the device from
  # two processes, in no order, so that one set before the runner is killed can come after
  # its exit and read `:noproc` (CI on `399d7f6`; 7 in 60,000 of a device's monitor and
  # its runner's kill in a loop, none in 60,000 with the call between), where a call's
  # answer comes after the monitor, the two from one process.
  defp monitored(pid) do
    ref = Process.monitor(pid)
    :sys.get_state(pid)
    ref
  end

  # A device killed and its death waited for, then status/1 read, so that the runner's
  # exit signal from it is not overtaken by the status call under load (as e60866a).
  defp killed(runner, name) do
    pid = device_pid(runner, name)
    down = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^down, :process, _, :killed}, 5000
    Runner.status(runner)
  end

  # The trip's 0 written once, after the last value, and nothing after, at the output the
  # configuration writes `at`.
  defp zeroed_once(sim, at, last) do
    assert [%{^at => 0}, %{^at => ^last} | _] = Enum.reverse(Sim.writes(sim))
  end

  # Decision 348's plant on the real clock: a panel that reports its e-stop, and the
  # devices a to e, each a SlowOnce over an agent of its own, each written the e-stop by a
  # relay of its own, every write's limit the idle watchdog given and a poll period of 100.
  @five "task e single t priority 0\nvar_global t bool at panel.i.0\n" <>
          Enum.map_join(~w(a b c d e), fn d ->
            "var_global y#{d} bool at #{d}.q.0\nprogram r#{d} relay with e\n  r#{d}.in t\n" <>
              "  r#{d}.out y#{d}\n"
          end)

  # The panel's report waited on as long as a round of slow writes takes.
  defp slow_rig(text, idle) do
    {:ok, panel} = Sim.start_link(reports: true, wait: 30_000)

    agents =
      for _ <- 1..5,
          do: start_supervised!({Agent, fn -> %{slow: nil, writes: []} end}, id: make_ref())

    io =
      Map.new(Enum.zip(~w(a b c d e), agents), fn {name, agent} ->
        {name, {SlowOnce, agent: agent}}
      end)

    {:ok, runner} =
      Runner.start_link(
        configuration: configured(text),
        io: Map.put(io, "panel", {Sim, sim: panel}),
        clock: {Logex.Runner.Clock.Monotonic, nil},
        idle: idle,
        poll: 100
      )

    %{runner: runner, panel: panel, agents: agents}
  end

  # What a SlowOnce device was written at [0], oldest first, a poll's write again of the
  # same values folded into the write it repeats.
  defp slow_writes(agent),
    do: agent |> Agent.get(& &1.writes) |> Enum.reverse() |> Enum.map(& &1[[0]]) |> Enum.dedup()

  describe "the I/O faults (decision 114)" do
    test "each kind of fault in a poll's read trips, naming its device, every device " <>
           "written 0 once and nothing after" do
      raised = "the simulated device \"drive\" raised in read, as fail/3 told it"

      for {how, cause} <- [
            {{:error, :eio}, {:error, :eio}},
            {:raise, {:raised, raised}},
            {:throw, {:thrown, {Sim, :read}}},
            {:exit, {:exited, {Sim, :read}}},
            {{:value, [0], 7}, {:bad_value, "drive.i.0", 7}},
            {{:value, [9], 1}, {:unknown_address, "drive.i.9"}}
          ] do
        %{runner: runner, clock: clock, panel: panel, drive: drive} =
          rig(configured(@read_both), poll: 10, steps: Runtime)

        Runner.subscribe(runner)
        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10)
        Sim.fail(drive, :read, how)
        Manual.advance(clock, 10)
        assert_receive {Runner, ^runner, {:trip, {:io, "drive", ^cause}}}, 5000
        assert Runner.status(runner).trip == {:io, "drive", cause}
        Manual.advance(clock, 100)
        zeroed_once(panel, "panel.q.0", 1)
        zeroed_once(drive, "drive.q.0", 1)
        assert Runner.get!(runner, "y") == 1
      end
    end

    test "a report's fault trips, naming its device, every device written 0 once and " <>
           "nothing after" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), steps: Runtime)

      Sim.fail(panel, :report, :raise)
      Sim.set(panel, "panel.i.0", 1)

      assert Runner.status(runner).trip ==
               {:io, "panel",
                {:raised, "the simulated device \"panel\" raised in report, as fail/3 told it"}}

      Manual.advance(clock, 100)
      zeroed_once(panel, "panel.q.0", 0)
      zeroed_once(drive, "drive.q.0", 0)
    end

    # Found by M4-6's walk: a device took a change the runner refused as passed on, so a
    # value that does not fit was never passed on again and the runner ran on with the
    # last value it took; and a report the runner refused lost the good change beside the
    # bad one for good. Since decision 142 a restart reads every device whole, so a card
    # that goes on giving it leaves each restart refused, and the good change is taken by
    # the restart's own read.
    test "a device that goes on giving a value that does not fit refuses each restart with " <>
           "its fault, and a change refused with it is taken once it is put right" do
      for bad <- [{:value, [0], 2}, {:value, [7], 1}] do
        %{runner: runner, clock: clock, panel: panel} = rig(configured(), poll: 10)

        cause =
          (bad == {:value, [0], 2} && {:bad_value, "panel.i.0", 2}) ||
            {:unknown_address, "panel.i.7"}

        for _ <- 1..3, do: Sim.fail(panel, :read, bad)
        Manual.advance(clock, 10)
        assert Runner.status(runner).trip == {:io, "panel", cause}

        for _ <- 1..2 do
          assert Runner.restart(runner, :cold) == {:error, {:io_init, "panel", cause}}
          assert Runner.status(runner).trip == {:io, "panel", cause}
        end

        # Put right, it is read as it is.
        assert Runner.restart(runner, :cold) == :ok
        Manual.advance(clock, 10)
        assert %{status: :running} = Runner.status(runner)
        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10)
        assert Runner.get!(runner, "x") == 1
      end

      # A report the runner refuses for a value that does not fit holds a good change
      # beside it, which the restart's read takes before its first round.
      %{runner: runner, panel: panel} = rig(configured(), poll: 10)
      Sim.fail(panel, :report, {:value, [1], 2_147_483_648})
      Sim.set(panel, "panel.i.0", 1)

      assert Runner.status(runner).trip ==
               {:io, "panel", {:bad_value, "panel.i.1", 2_147_483_648}}

      assert Runner.get!(runner, "x") == 0
      assert Runner.restart(runner, :cold) == :ok
      assert %{status: :running} = Runner.status(runner)
      assert Runner.get!(runner, "x") == 1
    end

    test "a round's write that fails trips, the devices after it not written, and the " <>
           "device that failed zeroed where it still takes a write" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), steps: Runtime)

      Sim.fail(drive, :write, {:error, :eio})
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "drive", {:error, :eio}}
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 0}]
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      assert Runner.get!(runner, "y") == 1
    end

    test "a poll's write again that fails trips" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), poll: 10, steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.fail(drive, :write, :throw)
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "drive", {:thrown, {Sim, :write}}}
      zeroed_once(panel, "panel.q.0", 1)
      zeroed_once(drive, "drive.q.0", 1)
    end

    test "a result the behaviour does not give is a raise, in its words; a close that " <>
           "fails is passed over" do
      {:ok, clock} = Manual.start_link()

      config =
        configured(
          "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
            "var_global y bool at panel.q.0\nprogram r relay with fast\n  r.in x\n  r.out y\n"
        )

      start = fn read ->
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {BadIO, read: read}},
          clock: {Manual, clock}
        )
      end

      assert start.(:bad) ==
               {:error,
                {:io_init, "panel",
                 {:raised,
                  "Logex.TripTest.BadIO.read/1 gave :nope, which is none of Logex.IO's results"}}}

      {:ok, runner} = start.(:good)
      assert Runner.stop(runner) == :ok
    end

    test "a device that does not answer a round's write within its deadline is killed, " <>
           "the deadline in real time and short, and opened again at a restart" do
      %{runner: runner, panel: panel, drive: drive} =
        rig(configured(@stopped), idle: 300, poll: 10, steps: Runtime)

      # The e-stop's round, at once, writes the drive, which hangs: the runner waits its
      # deadline, 300 ms and a poll period, in real time on the manual clock.
      old = device_pid(runner, "drive")
      Sim.fail(drive, :write, :hang)
      {took, :ok} = :timer.tc(fn -> Sim.set(panel, "panel.i.0", 1) end, :millisecond)
      assert took >= 310 and took < 3000
      assert Runner.status(runner).trip == {:io, "drive", :timeout}
      refute Process.alive?(old)

      # Its outputs are left to the device; every other device is zeroed. Since decision
      # 262 status/1 names it, its outputs not known to be 0, until the restart.
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}]
      zeroed_once(panel, "panel.q.0", 0)
      assert Runner.status(runner).unzeroed == ["drive"]

      assert Runner.restart(runner, :cold) == :ok
      assert device_pid(runner, "drive") != old
      assert Sim.outputs(drive) == %{"drive.q.0" => 1}
      assert %{status: :running, unzeroed: []} = Runner.status(runner)
    end

    test "an answer later than the deadline on the runner's clock is no answer, the " <>
           "device that gave it written its 0 by the trip" do
      %{runner: runner, panel: panel, drive: drive} =
        rig(configured(@stopped), poll: 10, steps: Runtime)

      old = device_pid(runner, "drive")
      Sim.fail(drive, :write, {:delay, 510})
      Sim.set(panel, "panel.i.0", 1)
      assert Runner.status(runner).trip == {:io, "drive", :timeout}
      assert Process.alive?(old)
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 1}, %{"drive.q.0" => 0}]
      assert Runner.status(runner).unzeroed == []
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      assert Runner.restart(runner, :cold) == :ok
      assert device_pid(runner, "drive") == old

      # One a millisecond sooner is in time. The panel has no output here, so that the
      # drive's limit is shown alone; since decision 348 a device written after the drive
      # has a limit of its own from the start of its own write, below.
      %{runner: runner, panel: panel, drive: drive} =
        rig(configured(@drive_stopped), poll: 10, steps: Runtime)

      Sim.fail(drive, :write, {:delay, 509})
      Sim.set(panel, "panel.i.0", 1)
      assert Runner.status(runner).status == :running
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 1}]
      assert Sim.writes(panel) == []
    end

    test "each device's write has the idle watchdog and a poll period from its own start " <>
           "(decision 348): one written after a slow device in time is in time" do
      # The drive's write takes 509 ms of its 510 on the runner's clock and the panel's,
      # after it, 5 more: the panel's limit runs from its own start, at 509, to 1019, so it
      # is in time, where a deadline both shared ended at 510.
      %{runner: runner, panel: panel, drive: drive} =
        rig(configured(@stopped), poll: 10, steps: Runtime)

      Sim.fail(drive, :write, {:delay, 509})
      Sim.fail(panel, :write, {:delay, 5})
      Sim.set(panel, "panel.i.0", 1)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 1}]
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 1}]

      # A panel that takes its whole own limit, 510 ms from its start, is the one late,
      # named for it, and the drive, which answered in time, takes the trip's 0.
      %{runner: runner, panel: panel, drive: drive} =
        rig(configured(@stopped), poll: 10, steps: Runtime)

      Sim.fail(drive, :write, {:delay, 509})
      Sim.fail(panel, :write, {:delay, 510})
      Sim.set(panel, "panel.i.0", 1)
      assert Runner.status(runner).trip == {:io, "panel", :timeout}
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 1}, %{"drive.q.0" => 0}]
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 1}, %{"panel.q.0" => 0}]
      assert Runner.status(runner).unzeroed == []
    end

    test "on the real clock, a device written after slow ones that answered in time has " <>
           "its own idle watchdog and poll period, and every device that answers takes " <>
           "the trip's 0 (decision 348)" do
      # Each write's limit is an idle watchdog of 2000 ms and a poll period of 100, 2100 ms
      # of real time. The e-stop's round writes a, b, c and d in 600 ms each, their own time
      # under a third of their limit, and the four together 300 ms more than one deadline
      # shared, which left d 300 ms: every device is written in time and nothing trips.
      # (Scaled from writes of 160 ms against 600, in which a loaded machine stretched a
      # write past its limit in five runs of fifty, RV-4's review: the margin each write has
      # is 1500 ms now, and the four writes' excess over one deadline only grows with load.)
      %{runner: runner, panel: panel, agents: agents} = slow_rig(@five, 2000)
      for agent <- Enum.take(agents, 4), do: Agent.update(agent, &%{&1 | slow: {:sleep, 600}})
      Sim.set(panel, "panel.i.0", 1)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Enum.map(agents, &slow_writes/1) == List.duplicate([0, 1], 5)
      Runner.stop(runner)

      # And e, after them, hangs: it is killed at its own limit, 2100 ms from its own start,
      # and named, where a shared deadline named d, and a to d, which answered, each take
      # the trip's 0.
      %{runner: runner, panel: panel, agents: agents} = slow_rig(@five, 2000)
      [a, b, c, d, e] = agents
      Runner.subscribe(runner, [:trip])
      for agent <- [a, b, c, d], do: Agent.update(agent, &%{&1 | slow: {:sleep, 600}})
      Agent.update(e, &%{&1 | slow: :hang})
      Sim.set(panel, "panel.i.0", 1)
      assert_receive {Runner, ^runner, {:trip, {:io, "e", :timeout}}}, 15_000
      assert Enum.map(agents, &slow_writes/1) == List.duplicate([0, 1, 0], 4) ++ [[0]]
      assert Runner.status(runner).unzeroed == ["e"]
      Runner.stop(runner)
    end

    # RV-4's review: decision 348's limit is idle + poll of real time from the write's own
    # start, never what was left of the deadline the refresh before it carried. A long
    # write and then one shorter, each well within the limit and together past it: a
    # write's wait taken from the deadline before the clock moved cut b short at 5100 -
    # 3000 = 2100 ms, though it answered at 2500, which the manual clock, whose writes take
    # no real time, cannot show.
    test "on the real clock, a write after a long one has the whole of its own limit in " <>
           "real time (decision 348)" do
      %{runner: runner, panel: panel, agents: [a, b | _] = agents} = slow_rig(@five, 5000)
      Agent.update(a, &%{&1 | slow: {:sleep, 3000}})
      Agent.update(b, &%{&1 | slow: {:sleep, 2500}})
      Sim.set(panel, "panel.i.0", 1)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Enum.map(agents, &slow_writes/1) == List.duplicate([0, 1], 5)
      Runner.stop(runner)
    end

    test "a device's process that goes down trips, and is opened again at a restart" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), poll: 10, steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Process.exit(device_pid(runner, "drive"), :kill)
      assert_receive {Runner, ^runner, {:trip, {:io, "drive", {:down, :killed}}}}, 5000
      zeroed_once(panel, "panel.q.0", 1)
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 1}
      assert Runner.status(runner).unzeroed == ["drive"]

      assert Runner.restart(runner, :warm) == :ok
      assert Process.alive?(device_pid(runner, "drive"))
      Manual.advance(clock, 10)
      assert Runner.status(runner).status == :running

      # Opened again with the restart's count, its own fault after it trips the runner.
      Sim.fail(drive, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "drive", {:error, :eio}}
    end

    # Decision 287: a device whose 0 was taken and that goes down while the runner is
    # tripped is named in status/1's unzeroed until a restart opens it again, as one down at
    # the trip is.
    test "a device that goes down while the runner is tripped is named until a restart " <>
           "opens it" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), poll: 10, steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      # The panel's death is waited for, so that the runner's exit signal from it is not
      # overtaken by the status call under load.
      panel_pid = device_pid(runner, "panel")
      panel_down = Process.monitor(panel_pid)
      Process.exit(panel_pid, :kill)
      assert_receive {:DOWN, ^panel_down, :process, _, :killed}, 5000
      Runner.status(runner)

      assert %{trip: {:io, "panel", {:down, :killed}}, unzeroed: ["panel"]} =
               Runner.status(runner)

      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 0}

      old = device_pid(runner, "drive")
      watched = Process.monitor(old)
      Process.exit(old, :kill)
      assert_receive {:DOWN, ^watched, :process, _, :killed}, 5000

      assert %{trip: {:io, "panel", {:down, :killed}}, unzeroed: ["drive", "panel"]} =
               Runner.status(runner)

      Manual.advance(clock, 100)
      assert Runner.status(runner).unzeroed == ["drive", "panel"]

      assert Runner.restart(runner, :cold) == :ok
      assert device_pid(runner, "drive") != old
      assert %{status: :running, unzeroed: []} = Runner.status(runner)
    end

    test "a device that cannot be opened at a restart leaves the runner tripped, and a " <>
           "restart after it opens it" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      killed(runner, "drive")
      Sim.fail(drive, :init, {:error, :refused})
      assert Runner.restart(runner, :cold) == {:error, {:io_init, "drive", :refused}}

      assert %{trip: {:io, "drive", {:down, :killed}}, unzeroed: ["drive"]} =
               Runner.status(runner)

      assert Runner.restart(runner, :cold) == :ok
      assert Runner.status(runner).unzeroed == []
      assert Sim.outputs(drive) == %{"drive.q.0" => 1}
    end

    test "a device that cannot be opened at a restart gives the restart its own reason, " <>
           "whatever it is" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      killed(runner, "drive")

      for reason <- [:unplugged, {:no_route, 3}] do
        Sim.fail(drive, :init, {:error, reason})
        assert Runner.restart(runner, :warm) == {:error, {:io_init, "drive", reason}}
        assert Runner.status(runner).trip == {:io, "drive", {:down, :killed}}
      end
    end

    test "a device hung inside its own read, its outputs unchanged, trips {:io, device, " <>
           ":timeout} once not heard within the idle watchdog and a poll period, killed" do
      relays =
        "var_global x bool at panel.i.0\nvar_global d bool at drive.i.0\n" <>
          "var_global y bool at panel.q.0\nvar_global z bool at drive.q.0\n" <>
          "program r relay\n  r.in x\n  r.out y\nprogram s relay\n  s.in d\n  s.out z\n"

      # Seen as a round begins, each millisecond where untimed programs run, and at a
      # wait's refresh, each poll period, where a task's rounds are ten seconds apart.
      slow = String.replace(relays, "relay\n", "relay with slow\n")
      slow = "task slow interval 10000 priority 1\n" <> slow

      for {text, seen_in} <- [{relays, 1}, {slow, 10}] do
        %{runner: runner, clock: clock, panel: panel, drive: drive} =
          rig(configured(text), poll: 10, idle: 1000, steps: Runtime)

        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10_000)

        # The drive's process held after its read at 10,000, as one hung in its next read
        # is: heard then, it is silent from 11,011, the idle watchdog and a poll period on.
        old = device_pid(runner, "drive")
        :sys.suspend(old)
        drive_written = Sim.writes(drive)
        Manual.advance(clock, 1010)
        assert %{status: :running, rounds: rounds} = :sys.get_state(runner)
        {took, :ok} = :timer.tc(fn -> Manual.advance(clock, seen_in) end, :millisecond)

        assert %{status: :tripped, trip: {:io, "drive", :timeout}, rounds: ^rounds} =
                 Runner.status(runner)

        # Killed at once, not waited on for its 0: its outputs are left to it.
        assert took < 500
        refute Process.alive?(old)
        zeroed_once(panel, "panel.q.0", 1)
        assert Sim.writes(drive) == drive_written

        # Opened again at a restart, two seconds on, and heard from its opening.
        Manual.advance(clock, 2000)
        assert Runner.restart(runner, :cold) == :ok
        Manual.advance(clock, 1100)
        assert Runner.status(runner).status == :running
      end
    end

    test "a device hung inside its own read trips on the real clock, short" do
      text =
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global d bool at drive.i.0\nvar_global y bool at panel.q.0\n" <>
          "program r relay with fast\n  r.in x\n  r.out y\n"

      # An idle watchdog of 1000 ms, so that on a busy machine the panel, which does not
      # hang, is never taken for hung (M5-5's review: at 300 it was now and then).
      %{runner: runner, panel: panel, drive: drive} =
        rig(configured(text),
          poll: 10,
          idle: 1000,
          steps: Runtime,
          clock: {Logex.Runner.Clock.Monotonic, nil}
        )

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      assert written(panel, 200) == %{"panel.q.0" => 1}
      Sim.fail(drive, :read, :hang)
      assert_receive {Runner, ^runner, {:trip, {:io, "drive", :timeout}}}, 5000
      zeroed_once(panel, "panel.q.0", 1)
      Runner.stop(runner)
    end

    test "a device waiting on the runner for its change is heard at each poll meanwhile, " <>
           "on the real clock, short" do
      text =
        "task e1 single t1 priority 0 watchdog 1000\ntask e2 single t2 priority 1\n" <>
          "var_global t1 bool at panel.i.0\nvar_global t2 bool at panel.i.1\n" <>
          "var_global y bool at panel.q.0\nvar_global hits dint\n" <>
          "program a count with e1\n  a.n hits\nprogram b relay with e2\n  b.in t2\n  b.out y\n"

      {:ok, panel} = Sim.start_link(reports: true)
      counter = make_ref()

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}},
          poll: 10,
          idle: 50,
          steps: Sleeps,
          clock: {Counted, counter}
        )

      :ets.insert(Logex.TripTest, {{runner, :counted}, counter})

      # One report changes both triggers: e1's round sleeps 200 ms while the panel
      # waits, and e2's round, at once after it, finds the panel heard: `status/1`
      # running and untripped, y 1, and no trip among the runner's events, read in the
      # order it sent them, up to e2's round, the one that writes y 1. A host that holds
      # the whole VM past the idle watchdog and a poll period, 60 ms here, trips the
      # runner after its rounds by the panel's own heartbeat, `{:watchdog, {:device,
      # "panel", 60}}`, or past decision 484's cap by its lateness (decision 490), as it
      # should a runner silent that long, and `status/1` read after the rounds then
      # reads that trip: under the busy loops the test failed so 1 run in 50 (PLAN.md's
      # RV-19).
      Runner.subscribe(runner, [:trip, :round])
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.get!(runner, "y") == 1
      assert for({:trip, _} = trip <- events_until_written(runner, "y"), do: trip) == []

      # And each poll the panel ran while it waited told the runner (RV-7's review): a
      # device that told it at only some would pass the step's wait for one `back` and
      # its trip, but not this.
      assert [{_key, polled, backs}] = :ets.lookup(Logex.TripTest, {runner, :step})

      assert polled <= backs + 1,
             "the panel ran #{polled} polls in e1's step and told the runner #{backs} times"

      Runner.stop(runner)
    end

    # RV-6's review: a device whose own poll read the change, its sim reporting none,
    # waits on the runner with its next poll armed, and so tells the runner it is back at
    # each poll meanwhile, as one that took a report does. Its next poll was armed only
    # once the runner had answered, so it told the runner nothing while it waited, and a
    # round past the idle watchdog took it for hung: the test above failed so 11 runs in
    # 50 under `scripts/load.sh`, its panel's poll reading the change before the report
    # came, e1's step waiting 5 s for a word the panel never sent. The idle watchdog here
    # is 1000 ms, so that only that wait, past e1's watchdog, fails the test on a loaded
    # machine, where a runner the machine stopped for 60 ms would trip it at 50.
    test "a device waiting on the runner for the change its own poll read is heard at " <>
           "each poll meanwhile, on the real clock" do
      text =
        "task e1 single t1 priority 0 watchdog 1000\ntask e2 single t2 priority 1\n" <>
          "var_global t1 bool at panel.i.0\nvar_global t2 bool at panel.i.1\n" <>
          "var_global y bool at panel.q.0\nvar_global hits dint\n" <>
          "program a count with e1\n  a.n hits\nprogram b relay with e2\n  b.in t2\n  b.out y\n"

      {:ok, panel} = Sim.start_link()
      counter = make_ref()

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}},
          poll: 10,
          idle: 1000,
          steps: Sleeps,
          clock: {Counted, counter}
        )

      :ets.insert(Logex.TripTest, {{runner, :counted}, counter})

      # The panel's next poll reads both triggers' change and waits on the runner while
      # e1's round sleeps 200 ms and then waits for the panel's word; e2's round follows.
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
      assert written(panel, 1000) == %{"panel.q.0" => 1}
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.get!(runner, "hits") == 1
      assert [{_key, polled, backs}] = :ets.lookup(Logex.TripTest, {runner, :step})

      assert backs > 0 and polled <= backs + 1,
             "the panel ran #{polled} polls in e1's step and told the runner #{backs} times"

      Runner.stop(runner)
    end

    test "a device whose round's write is answered in time is heard then" do
      text =
        "task e1 single t1 priority 0\ntask e2 single t2 priority 1\n" <>
          "var_global t1 bool at panel.i.0\nvar_global t2 bool at panel.i.1\n" <>
          "var_global z bool at drive.q.0\nvar_global hits dint\n" <>
          "program a relay with e1\n  a.in t1\n  a.out z\nprogram b count with e2\n  b.n hits\n"

      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(text), poll: 10, idle: 100, steps: Runtime)

      # The drive last read at 20; at 29 one report changes both triggers. e1's round
      # writes the drive, which takes 105 ms, answered at 134, within its deadline, 139;
      # e2's round begins at 134, the drive heard at 134, not at 20.
      Manual.advance(clock, 29)
      Sim.fail(drive, :write, {:delay, 105})
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
      assert %{status: :running, trip: nil, now: 134} = Runner.status(runner)
      assert Runner.get!(runner, "hits") == 1
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 1}
    end

    test "a device that hangs while the runner is tripped is killed at the restart's " <>
           "release and opened again, its inputs read, the deadline in real time and short" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), poll: 10, idle: 300, steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert {:io, "panel", {:error, :eio}} = Runner.status(runner).trip

      # The drive's process held, as one hung in its adapter is, and its stop pressed.
      old = device_pid(runner, "drive")
      :sys.suspend(old)
      Sim.set(drive, "drive.i.0", 1)
      assert Runner.restart(runner, :cold) == :ok
      refute Process.alive?(old)
      assert device_pid(runner, "drive") != old
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.get!(runner, "d") == 1
      refute MapSet.member?(:sys.get_state(runner).down, "drive")
    end

    test "a device that cannot be opened again after the others' release latches them " <>
           "again, each written 0 once more, a released one and one opened again alike" do
      # The panel released, the drive killed while tripped and refused at its opening.
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), poll: 10, steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      killed(runner, "drive")
      Sim.fail(drive, :init, {:error, :refused})
      written = Sim.writes(panel)
      assert Runner.restart(runner, :cold) == {:error, {:io_init, "drive", :refused}}
      assert :sys.get_state(device_pid(runner, "panel")).latched
      Manual.advance(clock, 100)
      assert Sim.writes(panel) == written ++ [%{"panel.q.0" => 0}]
      assert Runner.status(runner).trip == {:io, "panel", {:error, :eio}}

      # The drive opened again, the panel then held and refused: the drive is written 0.
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), poll: 10, idle: 300, steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Process.exit(device_pid(runner, "drive"), :kill)
      assert_receive {Runner, ^runner, {:trip, {:io, "drive", {:down, :killed}}}}, 5000
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 1}
      :sys.suspend(device_pid(runner, "panel"))
      Sim.fail(panel, :init, {:error, :refused})
      assert Runner.restart(runner, :cold) == {:error, {:io_init, "panel", :refused}}
      zeroed_once(drive, "drive.q.0", 1)
      assert Runner.status(runner).trip == {:io, "drive", {:down, :killed}}
    end

    test "a device latched by its own fault while a round runs takes no write of that " <>
           "round's" do
      # The drive polls every 7 ms, at 21 inside the round at 20, which is stuck 30 ms.
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        slow(@conveyor <> "var_global d bool at drive.i.0\n", poll: 7)

      Manual.advance(clock, 15)
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 30})
      Sim.fail(drive, :read, {:error, :eio})
      Manual.advance(clock, 5)

      # The round computed z = 1 and wrote the panel; the drive, latched at 21, took
      # nothing, and the runner tripped on its notice as the next round began.
      assert Runner.get!(runner, "z") == 1
      zeroed_once(panel, "panel.q.0", 1)
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 0}
      refute %{"drive.q.0" => 1} in Sim.writes(drive)
      assert Runner.status(runner).trip == {:io, "drive", {:error, :eio}}
    end

    # Decision 399 (RV-11): an address a fault names is shown as the configuration writes
    # it, its device, `i` and its fields, a text, where the adapter's list printed as a
    # charlist, `{:unknown_address, ~c"\a"}`; a key that is no list of whole numbers, which
    # no configuration writes, as the adapter gave it (decision 443). At a start, at a
    # poll's read and at a restart's.
    test "an address a fault names is shown as the configuration writes it (decision 399)" do
      config =
        configured(
          "var_global x bool at dev.i.0\nvar_global y bool at dev.i.1.3\n" <>
            "var_global o bool\nprogram r relay\n  r.in x\n  r.out o\n"
        )

      {:ok, clock} = Manual.start_link()

      for {bad, shown} <- [
            {%{[7] => 1}, {:unknown_address, "dev.i.7"}},
            {%{[1, 4] => 1}, {:unknown_address, "dev.i.1.4"}},
            {%{[1, 3] => 2}, {:bad_value, "dev.i.1.3", 2}},
            {%{[0] => 7}, {:bad_value, "dev.i.0", 7}},
            {%{pump: 1}, {:unknown_address, :pump}},
            {%{[-1] => 1}, {:unknown_address, [-1]}},
            {%{[1 | 2] => 1}, {:unknown_address, [1 | 2]}},
            {%{"dev.i.9" => 1}, {:unknown_address, "dev.i.9"}},
            {%{[] => 1}, {:unknown_address, []}}
          ] do
        assert Runner.start_link(
                 configuration: config,
                 io: %{"dev" => {Values, values: Map.merge(%{[0] => 0, [1, 3] => 0}, bad)}},
                 clock: {Manual, clock}
               ) == {:error, {:io_init, "dev", shown}}
      end

      # A poll's read, and the restart's, of the panel's eighth input, which is none.
      %{runner: runner, clock: clock, panel: panel} = rig(configured(), poll: 10)
      for _ <- 1..2, do: Sim.fail(panel, :read, {:value, [7], 1})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "panel", {:unknown_address, "panel.i.7"}}

      assert Runner.restart(runner, :cold) ==
               {:error, {:io_init, "panel", {:unknown_address, "panel.i.7"}}}
    end

    test "of two faults in one read, the first address's is named" do
      # Forty inputs, more than a small map holds in order.
      points = for k <- 0..39, do: "var_global i#{k} bool at dev.i.#{k}\n"

      config =
        configured(
          Enum.join(points) <> "var_global o bool\nprogram r relay\n  r.in i0\n  r.out o\n"
        )

      values = Map.new(0..39, &{[&1], 0})
      {:ok, clock} = Manual.start_link()

      for {bad, first} <- [
            {%{[3] => 7, [31] => 9}, {:bad_value, "dev.i.3", 7}},
            {%{[17] => 2, [40] => 1}, {:bad_value, "dev.i.17", 2}},
            {%{[39] => 5, [41] => 1}, {:bad_value, "dev.i.39", 5}}
          ] do
        assert Runner.start_link(
                 configuration: config,
                 io: %{"dev" => {Values, values: Map.merge(values, bad)}},
                 clock: {Manual, clock}
               ) == {:error, {:io_init, "dev", first}}
      end
    end

    test "a device's zero at a trip is given the idle watchdog and a poll period to answer" do
      text = @relayed <> "var_global z bool at drive.q.0\n"
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)
      {:ok, drive} = Sim.start_link()
      {:ok, held} = Agent.start_link(fn -> nil end)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}, "drive" => {HeldWrite, sim: drive, agent: held}},
          clock: {Manual, clock},
          poll: 600,
          idle: 200,
          steps: Boom
        )

      # The drive's zero held inside its write until the test has seen the runner wait for
      # it past the idle watchdog alone, 200 ms of real time from when the zero began, the
      # drive still alive, and then let go, so that it answers within the idle watchdog
      # and a poll period, 800, with all the time a loaded machine takes. RV-18: the zero
      # slept 400 ms, and beside full suites at a load of 18 its answer came 400 to 805
      # ms after the trip began, 426 the median, 613 the ninetieth hundredth, and at 805
      # the runner, as its rule says, killed the drive; a zero let go once the idle
      # watchdog has passed shows the rule with the least of the window spent (M5-5's
      # review: within 200 and 200, a 300 ms zero failed now and then under load).
      old = device_pid(runner, "drive")
      test = self()
      Agent.update(held, fn nil -> test end)
      Sim.set(panel, "panel.i.1", 5)
      tripping = Task.async(fn -> Manual.advance(clock, 10) end)
      assert_receive {HeldWrite, ^old}, 5000
      begun = System.monotonic_time(:millisecond)
      Process.sleep(201)
      assert System.monotonic_time(:millisecond) - begun > 200
      assert Process.alive?(old)
      send(old, {HeldWrite, :go})
      assert Task.await(tripping, 5000) == :ok
      assert Runner.status(runner).trip == {:internal, "boom in the outputs"}
      assert Process.alive?(old)
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 0}]
    end

    test "a device opened again at a restart whose first read does not fit leaves the " <>
           "runner tripped" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Process.exit(device_pid(runner, "drive"), :kill)
      assert_receive {Runner, ^runner, {:trip, {:io, "drive", {:down, :killed}}}}, 5000
      Sim.fail(drive, :read, {:value, [0], 7})

      assert Runner.restart(runner, :cold) ==
               {:error, {:io_init, "drive", {:bad_value, "drive.i.0", 7}}}

      assert Runner.status(runner).trip == {:io, "drive", {:down, :killed}}
    end

    test "a device that cannot be opened at start, for each kind of fault, every device " <>
           "opened before it closed" do
      raised = "the simulated device \"panel\" raised in init, as fail/3 told it"

      for {callback, how, reason} <- [
            {:init, {:error, :refused}, :refused},
            {:init, :raise, {:raised, raised}},
            {:init, :exit, {:exited, {Sim, :init}}},
            {:init, :hang, :timeout},
            {:read, {:error, :eio}, {:error, :eio}},
            {:read, {:value, [0], 2}, {:bad_value, "panel.i.0", 2}},
            {:read, {:value, [7], 0}, {:unknown_address, "panel.i.7"}}
          ] do
        {:ok, clock} = Manual.start_link()
        {:ok, panel} = Sim.start_link(clock: clock)
        {:ok, drive} = Sim.start_link(clock: clock)
        Sim.fail(panel, callback, how)

        assert Runner.start_link(
                 configuration: configured(@read_both),
                 io: %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}},
                 clock: {Manual, clock},
                 idle: 300
               ) == {:error, {:io_init, "panel", reason}}

        assert Sim.closed?(drive)
      end
    end

    test "a runner whose clock goes down stops, a shutdown, every device zeroed and closed" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      ref = Process.monitor(runner)
      Process.flag(:trap_exit, true)
      Process.unlink(clock)
      Process.exit(clock, :kill)

      assert_raise ArgumentError, ~r/is not running/, fn -> Runner.status(runner) end
      assert_receive {:DOWN, ^ref, :process, ^runner, {:shutdown, {:clock, _reason}}}, 5000
      zeroed_once(panel, "panel.q.0", 1)
      zeroed_once(drive, "drive.q.0", 1)
      assert Sim.closed?(panel) and Sim.closed?(drive)
    end

    test "a clock that exits as it is read stops the runner, a shutdown" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@relayed),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {GoneClock, {clock, 5}},
          poll: 1_000_000
        )

      ref = Process.monitor(runner)
      Process.flag(:trap_exit, true)
      Manual.advance(clock, 10)
      assert_receive {:DOWN, ^ref, :process, ^runner, {:shutdown, {:clock, :gone}}}, 5000
    end

    test "a device whose own read fails zeroes itself at once, whatever the runner does" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), poll: 10, steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      :sys.suspend(runner)
      Sim.fail(drive, :read, {:error, :eio})
      Manual.advance(clock, 10)
      zeroed_once(drive, "drive.q.0", 1)
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 1}
      :sys.resume(runner)
      assert Runner.status(runner).trip == {:io, "drive", {:error, :eio}}
      zeroed_once(panel, "panel.q.0", 1)
    end

    test "a fault while tripped changes no reason" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@read_both), poll: 10, steps: Runtime)

      Sim.fail(drive, :read, {:error, :first})
      Manual.advance(clock, 10)
      Sim.fail(panel, :read, {:error, :second})
      Manual.advance(clock, 10)
      Process.exit(device_pid(runner, "panel"), :kill)
      assert Runner.status(runner).trip == {:io, "drive", {:error, :first}}
    end
  end

  # A stand-in whose event task's step waits, on the real clock, until the panel has
  # written its 0 or two seconds have passed, and records which in the table.
  defmodule Waits do
    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)
    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    def cycle_step(runtime, {:timed, "e", _run} = step) do
      [{_key, panel}] = :ets.lookup(Logex.TripTest, {self(), :panel})
      :ets.insert(Logex.TripTest, {{self(), :seen}, zero(panel, 200)})
      Runtime.cycle_step(runtime, step)
    end

    def cycle_step(runtime, step), do: Runtime.cycle_step(runtime, step)

    defp zero(_panel, 0), do: :never
    defp zero(panel, tries), do: zeroed(List.last(Sim.writes(panel)), panel, tries)

    defp zeroed(%{"panel.q.0" => 0}, _panel, _tries), do: :zeroed

    defp zeroed(_last, panel, tries) do
      Process.sleep(10)
      zero(panel, tries - 1)
    end
  end

  # The runner's events up to its first round that writes `point` 1, in the order it sent
  # them, that round's left out.
  defp events_until_written(runner, point, seen \\ []) do
    receive do
      {Runner, ^runner, {:round, _now, %{^point => 1}}} -> Enum.reverse(seen)
      {Runner, ^runner, event} -> events_until_written(runner, point, [event | seen])
    after
      5000 -> flunk("no round wrote #{point} 1; the runner sent #{inspect(Enum.reverse(seen))}")
    end
  end

  # The panel's outputs once the runner has written y = 1, on the real clock.
  defp written(_panel, 0), do: :never
  defp written(panel, tries), do: written(Sim.outputs(panel), panel, tries)

  defp written(%{"panel.q.0" => 1} = outputs, _panel, _tries), do: outputs

  defp written(_outputs, panel, tries) do
    Process.sleep(10)
    written(panel, tries - 1)
  end

  describe "a device waiting on the runner for its own change (decision 124)" do
    # On the real clock, short: the panel's change makes a round at once, whose step is
    # stuck while the panel waits for the runner's answer; the panel hears its deadline,
    # 20 ms and a poll period, there, and zeroes itself.
    test "latches on its deadline while it waits" do
      text =
        "task e single t priority 0 watchdog 20\nvar_global t bool at panel.i.0\n" <>
          "var_global y bool at panel.q.0\nvar_global w bool at panel.i.1\n" <>
          "program r relay with fast\n  r.in w\n  r.out y\ntask fast interval 10 priority 1\n"

      {:ok, panel} = Sim.start_link(reports: true)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Sim, sim: panel}},
          poll: 10,
          steps: Waits
        )

      :ets.insert(__MODULE__, {{runner, :panel}, panel})
      Sim.set(panel, "panel.i.1", 1)
      assert written(panel, 200) == %{"panel.q.0" => 1}
      Sim.set(panel, "panel.i.0", 1)
      assert :ets.lookup_element(__MODULE__, {runner, :seen}, 2) == :zeroed
      assert {:watchdog, {:task, "e", _took, 20}} = Runner.status(runner).trip
      Runner.stop(runner)
    end
  end

  describe "the runner's death (decision 115)" do
    # Each device's process goes down with its runner, which is logged.
    @tag :capture_log
    test "a killed runner's devices write every output 0 once and close" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@conveyor), steps: Runtime)

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      devices = for name <- ["drive", "panel"], do: monitored(device_pid(runner, name))
      Process.flag(:trap_exit, true)
      Process.exit(runner, :kill)
      assert_receive {:EXIT, ^runner, :killed}, 5000
      for ref <- devices, do: assert_receive({:DOWN, ^ref, :process, _pid, :killed}, 5000)

      zeroed_once(panel, "panel.q.0", 1)
      zeroed_once(drive, "drive.q.0", 1)
      assert Sim.closed?(panel) and Sim.closed?(drive)
    end

    # c7-premortem-plant-3, c2-runner-persist-3 (RV-4): a device hung inside its adapter
    # never took its runner's exit, so a killed runner's device held its card, its outputs
    # on, and the next start was refused; it is killed now within the idle watchdog and a
    # poll period of real time of its runner's death, the card free for the next runner.
    @tag :capture_log
    test "a killed runner's device hung inside its adapter is killed within its idle " <>
           "watchdog and a poll period, its card free for the next start" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock, wait: 100)

      text =
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global y bool at panel.q.0\nprogram r relay with fast\n  r.in x\n  r.out y\n"

      opts = [
        configuration: configured(text),
        io: %{"panel" => {Sim, sim: panel}},
        clock: {Manual, clock},
        poll: 10,
        idle: 200,
        steps: Runtime
      ]

      {:ok, runner} = Runner.start_link(opts)
      device = device_pid(runner, "panel")
      ref = Process.monitor(device)
      Sim.fail(panel, :report, :hang)

      assert_raise ArgumentError, ~r/^Logex.IO.Sim waited 100 ms for /, fn ->
        Sim.set(panel, "panel.i.0", 1)
      end

      Process.unlink(runner)
      Process.exit(runner, :kill)

      assert_receive {:DOWN, ^ref, :process, ^device, :killed}, 5000
      {:ok, again} = Runner.start_link(opts)
      assert %{status: :running} = Runner.status(again)
      Runner.stop(again)
    end

    @tag :capture_log
    test "a tripped runner killed closes its devices and writes no 0 again" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@relayed <> "var_global z bool at drive.q.0\n"))

      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 5})
      Manual.advance(clock, 10)
      zeroed = {Sim.writes(panel), Sim.writes(drive)}
      devices = for name <- ["drive", "panel"], do: Process.monitor(device_pid(runner, name))
      Process.flag(:trap_exit, true)
      Process.exit(runner, :kill)
      for ref <- devices, do: assert_receive({:DOWN, ^ref, :process, _pid, :killed}, 5000)
      assert {Sim.writes(panel), Sim.writes(drive)} == zeroed
      assert Sim.closed?(panel) and Sim.closed?(drive)
    end

    test "a stop while a device waits on the runner for its change zeroes and closes it " <>
           "once, the change a report's or a poll's" do
      text =
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global w dint at panel.i.2\nvar_global y bool at panel.q.0\n" <>
          "program r relay with fast\n  r.in x\n  r.out y\n"

      for {reports, poll} <- [{true, 1_000_000}, {false, 10}] do
        {:ok, clock} = Manual.start_link()
        {:ok, panel} = Sim.start_link(reports: reports, clock: clock)

        {:ok, runner} =
          Runner.start_link(
            configuration: configured(text),
            io: %{"panel" => {Closes, sim: panel}},
            clock: {Manual, clock},
            poll: poll
          )

        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10)
        assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 1}

        # The runner held, the panel's change waits in its mailbox, the panel waiting on
        # it, the change reported as it is set or read at the poll at 20; the stop is
        # served all the same, and closes the panel while it waits.
        :sys.suspend(runner)
        spawn(fn -> Sim.set(panel, "panel.i.2", 5) end)
        spawn(fn -> Manual.advance(clock, 10) end)
        waiting(runner)
        assert Runner.stop(runner) == :ok
        zeroed_once(panel, "panel.q.0", 1)
        assert :ets.lookup_element(__MODULE__, {:closes, panel}, 2) == 1
      end
    end

    @tag :capture_log
    test "a runner that crashes in a round a device's change made zeroes and closes that " <>
           "device once" do
      text =
        "task e single t priority 0\nvar_global t bool at panel.i.0\n" <>
          "var_global boom dint at panel.i.1\nvar_global x bool at panel.i.2\n" <>
          "var_global y bool at panel.q.0\nprogram r relay with e\n  r.in x\n  r.out y\n"

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text),
          io: %{"panel" => {Closes, sim: panel}},
          clock: {Manual, clock},
          poll: 1_000_000,
          steps: Garbage
        )

      Process.unlink(runner)
      ref = Process.monitor(runner)
      Sim.set(panel, %{"panel.i.1" => 6, "panel.i.2" => 1})
      Sim.set(panel, "panel.i.0", 1)
      assert_receive {:DOWN, ^ref, :process, ^runner, {:function_clause, _stack}}, 5000
      assert Sim.closed?(panel)
      # The first round's 0, its relay not run, and the close's, once.
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      assert :ets.lookup_element(__MODULE__, {:closes, panel}, 2) == 1
    end

    test "a device that was never opened is neither zeroed nor closed as it stops" do
      {:ok, clock} = Manual.start_link()

      config =
        configured(
          "task fast interval 10 priority 1\nvar_global y bool at panel.q.0\n" <>
            "var_global x bool\nprogram r relay with fast\n  r.in x\n  r.out y\n"
        )

      assert Runner.start_link(
               configuration: config,
               io: %{"panel" => {RefusingIO, test: self()}},
               clock: {Manual, clock}
             ) == {:error, {:io_init, "panel", {:refused, self()}}}

      refute_received {:written, _values}
      refute_received :closed
    end

    # The device's process goes down as its adapter's close raises, which is logged.
    @tag :capture_log
    test "a close that raises is passed over, and no 0 is written again as the device stops" do
      %{runner: runner, clock: clock, panel: panel} = rig(configured(@conveyor), steps: Runtime)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.fail(panel, :close, :raise)
      assert Runner.stop(runner) == :ok
      zeroed_once(panel, "panel.q.0", 1)
    end

    @tag :capture_log
    test "a runner that crashes zeroes and closes every device, and its supervisor does " <>
           "not start it again" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      opts = [
        configuration: configured(),
        io: %{"panel" => {Sim, sim: panel}},
        clock: {Manual, clock},
        steps: Garbage
      ]

      {:ok, supervisor} = Supervisor.start_link([{Runner, opts}], strategy: :one_for_one)
      [{Runner, runner, :worker, [Runner]}] = Supervisor.which_children(supervisor)
      ref = Process.monitor(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.set(panel, "panel.i.1", 6)
      Manual.advance(clock, 10)
      assert_receive {:DOWN, ^ref, :process, ^runner, {:function_clause, _stack}}, 5000
      zeroed_once(panel, "panel.q.0", 1)
      assert Sim.closed?(panel)
      assert Supervisor.which_children(supervisor) == []
    end
  end

  describe "growth" do
    # d devices, each with one output the relay drives, and the panel's `boom`.
    defp crowd(d) do
      outputs = for k <- 1..d, do: "var_global y#{k} bool at dev#{k}.q.0\n"

      relays =
        for k <- 1..d, do: "program r#{k} relay with fast\n  r#{k}.in x\n  r#{k}.out y#{k}\n"

      configured(
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global boom dint at panel.i.1\n" <> Enum.join(outputs) <> Enum.join(relays)
      )
    end

    # The runner's reductions over the round that trips, every device zeroed.
    defp trip_cost(d) do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      io =
        Map.new(1..d, fn k ->
          {:ok, sim} = Sim.start_link(clock: clock)
          {"dev#{k}", {Sim, sim: sim}}
        end)

      {:ok, runner} =
        Runner.start_link(
          configuration: crowd(d),
          io: Map.put(io, "panel", {Sim, sim: panel}),
          clock: {Manual, clock},
          poll: 1_000_000,
          steps: Boom
        )

      Sim.set(panel, "panel.i.1", 5)
      {:reductions, before} = Process.info(runner, :reductions)
      Manual.advance(clock, 10)
      {:reductions, later} = Process.info(runner, :reductions)
      {:internal, _message} = Runner.status(runner).trip
      Runner.stop(runner)
      later - before
    end

    test "a trip's work is linear in the devices" do
      ratio = trip_cost(32) / trip_cost(8)
      assert ratio < @trip_bound, "4x the devices took #{Float.round(ratio, 2)}x"
    end
  end

  defp b(true), do: 1
  defp b(false), do: 0

  # The conveyor of a drive whose card gives its speed, a dint, the panel's x running y
  # on the panel and z on the drive.
  @speed """
  task fast interval 10 priority 1

  var_global x     bool at panel.i.0
  var_global speed dint at drive.i.0
  var_global y     bool at panel.q.0
  var_global z     bool at drive.q.0

  program r relay with fast
    r.in  x
    r.out y

  program s relay with fast
    s.in  x
    s.out z
  """

  @too_fast 2_147_483_648

  # The conveyor running, the drive's speed 1000, and then its card giving a speed no
  # dint holds `bad` reads running, which trips the runner at its next read.
  defp tripped_on_speed(extra, bad) do
    rig = rig(configured(@speed), [poll: 10, steps: Runtime] ++ extra)
    %{runner: runner, clock: clock, panel: panel, drive: drive} = rig
    Sim.set(drive, "drive.i.0", 1000)
    Sim.set(panel, "panel.i.0", 1)
    Manual.advance(clock, 10)
    assert Runner.get!(runner, "speed") == 1000
    assert {Sim.outputs(panel), Sim.outputs(drive)} == {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}
    for _ <- 1..bad, do: Sim.fail(drive, :read, {:value, [0], @too_fast})
    Manual.advance(clock, 10)
    assert Runner.status(runner).trip == {:io, "drive", {:bad_value, "drive.i.0", @too_fast}}
    zeroed_once(panel, "panel.q.0", 1)
    zeroed_once(drive, "drive.q.0", 1)
    rig
  end

  describe "a restart reads every device before its first round (decision 142)" do
    test "a card still giving a value that does not fit leaves the runner tripped, the " <>
           "restart answered with its fault, cold or warm, nothing written but 0" do
      for mode <- [:cold, :warm] do
        %{runner: runner, clock: clock, panel: panel, drive: drive} = tripped_on_speed([], 3)
        Runner.subscribe(runner)
        %{rounds: rounds} = Runner.status(runner)
        {panel_at, drive_at} = {length(Sim.writes(panel)), length(Sim.writes(drive))}

        # Each restart refused, its trip kept, and every device latched again, its 0
        # written once more (decision 136): nothing switches on.
        for _ <- 1..2 do
          assert Runner.restart(runner, mode) ==
                   {:error, {:io_init, "drive", {:bad_value, "drive.i.0", @too_fast}}}

          assert %{status: :tripped, trip: {:io, "drive", {:bad_value, "drive.i.0", @too_fast}}} =
                   Runner.status(runner)
        end

        Manual.advance(clock, 100)

        assert Enum.drop(Sim.writes(panel), panel_at) == [
                 %{"panel.q.0" => 0},
                 %{"panel.q.0" => 0}
               ]

        assert Enum.drop(Sim.writes(drive), drive_at) == [
                 %{"drive.q.0" => 0},
                 %{"drive.q.0" => 0}
               ]

        assert %{status: :tripped, rounds: ^rounds} = Runner.status(runner)
        refute_received {Runner, ^runner, {:restart, _mode}}

        # Put right, the next restart runs.
        assert Runner.restart(runner, mode) == :ok
        assert_received {Runner, ^runner, {:restart, ^mode}}

        assert {Sim.outputs(panel), Sim.outputs(drive)} ==
                 {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}
      end
    end

    test "a card put right before the restart lets it run, its first round on what the " <>
           "card gives now, cold or warm" do
      for mode <- [:cold, :warm] do
        %{runner: runner, panel: panel, drive: drive} = tripped_on_speed([], 1)

        # Mended while tripped, and read by no poll before the restart: the restart's own
        # read gives the first round its speed.
        Sim.set(drive, "drive.i.0", 1200)
        assert Runner.restart(runner, mode) == :ok
        assert %{status: :running, trip: nil} = Runner.status(runner)
        assert Runner.get!(runner, "speed") == 1200
        assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 1}
        assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 1}
      end
    end

    test "each kind of fault in a restart's read is the restart's answer, in the card's " <>
           "own words" do
      raised = "the simulated device \"drive\" raised in read, as fail/3 told it"

      for {how, cause} <- [
            {{:error, :eio}, {:error, :eio}},
            {:raise, {:raised, raised}},
            {:throw, {:thrown, {Sim, :read}}},
            {:exit, {:exited, {Sim, :read}}},
            {{:value, [7], 1}, {:unknown_address, "drive.i.7"}}
          ] do
        %{runner: runner, drive: drive} = tripped_on_speed([], 1)
        Sim.fail(drive, :read, how)
        assert Runner.restart(runner, :cold) == {:error, {:io_init, "drive", cause}}
        assert Runner.status(runner).trip == {:io, "drive", {:bad_value, "drive.i.0", @too_fast}}
        assert Runner.restart(runner, :cold) == :ok
      end
    end

    # Decision 262: a restart refused writes every 0 again, and a device that does not take
    # it is named by status/1 until a restart, or its poll's write of it, takes it.
    test "a restart refused names a device whose 0 it does not take, and a restart releases it" do
      %{runner: runner, drive: drive, panel: panel} = tripped_on_speed([], 1)
      assert Runner.status(runner).unzeroed == []
      Sim.fail(drive, :read, {:value, [7], 1})
      Sim.fail(panel, :write, {:error, :eio})
      before = Sim.writes(panel)

      assert Runner.restart(runner, :cold) ==
               {:error, {:io_init, "drive", {:unknown_address, "drive.i.7"}}}

      assert Sim.writes(panel) == before
      assert %{status: :tripped, unzeroed: ["panel"]} = Runner.status(runner)
      assert Runner.restart(runner, :cold) == :ok
      assert %{status: :running, unzeroed: []} = Runner.status(runner)
    end

    # Decision 439 (RV-16), the leave for a reread limited by the idle watchdog and a poll
    # period: the hung read is cut at the drive's own opening limit, given the 300 ms the
    # idle watchdog gave it here, where it was cut at 310.
    test "a card hung in a restart's read is killed, the restart answered :timeout, and " <>
           "opened again at the next restart" do
      %{runner: runner, drive: drive} = tripped_on_speed([idle: 300, open: 300], 1)
      old = device_pid(runner, "drive")
      Sim.fail(drive, :read, :hang)
      assert Runner.restart(runner, :warm) == {:error, {:io_init, "drive", :timeout}}
      refute Process.alive?(old)
      assert Runner.status(runner).trip == {:io, "drive", {:bad_value, "drive.i.0", @too_fast}}
      assert Runner.restart(runner, :warm) == :ok
      assert device_pid(runner, "drive") != old
      assert Sim.outputs(drive) == %{"drive.q.0" => 1}
    end

    test "the cards are read in device-name order, the first that fails the restart's " <>
           "answer, the rest read at the next" do
      %{runner: runner, panel: panel, drive: drive} = tripped_on_speed([], 1)
      Sim.fail(panel, :read, {:value, [0], 2})
      Sim.fail(drive, :read, {:error, :eio})
      assert Runner.restart(runner, :cold) == {:error, {:io_init, "drive", {:error, :eio}}}

      assert Runner.restart(runner, :cold) ==
               {:error, {:io_init, "panel", {:bad_value, "panel.i.0", 2}}}

      assert Runner.restart(runner, :cold) == :ok

      assert {Sim.outputs(panel), Sim.outputs(drive)} ==
               {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}
    end

    # Found by M4-6's third verification: the device took a restart's read as what it had
    # passed on before the runner checked it, so an address that is no input point's,
    # which no good read gives again, stayed in it for good and the same fault, read again
    # later, was never passed on.
    test "a restart's read the runner refuses leaves nothing in the device to hide the " <>
           "same fault at a later read" do
      %{runner: runner, clock: clock, drive: drive} = tripped_on_speed([], 1)
      Sim.fail(drive, :read, {:value, [7], 1})

      assert Runner.restart(runner, :cold) ==
               {:error, {:io_init, "drive", {:unknown_address, "drive.i.7"}}}

      assert Runner.restart(runner, :cold) == :ok
      Manual.advance(clock, 10)
      assert %{status: :running} = Runner.status(runner)
      Sim.fail(drive, :read, {:value, [7], 1})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "drive", {:unknown_address, "drive.i.7"}}
    end

    test "a poll's change the runner refuses leaves nothing in the device to hide the " <>
           "same fault after a restart" do
      %{runner: runner, clock: clock, drive: drive} = tripped_on_speed([], 1)
      assert Runner.restart(runner, :cold) == :ok
      Sim.fail(drive, :read, {:value, [7], 1})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "drive", {:unknown_address, "drive.i.7"}}
      assert Runner.restart(runner, :cold) == :ok
      Manual.advance(clock, 10)
      Sim.fail(drive, :read, {:value, [7], 1})
      Manual.advance(clock, 10)
      assert Runner.status(runner).trip == {:io, "drive", {:unknown_address, "drive.i.7"}}
    end

    # A device's change read before a restart, waiting in the runner's mailbox behind it,
    # is overtaken by the restart's own read: a reading taken before the restart trips
    # nothing after it and overwrites nothing it read.
    test "a change read before a restart and taken after it is stale: a bad one trips " <>
           "nothing, a good one overwrites nothing the restart read" do
      for {before, now} <- [{@too_fast, 1000}, {1500, 1700}] do
        %{runner: runner, clock: clock, panel: panel, drive: drive} = tripped_on_speed([], 1)
        Sim.set(drive, "drive.i.0", 1000)

        case before do
          @too_fast -> Sim.fail(drive, :read, {:value, [0], @too_fast})
          speed -> Sim.set(drive, "drive.i.0", speed)
        end

        :sys.suspend(runner)
        restart = Task.async(fn -> Runner.restart(runner, :cold) end)
        restart_waiting(runner)
        poll = Task.async(fn -> Manual.advance(clock, 10) end)
        changes_waiting(runner)
        Sim.set(drive, "drive.i.0", now)
        :sys.resume(runner)
        assert Task.await(restart) == :ok
        Task.await(poll)

        assert %{status: :running, trip: nil} = Runner.status(runner)
        assert Runner.get!(runner, "speed") == now
        assert :sys.get_state(device_pid(runner, "drive")).image == %{[0] => now}

        assert {Sim.outputs(panel), Sim.outputs(drive)} ==
                 {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}
      end
    end

    # Found by M4-6's fourth verification: a device released heard the restart's count
    # at once, so a reading it took between its release and its own reread, while the
    # runner read the devices before it, was passed on as the restart's own, taken after
    # the restart over what its reread read: a bad one tripped the runner just after the
    # restart answered :ok.
    test "a change read between a device's release and its reread is never passed on: " <>
           "a bad one trips nothing, an older one overwrites nothing" do
      for how <- [:poll, :report], window <- [2, 0] do
        %{runner: runner, panel: panel, drive: drive} = tripped_on_speed([idle: 5000], 1)
        panel_pid = device_pid(runner, "panel")
        next = :sys.get_state(panel_pid).next
        reads = Sim.reads(panel)

        # The drive, read first, held inside its reread's read, the panel released.
        :sys.suspend(drive)
        restart = Task.async(fn -> Runner.restart(runner, :cold) end)
        called(drive)

        case how do
          :poll ->
            Sim.fail(panel, :read, {:value, [0], window})
            send(panel_pid, {Logex.Runner.Device, :poll, next})
            read_since(panel, reads)

          :report ->
            Sim.fail(panel, :report, {:value, [0], window})
            report = Task.async(fn -> Sim.set(panel, "panel.i.5", 1) end)
            reported_or_passed(report, runner)
        end

        :sys.resume(drive)
        assert Task.await(restart) == :ok
        :sys.get_state(panel_pid)
        assert %{status: :running, trip: nil} = Runner.status(runner)
        assert Runner.get!(runner, "x") == 1
        assert :sys.get_state(panel_pid).image[[0]] == 1

        assert {Sim.outputs(panel), Sim.outputs(drive)} ==
                 {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}
      end
    end

    # Decision 462 (RV-17): the drive's reread held in its sim, `Sim.hold/1`, until the
    # panel, released, has polled and taken the bad reading, and only then let go, so that
    # the rule is proved on any machine. Until then the drive's reread slept 800 ms, the bad
    # reading told 100 ms in, and a loaded machine that ran no panel poll within the sleep
    # left the bad reading to the panel's own reread, which refused the restart (one in 50
    # in RV-11's review, three in 100 in RV-7's; RV-7's question 5). The drive's own
    # opening limit, 5000 ms unless set, bounds its reread, held, since decision 439 (RV-16),
    # as the idle watchdog of 5000 ms and a poll period did before it.
    test "on the real clock, a bad reading of a device released while the one before " <>
           "it is read again trips nothing" do
      {:ok, panel} = Sim.start_link()
      {:ok, drive} = Sim.start_link()
      Sim.set(drive, [0], 1000)
      Sim.set(panel, [0], 1)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@speed),
          io: %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}},
          clock: {Logex.Runner.Clock.Monotonic, nil},
          poll: 10,
          idle: 5000
        )

      Sim.fail(panel, :read, {:value, [0], 2})
      tripped(runner, 0)
      assert Runner.status(runner).trip == {:io, "panel", {:bad_value, "panel.i.0", 2}}

      # The drive, read first, held in its reread, every device released before it; the
      # bad reading told the panel and taken by a poll of its own, its reread waiting
      # behind the drive's.
      Sim.hold(drive)
      restart = Task.async(fn -> Runner.restart(runner, :cold) end)
      reread_held(drive, 0)
      Sim.fail(panel, :read, {:value, [0], 2})
      read_since(panel, Sim.reads(panel))
      assert Task.yield(restart, 0) == nil
      Sim.let_go(drive)

      assert Task.await(restart) == :ok
      assert %{status: :running, trip: nil} = Runner.status(runner)
      # And two polls of the panel later, nothing it held passed on.
      read_since(panel, Sim.reads(panel) + 1)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.get!(runner, "x") == 1
      Runner.stop(runner)
    end

    test "a reading between a device's reread and its taking is passed on against the " <>
           "reread, never lost to the image from before" do
      %{runner: runner, panel: panel} = tripped_on_speed([idle: 5000], 1)
      panel_pid = device_pid(runner, "panel")
      next = :sys.get_state(panel_pid).next

      # The panel's reread gives x 0, held inside its read until a poll waits behind it,
      # the poll reading x 1 again, as the image from before the restart holds it.
      Sim.fail(panel, :read, {:value, [0], 0})
      :sys.suspend(panel)
      restart = Task.async(fn -> Runner.restart(runner, :cold) end)
      called(panel)
      send(panel_pid, {Logex.Runner.Device, :poll, next})
      :sys.resume(panel)
      assert Task.await(restart) == :ok
      :sys.get_state(panel_pid)

      # The poll's x 1 taken by the runner for its next round, and the device's image.
      assert :sys.get_state(runner).values["x"] == 1
      assert :sys.get_state(panel_pid).image[[0]] == 1
    end

    @trigger """
    task e single t priority 1

    var_global x     bool at panel.i.0
    var_global speed dint at drive.i.0
    var_global t     bool at drive.i.1
    var_global y     bool at panel.q.0

    program r relay with e
      r.in  x
      r.out y
    """

    test "a restart's read of some points keeps the rest of the device's image: a " <>
           "trigger read again unchanged makes no round" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)
      {:ok, agent} = Agent.start_link(fn -> %{inputs: %{[0] => 1000, [1] => 1}, next: []} end)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@trigger),
          io: %{"panel" => {Sim, sim: panel}, "drive" => {Partial, agent: agent}},
          clock: {Manual, clock},
          poll: 10
        )

      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      Sim.fail(panel, :read, {:value, [0], 7})
      Manual.advance(clock, 10)
      assert {:io, "panel", _} = Runner.status(runner).trip

      # The restart's read of the drive gives its speed alone.
      Agent.update(agent, &%{&1 | next: [%{[0] => 1000}]})
      Runner.subscribe(runner, [:round])
      assert Runner.restart(runner, :cold) == :ok
      %{rounds: rounds} = Runner.status(runner)
      Manual.advance(clock, 10)
      assert %{rounds: ^rounds, trip: nil} = Runner.status(runner)
      assert_received {Runner, ^runner, {:round, 0, _}}
      refute_received {Runner, ^runner, {:round, _, _}}
    end

    @loads """
    task fast interval 10 priority 1

    var_global x     bool at panel.i.0
    var_global speed dint at drive.i.0
    var_global load  dint at drive.i.1
    var_global y     bool at panel.q.0

    program r relay with fast
      r.in  x
      r.out y
    """

    test "readings between a device's reread and its taking, each of some points, are " <>
           "merged and passed on together" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)
      {:ok, agent} = Agent.start_link(fn -> %{inputs: %{[0] => 1000, [1] => 5}, next: []} end)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@loads),
          io: %{"panel" => {Sim, sim: panel}, "drive" => {Partial, agent: agent}},
          clock: {Manual, clock},
          poll: 10,
          idle: 5000
        )

      Sim.fail(panel, :read, {:value, [0], 7})
      Manual.advance(clock, 10)
      assert {:io, "panel", _} = Runner.status(runner).trip
      drive_pid = device_pid(runner, "drive")
      next = :sys.get_state(drive_pid).next

      # The reread reads both points, and two polls that wait behind it one each.
      Agent.update(agent, fn state ->
        %{
          state
          | inputs: %{[0] => 1200, [1] => 7},
            next: [%{[0] => 1100, [1] => 6}, %{[0] => 1200}, %{[1] => 7}]
        }
      end)

      :sys.suspend(agent)
      restart = Task.async(fn -> Runner.restart(runner, :cold) end)
      called(agent)
      send(drive_pid, {Logex.Runner.Device, :poll, next})
      send(drive_pid, {Logex.Runner.Device, :poll, next + 10})
      :sys.resume(agent)
      assert Task.await(restart) == :ok
      :sys.get_state(drive_pid)

      assert Map.take(:sys.get_state(runner).values, ["speed", "load"]) == %{
               "speed" => 1200,
               "load" => 7
             }

      assert :sys.get_state(drive_pid).image == %{[0] => 1200, [1] => 7}
    end

    @apart """
    task fast interval 10 priority 1

    var_global x     bool at a.i.0
    var_global speed dint at b.i.0
    var_global y     bool at a.q.0

    program r relay with fast
      r.in  x
      r.out y
    """

    # Found by M4-6's fifth verification: a device waiting on the runner for its own
    # change takes only the runner's answers and requests, so a report already in its
    # mailbox was overtaken by the restart's release, reread and taking, and passed on
    # after them, over what the reread read, until the next poll.
    test "a report in a device's mailbox while it waits on the runner, sent before its " <>
           "reread, is older than the restart's read and overwrites nothing" do
      for sent <- [:before_release, :before_reread, :before_a_refused_restart] do
        {:ok, clock} = Manual.start_link()
        {:ok, a} = Sim.start_link(clock: clock)
        {:ok, agent} = Agent.start_link(fn -> %{inputs: %{[0] => 1000}, next: []} end)

        {:ok, runner} =
          Runner.start_link(
            configuration: configured(@apart),
            io: %{"a" => {Sim, sim: a}, "b" => {Partial, agent: agent}},
            clock: {Manual, clock},
            poll: 100,
            idle: 5000
          )

        Sim.set(a, "a.i.0", 1)
        Sim.fail(a, :read, {:value, [0], 7})
        Manual.advance(clock, 100)
        assert {:io, "a", _} = Runner.status(runner).trip
        b = device_pid(runner, "b")

        # b's change waits in the runner's mailbox behind the restart, b waiting on it.
        :sys.suspend(runner)
        restart = Task.async(fn -> Runner.restart(runner, :cold) end)
        restart_waiting(runner)
        refused = refused_first(sent, runner, agent)
        send(b, {:report, %{[0] => 1500}})
        changes_waiting(runner)
        Agent.update(agent, &%{&1 | inputs: %{[0] => 1200}})

        case sent do
          :before_reread ->
            :sys.suspend(a)
            :sys.resume(runner)
            called(a)
            send(b, {:report, %{[0] => 1}})
            :sys.resume(a)

          _before_release ->
            send(b, {:report, %{[0] => 1}})
            :sys.resume(runner)
        end

        assert Task.await(restart) == refused_restart(refused)
        assert second_restart(refused) == :ok
        :sys.get_state(b)

        # A round, and no poll of b, which would read 1200 again.
        Manual.advance(clock, 10)
        assert %{status: :running, trip: nil} = Runner.status(runner)
        assert Runner.get!(runner, "speed") == 1200
        assert :sys.get_state(b).image == %{[0] => 1200}

        # A report after the restart is passed on.
        send(b, {:report, %{[0] => 1300}})
        :sys.get_state(b)
        Manual.advance(clock, 10)
        assert Runner.get!(runner, "speed") == 1300
        Runner.stop(runner)
      end
    end

    # Found by M4-6's sixth verification: the fence was sent once the reread had read, so
    # a report the device was sent while its adapter read, which may give what the read's
    # sample missed, came before the fence and was dropped, the input wrong until the next
    # poll.
    test "a report a device is sent while its restart's read samples is newer than that " <>
           "read, and passed on after it" do
      {:ok, clock} = Manual.start_link()
      {:ok, a} = Sim.start_link(clock: clock)
      {:ok, agent} = Agent.start_link(fn -> {1000, nil} end)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@apart),
          io: %{"a" => {Sim, sim: a}, "b" => {Slips, agent: agent}},
          clock: {Manual, clock},
          poll: 100
        )

      Sim.set(a, "a.i.0", 1)
      Sim.fail(a, :read, {:value, [0], 7})
      Manual.advance(clock, 100)
      assert {:io, "a", _} = Runner.status(runner).trip

      # The restart's read samples 2000, and the input goes to 3000 as it reads.
      Agent.update(agent, fn _ -> {2000, 3000} end)
      assert Runner.restart(runner, :cold) == :ok
      :sys.get_state(device_pid(runner, "b"))

      # A round, and no poll of b, which would read 3000 again.
      Manual.advance(clock, 10)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.get!(runner, "speed") == 3000
      assert :sys.get_state(device_pid(runner, "b")).image == %{[0] => 3000}
    end

    @pushed """
    task fast interval 10 priority 1

    var_global x     bool at a.i.0
    var_global speed dint at b.i.0
    var_global load  dint at b.i.1
    var_global level dint at b.i.2
    var_global y     bool at a.q.0

    program r relay with fast
      r.in  x
      r.out y
    """

    # b over a Partial adapter whose read gives `inputs`, a reported first, the runner
    # tripped on a's read.
    defp pushed(inputs, reports) do
      {:ok, clock} = Manual.start_link()
      {:ok, a} = Sim.start_link(clock: clock)
      {:ok, agent} = Agent.start_link(fn -> %{inputs: inputs, next: []} end)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(@pushed),
          io: %{"a" => {Sim, sim: a}, "b" => {Partial, agent: agent}},
          clock: {Manual, clock},
          poll: 100,
          idle: 5000
        )

      b = device_pid(runner, "b")
      send(b, {:report, reports})
      :sys.get_state(b)
      Sim.set(a, "a.i.0", 1)
      Sim.fail(a, :read, {:value, [0], 7})
      Manual.advance(clock, 100)
      assert {:io, "a", _} = Runner.status(runner).trip
      %{runner: runner, clock: clock, a: a, b: b, agent: agent}
    end

    # A restart whose read of b gives `reread`, b sent each report once released, while
    # a, read first, is held inside its read.
    defp reported_in_window(%{runner: runner, a: a, b: b, agent: agent}, reread, reports) do
      Agent.update(agent, &%{&1 | next: [reread]})
      :sys.suspend(a)
      restart = Task.async(fn -> Runner.restart(runner, :cold) end)
      called(a)
      for report <- reports, do: send(b, {:report, report})
      :sys.get_state(b)
      :sys.resume(a)
      Task.await(restart)
    end

    # Found by M4-6's seventh verification: a device's readings between its release and
    # its reread were dropped, safe only for the points the reread gives, so a report of a
    # point the adapter's read leaves out was lost for good.
    test "a report between a device's release and its reread, of a point its read does " <>
           "not give, is taken by the restart" do
      rig = pushed(%{}, %{[0] => 1000, [1] => 5})
      assert Runner.get!(rig.runner, "speed") == 1000
      assert reported_in_window(rig, %{}, [%{[0] => 1500}, %{[0] => 2000}]) == :ok
      assert %{status: :running, trip: nil} = Runner.status(rig.runner)
      assert Runner.get!(rig.runner, "speed") == 2000
      assert :sys.get_state(rig.b).image == %{[0] => 2000, [1] => 5}
      Manual.advance(rig.clock, 1000)
      assert Runner.get!(rig.runner, "speed") == 2000
    end

    test "a bad report between a device's release and its reread, of a point its read " <>
           "does not give, refuses the restart with the device's fault" do
      for {reread, speed} <- [{%{}, 1000}, {%{[0] => 1200}, 1200}],
          {bad, cause} <- [
            {%{[2] => @too_fast}, {:bad_value, "b.i.2", @too_fast}},
            {%{[5] => 1}, {:unknown_address, "b.i.5"}}
          ] do
        rig = pushed(%{}, %{[0] => 1000, [1] => 5, [2] => 0})

        assert reported_in_window(rig, reread, [%{[1] => 6}, bad]) ==
                 {:error, {:io_init, "b", cause}}

        assert %{status: :tripped, trip: {:io, "a", _}} = Runner.status(rig.runner)

        # The refused point is dropped and the rest of the read passed on, as a change
        # read while tripped is, and the next restart reads afresh.
        :sys.get_state(rig.b)
        assert taken_while_tripped(rig) == {speed, 6}
        assert :sys.get_state(rig.b).image == %{[0] => speed, [1] => 6, [2] => 0}
        assert Runner.restart(rig.runner, :cold) == :ok
        assert {Runner.get!(rig.runner, "speed"), Runner.get!(rig.runner, "load")} == {speed, 6}
        assert Runner.get!(rig.runner, "level") == 0
        Runner.stop(rig.runner)
      end
    end

    # Found by M4-6's eighth verification: a change answered :stale was dropped, safe only
    # for the points the restart's read gives, so one of a point the adapter's read
    # leaves out was lost for good.
    test "a report of a point a device's read does not give, passed on before its release " <>
           "and answered stale, is given with the restart's read" do
      rig = pushed(%{}, %{[0] => 1000, [1] => 5})
      :sys.suspend(rig.runner)
      restart = Task.async(fn -> Runner.restart(rig.runner, :cold) end)
      restart_waiting(rig.runner)
      send(rig.b, {:report, %{[0] => 1500}})
      changes_waiting(rig.runner)
      :sys.resume(rig.runner)
      assert Task.await(restart) == :ok
      :sys.get_state(rig.b)
      assert %{status: :running, trip: nil} = Runner.status(rig.runner)
      assert Runner.get!(rig.runner, "speed") == 1500
      assert :sys.get_state(rig.b).image == %{[0] => 1500, [1] => 5}
    end

    # Found by M4-6's eighth verification: a report in a device's mailbox as its reread
    # began, handled after the fence was set, was dropped whole, so one of a point the
    # read leaves out was lost; it is older than the read only where the read gives it.
    test "reports a device handles late, older than its restart's read, are dropped only " <>
           "where the read gives their points" do
      for {reread, want} <- [{%{}, {1500, 9}}, {%{[0] => 1200}, {1200, 9}}] do
        rig = pushed(%{[0] => 1000}, %{[0] => 1000, [1] => 5})
        Agent.update(rig.agent, &%{&1 | next: [reread]})
        :sys.suspend(rig.runner)
        restart = Task.async(fn -> Runner.restart(rig.runner, :cold) end)
        restart_waiting(rig.runner)
        send(rig.b, {:report, %{[1] => 6}})
        changes_waiting(rig.runner)

        for report <- [%{[1] => 7}, %{[0] => 1500, [1] => 8}, %{[1] => 9}],
            do: send(rig.b, {:report, report})

        :sys.resume(rig.runner)
        assert Task.await(restart) == :ok
        :sys.get_state(rig.b)

        # A round, and no poll of b.
        Manual.advance(rig.clock, 10)
        assert %{status: :running, trip: nil} = Runner.status(rig.runner)
        assert {Runner.get!(rig.runner, "speed"), Runner.get!(rig.runner, "load")} == want
        {speed, load} = want
        assert :sys.get_state(rig.b).image == %{[0] => speed, [1] => load}
        Runner.stop(rig.runner)
      end
    end

    test "a report a device handles before its fence is older than a poll's read that " <>
           "came before it too, and supersedes it for none of its points" do
      rig = pushed(%{[0] => 1000}, %{[0] => 1000, [1] => 5})
      Agent.update(rig.agent, &%{&1 | next: [%{}, %{[0] => 1300}]})
      next = :sys.get_state(rig.b).next

      # a held inside its read, b suspended once released, its reread, a poll and a
      # report waiting in its mailbox in that order.
      :sys.suspend(rig.a)
      restart = Task.async(fn -> Runner.restart(rig.runner, :cold) end)
      called(rig.a)
      :sys.get_state(rig.b)
      :sys.suspend(rig.b)
      :sys.resume(rig.a)
      reread_waiting(rig.b)
      send(rig.b, {Logex.Runner.Device, :poll, next})
      send(rig.b, {:report, %{[0] => 1100, [1] => 9}})
      :sys.resume(rig.b)
      assert Task.await(restart) == :ok
      :sys.get_state(rig.b)

      # A round, and no poll of b.
      Manual.advance(rig.clock, 10)
      assert {Runner.get!(rig.runner, "speed"), Runner.get!(rig.runner, "load")} == {1300, 9}
      assert :sys.get_state(rig.b).image == %{[0] => 1300, [1] => 9}
    end

    defp reread_waiting(device),
      do: reread_found(Process.info(device, :messages), device)

    defp reread_found({:messages, messages}, device),
      do: reread_seen(Enum.any?(messages, &match?({:"$gen_call", _, :reread}, &1)), device)

    defp reread_seen(true, _device), do: :ok
    defp reread_seen(false, device), do: reread_waiting(device)

    # Found by M4-6's eighth verification: a restart refused on another device ended b's
    # hold and dropped what it held, so a reading of a point its read leaves out, which a
    # moment before the release would have been taken while tripped, was lost.
    test "a restart refused on another device passes on what a device held since its " <>
           "release, and what it passed on before it" do
      for passed_before <- [false, true] do
        rig = pushed(%{}, %{[0] => 1000, [1] => 5})
        before_release(passed_before, rig)
        Sim.fail(rig.a, :read, {:value, [0], 7})
        assert {:error, {:io_init, "a", _}} = reported_in_window(rig, %{}, [%{[1] => 9}])
        :sys.get_state(rig.b)
        assert %{status: :tripped} = Runner.status(rig.runner)
        assert taken_while_tripped(rig) == {speed_before(passed_before), 9}

        assert Runner.restart(rig.runner, :cold) == :ok
        Manual.advance(rig.clock, 1000)

        assert {Runner.get!(rig.runner, "speed"), Runner.get!(rig.runner, "load")} ==
                 {speed_before(passed_before), 9}

        Runner.stop(rig.runner)
      end
    end

    # A change of b passed on, its answer waiting behind a restart refused on a's read.
    defp before_release(false, _rig), do: :ok

    defp before_release(true, rig) do
      Sim.fail(rig.a, :read, {:value, [0], 7})
      :sys.suspend(rig.runner)
      restart = Task.async(fn -> Runner.restart(rig.runner, :cold) end)
      restart_waiting(rig.runner)
      send(rig.b, {:report, %{[0] => 1500}})
      changes_waiting(rig.runner)
      :sys.resume(rig.runner)
      assert {:error, {:io_init, "a", _}} = Task.await(restart)
      :sys.get_state(rig.b)
      assert taken_while_tripped(rig) == {1500, 5}
    end

    # The values a tripped runner has taken from b, which its next round's inputs merge.
    defp taken_while_tripped(rig),
      do: {:sys.get_state(rig.runner).values["speed"], :sys.get_state(rig.runner).values["load"]}

    defp speed_before(false), do: 1000
    defp speed_before(true), do: 1500

    test "a change the runner refuses drops the refused point's reading and passes on the " <>
           "rest at the device's next reading" do
      rig = pushed(%{}, %{[0] => 1000, [1] => 5})
      assert Runner.restart(rig.runner, :cold) == :ok
      send(rig.b, {:report, %{[0] => @too_fast, [1] => 6}})
      :sys.get_state(rig.b)
      assert {:io, "b", {:bad_value, "b.i.0", @too_fast}} = Runner.status(rig.runner).trip
      assert taken_while_tripped(rig) == {1000, 5}
      Manual.advance(rig.clock, 100)
      assert taken_while_tripped(rig) == {1000, 6}
      assert :sys.get_state(rig.b).image == %{[0] => 1000, [1] => 6}
    end

    # Decision 143's scenario as its record now states it: while tripped the host sees
    # the load from before the refused change, the good load or not, and a card that goes
    # on giving the bad speed gives the load no reading that passes, its restart refused.
    test "a tripped runner shows the load from before a change refused for its speed, and " <>
           "a card still bad passes the load on at no reading" do
      for {still_bad, taken, restarted} <- [
            {false, {1000, 6}, :ok},
            {true, {1000, 5}, {:error, {:io_init, "b", {:bad_value, "b.i.0", @too_fast}}}}
          ] do
        rig = pushed(%{}, %{[0] => 1000, [1] => 5})
        assert Runner.restart(rig.runner, :cold) == :ok
        Manual.advance(rig.clock, 10)
        assert Runner.get!(rig.runner, "load") == 5
        card(still_bad, rig.agent)
        send(rig.b, {:report, %{[0] => @too_fast, [1] => 6}})
        :sys.get_state(rig.b)
        assert {:io, "b", {:bad_value, "b.i.0", @too_fast}} = Runner.status(rig.runner).trip
        Manual.advance(rig.clock, 300)
        :sys.get_state(rig.b)
        assert taken_while_tripped(rig) == taken
        assert {Runner.get!(rig.runner, "speed"), Runner.get!(rig.runner, "load")} == {1000, 5}
        assert Runner.restart(rig.runner, :cold) == restarted
        Runner.stop(rig.runner)
      end
    end

    # The card's polls: giving nothing, or the bad speed again.
    defp card(false, _agent), do: :ok
    defp card(true, agent), do: Agent.update(agent, &%{&1 | inputs: %{[0] => @too_fast}})

    test "reports between a device's release and its reread are superseded by the read " <>
           "where it gives their points and taken where it leaves them out, either way" do
      for {reread, want} <- [
            {%{[0] => 1200}, {1200, 6}},
            {%{[1] => 7}, {1100, 7}},
            {%{[0] => 1200, [1] => 7}, {1200, 7}},
            {%{}, {1100, 6}}
          ] do
        rig = pushed(%{[0] => 1000, [1] => 5}, %{})
        assert reported_in_window(rig, reread, [%{[0] => 1050, [1] => 6}, %{[0] => 1100}]) == :ok
        assert {Runner.get!(rig.runner, "speed"), Runner.get!(rig.runner, "load")} == want
        {speed, load} = want
        assert :sys.get_state(rig.b).image == %{[0] => speed, [1] => load}
        Runner.stop(rig.runner)
      end
    end

    # The third kind: a restart refused on b's reread, a second waiting behind it, so that
    # b, waiting on the runner throughout, is read again twice before it handles anything.
    defp refused_first(:before_a_refused_restart, runner, agent) do
      Agent.update(agent, &%{&1 | next: [%{[0] => @too_fast}]})
      second = Task.async(fn -> Runner.restart(runner, :cold) end)
      restarts_waiting(runner, 2)
      second
    end

    defp refused_first(_sent, _runner, _agent), do: nil

    defp second_restart(nil), do: :ok
    defp second_restart(second), do: Task.await(second)

    defp refused_restart(nil), do: :ok
    defp refused_restart(_second), do: {:error, {:io_init, "b", {:bad_value, "b.i.0", @too_fast}}}

    test "a device whose restart is refused goes on passing its changes on while tripped, " <>
           "as after any trip" do
      %{runner: runner, clock: clock, drive: drive} = tripped_on_speed([], 1)
      Sim.fail(drive, :read, {:error, :eio})
      assert Runner.restart(runner, :cold) == {:error, {:io_init, "drive", {:error, :eio}}}
      Sim.set(drive, "drive.i.0", 1300)
      Manual.advance(clock, 10)
      drive_pid = device_pid(runner, "drive")
      assert :sys.get_state(drive_pid).image[[0]] == 1300
      assert :sys.get_state(runner).values["speed"] == 1300
    end

    @tag :tmp_dir
    test "a restart's read is each input point's last value from its device, which an " <>
           "unforce puts back",
         %{tmp_dir: dir} do
      %{runner: runner, clock: clock, drive: drive} =
        tripped_on_speed([forces: Path.join(dir, "forces")], 1)

      :ok = Runner.force(runner, "speed", 5)
      Sim.set(drive, "drive.i.0", 1300)
      assert Runner.restart(runner, :cold) == :ok
      assert Runner.get!(runner, "speed") == 5
      :ok = Runner.unforce(runner, "speed")
      Manual.advance(clock, 20)
      assert Runner.get!(runner, "speed") == 1300
    end
  end

  describe "restart/2 (decision 113)" do
    test "cold and warm each release the latches, restart the resource and run the " <>
           "first round at once, the clock not counting the stopped time" do
      for mode <- [:cold, :warm] do
        %{runner: runner, clock: clock, panel: panel} = rig()
        Runner.subscribe(runner)
        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10)
        assert Runner.get!(runner, "runs") == 2
        Sim.set(panel, "panel.i.1", 5)
        Manual.advance(clock, 10)
        assert %{status: :tripped, now: 20, rounds: 2} = Runner.status(runner)

        # Stopped for a second; the input that tripped it is put right meanwhile.
        Manual.advance(clock, 1000)
        Sim.set(panel, "panel.i.1", 0)
        assert Runner.restart(runner, mode) == :ok
        assert_receive {Runner, ^runner, {:restart, ^mode}}

        # The first round has run: no time counted, the input image kept, every other
        # global at its initial value, and its outputs written.
        assert %{status: :running, trip: nil, now: 20, rounds: 3, refresh_gap: gap} =
                 Runner.status(runner)

        assert gap < 1000
        assert Runner.get!(runner, "runs") == 1
        assert Runner.get!(runner, "x") == 1

        assert Sim.writes(panel) == [
                 %{"panel.q.0" => 0},
                 %{"panel.q.0" => 1},
                 %{"panel.q.0" => 0},
                 %{"panel.q.0" => 1}
               ]

        # And the periodic task keeps its grid from there.
        Manual.advance(clock, 9)
        assert Runner.get!(runner, "runs") == 1
        Manual.advance(clock, 1)
        assert %{now: 30, rounds: 4} = Runner.status(runner)
        assert Runner.get!(runner, "runs") == 2
      end
    end

    test "a restart samples again the triggers logic writes, at their initial values" do
      text =
        "task fast interval 10 priority 1\ntask e single t priority 0\n" <>
          "var_global x bool at panel.i.0\nvar_global boom dint at panel.i.1\n" <>
          "var_global t bool\nvar_global hits dint\n" <>
          "program r relay with fast\n  r.in x\n  r.out t\n" <>
          "program c count with e\n  c.n hits\n"

      %{runner: runner, clock: clock, panel: panel} = rig(configured(text))
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 11)
      assert Runner.get!(runner, "hits") == 1
      Sim.set(panel, "panel.i.1", 5)
      Manual.advance(clock, 9)
      assert Runner.status(runner).status == :tripped
      Sim.set(panel, "panel.i.1", 0)

      # t is 0 again after the restart, and its round sets it to 1: a change logic wrote,
      # whose round comes at the next millisecond (decision 123) and runs e.
      assert Runner.restart(runner, :cold) == :ok
      assert %{rounds: rounds, now: 20} = Runner.status(runner)
      assert Runner.get!(runner, "hits") == 0
      Manual.advance(clock, 1)
      assert %{rounds: after_one} = Runner.status(runner)
      assert after_one == rounds + 1
      assert Runner.get!(runner, "hits") == 1
    end

    test "a restart's first round writes again nothing written before the trip, a poll " <>
           "inside it among it: a restart is never a resume" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} = slow(@conveyor, poll: 10)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 30)
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert {:io, "panel", {:error, :eio}} = Runner.status(runner).trip
      zeroed_once(panel, "panel.q.0", 1)
      zeroed_once(drive, "drive.q.0", 1)
      tripped = {length(Sim.writes(panel)), length(Sim.writes(drive))}

      # x released while tripped, and the restart's first round stuck 15 ms, the devices
      # polled meanwhile with the step's deadline heard: none writes its 1 again, and the
      # round writes its own 0.
      Sim.set(panel, %{"panel.i.0" => 0, "panel.i.1" => 15})
      assert Runner.restart(runner, :cold) == :ok
      {panel_at, drive_at} = tripped
      assert Enum.drop(Sim.writes(panel), panel_at) == [%{"panel.q.0" => 0}]
      assert Enum.drop(Sim.writes(drive), drive_at) == [%{"drive.q.0" => 0}]

      # Decision 396 (RV-11): the restart's first round took 15 ms, so a round is due and
      # the call waits for it, where it was served at once.
      assert called(fn -> Runner.status(runner) end, clock).status == :running
    end

    test "a restart that trips again zeroes once more, and once" do
      %{runner: runner, clock: clock, panel: panel} = rig()
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 5})
      Manual.advance(clock, 10)
      assert Runner.restart(runner, :cold) == :ok
      assert Runner.status(runner).status == :tripped
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 0}, %{"panel.q.0" => 0}]
      Manual.advance(clock, 100)
      assert length(Sim.writes(panel)) == 3
    end

    test "a device the trip latched notices its last deadline with the count of restarts " <>
           "from before, so that a restart taken after it does not trip on it" do
      %{runner: runner, clock: clock, panel: panel} =
        rig(configured(@conveyor), poll: 10, idle: 500, steps: Runtime)

      Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 30)
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:io, "panel", {:error, :eio}}}}
      Sim.set(panel, "panel.i.0", 0)

      # The host's restart waits in the busy runner's mailbox while time passes the
      # latched panel's last deadline; the restart is taken first, and its first round
      # finds no notice from before it.
      :sys.suspend(runner)
      task = Task.async(fn -> Runner.restart(runner, :cold) end)
      restart_waiting(runner)
      Manual.advance(clock, 600)
      :sys.resume(runner)
      assert Task.await(task) == :ok
      assert %{status: :running, trip: nil} = Runner.status(runner)
    end

    # Decision 354: a restart is judged as it arrives. The three tests below pinned the
    # other reading, a restart asked while the runner ran and queued for the share's slot
    # served by a trip that came before the slot, which it then cleared; with the
    # maintainer's leave each now pins the restart refused and the trip standing, and the
    # notices' rule, that none raised before a restart's release trips it, on a restart
    # asked after the trip.
    test "a restart asked while running is refused though a trip comes first (decision " <>
           "354), and one asked after trips on no notice taken with the trip's" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} = relayed_both()
      Runner.subscribe(runner)

      # The host's restart waits in the stuck runner's mailbox, a round owed, so that it is
      # judged as the runner runs and queued for the share's slot; then both devices latch
      # at their deadline, 111, each notice behind it. The drive's trips the runner, whose
      # trip answers the restart refused; the panel's, taken with it, trips nothing more.
      :sys.suspend(runner)
      task = Task.async(fn -> restart_answer(runner, :cold) end)
      restart_waiting(runner)
      Manual.advance(clock, 110)
      zeroed_once(panel, "panel.q.0", 1)
      zeroed_once(drive, "drive.q.0", 1)
      :sys.resume(runner)
      assert Task.await(task) == {:raised, @running}
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:device, "drive", 110}}}}

      assert %{status: :tripped, trip: {:watchdog, {:device, "drive", 110}}} =
               Runner.status(runner)

      refute_received {Runner, ^runner, {:restart, _}}

      # The trip stands until a restart asked after it.
      assert Runner.restart(runner, :cold) == :ok
      assert_receive {Runner, ^runner, {:restart, :cold}}
      assert %{status: :running, trip: nil} = Runner.status(runner)
      Manual.advance(clock, 50)
      assert %{status: :running} = Runner.status(runner)
      refute_received {Runner, ^runner, {:trip, _}}

      assert {List.last(Sim.writes(panel)), List.last(Sim.writes(drive))} ==
               {%{"panel.q.0" => 1}, %{"drive.q.0" => 1}}
    end

    test "a restart asked while running is refused at the trip (decision 354), and one " <>
           "asked after trips on no notice that came in while the trip ran" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} = relayed_both()
      Runner.subscribe(runner)

      # As above, but the drive's process is held, so that its wake at 111 waits for it and
      # the panel's notice alone trips the runner. The drive is let go once the trip waits
      # on its zero: it latches at its wake first, its notice coming in as the trip runs.
      :sys.suspend(runner)
      task = Task.async(fn -> restart_answer(runner, :cold) end)
      restart_waiting(runner)
      drive_device = device_pid(runner, "drive")
      :sys.suspend(drive_device)
      Manual.advance(clock, 110)
      zeroed_once(panel, "panel.q.0", 1)
      :sys.resume(runner)
      zero_waiting(drive_device)
      :sys.resume(drive_device)
      assert Task.await(task) == {:raised, @running}
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:device, "panel", 110}}}}
      assert %{status: :tripped} = Runner.status(runner)
      refute_received {Runner, ^runner, {:restart, _}}

      assert Runner.restart(runner, :cold) == :ok
      assert_receive {Runner, ^runner, {:restart, :cold}}
      assert %{status: :running, trip: nil} = Runner.status(runner)

      assert Enum.take(Sim.writes(drive), -3) == [
               %{"drive.q.0" => 1},
               %{"drive.q.0" => 0},
               %{"drive.q.0" => 1}
             ]

      Manual.advance(clock, 50)
      assert %{status: :running} = Runner.status(runner)
      refute_received {Runner, ^runner, {:trip, _}}
    end

    test "a restart asked while running is refused (decision 354), and one asked after " <>
           "finds each device heard as late as its notices say" do
      %{runner: runner, clock: clock} = relayed_both()
      Runner.subscribe(runner)

      # Both devices latch at 111 and go on reading, each read's "back" waiting in the
      # stuck runner's mailbox to 300, behind the restart, which is refused; the restart
      # asked after runs its first round with each device heard at 300, not at the latch,
      # 189 ms and more before it.
      :sys.suspend(runner)
      task = Task.async(fn -> restart_answer(runner, :cold) end)
      restart_waiting(runner)
      Manual.advance(clock, 299)
      :sys.resume(runner)
      assert Task.await(task) == {:raised, @running}
      assert_receive {Runner, ^runner, {:trip, {:watchdog, {:device, _, 110}}}}
      assert %{status: :tripped} = Runner.status(runner)
      assert Runner.restart(runner, :cold) == :ok
      assert_receive {Runner, ^runner, {:restart, :cold}}
      assert %{status: :running, trip: nil} = Runner.status(runner)
      refute_received {Runner, ^runner, {:trip, _}}
    end

    test "a restart that reaches the runner behind a device's change whose round trips is " <>
           "refused by the trip (decision 354), and one asked after it is served" do
      %{runner: runner, clock: clock, panel: panel, drive: drive} =
        rig(configured(@drive_stopped), poll: 10, idle: 500, steps: Runtime)

      Runner.subscribe(runner)
      Sim.fail(drive, :write, {:error, :eio})

      # The runner held: the panel's e-stop waits in its mailbox and the host's restart
      # behind it, asked while the runner runs. The e-stop's round, taken first, trips on
      # the drive's write, and the trip refuses the restart, which reached the runner before
      # it, where the restart taken after the trip would have been served and cleared it.
      :sys.suspend(runner)
      setter = Task.async(fn -> Sim.set(panel, "panel.i.0", 1) end)
      change_waiting(runner)
      task = Task.async(fn -> restart_answer(runner, :cold) end)
      restart_waiting(runner)
      :sys.resume(runner)
      Task.await(setter)
      assert Task.await(task) == {:raised, @running}
      assert_receive {Runner, ^runner, {:trip, {:io, "drive", {:error, :eio}}}}, 5000
      assert %{status: :tripped, trip: {:io, "drive", {:error, :eio}}} = Runner.status(runner)
      refute_received {Runner, ^runner, {:restart, _}}

      # The trip stands until a restart asked after it.
      assert Runner.restart(runner, :cold) == :ok
      assert_receive {Runner, ^runner, {:restart, :cold}}
      Manual.advance(clock, 10)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert List.last(Sim.writes(drive)) == %{"drive.q.0" => 1}
    end

    test "a restart asked while a round is under way, the runner inside a device's write, " <>
           "is refused by the trip that round makes (decision 354)" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(String.replace(@drive_stopped, "drive.q", "held.q")),
          io: %{"panel" => {Sim, sim: panel}, "held" => {Held, test: self()}},
          clock: {Manual, clock},
          poll: 10,
          idle: 60_000,
          steps: Runtime
        )

      Runner.subscribe(runner)

      # The e-stop's round writes the held device, whose write waits on the test: the
      # host's restart reaches the runner while it waits there, then the write fails, and
      # the round's trip refuses the restart.
      setter = Task.async(fn -> Sim.set(panel, "panel.i.0", 1) end)
      assert_receive {Held, writer}, 5000
      task = Task.async(fn -> restart_answer(runner, :cold) end)
      restart_waiting(runner)
      send(writer, {Held, {:error, :eio}})
      Task.await(setter)
      assert Task.await(task) == {:raised, @running}
      assert_receive {Runner, ^runner, {:trip, {:io, "held", {:error, :eio}}}}, 5000
      assert %{status: :tripped} = Runner.status(runner)
      refute_received {Runner, ^runner, {:restart, _}}

      assert Runner.restart(runner, :cold) == :ok
      assert_receive {Runner, ^runner, {:restart, :cold}}
      assert %{status: :running, trip: nil} = Runner.status(runner)
      Runner.stop(runner)
    end

    test "its host mistakes, raised in the caller with the runner still alive" do
      %{runner: runner, clock: clock, panel: panel} = rig()

      raises("the runner is running: restart/2 starts a runner again once it has tripped", fn ->
        Runner.restart(runner, :cold)
      end)

      Sim.set(panel, "panel.i.1", 5)
      Manual.advance(clock, 10)

      for mode <- [:hot, nil, "cold"] do
        raises("a runner restarts :cold or :warm, got: #{inspect(mode)}", fn ->
          Runner.restart(runner, mode)
        end)
      end

      assert Runner.status(runner).status == :tripped

      raises("no runner is running under the name :nobody", fn ->
        Runner.restart(:nobody, :cold)
      end)
    end
  end

  # A restart's answer, or the message of the host's mistake it raised, from a task of its
  # own, so that a refusal does not take the test down with the task.
  defp restart_answer(runner, mode) do
    Runner.restart(runner, mode)
  rescue
    error in ArgumentError -> {:raised, error.message}
  end

  # The relay copying the panel's x to the panel's y and the drive's z, untimed, so that a
  # round is always owed, on a 10 ms poll and a 100 ms idle watchdog; its first rounds
  # written by 1, each device's deadline then 111.

  defp relayed_both do
    text =
      "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
        "var_global z bool at drive.q.0\n" <>
        "program r relay\n  r.in x\n  r.out y\nprogram s relay\n  s.in x\n  s.out z\n"

    rig = rig(configured(text), poll: 10, idle: 100, steps: Runtime)
    Sim.set(rig.panel, "panel.i.0", 1)
    Manual.advance(rig.clock, 1)
    rig
  end

  # Waits until a trip's zero waits in a held device's mailbox.
  defp zero_waiting(device), do: zero_waited(Process.info(device, :messages), device)

  defp zero_waited({:messages, messages}, device),
    do: zero_found(Enum.any?(messages, &match?({:"$gen_call", _, :zero}, &1)), device)

  defp zero_found(true, _device), do: :ok
  defp zero_found(false, device), do: zero_waiting(device)

  defp flush_traces(device) do
    receive do
      {:trace, ^device, _, _} -> flush_traces(device)
    after
      0 -> :ok
    end
  end

  # Waits until a message waits in the runner's mailbox.
  defp waiting(runner), do: waited(Process.info(runner, :message_queue_len), runner)

  defp waited({:message_queue_len, 0}, runner), do: waiting(runner)
  defp waited(_len, _runner), do: :ok

  # Waits until a device's change waits in the runner's mailbox.
  # Waits until a sim, suspended, holds a call from its device.
  defp called(sim), do: call_found(Process.info(sim, :messages), sim)

  defp call_found({:messages, [{:"$gen_call", _, _} | _]}, _sim), do: :ok
  defp call_found({:messages, _}, sim), do: called(sim)

  # Waits until a sim's reread waits in its hold (decision 462), 5 s at most.
  defp reread_held(_sim, 5000), do: flunk("no reread came to the sim's hold in 5 s")
  defp reread_held(sim, n), do: reread_found(Sim.holding?(sim), sim, n)

  defp reread_found(true, _sim, _n), do: :ok
  defp reread_found(false, sim, n), do: reread_held(Process.sleep(1) && sim, n + 1)

  # Waits until a sim has been read since it had been read `reads` times.
  defp read_since(sim, reads), do: read_found(Sim.reads(sim) > reads, sim, reads)

  defp read_found(true, _sim, _reads), do: :ok
  defp read_found(false, sim, reads), do: read_since(sim, reads)

  # Waits until a report's set is handled by its device, or its device passes a change on.
  defp reported_or_passed(task, runner),
    do: report_found(Task.yield(task, 1), Process.info(runner, :messages), task, runner)

  defp report_found({:ok, _}, _messages, _task, _runner), do: :ok

  defp report_found(nil, {:messages, messages}, task, runner),
    do:
      passed_found(
        Enum.any?(messages, &match?({:"$gen_call", _, {:changes, _, _, _}}, &1)),
        task,
        runner
      )

  defp passed_found(true, _task, _runner), do: :ok
  defp passed_found(false, task, runner), do: reported_or_passed(task, runner)

  # Waits, on the real clock, up to a second for the runner to trip.
  defp tripped(_runner, 1000), do: flunk("the runner did not trip")
  defp tripped(runner, n), do: trip_found(Runner.status(runner).trip, runner, n)

  defp trip_found(nil, runner, n), do: tripped(Process.sleep(1) && runner, n + 1)
  defp trip_found(_trip, _runner, _n), do: :ok

  defp changes_waiting(runner),
    do: changes_waited(Process.info(runner, :messages), runner)

  defp changes_waited({:messages, messages}, runner),
    do:
      changes_found(
        Enum.any?(messages, &match?({:"$gen_call", _, {:changes, _, _, _}}, &1)),
        runner
      )

  defp changes_found(true, _runner), do: :ok
  defp changes_found(false, runner), do: changes_waiting(runner)

  # Waits until n host's restarts wait in the runner's mailbox.
  defp restarts_waiting(runner, n),
    do: restarts_waited(Process.info(runner, :messages), runner, n)

  defp restarts_waited({:messages, messages}, runner, n),
    do:
      restarts_found(
        Enum.count(messages, &match?({:"$gen_call", _, {:restart, _}}, &1)) >= n,
        runner,
        n
      )

  defp restarts_found(true, _runner, _n), do: :ok
  defp restarts_found(false, runner, n), do: restarts_waiting(runner, n)

  # Waits until a host's restart waits in the runner's mailbox.
  # Waits until a device's change waits in the held runner's mailbox.
  defp change_waiting(runner),
    do: change_waited(Process.info(runner, :messages), runner)

  defp change_waited({:messages, messages}, runner),
    do:
      change_found(
        Enum.any?(messages, &match?({:"$gen_call", _, {:changes, _, _, _}}, &1)),
        runner
      )

  defp change_found(true, _runner), do: :ok
  defp change_found(false, runner), do: change_waiting(runner)

  defp restart_waiting(runner),
    do: restart_waited(Process.info(runner, :messages), runner)

  defp restart_waited({:messages, messages}, runner),
    do: restart_found(Enum.any?(messages, &match?({:"$gen_call", _, {:restart, _}}, &1)), runner)

  defp restart_found(true, _runner), do: :ok
  defp restart_found(false, runner), do: restart_waiting(runner)

  # Waits until the runner holds a request in its queue.
  defp wait_queued(runner), do: queued(:queue.is_empty(:sys.get_state(runner).queue), runner)

  defp queued(true, runner), do: wait_queued(runner)
  defp queued(false, _runner), do: :ok
end
