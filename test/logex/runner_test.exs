defmodule Logex.RunnerTest do
  @moduledoc """
  M4-3: the wall-clock runner, `Logex.Runner` (`docs/organisation.md` §4.11), every rule on
  the manual clock with simulated devices, so that a run repeats exactly from fresh
  processes: its start and every host mistake of §4.11 with its pinned message, raised in
  the caller with the runner still alive. PLAN.md M4-3's Done-when, from files on disk, is
  in `end_to_end_test.exs`.
  """
  use ExUnit.Case, async: true

  alias Logex.Configuration
  alias Logex.IO.Sim
  alias Logex.Runner
  alias Logex.Runner.Clock.Manual

  # A device whose every write takes `ms` on the manual clock, as a slow drive's does, and
  # which has nothing to read: so a round that writes it fills its milliseconds. With
  # `slow: n` only its first n writes take that time, the rest none, so that its writes
  # again each poll period (decision 130) leave the clock alone; with `fast: n` its first
  # n writes take none before them.
  defmodule SlowIO do
    @behaviour Logex.IO

    @impl true
    def init(_device, _points, opts), do: {:ok, Map.new(opts)}

    @impl true
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(_values, %{slow: 0} = state), do: {:ok, state}
    def write(_values, %{fast: n} = state) when n > 0, do: {:ok, %{state | fast: n - 1}}

    def write(_values, %{clock: clock, ms: ms} = state) do
      Manual.pass(clock, ms)
      {:ok, Map.update(state, :slow, :all, &fewer/1)}
    end

    defp fewer(:all), do: :all
    defp fewer(n), do: n - 1
  end

  # A stand-in for the core whose every step takes the milliseconds the test put beside
  # the runner in this module's table, on the manual clock, as a task's long run does.
  defmodule StepTakes do
    alias Logex.Runtime

    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)
    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    def cycle_step(runtime, step) do
      passed(:ets.lookup(Logex.RunnerTest, {self(), :step_ms}))
      Runtime.cycle_step(runtime, step)
    end

    defp passed([{_key, {clock, ms}}]), do: Manual.pass(clock, ms)
    defp passed([]), do: :ok
  end

  # A device that logs each write and its close to an agent, in the order they come: so
  # that the order between devices can be asserted. `fail: true` refuses to open.
  defmodule LogIO do
    @behaviour Logex.IO

    @impl true
    def init(device, _points, opts), do: opened(Keyword.get(opts, :fail, false), device, opts)

    defp opened(true, _device, _opts), do: {:error, :refused}
    defp opened(false, device, opts), do: {:ok, %{log: opts[:log], device: device}}

    @impl true
    def read(state), do: {:ok, %{}, state}

    @impl true
    def write(values, %{log: log} = state) do
      Agent.update(log, &[{:write, state.device, values} | &1])
      {:ok, state}
    end

    @impl true
    def close(%{log: log, device: device}), do: Agent.update(log, &[{:close, device} | &1])
  end

  # A clock whose every reading takes a millisecond, the manual clock's: so that the
  # runner's own work, a host's request among it, takes time, as on a real machine.
  defmodule TickClock do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms(clock) do
      Manual.pass(clock, 1)
      Manual.now_ms(clock)
    end

    @impl true
    def wake_at(clock, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel(clock, timer), do: Manual.cancel(clock, timer)
  end

  # A clock whose cancel/2 stops nothing, as a real clock's cannot stop a message already
  # sent: every wake the runner set comes, the ones it superseded among them.
  # A manual clock whose now_ms/1 and wall_ms/1 give, once the test puts one in this
  # module's table under the clock, what it says instead of their time: so that a clock's
  # answer that is no whole number of milliseconds can come at start or later.
  defmodule OddClock do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms(clock),
      do: odd(:ets.lookup(Logex.RunnerTest, {clock, :now_ms}), Manual.now_ms(clock))

    @impl true
    def wall_ms(clock),
      do: odd(:ets.lookup(Logex.RunnerTest, {clock, :wall_ms}), Manual.wall_ms(clock))

    @impl true
    def wake_at(clock, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel(clock, timer), do: Manual.cancel(clock, timer)

    defp odd([{_key, answer}], _time), do: answer
    defp odd([], time), do: time
  end

  # Decision 394 (RV-11): the manual clock, whose answer to the runner's own process alone
  # is the test's where it has set one, so that the runner reads a bad time before any
  # device does.
  defmodule RunnerOddClock do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms(clock), do: odd(Process.get(:"$initial_call"), clock)

    @impl true
    def wake_at(clock, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel(clock, timer), do: Manual.cancel(clock, timer)

    defp odd({Logex.Runner, :init, 1}, clock),
      do: answer(:ets.lookup(Logex.RunnerTest, {clock, :runner_now_ms}), clock)

    defp odd(_other, clock), do: Manual.now_ms(clock)

    defp answer([{_key, answer}], _clock), do: answer
    defp answer([], clock), do: counted(:ets.lookup(Logex.RunnerTest, {clock, :bad_reads}), clock)

    # Where the test has set `{answer, n}`, the runner's next n readings give the answer,
    # and the clock is mended after them.
    defp counted([{key, {answer, n}}], _clock) when n > 0 do
      :ets.insert(Logex.RunnerTest, {key, {answer, n - 1}})
      answer
    end

    defp counted(_none, clock), do: Manual.now_ms(clock)
  end

  # Decision 394 (RV-11's review): the manual clock, whose answer to a device's process
  # alone is the test's where it has set one, so that a device reads a bad time and the
  # runner a good one.
  defmodule DeviceOddClock do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms(clock), do: odd(Process.get(:"$initial_call"), clock)

    @impl true
    def wake_at(clock, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel(clock, timer), do: Manual.cancel(clock, timer)

    defp odd({Logex.Runner.Device, :init, 1}, clock),
      do: own(:ets.lookup(Logex.RunnerTest, {clock, :device_now_ms, self()}), clock)

    defp odd(_other, clock), do: Manual.now_ms(clock)

    # Decision 441 (RV-16): where the test has set one for this device's process alone,
    # that answer, the other devices reading the clock as it is.
    defp own([{_key, answer}], _clock), do: answer
    defp own([], clock), do: answer(:ets.lookup(Logex.RunnerTest, {clock, :device_now_ms}), clock)

    defp answer([{_key, answer}], _clock), do: answer
    defp answer([], clock), do: Manual.now_ms(clock)
  end

  # Decision 441 (RV-16): the core's steps, but where the test has set `{:wrong_after,
  # runner}`, `{clock, answer}`, the runner's next reading of `RunnerOddClock` after the
  # round's first step gives the answer, once: a clock gone wrong halfway through a round.
  defmodule WrongAfterStep do
    alias Logex.Runtime

    def cycle_steps(runtime, elapsed, inputs), do: Runtime.cycle_steps(runtime, elapsed, inputs)

    def cycle_step(runtime, step) do
      result = Runtime.cycle_step(runtime, step)
      wrong(:ets.take(Logex.RunnerTest, {:wrong_after, self()}))
      result
    end

    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    defp wrong([{_key, {clock, answer}}]),
      do: :ets.insert(Logex.RunnerTest, {{clock, :bad_reads}, {answer, 1}})

    defp wrong([]), do: :ok
  end

  # Decision 441 (RV-16's review): the manual clock, whose answer to the runner's next
  # reading made inside the function the test names, `{clock, :wrong_in}` => `{function,
  # answer}`, is the test's, once, read off the reading's stack: a clock gone wrong as a
  # round begins, at its look for a device not heard or at its start, before any step.
  defmodule WrongIn do
    @behaviour Logex.Runner.Clock

    # The functions of the runner a reading is made wrong in, each with its module.
    @frames %{
      silent: Logex.Runner.Trip,
      a_round: Logex.Runner.Rounds,
      wrote: Logex.Runner.Outputs,
      delivered: Logex.Runner.Rounds
    }

    @impl true
    def now_ms(clock), do: wrong(:ets.lookup(Logex.RunnerTest, {clock, :wrong_in}), clock)

    @impl true
    def wake_at(clock, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel(clock, timer), do: Manual.cancel(clock, timer)

    defp wrong([{key, {function, answer}}], clock), do: within(in?(function), key, answer, clock)

    # Decision 474 (RV-18): wrong at the reading after `skip` more readings inside the
    # function, each read before it answered right.
    defp wrong([{key, {function, answer, skip}}], clock),
      do: skipped(in?(function), skip, key, {function, answer}, clock)

    defp wrong([], clock), do: Manual.now_ms(clock)

    defp skipped(true, 0, key, {_function, answer}, clock), do: within(true, key, answer, clock)

    defp skipped(true, skip, key, {function, answer}, clock) do
      :ets.insert(Logex.RunnerTest, {key, {function, answer, skip - 1}})
      Manual.now_ms(clock)
    end

    defp skipped(false, _skip, _key, _wrong, clock), do: Manual.now_ms(clock)

    defp in?(function) do
      {:current_stacktrace, frames} = Process.info(self(), :current_stacktrace)
      module = Map.fetch!(@frames, function)
      Enum.any?(frames, &match?({^module, ^function, _arity, _at}, &1))
    end

    defp within(true, key, answer, _clock) do
      :ets.delete(Logex.RunnerTest, key)
      answer
    end

    defp within(false, _key, _answer, clock), do: Manual.now_ms(clock)
  end

  defmodule NoCancelClock do
    @behaviour Logex.Runner.Clock

    @impl true
    def now_ms(clock), do: Manual.now_ms(clock)

    @impl true
    def wake_at(clock, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel(_clock, _timer), do: :ok
  end

  # A name for GenServer's `{:via, module, name}`, whose registration, made in the new
  # runner's own process before its init/1 runs, sends the runner the messages it is given:
  # so that a host's call or stop is in the runner's mailbox before anything else is.
  defmodule Early do
    import Kernel, except: [send: 2]

    def register_name({key, messages}, pid) do
      Enum.each(messages, &Kernel.send(pid, &1))
      :global.register_name(key, pid)
    end

    def unregister_name({key, _messages}), do: :global.unregister_name(key)
    def whereis_name({key, _messages}), do: :global.whereis_name(key)
    def send({key, _messages}, message), do: :global.send(key, message)
  end

  setup_all do
    :ets.new(__MODULE__, [:named_table, :public, :set])
    :ok
  end

  # The growth tests' bounds, each a fifth above the highest of 32 runs (see "growth"):
  # the devices' since M4-4, whose writes are each timed against their deadline, and both
  # together's and the devices' again since the runner checks, as each round begins, that
  # every device has been heard (decision 114), over 48 runs.
  @both_bound 4.38
  @instances_bound 4.24
  @devices_bound 1.40

  # Decision 348's renewal's growth, a fifth above the highest ratio of 64 devices' rounds
  # to 16's in six runs, 3.669, where a refresh sent to every device at every write took
  # 9.19 (see "growth").
  @renewal_bound 4.40

  # One var_input copied to one var_output.
  @relay "var_input in bool\nvar_output out bool\nxic in ote out"

  defp program(source, name) do
    {:ok, program} = Logex.compile(source, name: name)
    program
  end

  # A relay on a 10 ms task, from the panel's one input to its one output.
  @relayed """
  task fast interval 10 priority 1

  var_global x bool at panel.i.0
  var_global y bool at panel.q.0

  program r relay with fast
    r.in  x
    r.out y
  """

  defp relayed do
    {:ok, config} =
      Configuration.compile("plant", @relayed, %{"relay" => program(@relay, "relay")})

    config
  end

  # A manual clock and a sim for the panel, and the options that run `config` on them.
  defp rig(config \\ relayed(), extra \\ []) do
    {:ok, clock} = Manual.start_link()
    {:ok, panel} = Sim.start_link(reports: true, clock: clock)

    {[
       configuration: config,
       io: %{"panel" => {Sim, sim: panel}},
       clock: {Manual, clock}
     ] ++ extra, %{clock: clock, panel: panel}}
  end

  defp raises(message, fun), do: assert_raise(ArgumentError, message, fun)

  # A stop's answer from a task of its own, or the host's mistake it raised, so that a stop
  # of a runner gone does not take the test down; an exit is let through, to fail it.
  defp stop_answer(runner, reason) do
    Runner.stop(runner, reason)
  rescue
    error in ArgumentError -> {:raised, error.message}
  end

  # The relay on the 10 ms task, and an event task on the panel's `e` counting its rises
  # into `hits`, the drive's one output: a trigger at a device that reports.
  @counted """
  task fast interval 10 priority 1
  task trip single e priority 0

  var_global x    bool at panel.i.0
  var_global e    bool at panel.i.1
  var_global y    bool at panel.q.0
  var_global hits dint at drive.q.0

  program r relay with fast
    r.in  x
    r.out y

  program c count with trip
    c.n hits
  """

  defp counted(text \\ @counted) do
    programs = %{
      "relay" => program(@relay, "relay"),
      "count" => program("var_output n dint\nadd n 1 n", "count"),
      "pair" =>
        program(
          "var_input in bool\nvar_output out bool\nvar_output also bool\n" <>
            "xic in ote out\nxic in ote also",
          "pair"
        )
    }

    {:ok, config} = Configuration.compile("plant", text, programs)
    config
  end

  # The panel that reports and the drive that does not, on one manual clock.
  defp plant_rig(config \\ counted(), extra \\ []) do
    {:ok, clock} = Manual.start_link()
    {:ok, panel} = Sim.start_link(reports: true, clock: clock)
    {:ok, drive} = Sim.start_link(clock: clock)

    {[
       configuration: config,
       io: %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}},
       clock: {Manual, clock}
     ] ++ extra, %{clock: clock, panel: panel, drive: drive}}
  end

  # The runner's device processes, by name, from its state: the refreshes they are sent
  # are internal, and these tests trace them.
  defp devices(runner),
    do: Map.new(:sys.get_state(runner).devices, fn {name, pid, _} -> {name, pid} end)

  # Every refresh a device was sent since it was traced, its deadline, in order: the
  # trace of a :sys call made last marks the end, so that none is missed, one that no
  # simulated device makes.
  defp refreshes(device) do
    :sys.get_status(device)
    collected(device, [])
  end

  # A device traced from now: what it was sent before, which it may not yet have taken
  # from its queue as the trace begins, is collected and passed over, so that only what
  # it is sent after is seen (since M4-4, which found a refresh from the runner's start
  # seen by a test that traced the device after it, under load).
  defp traced(device) do
    :erlang.trace(device, true, [:receive])
    refreshes(device)
    :ok
  end

  defp collected(device, deadlines) do
    receive do
      {:trace, ^device, :receive, {:"$gen_cast", {:refresh, deadline, _at}}} ->
        collected(device, [deadline | deadlines])

      {:trace, ^device, :receive, {:system, _from, :get_status}} ->
        Enum.reverse(deadlines)

      {:trace, ^device, :receive, _other} ->
        collected(device, deadlines)
    end
  end

  describe "start_link/1's host mistakes, each raised in the caller before anything starts" do
    test "options that are no keyword list" do
      for opts <- [:x, [1], %{configuration: nil}] do
        raises(
          "Logex.Runner.start_link/1 takes a keyword list of options, configuration:, io:, " <>
            "clock:, poll:, overhead:, idle:, write_limit:, open:, forces:, retain:, " <>
            "retain_period:, start: and name:, got: " <> inspect(opts),
          fn -> Runner.start_link(opts) end
        )
      end
    end

    test "an unknown option, the first named" do
      {opts, _rig} = rig()

      raises(
        "Logex.Runner takes configuration:, io:, clock:, poll:, overhead:, idle:, " <>
          "write_limit:, open:, forces:, retain:, retain_period:, start: and name:, got: " <>
          ":pole",
        fn -> Runner.start_link(opts ++ [pole: 10, period: 5]) end
      )
    end

    test "an option given more than once, the first repeated named" do
      {opts, _rig} = rig()

      raises("Logex.Runner takes each option once, got :name more than once", fn ->
        Runner.start_link(opts ++ [poll: 5, name: :a1, name: :a2, poll: 6])
      end)

      raises("Logex.Runner takes each option once, got :poll more than once", fn ->
        Runner.start_link(opts ++ [poll: 5, poll: 5, poll: 5])
      end)

      # An unknown key repeated is told as unknown.
      raises(
        "Logex.Runner takes configuration:, io:, clock:, poll:, overhead:, idle:, " <>
          "write_limit:, open:, forces:, retain:, retain_period:, start: and name:, got: " <>
          ":pole",
        fn -> Runner.start_link(opts ++ [pole: 1, pole: 2]) end
      )
    end

    test "a missing configuration: or io:" do
      {opts, _rig} = rig()

      raises(
        "Logex.Runner needs configuration:, the %Logex.Configuration{} it runs",
        fn -> Runner.start_link(Keyword.delete(opts, :configuration)) end
      )

      raises(
        "Logex.Runner needs io:, each device its points are at bound by name to its adapter, " <>
          "%{} for a configuration with no point",
        fn -> Runner.start_link(Keyword.delete(opts, :io)) end
      )
    end

    test "a configuration Logex.Runtime.start/1 refuses, in its words" do
      {opts, _rig} = rig()

      raises(
        "expected a %Logex.Configuration{} from Logex.Configuration.new!/1, got: :plant",
        fn -> Runner.start_link(Keyword.put(opts, :configuration, :plant)) end
      )

      broken = %{relayed() | tasks: [%Configuration.Task{name: "fast", priority: 1}]}
      message = Exception.message(catch_error(Logex.Runtime.start(broken)))
      raises(message, fn -> Runner.start_link(Keyword.put(opts, :configuration, broken)) end)
    end

    test "bindings Logex.IO.bind!/2 refuses, in its words" do
      {opts, %{panel: panel}} = rig()
      io = %{"panel" => {Sim, sim: panel}, "panle" => {Sim, sim: panel}}
      message = Exception.message(catch_error(Logex.IO.bind!(relayed(), io)))

      assert message =~ "the device `panle` is bound, but no point is at it"
      raises(message, fn -> Runner.start_link(Keyword.put(opts, :io, io)) end)

      raises(
        "no adapter is bound to the device `panel`, which `x` (panel.i.0) and `y` " <>
          "(panel.q.0) are at",
        fn -> Runner.start_link(Keyword.put(opts, :io, %{})) end
      )
    end

    test "a clock that is no {module, clock} implementing Logex.Runner.Clock" do
      {opts, _rig} = rig()

      for clock <- [Manual, {"Manual", nil}, nil] do
        raises(
          "the runner's clock: is {module, clock}, a module that implements " <>
            "Logex.Runner.Clock and the clock its callbacks take, got: #{inspect(clock)}",
          fn -> Runner.start_link(Keyword.put(opts, :clock, clock)) end
        )
      end

      raises("the runner's clock `NoSuchClock` is no module", fn ->
        Runner.start_link(Keyword.put(opts, :clock, {NoSuchClock, nil}))
      end)

      raises(
        "the runner's clock `Logex.IO.Sim` does not implement Logex.Runner.Clock: it has no " <>
          "now_ms/1, wake_at/4, cancel/2",
        fn -> Runner.start_link(Keyword.put(opts, :clock, {Sim, nil})) end
      )

      # The clock's own term, checked by the clock in its own words.
      raises(
        "expected a manual clock from Logex.Runner.Clock.Manual.start_link/1, got: :clock",
        fn -> Runner.start_link(Keyword.put(opts, :clock, {Manual, :clock})) end
      )
    end

    # c3-io-contract-9, c2-runner-persist-6 (RV-4): a clock's answers checked at start, a
    # time that is no whole number of milliseconds, and a wall clock's that no store's
    # header can hold, each the host's mistake, where one became a device that could not be
    # opened and the other a FunctionClauseError.
    test "a clock whose now_ms/1 or wall_ms/1 gives no time a runner can take" do
      {opts, _rig} = rig()

      dir =
        Path.join(
          System.tmp_dir!(),
          "logex-rv4-#{System.pid()}-#{System.unique_integer([:positive])}"
        )

      on_exit(fn -> File.rm_rf!(dir) end)

      for answer <- [1.5, nil, "10"] do
        {:ok, clock} = Manual.start_link()
        :ets.insert(__MODULE__, {{clock, :now_ms}, answer})

        raises(
          "the runner's clock `Logex.RunnerTest.OddClock` gave #{inspect(answer)} from " <>
            "now_ms/1: a clock's time is a whole number of milliseconds",
          fn -> Runner.start_link(Keyword.put(opts, :clock, {OddClock, clock})) end
        )
      end

      # Past 9999-12-31T23:59:59.999Z, before 0000-01-01T00:00:00Z (year -1, which a
      # DateTime holds and a header would spell -0001-12-31T23:59:59Z), and before year
      # -9999, which none holds.
      for answer <- [1.5, :now, 253_402_300_800_000, -62_167_219_200_001, -377_705_116_800_001] do
        {:ok, clock} = Manual.start_link()
        :ets.insert(__MODULE__, {{clock, :wall_ms}, answer})

        raises(
          "the runner's clock `Logex.RunnerTest.OddClock` gave #{inspect(answer)} from " <>
            "wall_ms/1: a store's header is written at the wall clock's time, a whole " <>
            "number of milliseconds since the Unix epoch from year 0 to year 9999",
          fn ->
            Runner.start_link(
              opts
              |> Keyword.put(:clock, {OddClock, clock})
              |> Keyword.put(:retain, Path.join(dir, "#{System.unique_integer([:positive])}"))
            )
          end
        )
      end
    end

    # The range's ends, and a time before 1970, a negative number of milliseconds, each a
    # wall time a store's header holds, spelled to the second.
    test "a wall clock's time from year 0 to year 9999 is taken, one before 1970 among it" do
      {opts, _rig} = rig()

      dir =
        Path.join(
          System.tmp_dir!(),
          "logex-rv4-#{System.pid()}-#{System.unique_integer([:positive])}"
        )

      File.mkdir_p!(dir)
      on_exit(fn -> File.rm_rf!(dir) end)

      for {answer, header} <- [
            {-62_167_219_200_000, "0000-01-01T00:00:00Z"},
            {-1, "1969-12-31T23:59:59Z"},
            {0, "1970-01-01T00:00:00Z"},
            {253_402_300_799_999, "9999-12-31T23:59:59Z"}
          ] do
        {:ok, clock} = Manual.start_link()
        :ets.insert(__MODULE__, {{clock, :wall_ms}, answer})
        store = Path.join(dir, "#{System.unique_integer([:positive])}")

        {:ok, runner} =
          Runner.start_link(
            opts
            |> Keyword.put(:clock, {OddClock, clock})
            |> Keyword.put(:retain, store)
          )

        assert File.read!(store) =~ "\nconfiguration plant written #{header}\n"
        assert Runner.stop(runner) == :ok
      end
    end

    # And later: a time that is no whole number of milliseconds is a clock that fails,
    # never a crash. Decision 394 (RV-11), the leave for a clock gone wrong a shutdown: a
    # device that reads it goes down, and the runner trips naming the clock, `{:clock,
    # {:now_ms, answer}}`, where the trip named the device gone down and the runner, reading
    # it as it served the next request, stopped as a shutdown; the runner answers on,
    # tripped, a restart refused while the clock answers so and taken once it is mended.
    @tag :capture_log
    test "a clock whose now_ms/1 gives no time later trips the runner, naming the clock " <>
           "(decision 394)" do
      {opts, _rig} = rig()
      {:ok, clock} = Manual.start_link()
      Process.flag(:trap_exit, true)
      {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {OddClock, clock}))
      :ok = Runner.subscribe(runner)
      :ets.insert(__MODULE__, {{clock, :now_ms}, 2.5})

      # The panel's poll at 10 comes before the runner's round, and the panel goes down.
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, 2.5}}}}, 5000

      # The runner answers on, tripped, and a restart while the clock answers so is refused.
      assert %{status: :tripped, trip: {:clock, {:now_ms, 2.5}}} = Runner.status(runner)
      assert Runner.restart(runner, :cold) == {:error, {:clock, {:now_ms, 2.5}}}
      assert %{status: :tripped} = Runner.status(runner)
      refute_received {:EXIT, ^runner, _reason}

      # Mended, a restart brings the line back, the panel opened again.
      :ets.delete(__MODULE__, {clock, :now_ms})
      assert Runner.restart(runner, :cold) == :ok
      assert %{status: :running, trip: nil} = Runner.status(runner)
      Manual.advance(clock, 10)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.stop(runner) == :ok
    end

    # The runner's own read, before any device's: the trip names the clock, every output 0;
    # and an answer out of the range a time is held in, a signed 64-bit integer, the same
    # (decision 394, the range as built). Since decision 441 a round that reads it so is
    # abandoned there, its outputs never written (below).
    test "the runner's own read of a clock gone wrong trips it, every output 0, until the " <>
           "clock is mended (decision 394)" do
      for answer <- [:late, 9_223_372_036_854_775_808, "10"] do
        {opts, %{panel: panel}} = rig()
        {:ok, clock} = Manual.start_link()
        {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {RunnerOddClock, clock}))
        :ok = Runner.subscribe(runner)
        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10)
        assert Sim.outputs(panel) == %{"panel.q.0" => 1}

        :ets.insert(__MODULE__, {{clock, :runner_now_ms}, answer})
        Manual.advance(clock, 10)
        assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, ^answer}}}}, 5000
        assert %{status: :tripped, trip: {:clock, {:now_ms, ^answer}}} = Runner.status(runner)
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}
        assert Runner.restart(runner, :warm) == {:error, {:clock, {:now_ms, answer}}}

        :ets.delete(__MODULE__, {clock, :runner_now_ms})
        assert Runner.restart(runner, :warm) == :ok
        Manual.advance(clock, 10)
        assert %{status: :running, trip: nil} = Runner.status(runner)
        assert Sim.outputs(panel) == %{"panel.q.0" => 1}
        assert Runner.stop(runner) == :ok
      end
    end

    # Decision 394 (RV-11): the clock's notices sent while the runner stood tripped, here a
    # status/1's two readings of it, wait in the mailbox behind a restart, which finds the
    # clock mended: the restart takes them as nothing, and the line comes back and stays.
    test "a restart that finds the clock mended takes its notices from while it stood " <>
           "tripped as nothing (decision 394)" do
      {opts, %{panel: panel}} = rig()
      {:ok, clock} = Manual.start_link()
      {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {RunnerOddClock, clock}))
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      :ets.insert(__MODULE__, {{clock, :runner_now_ms}, :late})
      Manual.advance(clock, 10)
      assert %{status: :tripped, trip: {:clock, {:now_ms, :late}}} = Runner.status(runner)

      :ets.delete(__MODULE__, {clock, :runner_now_ms})
      :ets.insert(__MODULE__, {{clock, :bad_reads}, {:late, 2}})
      :sys.suspend(runner)
      status = :gen_server.send_request(runner, :status)
      restart = :gen_server.send_request(runner, {:restart, :warm})
      :sys.resume(runner)
      assert {:reply, %{status: :tripped}} = :gen_server.wait_response(status, 5000)
      assert :gen_server.wait_response(restart, 5000) == {:reply, :ok}
      assert [{_key, {:late, 0}}] = :ets.lookup(__MODULE__, {clock, :bad_reads})

      Manual.advance(clock, 10)
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      assert Runner.stop(runner) == :ok
    end

    # RV-11's review: a device's own read of a time out of the range a time is held in,
    # the runner's reads good, takes the device down naming the clock, every output 0,
    # and the runner trips so, as for an answer that is no integer (decision 394, the
    # range as built, decision 441).
    test "a device's own read of a time out of the range a time is held in trips the " <>
           "runner, naming the clock (decision 394)" do
      for answer <- [9_223_372_036_854_775_808, -9_223_372_036_854_775_809] do
        {opts, %{clock: clock, panel: panel}} = rig()
        {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {DeviceOddClock, clock}))
        :ok = Runner.subscribe(runner)
        Sim.set(panel, "panel.i.0", 1)
        Manual.advance(clock, 10)
        assert Sim.outputs(panel) == %{"panel.q.0" => 1}

        :ets.insert(__MODULE__, {{clock, :device_now_ms}, answer})
        Manual.advance(clock, 10)
        assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, ^answer}}}}, 5000
        assert %{status: :tripped, trip: {:clock, {:now_ms, ^answer}}} = Runner.status(runner)
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}

        :ets.delete(__MODULE__, {clock, :device_now_ms})
        assert Runner.restart(runner, :warm) == :ok
        Manual.advance(clock, 10)
        assert %{status: :running, trip: nil} = Runner.status(runner)
        assert Sim.outputs(panel) == %{"panel.q.0" => 1}
        assert Runner.stop(runner) == :ok
      end
    end

    # RV-11's review: a device gone down by its own read of a bad clock that a round's
    # write finds gone, before the runner has taken its exit, trips the runner naming the
    # clock, as its exit does, where the write named the device gone down. The runner held
    # while the device reads the clock at its poll and goes down, a round's wake ahead of
    # the device's exit in its mailbox, the round's output changed.
    test "a device gone down by its own read of a bad clock, found so by a round's write, " <>
           "trips the runner naming the clock (decision 394)" do
      {opts, %{clock: clock, panel: panel}} = rig()
      {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {DeviceOddClock, clock}))
      :ok = Runner.subscribe(runner)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 10)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      Sim.set(panel, "panel.i.0", 0)

      %{"panel" => device} = devices(runner)
      ref = Process.monitor(device)
      :sys.suspend(runner)
      {_timer, token, _at} = :sys.get_state(runner).wake
      send(runner, {Runner, :wake, token})
      :ets.insert(__MODULE__, {{clock, :device_now_ms}, :late})
      Manual.advance(clock, 10)

      assert_receive {:DOWN, ^ref, :process, ^device, {:shutdown, {:clock, {:now_ms, :late}}}},
                     5000

      :sys.resume(runner)

      assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, :late}}}}, 5000
      assert %{status: :tripped, trip: {:clock, {:now_ms, :late}}} = Runner.status(runner)
      :ets.delete(__MODULE__, {clock, :device_now_ms})
      assert Runner.restart(runner, :warm) == :ok
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert Runner.stop(runner) == :ok
    end

    # Decision 441 (RV-16), where a round ran on with no time passed: a reading of the
    # runner's clock gone wrong halfway through a round, after its step, stops the round
    # there, its outputs never written, so that the trip's 0 is the first write the
    # panel is given after it, where the round ran on and wrote its 1 before the trip
    # zeroed it; mended, a restart brings the line back.
    test "a round whose clock reading goes wrong halfway through stops there, its outputs " <>
           "never written (decision 441)" do
      {opts, %{panel: panel}} = rig()
      {:ok, clock} = Manual.start_link()

      opts =
        opts
        |> Keyword.put(:clock, {RunnerOddClock, clock})
        |> Keyword.put(:steps, WrongAfterStep)

      {:ok, runner} = Runner.start_link(opts)
      :ok = Runner.subscribe(runner, [:trip, :round])
      Manual.advance(clock, 10)
      assert_receive {Runner, ^runner, {:round, 10, _outputs}}, 5000
      Sim.set(panel, "panel.i.0", 1)
      :ets.insert(__MODULE__, {{:wrong_after, runner}, {clock, :late}})
      Manual.advance(clock, 10)

      assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, :late}}}}, 5000
      refute_received {Runner, ^runner, {:round, _now, _outputs}}
      assert %{status: :tripped, trip: {:clock, {:now_ms, :late}}} = Runner.status(runner)
      refute %{"panel.q.0" => 1} in Sim.writes(panel)
      assert Sim.outputs(panel) == %{"panel.q.0" => 0}

      assert Runner.restart(runner, :warm) == :ok
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      assert Runner.stop(runner) == :ok
    end

    # Decision 441 (RV-16's review): a clock that reads wrong as the round begins, at its
    # look for a device not heard or at the start's reading that gives the timers their
    # `now`, before any step has run, stops the round as one halfway through does, nothing
    # run and nothing written, the trip naming the clock.
    test "a round whose clock reads wrong as it begins stops there, its outputs never " <>
           "written (decision 441)" do
      for function <- [:silent, :a_round] do
        {opts, %{panel: panel}} = rig()
        {:ok, clock} = Manual.start_link()
        {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {WrongIn, clock}))
        :ok = Runner.subscribe(runner, [:trip, :round])
        Manual.advance(clock, 10)
        assert_receive {Runner, ^runner, {:round, 10, _outputs}}, 5000
        Sim.set(panel, "panel.i.0", 1)
        :ets.insert(__MODULE__, {{clock, :wrong_in}, {function, :late}})
        Manual.advance(clock, 10)

        assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, :late}}}}, 5000
        assert :ets.lookup(__MODULE__, {clock, :wrong_in}) == []
        refute_received {Runner, ^runner, {:round, _now, _outputs}}
        refute %{"panel.q.0" => 1} in Sim.writes(panel)
        assert Sim.outputs(panel) == %{"panel.q.0" => 0}

        assert Runner.restart(runner, :warm) == :ok
        assert Sim.outputs(panel) == %{"panel.q.0" => 1}
        assert Runner.stop(runner) == :ok
      end
    end

    # Decision 474 (RV-18): a round cut once its writes have begun publishes its own event
    # with the outputs of every device its writes reached, so that a log that follows the
    # rounds matches the plant, where it published none though the devices took them: the
    # drive, first in name order, written its 1 and the clock found wrong after its write,
    # before the panel's, at the round's end, or the panel's write failing.
    test "a round cut at or after its writes publishes the outputs the devices took " <>
           "(decision 474)" do
      config =
        counted(
          "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
            "var_global y bool at panel.q.0\nvar_global z bool at drive.q.0\n" <>
            "program r pair with fast\n  r.in x\n  r.out y\n  r.also z\n"
        )

      # No poll within the test, so that a write told to fail is the round's.
      cut = fn wrong ->
        {opts, rig} = plant_rig(config, poll: 1_000_000)
        {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {WrongIn, rig.clock}))
        :ok = Runner.subscribe(runner, [:trip, :round])
        Manual.advance(rig.clock, 10)
        assert_receive {Runner, ^runner, {:round, 10, %{"y" => 0, "z" => 0}}}, 5000
        Sim.set(rig.panel, "panel.i.0", 1)
        wrong.(rig)
        Manual.advance(rig.clock, 10)
        assert_receive {Runner, ^runner, {:trip, reason}}, 5000
        rounds = for {Runner, ^runner, {:round, now, outputs}} <- flushed(), do: {now, outputs}

        assert Sim.outputs(rig.panel) == %{"panel.q.0" => 0} and
                 Sim.outputs(rig.drive) == %{"drive.q.0" => 0}

        {reason, rounds, %{"drive.q.0" => 1} in Sim.writes(rig.drive),
         %{"panel.q.0" => 1} in Sim.writes(rig.panel)}
      end

      at = fn function, skip ->
        fn %{clock: clock} ->
          :ets.insert(__MODULE__, {{clock, :wrong_in}, {function, :late, skip}})
        end
      end

      # After the drive's write, the drive's 1 published, the panel never written it.
      assert cut.(at.(:wrote, 1)) ==
               {{:clock, {:now_ms, :late}}, [{20, %{"z" => 1}}], true, false}

      # Before the panel's write, the same.
      assert cut.(at.(:wrote, 2)) ==
               {{:clock, {:now_ms, :late}}, [{20, %{"z" => 1}}], true, false}

      # At the round's end, every device written: the round whole.
      assert cut.(at.(:delivered, 0)) ==
               {{:clock, {:now_ms, :late}}, [{20, %{"y" => 1, "z" => 1}}], true, true}

      # The panel's write failing: the drive's 1 published, then the trip.
      assert cut.(fn %{panel: panel} -> Sim.fail(panel, :write, {:error, :eio}) end) ==
               {{:io, "panel", {:error, :eio}}, [{20, %{"z" => 1}}], true, false}

      # Before any write, at the drive's own, none published, as before.
      assert cut.(at.(:wrote, 0)) == {{:clock, {:now_ms, :late}}, [], false, false}
    end

    # Decision 441 (RV-16's review): a round that trips, its task's step past its watchdog,
    # leaves no round open behind it, so that a clock that reads wrong afterwards, out of
    # any round, is decision 394's, the request in hand answered and the runner alive, the
    # first trip kept, where the reading was thrown out of the round's reach and took the
    # runner down.
    test "a round that trips leaves none open: a clock that reads wrong after it is " <>
           "decision 394's, the runner answering on (decision 441)" do
      {opts, %{panel: panel}} = rig()
      {:ok, clock} = Manual.start_link()

      opts =
        opts
        |> Keyword.put(:clock, {RunnerOddClock, clock})
        |> Keyword.put(:steps, StepTakes)

      {:ok, runner} = Runner.start_link(opts)
      Sim.set(panel, "panel.i.0", 1)
      :ets.insert(__MODULE__, {{runner, :step_ms}, {clock, 600}})
      Manual.advance(clock, 10)

      assert %{status: :tripped, trip: {:watchdog, {:task, "fast", 600, 500}}} =
               Runner.status(runner)

      :ets.insert(__MODULE__, {{clock, :runner_now_ms}, :late})

      assert %{status: :tripped, trip: {:watchdog, {:task, "fast", 600, 500}}} =
               Runner.status(runner)

      assert Runner.restart(runner, :warm) == {:error, {:clock, {:now_ms, :late}}}
      assert %{status: :tripped, trip: {:watchdog, _}} = Runner.status(runner)

      :ets.delete(__MODULE__, {clock, :runner_now_ms})
      :ets.delete(__MODULE__, {runner, :step_ms})
      assert Runner.restart(runner, :warm) == :ok
      assert Runner.stop(runner) == :ok
    end

    # Decision 441 (RV-16): a device gone down by its own read of a bad clock, its exit
    # waiting in the runner's mailbox behind a round's wake, stops the round as it comes to
    # its writes: the drive, written before the panel in device-name order, is never given
    # the round's 1, where the round wrote it and then found the panel gone; the trip names
    # the clock, and its 0 is the drive's next write.
    test "a round that finds a device gone down by its own bad clock writes no device " <>
           "(decision 441)" do
      text =
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global y bool at drive.q.0\nprogram r relay with fast\n  r.in x\n  r.out y\n"

      {:ok, config} = Configuration.compile("plant", text, %{"relay" => program(@relay, "relay")})
      {opts, %{clock: clock, panel: panel, drive: drive}} = plant_rig(config)
      {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {DeviceOddClock, clock}))
      :ok = Runner.subscribe(runner)
      Manual.advance(clock, 10)
      Sim.set(panel, "panel.i.0", 1)

      %{"panel" => device} = devices(runner)
      ref = Process.monitor(device)
      :sys.suspend(runner)
      {_timer, token, _at} = :sys.get_state(runner).wake
      send(runner, {Runner, :wake, token})
      :ets.insert(__MODULE__, {{clock, :device_now_ms, device}, :late})
      Manual.advance(clock, 10)

      assert_receive {:DOWN, ^ref, :process, ^device, {:shutdown, {:clock, {:now_ms, :late}}}},
                     5000

      :sys.resume(runner)
      assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, :late}}}}, 5000
      refute %{"drive.q.0" => 1} in Sim.writes(drive)
      assert Sim.outputs(drive) == %{"drive.q.0" => 0}
      assert Runner.stop(runner) == :ok
    end

    # Decision 441 (RV-16's review): a clock's exit from a process that is no device of the
    # runner's now, as a device replaced at a restart leaves one, waiting ahead of a device's
    # own is passed over, and the device's behind it still stops the round before its
    # writes: the drive never given the round's 1.
    test "a round that finds a stale clock exit ahead of a device's own still writes no " <>
           "device (decision 441)" do
      text =
        "task fast interval 10 priority 1\nvar_global x bool at panel.i.0\n" <>
          "var_global y bool at drive.q.0\nprogram r relay with fast\n  r.in x\n  r.out y\n"

      {:ok, config} = Configuration.compile("plant", text, %{"relay" => program(@relay, "relay")})
      {opts, %{clock: clock, panel: panel, drive: drive}} = plant_rig(config)
      {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {DeviceOddClock, clock}))
      :ok = Runner.subscribe(runner)
      Manual.advance(clock, 10)
      Sim.set(panel, "panel.i.0", 1)

      %{"panel" => device} = devices(runner)
      ref = Process.monitor(device)
      stale = spawn(fn -> :ok end)
      :sys.suspend(runner)
      {_timer, token, _at} = :sys.get_state(runner).wake
      send(runner, {Runner, :wake, token})
      send(runner, {:EXIT, stale, {:shutdown, {:clock, {:now_ms, :late}}}})
      :ets.insert(__MODULE__, {{clock, :device_now_ms, device}, :late})
      Manual.advance(clock, 10)

      assert_receive {:DOWN, ^ref, :process, ^device, {:shutdown, {:clock, {:now_ms, :late}}}},
                     5000

      :sys.resume(runner)
      assert_receive {Runner, ^runner, {:trip, {:clock, {:now_ms, :late}}}}, 5000
      refute %{"drive.q.0" => 1} in Sim.writes(drive)
      assert Sim.outputs(drive) == %{"drive.q.0" => 0}
      assert Runner.stop(runner) == :ok
    end

    # At start the range is the host's mistake, as an answer that is no integer is.
    test "a clock whose time at start is out of the range a time is held in is the host's " <>
           "mistake (decision 394)" do
      {opts, _rig} = rig()
      {:ok, clock} = Manual.start_link()

      for answer <- [9_223_372_036_854_775_808, -9_223_372_036_854_775_809] do
        :ets.insert(__MODULE__, {{clock, :now_ms}, answer})

        raises(
          "the runner's clock `Logex.RunnerTest.OddClock` gave #{answer} from now_ms/1: a " <>
            "clock's time is a whole number of milliseconds from -9223372036854775808 to " <>
            "9223372036854775807",
          fn -> Runner.start_link(Keyword.put(opts, :clock, {OddClock, clock})) end
        )
      end
    end

    # Decision 400 (RV-11): the write limit, `write_limit:`, an option of its own, apart
    # from the heartbeat, a whole number of milliseconds in an interval's range, as the
    # idle watchdog is, 5000 unless set.
    test "a write limit out of its range (decision 400)" do
      {opts, _rig} = rig()

      for value <- [0, -1, 2_147_483_648, 1.5, "5000", nil, :infinity] do
        raises(
          "the runner's write_limit: is a whole number of milliseconds, 1 to 2147483647, " <>
            "got: " <> inspect(value),
          fn -> Runner.start_link(Keyword.put(opts, :write_limit, value)) end
        )
      end

      for value <- [1, 2_147_483_647] do
        {opts, _rig} = rig()
        assert {:ok, runner} = Runner.start_link(Keyword.put(opts, :write_limit, value))
        assert %{status: :running} = Runner.status(runner)
      end
    end

    # Decision 398 (RV-11): a device's opening limited by `open:`, a limit of its own, a
    # whole number of milliseconds in an interval's range for every device, or a map of
    # device names to one, each name a device io: binds, 5000 unless set (decision 438).
    test "an opening limit out of its range, or naming no device bound (decision 398)" do
      {opts, _rig} = plant_rig()

      for value <-
            [0, -1, 2_147_483_648, 1.5, "5000", nil, :infinity, [{"drive", 100}]] ++
              [%{"drive" => 0}, %{"drive" => 1.5}, %{drive: 100}, %{"drive" => nil}] do
        raises(
          "the runner's open: is how long a device's opening may take, a whole number of " <>
            "milliseconds from 1 to 2147483647, or a map of device names to one, got: " <>
            inspect(value),
          fn -> Runner.start_link(Keyword.put(opts, :open, value)) end
        )
      end

      raises(
        "the runner's open: names the device `drvie`, which io: binds no adapter to — did " <>
          "you mean `drive`?",
        fn -> Runner.start_link(Keyword.put(opts, :open, %{"drive" => 100, "drvie" => 100})) end
      )

      raises(
        "the runner's open: names the device `belt`, which io: binds no adapter to",
        fn -> Runner.start_link(Keyword.put(opts, :open, %{"belt" => 100})) end
      )

      for value <- [2_147_483_647, %{}, %{"drive" => 2_147_483_647, "panel" => 3000}] do
        {opts, _rig} = plant_rig()
        assert {:ok, runner} = Runner.start_link(Keyword.put(opts, :open, value))
        assert %{status: :running} = Runner.status(runner)
      end

      # The least is a limit taken, never the host's mistake, though an opening meets 1 ms
      # only now and then: CI's first run of this test, which asserted the start, met a
      # drive's opening past it. Since RV-21's review, which RV-20's record handed it, a
      # limit of 1 for every device is the panel's too, so a start may meet the panel's
      # opening past it, the drive's met in time, where only the drive's was taken.
      for {value, limited} <- [{1, ["drive", "panel"]}, {%{"drive" => 1}, ["drive"]}] do
        {opts, _rig} = plant_rig()
        started = Runner.start_link(Keyword.put(opts, :open, value))
        assert match?({:ok, _runner}, started) or timed_out(started) in limited
      end
    end

    defp timed_out({:error, {:io_init, device, :timeout}}), do: device
    defp timed_out(_other), do: nil

    test "a poll period, a share or an idle watchdog out of its range" do
      {opts, _rig} = rig()

      for key <- [:poll, :idle], value <- [0, -1, 2_147_483_648, 1.5, "10", nil] do
        raises(
          "the runner's #{key}: is a whole number of milliseconds, 1 to 2147483647, got: " <>
            inspect(value),
          fn -> Runner.start_link(Keyword.put(opts, key, value)) end
        )
      end

      for value <- [9, 91, 0, 100, 20.0, "20", nil] do
        raises(
          "the runner's overhead: is the share of the time kept for its own work, a whole " <>
            "number of percent from 10 to 90, got: #{inspect(value)}",
          fn -> Runner.start_link(Keyword.put(opts, :overhead, value)) end
        )
      end

      # Each end of each range is taken.
      for {key, value} <-
            [poll: 1, poll: 2_147_483_647, idle: 1, idle: 2_147_483_647] ++
              [overhead: 10, overhead: 90] do
        {opts, _rig} = rig()
        assert {:ok, _runner} = Runner.start_link(Keyword.put(opts, key, value))
      end
    end

    # The checks come in order: the list, each key, the two it needs, the configuration,
    # the clock, the poll period, the share, the idle watchdog, since decision 400 the
    # write limit, then the bindings, and since decision 398 each device's opening limit,
    # which names the devices bound.
    test "in their order, the first mistake raised" do
      {opts, _rig} = rig()

      bad = [
        configuration: :plant,
        io: :io,
        clock: :c,
        poll: 0,
        overhead: 0,
        idle: 0,
        write_limit: 0,
        open: 0
      ]

      orders = [
        {[:configuration], "expected a %Logex.Configuration{}"},
        {[:clock], "the runner's clock: is"},
        {[:poll], "the runner's poll:"},
        {[:overhead], "the runner's overhead:"},
        {[:idle], "the runner's idle:"},
        {[:write_limit], "the runner's write_limit:"},
        {[:io], "io binds each device"},
        {[:open], "the runner's open:"}
      ]

      orders
      |> Enum.with_index()
      |> Enum.each(fn {{_keys, start}, index} ->
        # Every mistake from this one on, the earlier ones put right.
        wrong = orders |> Enum.drop(index) |> Enum.flat_map(&elem(&1, 0))
        opts = Enum.reduce(wrong, opts, &Keyword.put(&2, &1, bad[&1]))
        error = catch_error(Runner.start_link(opts))
        assert String.starts_with?(Exception.message(error), start), Exception.message(error)
      end)
    end

    test "a bad name, in GenServer's words, and a name taken" do
      {opts, _rig} = rig()
      assert_raise ArgumentError, fn -> Runner.start_link(opts ++ [name: "runner"]) end

      name = :"runner_#{System.unique_integer([:positive])}"
      assert {:ok, runner} = Runner.start_link(opts ++ [name: name])
      {opts, _rig} = rig()
      assert {:error, {:already_started, ^runner}} = Runner.start_link(opts ++ [name: name])

      # c4-api-fuzz-9: a via name whose module is no registry, one not loaded and one
      # without a registry's functions, is told in the runner's words, where the first
      # escaped as an UndefinedFunctionError; a registry's is taken.
      for module <- [:no_such_registry, Enum] do
        raises(
          "the runner's name: {:via, #{inspect(module)}, :plant} names #{inspect(module)}, " <>
            "which is no registry: a via name's module exports register_name/2, " <>
            "unregister_name/1, whereis_name/1 and send/2",
          fn -> Runner.start_link(opts ++ [name: {:via, module, :plant}]) end
        )
      end

      registry = :"registry_#{System.unique_integer([:positive])}"
      start_supervised!({Registry, keys: :unique, name: registry})
      name = {:via, Registry, {registry, :plant}}
      assert {:ok, runner} = Runner.start_link(opts ++ [name: name])
      assert %{status: :running} = Runner.status(name)
      assert Runner.stop(name) == :ok
      refute Process.alive?(runner)
    end
  end

  test "its child spec starts it once: restart: :temporary (decision 115)" do
    {opts, _rig} = rig()

    assert %{id: Runner, start: {Runner, :start_link, [^opts]}, restart: :temporary} =
             Runner.child_spec(opts)
  end

  describe "a call's host mistakes, raised in the caller with the runner still alive" do
    setup do
      {opts, rig} = rig()
      {:ok, runner} = Runner.start_link(opts)
      Map.put(rig, :runner, runner)
    end

    test "get/2 of a path that names nothing gives its reason, get!/2 raises it", %{
      runner: runner
    } do
      # The resource's own reason, word for word, from a resource that knows nothing of
      # the runner.
      {:error, reason} = Logex.Runtime.get(Logex.Runtime.start(relayed()), "q")
      assert reason == "`q` is neither a global nor a program instance"
      assert Runner.get(runner, "q") == {:error, reason}
      raises(reason, fn -> Runner.get!(runner, "q") end)
      assert Process.alive?(runner)
      assert Runner.get(runner, "y") == {:ok, 0}
      assert Runner.get!(runner, "r.in") == 0
    end

    test "a path that is not a string, raised by both", %{runner: runner} do
      for get <- [&Runner.get/2, &Runner.get!/2] do
        raises(
          ":y is not an access path: a global, or a program instance, its tag and the " <>
            "members below it, joined by `.`, as in \"m1.t1.acc\"",
          fn -> get.(runner, :y) end
        )
      end

      assert Process.alive?(runner)
      assert Runner.get!(runner, "x") == 0
    end

    test "a runner that is none: no pid, another process, a process down, a name unused",
         %{runner: runner, clock: clock} do
      raises("expected a runner from Logex.Runner.start_link/1, got: 42", fn ->
        Runner.get(42, "y")
      end)

      raises(
        "expected a runner from Logex.Runner.start_link/1, got: #{inspect(clock)}, another " <>
          "process",
        fn -> Runner.get(clock, "y") end
      )

      down = spawn(fn -> :ok end)
      ref = Process.monitor(down)
      assert_receive {:DOWN, ^ref, :process, ^down, _}

      raises("the runner #{inspect(down)} is not running", fn -> Runner.get(down, "y") end)

      raises("no runner is running under the name :nobody_here", fn ->
        Runner.get(:nobody_here, "y")
      end)

      assert Process.alive?(runner)
    end
  end

  # The runner's mailbox, polled until it holds a message `held?` takes.
  defp holding(pid, held?) do
    {:messages, messages} = Process.info(pid, :messages)
    holding(Enum.any?(messages, held?), pid, held?)
  end

  defp holding(true, _pid, _held?), do: :ok

  defp holding(false, pid, held?) do
    Process.sleep(1)
    holding(pid, held?)
  end

  # The runner's queue of host requests, polled until it holds `n`.
  defp queued(runner, n), do: queued(:queue.len(:sys.get_state(runner).queue) == n, runner, n)

  defp queued(true, _runner, _n), do: :ok

  defp queued(false, runner, n) do
    Process.sleep(1)
    queued(runner, n)
  end

  defp call?({:"$gen_call", _from, _request}), do: true
  defp call?(_other), do: false

  # What a call raised, or what it gave.
  defp outcome(fun) do
    {:gave, fun.()}
  rescue
    error in ArgumentError -> {:raised, Exception.message(error)}
  catch
    kind, reason -> {kind, reason}
  end

  describe "what comes first, last, or from no host" do
    test "a call by its name that comes before its devices are open waits for them and " <>
           "its first round" do
      {opts, %{panel: panel}} = rig()
      Sim.set(panel, [0], 1)
      ref = make_ref()
      key = {__MODULE__, ref}
      name = {:via, Early, {key, [{:"$gen_call", {self(), ref}, :status}]}}

      assert {:ok, runner} = Runner.start_link(opts ++ [name: name])
      assert_receive {^ref, %{status: :running, rounds: 1}}
      assert Runner.get!(name, "y") == 1
      assert Process.alive?(runner)
    end

    # start_link/1 gives the runner, which stops once its first round has run, every
    # output 0 once and every device closed.
    test "a stop by its name that comes before its devices are open" do
      {opts, %{panel: panel}} = rig()
      Sim.set(panel, [0], 1)
      ref = make_ref()
      stop = {:system, {self(), ref}, {:terminate, :normal}}
      name = {:via, Early, {{__MODULE__, ref}, [stop]}}

      assert {:ok, runner} = Runner.start_link(opts ++ [name: name])
      assert_receive {^ref, :ok}

      # Gone normally, or already gone when the monitor was set.
      monitor = Process.monitor(runner)

      assert_receive {:DOWN, ^monitor, :process, ^runner, reason}
                     when reason in [:normal, :noproc]

      assert Sim.writes(panel) == [%{"panel.q.0" => 1}, %{"panel.q.0" => 0}]
      assert Sim.closed?(panel)
    end

    test "a request still waiting at a stop raises in its caller that the runner is not " <>
           "running, whatever the stop's reason" do
      config =
        configured("var_global x bool at panel.i.0\nprogram b count\n", %{
          "count" => "var_output n dint\nadd n 1 n"
        })

      for reason <- [:normal, :shutdown, :abandoned] do
        {opts, %{clock: clock, panel: panel}} = rig(config)
        {:ok, runner} = Runner.start_link(opts)
        Process.unlink(runner)

        # Time passed and no wake delivered: a round is owed, so the request waits.
        Manual.pass(clock, 5)
        waiting = Task.async(fn -> outcome(fn -> Runner.get(runner, "b.n") end) end)
        queued(runner, 1)

        ExUnit.CaptureLog.capture_log(fn -> Runner.stop(runner, reason) end)

        assert Task.await(waiting) == {:raised, "the runner #{inspect(runner)} is not running"}
        assert Sim.closed?(panel)
      end
    end

    test "a call that reaches the runner as it stops, unanswered, raises the same, " <>
           "whatever the stop's reason" do
      for reason <- [:normal, :shutdown, {:shutdown, :x}, :abandoned] do
        {opts, _rig} = rig()
        {:ok, runner} = Runner.start_link(opts)
        Process.unlink(runner)
        :sys.suspend(runner)
        waiting = Task.async(fn -> outcome(fn -> Runner.status(runner) end) end)
        holding(runner, &call?/1)
        ExUnit.CaptureLog.capture_log(fn -> Runner.stop(runner, reason) end)

        assert Task.await(waiting) == {:raised, "the runner #{inspect(runner)} is not running"},
               inspect(reason)
      end
    end

    # A call none of its functions makes, and a device's change from another process.
    test "a cast or a message is passed over, and a call it does not make is the caller's " <>
           "mistake" do
      {opts, %{panel: panel}} = rig()
      {:ok, runner} = Runner.start_link(opts)
      GenServer.cast(runner, :x)
      GenServer.cast(runner, {:changes, "panel", %{[0] => 1}})
      send(runner, {:changes, "panel", %{[0] => 1}})

      for request <- [:foo, :open, {:changes, "panel", %{[0] => 1}}, {:changes, :x, :y}] do
        assert {:raise, %ArgumentError{message: message}} = GenServer.call(runner, request)

        assert message ==
                 "Logex.Runner has no request #{inspect(request)}: a runner is called " <>
                   "through get/2, get!/2, status/1, subscribe/2, unsubscribe/1, force/3, unforce/2, " <>
                   "unforce_all/1, accept/2, test/1, untest/1, assemble/1, cancel/1, restart/2 " <>
                   "and stop/2"
      end

      assert Process.alive?(runner)
      assert %{rounds: 1, status: :running} = Runner.status(runner)
      assert Runner.get!(runner, "x") == 0
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}]
    end

    # Starts and stops by one name while another process polls the runner by that name:
    # the starter is never taken down with the runner, and the poller is told each time
    # that the runner is running or that it is not.
    test "a host polling it by name across starts and stops takes neither it nor its " <>
           "starter down" do
      name = :"runner_#{System.unique_integer([:positive])}"
      poller = spawn_link(fn -> polling(name, MapSet.new()) end)

      for _ <- 1..100 do
        {opts, _rig} = rig()

        {starter, monitor} =
          spawn_monitor(fn ->
            {:ok, runner} = Runner.start_link(opts ++ [name: name])
            :ok = Runner.stop(runner)
          end)

        assert_receive {:DOWN, ^monitor, :process, ^starter, :normal}, 5_000
      end

      send(poller, {:report, self()})
      assert_receive {:polled, polled}, 5_000

      assert MapSet.subset?(
               polled,
               MapSet.new([
                 :running,
                 "no runner is running under the name #{inspect(name)}",
                 :gone
               ])
             ),
             inspect(polled)
    end
  end

  # A poller's outcomes, each a status that is running, the name unused, or the runner
  # gone as it was called.
  defp polling(name, polled) do
    receive do
      {:report, test} -> send(test, {:polled, polled})
    after
      0 -> polling(name, MapSet.put(polled, polled_once(outcome(fn -> Runner.status(name) end))))
    end
  end

  defp polled_once({:gave, %{status: :running}}), do: :running
  defp polled_once({:raised, "the runner " <> _not_running}), do: :gone
  defp polled_once({:raised, message}), do: message
  defp polled_once(other), do: other

  describe "the devices (decisions 120, 124 and 125)" do
    test "each opened in device-name order and read once at start, and the first round " <>
           "run at once, every device with an output written" do
      {opts, %{panel: panel, drive: drive}} = plant_rig()
      Sim.set(panel, %{[0] => 1})
      assert {:ok, runner} = Runner.start_link(opts)

      # The relay, due at 0, saw `x` at 1 in the first round, before the clock moved.
      assert {Sim.reads(panel), Sim.reads(drive)} == {1, 1}
      assert Sim.writes(panel) == [%{"panel.q.0" => 1}]
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}]
      assert Runner.get!(runner, "r.out") == 1
    end

    # c5-tests-1 (RV-4): a poll that comes late, its device busy past its grid, reads once
    # and takes up the grid at its next time after now, never making up the reads it
    # missed; a device that made them up passed every suite.
    test "a poll that comes late skips the reads it missed, its grid kept" do
      {opts, %{panel: panel, clock: clock}} = rig(relayed(), poll: 10, idle: 1_000)
      {:ok, runner} = Runner.start_link(opts)
      reads = Sim.reads(panel)

      # Time passes with nothing delivered, as in a device busy past its polls: the one due
      # at 10 comes at 25, reads once, and takes up the grid at 30, the read at 20 skipped;
      # the advance to 35 delivers the one at 30, and the next is at 40.
      Manual.pass(clock, 25)
      Manual.advance(clock, 10)
      assert Sim.reads(panel) == reads + 2
      device = devices(runner)["panel"]

      assert [40] ==
               for(
                 {at, ^device, {Logex.Runner.Device, :poll, _}} <- Manual.pending(clock),
                 do: at
               )

      Manual.advance(clock, 5)
      assert Sim.reads(panel) == reads + 3
      Runner.stop(runner)
    end

    # Decision 398 (RV-11): a device's opening, its adapter's init/3 and its first read,
    # limited by `open:`, a limit of its own, 5000 ms unless set, the heartbeat by the idle
    # watchdog and a poll period as ever (c3-io-contract-6): a drive whose connect takes
    # 600 ms of real time opens beside the default idle watchdog of 500, where every
    # device call had the idle watchdog and a poll period, 510 ms, and none of the start's
    # devices hears a deadline while one opens.
    test "a drive whose connect takes 600 ms opens without the heartbeat loosened " <>
           "(decision 398)" do
      {opts, %{panel: panel}} = plant_rig()
      {:ok, drive} = Sim.start_link()
      opts = Keyword.put(opts, :io, %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}})
      Sim.fail(drive, :init, {:delay, 600})

      {us, started} = :timer.tc(fn -> Runner.start_link(opts) end)
      assert {:ok, runner} = started
      assert div(us, 1000) >= 600
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert {Sim.reads(panel), Sim.reads(drive)} == {1, 1}
      assert Runner.stop(runner) == :ok
    end

    # Each device's own limit, by name, the rest the default: one past its own is
    # `:timeout`, killed and refused at its own limit, well before the idle watchdog's
    # 5010 ms here, so that a hung card's start is refused at the time its binding gives.
    test "an opening past its own limit is :timeout, each device's limit its own " <>
           "(decision 398)" do
      {opts, %{panel: panel}} = plant_rig(counted(), idle: 5000)
      {:ok, drive} = Sim.start_link()
      io = %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}}
      Sim.fail(drive, :init, :hang)

      {us, refused} =
        :timer.tc(fn ->
          Runner.start_link(Keyword.merge(opts, io: io, open: %{"drive" => 200}))
        end)

      assert refused == {:error, {:io_init, "drive", :timeout}}
      assert div(us, 1000) >= 200 and div(us, 1000) < 3000
      assert Sim.reads(panel) == 0

      # The panel's open the default, the drive's its own.
      {:ok, slow} = Sim.start_link()
      Sim.fail(slow, :init, {:delay, 300})
      io = %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: slow}}

      assert {:ok, runner} =
               Runner.start_link(Keyword.merge(opts, io: io, open: %{"drive" => 2000}))

      assert Runner.stop(runner) == :ok

      # A runner-wide limit for every device.
      {:ok, hung} = Sim.start_link()
      Sim.fail(hung, :init, :hang)
      io = %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: hung}}

      {us, refused} =
        :timer.tc(fn -> Runner.start_link(Keyword.merge(opts, io: io, open: 200)) end)

      assert refused == {:error, {:io_init, "drive", :timeout}}
      assert div(us, 1000) >= 200 and div(us, 1000) < 3000
    end

    # A device a restart opens again, one gone down while running, is opened within its
    # own limit too, as at a start (decision 142's reopening; decision 398).
    test "a device a restart opens again is given its own opening limit (decision 398)" do
      {opts, %{panel: panel}} = plant_rig()
      {:ok, drive} = Sim.start_link()
      opts = Keyword.put(opts, :io, %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: drive}})
      {:ok, runner} = Runner.start_link(opts)
      pid = devices(runner)["drive"]
      down = Process.monitor(pid)
      Process.exit(pid, :kill)
      assert_receive {:DOWN, ^down, :process, _, :killed}, 5000
      assert %{status: :tripped, trip: {:io, "drive", {:down, :killed}}} = Runner.status(runner)

      Sim.fail(drive, :init, {:delay, 600})
      {us, restarted} = :timer.tc(fn -> Runner.restart(runner, :cold) end)
      assert restarted == :ok
      assert div(us, 1000) >= 600
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert devices(runner)["drive"] != pid
      assert Runner.stop(runner) == :ok
    end

    # Decision 439 (RV-16): a device up that a restart reads again is limited by its own
    # opening limit, as one it opens again is, where it was given the idle watchdog and a
    # poll period, 510 ms here: a gateway that stayed up and answers its reread in 700 ms
    # lets the restart through, read again and not opened, and one hung in its reread is
    # killed at its own limit, refusing the restart `:timeout`.
    test "a device up that a restart reads again is given its own opening limit " <>
           "(decision 439)" do
      {opts, %{clock: clock, panel: panel}} = plant_rig()
      {:ok, gateway} = Sim.start_link()

      opts =
        Keyword.put(opts, :io, %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: gateway}})

      {:ok, runner} = Runner.start_link(opts)
      pid = devices(runner)["drive"]
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      assert %{status: :tripped, trip: {:io, "panel", {:error, :eio}}} = Runner.status(runner)

      Sim.fail(gateway, :read, {:delay, 700})
      {us, restarted} = :timer.tc(fn -> Runner.restart(runner, :cold) end)
      assert restarted == :ok
      assert div(us, 1000) >= 700
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert devices(runner)["drive"] == pid
      assert Runner.stop(runner) == :ok

      # Its own limit by name, 1500 ms: a reread that hangs is cut there, not at 510.
      {opts, %{clock: clock, panel: panel}} = plant_rig()
      {:ok, gateway} = Sim.start_link()
      io = %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: gateway}}
      {:ok, runner} = Runner.start_link(Keyword.merge(opts, io: io, open: %{"drive" => 1500}))
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      Sim.fail(gateway, :read, :hang)
      {us, refused} = :timer.tc(fn -> Runner.restart(runner, :cold) end)
      assert refused == {:error, {:io_init, "drive", :timeout}}
      assert div(us, 1000) >= 1500 and div(us, 1000) < 5000
      assert %{status: :tripped, trip: {:io, "panel", {:error, :eio}}} = Runner.status(runner)
      assert Runner.stop(runner) == :ok
    end

    # Decision 439 (RV-16's review): each device a restart reads again is limited by its
    # own `open:` and no other figure: a gateway given 200 ms, below the idle watchdog and a
    # poll period, 510 ms here, that answers its reread in 350 refuses the restart at its
    # 200, `:timeout`; and one given 4000 that answers in 1500 lets the restart through
    # beside a panel given 1000, the least of the two never the gateway's.
    test "each device a restart reads again is limited by its own open:, below the idle " <>
           "watchdog and a poll period and beside another's (decision 439)" do
      {opts, %{clock: clock, panel: panel}} = plant_rig()
      {:ok, gateway} = Sim.start_link()
      io = %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: gateway}}
      {:ok, runner} = Runner.start_link(Keyword.merge(opts, io: io, open: %{"drive" => 200}))
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      Sim.fail(gateway, :read, {:delay, 350})
      {us, refused} = :timer.tc(fn -> Runner.restart(runner, :cold) end)
      assert refused == {:error, {:io_init, "drive", :timeout}}
      assert div(us, 1000) >= 200
      assert %{status: :tripped, trip: {:io, "panel", {:error, :eio}}} = Runner.status(runner)
      assert Runner.stop(runner) == :ok

      {opts, %{clock: clock, panel: panel}} = plant_rig()
      {:ok, gateway} = Sim.start_link()
      io = %{"panel" => {Sim, sim: panel}, "drive" => {Sim, sim: gateway}}
      opens = %{"panel" => 1000, "drive" => 4000}
      {:ok, runner} = Runner.start_link(Keyword.merge(opts, io: io, open: opens))
      pid = devices(runner)["drive"]
      Sim.fail(panel, :read, {:error, :eio})
      Manual.advance(clock, 10)
      Sim.fail(gateway, :read, {:delay, 1500})
      {us, restarted} = :timer.tc(fn -> Runner.restart(runner, :cold) end)
      assert restarted == :ok
      assert div(us, 1000) >= 1500
      assert %{status: :running, trip: nil} = Runner.status(runner)
      assert devices(runner)["drive"] == pid
      assert Runner.stop(runner) == :ok
    end

    test "a device that cannot be opened is {:error, {:io_init, device, reason}}, every " <>
           "device opened before it closed and zeroed, and the runner gone" do
      {opts, %{panel: panel, drive: drive}} = plant_rig()
      Sim.fail(panel, :init, {:error, :unplugged})
      Process.flag(:trap_exit, true)
      name = :"runner_#{System.unique_integer([:positive])}"

      # The runner's normal exit is start_link/1's to take: no exit signal reaches the
      # caller, and its name is free again.
      assert Runner.start_link(opts ++ [name: name]) ==
               {:error, {:io_init, "panel", :unplugged}}

      assert GenServer.whereis(name) == nil
      refute_received {:EXIT, _runner, _reason}

      # `drive` comes first, so it was opened, and is closed again, its output zeroed once.
      assert Sim.closed?(drive)
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}]
      assert Sim.writes(panel) == []

      # The first fails, and none after it is opened.
      {opts, %{panel: panel, drive: drive}} = plant_rig()
      Sim.fail(drive, :init, {:error, :no_route})
      assert Runner.start_link(opts) == {:error, {:io_init, "drive", :no_route}}
      assert {Sim.reads(panel), Sim.reads(drive)} == {0, 0}
      refute Sim.closed?(panel)
    end

    test "each read every poll period from its opening, on a grid, 10 ms unless set" do
      for {extra, reads} <- [{[], 4}, {[poll: 5], 7}, {[poll: 7], 5}] do
        {opts, %{clock: clock, panel: panel, drive: drive}} = plant_rig(counted(), extra)
        {:ok, _runner} = Runner.start_link(opts)
        Manual.advance(clock, 30)
        assert {Sim.reads(panel), Sim.reads(drive)} == {reads, reads}, inspect(extra)
      end
    end

    test "a change a device that does not report reads is passed on at its next poll, " <>
           "a trigger's making its round then" do
      # No periodic task, so that every round is a trigger's.
      text =
        @counted
        |> String.replace("task fast interval 10 priority 1\n", "")
        |> String.replace("program r relay with fast", "program r relay with trip")

      {opts, %{clock: clock}} = plant_rig(counted(text))
      {:ok, quiet} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(Keyword.put(opts, :io, %{opts[:io] | "panel" => {Sim, sim: quiet}}))

      Sim.set(quiet, "panel.i.1", 1)
      Manual.advance(clock, 9)
      assert Runner.get!(runner, "hits") == 0
      Manual.advance(clock, 1)
      assert Runner.get!(runner, "hits") == 1

      # Read again at each poll, it has not changed, and makes no round.
      rounds = :sys.get_state(runner).rounds
      Manual.advance(clock, 20)
      assert Runner.get!(runner, "hits") == 1
      assert :sys.get_state(runner).rounds == rounds
    end

    test "a device with no output point is never written, nor zeroed" do
      text =
        @counted
        |> String.replace("var_global e    bool at panel.i.1", "var_global e    bool at keys.i.0")

      {opts, %{clock: clock}} = plant_rig(counted(text))
      {:ok, keys} = Sim.start_link(reports: true, clock: clock)

      {:ok, runner} =
        Runner.start_link(Keyword.update!(opts, :io, &Map.put(&1, "keys", {Sim, sim: keys})))

      Sim.set(keys, "keys.i.0", 1)
      assert Runner.get!(runner, "hits") == 1
      assert Sim.reads(keys) == 1
      assert Sim.writes(keys) == []

      # Closed when a device after it cannot be opened, it is written nothing then either.
      {opts, %{clock: clock, panel: panel}} = plant_rig(counted(text))
      {:ok, keys} = Sim.start_link(clock: clock)
      Sim.fail(panel, :init, {:error, :unplugged})
      io = Map.put(opts[:io], "keys", {Sim, sim: keys})

      assert {:error, {:io_init, "panel", :unplugged}} =
               Runner.start_link(Keyword.put(opts, :io, io))

      assert Sim.closed?(keys)
      assert Sim.writes(keys) == []
    end

    test "a round passes the time since the last, on the runner's clock" do
      text =
        @counted
        |> String.replace(
          "program c count with trip\n  c.n hits",
          "program c clocked with trip\n  c.n hits"
        )

      programs = %{
        "relay" => program(@relay, "relay"),
        "clocked" =>
          program("var_output n dint\nvar t ton\nxio t.dn ton t 100000\nadd t.acc 0 n", "clocked")
      }

      {:ok, config} = Configuration.compile("plant", text, programs)
      {opts, %{clock: clock, panel: panel}} = plant_rig(config)
      {:ok, runner} = Runner.start_link(opts)

      # The timer starts at the rise at 2, and reads 5 ms at the rise at 7.
      Manual.pass(clock, 2)
      Sim.set(panel, "panel.i.1", 1)
      Sim.set(panel, "panel.i.1", 0)
      Manual.pass(clock, 5)
      Sim.set(panel, "panel.i.1", 1)
      assert Runner.get!(runner, "hits") == 5
    end

    test "a change of an event task's trigger makes a round at once, each its own, and " <>
           "set/3 returns once it has run and its outputs are written" do
      {opts, %{panel: panel, drive: drive}} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)

      Sim.set(panel, "panel.i.1", 1)
      assert Runner.get!(runner, "hits") == 1
      assert Sim.outputs(drive) == %{"drive.q.0" => 1}

      # A fall is a change too, its own round, which runs no event task; and the next rise
      # another.
      Sim.set(panel, "panel.i.1", 0)
      Sim.set(panel, "panel.i.1", 1)
      assert Runner.get!(runner, "hits") == 2
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 1}, %{"drive.q.0" => 2}]
    end

    test "a change of another input is merged, makes no round, and the next round takes " <>
           "it, with the trigger's own change" do
      {opts, %{panel: panel}} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)

      Sim.set(panel, "panel.i.0", 1)
      assert Runner.get!(runner, "x") == 0
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}]

      # The trigger's round takes `x` too, and the relay, not due at 0 once it has run,
      # leaves `y` as it was.
      Sim.set(panel, %{"panel.i.1" => 1})
      assert Runner.get!(runner, "x") == 1
      assert Runner.get!(runner, "hits") == 1

      # One report with both: `x`'s change is merged before the trigger's round, which
      # takes it.
      Sim.set(panel, %{"panel.i.0" => 0, "panel.i.1" => 0})
      assert Runner.get!(runner, "x") == 0
    end

    test "each change of a trigger in one report its own round, in address order" do
      text =
        @counted
        |> String.replace(
          "task trip single e priority 0",
          "task trip single e priority 1\ntask two single f priority 0"
        )
        |> String.replace(
          "var_global e    bool at panel.i.1",
          "var_global e    bool at panel.i.1\nvar_global f    bool at panel.i.2\nvar_global seen dint"
        )
        |> Kernel.<>("\nprogram d copy with two\n  d.a hits\n  d.b seen\n")

      programs = %{
        "relay" => program(@relay, "relay"),
        "count" => program("var_output n dint\nadd n 1 n", "count"),
        "copy" => program("var_input a dint\nvar_output b dint\nadd a 0 b", "copy")
      }

      {:ok, config} = Configuration.compile("plant", text, programs)
      {opts, %{panel: panel, drive: drive}} = plant_rig(config)
      {:ok, runner} = Runner.start_link(opts)

      # Both rise in one report: `e`'s round first, at [1], counting 1, and then `f`'s, at
      # [2], which copies the count it finds; in one round `two`, of the higher priority,
      # would copy it before `trip` counted.
      Sim.set(panel, %{"panel.i.2" => 1, "panel.i.1" => 1})
      assert Sim.writes(drive) == [%{"drive.q.0" => 0}, %{"drive.q.0" => 1}]
      assert {Runner.get!(runner, "hits"), Runner.get!(runner, "seen")} == {1, 1}
    end

    test "a device written only where its outputs changed, waited for, and answering the " <>
           "runner's write while it waits on its own change" do
      text =
        String.replace(
          @counted,
          "program r relay with fast\n  r.in  x",
          "program r relay with trip\n  r.in  e"
        )

      {opts, %{panel: panel}} = plant_rig(counted(text))
      {:ok, _runner} = Runner.start_link(opts)
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}]

      # The panel's own change makes a round that writes the panel, which answers the write
      # while it waits for that round: `y` follows `e`.
      Sim.set(panel, "panel.i.1", 1)
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 1}]

      # A fall runs no event task, so `y` stays 1, and the panel is not written again.
      Sim.set(panel, "panel.i.1", 0)
      assert Sim.writes(panel) == [%{"panel.q.0" => 0}, %{"panel.q.0" => 1}]
    end

    test "every device refreshed before each step with its deadline, its task's watchdog " <>
           "and a poll period from the step's start, and before the write with the idle " <>
           "watchdog's" do
      text =
        String.replace(
          @counted,
          "task trip single e priority 0",
          "task trip single e priority 0 watchdog 40"
        )

      {opts, %{clock: clock, panel: panel}} = plant_rig(counted(text), poll: 7, idle: 300)
      {:ok, runner} = Runner.start_link(opts)
      %{"panel" => panel_device, "drive" => drive_device} = devices(runner)
      for device <- [panel_device, drive_device], do: traced(device)

      # A rise of `e` at 2: the event task's step, 40 and 7 on, and the write's, 300 and 7.
      Manual.pass(clock, 2)
      Sim.set(panel, "panel.i.1", 1)
      assert refreshes(panel_device) == [2 + 47, 2 + 307]
      assert refreshes(drive_device) == [2 + 47, 2 + 307]

      # A fall runs no step: the write's alone.
      Manual.pass(clock, 3)
      Sim.set(panel, "panel.i.1", 0)
      assert refreshes(drive_device) == [5 + 307]

      # A watchdog left unset is 500 ms, and the idle watchdog 500 ms and the poll period
      # 10 ms unless set.
      {opts, %{clock: clock, panel: panel}} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)
      %{"drive" => drive_device} = devices(runner)
      traced(drive_device)
      Manual.pass(clock, 2)
      Sim.set(panel, "panel.i.1", 1)
      assert refreshes(drive_device) == [2 + 510, 2 + 510]
    end
  end

  # The runner's count of the rounds it has run, from its state: `status/1` is step 5's.
  defp rounds(runner), do: :sys.get_state(runner).rounds

  # A counter of its own runs, `n`, and an output that changes at every run, `q`.
  @count "var_output n dint\nadd n 1 n"
  @toggle "var_output q bool\nxio q ote q"

  defp configured(text, programs) do
    {:ok, config} =
      Configuration.compile(
        "plant",
        text,
        Map.new(programs, fn {name, source} -> {name, program(source, name)} end)
      )

    config
  end

  # A request's answer, the clock moved one wake at a time until it comes.
  # Decision 442 (RV-16): the first request served at once where a slot was left open.
  defp first_served(true, sent_at, _slot), do: sent_at
  defp first_served(false, _sent_at, slot), do: slot

  defp taken(true, runner), do: assert(Runner.get!(runner, "b.n") == 1)
  defp taken(false, _runner), do: :ok

  defp waited(request, clock),
    do: answer(:gen_server.wait_response(request, 0), request, clock)

  defp answer({:reply, value}, _request, _clock), do: value

  defp answer(:timeout, request, clock) do
    Manual.advance(clock, 0)
    waited(request, clock)
  end

  # A host's loop, on until told to stop, its count of calls made.
  # Every message in the test's mailbox, taken.
  defp flushed do
    receive do
      message -> [message | flushed()]
    after
      0 -> []
    end
  end

  defp looped(0, loop, calls), do: loop.(loop, calls)
  defp looped(_stop, _loop, calls), do: calls

  # The processes a traced runner made, each a write of the forces file where it has no
  # store (decision 465's count).
  defp spawned(runner) do
    receive do
      {:trace, ^runner, :spawn, _pid, _mfa} -> 1 + spawned(runner)
      {:trace, ^runner, _event, _pid, _detail} -> spawned(runner)
    after
      0 -> 0
    end
  end

  # The rounds run when a request is answered, with its answer, the clock moved one wake
  # at a time and at most ten times, so that one never answered fails rather than waits.
  defp answered_in(request, clock, tries) when tries <= 10,
    do: answered_in(:gen_server.wait_response(request, 100), request, clock, tries)

  defp answered_in({:reply, value}, _request, _clock, tries), do: {tries, value}

  defp answered_in(:timeout, request, clock, tries) do
    Manual.advance(clock, 0)
    answered_in(request, clock, tries + 1)
  end

  # How many of the requests each slot served, one wake at a time, until all are.
  defp slotted([], _clock, slots), do: Enum.reverse(slots)

  defp slotted(requests, clock, slots) do
    Manual.advance(clock, 0)
    left = Enum.filter(requests, &(:gen_server.wait_response(&1, 0) == :timeout))
    slotted(left, clock, record(length(requests) - length(left), slots))
  end

  defp record(0, slots), do: slots
  defp record(served, slots), do: [served | slots]

  describe "the rounds (decisions 108, 122 and 123)" do
    test "while untimed programs exist, one round each clock millisecond, advance(n) " <>
           "running n, the first at once" do
      config =
        configured(
          "task main continuous\nvar_global x bool at panel.i.0\nprogram b count\n",
          %{"count" => @count}
        )

      {opts, %{clock: clock}} = rig(config)
      {:ok, runner} = Runner.start_link(opts)
      assert Runner.get!(runner, "b.n") == 1

      for n <- [1, 10, 37, 0, 252] do
        before = Runner.get!(runner, "b.n")
        Manual.advance(clock, n)
        assert Runner.get!(runner, "b.n") == before + n
      end
    end

    test "a round that takes a millisecond or more is followed at once, a wake on the clock" do
      config =
        configured(
          "var_global q bool at slow.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 3}},
          clock: {Manual, clock},
          poll: 100
        )

      # The first round took 3 ms, so the next is due at once, at 3, and runs at the next
      # advance, however short: each round from then on starts where the last ended.
      assert {rounds(runner), Manual.now_ms(clock)} == {1, 3}
      Manual.advance(clock, 0)
      assert {rounds(runner), Manual.now_ms(clock)} == {2, 6}
      Manual.advance(clock, 6)
      assert {rounds(runner), Manual.now_ms(clock)} == {5, 15}

      # Each at once, at the time the last ended: no wake was late, and one is pending,
      # beside the device's poll and its deadline (M4-4, decision 125).
      assert :sys.get_state(runner).latest_wake == 0

      assert [{15, ^runner, _wake}, {_poll, device, _}, {_deadline, device, _}] =
               Manual.pending(clock)

      # A round is owed, at 15, so a host's call would wait for the share's slot, which
      # the next advance brings: the count is read from the runner's state.
      assert Logex.Runtime.get!(:sys.get_state(runner).runtime, "b.n") == 5
    end

    test "with no untimed program, a round only at a due time or a trigger's change" do
      text = String.replace(@counted, "program c count with trip", "program c count with trip\n")
      {opts, %{clock: clock, panel: panel}} = plant_rig(counted(text))
      {:ok, runner} = Runner.start_link(opts)

      # At 0, 10, 20 and 30: the relay's due times.
      Manual.advance(clock, 35)
      assert rounds(runner) == 4

      # A press and release between two due times: two rounds at once, `trip` run once,
      # each planning the next round again, its earlier wake cancelled.
      Sim.set(panel, "panel.i.1", 1)
      assert {rounds(runner), Runner.get!(runner, "hits")} == {5, 1}
      assert [{40, ^runner, _}] = Enum.filter(Manual.pending(clock), &(elem(&1, 1) == runner))
      Sim.set(panel, "panel.i.1", 0)
      assert {rounds(runner), Runner.get!(runner, "hits")} == {6, 1}

      # And the due times go on as before, on their grid.
      Manual.advance(clock, 5)
      assert rounds(runner) == 7
      Manual.advance(clock, 9)
      assert rounds(runner) == 7
      Manual.advance(clock, 1)
      assert rounds(runner) == 8
    end

    # A wake the runner superseded, which a real clock may deliver all the same, is stale by
    # its token and does nothing: the runs, rounds and refreshes are those of a clock that
    # cancels it.
    test "a superseded wake that comes all the same changes nothing" do
      [cancelled, delivered] =
        for module <- [Manual, NoCancelClock] do
          {opts, %{clock: clock, panel: panel}} = plant_rig(counted(), poll: 50)
          {:ok, runner} = Runner.start_link(Keyword.put(opts, :clock, {module, clock}))
          %{"drive" => drive} = devices(runner)
          traced(drive)

          Manual.advance(clock, 13)
          Sim.set(panel, "panel.i.1", 1)
          Sim.set(panel, "panel.i.1", 0)
          Manual.advance(clock, 30)
          {rounds(runner), Runner.get!(runner, "hits"), refreshes(drive)}
        end

      assert delivered == cancelled
      assert {7, 1, _refreshes} = delivered
    end

    test "a trigger logic writes makes its round at the next clock millisecond: two event " <>
           "tasks that write each other's trigger round once a millisecond, a call served " <>
           "between" do
      text = """
      task a single ga priority 0
      task b single gb priority 0

      var_global ga bool 1
      var_global gb bool
      var_global x  bool at panel.i.0

      program pa flip_a with a
      program pb flip_b with b
      """

      config =
        configured(text, %{
          "flip_a" => "var_external ga bool\nvar_external gb bool\nmove 1 gb\nmove 0 ga",
          "flip_b" => "var_external ga bool\nvar_external gb bool\nmove 1 ga\nmove 0 gb"
        })

      {opts, %{clock: clock}} = rig(config)
      {:ok, runner} = Runner.start_link(opts)

      # `ga` starts at 1, so `a` runs in the first round, which sets `gb`: `b` runs at 1,
      # setting `ga` again, `a` at 2, and so on, a call served at each.
      assert {rounds(runner), Runner.get!(runner, "gb")} == {1, 1}

      for ms <- 1..6 do
        Manual.advance(clock, 1)
        assert rounds(runner) == 1 + ms
        assert Runner.get!(runner, "ga") == rem(ms, 2)
      end

      Manual.advance(clock, 100)
      assert rounds(runner) == 107
    end

    # Each round writes the slow device, which takes 1 ms, so rounds fill their
    # milliseconds and a host's request waits for a slot. A request sent once the runner
    # has run r rounds is served after C x (floor(r / C) + 1): the slot comes at the end of
    # the round that completes every C ms of rounds, the first counted from start (decision
    # 122), so one sent just after a slot waits for the next (decision 131). The request is sent with
    # :gen_server.send_request/2, the runner's own request for get!/2, so that the test can
    # move the clock while it waits.
    test "the share's slots: after C ms of rounds that fill their milliseconds the runner " <>
           "serves the requests that waited, at 10%, 20%, 50% and 90%" do
      config =
        configured(
          "var_global q bool at slow.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      # 15% and 40% round C, 5.67 to 6 and 1.5 to 2; and since RV-4 (c5-tests-3) 30% and
      # 45%, where round and ceil differ, 2.33 to 2 and 1.22 to 1.
      for {share, c} <- [{10, 9}, {15, 6}, {20, 4}, {30, 2}, {40, 2}, {45, 1}, {50, 1}, {90, 1}] do
        {:ok, clock} = Manual.start_link()

        {:ok, runner} =
          Runner.start_link(
            configuration: config,
            io: %{"slow" => {SlowIO, clock: clock, ms: 1}},
            clock: {Manual, clock},
            overhead: share
          )

        # Decision 442 (RV-16), the leave for a slot that finds nothing queued gone: one
        # that came with nothing waiting since the last that served stays open, so the
        # first of two requests sent together takes it, served at once, and the second
        # waits for the next slot, as every request did; with none open both wait for it.
        Enum.reduce([0, 3, 1, 8, 2, 13, 0, 5], 0, fn gap, last ->
          Enum.each(1..gap//1, fn _ -> Manual.advance(clock, 0) end)
          r = rounds(runner)
          next = c * (div(r, c) + 1)
          first = :gen_server.send_request(runner, {:get!, "b.n"})
          second = :gen_server.send_request(runner, {:get!, "b.n"})
          opened = first_served(c * div(r, c) > last, r, next)
          assert waited(first, clock) == opened, "#{share}%: sent after #{r} rounds"
          assert waited(second, clock) == next, "#{share}%: sent after #{r} rounds"
          next
        end)
      end
    end

    # A slot serves its requests for up to S ms, each whole, its first whatever the time:
    # on a clock whose every reading takes a millisecond, each request served takes the
    # one reading made after it, so a slot of S ms serves S of a queue of forty, one at
    # 50% and nine at 90%, and the rest wait for the slots after.
    test "a slot serves the runner's own work for up to S ms, each request whole" do
      config =
        configured("var_global x bool at panel.i.0\nprogram b count\n", %{"count" => @count})

      # Each request takes 3 ms on this clock: the slot's reading before it and, since
      # M4-4, two that time it against the idle watchdog (decision 128); so a slot of 9 ms
      # serves three.
      # Since RV-4 (c5-tests-3) also 86%, S = round(6.14) = 6, where ceil gives 7 and a slot
      # of three requests: two a slot.
      for {share, slots} <- [
            {50, List.duplicate(1, 39)},
            {86, List.duplicate(2, 19) ++ [1]},
            {90, List.duplicate(3, 13)}
          ] do
        {:ok, clock} = Manual.start_link()
        {:ok, panel} = Sim.start_link(clock: clock)

        {:ok, runner} =
          Runner.start_link(
            configuration: config,
            io: %{"panel" => {Sim, sim: panel}},
            clock: {TickClock, clock},
            overhead: share
          )

        # Decision 442 (RV-16), the leave for a slot that finds nothing queued gone: the
        # first round's slot, which found nothing waiting, stays open, and the first of
        # the forty takes it at once; the other thirty-nine wait for the slots after it.
        [first | requests] = for _ <- 1..40, do: :gen_server.send_request(runner, {:get!, "b.n"})
        assert {:reply, _value} = :gen_server.wait_response(first, 5000)
        assert slotted(requests, clock, []) == slots, "#{share}%"
      end
    end

    # The share is of the continuous task's time and the runner's own: a timed task's runs
    # in a round are left out of the round's count (decision 122). On the ticking clock a
    # task due in every round takes time in each, and the slots come as they come without
    # it.
    test "the timed tasks' runs are left out of the share's count" do
      served =
        for text <- [
              "var_global x bool at panel.i.0\nprogram b count\n",
              "task t interval 1 priority 1\nvar_global x bool at panel.i.0\n" <>
                "program b count\nprogram c count with t\n"
            ] do
          {:ok, clock} = Manual.start_link()
          {:ok, panel} = Sim.start_link(clock: clock)

          {:ok, runner} =
            Runner.start_link(
              configuration: configured(text, %{"count" => @count}),
              io: %{"panel" => {Sim, sim: panel}},
              clock: {TickClock, clock},
              overhead: 10
            )

          for _ <- 1..4,
              do: waited(:gen_server.send_request(runner, {:get!, "b.n"}), clock)
        end

      assert [alone, beside] = served
      assert alone == beside
    end

    # A request that waited for a round is served in the rest of the millisecond the next
    # round does not fill, before the share's slot would come.
    test "a request that waited is served in the rest of a millisecond no round wants" do
      config =
        configured(
          "var_global q bool at drive.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, drive} = Sim.start_link(clock: clock)
      Sim.fail(drive, :write, {:delay, 2})

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"drive" => {Sim, sim: drive}},
          clock: {Manual, clock}
        )

      # The first round's write took 2 ms, so the next is owed at 2, and the request waits;
      # the round at 2 takes none, and the request is served before the next, at 3, long
      # before the slot 4 ms of rounds bring.
      assert {rounds(runner), Manual.now_ms(clock)} == {1, 2}
      request = :gen_server.send_request(runner, {:get!, "b.n"})
      assert :gen_server.wait_response(request, 0) == :timeout
      Manual.advance(clock, 0)
      assert :gen_server.wait_response(request, 0) == {:reply, 2}
    end

    # The review's probe: the first round's write passed 3 ms, so the next round is owed,
    # and a call made from another process waits. At 20% C is 4, and the round the next
    # advance runs, at 3, completes 6 ms of rounds: its slot, at its end, serves the call
    # in that advance, advance(clock, 0) though it is, never at a later one.
    test "a call whose slot a round completes is served in the advance that runs the " <>
           "round, advance(clock, 0) among them (decision 131)" do
      config =
        configured(
          "var_global q bool at slow.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 3}},
          clock: {Manual, clock}
        )

      assert Manual.now_ms(clock) == 3
      task = Task.async(fn -> Runner.get!(runner, "b.n") end)
      queued(runner, 1)
      Manual.advance(clock, 0)
      assert Task.yield(task, 1_000) == {:ok, 2}
    end

    # The moduledoc's way for a test to make a call on the manual clock, word for word: at
    # 10% C is 9, so the ninth advance after a slot brings the next.
    test "a call from another process, the clock advanced until it is answered" do
      config =
        configured(
          "var_global q bool at slow.q.0\nprogram t toggle\n  t.q q\nprogram boxes count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 1}},
          clock: {Manual, clock},
          overhead: 10
        )

      task = Task.async(fn -> Logex.Runner.get!(runner, "boxes.n") end)

      answered = fn answered ->
        case Task.yield(task, 10) do
          {:ok, value} ->
            value

          nil ->
            Logex.Runner.Clock.Manual.advance(clock, 0)
            answered.(answered)
        end
      end

      assert answered.(answered) == 9
    end

    # Decision 125: every device is refreshed, with the idle watchdog's deadline, before
    # the runner serves its own work, whichever way it serves it: at once, in a slot, or
    # in the rest of a millisecond.
    test "a refresh before a request served at once, before a slot, and before the rest " <>
           "of a millisecond is served" do
      # At once: no untimed program, so no round is ever owed.
      {opts, %{clock: clock}} = rig()
      {:ok, runner} = Runner.start_link(opts)
      %{"panel" => panel} = devices(runner)
      traced(panel)
      Manual.pass(clock, 3)
      assert Runner.get!(runner, "y") == 0
      assert refreshes(panel) == [3 + 510]

      # In a slot: at 50% every round's end is a slot, the step's and the write's
      # refreshes at the round's start, and the slot's after the write's 1 ms.
      config =
        configured(
          "var_global q bool at slow.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 1}},
          clock: {Manual, clock},
          overhead: 50
        )

      # Decision 442 (RV-16), the leave for a slot that finds nothing queued gone: the
      # first round's slot found nothing waiting and stays open, and a request takes it
      # at once; the next waits for the slot as before.
      %{"slow" => slow} = devices(runner)
      assert Runner.get!(runner, "b.n") == 1
      traced(slow)
      request = :gen_server.send_request(runner, {:get!, "b.n"})
      queued(runner, 1)
      Manual.advance(clock, 0)
      assert :gen_server.wait_response(request, 0) == {:reply, 2}
      assert refreshes(slow) == [1 + 510, 1 + 510, 2 + 510]

      # In the rest of a millisecond: the first round's write took 2 ms, the round at 2
      # takes none, and the request is served before the round at 3, after a refresh.
      config =
        configured(
          "var_global q bool at drive.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, drive} = Sim.start_link(clock: clock)
      Sim.fail(drive, :write, {:delay, 2})

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"drive" => {Sim, sim: drive}},
          clock: {Manual, clock}
        )

      %{"drive" => device} = devices(runner)
      traced(device)
      request = :gen_server.send_request(runner, {:get!, "b.n"})
      queued(runner, 1)
      Manual.advance(clock, 0)
      assert :gen_server.wait_response(request, 0) == {:reply, 2}
      assert refreshes(device) == [2 + 510, 2 + 510, 2 + 510]

      # And where none waits, the rest of a millisecond refreshes nothing: each round of no
      # time its step's refresh and its write's, and the round at 3, the fourth of the
      # share's count, its slot's, no more.
      Manual.advance(clock, 2)
      assert refreshes(device) == [3 + 510, 3 + 510, 3 + 510, 4 + 510, 4 + 510]
    end

    # A round that takes no time counts a millisecond: the first, whose write takes none,
    # counts one, and the request sent after the second, each after it taking 1 ms, is
    # served at the slot after the fourth.
    test "a round counts a millisecond at least" do
      config =
        configured(
          "var_global q bool at drive.q.0\nprogram t toggle\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, drive} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"drive" => {Sim, sim: drive}},
          clock: {Manual, clock}
        )

      for _ <- 1..10, do: Sim.fail(drive, :write, {:delay, 1})
      Manual.advance(clock, 1)
      assert {rounds(runner), Manual.now_ms(clock)} == {2, 2}
      assert waited(:gen_server.send_request(runner, {:get!, "b.n"}), clock) == 4
    end

    # Decision 396 (RV-11), the leave for a request served at once with no untimed program,
    # a round owed or not: a request made while a periodic round is due waits for it, the
    # round run first and the request served after it, as one made while a round of the
    # continuous task is owed waits for its slot, where the call was served at once, ahead
    # of the round, `t.q` the first round's 1. On the manual clock the round comes in the
    # advance that delivers its wake (decision 131).
    test "with no untimed program, a request made while a periodic round is due waits for " <>
           "it, and one made while none is due is served at once (decision 396)" do
      config =
        configured(
          "task fast interval 10 priority 1\nvar_global q bool at slow.q.0\n" <>
            "program t toggle with fast\n  t.q q\n",
          %{"toggle" => @toggle}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 15, slow: 1}},
          clock: {Manual, clock}
        )

      # The first round took 15 ms, so the round due at 10 is owed; the call waits for it,
      # which toggles `t.q` back to 0 and takes no time, and is served after it. Decision
      # 442 (RV-16), the leave for a slot that finds nothing queued gone: the first round's
      # 15 ms brought a slot that found nothing waiting, which stays open, and a call made
      # now takes it, served at once ahead of the round, `t.q` the first round's 1, the
      # slot closed behind it; the next call waits. Served so, it is served as one served
      # in a slot is, every device refreshed first with the idle watchdog's deadline, 15 +
      # 500 + 10 (RV-16's review).
      assert Manual.now_ms(clock) == 15
      %{"slow" => slow} = devices(runner)
      traced(slow)
      assert Runner.get!(runner, "t.q") == 1
      assert refreshes(slow) == [15 + 510]
      request = :gen_server.send_request(runner, {:get!, "t.q"})
      assert :gen_server.wait_response(request, 100) == :timeout
      assert waited(request, clock) == 0
      assert {rounds(runner), Manual.now_ms(clock)} == {2, 15}

      # No round due until 20, a request is served at once.
      assert Runner.get!(runner, "t.q") == 0
    end

    # Decision 396 (RV-11): with no untimed program the periodic rounds are the share's
    # count, each whole, so a plant whose rounds outrun their periods serves the host's
    # requests in the slot after C ms of them, 9 at 10%, and at 50% after each round, the
    # first round's slot having come with nothing waiting.
    test "with no untimed program, rounds that outrun their periods leave the host its " <>
           "slot after C ms of them (decision 396)" do
      config =
        configured(
          "task fast interval 2 priority 1\nvar_global q bool at slow.q.0\n" <>
            "program t toggle with fast\n  t.q q\nprogram b count with fast\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      # Decision 442 (RV-16), the leave for a slot that finds nothing queued gone: at 50%
      # the first round's slot came with nothing waiting and stays open, and a request
      # takes it at once, `b.n` the first round's 1, before the request that waits; at
      # 10% none has come yet.
      for {overhead, waits, again, open} <- [{10, 3, 6, false}, {50, 2, 3, true}] do
        {:ok, clock} = Manual.start_link()

        {:ok, runner} =
          Runner.start_link(
            configuration: config,
            io: %{"slow" => {SlowIO, clock: clock, ms: 3}},
            clock: {Manual, clock},
            poll: 100_000,
            overhead: overhead
          )

        # Each round's write takes 3 ms of a 2 ms period: at 3 the round due at 2 is owed,
        # and a request waits for the slot, one round each advance.
        assert {rounds(runner), Manual.now_ms(clock)} == {1, 3}
        taken(open, runner)
        request = :gen_server.send_request(runner, {:get!, "b.n"})
        assert :gen_server.wait_response(request, 100) == :timeout
        assert answered_in(request, clock, 1) == {waits, waits}
        assert Manual.now_ms(clock) == 3 * waits

        # The slot begins the count again: the next requests made while a round is owed
        # wait for C ms more, three rounds at 10% and one at 50%, and are served in one
        # slot, each whole, every device refreshed first, with the idle watchdog's
        # deadline, after the round's step's and its write's.
        %{"slow" => slow} = devices(runner)
        request = :gen_server.send_request(runner, {:get!, "b.n"})
        second = :gen_server.send_request(runner, {:get!, "b.n"})
        assert :gen_server.wait_response(request, 100) == :timeout
        traced(slow)
        assert answered_in(request, clock, waits) == {again, again}
        assert :gen_server.wait_response(second, 0) == {:reply, again}

        assert refreshes(slow) ==
                 Enum.flat_map(waits..(again - 1), &[3 * &1 + 100_500, 3 * &1 + 100_500]) ++
                   [3 * again + 100_500]

        Runner.stop(runner)
      end
    end

    # Decision 442 (RV-16): a slot that finds nothing queued stays open until a request
    # takes it. A lone poller sends its next call once its last is answered, so on a plant
    # whose rounds outrun their periods its call is still on its way as a round ends,
    # behind the round's wake in the runner's mailbox: the slot finds nothing queued and
    # stays open, and the call that comes is served at once, after every round, where the
    # slot was gone and the call waited a round for the next, the poller served every
    # other slot (RV-11's review, 149 calls in 2 s where 299 were served before decision
    # 396). Each round's write takes 3 ms of a 2 ms period; at 50% every round brings its
    # slot.
    test "an open slot serves the poller's call that comes behind the round at once " <>
           "(decision 442)" do
      config =
        configured(
          "task fast interval 2 priority 1\nvar_global q bool at slow.q.0\n" <>
            "program t toggle with fast\n  t.q q\nprogram b count with fast\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 3}},
          clock: {Manual, clock},
          poll: 100_000,
          overhead: 50
        )

      for round <- 2..6 do
        :sys.suspend(runner)
        {_timer, token, _at} = :sys.get_state(runner).wake
        send(runner, {Runner, :wake, token})
        request = :gen_server.send_request(runner, {:get!, "b.n"})
        :sys.resume(runner)
        assert :gen_server.wait_response(request, 1000) == {:reply, round}
        assert rounds(runner) == round
      end

      assert Runner.stop(runner) == :ok
    end

    # Decision 442 (RV-16): the same on a plant with an untimed program, whose slot comes in
    # the continuous task's count, with no store and with one, which takes a period due
    # out first in the slot: a call that comes behind each round's wake is served at once,
    # after every round, where with a store the slot was gone and the call waited a round
    # (RV-16's review). Each round's write takes 3 ms; at 50% every round brings its slot.
    test "an open slot of the continuous task's serves the poller's call that comes " <>
           "behind the round at once, with a store and with none (decision 442)" do
      dir =
        Path.join(
          System.tmp_dir!(),
          "logex-rv16-#{System.pid()}-#{System.unique_integer([:positive])}"
        )

      File.mkdir_p!(dir)
      on_exit(fn -> File.rm_rf!(dir) end)

      config =
        configured(
          "task fast interval 2 priority 1\nvar_global q bool at slow.q.0\n" <>
            "var_global retain r dint 0\n" <>
            "program t toggle with fast\n  t.q q\nprogram b count\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      for store <- [[], [retain: Path.join(dir, "plant.retain"), retain_period: 3_600_000]] do
        {:ok, clock} = Manual.start_link()

        {:ok, runner} =
          Runner.start_link(
            [
              configuration: config,
              io: %{"slow" => {SlowIO, clock: clock, ms: 3}},
              clock: {Manual, clock},
              poll: 100_000,
              overhead: 50
            ] ++ store
          )

        for _ <- 1..5 do
          :sys.suspend(runner)
          %{wake: {_timer, token, _at}, rounds: before} = :sys.get_state(runner)
          send(runner, {Runner, :wake, token})
          request = :gen_server.send_request(runner, {:get!, "b.n"})
          :sys.resume(runner)
          assert :gen_server.wait_response(request, 1000) == {:reply, before + 1}
          assert rounds(runner) == before + 1
        end

        assert Runner.stop(runner) == :ok
      end
    end

    # Decision 396 (RV-11): a round counts whole with no untimed program, its timed tasks'
    # runs being all it runs: each step here takes 3 ms of a 2 ms period, so at 10% the
    # slot comes after the round that completes 9 ms, the fourth, where a count that left
    # the steps out would bring it at the ninth. The first round's millisecond brings it at
    # the fourth either way, 1 + 3 + 3 + 3 or 0 + 3 + 3 + 3: the next test holds that.
    test "with no untimed program, a round counts whole, its timed tasks' runs in it " <>
           "(decision 396)" do
      config =
        configured(
          "task fast interval 2 priority 1\nvar_global q bool at drive.q.0\n" <>
            "program b count with fast\n",
          %{"count" => @count}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, drive} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"drive" => {Sim, sim: drive}},
          clock: {Manual, clock},
          poll: 100_000,
          overhead: 10,
          steps: StepTakes
        )

      :ets.insert(__MODULE__, {{runner, :step_ms}, {clock, 3}})
      Manual.advance(clock, 2)
      assert {rounds(runner), Manual.now_ms(clock)} == {2, 5}
      request = :gen_server.send_request(runner, {:get!, "b.n"})
      assert :gen_server.wait_response(request, 100) == :timeout
      assert answered_in(request, clock, 2) == {4, 4}
      assert Manual.now_ms(clock) == 11
    end

    # Decision 396 (RV-11's review): with no untimed program a periodic round that takes no
    # time counts a millisecond, as the continuous task's does: the first round, run at
    # start, takes none and each after it 4 ms of a 2 ms period, so at 10% the slot comes
    # after the third, which completes 1 + 4 + 4 = 9 ms, where a round of no time counted
    # as none would bring it after the fourth, at 14.
    test "with no untimed program, a round that takes no time counts a millisecond " <>
           "(decision 396)" do
      config =
        configured(
          "task fast interval 2 priority 1\nvar_global q bool at drive.q.0\n" <>
            "program b count with fast\n",
          %{"count" => @count}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, drive} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"drive" => {Sim, sim: drive}},
          clock: {Manual, clock},
          poll: 100_000,
          overhead: 10,
          steps: StepTakes
        )

      :ets.insert(__MODULE__, {{runner, :step_ms}, {clock, 4}})
      Manual.advance(clock, 2)
      assert {rounds(runner), Manual.now_ms(clock)} == {2, 6}
      request = :gen_server.send_request(runner, {:get!, "b.n"})
      assert :gen_server.wait_response(request, 100) == :timeout
      assert answered_in(request, clock, 2) == {3, 3}
      assert Manual.now_ms(clock) == 10
    end

    # Decision 396 (RV-11), c1-runner-rounds-2 on the real clock: a hundred host processes
    # that force and unforce a point in a tight loop, each request a write of the forces
    # file, starved a 10 ms task with no continuous task, every round waiting behind each
    # caller's request, some 100 requests a round at the parent (14 rounds in 1,075 ms);
    # now each request that comes while a round is due waits for it, so a round waits for
    # one request at most and the requests between two rounds are those the time no round
    # needs holds, a dozen at the tip. Judged by the requests served a round, at most half
    # the callers, which a loaded machine only lowers, the requests slower and the rounds
    # still each behind one, and never by a round's lateness or the rounds a second.
    # Decision 465 (RV-18): the requests that wait behind a write of the forces file are
    # joined into the next, so the writes are what each round's requests cost, at most
    # half the callers' a round, and the calls at least twice the writes, the writes
    # joining them, where each request was a write of its own and the calls were the
    # writes (some 1,600 calls and 1,600 writes in a second at the parent, some 50,000
    # calls in 1,000 writes at the tip, each a hundred rounds). RV-18's review: the calls
    # were held at most a hundred a write, true of any run, each of the hundred callers
    # waiting on one call at a time; held at least two a write, which a write each call
    # fails. The writes are counted as the processes the runner
    # makes, each a write of the forces file, the runner given no store. The
    # task's watchdog and the idle watchdog are 5 s, so that a machine whose every core is
    # busy trips nothing: at a second the review's load runs latched the panel once in 50
    # beside the rest of the runner tests, and an instrumented run of them showed the
    # runner itself not scheduled for 271 ms between the refresh before a force and the
    # first renewal of its write's wait, due 10 ms on, so a heartbeat of a second is a
    # loaded machine's to miss; the test reads the requests a round, never the heartbeat.
    test "on the real clock, with no untimed program, a tight loop of forces leaves a " <>
           "10 ms task its periods (decision 396)" do
      dir =
        Path.join(
          System.tmp_dir!(),
          "logex-rv11-#{System.pid()}-#{System.unique_integer([:positive])}"
        )

      File.mkdir_p!(dir)
      on_exit(fn -> File.rm_rf!(dir) end)

      config =
        configured(
          "task fast interval 10 priority 1 watchdog 5000\nvar_global e bool at panel.i.0\n" <>
            "var_global hits dint at panel.q.0\nprogram c count with fast\n  c.n hits\n",
          %{"count" => @count}
        )

      {:ok, panel} = Sim.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {Sim, sim: panel}},
          forces: Path.join(dir, "plant.forces"),
          idle: 5000
        )

      stop = :atomics.new(1, [])

      loop = fn loop, calls ->
        Runner.force(runner, "e", 1)
        Runner.unforce(runner, "e")
        looped(:atomics.get(stop, 1), loop, calls + 2)
      end

      before = Runner.status(runner).rounds
      :erlang.trace(runner, true, [:procs])
      callers = for _ <- 1..100, do: Task.async(fn -> loop.(loop, 0) end)
      Process.sleep(1000)
      :atomics.put(stop, 1, 1)
      calls = Enum.sum(Enum.map(callers, &Task.await(&1, 60_000)))
      status = Runner.status(runner)
      :erlang.trace(runner, false, [:procs])
      writes = spawned(runner)

      assert %{status: :running, trip: nil} = status
      assert writes <= 50 * (status.rounds - before)
      assert 2 * writes <= calls
      Runner.stop(runner)
    end

    test "while it waits, every device refreshed at least once a poll period, with the " <>
           "idle watchdog's deadline" do
      {opts, %{clock: clock}} = plant_rig(counted(), poll: 3, idle: 100)
      {:ok, runner} = Runner.start_link(opts)
      %{"drive" => drive} = devices(runner)
      traced(drive)

      # Waiting from 0 for the round at 10: refreshed at 3, 6 and 9; then the round's step,
      # 500 ms and 3 on, and its write's.
      Manual.advance(clock, 10)
      assert refreshes(drive) == [3 + 103, 6 + 103, 9 + 103, 10 + 503, 10 + 103]
    end

    test "the due times are on the runner's clock, from the time it started" do
      {:ok, clock} = Manual.start_link(now: 7_003)
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: relayed(),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock}
        )

      assert rounds(runner) == 1
      Manual.advance(clock, 9)
      assert rounds(runner) == 1
      Manual.advance(clock, 1)
      assert rounds(runner) == 2

      assert Enum.filter(Manual.pending(clock), &(elem(&1, 1) == runner)) ==
               [{7_023, runner, {Runner, :wake, :sys.get_state(runner).token}}]
    end

    # About 15 s alone, and four times that on a loaded machine.
    @tag timeout: 300_000
    test "rounds on a periodic task keep their grid, absolute, a slow write's time not " <>
           "counted: 100,000 rounds, every one on time" do
      config =
        configured(
          "task fast interval 10 priority 1\nvar_global q bool at slow.q.0\n" <>
            "program t toggle with fast\n  t.q q\nprogram b count with fast\n",
          %{"toggle" => @toggle, "count" => @count}
        )

      {:ok, clock} = Manual.start_link()

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 3}},
          clock: {Manual, clock},
          poll: 100_000
        )

      Manual.advance(clock, 999_990)
      assert Runner.get!(runner, "b.n") == 100_000
      assert rounds(runner) == 100_000
      assert Logex.Runtime.overlaps(:sys.get_state(runner).runtime) == %{"fast" => 0}
      assert Manual.now_ms(clock) == 999_993
    end
  end

  describe "the review's survivors, each a test" do
    # Decision 116's order, at a stop and when a device cannot be opened: each device
    # written its zeros and closed before the next, in device-name order.
    test "devices zeroed and closed in device-name order, at a stop and at an io_init" do
      {:ok, log} = Agent.start_link(fn -> [] end)
      {:ok, clock} = Manual.start_link()
      io = Map.new(0..2, &{"dev#{&1}", {LogIO, log: log}})

      {:ok, runner} =
        Runner.start_link(configuration: idle_crowd(3), io: io, clock: {Manual, clock})

      Agent.update(log, fn _ -> [] end)
      Runner.stop(runner)

      assert Enum.reverse(Agent.get(log, & &1)) ==
               Enum.flat_map(0..2, &[{:write, "dev#{&1}", %{[0] => 0}}, {:close, "dev#{&1}"}])

      # The third cannot be opened: the two before it, in their order.
      Agent.update(log, fn _ -> [] end)
      io = Map.put(io, "dev2", {LogIO, log: log, fail: true})

      assert {:error, {:io_init, "dev2", :refused}} =
               Runner.start_link(configuration: idle_crowd(3), io: io, clock: {Manual, clock})

      assert Enum.reverse(Agent.get(log, & &1)) ==
               Enum.flat_map(0..1, &[{:write, "dev#{&1}", %{[0] => 0}}, {:close, "dev#{&1}"}])
    end

    test "subscribing again and unsubscribing leave one monitor and then none" do
      {opts, _rig} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)
      monitors = fn -> length(elem(Process.info(runner, :monitors), 1)) end
      assert monitors.() == 0
      :ok = Runner.subscribe(runner)
      :ok = Runner.subscribe(runner, [:round])
      :ok = Runner.subscribe(runner, [:ran])
      assert monitors.() == 1
      :ok = Runner.unsubscribe(runner)
      assert monitors.() == 0
    end

    # A trigger logic writes is compared, after the first round, with its value before it:
    # `g`, declared 1 and left at 1 by the first round, which its task's run sees as
    # already high, is no change, and makes no round.
    test "a trigger logic writes starts at its declared value" do
      text = """
      task t single g priority 0
      var_global g bool 1
      var_global x bool at panel.i.0
      program c count with t
      """

      {opts, %{clock: clock}} = rig(configured(text, %{"count" => @count}))
      {:ok, runner} = Runner.start_link(opts)
      assert Runner.get!(runner, "c.n") == 1
      Manual.advance(clock, 20)
      assert rounds(runner) == 1
    end

    # The continuous task's round is timed from its start to the end of its last program,
    # the timed tasks' steps in it included (decisions 111 and 126): on the ticking clock
    # its longest round with two timed steps in it is at least its longest without them,
    # plus each one's run.
    test "the continuous task's round includes its timed steps' runs" do
      runs = fn text ->
        {:ok, clock} = Manual.start_link()
        {:ok, panel} = Sim.start_link(clock: clock)

        {:ok, runner} =
          Runner.start_link(
            configuration: configured(text, %{"count" => @count}),
            io: %{"panel" => {Sim, sim: panel}},
            clock: {TickClock, clock}
          )

        waited(:gen_server.send_request(runner, :status), clock).runs
      end

      head = "task main continuous\nvar_global x bool at panel.i.0\nprogram b count\n"
      %{"main" => {alone, 500}} = runs.(head)

      %{"main" => {beside, 500}, "fast" => {fast, 500}, "slow" => {slow, 500}} =
        runs.(
          head <>
            "task fast interval 10 priority 1\ntask slow interval 1000000 priority 2\n" <>
            "program c count with fast\nprogram d count with slow\n"
        )

      assert fast > 0 and slow > 0
      assert beside >= alone + fast + slow
    end

    # A continuous line that runs no instance times no round (decision 111): the rounds
    # of timed tasks alone are not its, so its longest round stays 0.
    test "a continuous task that runs no instance times no round" do
      text =
        "task main continuous watchdog 200\ntask fast interval 10 priority 1\n" <>
          "var_global x bool at panel.i.0\nprogram c count with fast\n"

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text, %{"count" => @count}),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {TickClock, clock}
        )

      Manual.advance(clock, 30)
      assert %{"main" => {0, 200}, "fast" => {fast, 500}} = Runner.status(runner).runs
      assert fast > 0
    end

    # The runner refreshes every device during the round a device's change makes, the
    # device that made it among them, which takes each refresh while it waits: so its
    # deadline is the last, the write's, when set/3 returns.
    test "a device waiting on its own change takes the refreshes sent meanwhile" do
      {opts, %{clock: clock, panel: panel}} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)
      %{"panel" => device} = devices(runner)
      assert :sys.get_state(device).deadline == 0 + 510
      Manual.pass(clock, 2)
      Sim.set(panel, "panel.i.1", 1)
      assert :sys.get_state(device).deadline == 2 + 510
    end

    # The slow device's first write takes 13 ms, so the first round ends at 13, past the
    # panel's first poll, at 10, which comes late: the polls after it keep their grid, at
    # 20, 30 and 40, not 23 and 33. And the panel, written at 0, is written again at each
    # poll, the late one at 13 and then 20, 30 and 40, on the grid (decision 130).
    test "the polls after a late one keep their grid" do
      config =
        configured(
          "task fast interval 100 priority 1\nvar_global q bool at slow.q.0\n" <>
            "var_global x bool at panel.i.0\nvar_global y bool at panel.q.0\n" <>
            "program r relay with fast\n  r.in x\n  r.out y\n" <>
            "program t toggle with fast\n  t.q q\n",
          %{"toggle" => @toggle, "relay" => @relay}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, _runner} =
        Runner.start_link(
          configuration: config,
          io: %{
            "panel" => {Sim, sim: panel},
            "slow" => {SlowIO, clock: clock, ms: 13, slow: 1}
          },
          clock: {Manual, clock}
        )

      assert Manual.now_ms(clock) == 13
      Manual.advance(clock, 27)
      assert Sim.reads(panel) == 5
      assert length(Sim.writes(panel)) == 5
    end
  end

  describe "the outputs written again each poll period, a fixed timer (decision 130)" do
    test "a device whose outputs do not change is written them again once a poll period, " <>
           "on its poll grid" do
      for {poll, again} <- [{10, 3}, {7, 4}] do
        {opts, %{clock: clock, panel: panel}} = rig(relayed(), poll: poll)
        Sim.set(panel, [0], 1)
        {:ok, _runner} = Runner.start_link(opts)
        Manual.advance(clock, 30)
        assert Sim.writes(panel) == List.duplicate(%{"panel.q.0" => 1}, 1 + again), "poll #{poll}"
      end

      # The values last written: a change written by a round is what comes again. `x` set
      # at 12 reaches `y` in the round at 20, whose write follows the poll at 20, which
      # wrote 0 again; the poll at 30 writes the 1.
      {opts, %{clock: clock, panel: panel}} = rig()
      {:ok, _runner} = Runner.start_link(opts)
      Manual.advance(clock, 12)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 8)

      assert Sim.writes(panel) == [
               %{"panel.q.0" => 0},
               %{"panel.q.0" => 0},
               %{"panel.q.0" => 0},
               %{"panel.q.0" => 1}
             ]

      Manual.advance(clock, 10)
      assert Enum.drop(Sim.writes(panel), 3) == [%{"panel.q.0" => 1}, %{"panel.q.0" => 1}]
    end

    # A round's write does not stand in for a poll's: a toggle the continuous task runs,
    # its value changed and written every millisecond, is written again at each poll too,
    # at 10, 20 and 30, the 31 rounds' writes and 3 more.
    test "a device a round writes every millisecond is still written again at each poll" do
      config =
        configured(
          "var_global q bool at panel.q.0\nprogram t toggle\n  t.q q\n",
          %{"toggle" => @toggle}
        )

      {opts, %{clock: clock, panel: panel}} = rig(config)
      {:ok, runner} = Runner.start_link(opts)
      Manual.advance(clock, 30)
      assert rounds(runner) == 31
      assert length(Sim.writes(panel)) == 31 + 3
    end

    # A toggle on a task of 5, 10 or 20 ms, the panel polled every 10 ms: each poll writes
    # the last value again whether or not a round wrote within the period, and a poll in a
    # round's millisecond, handled first, writes the value the round then replaces. Over
    # 40 ms: the rounds' writes, 9, 5 and 3, and the 4 polls', each exact.
    test "a device a round writes every 5, 10 or 20 ms is written again at every poll, " <>
           "exactly" do
      for {interval, writes} <- [
            {5, [1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1]},
            {10, [1, 1, 0, 0, 1, 1, 0, 0, 1]},
            {20, [1, 1, 1, 0, 0, 0, 1]}
          ] do
        config =
          configured(
            "task blink interval #{interval} priority 1\n" <>
              "var_global q bool at panel.q.0\nprogram t toggle with blink\n  t.q q\n",
            %{"toggle" => @toggle}
          )

        {opts, %{clock: clock, panel: panel}} = rig(config)
        {:ok, runner} = Runner.start_link(opts)
        Manual.advance(clock, 40)
        assert Enum.map(Sim.writes(panel), & &1["panel.q.0"]) == writes, "interval #{interval}"
        Runner.stop(runner)
      end
    end

    # A device never written writes nothing again at its polls, its zeros among them: the
    # device's process alone, opened by the test as the runner opens it and never written.
    test "a device never written writes nothing at any poll" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      [{"panel", _module, _options, points}] =
        Logex.IO.bind!(relayed(), %{"panel" => {Sim, sim: panel}})

      {:ok, device} =
        Logex.Runner.Device.start_link(%{
          name: "panel",
          module: Sim,
          opts: [sim: panel],
          points: points,
          runner: self(),
          clock: {Manual, clock},
          poll: 10,
          idle: 500,
          restarts: 0
        })

      assert {:ok, _values} = Logex.Runner.Device.open(device)
      Manual.advance(clock, 50)
      assert Sim.reads(panel) == 6
      assert Sim.writes(panel) == []
      Logex.Runner.Device.refresh(device, 1_000, 50)
      Logex.Runner.Device.write(device, %{[0] => 1})
      Manual.advance(clock, 20)
      assert Sim.writes(panel) == List.duplicate(%{"panel.q.0" => 1}, 3)
    end

    # A device written but never refreshed has heard no deadline, and writes nothing
    # again at its polls: the runner refreshes a device before it writes it, so only the
    # device's process alone, opened and written by the test, can be in this state.
    test "a device written but never refreshed writes nothing again at any poll" do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      [{"panel", _module, _options, points}] =
        Logex.IO.bind!(relayed(), %{"panel" => {Sim, sim: panel}})

      {:ok, device} =
        Logex.Runner.Device.start_link(%{
          name: "panel",
          module: Sim,
          opts: [sim: panel],
          points: points,
          runner: self(),
          clock: {Manual, clock},
          poll: 10,
          idle: 500,
          restarts: 0
        })

      assert {:ok, _values} = Logex.Runner.Device.open(device)
      Logex.Runner.Device.write(device, %{[0] => 1})
      Manual.advance(clock, 50)
      assert Sim.reads(panel) == 6
      assert Sim.writes(panel) == [%{"panel.q.0" => 1}]
    end

    # A poll writes again after its read: a read that passes a change on, a rise of an
    # event task's trigger at a device that does not report, runs the round it causes,
    # whose write comes first, and the poll then writes the round's value again, not the
    # one before it. `e` set at 12 is read at the poll at 20: the round at 0's 0, the poll
    # at 10's 0, the round at 20's 1 and the poll at 20's 1.
    test "a poll writes again after its read, the values of the round the read caused" do
      config =
        configured(
          "task trip single e priority 0\n" <>
            "var_global e bool at panel.i.0\nvar_global q bool at panel.q.0\n" <>
            "program r relay with trip\n  r.in e\n  r.out q\n",
          %{"relay" => @relay}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock}
        )

      Manual.advance(clock, 12)
      Sim.set(panel, "panel.i.0", 1)
      Manual.advance(clock, 8)
      assert Enum.map(Sim.writes(panel), & &1["panel.q.0"]) == [0, 0, 1, 1]
      Runner.stop(runner)
    end

    test "a device with no output point is never written, at any poll" do
      text =
        String.replace(
          @counted,
          "var_global e    bool at panel.i.1",
          "var_global e    bool at keys.i.0"
        )

      {opts, %{clock: clock}} = plant_rig(counted(text))
      {:ok, keys} = Sim.start_link(clock: clock)

      {:ok, _runner} =
        Runner.start_link(Keyword.update!(opts, :io, &Map.put(&1, "keys", {Sim, sim: keys})))

      Manual.advance(clock, 50)
      assert Sim.reads(keys) == 6
      assert Sim.writes(keys) == []
    end

    # A runner suspended after its first round refreshes nothing more: its last deadline
    # is the write's, 500 ms and a poll period on, and the panel writes again at each poll
    # before it, never after, where it latches and writes 0 once (M4-4, decision 125).
    test "a device whose last refresh's deadline has passed writes nothing again" do
      {opts, %{clock: clock, panel: panel}} = rig()
      {:ok, runner} = Runner.start_link(opts)
      :sys.suspend(runner)
      Manual.advance(clock, 600)

      assert Sim.writes(panel) ==
               List.duplicate(%{"panel.q.0" => 0}, 1 + 50) ++ [%{"panel.q.0" => 0}]

      :sys.resume(runner)
    end

    # Idle devices cost one write each a poll period, however many there are: d devices
    # whose outputs never change, over 1,000 ms at a poll period of 10 ms, are written 101
    # times each, the first round's and one each period.
    test "idle devices cost one write each a poll period" do
      for d <- [1, 4, 16] do
        {:ok, clock} = Manual.start_link()

        sims =
          Map.new(0..(d - 1), fn k ->
            {:ok, sim} = Sim.start_link(clock: clock)
            {"dev#{k}", sim}
          end)

        {:ok, runner} =
          Runner.start_link(
            configuration: idle_crowd(d),
            io: Map.new(sims, fn {name, sim} -> {name, {Sim, sim: sim}} end),
            clock: {Manual, clock}
          )

        Manual.advance(clock, 1_000)

        assert Enum.map(sims, fn {_name, sim} -> length(Sim.writes(sim)) end) ==
                 List.duplicate(101, d)

        Runner.stop(runner)
      end
    end

    # Busy devices cost the same one write each a poll period beside each round's: d
    # devices whose outputs a 10 ms task toggles each round, over 1,000 ms at a poll period
    # of 10 ms, are written 201 times each, 101 rounds' writes and 100 polls'.
    test "busy devices cost one write each a poll period beside each round's" do
      for d <- [1, 4, 16] do
        {:ok, clock} = Manual.start_link()

        sims =
          Map.new(0..(d - 1), fn k ->
            {:ok, sim} = Sim.start_link(clock: clock)
            {"dev#{k}", sim}
          end)

        {:ok, runner} =
          Runner.start_link(
            configuration: crowd(d, "toggle", @toggle),
            io: Map.new(sims, fn {name, sim} -> {name, {Sim, sim: sim}} end),
            clock: {Manual, clock}
          )

        Manual.advance(clock, 1_000)
        assert rounds(runner) == 101

        assert Enum.map(sims, fn {_name, sim} -> length(Sim.writes(sim)) end) ==
                 List.duplicate(101 + 100, d)

        Runner.stop(runner)
      end
    end
  end

  # d devices, each with one output a 10 ms task's program holds at 0.
  defp idle_crowd(d), do: crowd(d, "hold", "var_output q bool\nxic q ote q")

  # d devices, each with one output `q` of an instance of `type`, on a 10 ms task.
  defp crowd(d, type, source) do
    Configuration.new!(
      name: "plant",
      programs: [program(source, type)],
      tasks: [%Configuration.Task{name: "slow", interval: 10, priority: 1}],
      globals:
        for(
          k <- 0..(d - 1),
          do: %Configuration.Global{name: "q#{k}", type: :bool, at: "dev#{k}.q.0"}
        ),
      instances:
        for(
          k <- 0..(d - 1),
          do: %Configuration.Instance{name: "h#{k}", type: type, task: "slow"}
        ),
      connections:
        for(
          k <- 0..(d - 1),
          do: %Configuration.Connection{instance: "h#{k}", member: "q", to: "q#{k}"}
        )
    )
  end

  describe "stop/2, status/1 and subscriptions" do
    # c1-runner-rounds-10 (RV-4): stops made at once, with their own reasons, each answer,
    # where the second exited with the first's reason; one that finds the runner stopped
    # already raises that it is not running, as a stop of a stopped runner does.
    test "stops made at once each answer, the runner stopped by the first" do
      not_running = fn runner -> "the runner #{inspect(runner)} is not running" end

      for _ <- 1..10 do
        {opts, _rig} = plant_rig()
        {:ok, runner} = Runner.start_link(opts)
        Process.unlink(runner)

        answers =
          [:normal, :shutdown, {:shutdown, :end_of_shift}, :normal, :shutdown]
          |> Enum.map(fn reason -> Task.async(fn -> stop_answer(runner, reason) end) end)
          |> Enum.map(&Task.await/1)

        assert Enum.all?(answers, &(&1 in [:ok, {:raised, not_running.(runner)}]))
        assert :ok in answers
        refute Process.alive?(runner)
      end
    end

    test "stop/2 writes every output 0 once and closes every device before it returns " <>
           "(decision 116)" do
      {opts, %{panel: panel, drive: drive, clock: clock}} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)
      Sim.set(panel, %{"panel.i.0" => 1, "panel.i.1" => 1})
      Manual.advance(clock, 10)
      assert Sim.outputs(panel) == %{"panel.q.0" => 1}
      before = {Sim.writes(panel), Sim.writes(drive)}

      # One write each at the stop, every output 0, and nothing else.
      assert Runner.stop(runner) == :ok
      refute Process.alive?(runner)

      assert {Sim.writes(panel), Sim.writes(drive)} ==
               {elem(before, 0) ++ [%{"panel.q.0" => 0}],
                elem(before, 1) ++ [%{"drive.q.0" => 0}]}

      assert Sim.closed?(panel) and Sim.closed?(drive)
      reads = Sim.reads(panel)

      # Nothing after: no read, no write.
      Manual.advance(clock, 50)
      assert Sim.reads(panel) == reads
      assert List.last(Sim.writes(panel)) == %{"panel.q.0" => 0}

      # Its reason is a GenServer's, and a runner that is none is told so.
      {opts, _rig} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)
      Process.flag(:trap_exit, true)
      assert Runner.stop(runner, :shutdown) == :ok
      assert_receive {:EXIT, ^runner, :shutdown}

      raises("the runner #{inspect(runner)} is not running", fn -> Runner.stop(runner) end)
    end

    # Decision 440 (RV-16), the leave for `forces_unread` and `forces_unknown` absent:
    # each always there, nil where nothing stands; and decision 466 (RV-18) `forcing`,
    # nil where no write of the forces file is out; and decision 600 (RV-34)
    # `forces_unknown` a list, [] where no cut write's set stands.
    test "status/1 at start" do
      {opts, _rig} = plant_rig(counted(), poll: 4)
      {:ok, runner} = Runner.start_link(opts)

      assert Runner.status(runner) == %{
               status: :running,
               now: 0,
               rounds: 1,
               trip: nil,
               overlaps: %{"fast" => 0, "trip" => 0},
               forces: %{},
               forces_unread: nil,
               forces_unknown: [],
               forcing: nil,
               edit: nil,
               runs: %{"fast" => {0, 500}, "trip" => {0, 500}},
               latest_wake: 0,
               refresh_gap: 0,
               unzeroed: [],
               retain: nil
             }
    end

    test "status/1's runs: each timed task's longest step and the continuous task's " <>
           "longest round, against its watchdog" do
      text =
        "task main continuous watchdog 200\ntask fast interval 10 priority 1 watchdog 50\n" <>
          "task idle interval 1000000 priority 2\n" <>
          "var_global x bool at panel.i.0\nprogram b count\nprogram c count with fast\n" <>
          "program d count with idle\n"

      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(clock: clock)

      {:ok, runner} =
        Runner.start_link(
          configuration: configured(text, %{"count" => @count}),
          io: %{"panel" => {Sim, sim: panel}},
          clock: {TickClock, clock}
        )

      # Rounds are always owed on this clock, so the request waits for its slot.
      status = fn -> waited(:gen_server.send_request(runner, :status), clock) end
      %{runs: runs} = status.()
      assert %{"main" => {main, 200}, "fast" => {fast, 50}, "idle" => {idle, 500}} = runs
      assert map_size(runs) == 3

      # Each step reads the clock twice and refreshes once on the ticking clock, and the
      # round holds two steps more.
      assert fast > 0 and idle > 0 and main > fast + idle
      Manual.advance(clock, 30)
      assert %{"main" => {^main, 200}, "idle" => {^idle, 500}} = status.().runs

      # Untimed programs and no continuous line: under :none, 500 ms.
      {opts, _rig} =
        rig(configured("var_global x bool at panel.i.0\nprogram b count\n", %{"count" => @count}))

      {:ok, runner} = Runner.start_link(opts)
      assert Runner.status(runner).runs == %{none: {0, 500}}
    end

    test "status/1's latest wake and longest wait between two refreshes, in ms" do
      config =
        configured(
          "task fast interval 10 priority 1\nvar_global q bool at slow.q.0\n" <>
            "program t toggle with fast\n  t.q q\n",
          %{"toggle" => @toggle}
        )

      {:ok, clock} = Manual.start_link()
      {:ok, slow} = Sim.start_link(clock: clock)
      Sim.fail(slow, :write, {:delay, 14})

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {Sim, sim: slow}},
          clock: {Manual, clock},
          poll: 20
        )

      # The first round's write took 14 ms: the round due at 10 woke at 14, 4 late, after
      # a wait of 14 ms since the last refresh, before its write.
      Manual.advance(clock, 0)
      assert %{latest_wake: 4, refresh_gap: 14, rounds: 2, now: 14} = Runner.status(runner)

      # Each the longest: later wakes are on time, and later waits 10 ms.
      Manual.advance(clock, 30)
      assert %{latest_wake: 4, refresh_gap: 14, rounds: 5, now: 40} = Runner.status(runner)
    end

    test "subscribe/2: the resource's overlaps and faults by default, `:ran` and `:round` " <>
           "where named, each as {Logex.Runner, runner, event}" do
      text =
        "task fast interval 10 priority 1\nvar_global q bool at slow.q.0\n" <>
          "program t toggle with fast\n  t.q q\nprogram z zero with fast\n"

      config =
        configured(text, %{
          "toggle" => @toggle,
          "zero" => "var_output n dint\nvar d dint\ndiv 1 d n"
        })

      {:ok, clock} = Manual.start_link()

      # Decision 396 (RV-11), the leave for a subscription made while a round was owed and
      # served ahead of it: a request made while a periodic round is due now waits for it,
      # so the test subscribes while none is due, the first round's write taking no time,
      # and the second's 25 ms, where the first's did.
      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"slow" => {SlowIO, clock: clock, ms: 25, fast: 1, slow: 1}},
          clock: {Manual, clock},
          poll: 1000
        )

      assert Runner.subscribe(runner) == :ok
      forwarding(runner, [:ran, :round])

      # The round at 10's write takes 25 ms, so the round at 35 runs the task due at 20 and
      # misses the one at 30.
      Manual.advance(clock, 10)
      Manual.advance(clock, 0)
      assert_received {Runner, ^runner, {:overlap, "fast", 1}}

      # The fault of each round, at 10 and at 35.
      for _round <- [10, 35] do
        assert_received {Runner, ^runner,
                         {:fault, "fast", "z",
                          %Logex.Fault{severity: :minor, kind: :divide_by_zero}}}
      end

      refute_received {Runner, ^runner, {:ran, _, _, _}}

      assert Runner.status(runner).overlaps == %{"fast" => 1}

      # In the order they happened, each round's last.
      assert for(_ <- 1..6, do: receive(do: ({:forwarded, event} -> event))) == [
               {:ran, "fast", "t", 10},
               {:ran, "fast", "z", 10},
               {:round, 10, %{"q" => 0}},
               {:ran, "fast", "t", 35},
               {:ran, "fast", "z", 35},
               {:round, 35, %{"q" => 1}}
             ]

      refute_received {:forwarded, _}

      # Subscribing again replaces the kinds; unsubscribing stops them.
      assert Runner.subscribe(runner, [:round]) == :ok
      Manual.advance(clock, 5)
      assert_received {Runner, ^runner, {:round, 40, %{"q" => 0}}}
      refute_received {Runner, ^runner, {:fault, _, _, _}}
      assert Runner.unsubscribe(runner) == :ok
      Manual.advance(clock, 10)
      refute_received {Runner, ^runner, _}
      assert_receive {:forwarded, {:round, 50, _}}
    end

    test "a subscriber that goes down is dropped" do
      {opts, %{clock: clock}} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)

      gone =
        spawn(fn ->
          Runner.subscribe(runner, [:round])
        end)

      ref = Process.monitor(gone)
      assert_receive {:DOWN, ^ref, :process, ^gone, _}
      :sys.get_state(runner)
      assert :sys.get_state(runner).subscribers == %{}
      Manual.advance(clock, 10)
      assert Process.alive?(runner)
    end

    test "subscribe/2's host mistakes, raised in the caller" do
      {opts, _rig} = plant_rig()
      {:ok, runner} = Runner.start_link(opts)

      for kinds <- [:ran, [:ran, :rounds], ["ran"], [:round | :ran], [:ran, :round | :overlap]] do
        raises(
          "a runner's events are subscribed by a list of their kinds, among :overlap, " <>
            ":fault, :trip, :restart, :edit, :retain, :forces, :ran and :round, got: " <>
            "#{inspect(kinds)}",
          fn -> Runner.subscribe(runner, kinds) end
        )
      end

      raises("expected a runner from Logex.Runner.start_link/1, got: 42", fn ->
        Runner.unsubscribe(42)
      end)

      raises("no runner is running under the name :x", fn -> Runner.status(:x) end)
      assert Process.alive?(runner)

      # Anything else sent to it changes nothing.
      send(runner, :junk)
      assert Runner.status(runner).rounds == 1
    end
  end

  # A subscriber of its own, which passes each event it is sent on to the test, tagged.
  defp forwarding(runner, kinds) do
    test = self()

    pid =
      spawn_link(fn ->
        :ok = Runner.subscribe(runner, kinds)
        send(test, :subscribed)
        forward(test)
      end)

    assert_receive :subscribed
    pid
  end

  defp forward(test) do
    receive do
      {Runner, _runner, event} -> send(test, {:forwarded, event})
    end

    forward(test)
  end

  # The runner's cost a round, in reductions of its own process over 20 rounds, against the
  # instances and the devices: each instance an untimed toggle whose output point changes
  # every round, so that every device is written in every round, its points spread over
  # the devices. Linear in both (PLAN.md Milestone 4's growth rule): measured at 3.60x for
  # 4x the instances and the devices together, 3.53x for the instances alone and 1.06x for
  # the devices alone, deterministic to a few hundred reductions; each bound is a fifth
  # above the highest of 32 runs, half of them beside three full suites. Since M4-4 each
  # device's write is answered within its deadline and read against the clock twice
  # (decision 125), and the devices alone take 1.16x, at most 1.156 in 32 runs beside a
  # mutation run's three suites, its bound 1.39; the others stay within theirs, at most
  # 3.597 and 3.438. Since M4-4's review a round begins by checking that every device has
  # told the runner it is back from its adapter (decision 114), linear in the devices:
  # over 48 runs, 16 beside three full suites, at most 3.643 for both together, 3.429 for
  # the instances and 1.165 for the devices, the bounds 4.38, 4.24 and 1.40.
  describe "growth" do
    defp crowd(n, d) do
      toggle = program("var_input in bool\nvar_output q bool\nxio q ote q", "toggle")

      Configuration.new!(
        name: "plant",
        programs: [toggle],
        tasks: [%Configuration.Task{name: "main", continuous: true}],
        globals:
          Enum.flat_map(1..n, fn i ->
            at = "dev#{rem(i - 1, d)}.%s.#{div(i - 1, d)}"

            [
              %Configuration.Global{
                name: "x#{i}",
                type: :bool,
                at: String.replace(at, "%s", "i")
              },
              %Configuration.Global{name: "y#{i}", type: :bool, at: String.replace(at, "%s", "q")}
            ]
          end),
        instances: for(i <- 1..n, do: %Configuration.Instance{name: "r#{i}", type: "toggle"}),
        connections:
          Enum.flat_map(1..n, fn i ->
            [
              %Configuration.Connection{instance: "r#{i}", member: "in", to: "x#{i}"},
              %Configuration.Connection{instance: "r#{i}", member: "q", to: "y#{i}"}
            ]
          end)
      )
    end

    defp round_cost(n, d) do
      {:ok, clock} = Manual.start_link()

      io =
        Map.new(0..(d - 1), fn k ->
          {:ok, sim} = Sim.start_link(clock: clock)
          {"dev#{k}", {Sim, sim: sim}}
        end)

      {:ok, runner} =
        Runner.start_link(
          configuration: crowd(n, d),
          io: io,
          clock: {Manual, clock},
          poll: 1_000_000
        )

      Manual.advance(clock, 5)
      {:reductions, before} = Process.info(runner, :reductions)
      Manual.advance(clock, 20)
      {:reductions, later} = Process.info(runner, :reductions)
      Runner.stop(runner)
      later - before
    end

    # M9 (RV-4): a device's change checked against its input points, each by address, in
    # time linear in them, where each was appended to the list of those checked before it,
    # quadratic: a change of every point of a device of 4096 against one of 1024, the least
    # of three runs of the runner's own reductions while it takes the change, 4x the points
    # at most 4.146x in 8 runs, its bound a fifth above, 4.98, where the append took 5.94x.
    defp change_cost(n) do
      {:ok, clock} = Manual.start_link()
      {:ok, panel} = Sim.start_link(reports: true, clock: clock)

      text =
        "task fast interval 10 priority 1\nvar_global big bool[#{n}] at panel.i.0\n" <>
          "var_global x bool at panel.i.#{n}\nvar_global y bool at panel.q.0\n" <>
          "program r relay with fast\n  r.in x\n  r.out y\n"

      {:ok, config} = Configuration.compile("plant", text, %{"relay" => program(@relay, "relay")})

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: %{"panel" => {Sim, sim: panel}},
          clock: {Manual, clock},
          poll: 1_000_000
        )

      {:reductions, before} = Process.info(runner, :reductions)
      Sim.set(panel, Map.new(0..(n - 1), &{"panel.i.#{&1}", 1}))
      {:reductions, later} = Process.info(runner, :reductions)
      Manual.advance(clock, 10)
      assert Runner.get!(runner, "big[#{n - 1}]") == 1
      Runner.stop(runner)
      later - before
    end

    # Decision 348's renewal (RV-4's review): where each device's write takes time, 1 ms on
    # the manual clock as any write does on the real one, every write renews every device's
    # deadline, by one shared write since the review, where a refresh sent to every device
    # at every write cost a round the square of its devices. The runner's and the devices'
    # reductions a round of 64 devices against 16, each written every round, the least of
    # three runs.
    defp renewal_cost(n) do
      {:ok, clock} = Manual.start_link()
      {:ok, src} = Sim.start_link(clock: clock, reports: true)
      devices = for i <- 1..n, do: "d#{String.pad_leading("#{i}", 3, "0")}"
      sims = Map.new(devices, fn d -> {d, elem(Sim.start_link(clock: clock), 1)} end)

      text =
        "task fast interval 1000 priority 1\nvar_global x bool at src.i.0\n" <>
          Enum.map_join(devices, fn d ->
            "var_global y#{d} bool at #{d}.q.0\nprogram r#{d} relay with fast\n" <>
              "  r#{d}.in x\n  r#{d}.out y#{d}\n"
          end)

      {:ok, config} = Configuration.compile("plant", text, %{"relay" => program(@relay, "relay")})
      io = Map.new(sims, fn {d, sim} -> {d, {Sim, sim: sim}} end)

      {:ok, runner} =
        Runner.start_link(
          configuration: config,
          io: Map.put(io, "src", {Sim, sim: src}),
          clock: {Manual, clock},
          poll: 100_000,
          idle: 100_000
        )

      Manual.advance(clock, 1000)
      pids = for {_name, pid, _points} <- :sys.get_state(runner).devices, do: pid

      cost = fn ->
        Enum.sum(for pid <- [runner | pids], do: elem(Process.info(pid, :reductions), 1))
      end

      before = cost.()

      for i <- 1..4 do
        Sim.set(src, "src.i.0", rem(i, 2))
        for {_name, sim} <- sims, do: Sim.fail(sim, :write, {:delay, 1})
        Manual.advance(clock, 1000)
      end

      later = cost.()
      Runner.stop(runner)
      (later - before) / 4
    end

    test "a round whose writes take time renews its devices in time linear in them " <>
           "(decision 348)" do
      [small, large] = for n <- [16, 64], do: Enum.min(for(_ <- 1..3, do: renewal_cost(n)))
      ratio = large / small
      assert ratio < @renewal_bound, "4x the devices took #{Float.round(ratio, 2)}x"
    end

    test "a device's change is checked in time linear in its points (M9)" do
      [small, large] = for n <- [1024, 4096], do: Enum.min(for(_ <- 1..3, do: change_cost(n)))
      ratio = large / small
      assert ratio < 4.98, "4x the points took #{Float.round(ratio, 2)}x"
    end

    test "a round's work is linear in the instances and the devices" do
      base = round_cost(20, 2)
      both = round_cost(80, 8) / base
      instances = round_cost(80, 2) / base
      devices = round_cost(20, 8) / base
      assert both < @both_bound, "4x both took #{Float.round(both, 2)}x"
      assert instances < @instances_bound, "4x the instances took #{Float.round(instances, 2)}x"
      assert devices < @devices_bound, "4x the devices took #{Float.round(devices, 2)}x"
    end
  end
end
