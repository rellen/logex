defmodule Logex.ConfigEditTest do
  @moduledoc """
  OE-2: `Logex.Configuration.Edit`, the staged edit of a running configuration
  (`docs/organisation.md` §4.9, "OE-2's design"; decisions 55-65): every host mistake's
  message and the order of the checks, every refusal at accept as a whole diagnostic list
  from source and from data, and a test per rule of a step. Its plant is §4.4's, cut from
  `docs/organisation.md` with §4.3's motor and seal-in block, as `end_to_end_test.exs`
  cuts it, and each candidate is that text changed.
  """
  use ExUnit.Case, async: true

  alias Logex.{Configuration, Diagnostic, Runtime}
  alias Logex.Configuration.Edit

  defp document, do: File.read!("docs/organisation.md")

  defp cut(after_text) do
    [_before, rest] = String.split(document(), after_text, parts: 2)
    [_before, block] = String.split(rest, "```\n", parts: 2)
    [text, _after] = String.split(block, "```", parts: 2)
    text
  end

  defp plant_text do
    [_before, rest] = String.split(document(), "```\n// plant.", parts: 2)
    [plant, _after] = String.split("// plant." <> rest, "```", parts: 2)
    plant
  end

  defp motor_ld, do: cut("**The motor, rewritten to use it**")
  defp seal_ld, do: cut("**A function block type** is")

  @snapshot_ld """
  var_input a bool
  var_input b bool
  var_output a_was bool
  var_output b_was bool

  xic a ote a_was
  xic b ote b_was
  """

  defp programs(motor \\ motor_ld(), seal \\ seal_ld()) do
    {:ok, seal} = Logex.compile(seal, name: "seal")
    {:ok, motor} = Logex.compile(motor, name: "motor", types: [seal])
    {:ok, snapshot} = Logex.compile(@snapshot_ld, name: "snapshot")
    %{"motor" => motor, "snapshot" => snapshot}
  end

  defp plant(text \\ plant_text(), programs \\ programs()) do
    assert {:ok, config} = Configuration.compile("plant", text, programs)
    config
  end

  # The line of `text` that starts with `start`, counted from 1.
  defp line(text, start),
    do: 1 + Enum.find_index(String.split(text, "\n"), &String.starts_with?(&1, start))

  # The plant cycled every 10 ms to `last` ms, both motors started at 0 ms.
  # A plant of one instance whose program holds a block that holds a block, `body`'s.
  defp boxed(body) do
    fb = fn name, source, types ->
      {:ok, type} =
        Logex.compile("function_block #{name}\nvar_input go bool\n" <> source,
          name: name,
          types: types
        )

      type
    end

    lane = fb.("lane", body, [])
    box = fb.("box", "var inner lane\ncal inner go\n", [lane])
    source = "var_input go bool\nvar one box\ncal one go\n"
    {:ok, program} = Logex.compile(source, name: "m", types: [box])
    text = "task t interval 10 priority 1\nvar_global pb bool\nprogram m1 m with t\n  m1.go pb\n"
    plant(text, %{"m" => program})
  end

  defp running(last, config \\ plant()) do
    runtime = Runtime.start(config)
    {runtime, _, _} = Runtime.cycle(runtime, 0, %{"pb_start_1" => 1, "pb_start_2" => 1})
    {runtime, _, _} = Runtime.cycle(runtime, 10, %{"pb_start_1" => 0, "pb_start_2" => 0})

    Enum.reduce(20..last//10, runtime, fn _now, runtime ->
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{})
      runtime
    end)
  end

  # `n` cycles of 10 ms, and when `slow` ran in them.
  defp slow_runs(runtime, n) do
    Enum.reduce(1..n, {runtime, []}, fn _, {runtime, ats} ->
      {runtime, _, events} = Runtime.cycle(runtime, 10, %{})
      {runtime, ats ++ for({:ran, "slow", "m2", at} <- events, do: at)}
    end)
  end

  defp accepted(runtime, candidate) do
    assert {:ok, edit, forecast} = Edit.accept(runtime, candidate)
    {edit, forecast}
  end

  # A value the type checker cannot see through, so that a host's mistake is passed as the
  # host would pass it, as runtime_test.exs passes its own.
  defp opaque(value), do: Process.get(:__opaque_to_the_type_checker__, value)

  defp message(fun) do
    fun.()
    flunk("no ArgumentError")
  rescue
    error in ArgumentError -> error.message
  end

  describe "accept's host mistakes, in the order it checks them" do
    test "a runtime that is no resource, with the runtime's own message" do
      assert_raise ArgumentError,
                   "expected a %Logex.Runtime{} from Logex.Runtime.start/1, got: :nope",
                   fn -> Edit.accept(opaque(:nope), plant()) end

      # The runtime is checked before the candidate.
      assert_raise ArgumentError, ~r/^expected a %Logex.Runtime{}/, fn ->
        Edit.accept(opaque(:nope), opaque(:nope))
      end
    end

    test "a step's time that is no non-negative integer of milliseconds, in " <>
           "Logex.Runtime.cycle/3's words (decision 139)" do
      for bad <- [-1, 1.5, :soon] do
        assert_raise ArgumentError,
                     "elapsed_ms must be a non-negative integer of milliseconds, got: " <>
                       inspect(bad),
                     fn -> Edit.accept(running(10), plant(), opaque(bad)) end
      end

      # After the runtime, and before the candidate.
      assert_raise ArgumentError, ~r/^expected a %Logex.Runtime{}/, fn ->
        Edit.accept(opaque(:nope), plant(), opaque(-1))
      end

      assert_raise ArgumentError, ~r/^elapsed_ms must be/, fn ->
        Edit.accept(running(10), opaque(:nope), opaque(-1))
      end
    end

    test "a candidate that is no configuration, with start/1's own message" do
      assert_raise ArgumentError,
                   "expected a %Logex.Configuration{} from Logex.Configuration.new!/1, " <>
                     "got: :nope",
                   fn -> Edit.accept(running(10), opaque(:nope)) end
    end

    test "a candidate check/1 refuses, raised as start/1 raises it (decision 63)" do
      runtime = running(10)
      config = plant()

      # A diagnostic a text could make: every one, a line each, as Diagnostic.format/1
      # gives it.
      bad = %{
        config
        | instances: [%{hd(config.instances) | task: "medium"} | tl(config.instances)]
      }

      assert [%Diagnostic{} | _] = diagnostics = Configuration.check(bad)
      expected = Enum.map_join(diagnostics, "\n", &Diagnostic.format/1)
      assert message(fn -> Edit.accept(runtime, opaque(bad)) end) == expected
      assert message(fn -> Runtime.start(opaque(bad)) end) == expected

      # A host mistake no text can make, check/1's own raise.
      nameless = %{config | name: 7}
      expected = message(fn -> Runtime.start(opaque(nameless)) end)
      assert expected =~ "name"
      assert message(fn -> Edit.accept(runtime, opaque(nameless)) end) == expected

      # The candidate is checked before its name.
      assert message(fn -> Edit.accept(runtime, opaque(%{bad | name: "pump_house"})) end) =~
               "medium"
    end

    test "a candidate with another name" do
      assert {:ok, other} = Configuration.compile("pump_house", plant_text(), programs())

      assert_raise ArgumentError,
                   "the candidate is `pump_house`, but the running configuration is " <>
                     "`plant`: an edit keeps the configuration's name",
                   fn -> Edit.accept(running(10), other) end
    end
  end

  describe "a step's host mistakes, in the order it checks them" do
    test "something other than an edit, a lone instance's among them" do
      runtime = running(10)

      assert_raise ArgumentError,
                   "expected a %Logex.Configuration.Edit{} from " <>
                     "Logex.Configuration.Edit.accept/2, got: :nope",
                   fn -> Edit.cancel(opaque(:nope), runtime) end

      {:ok, program} = Logex.compile(@snapshot_ld, name: "snapshot")
      {:ok, lone, _} = Logex.Edit.accept(program, program, Runtime.instance(program))

      assert_raise ArgumentError, ~r/^expected a %Logex.Configuration.Edit{} .*got: /, fn ->
        Edit.cancel(opaque(lone), runtime)
      end

      for call <- [&Edit.running/1, &Edit.stage/1] do
        assert_raise ArgumentError, ~r/^expected a %Logex.Configuration.Edit{}/, fn ->
          call.(opaque(lone))
        end
      end

      # And Logex.Edit refuses a configuration's edit with its own message.
      {edit, _} = accepted(runtime, plant())

      assert_raise ArgumentError, ~r/^expected a %Logex.Edit{} from Logex.Edit.accept\/3/, fn ->
        Logex.Edit.cancel(opaque(edit), Runtime.instance(program))
      end

      # The edit is checked before the runtime.
      assert_raise ArgumentError, ~r/^expected a %Logex.Configuration.Edit{}/, fn ->
        Edit.cancel(opaque(:nope), opaque(:nope))
      end
    end

    test "a runtime that is no resource, with the runtime's own message" do
      {edit, _} = accepted(running(10), plant())

      assert_raise ArgumentError,
                   "expected a %Logex.Runtime{} from Logex.Runtime.start/1, got: :nope",
                   fn -> Edit.cancel(edit, opaque(:nope)) end
    end

    test "a step's time that is no non-negative integer of milliseconds, test's and " <>
           "untest's, after the runtime and before the generation (decision 139)" do
      runtime = running(10)
      {edit, _} = accepted(runtime, plant())

      assert_raise ArgumentError,
                   "elapsed_ms must be a non-negative integer of milliseconds, got: -1",
                   fn -> Edit.test(edit, runtime, opaque(-1)) end

      {tested, testing, _} = Edit.test(edit, runtime)

      assert_raise ArgumentError,
                   "elapsed_ms must be a non-negative integer of milliseconds, got: :soon",
                   fn -> Edit.untest(tested, testing, opaque(:soon)) end

      assert_raise ArgumentError, ~r/^expected a %Logex.Runtime{}/, fn ->
        Edit.test(edit, opaque(:nope), opaque(-1))
      end

      assert_raise ArgumentError, ~r/^elapsed_ms must be/, fn ->
        Edit.untest(tested, runtime, opaque(-1))
      end

      # Test and untest each check the step's time before the generation: on an edit
      # that has ended, the time is told first.
      {_assembled, ended, _} = Edit.assemble(tested, testing)

      assert_raise ArgumentError, ~r/^this edit expects the resource at generation 0/, fn ->
        Edit.test(edit, ended)
      end

      assert_raise ArgumentError,
                   "elapsed_ms must be a non-negative integer of milliseconds, got: -1",
                   fn -> Edit.test(edit, ended, opaque(-1)) end

      assert_raise ArgumentError, ~r/^this edit expects the resource at generation 1/, fn ->
        Edit.untest(tested, ended)
      end

      assert_raise ArgumentError,
                   "elapsed_ms must be a non-negative integer of milliseconds, got: -1",
                   fn -> Edit.untest(tested, ended, opaque(-1)) end
    end

    test "an edit that has ended: the generation has moved (decisions 60 and 64)" do
      runtime = running(10)
      {edit, _} = accepted(runtime, plant())
      {_original, later, []} = Edit.cancel(edit, runtime)

      assert_raise ArgumentError,
                   "this edit expects the resource at generation 0, but it is at generation " <>
                     "1: the edit has ended, or another edit has stepped since",
                   fn -> Edit.cancel(edit, later) end

      # Of two edits accepted at once, the second is refused once the first has stepped.
      {first, _} = accepted(later, plant())
      {second, _} = accepted(later, plant())
      {_original, after_first, []} = Edit.cancel(first, later)

      assert_raise ArgumentError, ~r/generation 1, but it is at generation 2/, fn ->
        Edit.cancel(second, after_first)
      end
    end

    test "a resource that runs another configuration than the edit's" do
      {edit, _} = accepted(running(10), plant())
      other = plant(String.replace(plant_text(), "interval 50", "interval 40"))

      assert_raise ArgumentError,
                   "this edit is of another configuration than the one the resource runs: " <>
                     "accept the candidate against this resource",
                   fn -> Edit.cancel(edit, Runtime.start(other)) end

      # The generation is checked first: one moved on, whatever it runs, is that.
      {stepped, _} = accepted(Runtime.start(other), other)
      {_original, moved, []} = Edit.cancel(stepped, Runtime.start(other))

      assert_raise ArgumentError, ~r/^this edit expects the resource at generation 0/, fn ->
        Edit.cancel(edit, moved)
      end
    end
  end

  describe "accept refuses what may change only with a restart" do
    test "each of the configuration's own, from source: in line order, in the candidate's " <>
           "file" do
      original =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool\n",
          "var_global k2_at_trip bool\nvar_global spare bool\n"
        )

      text =
        original
        |> String.replace(
          "task trip single estop priority 0",
          "task trip single estop interval 20 priority 0\ntask extra interval 5 priority 3"
        )
        |> String.replace(
          "var_global sp_2       dint at drive.q.1",
          "var_global sp_2       dint at drive.q.2"
        )
        |> String.replace("var_global lamp_2     bool at panel.q.3\n", "")
        |> String.replace("  m2.run_lamp lamp_2\n", "")
        |> String.replace("var_global k1_at_trip bool", "var_global k1_at_trip bool at panel.q.9")
        |> String.replace("var_global spare bool", "var_global spare dint")
        |> String.replace("program m2 motor with slow", "program m2 motor with fast")

      candidate = %{plant(text) | file: "candidate.logex"}
      assert {:error, diagnostics} = Edit.accept(running(10, plant(original)), candidate)

      assert Enum.map(diagnostics, &{&1.stage, &1.file, &1.line, &1.message}) == [
               {:edit, "candidate.logex", line(text, "task trip"),
                "task `trip` has a single, and its interval is added: an event task's " <>
                  "interval is added or removed only with a restart"},
               {:edit, "candidate.logex", line(text, "task extra"),
                "task `extra` is added: a task is added only with a restart"},
               {:edit, "candidate.logex", line(text, "var_global sp_2"),
                "`sp_2` is at `drive.q.1` in the running configuration and at `drive.q.2` " <>
                  "in the candidate: located I/O changes only with a restart"},
               {:edit, "candidate.logex", line(text, "var_global k1_at_trip"),
                "`k1_at_trip` has no location in the running configuration and is at " <>
                  "`panel.q.9` in the candidate: located I/O changes only with a restart"},
               {:edit, "candidate.logex", line(text, "var_global spare"),
                "`spare` is a bool global in the running configuration and a dint in the " <>
                  "candidate: a global's type changes only with a restart"},
               {:edit, "candidate.logex", line(text, "program m2"),
                "`m2` runs with `slow` in the running configuration and with `fast` in the " <>
                  "candidate: an instance moves to another task only with a restart"},
               {:edit, "candidate.logex", nil,
                "`lamp_2` at `panel.q.3` (line 17 of the running configuration) is removed: " <>
                  "located I/O changes only with a restart"}
             ]
    end

    test "in line order however the candidate's text orders its elements, globals before " <>
           "tasks among them" do
      tasks =
        "task fast interval 10 priority 1\ntask slow interval 50 priority 2\n" <>
          "task trip single estop priority 0\n"

      text =
        plant_text()
        |> String.replace(tasks <> "\n", "")
        |> String.replace(
          "var_global sp_2       dint at drive.q.1",
          "var_global sp_2       dint at drive.q.2"
        )
        |> String.replace(
          "\nprogram m1 motor",
          "\n" <> tasks <> "task extra interval 5 priority 3\n\nprogram m1 motor",
          global: false
        )

      assert line(text, "var_global sp_2") < line(text, "task extra")
      assert {:error, diagnostics} = Edit.accept(running(10), plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {line(text, "var_global sp_2"),
                "`sp_2` is at `drive.q.1` in the running configuration and at `drive.q.2` " <>
                  "in the candidate: located I/O changes only with a restart"},
               {line(text, "task extra"),
                "task `extra` is added: a task is added only with a restart"}
             ]
    end

    test "a task's single changed, a task removed, and an instance moved to no task, from " <>
           "source" do
      text =
        plant_text()
        |> String.replace(
          "task trip single estop priority 0",
          "task trip single pb_reset priority 0"
        )
        |> String.replace("task slow interval 50 priority 2\n", "")
        |> String.replace("program m2 motor with slow", "program m2 motor")

      assert {:error, diagnostics} = Edit.accept(running(10), plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {line(text, "task trip"),
                "task `trip`'s single changes from `estop` to `pb_reset`: a task's single " <>
                  "changes only with a restart"},
               {line(text, "program m2"),
                "`m2` runs with `slow` in the running configuration and with no task in the " <>
                  "candidate: an instance moves to another task only with a restart"},
               {nil,
                "task `slow` (line 3 of the running configuration) is removed: a task is " <>
                  "removed only with a restart"}
             ]
    end

    test "the elements only the running configuration has: its tasks, then its located " <>
           "globals, each in its order there, whatever their lines" do
      # The running configuration declares `lamp_2` on its first line, before any task.
      original =
        "var_global lamp_2     bool at panel.q.3\n" <>
          String.replace(plant_text(), "var_global lamp_2     bool at panel.q.3\n", "")

      text =
        plant_text()
        |> String.replace("var_global lamp_2     bool at panel.q.3\n", "")
        |> String.replace("  m2.run_lamp lamp_2\n", "")
        |> String.replace("task slow interval 50 priority 2\n", "")
        |> String.replace("program m2 motor with slow", "program m2 motor with fast")
        |> String.replace("var_global sp_2       dint at drive.q.1\n", "")
        |> String.replace("  m2.speed_sp sp_2\n", "")

      runtime = running(10, plant(original))
      assert {:error, diagnostics} = Edit.accept(runtime, plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {line(text, "program m2"),
                "`m2` runs with `slow` in the running configuration and with `fast` in the " <>
                  "candidate: an instance moves to another task only with a restart"},
               {nil,
                "task `slow` (line #{line(original, "task slow")} of the running " <>
                  "configuration) is removed: a task is removed only with a restart"},
               {nil,
                "`lamp_2` at `panel.q.3` (line 1 of the running configuration) is removed: " <>
                  "located I/O changes only with a restart"},
               {nil,
                "`sp_2` at `drive.q.1` (line #{line(original, "var_global sp_2")} of the " <>
                  "running configuration) is removed: located I/O changes only with a restart"}
             ]
    end

    test "each, from Elixir data: no line, in the candidate's order, a removed element last" do
      {:ok, relay} =
        Logex.compile("var_input in bool\nvar_output out bool\nxic in ote out", name: "relay")

      global = &%Configuration.Global{name: &1, type: &2, at: &3}
      task = &%Configuration.Task{name: &1, interval: &2, single: &3, priority: 1}

      config = fn tasks, globals, instances ->
        Configuration.new!(
          name: "plant",
          programs: [relay],
          tasks: tasks,
          globals: globals,
          instances: instances,
          connections: [
            %Configuration.Connection{instance: "r", member: "in", to: "x"},
            %Configuration.Connection{instance: "r", member: "out", to: "y"}
          ]
        )
      end

      original =
        config.(
          [
            task.("t", 10, nil),
            task.("e", nil, "x"),
            task.("both", 10, "x"),
            task.("gone", 10, nil)
          ],
          [
            global.("x", :bool, "p.i.0"),
            global.("y", :bool, "p.q.0"),
            global.("g", :bool, "p.q.1"),
            global.("h", :bool, nil),
            global.("l", :bool, "p.q.2")
          ],
          [%Configuration.Instance{name: "r", type: "relay", task: "t"}]
        )

      candidate =
        config.(
          [
            task.("t", 10, nil),
            task.("e", 15, nil),
            task.("both", nil, "x"),
            task.("new", 5, nil)
          ],
          [
            global.("x", :bool, "p.i.0"),
            global.("y", :bool, "p.q.0"),
            global.("g", :bool, nil),
            global.("h", :dint, nil),
            global.("z", :bool, "p.q.3")
          ],
          [%Configuration.Instance{name: "r", type: "relay", task: nil}]
        )

      assert {:error, diagnostics} = Edit.accept(Runtime.start(original), candidate)

      assert Enum.map(diagnostics, &{&1.line, &1.file, &1.message}) == [
               {nil, nil,
                "task `e`'s single changes from `x` to none: a task's single changes only " <>
                  "with a restart"},
               {nil, nil,
                "task `both` has a single, and its interval is removed: an event task's " <>
                  "interval is added or removed only with a restart"},
               {nil, nil, "task `new` is added: a task is added only with a restart"},
               {nil, nil,
                "`g` is at `p.q.1` in the running configuration and has no location in the " <>
                  "candidate: located I/O changes only with a restart"},
               {nil, nil,
                "`h` is a bool global in the running configuration and a dint in the " <>
                  "candidate: a global's type changes only with a restart"},
               {nil, nil, "`z` at `p.q.3` is added: located I/O changes only with a restart"},
               {nil, nil,
                "`r` runs with `t` in the running configuration and with no task in the " <>
                  "candidate: an instance moves to another task only with a restart"},
               {nil, nil, "task `gone` is removed: a task is removed only with a restart"},
               {nil, nil, "`l` at `p.q.2` is removed: located I/O changes only with a restart"}
             ]
    end

    @tag :tmp_dir
    test "a program type's own refusal, once a type, in its own file and at its line, after " <>
           "the configuration's (fix F15)",
         %{tmp_dir: dir} do
      files = %{"seal.ld" => seal_ld(), "motor.ld" => motor_ld(), "snapshot.ld" => @snapshot_ld}

      for {name, text} <- Map.put(files, "plant.logex", plant_text()),
          do: File.write!(Path.join(dir, name), text)

      assert {:ok, original} = Configuration.compile_file(Path.join(dir, "plant.logex"))

      motor =
        motor_ld()
        |> String.replace("var_output running_ms dint", "var_output running_ms bool")
        |> String.replace("xic motor move t1.acc running_ms", "xic motor ote running_ms")

      text =
        String.replace(
          plant_text(),
          "task trip single estop priority 0",
          "task trip single estop priority 0\ntask extra interval 5 priority 3"
        )

      next = Path.join(dir, "next")
      File.mkdir_p!(next)

      for {name, t} <- %{files | "motor.ld" => motor} |> Map.put("plant.logex", text),
          do: File.write!(Path.join(next, name), t)

      assert {:ok, candidate} = Configuration.compile_file(Path.join(next, "plant.logex"))

      assert {:error, diagnostics} = Edit.accept(Runtime.start(original), candidate)

      assert Enum.map(
               diagnostics,
               &{Path.basename(&1.file), Path.basename(Path.dirname(&1.file)), &1.line,
                &1.message}
             ) == [
               {"plant.logex", "next", 5,
                "task `extra` is added: a task is added only with a restart"},
               {"motor.ld", "next", line(motor, "var_output running_ms"),
                "`running_ms` is a dint in the running program and a bool in the candidate: " <>
                  "a tag's type changes only with a restart"}
             ]
    end

    test "a retyped instance is a remove plus an add, and may run on another task " <>
           "(decisions 43 and 61); a candidate's warnings stop nothing" do
      text =
        plant_text()
        |> String.replace("program snap snapshot with trip", "program snap motor with fast")
        |> String.replace(~r/  snap\..*\n/, "")
        |> Kernel.<>("  snap.start 0\n  snap.stop 0\n  snap.overtemp 0\n  snap.reset 0\n")

      candidate = plant(text)
      assert candidate.warnings != []
      {_edit, forecast} = accepted(running(10), candidate)
      assert {:instance_stopped, "snap", "snapshot"} in forecast
      assert {:instance_added, "snap", "motor"} in forecast

      # A program type no instance runs as that type in both is neither planned nor
      # checked: here the candidate's snapshot, which no instance runs, retypes a tag.
      snapshot =
        @snapshot_ld
        |> String.replace("var_output a_was bool", "var_output a_was dint\nvar_output a2 bool")
        |> String.replace("xic a ote a_was", "xic a ote a2")

      {:ok, retyped} = Logex.compile(snapshot, name: "snapshot")

      {_edit, ^forecast} =
        accepted(running(10), plant(text, %{programs() | "snapshot" => retyped}))
    end
  end

  describe "the forecast, the report a test taken now gives" do
    test "a kept instance moves by its type's one plan, its reports by path" do
      motor = String.replace(motor_ld(), "ton t1 5000", "ton t1 6000")
      {_edit, forecast} = accepted(running(100), plant(plant_text(), programs(motor)))
      assert {:preset, "m1.t1", {5000, 6000}} in forecast
      assert {:preset, "m2.t1", {5000, 6000}} in forecast
      assert forecast == Enum.sort(forecast)
      assert Enum.filter(forecast, &match?({:preset, _, _}, &1)) |> length() == 2
    end

    # Decision 715: both kinds of edit give what a switch starts as a host is given it.
    test "an array a kept instance's block gains, and one inside a map a switch starts, " <>
           "are lists" do
      {edit, forecast} = accepted(Runtime.start(boxed("")), boxed("var lim int[2] 3 4\n"))

      assert Enum.filter(forecast, &match?({:added, _, _}, &1)) == [
               {:added, "m1.one.inner.lim", [3, 4]}
             ]

      {_edit, _runtime, report} = Edit.test(edit, Runtime.start(boxed("")))
      assert report == forecast
    end

    test "a function block type changed for the whole configuration moves each instance by " <>
           "its path (decision 31)" do
      seal = String.replace(seal_ld(), "var_output run bool", "var_output run bool\nvar n dint 7")
      {_edit, forecast} = accepted(running(60), plant(plant_text(), programs(motor_ld(), seal)))
      assert {:added, "m1.s1.n", 7} in forecast
      assert {:added, "m2.s1.n", 7} in forecast
    end

    test "a var_external is merged in by the program stopped's, and no start rule starts the " <>
           "started program's (decision 45)" do
      runtime = running(20)

      # `estop` made each motor's own `var`: merged in at the global's value, so nothing
      # starts it.
      own = String.replace(motor_ld(), "var_external estop bool", "var estop bool 1")
      {_edit, forecast} = accepted(runtime, plant(plant_text(), programs(own)))
      refute Enum.any?(forecast, &match?({kind, "m" <> _, _} when kind != :left, &1))

      # A var_external added, bound to a global the edit adds: the global starts, and no
      # tag of the instance does.
      motor =
        String.replace(
          motor_ld(),
          "var_external estop bool",
          "var_external estop bool\nvar_external alarm bool"
        )

      text =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool",
          "var_global k2_at_trip bool\nvar_global alarm bool 1"
        )

      {_edit, forecast} = accepted(runtime, plant(text, programs(motor)))
      assert {:added, "alarm", 1} in forecast
      refute Enum.any?(forecast, &match?({kind, "m1.alarm", _} when kind != :joined, &1))
      refute Enum.any?(forecast, &match?({kind, "m2.alarm", _} when kind != :joined, &1))

      # A `var` with an initial value made a var_external: no changed initial value, since
      # its value is the global's.
      original = plant(plant_text(), programs(own))
      {_edit, forecast} = accepted(Runtime.start(original), plant())
      refute Enum.any?(forecast, &match?({:initial_changed, _, _}, &1))
    end

    test "an instance added is started, and one removed is stopped (decision 43)" do
      text =
        plant_text()
        |> String.replace(~r/program snap snapshot with trip\n(  snap\..*\n)+/, "")
        |> Kernel.<>(
          "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n"
        )

      {_edit, forecast} = accepted(running(10), plant(text))
      assert {:instance_added, "m3", "motor"} in forecast
      assert {:instance_stopped, "snap", "snapshot"} in forecast
    end

    test "a global added starts at its initial value, a kept one whose initial value changed " <>
           "is reported, and one removed is kept, unreported (decision 44)" do
      text =
        plant_text()
        |> String.replace(
          "var_global k2_at_trip bool",
          "var_global alarm bool 1\nvar_global level dint 42"
        )
        |> String.replace("  snap.b_was k2_at_trip\n", "")
        |> String.replace("var_global k1_at_trip bool", "var_global k1_at_trip bool 1")

      {_edit, forecast} = accepted(running(10), plant(text))
      assert {:added, "alarm", 1} in forecast
      assert {:added, "level", 42} in forecast
      assert {:initial_changed, "k1_at_trip", {0, 1}} in forecast
      refute Enum.any?(forecast, &match?({_, "k2_at_trip", _}, &1))
    end

    test "a changed interval makes the task next due at min(next_due, now + new interval) " <>
           "(decision 40)" do
      # `slow` ran at 0, next due at 50; now is 10.
      runtime = running(10)
      shorter = plant(String.replace(plant_text(), "interval 50", "interval 20"))
      {_edit, forecast} = accepted(runtime, shorter)
      assert {:interval, "slow", {50, 20}} in forecast
      assert {:next_due, "slow", {50, 30}} in forecast

      longer = plant(String.replace(plant_text(), "interval 50", "interval 200"))
      {_edit, forecast} = accepted(runtime, longer)
      assert {:interval, "slow", {50, 200}} in forecast
      refute Enum.any?(forecast, &match?({:next_due, _, _}, &1))

      # An event task with an interval changes it by the same rule, its trigger kept.
      both =
        String.replace(
          plant_text(),
          "task trip single estop priority 0",
          "task trip single estop interval 30 priority 0"
        )

      runtime = running(10, plant(both))

      {_edit, forecast} =
        accepted(runtime, plant(String.replace(both, "interval 30", "interval 5")))

      assert {:interval, "trip", {30, 5}} in forecast
      assert {:next_due, "trip", {30, 15}} in forecast
    end
  end

  describe "cancel from accept (decision 64)" do
    test "ends the edit with nothing changed but the generation, and reports nothing" do
      runtime = running(10)
      original = plant()

      {edit, _forecast} =
        accepted(runtime, plant(String.replace(plant_text(), "interval 50", "interval 20")))

      assert Edit.stage(edit) == :accepted
      assert Edit.running(edit) == original
      {kept, later, report} = Edit.cancel(edit, runtime)
      assert {kept, report} == {original, []}
      assert later.generation == runtime.generation + 1
      assert %{later | generation: runtime.generation} == runtime

      assert Runtime.cycle(later, 10, %{}) |> elem(1) ==
               Runtime.cycle(runtime, 10, %{}) |> elem(1)
    end
  end

  # The resource looked into on purpose, as scheduler_test.exs's decision-49 test looks:
  # which instances' states hold `name`.
  defp holding(%Runtime{instances: instances}, name),
    do: for({instance, state} <- instances, Map.has_key?(state.env, name), do: instance)

  # A timer's `last`, internal to it, which no access path reads.
  defp last_of(%Runtime{instances: instances}, name), do: instances[name].env["t1"]["last"]

  defp cycles(runtime, n, inputs \\ %{}) do
    Enum.reduce(1..n, {runtime, nil}, fn _, {runtime, _} ->
      {runtime, outputs, _} = Runtime.cycle(runtime, 10, inputs)
      {runtime, outputs}
    end)
  end

  defp without_m2(text \\ plant_text()),
    do: String.replace(text, ~r/program m2 motor with slow\n(  m2\..*\n)+/, "")

  describe "the steps, at the wrong stage" do
    test "each is refused in OE-1's words" do
      runtime = running(10)

      {edit, _} =
        accepted(runtime, plant(String.replace(plant_text(), "interval 50", "interval 20")))

      assert_raise ArgumentError,
                   "untest takes an edit under test, but this one is accepted",
                   fn ->
                     Edit.untest(edit, runtime)
                   end

      assert_raise ArgumentError,
                   "assemble takes an edit under test, but this one is accepted",
                   fn ->
                     Edit.assemble(edit, runtime)
                   end

      {testing, runtime, _} = Edit.test(edit, runtime)

      assert_raise ArgumentError,
                   "test takes an edit accepted or untested, but this one is under test",
                   fn -> Edit.test(testing, runtime) end

      assert_raise ArgumentError,
                   "cancel takes an edit accepted or untested, but this one is under test",
                   fn -> Edit.cancel(testing, runtime) end

      {untested, runtime, _} = Edit.untest(testing, runtime)
      assert Edit.stage(untested) == :untested

      assert_raise ArgumentError,
                   "untest takes an edit under test, but this one is untested",
                   fn ->
                     Edit.untest(untested, runtime)
                   end

      assert_raise ArgumentError,
                   "assemble takes an edit under test, but this one is untested",
                   fn ->
                     Edit.assemble(untested, runtime)
                   end

      # The generation is checked before the stage: an edit stepped past is told so.
      assert_raise ArgumentError, ~r/^this edit expects the resource at generation 1/, fn ->
        Edit.test(testing, runtime)
      end
    end
  end

  describe "test and untest switch the resource between two cycles" do
    test "test runs the candidate from the next cycle, its report the forecast; untest runs " <>
           "the original again; each moves the generation on" do
      runtime = running(100)
      motor = String.replace(motor_ld(), "ton t1 5000", "ton t1 6000")
      candidate = plant(plant_text(), programs(motor))
      {edit, forecast} = accepted(runtime, candidate)
      {edit, tested, report} = Edit.test(edit, runtime)
      assert report == forecast
      assert {Edit.stage(edit), Edit.running(edit)} == {:testing, candidate}
      assert tested.generation == runtime.generation + 1
      assert Runtime.get!(tested, "m1.t1.pre") == 6000
      {tested, _} = cycles(tested, 3)
      assert Runtime.get!(tested, "m1.t1.pre") == 6000

      {edit, untested, report} = Edit.untest(edit, tested)
      assert {:preset, "m1.t1", {6000, 5000}} in report
      assert {Edit.stage(edit), Edit.running(edit)} == {:untested, plant()}
      assert untested.generation == tested.generation + 1
      {untested, _} = cycles(untested, 2)
      assert Runtime.get!(untested, "m2.t1.pre") == 5000
    end

    test "no instance's state holds a var_external after any step (decisions 45 and 49)" do
      runtime = running(40)

      text =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool",
          "var_global k2_at_trip bool\nvar_global alarm bool 1"
        )

      motor =
        String.replace(
          motor_ld(),
          "var_external estop bool",
          "var_external estop bool\nvar_external alarm bool"
        )

      text =
        text <> "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n"

      {edit, _} = accepted(runtime, plant(text, programs(motor)))
      {edit, runtime, _} = Edit.test(edit, runtime)
      assert {holding(runtime, "estop"), holding(runtime, "alarm")} == {[], []}
      {runtime, _} = cycles(runtime, 5)
      assert {holding(runtime, "estop"), holding(runtime, "alarm")} == {[], []}
      {edit, runtime, _} = Edit.untest(edit, runtime)
      assert {holding(runtime, "estop"), holding(runtime, "alarm")} == {[], []}
      {edit, runtime, _} = Edit.test(edit, runtime)
      {_config, runtime, _} = Edit.assemble(edit, runtime)
      assert {holding(runtime, "estop"), holding(runtime, "alarm")} == {[], []}
      assert Runtime.get!(runtime, "m3.alarm") == 1
    end

    test "a var_external the program started does not declare leaves no copy in the state" do
      runtime = running(20)

      motor =
        String.replace(motor_ld(), "var_external estop bool\n", "")
        |> String.replace("xic estop otl fault\n", "")

      {edit, _} = accepted(runtime, plant(plant_text(), programs(motor)))
      {_edit, runtime, _} = Edit.test(edit, runtime)
      assert holding(runtime, "estop") == []
    end

    test "a connection changed is read at its instance's next scan" do
      runtime = running(50)

      {edit, _} =
        accepted(
          runtime,
          plant(String.replace(plant_text(), "  m2.reset    0", "  m2.reset    pb_reset"))
        )

      {_edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _, _} = Runtime.cycle(runtime, 50, %{"pb_reset" => 1})
      assert Runtime.get!(runtime, "m2.reset") == 1
    end

    test "no switch fires an event: a trigger's last sample is kept" do
      runtime = running(10)
      {runtime, _, events} = Runtime.cycle(runtime, 10, %{"estop" => 1})
      assert {:ran, "trip", "snap", 20} in events

      {edit, _} =
        accepted(runtime, plant(String.replace(plant_text(), "interval 50", "interval 20")))

      {_edit, runtime, _} = Edit.test(edit, runtime)
      {_runtime, _, events} = Runtime.cycle(runtime, 10, %{})
      refute Enum.any?(events, &match?({:ran, "trip", _, _}, &1))
    end

    test "decision 40's next due time is the resource's from the switch" do
      runtime = running(10)

      {edit, _} =
        accepted(runtime, plant(String.replace(plant_text(), "interval 50", "interval 20")))

      {edit, runtime, _} = Edit.test(edit, runtime)
      assert Runtime.next_due_in(runtime) == 10
      {runtime, _, events} = Runtime.cycle(runtime, 20, %{})
      assert {:ran, "slow", "m2", 30} in events

      # And back at untest, with the old interval: min(50, 30 + 50) keeps 50.
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:interval, "slow", {20, 50}} in report
      assert {:next_due, "slow", {50, 50}} not in report
      {_runtime, _, events} = Runtime.cycle(runtime, 20, %{})
      assert {:ran, "slow", "m2", 50} in events
    end

    test "decision 40's now is the step's time, the resource's and elapsed_ms since, the " <>
           "resource's own by default (decision 139)" do
      # `slow` ran at 0, next due at 50; the resource is at 10.
      runtime = running(10)
      shorter = plant(String.replace(plant_text(), "interval 50", "interval 20"))

      # 15 ms after the last cycle: min(50, 25 + 20) = 45; 0 by default: 30.
      assert {:ok, _, forecast} = Edit.accept(runtime, shorter, 15)
      assert {:next_due, "slow", {50, 45}} in forecast
      assert {:ok, _, forecast} = Edit.accept(runtime, shorter)
      assert {:next_due, "slow", {50, 30}} in forecast

      # Cut 35 ms after the last cycle, at 45: min(50, 45 + 20) keeps 50, so the next
      # cycle at 50 runs it on time, no period missed; the step moves no clock.
      {edit, _} = accepted(runtime, shorter)
      {edit, runtime, report} = Edit.test(edit, runtime, 35)
      assert {:interval, "slow", {50, 20}} in report
      refute Enum.any?(report, &match?({:next_due, _, _}, &1))
      assert runtime.now == 10
      {runtime, events} = slow_runs(runtime, 4)
      assert events == [50]
      assert Runtime.overlaps(runtime)["slow"] == 0

      # Untested 5 ms after that cycle, at 55, back to 50 ms: min(70, 55 + 50) keeps 70.
      {_edit, runtime, report} = Edit.untest(edit, runtime, 5)
      assert {:interval, "slow", {20, 50}} in report
      refute Enum.any?(report, &match?({:next_due, _, _}, &1))
      assert {_runtime, [70, 120]} = slow_runs(runtime, 7)

      # Untest's own time: lengthened to 200 ms and run at 50, `slow` is next due at 250;
      # untested 30 ms after that cycle, at 80, back to 50 ms: min(250, 80 + 50) = 130,
      # where the resource's own 50 would give 100.
      longer = plant(String.replace(plant_text(), "interval 50", "interval 200"))
      {edit, _} = accepted(running(10), longer)
      {edit, runtime, _} = Edit.test(edit, running(10))
      {runtime, [50]} = slow_runs(runtime, 4)
      {_edit, runtime, report} = Edit.untest(edit, runtime, 30)
      assert {:next_due, "slow", {250, 130}} in report
      assert {_runtime, [130]} = slow_runs(runtime, 8)
    end

    test "only the first test starts again a tag the candidate adds" do
      runtime = running(10)

      motor =
        String.replace(motor_ld(), "var halt bool", "var halt bool\nvar kept dint 5") <>
          "xic motor move 9 kept\n"

      {edit, forecast} = accepted(runtime, plant(plant_text(), programs(motor)))
      assert {:added, "m1.kept", 5} in forecast
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = cycles(runtime, 1)
      assert Runtime.get!(runtime, "m1.kept") == 9
      {edit, runtime, _} = Edit.untest(edit, runtime)
      {_edit, runtime, report} = Edit.test(edit, runtime)
      refute Enum.any?(report, &match?({:added, "m1.kept", _}, &1))
      assert Runtime.get!(runtime, "m1.kept") == 9
    end
  end

  describe "the resource's clock (decision 56)" do
    test "a switch gives each kept instance the resource's now, and a timer resumes from it" do
      # `m2`, on the 50 ms task, scans at 0 and 50; the candidate takes its timer's rung
      # out, and the untest gives it back at 130 ms, `m2` last scanned at 100.
      runtime = running(70)
      assert runtime.instances["m2"].now == 50
      motor = String.replace(motor_ld(), "xic motor ton t1 5000\n", "")
      {edit, _} = accepted(runtime, plant(plant_text(), programs(motor)))
      {edit, runtime, _} = Edit.test(edit, runtime)
      assert runtime.instances["m2"].now == 70
      {runtime, _} = cycles(runtime, 6)
      assert runtime.instances["m2"].now == 100
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      # The candidate held `m2` from the test at 70 ms: 130 - 70, none caught up. Since
      # decision 339 the 20 ms the original held it from its last scan at 50 to the test
      # are the original's and caught up, where until then the resume took them, 80 ms.
      assert {:resumed, "m2.t1", 60} in report
      assert runtime.instances["m2"].now == 130
      assert Runtime.get!(runtime, "m2.t1.acc") == 50
      {runtime, _} = cycles(runtime, 2)
      assert Runtime.get!(runtime, "m2.t1.acc") == 50 + 20 + 20
    end

    test "after a cycle that does not scan it, an untest keeps the test's resume, the " <>
           "candidate's hold counted (decisions 339 and 345; fix F11 within no time)" do
      # First an edit that takes the timer's rung out, assembled at 60 ms: `m2.t1` frozen,
      # timing, its `last` the 50 ms of `m2`'s last scan.
      runtime = running(60)

      no_timer =
        plant(plant_text(), programs(String.replace(motor_ld(), "xic motor ton t1 5000\n", "")))

      {edit, _} = accepted(runtime, no_timer)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {_config, runtime, _} = Edit.assemble(edit, runtime)
      assert last_of(runtime, "m2") == 50

      # Then one that gives it back, tested at once, and untested at 90 ms, `m2` not
      # scanned between. Until decision 339 the untest gave the test's resume back, as
      # fix F11 gives one back with no scan between, `{:resume_undone, "m2.t1", 10}` and
      # `last` 50; since it, the candidate, which runs `t1`, held `m2` from 60 to 90, so
      # that time is `t1`'s and the resume stands, as decision 345 took it.
      {edit, _} = accepted(runtime, plant())
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert {:resumed, "m2.t1", 10} in report
      {runtime, _} = cycles(runtime, 3)
      assert runtime.instances["m2"].switched
      {edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:resume_undone, _, _}, &1))
      assert last_of(runtime, "m2") == 60

      # Tested again at 100, the original, which does not run `t1`, having held `m2` from
      # 90 and scanned it at 100: resumed by those 10 ms alone, and the candidate's scan at
      # 150 counts its own 30 ms, 60 to 90, and its 50 since 100, none of the original's.
      {runtime, _} = cycles(runtime, 1)
      refute runtime.instances["m2"].switched
      acc = Runtime.get!(runtime, "m2.t1.acc")
      {_edit, runtime, report} = Edit.test(edit, runtime)
      assert {:resumed, "m2.t1", 10} in report
      assert last_of(runtime, "m2") == 70
      {runtime, _} = cycles(runtime, 5)
      assert Runtime.get!(runtime, "m2.t1.acc") == acc + 30 + 50
    end
  end

  describe "a timer's time runs only while a program that runs it holds the instance " <>
             "(decisions 339 to 341)" do
    test "a test and an untest at once give the instance back to the original, which " <>
           "holds it on from before the test" do
      # An edit that takes `t1`'s rung out, assembled at 60 ms: `m2.t1` frozen, timing,
      # its `last` the 50 ms of `m2`'s last scan.
      runtime = running(60)

      no_timer =
        plant(plant_text(), programs(String.replace(motor_ld(), "xic motor ton t1 5000\n", "")))

      {edit, _} = accepted(runtime, no_timer)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {_config, runtime, _} = Edit.assemble(edit, runtime)

      # One that gives it back, tested and untested at once: the candidate held `m2` for no
      # time, so the untest gives the test's resume back (fix F11).
      {edit, _} = accepted(runtime, plant())
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert {:resumed, "m2.t1", 10} in report
      {edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:resume_undone, "m2.t1", 10} in report
      assert last_of(runtime, "m2") == 50

      # Tested again at 90, `m2` unscanned since: the original, which does not run `t1`, has
      # held it since before the edit, so the resume takes all 40 ms since `t1` last ran,
      # not only the 30 since the untest.
      {runtime, _} = cycles(runtime, 3)
      {_edit, runtime, report} = Edit.test(edit, runtime)
      assert {:resumed, "m2.t1", 40} in report
      assert last_of(runtime, "m2") == 90
      acc = Runtime.get!(runtime, "m2.t1.acc")
      {runtime, _} = cycles(runtime, 1)
      assert Runtime.get!(runtime, "m2.t1.acc") == acc + 10
    end

    # Decision 139 beside decision 339, as decision 343 took it: a step given
    # `elapsed_ms` is taken at the resource's `now`, its last cycle's, for who holds the
    # instance and for what is set aside, as decision 56 takes a switch's clock, so the
    # time from that cycle to the step goes to the program the step leaves holding it,
    # never moving a timer's `last` past its instance's `now` (decision 188), as Logix's
    # switch is taken at a program scan's time.
    @oiled_every_10 """
    task oiler interval 10 priority 1
    var_global run bool at panel.i.1
    program c1 conveyor with oiler
      c1.run run
    """

    defp oiled(conveyor, name) do
      {:ok, program} = Logex.compile(conveyor, name: name)
      line = String.replace(@oiled_every_10, "conveyor", name)
      assert {:ok, config} = Configuration.compile("line", line, %{name => program})
      config
    end

    defp oiled_at_ten do
      timing = "var_input run bool\nvar lube rto\n\nxic run rto lube 100000\n"
      runtime = Runtime.start(oiled(timing, "conveyor"))
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{"run" => 1})
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"run" => 1})
      assert %{"acc" => 10, "last" => 10} = runtime.instances["c1"].env["lube"]
      runtime
    end

    defp lube_of(runtime), do: runtime.instances["c1"].env["lube"]

    test "a step given elapsed_ms switches at the resource's now (decision 343)" do
      no_timer = oiled("var_input run bool\nvar lube rto\n\n", "conveyor")

      # Tested 3 ms and untested 8 ms after the cycle at 10, no cycle between: both
      # switches at 10, so nothing is resumed and the original's next run at 20 counts all
      # 10 ms, the candidate's 5 from 13 to 18 among them, where counting from each step's
      # own time would give 15.
      runtime = oiled_at_ten()
      {:ok, edit, _} = Edit.accept(runtime, no_timer, 3)
      {edit, runtime, report} = Edit.test(edit, runtime, 3)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))
      {_edit, runtime, report} = Edit.untest(edit, runtime, 8)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"run" => 1})
      assert %{"acc" => 20, "last" => 20} = lube_of(runtime)

      # Tested at 10, the candidate's cycle at 20, untested 7 ms on: resumed by the 10 ms
      # to 20, so the original's run at 30 counts the 10 from 20, the candidate's 7 among
      # them, where counting from the step's own time would give 13.
      runtime = oiled_at_ten()
      {:ok, edit, _} = Edit.accept(runtime, no_timer)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"run" => 1})
      {_edit, runtime, report} = Edit.untest(edit, runtime, 7)
      assert {:resumed, "c1.lube", 10} in report
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"run" => 1})
      assert %{"acc" => 20, "last" => 30} = lube_of(runtime)

      # Set aside by a test 3 ms after the cycle at 10 and brought back 4 ms after the
      # cycle at 60: aside from 10 to 60 by the resource's clock, resumed by those 50 ms,
      # its run at 70 counting the 10 from 60.
      other = oiled("var_input run bool\nvar x bool\n\nxic run ote x\n", "other")
      runtime = oiled_at_ten()
      {:ok, edit, _} = Edit.accept(runtime, other, 3)
      {edit, runtime, _} = Edit.test(edit, runtime, 3)
      runtime = Enum.reduce(1..5, runtime, fn _, rt -> elem(Runtime.cycle(rt, 10, %{}), 0) end)
      {_edit, runtime, report} = Edit.untest(edit, runtime, 4)
      assert {:instance_back, "c1", "conveyor"} in report
      assert {:resumed, "c1.lube", 50} in report
      assert %{"acc" => 10, "last" => 60} = lube_of(runtime)
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"run" => 1})
      assert %{"acc" => 20, "last" => 70} = lube_of(runtime)
    end
  end

  describe "a resume asks who has held the instance since the last switch (decision 336)" do
    @conveyor """
    var_input run bool
    var_output oiled bool
    var lube rto

    xic run rto lube 30
    xic lube.dn ote oiled
    """

    @line """
    task oiler single tick priority 1

    var_global tick bool at panel.i.0
    var_global run bool at panel.i.1
    var_global oil_q bool at panel.q.0

    program c1 conveyor with oiler
      c1.run run
      c1.oiled oil_q
    """

    defp line_with(conveyor) do
      {:ok, program} = Logex.compile(conveyor, name: "conveyor")
      assert {:ok, config} = Configuration.compile("line", @line, %{"conveyor" => program})
      config
    end

    # One cycle of `ms` with `tick` as given, and one at once with it 1, so that `c1`'s
    # event task runs once at the clock's new time.
    defp ticked(runtime, ms) do
      {runtime, _, _} = Runtime.cycle(runtime, ms, %{"tick" => 0})
      {runtime, outputs, [{:ran, "oiler", "c1", _}]} = Runtime.cycle(runtime, 0, %{"tick" => 1})
      {runtime, outputs}
    end

    test "a conveyor's lube timer, tested, untested, 30 ms, and tested and untested at " <>
           "once, finishes on time ({7613, 10, 19})" do
      # The lube `rto` times from 0 under the original, run by `oiler`'s event: 10 ms by 10.
      runtime = Runtime.start(line_with(@conveyor))
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{"run" => 1, "tick" => 1})
      {runtime, _} = ticked(runtime, 10)
      assert %{"acc" => 10, "en" => 1, "last" => 10} = runtime.instances["c1"].env["lube"]

      # A candidate that takes the lube rung out, tested, its scan at once, and untested:
      # nothing is due back, the candidate having held `c1` for no time.
      candidate = line_with(String.replace(@conveyor, "xic run rto lube 30\n", ""))
      {edit, _} = accepted(runtime, candidate)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = ticked(runtime, 0)
      {edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))

      # The original holds `c1` for 30 ms its event task does not run it; tested and
      # untested at once, the timer is given back exactly, the 30 ms the original's.
      {runtime, _, []} = Runtime.cycle(runtime, 30, %{})
      assert runtime.now == 40
      {edit, runtime, _} = Edit.test(edit, runtime)
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))
      assert %{"acc" => 10, "last" => 10} = runtime.instances["c1"].env["lube"]

      # Its next run, at 45 ms, catches up the 35 ms since 10, and the lube is done.
      {runtime, outputs} = ticked(runtime, 5)
      assert Runtime.get!(runtime, "c1.lube.dn") == 1
      assert outputs["oil_q"] == 1
    end

    # Decision 381 (the maintainer, 2026-11-01): the lube `rto`, timing at its last run at
    # 10 and held by its event task from counting the 30 ms since, its preset raised from
    # 30 to 35: the 10 ms it holds and the 30 it catches up reach the new 35, so its next
    # run, the first test cycle that runs it, sets `.dn`, the oiler's lamp on, and the
    # forecast says so; raised to 50 they do not, and it says nothing of `.dn`. Until RV-10
    # neither forecast spoke of it.
    test "a done bit the lube timer's catch-up sets at the first test cycle is forecast" do
      for {preset, forecast, oiled} <- [
            {35, [{:dn_rises, "c1.lube", {10, 35}}, {:preset, "c1.lube", {30, 35}}], 1},
            {50, [{:preset, "c1.lube", {30, 50}}], 0}
          ] do
        runtime = Runtime.start(line_with(@conveyor))
        {runtime, _, _} = Runtime.cycle(runtime, 0, %{"run" => 1, "tick" => 1})
        {runtime, _} = ticked(runtime, 10)
        {runtime, _, []} = Runtime.cycle(runtime, 30, %{})
        assert %{"acc" => 10, "en" => 1, "dn" => 0, "last" => 10} = lube_of(runtime)

        candidate = line_with(String.replace(@conveyor, "rto lube 30", "rto lube #{preset}"))
        {edit, ^forecast} = accepted(runtime, candidate)
        {_edit, runtime, ^forecast} = Edit.test(edit, runtime)

        # The first test cycle that runs `c1`, at 40.
        {runtime, outputs} = ticked(runtime, 0)
        assert lube_of(runtime)["last"] == 40
        assert outputs["oil_q"] == oiled, inspect(preset)
      end
    end

    test "a test and an untest at once, the clock having moved since the last with no " <>
           "scan, take nothing the original held, so its time is caught up" do
      # `m2`, on the 50 ms task, last scanned at 50 with `t1` timing; tested at 60 by a
      # candidate that takes `t1`'s rung out and scans `m2` at 100; the untest at 110
      # resumes `t1` by the 50 ms the candidate held it (decision 339; 60 until then, the
      # resume taking the original's 10 ms from 50 to the test).
      runtime = running(60)
      motor = String.replace(motor_ld(), "xic motor ton t1 5000\n", "")
      {edit, _} = accepted(runtime, plant(plant_text(), programs(motor)))
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = cycles(runtime, 5)
      {edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:resumed, "m2.t1", 50} in report
      assert last_of(runtime, "m2") == 100
      acc = Runtime.get!(runtime, "m2.t1.acc")

      # The original then holds `m2` from 110 to 140, unscanned, which runs `t1`: the test
      # moves nothing, and the untest at once, the candidate having held `m2` for no time,
      # moves nothing either, where until decision 339 the test gave the resume back and
      # the untest gave that back in turn, `t1`'s `last` at 110 after both.
      {runtime, _} = cycles(runtime, 3)
      assert runtime.instances["m2"].switched
      {edit, runtime, report} = Edit.test(edit, runtime)
      refute Enum.any?(report, &match?({:resume_undone, "m2.t1", _}, &1))
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:resumed, "m2.t1", _}, &1))
      assert last_of(runtime, "m2") == 100

      # `m2`'s next scan, at 150, catches up the original's 50 ms, 50 to 60 and 110 to 150.
      {runtime, _} = cycles(runtime, 1)
      assert Runtime.get!(runtime, "m2.t1.acc") == acc + 50
    end

    # Three readings decision 336 left open, M6-9's review's questions 3 to 5, answered by
    # the maintainer on 2026-10-31 as one rule, decisions 339 to 341: a timer's time runs
    # only while a program that runs it holds the instance, and not while it is set
    # aside. Each test pinned the rule as built until then, provisional, and now pins the
    # answer: where the candidate scans between the two switches, where the instance comes
    # back from aside, and where the candidate holds it unscanned.
    @oil "function_block oil\nvar_input go bool\nvar_output d bool\nvar lube rto\n\n" <>
           "xic go rto lube 100000\nxic lube.dn ote d"

    # The lube `rto` at four depths: a tag, an element of an array of timers, a block's
    # timer and a timer in an element of an array of blocks, each with the rung that runs
    # it and its path in a report.
    @depths [
      {"var lube rto\n", "xic run rto lube 100000\n", "lube"},
      {"var lube rto[2]\n", "xic run rto lube[1] 100000\n", "lube[1]"},
      {"var o1 oil\nvar dd bool\n", "cal o1 run dd\n", "o1.lube"},
      {"var o1 oil[2]\nvar dd bool\n", "cal o1[1] run dd\n", "o1[1].lube"}
    ]

    # A block that holds an array of timers, for the deeper arrays decision 340 resumes.
    @oils "function_block oils\nvar_input go bool\nvar_output d bool\nvar lube rto[2]\n\n" <>
            "xic go rto lube[1] 100000\nxic lube[1].dn ote d"

    # Deeper still, each only where the instance comes back from aside: a 2-D array of
    # timers, a block's array of timers and a 2-D array of such blocks.
    @arrays [
      {"var lube rto[2,2]\n", "xic run rto lube[1,0] 100000\n", "lube[1,0]"},
      {"var o2 oils\nvar dd bool\n", "cal o2 run dd\n", "o2.lube[1]"},
      {"var o2 oils[2,2]\nvar dd bool\n", "cal o2[0,1] run dd\n", "o2[0,1].lube[1]"}
    ]

    defp depth_line(conveyor) do
      {:ok, oil} = Logex.compile(@oil, name: "oil")
      {:ok, oils} = Logex.compile(@oils, name: "oils")
      {:ok, program} = Logex.compile(conveyor, name: "conveyor", types: [oil, oils])

      line = String.replace(@line, ~r/^var_global oil_q.*\n|^  c1\.oiled.*\n/m, "")
      assert {:ok, config} = Configuration.compile("line", line, %{"conveyor" => program})
      config
    end

    # The original's lube timing from 0, run at 10 ms by `oiler`'s event, and a candidate
    # that takes its rung out.
    defp lube_at_ten({declared, rung, _path}) do
      original =
        "var_input run bool\nvar zz bool\n" <> declared <> "\n" <> rung <> "xic run ote zz\n"

      runtime = Runtime.start(depth_line(original))
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{"run" => 1, "tick" => 1})
      {runtime, _} = ticked(runtime, 10)
      {runtime, depth_line(String.replace(original, rung, ""))}
    end

    test "after a candidate's scan the resume takes none of the original's hold, at every " <>
           "depth (decision 339)" do
      for {_declared, _rung, path} = depth <- @depths do
        {runtime, candidate} = lube_at_ten(depth)
        {edit, _} = accepted(runtime, candidate)
        {edit, runtime, _} = Edit.test(edit, runtime)
        {runtime, _} = ticked(runtime, 0)
        {edit, runtime, report} = Edit.untest(edit, runtime)
        refute Enum.any?(report, &match?({:resumed, _, _}, &1)), path

        # The original holds `c1` from 10 to 40 unscanned; the second test at 40, the
        # candidate's one scan at 45 and the untest: the resume counts from the second
        # test, the 5 ms the candidate held it, where until decision 339 it counted from
        # the timer's last run at 10, 35 ms.
        {runtime, _, []} = Runtime.cycle(runtime, 30, %{})
        {edit, runtime, _} = Edit.test(edit, runtime)
        {runtime, _} = ticked(runtime, 5)
        {_edit, runtime, report} = Edit.untest(edit, runtime)
        assert {:resumed, "c1." <> path, 5} in report, path
        refute {:resumed, "c1." <> path, 35} in report, path
        assert runtime.now == 45
      end

      # The tag's `acc` at its next run, 5 ms on: 45, the 30 ms the original held caught up
      # with the 5 since the untest, where until decision 339 it was 15, those 30 lost.
      {runtime, candidate} = lube_at_ten(hd(@depths))
      {edit, _} = accepted(runtime, candidate)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = ticked(runtime, 0)
      {edit, runtime, _} = Edit.untest(edit, runtime)
      {runtime, _, []} = Runtime.cycle(runtime, 30, %{})
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = ticked(runtime, 5)
      {_edit, runtime, _} = Edit.untest(edit, runtime)
      assert %{"acc" => 10, "last" => 15} = runtime.instances["c1"].env["lube"]
      {runtime, _} = ticked(runtime, 5)
      assert Runtime.get!(runtime, "c1.lube.acc") == 45
    end

    test "one back from aside takes none of the original's hold before it (decision 340)" do
      other = "var_input run bool\nvar x bool\n\nxic run ote x\n"
      {:ok, program} = Logex.compile(other, name: "other")
      line = String.replace(@line, "conveyor with", "other with")
      line = String.replace(line, ~r/^  c1\.oiled.*\n/m, "")
      {:ok, retyped} = Configuration.compile("line", line, %{"other" => program})

      runtime = Runtime.start(line_with(@conveyor))
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{"run" => 1, "tick" => 1})
      {runtime, _} = ticked(runtime, 10)
      assert %{"acc" => 10, "last" => 10} = runtime.instances["c1"].env["lube"]

      # `c1` retyped, so each test sets the conveyor's instance aside: tested, the other
      # program's scan at once, untested, back from aside with nothing to resume.
      {edit, _} = accepted(runtime, retyped)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = ticked(runtime, 0)
      {edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))

      # The original holds `c1` from 10 to 40 unscanned; set aside at 40 and brought back
      # at once, for no time aside, nothing is resumed, and its next run catches up the 30
      # ms the original held, the lube done at its 30 ms, where until decision 340 it
      # resumed by them, acc 10.
      {runtime, _, []} = Runtime.cycle(runtime, 30, %{})
      {edit, runtime, _} = Edit.test(edit, runtime)
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:instance_back, "c1", "conveyor"} in report
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))
      {runtime, _} = ticked(runtime, 0)
      assert Runtime.get!(runtime, "c1.lube.acc") == 30
      assert Runtime.get!(runtime, "c1.lube.dn") == 1
    end

    # The timer at a report's path inside an instance's env, an element by its subscripts.
    defp timer_at(env, path), do: Enum.reduce(String.split(path, "."), env, &segment/2)

    defp segment(segment, value) do
      [name | subscripts] = String.split(segment, ["[", ",", "]"], trim: true)
      Enum.reduce(subscripts, Map.fetch!(value, name), &elem(&2, String.to_integer(&1)))
    end

    test "one back from aside resumes each timer that was timing, in an array of timers " <>
           "or of blocks too, at every depth (decision 340)" do
      other = "var_input run bool\nvar x bool\n\nxic run ote x\n"
      {:ok, program} = Logex.compile(other, name: "other")
      line = String.replace(@line, "conveyor with", "other with")
      line = String.replace(line, ~r/^var_global oil_q.*\n|^  c1\.oiled.*\n/m, "")
      {:ok, retyped} = Configuration.compile("line", line, %{"other" => program})

      for {_declared, _rung, path} = depth <- @depths ++ @arrays do
        # The lube timed 10 ms from 0, set aside at the test at 10 and brought back at the
        # untest at 60: resumed by the 50 ms aside, so its next run, 5 ms on, is at 15,
        # where until decision 340's review an element of an array, or a timer in one,
        # was resumed by none and caught up the 50, acc 65.
        {runtime, _candidate} = lube_at_ten(depth)
        {edit, _} = accepted(runtime, retyped)
        {edit, runtime, _} = Edit.test(edit, runtime)
        {runtime, _, []} = Runtime.cycle(runtime, 50, %{})
        {_edit, runtime, report} = Edit.untest(edit, runtime)
        assert {:instance_back, "c1", "conveyor"} in report, path
        assert {:resumed, "c1." <> path, 50} in report, path
        assert %{"acc" => 10, "last" => 60} = timer_at(runtime.instances["c1"].env, path)
        {runtime, _} = ticked(runtime, 5)
        assert %{"acc" => 15, "dn" => 0} = timer_at(runtime.instances["c1"].env, path)
      end
    end

    test "the candidate's unscanned hold is not caught up, whoever scanned last " <>
           "(decision 341)" do
      runtime = Runtime.start(line_with(String.replace(@conveyor, "lube 30", "lube 100000")))
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{"run" => 1, "tick" => 1})
      {runtime, _} = ticked(runtime, 10)
      candidate = String.replace(@conveyor, "xic run rto lube 30\n", "")
      {edit, _} = accepted(runtime, line_with(candidate))

      # Tested at 10, the candidate holds `c1` to 40 and never scans it; untested at 40,
      # the 30 ms the candidate held are resumed, though the original scanned last, so the
      # lube finishes on time, where until decision 341 nothing was resumed and they were
      # caught up, acc 40.
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _, []} = Runtime.cycle(runtime, 30, %{})
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:resumed, "c1.lube", 30} in report
      refute Enum.any?(report, &match?({:resume_undone, _, _}, &1))
      assert %{"acc" => 10, "last" => 40} = runtime.instances["c1"].env["lube"]
      {runtime, _} = ticked(runtime, 0)
      assert Runtime.get!(runtime, "c1.lube.acc") == 10
    end
  end

  describe "instances set aside and brought back (decisions 43, 57 and 65)" do
    test "one removed is set aside, unscanned, and brought back by untest with its state" do
      runtime = running(60)
      {edit, _} = accepted(runtime, plant(without_m2()))
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert {:instance_stopped, "m2", "motor"} in report
      aside = runtime.aside["m2"]
      assert aside == running(60).instances["m2"]
      {runtime, _} = cycles(runtime, 5)
      assert runtime.aside["m2"] == aside
      refute Map.has_key?(runtime.instances, "m2")

      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:instance_back, "m2", "motor"} in report
      refute Enum.any?(report, &match?({:instance_added, _, _}, &1))
      assert runtime.aside == %{}
      back = runtime.instances["m2"]
      assert %{back | now: aside.now, env: aside.env} == aside
      assert Runtime.get!(runtime, "m2.motor") == 1
    end

    test "its timers carry on from where they stopped, reported (decision 57)" do
      runtime = running(60)
      acc = Runtime.get!(runtime, "m2.t1.acc")
      {edit, _} = accepted(runtime, plant(without_m2()))
      {edit, runtime, _} = Edit.test(edit, runtime)
      {runtime, _} = cycles(runtime, 12)
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      # Set aside at 60 and back at 180: the 120 ms aside are not caught up, and since
      # decision 340 the original's 10 ms from `m2`'s last scan at 50 to the test are,
      # where until then the resume took them too, 180 - 50.
      assert {:resumed, "m2.t1", 180 - 60} in report
      assert runtime.instances["m2"].now == 180
      assert last_of(runtime, "m2") == 170
      {runtime, _} = cycles(runtime, 2)
      assert Runtime.get!(runtime, "m2.t1.acc") == acc + 20 + 10
    end

    test "a timer inside a block an instance holds carries on too, by its path" do
      {:ok, block} =
        Logex.compile(
          "function_block sb\nvar_input i bool\nvar_output q bool\nvar t ton\n\n" <>
            "xic i ton t 1000\nxic t.dn ote q\n",
          name: "sb"
        )

      {:ok, held} =
        Logex.compile("var_input x bool\nvar_output y bool\nvar s1 sb\n\ncal s1 x y\n",
          name: "a",
          types: [block]
        )

      {:ok, other} =
        Logex.compile("var_input x bool\nvar_output y bool\n\nxic x ote y\n", name: "b")

      head =
        "task fast interval 10 priority 1\nvar_global i bool at d.i.0\n" <>
          "var_global q bool at d.q.0\nvar_global r bool at d.q.1\n" <>
          "program k b with fast\n  k.x i\n  k.y r\n"

      {:ok, original} =
        Configuration.compile("plant", head <> "program p a with fast\n  p.x i\n  p.y q\n", %{
          "a" => held,
          "b" => other
        })

      {:ok, candidate} = Configuration.compile("plant", head, %{"b" => other})
      # A block's own `var` is hidden from an access path, so the state is looked into.
      acc = fn %Runtime{instances: instances} -> instances["p"].env["s1"]["t"]["acc"] end
      {runtime, _} = cycles(Runtime.start(original), 30, %{"i" => 1})
      assert acc.(runtime) == 290
      {edit, _} = accepted(runtime, candidate)
      {edit, runtime, _} = Edit.test(edit, runtime)
      # Set aside for 500 ms, which its timer does not catch up (decision 57).
      {runtime, _} = cycles(runtime, 50)
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:resumed, "p.s1.t", 500} in report
      {runtime, outputs} = cycles(runtime, 1)
      assert {acc.(runtime), outputs["q"]} == {300, 0}
    end

    # M3-2: a `tof` in its delay and a `tp` in its pulse are timing while `.tt` is set, with
    # `.en` 0 where the rung is false (decisions 93 and 94), so each comes back resumed by its
    # own timing member, not by `.en` as a `ton` does.
    test "a tof in its delay and a tp in its pulse, their rungs false, carry on too, each " <>
           "by `.tt` (decisions 57, 93 and 94)" do
      for {type, shows, start} <- [{"tof", "dn", [1, 0, 0]}, {"tp", "tt", [0, 1, 0]}] do
        {:ok, timed} =
          Logex.compile(
            "var_input x bool\nvar_output y bool\nvar t #{type}\n\nxic x #{type} t 50\n" <>
              "xic t.#{shows} ote y\n",
            name: "a"
          )

        {:ok, other} =
          Logex.compile("var_input x bool\nvar_output y bool\n\nxic x ote y\n", name: "b")

        head =
          "task fast interval 10 priority 1\nvar_global i bool at d.i.0\n" <>
            "var_global q bool at d.q.0\nvar_global r bool at d.q.1\n" <>
            "program k b with fast\n  k.x i\n  k.y r\n"

        {:ok, original} =
          Configuration.compile("plant", head <> "program p a with fast\n  p.x i\n  p.y q\n", %{
            "a" => timed,
            "b" => other
          })

        {:ok, candidate} = Configuration.compile("plant", head, %{"b" => other})

        runtime =
          Enum.reduce(start, Runtime.start(original), fn i, runtime ->
            elem(cycles(runtime, 1, %{"i" => i}), 0)
          end)

        # 10 ms of its 50 gone, its rung false.
        assert %{"tt" => 1, "en" => 0, "acc" => 10} = runtime.instances["p"].env["t"]
        {edit, _} = accepted(runtime, candidate)
        {edit, runtime, _} = Edit.test(edit, runtime)
        # Set aside for 500 ms, which its timer does not catch up (decision 57).
        {runtime, _} = cycles(runtime, 50, %{"i" => 0})
        {_edit, runtime, report} = Edit.untest(edit, runtime)
        assert {:resumed, "p.t", 500} in report, type
        # The 40 ms left: three cycles more with `.tt` set, and the fourth ends it.
        {runtime, outputs} = cycles(runtime, 3)
        timer = fn rt -> Map.take(rt.instances["p"].env["t"], ~w(acc tt)) end
        assert {timer.(runtime), outputs["q"]} == {%{"acc" => 40, "tt" => 1}, 1}, type
        {runtime, outputs} = cycles(runtime, 1)
        assert {Runtime.get!(runtime, "p.t.tt"), outputs["q"]} == {0, 0}, type
      end
    end

    test "one brought back at the time it was set aside resumes nothing" do
      # `m1`, on `fast`, last scanned at 60 ms, set aside and brought back at 60 ms.
      runtime = running(60)
      text = String.replace(plant_text(), ~r/program m1 motor with fast\n(  m1\..*\n)+/, "")
      {edit, _} = accepted(runtime, plant(text))
      {edit, runtime, _} = Edit.test(edit, runtime)
      assert runtime.aside["m1"].env["t1"]["en"] == 1
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:instance_back, "m1", "motor"} in report
      refute Enum.any?(report, &match?({:resumed, "m1." <> _, _}, &1))
      assert runtime.instances["m1"].env == running(60).instances["m1"].env
    end

    test "a timer that was not timing is left as it was set aside" do
      # `m2` stopped at 50 ms, its timer no longer timing.
      {runtime, _, _} = Runtime.cycle(running(40), 10, %{"pb_stop_2" => 1})
      assert Runtime.get!(runtime, "m2.t1.en") == 0
      {edit, _} = accepted(runtime, plant(without_m2()))
      {edit, runtime, _} = Edit.test(edit, runtime)
      aside = runtime.aside["m2"]
      {runtime, _} = cycles(runtime, 6)
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))
      assert runtime.instances["m2"].env == aside.env
    end

    test "one retyped trades places with its old state at each switch (decision 43)" do
      runtime = running(60)

      text =
        plant_text()
        |> String.replace("program snap snapshot with trip", "program snap motor with fast")
        |> String.replace(~r/  snap\..*\n/, "")
        |> Kernel.<>("  snap.start 0\n  snap.stop 0\n  snap.overtemp 0\n  snap.reset 0\n")

      {edit, _} = accepted(runtime, plant(text))
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert {:instance_stopped, "snap", "snapshot"} in report
      assert {:instance_added, "snap", "motor"} in report
      assert runtime.instances["snap"].type == "motor"
      assert runtime.aside["snap"].type == "snapshot"
      {edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:instance_stopped, "snap", "motor"} in report
      assert {:instance_back, "snap", "snapshot"} in report
      assert {runtime.instances["snap"].type, runtime.aside["snap"].type} == {"snapshot", "motor"}
      {_edit, runtime, report} = Edit.test(edit, runtime)
      assert {:instance_back, "snap", "motor"} in report
      assert runtime.aside["snap"].type == "snapshot"
    end

    test "restart/2 during an edit drops what is set aside and what only the other " <>
           "configuration declares; the next switch starts each again (decision 65)" do
      runtime = running(60)

      text =
        without_m2(
          String.replace(plant_text(), "var_global k2_at_trip bool\n", "")
          |> String.replace("  snap.b_was k2_at_trip\n", "")
        )

      {edit, _} = accepted(runtime, plant(text))
      {edit, runtime, _} = Edit.test(edit, runtime)
      generation = runtime.generation
      runtime = Runtime.restart(runtime, :cold)
      assert {runtime.aside, runtime.generation, Edit.stage(edit)} == {%{}, generation, :testing}
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:instance_added, "m2", "motor"} in report
      assert {:added, "k2_at_trip", 0} in report
      assert Runtime.get!(runtime, "m2.motor") == 0
    end
  end

  describe "assemble and cancel after an untest prune" do
    test "assemble prunes the instances set aside, the globals and the tags only the " <>
           "original has, by path" do
      motor = String.replace(motor_ld(), "var halt bool", "var halt bool\nvar spare dint 4")
      original = plant(plant_text(), programs(motor))
      runtime = running(60, original)

      text =
        without_m2(
          String.replace(plant_text(), "var_global k2_at_trip bool\n", "")
          |> String.replace("  snap.b_was k2_at_trip\n", "")
        )

      candidate = plant(text)
      {edit, _} = accepted(runtime, candidate)
      {edit, runtime, _} = Edit.test(edit, runtime)
      {kept, runtime, report} = Edit.assemble(edit, runtime)
      assert kept == candidate
      assert {:instance_pruned, "m2", "motor"} in report
      assert {:pruned, "k2_at_trip", 0} in report
      assert {:pruned, "m1.spare", 4} in report
      assert runtime.aside == %{}
      refute Map.has_key?(runtime.globals, "k2_at_trip")
      refute Map.has_key?(runtime.instances["m1"].env, "spare")
      assert_raise ArgumentError, ~r/generation/, fn -> Edit.untest(edit, runtime) end
    end

    test "cancel after an untest prunes what only the candidate has" do
      runtime = running(60)

      text =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool",
          "var_global k2_at_trip bool\nvar_global alarm bool 1"
        ) <> "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n"

      {edit, _} = accepted(runtime, plant(text))
      {edit, runtime, _} = Edit.test(edit, runtime)
      {edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:instance_stopped, "m3", "motor"} in report
      {kept, runtime, report} = Edit.cancel(edit, runtime)
      assert kept == plant()
      assert {:instance_pruned, "m3", "motor"} in report
      assert {:pruned, "alarm", 1} in report
      assert {runtime.aside, Map.has_key?(runtime.globals, "alarm")} == {%{}, false}
      assert_raise ArgumentError, ~r/generation/, fn -> Edit.test(edit, runtime) end
    end
  end

  describe "an edit accepted while another is open, superseding it (decision 66)" do
    test "an instance the superseded edit set aside is dropped at the first test, and one " <>
           "the candidate runs again starts as a fresh start of the candidate starts it" do
      runtime = running(60)
      {first, _} = accepted(runtime, plant(without_m2()))
      {_first, runtime, _} = Edit.test(first, runtime)
      {runtime, _} = cycles(runtime, 3)
      assert Map.keys(runtime.aside) == ["m2"]

      # The corrected candidate runs `m2` again, under a motor whose timer is slower.
      motor = String.replace(motor_ld(), "ton t1 5000", "ton t1 7000")
      candidate = plant(plant_text(), programs(motor))
      {second, forecast} = accepted(runtime, candidate)
      {_second, runtime, report} = Edit.test(second, runtime)
      assert report == forecast
      assert {:instance_pruned, "m2", "motor"} in report
      assert {:instance_added, "m2", "motor"} in report
      refute Enum.any?(report, &match?({:instance_back, _, _}, &1))
      assert runtime.aside == %{}
      assert runtime.instances["m2"] == Runtime.start(candidate).instances["m2"]
      assert Runtime.get!(runtime, "m2.t1.pre") == 7000
      assert Runtime.get!(runtime, "m2.motor") == 0
    end

    test "an instance the superseded edit set aside and the candidate does not run is " <>
           "dropped, and reported" do
      runtime = running(60)
      {first, _} = accepted(runtime, plant(without_m2()))
      {first, runtime, _} = Edit.test(first, runtime)
      {_first, runtime, _} = Edit.untest(first, runtime)
      assert runtime.aside == %{}

      # Untested, the first edit has set aside its own `m3`, which the original never ran.
      text =
        plant_text() <>
          "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n"

      {first, _} = accepted(runtime, plant(text))
      {first, runtime, _} = Edit.test(first, runtime)
      {_first, runtime, _} = Edit.untest(first, runtime)
      assert Map.keys(runtime.aside) == ["m3"]

      {second, forecast} =
        accepted(runtime, plant(String.replace(plant_text(), "priority 2", "priority 3")))

      {second, runtime, report} = Edit.test(second, runtime)
      assert report == forecast
      assert {:instance_pruned, "m3", "motor"} in report
      assert runtime.aside == %{}
      {_second, runtime, report} = Edit.untest(second, runtime)
      refute Enum.any?(report, &match?({_, "m3", _}, &1))
      refute Map.has_key?(runtime.instances, "m3")
    end

    test "a global the superseded edit kept unused is dropped at the first test, and one " <>
           "the candidate declares again starts at its initial value, of its new type" do
      original =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool\n",
          "var_global k2_at_trip bool\nvar_global level dint 1200\nvar_global spare dint 7\n"
        )

      runtime = running(10, plant(original))
      {first, _} = accepted(runtime, plant())
      {_first, runtime, report} = Edit.test(first, runtime)
      refute Enum.any?(report, &match?({:pruned, _, _}, &1))

      # Kept unused, which no access path reads.
      assert Map.take(runtime.globals, ~w(level spare)) == %{"level" => 1200, "spare" => 7}

      candidate =
        plant(
          String.replace(
            plant_text(),
            "var_global k2_at_trip bool\n",
            "var_global k2_at_trip bool\nvar_global level bool\n"
          )
        )

      {second, forecast} = accepted(runtime, candidate)
      {_second, runtime, report} = Edit.test(second, runtime)
      assert report == forecast
      assert {:pruned, "level", 1200} in report
      assert {:pruned, "spare", 7} in report
      assert {:added, "level", 0} in report
      assert Runtime.get(runtime, "level") == {:ok, 0}
      refute Map.has_key?(runtime.globals, "spare")
      assert Map.keys(runtime.globals) == Map.keys(Runtime.start(candidate).globals)
    end

    # Decision 315 (the maintainer, 2026-10-30): every prune drops whatever a kept
    # instance's running program does not declare, whatever left it there. Here an edit
    # tested and untested leaves `spare`, which only its candidate's motor declares, in
    # `m1`, and is superseded before any prune; the next edit retypes `m1`, so its type's
    # plan prunes nothing of it. Until decision 315 `spare` stayed until a restart.
    test "a tag a superseded edit left in a kept instance is dropped by the next prune, by " <>
           "its path" do
      runtime = running(60)
      spare = String.replace(motor_ld(), "var halt bool", "var halt bool\nvar spare dint 4")
      # Its seal block's new version holds a member more, `held`.
      seal =
        String.replace(seal_ld(), "var_output run bool", "var_output run bool\nvar held dint 9")

      {first, _} = accepted(runtime, plant(plant_text(), programs(spare, seal)))
      {first, runtime, _} = Edit.test(first, runtime)
      {_first, runtime, _} = Edit.untest(first, runtime)
      assert runtime.instances["m1"].env["spare"] == 4
      assert runtime.instances["m1"].env["s1"]["held"] == 9

      {:ok, other} =
        Logex.compile(motor_ld(), name: "motor_b", types: [programs()["motor"].blocks["seal"]])

      text = String.replace(plant_text(), "program m1 motor", "program m1 motor_b")
      candidate = plant(text, Map.put(programs(), "motor_b", other))
      {second, _} = accepted(runtime, candidate)
      {second, runtime, report} = Edit.test(second, runtime)
      refute Enum.any?(report, &match?({:pruned, "m1.spare", _}, &1))
      {second, runtime, _} = Edit.untest(second, runtime)
      assert runtime.instances["m1"].env["spare"] == 4
      {kept, runtime, report} = Edit.cancel(second, runtime)
      assert kept == plant()
      assert {:pruned, "m1.spare", 4} in report
      assert {:pruned, "m1.s1.held", 9} in report
      assert {:pruned, "m2.spare", 4} in report
      refute Map.has_key?(runtime.instances["m1"].env, "spare")
      refute Map.has_key?(runtime.instances["m1"].env["s1"], "held")
      assert Enum.count(report, &match?({:pruned, "m2.s1.held", 9}, &1)) == 1
      refute Map.has_key?(runtime.instances["m2"].env, "spare")

      assert Map.keys(runtime.instances["m1"].env) ==
               Map.keys(Runtime.start(plant()).instances["m1"].env)

      _ = second
    end

    test "a member a superseded edit left in each element of an array of blocks, and in a " <>
           "block inside a block, is dropped by the next prune, by its path" do
      cell = fn extra ->
        {:ok, cell} =
          Logex.compile(
            "function_block cell\nvar_input go bool\nvar k dint\n#{extra}xic go add k 1 k",
            name: "cell"
          )

        cell
      end

      typed = fn name, block ->
        {:ok, outer} =
          Logex.compile("function_block outer\nvar_input go bool\nvar c cell\ncal c go",
            name: "outer",
            types: [block]
          )

        {:ok, program} =
          Logex.compile(
            "var_input go bool\nvar cs cell[2]\nvar o outer\ncal cs[0] go\ncal cs[1] go\ncal o go",
            name: name,
            types: [outer, block]
          )

        program
      end

      config = fn type, block ->
        programs = %{"p" => typed.("p", block), "q" => typed.("q", cell.(""))}

        plant(
          "task fast interval 10 priority 1\nprogram m1 #{type} with fast\n  m1.go 0\n",
          programs
        )
      end

      runtime = Runtime.start(config.("p", cell.("")))
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{})
      {first, _} = accepted(runtime, config.("p", cell.("var extra dint 3\n")))
      {first, runtime, _} = Edit.test(first, runtime)
      {_first, runtime, _} = Edit.untest(first, runtime)
      assert elem(runtime.instances["m1"].env["cs"], 1)["extra"] == 3
      assert runtime.instances["m1"].env["o"]["c"]["extra"] == 3

      {second, _} = accepted(runtime, config.("q", cell.("")))
      {second, runtime, _} = Edit.test(second, runtime)
      {second, runtime, _} = Edit.untest(second, runtime)
      {_kept, runtime, report} = Edit.cancel(second, runtime)
      assert {:pruned, "m1.cs[0].extra", 3} in report
      assert {:pruned, "m1.cs[1].extra", 3} in report
      assert {:pruned, "m1.o.c.extra", 3} in report
      refute Map.has_key?(runtime.instances["m1"].env["o"]["c"], "extra")
      refute Map.has_key?(elem(runtime.instances["m1"].env["cs"], 0), "extra")
      refute Map.has_key?(elem(runtime.instances["m1"].env["cs"], 1), "extra")
    end

    test "the report's writes rebuild the resource, the prunes written first" do
      runtime = running(60)
      {first, _} = accepted(runtime, plant(without_m2()))
      {_first, before, _} = Edit.test(first, runtime)
      {second, _} = accepted(before, plant())
      {_second, later, report} = Edit.test(second, before)

      {prunes, writes} =
        Enum.split_with(
          report,
          &match?({kind, _, _} when kind in [:pruned, :instance_pruned], &1)
        )

      assert prunes == [{:instance_pruned, "m2", "motor"}]
      assert {:instance_added, "m2", "motor"} in writes
      assert later.aside == Map.drop(before.aside, ["m2"])
      assert later.instances["m2"] == Runtime.start(plant()).instances["m2"]
    end
  end

  describe "a global nothing drives any more holds its value, and every step reports it " <>
             "(decisions 20 and 58)" do
    test "a var_output no longer written: its point and the instance's own output, both" do
      runtime = running(60)
      motor = String.replace(motor_ld(), "xic motor ote run_lamp\n", "")
      {edit, forecast} = accepted(runtime, plant(plant_text(), programs(motor)))
      assert {:held, "lamp_1", 1} in forecast
      assert {:held, "m1.run_lamp", 1} in forecast
      assert {:held, "lamp_2", 1} in forecast
      assert {:held, "m2.run_lamp", 1} in forecast
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert report == forecast
      {runtime, outputs} = cycles(runtime, 3, %{"pb_stop_1" => 1})
      assert {outputs["k1"], outputs["lamp_1"]} == {0, 1}

      # Back, the original drives them: nothing is held. Assemble holds them again.
      {edit, runtime, report} = Edit.untest(edit, runtime)
      refute Enum.any?(report, &match?({:held, _, _}, &1))
      {edit, runtime, _} = Edit.test(edit, runtime)
      {_config, _runtime, report} = Edit.assemble(edit, runtime)
      assert {:held, "lamp_1", 1} in report
      assert {:held, "m1.run_lamp", 1} in report
    end

    test "an instance removed: each point it drove, held across the cycles it is set aside" do
      runtime = running(60)
      {edit, _} = accepted(runtime, plant(without_m2()))
      {_edit, runtime, report} = Edit.test(edit, runtime)

      assert for({:held, name, value} <- report, do: {name, value}) == [
               {"k2", 1},
               {"lamp_2", 1},
               {"sp_2", 1200}
             ]

      {_runtime, outputs} = cycles(runtime, 5)
      assert {outputs["k2"], outputs["lamp_2"], outputs["sp_2"]} == {1, 1, 1200}
    end

    test "a global written through a var_external, which nothing writes any more" do
      alarm =
        String.replace(
          motor_ld(),
          "var_external estop bool",
          "var_external estop bool\nvar_external alarm bool"
        ) <> "xic fault ote alarm\n"

      text =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool",
          "var_global k2_at_trip bool\nvar_global alarm bool"
        )

      runtime = running(60, plant(text, programs(alarm)))
      quiet = String.replace(alarm, "xic fault ote alarm\n", "")
      {_edit, forecast} = accepted(runtime, plant(text, programs(quiet)))
      assert {:held, "alarm", 0} in forecast
    end

    test "a point another driver takes over is not held, nor one the candidate removes" do
      runtime = running(60)

      text =
        plant_text()
        |> String.replace("  m1.run_lamp lamp_1", "  m1.motor    lamp_1")
        |> String.replace("  snap.b_was k2_at_trip\n", "")
        |> String.replace("var_global k2_at_trip bool\n", "")

      {_edit, forecast} = accepted(runtime, plant(text))
      refute Enum.any?(forecast, &match?({:held, _, _}, &1))
    end

    test "cancel after an untest holds what the candidate drove and the original does not" do
      text =
        plant_text() <>
          "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n  m3.run_lamp k2_at_trip\n"

      text = String.replace(text, "  snap.b_was k2_at_trip\n", "")
      original = plant(String.replace(plant_text(), "  snap.b_was k2_at_trip\n", ""))
      runtime = running(60, original)
      {edit, _} = accepted(runtime, plant(text))
      {edit, runtime, report} = Edit.test(edit, runtime)
      refute Enum.any?(report, &match?({:held, _, _}, &1))
      {edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:held, "k2_at_trip", 0} in report
      {_config, _runtime, report} = Edit.cancel(edit, runtime)
      assert {:held, "k2_at_trip", 0} in report
    end
  end

  # Decision 347 (the maintainer, 2026-11-01): a var_output no rung writes whose
  # connection drives a held global starts at the global's value at the switch, so the
  # point holds as the forecast and the report say until a rung writes it. Each case the
  # review found (b5-config-edit-1), both ways, with the forecast pinned against the cycles
  # under test.
  describe "a held global stays held through a var_output no rung writes (decision 347)" do
    @relay_ld "var_input start bool\nvar_output run bool\nxic start ote run\n"
    @spare_ld "var_input start bool\nvar_output run bool\nvar_output aux bool 1\n" <>
                "xic start ote run\n"
    @stub_ld "var_input start bool\nvar_output run bool\nvar x bool\nxic start ote x\n"
    @lamps_ld "var_input in bool\nvar_output o bool[2]\nxic in ote o[0]\nxic in ote o[1]\n"
    @dark_ld "var_input in bool\nvar_output o bool[2]\nvar x bool\nxic in ote x\n"

    defp held_plant(text, sources) do
      programs =
        Map.new(sources, fn {name, source} ->
          {:ok, program} = Logex.compile(source, name: name)
          {name, program}
        end)

      plant(text, programs)
    end

    @two_motors """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global k2 bool at panel.q.1
    program m1 motor with fast
      m1.start pb
      m1.run k1
    program m2 motor with fast
      m2.start 0
      m2.run k2
    """

    # The cycles under test, `pb` as given, and each one's outputs.
    defp under_test(runtime, n, inputs) do
      Enum.map_reduce(1..n, runtime, fn _, runtime ->
        {runtime, outputs, _events} = Runtime.cycle(runtime, 10, inputs)
        {outputs, runtime}
      end)
    end

    test "a var_output the candidate wires to the point for the first time, held at 0: " <>
           "it starts at 0, and the contactor stays off" do
      original = held_plant(@two_motors, %{"motor" => @relay_ld})

      candidate =
        held_plant(
          @two_motors
          |> String.replace("  m1.run k1\n", "")
          |> String.replace("  m2.run k2\n", "  m2.run k2\n  m2.aux k1\n"),
          %{"motor" => @spare_ld}
        )

      {runtime, %{"k1" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, forecast} = accepted(runtime, candidate)

      assert forecast == [
               {:added, "m1.aux", 1},
               {:added, "m2.aux", 1},
               {:held, "k1", 0},
               {:holds, "m2.aux", 0}
             ]

      {_edit, runtime, report} = Edit.test(edit, runtime)
      assert report == forecast
      assert runtime.instances["m2"].env["aux"] == 0
      {outputs, _runtime} = under_test(runtime, 5, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k1"]) == [0, 0, 0, 0, 0]
    end

    test "an instance retyped to one that never writes its var_output, held at 1: the " <>
           "running contactor stays on" do
      text =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global k1 bool at panel.q.0\nprogram m1 motor with fast\n  m1.start pb\n" <>
          "  m1.run k1\n"

      original = held_plant(text, %{"motor" => @relay_ld})
      candidate = held_plant(String.replace(text, "m1 motor", "m1 stub"), %{"stub" => @stub_ld})
      {runtime, %{"k1" => 1}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})
      {edit, forecast} = accepted(runtime, candidate)

      assert forecast == [
               {:held, "k1", 1},
               {:holds, "m1.run", 1},
               {:instance_added, "m1", "stub"},
               {:instance_stopped, "m1", "motor"}
             ]

      {_edit, runtime, ^forecast} = Edit.test(edit, runtime)
      {outputs, _runtime} = under_test(runtime, 5, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k1"]) == [1, 1, 1, 1, 1]
    end

    test "an instance added with an element of its array var_output wired to an element of " <>
           "the held array, in both directions" do
      text =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps bool[2] at panel.q.0\nprogram m1 w with fast\n  m1.in pb\n"

      original = held_plant(text <> "  m1.o lamps\n", %{"w" => @lamps_ld})
      lit = String.replace(@dark_ld, "bool[2]", "bool[2] 1 1")

      for {pb, dark, held} <- [{0, lit, 0}, {1, @dark_ld, 1}] do
        candidate =
          held_plant(text <> "program m2 s with fast\n  m2.in pb\n  m2.o[1] lamps[0]\n", %{
            "w" => @lamps_ld,
            "s" => dark
          })

        {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => pb})
        {edit, forecast} = accepted(runtime, candidate)

        assert forecast == [
                 {:held, "lamps", [held, held]},
                 {:holds, "m2.o[1]", held},
                 {:instance_added, "m2", "s"}
               ]

        {_edit, runtime, ^forecast} = Edit.test(edit, runtime)
        {outputs, _runtime} = under_test(runtime, 3, %{"pb" => 1 - pb})
        assert Enum.uniq(outputs) == [%{"lamps[0]" => held, "lamps[1]" => held}]
      end
    end

    @swapped """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global k2 bool at panel.q.1
    program m1 motor with fast
      m1.start pb
      m1.run k1
      m1.aux k2
    """

    test "two connections swapped: the point the written var_output leaves is held by the " <>
           "spare one, given back by an untest, kept by assemble" do
      original = held_plant(@swapped, %{"motor" => @spare_ld})

      candidate =
        held_plant(
          @swapped
          |> String.replace("  m1.run k1\n  m1.aux k2\n", "  m1.run k2\n  m1.aux k1\n"),
          %{"motor" => @spare_ld}
        )

      # k1 runs at 0 with the button released, k2 holds the spare's 1.
      {runtime, %{"k1" => 0, "k2" => 1}, _} =
        Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})

      {edit, forecast} = accepted(runtime, candidate)
      assert forecast == [{:held, "k1", 0}, {:holds, "m1.aux", 0}]
      {edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, after_test} = under_test(tested, 3, %{"pb" => 1})
      assert Enum.uniq(outputs) == [%{"k1" => 0, "k2" => 1}]

      # Untest at once gives the spare back its 1, so the original's k2 keeps it, and the
      # resource is as the test found it; after cycles under test it gives it back too.
      {_edit, untested, report} = Edit.untest(edit, tested)
      assert report == [{:held, "k2", 1}, {:hold_undone, "m1.aux", 1}]
      assert untested.instances["m1"].env == runtime.instances["m1"].env
      {edit, untested, ^report} = Edit.untest(edit, after_test)
      {outputs, untested} = under_test(untested, 2, %{"pb" => 0})
      assert Enum.uniq(outputs) == [%{"k1" => 0, "k2" => 1}]

      # Tested again and assembled: assemble writes nothing, and the point stays held.
      {edit, tested, _} = Edit.test(edit, untested)
      {_config, assembled, report} = Edit.assemble(edit, tested)
      assert report == [{:held, "k1", 0}]
      {outputs, _} = under_test(assembled, 3, %{"pb" => 1})
      assert Enum.uniq(outputs) == [%{"k1" => 0, "k2" => 1}]
    end

    # RV-3's review: a var_output only the candidate declares, started by the plan's switch
    # and then at a held global's value, is given back by an untest at once, as one both
    # declare is, so that its `:added` value is what the original's state is left holding.
    test "a var_output the switch adds and holds is given back by an untest at once" do
      original = held_plant(@two_motors, %{"motor" => @relay_ld})

      candidate =
        held_plant(String.replace(@two_motors, "  m1.run k1\n", "  m1.aux k1\n"), %{
          "motor" => @spare_ld
        })

      {runtime, %{"k1" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, forecast} = accepted(runtime, candidate)

      assert forecast == [
               {:added, "m1.aux", 1},
               {:added, "m2.aux", 1},
               {:held, "k1", 0},
               {:holds, "m1.aux", 0}
             ]

      {edit, tested, ^forecast} = Edit.test(edit, runtime)
      assert tested.instances["m1"].env["aux"] == 0
      {_edit, untested, report} = Edit.untest(edit, tested)
      assert report == [{:hold_undone, "m1.aux", 1}]
      assert untested.instances["m1"].env["aux"] == 1
    end

    test "a restart since the switch makes what the var_output holds the restart's: the " <>
           "untest gives nothing back" do
      retained = String.replace(@spare_ld, "var_output aux", "var_output retain aux")
      original = held_plant(@swapped, %{"motor" => retained})

      candidate =
        held_plant(String.replace(@swapped, "  m1.run k1\n  m1.aux k2\n", "  m1.aux k1\n"), %{
          "motor" => retained
        })

      {runtime, %{"k1" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, [{:held, "k1", 0}, {:holds, "m1.aux", 0}]} = accepted(runtime, candidate)
      {edit, tested, _} = Edit.test(edit, runtime)

      # Since decision 387 the untest holds `k2` too, which the candidate leaves unwired and
      # the original wires from the spare no rung writes (until RV-10 `[{:hold_undone, ...}]`
      # here and `[]` below).
      assert {_edit, _, [{:held, "k2", 1}, {:hold_undone, "m1.aux", 1}]} =
               Edit.untest(edit, tested)

      # A warm restart keeps the retained spare at the hold's 0, now the restart's.
      restarted = Runtime.restart(tested, :warm)
      assert restarted.instances["m1"].env["aux"] == 0
      assert {_edit, _, [{:held, "k2", 0}]} = Edit.untest(edit, restarted)
    end

    # RV-3's review, decision 374 (the maintainer, 2026-11-01): a var_output of another type than
    # the held point's cannot start at every value the point holds, so the point would move
    # at the first cycle while every report said it held; such a connection is refused at
    # accept, a change only a restart makes, where until the review it was left as it was.
    @level_text "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
                  "var_global level TYPE\nprogram m1 big with fast\n  m1.start pb\n" <>
                  "  m1.level level\n"

    test "a var_output of another type than the held global's is refused at accept, the " <>
           "point unmoved (decision 374)" do
      for {global, value, output, value_word} <- [
            {"dint", "100000", "int", "an int"},
            {"lreal", "0.1", "real", "a real"},
            {"int", "-5", "usint", "a usint"}
          ] do
        text = String.replace(@level_text, "TYPE", global)

        big =
          "var_input start bool\nvar_output level #{global}\nxic start move #{value} level\n"

        small = "var_input start bool\nvar_output small #{output}\nvar x bool\nxic start ote x\n"
        original = held_plant(text, %{"big" => big})

        candidate =
          held_plant(
            String.replace(
              text,
              "m1 big with fast\n  m1.start pb\n  m1.level level\n",
              "m1 tiny with fast\n  m1.start pb\n  m1.small level\n"
            ),
            %{"tiny" => small}
          )

        {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})

        assert Edit.accept(runtime, candidate) ==
                 {:error,
                  [
                    %Logex.Diagnostic{
                      stage: :edit,
                      line: 6,
                      message:
                        "`m1.small` is #{value_word} var_output no rung of `tiny` writes, " <>
                          "wired to `level`, #{Logex.Declarations.a_global(String.to_atom(global))} " <>
                          "the candidate stops driving: a held point is wired to a var_output " <>
                          "of another type only with a restart"
                    }
                  ]}
      end
    end

    test "one the running configuration wires to a global only the candidate drives is " <>
           "refused too, its line there named, after every other refusal (decision 374)" do
      text = String.replace(@level_text, "TYPE", "dint")
      big = "var_input start bool\nvar_output level dint\nxic start move 100000 level\n"
      small = "var_input start bool\nvar_output small int\nvar x bool\nxic start ote x\n"

      original =
        held_plant(
          String.replace(
            text,
            "m1 big with fast\n  m1.start pb\n  m1.level level\n",
            "m1 tiny with fast\n  m1.start pb\n  m1.small level\n"
          ),
          %{"tiny" => small}
        )

      candidate =
        held_plant(
          String.replace(text, "task fast", "task slow interval 50 priority 2\ntask fast"),
          %{"big" => big}
        )

      runtime = Runtime.start(original)

      assert {:error, [added, mistyped]} = Edit.accept(runtime, candidate)
      assert added.message =~ "task `slow` is added"

      assert mistyped == %Logex.Diagnostic{
               stage: :edit,
               line: nil,
               message:
                 "`m1.small` (line 6 of the running configuration) is an int var_output no " <>
                   "rung of `tiny` writes, wired to `level`, a dint global only the candidate " <>
                   "drives: a held point is wired to a var_output of another type only with a " <>
                   "restart"
             }
    end

    test "an element of an array var_output wired to an element of another type is refused " <>
           "at its line, one of the global's type taken" do
      text =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global levels dint[2]\nprogram m1 w with fast\n  m1.in pb\n  m1.o levels\n"

      writes = "var_input in bool\nvar_output o dint[2]\nxic in move 7 o[0]\nxic in move 7 o[1]\n"
      original = held_plant(text, %{"w" => writes})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})

      for {type, result} <- [
            {"int", :refused},
            {"dint",
             [{:held, "levels", [7, 7]}, {:holds, "m2.o[1]", 7}, {:instance_added, "m2", "s"}]}
          ] do
        spare = "var_input in bool\nvar_output o #{type}[2]\nvar x bool\nxic in ote x\n"

        candidate =
          held_plant(
            String.replace(text, "  m1.o levels\n", "") <>
              "program m2 s with fast\n  m2.in pb\n  m2.o[1] levels[0]\n",
            %{"w" => writes, "s" => spare}
          )

        assert accepted_or_refused(Edit.accept(runtime, candidate)) == result, type
      end

      spare = "var_input in bool\nvar_output o int[2]\nvar x bool\nxic in ote x\n"

      candidate =
        held_plant(
          String.replace(text, "  m1.o levels\n", "") <>
            "program m2 s with fast\n  m2.in pb\n  m2.o[1] levels[0]\n",
          %{"w" => writes, "s" => spare}
        )

      assert {:error, [%Logex.Diagnostic{line: 8, message: message}]} =
               Edit.accept(runtime, candidate)

      assert message ==
               "`m2.o[1]` is an int var_output no rung of `s` writes, wired to `levels[0]`, a " <>
                 "dint global the candidate stops driving: a held point is wired to a " <>
                 "var_output of another type only with a restart"
    end

    test "a kept instance's own connection to a wider global is no refusal: its var_output " <>
           "holds the point already, and before its first run is left as it is (decision 374)" do
      text =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global level dint 100000\nprogram m1 p with fast\n  m1.start pb\n" <>
          "  m1.small level\n"

      writes = "var_input start bool\nvar_output small int\nxic start move 5 small\n"
      stops = "var_input start bool\nvar_output small int\nvar x bool\nxic start ote x\n"
      original = held_plant(text, %{"p" => writes})
      candidate = held_plant(text, %{"p" => stops})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})
      {edit, forecast} = accepted(runtime, candidate)
      assert forecast == [{:added, "m1.x", 0}, {:held, "level", 5}, {:held, "m1.small", 5}]
      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {_outputs, tested} = under_test(tested, 3, %{"pb" => 0})
      assert Runtime.get!(tested, "level") == 5

      # Before the instance's first run the point holds its own initial value, which the
      # int cannot: nothing is written, and the point moves at that run (decision 374).
      fresh = Runtime.start(original)
      {edit, forecast} = accepted(fresh, candidate)
      assert forecast == [{:added, "m1.x", 0}, {:held, "level", 100_000}, {:held, "m1.small", 0}]
      {_edit, tested, ^forecast} = Edit.test(edit, fresh)
      assert tested.instances["m1"].env["small"] == 0
      {_outputs, tested} = under_test(tested, 1, %{"pb" => 0})
      assert Runtime.get!(tested, "level") == 0
    end

    test "a kept instance's own connection an untest would hold, of a wider global, is no " <>
           "refusal either: the candidate's rung writes it, and the untest holds its value" do
      text =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global level dint\nprogram m1 p with fast\n  m1.start pb\n  m1.small level\n"

      frozen = "var_input start bool\nvar_output small int\nvar x bool\nxic start ote x\n"
      writes = "var_input start bool\nvar_output small int\nxic start move 5 small\n"
      original = held_plant(text, %{"p" => frozen})
      candidate = held_plant(text, %{"p" => writes})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})
      {edit, _forecast} = accepted(runtime, candidate)
      {edit, tested, _} = Edit.test(edit, runtime)
      {tested, _, _} = Runtime.cycle(tested, 10, %{"pb" => 1})
      assert Runtime.get!(tested, "level") == 5
      {_edit, untested, report} = Edit.untest(edit, tested)
      assert {:held, "level", 5} in report
      {_outputs, untested} = under_test(untested, 3, %{"pb" => 0})
      assert Runtime.get!(untested, "level") == 5
    end

    test "an element a kept instance copies out frozen through one whole connection in both " <>
           "versions is held by neither, and one the edit stops writing is" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps bool[3] at panel.q.0\nvar_global k bool at panel.q.4\n" <>
          "program m1 p with fast\n  m1.in pb\n  m1.o lamps\n  m1.r k\n"

      writes = "var_input in bool\nvar_output o bool[3] 0 1 1\nvar_output r bool\n"

      original =
        held_plant(head, %{"p" => writes <> "xic in ote o[0]\nxic in ote o[1]\nxic in ote r\n"})

      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})

      for {rungs, expected} <- [
            {"xic in ote o[0]\nxic in ote o[1]\nxic in ote r\nxic in ote x\n",
             [{:added, "m1.x", 0}]},
            {"xic in ote o[0]\nxic in ote o[1]\nxic in ote x\n",
             [{:added, "m1.x", 0}, {:held, "k", 1}, {:held, "m1.r", 1}]},
            {"xic in ote o[0]\nxic in ote r\nxic in ote x\n",
             [{:added, "m1.x", 0}, {:held, "lamps[1]", 1}]}
          ] do
        candidate = held_plant(head, %{"p" => writes <> "var x bool\n" <> rungs})
        {_edit, forecast} = accepted(runtime, candidate)
        assert forecast == expected, rungs
      end
    end

    test "an element held is held by a new source of it: a retyped instance's, or a kept " <>
           "one's the candidate wires there for the first time" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps bool[3] at panel.q.0\n"

      first = "var_input in bool\nvar_output o bool[3]\nxic in ote o[0]\n"
      lit = "var_input in bool\nvar_output o bool[3] 0 1 1\nxic in ote o[0]\n"

      every =
        "var_input in bool\nvar_output o bool[3]\nxic in ote o[0]\nxic in ote o[1]\nxic in ote o[2]\n"

      expected = [
        {:held, "lamps[1]", 0},
        {:held, "lamps[2]", 0},
        {:holds, "m1.o[1]", 0},
        {:holds, "m1.o[2]", 0}
      ]

      # Retyped: the old program's `o[1]` was frozen too, but the new instance starts its own.
      original =
        held_plant(head <> "program m1 w with fast\n  m1.in pb\n  m1.o lamps\n", %{"w" => first})

      candidate =
        held_plant(head <> "program m1 p with fast\n  m1.in pb\n  m1.o lamps\n", %{"p" => lit})

      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {_edit, forecast} = accepted(runtime, candidate)

      assert forecast ==
               expected ++ [{:instance_added, "m1", "p"}, {:instance_stopped, "m1", "w"}]

      # Kept, its connection new: `m2` drove the array, and `m1`, of one type in both, takes it.
      text = head <> "program m1 p with fast\n  m1.in pb\nprogram m2 w with fast\n  m2.in pb\n"
      original = held_plant(text <> "  m2.o lamps\n", %{"p" => lit, "w" => every})
      candidate = held_plant(text <> "  m1.o lamps\n", %{"p" => lit, "w" => every})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, forecast} = accepted(runtime, candidate)
      assert forecast == expected
      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _runtime} = under_test(tested, 2, %{"pb" => 1})
      assert Enum.uniq(outputs) == [%{"lamps[0]" => 1, "lamps[1]" => 0, "lamps[2]" => 0}]
    end

    defp accepted_or_refused({:ok, _edit, forecast}), do: forecast
    defp accepted_or_refused({:error, _diagnostics}), do: :refused

    @one "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
           "var_global k bool at panel.q.0\nprogram m1 x with fast\n  m1.in pb\n"
    @out_ld "var_input in bool\nvar_output o bool\nxic in ote o\n"

    # Decision 721: a superseded edit that added `aux` left it in the state, and the hold,
    # written over the leftover before the plan started the tag at its initial value, was
    # lost; an element of an array of the leftover's name was read out of a scalar.
    test "a hold of a var_output whose name a superseded edit left in the state stands" do
      original = held_plant(@one <> "  m1.o k\n", %{"x" => @out_ld})
      added = held_plant(@one <> "  m1.o k\n", %{"x" => "var_output aux bool 1\n" <> @out_ld})

      for {declared, wire, started, holds} <- [
            {"var_output aux bool 1\n", "m1.aux", 1, "m1.aux"},
            {"var_output aux bool[2] 1 1\n", "m1.aux[1]", [1, 1], "m1.aux[1]"}
          ],
          # An edit that added `aux`, untested; and one that dropped it, still under test.
          {running, tried, last_step} <- [
            {original, added, &Edit.untest/2},
            {added, original, fn edit, runtime -> {edit, runtime, []} end}
          ] do
        corrected = held_plant(@one <> "  #{wire} k\n", %{"x" => declared <> @out_ld})
        {_outputs, runtime} = under_test(Runtime.start(running), 1, %{"pb" => 0})
        {superseded, _forecast} = accepted(runtime, tried)
        {superseded, runtime, _report} = Edit.test(superseded, runtime)
        {_outputs, runtime} = under_test(runtime, 1, %{"pb" => 0})
        {_edit, runtime, _report} = last_step.(superseded, runtime)

        {edit, forecast} = accepted(runtime, corrected)
        assert forecast == [{:added, "m1.aux", started}, {:held, "k", 0}, {:holds, holds, 0}]
        {edit, runtime, ^forecast} = Edit.test(edit, runtime)
        {outputs, runtime} = under_test(runtime, 2, %{"pb" => 0})
        assert outputs == [%{"k" => 0}, %{"k" => 0}]
        assert {_, _, [{:held, "k", 0}]} = Edit.assemble(edit, runtime)
      end
    end

    # Decision 722: a program that writes one element of an array through a var_external
    # drives that element, where it counted for the whole array, so that an element it
    # stopped writing, and one a frozen var_output was newly wired to, moved unreported.
    test "an element a program writes through a var_external no more holds, and so does one " <>
           "newly wired from a var_output no rung writes" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps bool[3] at panel.q.0\nprogram m2 w with fast\n  m2.in pb\n"

      wire = "program m1 x with fast\n  m1.in pb\n  m1.aux lamps[0]\n"
      shared = "var_input in bool\nvar_input i int\nvar_external lamps bool[3]\n"
      head = head <> "  m2.i 0\n"
      frozen = "var_input in bool\nvar_output aux bool\nvar b bool\nxic in ote b\n"
      other = shared <> "var b bool\nxic in ote b\n"
      first = shared <> "xic in ote lamps[0]\n"
      second = shared <> "xic in ote lamps[1]\n"
      both = first <> "xic in ote lamps[1]\n"
      any = shared <> "xic in ote lamps[i]\n"

      forecast = fn was, now, wired ->
        original = held_plant(head, %{"w" => was})
        candidate = held_plant(head <> wired, %{"w" => now, "x" => frozen})
        {_outputs, runtime} = under_test(Runtime.start(original), 1, %{"pb" => 1})
        {edit, forecast} = accepted(runtime, candidate)
        {_edit, tested, ^forecast} = Edit.test(edit, runtime)
        {[outputs], _runtime} = under_test(tested, 1, %{"pb" => 1})
        {for({kind, _, _} = entry when kind in [:held, :holds] <- forecast, do: entry), outputs}
      end

      held = [{:held, "lamps[0]", 1}]
      on = %{"lamps[0]" => 1, "lamps[1]" => 1, "lamps[2]" => 0}
      assert forecast.(first, second, "") == {held, on}
      assert forecast.(both, second, "") == {held, on}
      assert forecast.(first, second, wire) == {held ++ [{:holds, "m1.aux", 1}], on}
      assert forecast.(any, second, "") == {held ++ [{:held, "lamps[2]", 0}], on}
      assert {[], _outputs} = forecast.(first, first, "")
      assert {[], _outputs} = forecast.(first, any, "")
      # Two programs that write an element each drive both.
      pair = fn sources ->
        held_plant(head <> "program m3 v with fast\n  m3.in pb\n  m3.i 0\n", sources)
      end

      {_outputs, runtime} =
        under_test(Runtime.start(pair.(%{"w" => first, "v" => second})), 1, %{"pb" => 1})

      third = shared <> "var b bool\nxic in ote lamps[2]\n"
      {_edit, report} = accepted(runtime, pair.(%{"w" => third, "v" => other}))

      assert for({:held, _, _} = entry <- report, do: entry) ==
               held ++ [{:held, "lamps[1]", 1}]

      # A refusal tells an element the running program wrote from one it did not.
      for {element, how} <- [{0, "the candidate stops driving"}, {1, "the candidate holds"}] do
        {_outputs, runtime} =
          under_test(Runtime.start(held_plant(head, %{"w" => first})), 1, %{"pb" => 1})

        read = String.replace(wire, "lamps[0]", "lamps[#{element}]")
        sources = %{"w" => third, "x" => frozen <> "xic aux ote b\n"}

        assert {:error, [%Diagnostic{message: message}]} =
                 Edit.accept(runtime, held_plant(head <> read, sources))

        assert message =~ "wired to `lamps[#{element}]`, a global #{how}: holding it"
      end

      # An array none of whose elements is driven any more is held whole, as before.
      assert {[{:held, "lamps", [1, 0, 0]}], _outputs} = forecast.(first, other, "")
    end

    # Decision 723: a kept connection of a frozen var_output to a point another program
    # writes too, through a var_external: that program stopped, holding the point would
    # start the var_output at a value it does not hold, which a kept connection was
    # excepted from: `k3` came on, and a `dint` point its `int` var_output cannot hold fell
    # to 0, both unreported.
    test "a held point a kept connection and a program's var_external both wrote is refused " <>
           "where the hold would move another point, or cannot be kept" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global k2 bool at panel.q.0\nvar_global k3 bool at panel.q.1\n" <>
          "var_global level dint at panel.q.2\n" <>
          "program m1 x with fast\n  m1.in pb\n"

      second = "program m2 w with fast\n  m2.in pb\n"
      aux = "var_input in bool\nvar_output aux bool\nvar b bool\n"
      small = "var_input in bool\nvar_output aux int\nvar b bool\nxic in ote b\n"
      writes = "var_input in bool\nvar_external k2 bool\nvar z bool\nxic in ote k2\n"
      reads = "var_input in bool\nvar_external k2 bool\nvar z bool\nxic in xic k2 ote z\n"
      moves = "var_input in bool\nvar_external level dint\nvar z bool\nxic in move 70000 level\n"
      tests = "var_input in bool\nvar_external level dint\nvar z bool\neq level 3 ote z\n"

      fan = " no rung of `x` writes, wired to `k2`, a global "
      only = "only with a restart"

      for {wires, x, {was, now}, refusal} <- [
            {"  m1.aux k2\n  m1.aux k3\n", aux <> "xic in ote b\n", {writes, reads},
             {"is a var_output" <> fan,
              ", and to `k3`: holding it would move `k3`, so a held point is wired to a " <>
                "var_output that drives another point " <> only}},
            {"  m1.aux level\n", small, {moves, tests},
             {"is an int var_output no rung of `x` writes, wired to `level`, a dint global ",
              ": a held point is wired to a var_output of another type " <> only}},
            {"  m1.aux k2\n", aux <> "xic aux ote b\n", {writes, reads},
             {"is a var_output no rung of `x` writes and line 4 of `x` reads, wired to `k2`, a global ",
              ": holding it would change what that rung gives, so a held point is wired to a " <>
                "var_output a rung reads " <> only}}
          ] do
        {before, later} = refusal
        written = held_plant(head <> wires <> second, %{"x" => x, "w" => was})
        unwritten = held_plant(head <> wires <> second, %{"x" => x, "w" => now})

        {_outputs, runtime} = under_test(Runtime.start(written), 2, %{"pb" => 1})

        assert {:error, [%Diagnostic{line: 8, message: message}]} =
                 Edit.accept(runtime, unwritten)

        assert message == "`m1.aux` " <> before <> "the candidate stops driving" <> later

        # And the other way, where an untest would hold the point the candidate drives.
        {_outputs, runtime} = under_test(Runtime.start(unwritten), 2, %{"pb" => 1})

        assert {:error, [%Diagnostic{line: nil, message: message}]} =
                 Edit.accept(runtime, written)

        assert message ==
                 "`m1.aux` (line 8 of the running configuration) " <>
                   before <> "only the candidate drives" <> later
      end

      # A hold that can be kept is accepted as before: one point, of the var_output's type,
      # no rung reading it.
      wires = head <> "  m1.aux k2\n" <> second
      x = aux <> "xic in ote b\n"
      written = held_plant(wires, %{"x" => x, "w" => writes})
      {_outputs, runtime} = under_test(Runtime.start(written), 2, %{"pb" => 1})
      {edit, forecast} = accepted(runtime, held_plant(wires, %{"x" => x, "w" => reads}))
      assert forecast == [{:held, "k2", 1}, {:holds, "m1.aux", 1}]
      {_edit, runtime, ^forecast} = Edit.test(edit, runtime)
      assert {[%{"k2" => 1}], _runtime} = under_test(runtime, 1, %{"pb" => 0})
    end

    test "a kept connection of an array held element by element is refused only for an " <>
           "element a program wrote through a var_external" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps bool[2] at panel.q.0\nvar_global k bool at panel.q.2\n" <>
          "program m2 w with fast\n  m2.in pb\nprogram m1 x with fast\n  m1.in pb\n"

      shared = "var_input in bool\nvar_external lamps bool[2]\nvar z bool\n"
      aux = "var_input in bool\nvar_output aux bool\n"
      wires = "  m1.aux lamps[0]\n  m1.aux k\n"

      forecast = fn element ->
        original =
          held_plant(head <> wires, %{
            "x" => aux <> "xic in ote aux\n",
            "w" => shared <> "xic in ote lamps[#{element}]\n"
          })

        candidate =
          held_plant(head <> wires, %{"x" => aux, "w" => shared <> "xic in ote z\n"})

        {_outputs, runtime} = under_test(Runtime.start(original), 2, %{"pb" => 1})
        Edit.accept(runtime, candidate)
      end

      assert {:ok, _edit, _forecast} = forecast.(1)
      assert {:error, [%Diagnostic{line: 9}]} = forecast.(0)
    end

    # Decision 724, which bounds decision 387: `m1` has not run, its `ready` at 1 and its
    # point at 0, so that the untest's hold, the original's own wire to it being new to the
    # candidate, turned the lamp off for good, the edit cancelled.
    test "a test and an untest with no run of it between them leave an unrun instance's " <>
           "var_output as it was, a cancel too" do
      head =
        "task stop single go priority 0\nvar_global go bool at panel.i.0\n" <>
          "var_global k1 bool at panel.q.0\nvar_global k2 bool at panel.q.1\n" <>
          "program m1 motor with stop\n  m1.in go\n  m1.q k1\n"

      motor =
        "var_input in bool\nvar_output q bool\nvar_output ready bool 1\nxic in ote q\n"

      original = held_plant(head <> "  m1.ready k2\n", %{"motor" => motor})

      dropped = held_plant(head, %{"motor" => motor})

      retyped =
        held_plant(String.replace(head, "m1 motor", "m1 other"), %{"other" => motor})

      fresh = Runtime.start(original)
      {runtime, _outputs, _events} = Runtime.cycle(fresh, 10, %{"go" => 0})

      for candidate <- [dropped, retyped] do
        {edit, _forecast} = accepted(runtime, candidate)
        {edit, tested, _report} = Edit.test(edit, runtime)
        {untested, back, report} = Edit.untest(edit, tested)
        assert for({kind, _, _} = entry when kind in [:held, :holds] <- report, do: entry) == []
        assert Runtime.get!(back, "m1.ready") == 1

        # Cycles of the original later, and a restart, its cancel still leaves it.
        {later, _outputs, _events} = Runtime.cycle(back, 10, %{"go" => 0})

        for kept <- [back, later, Runtime.restart(later, :warm)] do
          {_config, kept, report} = Edit.cancel(untested, kept)
          refute Enum.any?(report, &match?({kind, _, _} when kind in [:held, :holds], &1))
          {_runtime, outputs, _events} = Runtime.cycle(kept, 10, %{"go" => 1})
          assert outputs == %{"k1" => 1, "k2" => 1}
        end

        # Tested again, and untested with no cycle between, it is as it was again.
        {again, tested, _report} = Edit.test(untested, back)
        {_edit, back, _report} = Edit.untest(again, tested)
        assert Runtime.get!(back, "m1.ready") == 1

        # Nor does one leave a trace after cycles that did not run the instance, `stop`'s
        # event not come.
        {cycled, _outputs, _events} = Runtime.cycle(tested, 10, %{"go" => 0})
        {cycled, _outputs, _events} = Runtime.cycle(cycled, 10, %{"go" => 0})
        {_edit, back, report} = Edit.untest(again, cycled)
        refute Enum.any?(report, &match?({kind, _, _} when kind in [:held, :holds], &1))
        {_runtime, outputs, _events} = Runtime.cycle(back, 10, %{"go" => 1})
        assert outputs == %{"k1" => 1, "k2" => 1}

        # After a restart the point holds, as decision 387 has it.
        {_edit, held, report} = Edit.untest(again, Runtime.restart(tested, :warm))
        assert {:held, "k2", 0} in report and {:holds, "m1.ready", 0} in report
        assert Runtime.get!(held, "m1.ready") == 0
      end

      # And so does one of an instance that ran as the candidate's.
      {edit, _forecast} = accepted(runtime, dropped)
      {edit, tested, _report} = Edit.test(edit, runtime)
      {ran, _outputs, _events} = Runtime.cycle(tested, 10, %{"go" => 1})
      {_edit, held, report} = Edit.untest(edit, ran)
      assert {:held, "k2", 0} in report and {:holds, "m1.ready", 0} in report
      {_runtime, outputs, _events} = Runtime.cycle(held, 10, %{"go" => 0})
      assert outputs["k2"] == 0
    end

    test "an untest holds only the elements of an array whose points the candidate moved, " <>
           "where its instance has not run" do
      head =
        "task stop single go priority 0\nvar_global go bool at panel.i.0\n" <>
          "var_global pb bool at panel.i.1\nvar_global lamps bool[3] at panel.q.0\n" <>
          "task fast interval 10 priority 1\nprogram m1 x with stop\n  m1.in go\n"

      frozen = "var_input in bool\nvar_output o bool[3] 0 1 1\nvar z bool\nxic in ote z\n"
      writer = "var_input in bool\nvar_external lamps bool[3]\nxic in ote lamps[0]\n"
      original = held_plant(head <> "  m1.o lamps\n", %{"x" => frozen})

      candidate =
        held_plant(head <> "program m2 w with fast\n  m2.in pb\n", %{
          "x" => frozen,
          "w" => writer
        })

      fresh = Runtime.start(original)
      {edit, _forecast} = accepted(fresh, candidate)
      {edit, tested, _report} = Edit.test(edit, fresh)
      {moved, _outputs, _events} = Runtime.cycle(tested, 10, %{"pb" => 1, "go" => 0})
      {untested, back, report} = Edit.untest(edit, moved)

      assert report == [
               {:held, "lamps[0]", 1},
               {:holds, "m1.o[0]", 1},
               {:instance_stopped, "m2", "w"}
             ]

      assert {_, _, [{:held, "lamps[0]", 1} | _]} = Edit.cancel(untested, back)
      {_runtime, outputs, _events} = Runtime.cycle(back, 10, %{"go" => 1})
      assert outputs == %{"lamps[0]" => 1, "lamps[1]" => 1, "lamps[2]" => 1}
    end

    # Decision 723: one connection of an array kept whole, some of whose elements its
    # program writes, and an element another program wrote through a var_external.
    test "an element a program wrote through a var_external holds where a kept connection " <>
           "copies it out frozen" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps bool[3] at panel.q.0\n" <>
          "program m1 x with fast\n  m1.in pb\n  m1.o lamps\n"

      second = "program m2 w with fast\n  m2.in pb\n  m2.i 0\n"
      x = "var_input in bool\nvar_output o bool[3]\nvar z bool\nxic in ote o[1]\n"
      shared = "var_input in bool\nvar_input i int\nvar_external lamps bool[3]\nvar z bool\n"
      stops = held_plant(head <> second, %{"x" => x, "w" => shared <> "xic in ote z\n"})
      removed = held_plant(head, %{"x" => x})
      on = %{"lamps[0]" => 1, "lamps[1]" => 1, "lamps[2]" => 0}
      first = [{:held, "lamps[0]", 1}]

      for {rung, held} <- [
            {"xic in ote lamps[0]\n", first},
            {"xic in ote lamps[i]\n", first ++ [{:held, "lamps[2]", 0}]}
          ],
          candidate <- [stops, removed] do
        original = held_plant(head <> second, %{"x" => x, "w" => shared <> rung})
        {_outputs, runtime} = under_test(Runtime.start(original), 2, %{"pb" => 1})
        {edit, forecast} = accepted(runtime, candidate)

        assert for({kind, _, _} = entry when kind in [:held, :holds] <- forecast, do: entry) ==
                 held ++ [{:holds, "m1.o[0]", 1}]

        {_edit, tested, ^forecast} = Edit.test(edit, runtime)
        assert {[^on, ^on], _runtime} = under_test(tested, 2, %{"pb" => 1})
      end
    end

    # Decision 723: a kept connection of a var_output wired to two points is its points'
    # own source only once the instance has run since the second was wired.
    test "a var_output an assembled edit wired to a second point is held at neither before " <>
           "its instance runs" do
      head =
        "task ev single go priority 0\nvar_global go bool at panel.i.0\n" <>
          "var_global pb bool at panel.i.1\nvar_global k2 bool at panel.q.0\n" <>
          "var_global k3 bool at panel.q.1\nprogram m1 x with ev\n  m1.in pb\n  m1.aux k2\n"

      writes = "var_input in bool\nvar_output aux bool\nxic in ote aux\n"
      spare = "var_input in bool\nvar_output aux bool\nvar z bool\nxic in ote z\n"
      both = held_plant(head <> "  m1.aux k3\n", %{"x" => writes})
      stops = held_plant(head <> "  m1.aux k3\n", %{"x" => spare})
      cycle = fn rt, inputs -> elem(Runtime.cycle(rt, 10, inputs), 0) end

      wired = fn pb ->
        runtime =
          held_plant(head, %{"x" => writes})
          |> Runtime.start()
          |> cycle.(%{"go" => 1, "pb" => pb})
          |> cycle.(%{"go" => 0})

        {edit, _forecast} = accepted(runtime, both)
        {edit, runtime, _report} = Edit.test(edit, runtime)
        {_config, runtime, _report} = Edit.assemble(edit, runtime)
        cycle.(runtime, %{"go" => 0})
      end

      runtime = wired.(1)
      assert {:error, [%Diagnostic{line: 9, message: message}]} = Edit.accept(runtime, stops)

      assert message ==
               "`m1.aux` is a var_output no rung of `x` writes, wired to `k3`, a global the " <>
                 "candidate stops driving, and to `k2`, which hold 0 and 1 until `m1` first " <>
                 "runs after a start, a restart or an edit: one var_output cannot hold both, so " <>
                 "the edit is accepted only once `m1` has run, or with a restart"

      # Once it has run, or where the two hold one value, it is accepted and both hold.
      for {runtime, value} <- [
            {cycle.(runtime, %{"go" => 1, "pb" => 1}) |> cycle.(%{"go" => 0}), 1},
            {wired.(0), 0}
          ] do
        {edit, forecast} = accepted(runtime, stops)
        assert {:held, "k2", value} in forecast and {:held, "k3", value} in forecast
        {_edit, tested, ^forecast} = Edit.test(edit, runtime)
        {_runtime, outputs, _events} = Runtime.cycle(tested, 10, %{"go" => 1, "pb" => 1 - value})
        assert outputs == %{"k2" => value, "k3" => value}
      end
    end

    # Decision 722: an array newly wired whole from a var_output no rung writes, some of
    # whose elements another program goes on writing.
    test "an array newly wired whole holds only the elements no program writes" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global l bool[3] at panel.q.0\n"

      added = "program m1 x with fast\n  m1.in pb\n  m1.o l\n"
      second = "program m2 w with fast\n  m2.in pb\n"
      writer = "var_input in bool\nvar_external l bool[3]\nxic in ote l[0]\n"
      original = held_plant(head <> second, %{"w" => writer})
      {_outputs, runtime} = under_test(Runtime.start(original), 1, %{"pb" => 1})

      # A rung that reads `o[0]` reads no element held, and is no refusal.
      for rung <- ["xic in ote z\n", "xic o[0] ote z\n"] do
        x = "var_input in bool\nvar_output o bool[3] 0 1 0\nvar z bool\n" <> rung
        candidate = held_plant(head <> added <> second, %{"w" => writer, "x" => x})
        {edit, forecast} = accepted(runtime, candidate)

        assert forecast == [
                 {:held, "l[1]", 0},
                 {:held, "l[2]", 0},
                 {:holds, "m1.o[1]", 0},
                 {:instance_added, "m1", "x"}
               ]

        {_edit, tested, ^forecast} = Edit.test(edit, runtime)
        {[_first, on], _runtime} = under_test(tested, 2, %{"pb" => 1})
        assert on == %{"l[0]" => 1, "l[1]" => 0, "l[2]" => 0}
      end
    end

    # Decision 725: a bit of a global word, whoever drove it, by the global's name.
    test "a bit of a global no program drives any more is held, and a var_output that copies " <>
           "it out starts at its value" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global l word at panel.q.0\nvar_global g word[2] at panel.q.1\n" <>
          "var_global n int at panel.q.3\n"

      second = "program m2 w with fast\n  m2.in pb\n"
      first = "program m1 x with fast\n  m1.in pb\n"

      shared =
        "var_input in bool\nvar_external l word\nvar_external g word[2]\nvar_external n int\n"

      x =
        "var_input in bool\nvar_output w word\nvar_output m int\nvar z bool\nxic in ote w.0\nxic in ote m.0\n"

      for {wires, was, now, held, outputs} <- [
            {"", "xic in ote l.0\nxic in ote l.1\n", "xic in ote l.0\n", [{:held, "l.1", 1}],
             %{"l" => 3}},
            {"", "xic in ote g[1].0\nxic in ote g[1].3\n", "xic in ote g[1].0\n",
             [{:held, "g[1].3", 1}], %{"g[1]" => 9}},
            # Kept connections, whose programs write another bit of the word.
            {"  m1.w l\n", "xic in ote l.1\n", "xic in ote g[0].1\n",
             [{:held, "l.1", 1}, {:holds, "m1.w.1", 1}], %{"l" => 3}},
            {"  m1.w g[1]\n", "xic in ote g[1].1\n", "xic in ote l.1\n",
             [{:held, "g[1].1", 1}, {:holds, "m1.w.1", 1}], %{"g[1]" => 3}},
            {"  m1.m n\n", "xic in ote n.15\n", "xic in ote l.1\n",
             [{:held, "n.15", 1}, {:holds, "m1.m.15", 1}], %{"n" => -32_767}}
          ] do
        plant = fn rungs ->
          held_plant(head <> first <> wires <> second, %{"x" => x, "w" => shared <> rungs})
        end

        {_outputs, runtime} = under_test(Runtime.start(plant.(was)), 2, %{"pb" => 1})
        {edit, forecast} = accepted(runtime, plant.(now))
        assert forecast == held
        {edit, tested, ^forecast} = Edit.test(edit, runtime)
        {[_first, seen], tested} = under_test(tested, 2, %{"pb" => 1})
        assert Map.take(seen, Map.keys(outputs)) == outputs

        # And the untest gives the var_output back.
        {_edit, back, _report} = Edit.untest(edit, tested)
        assert Runtime.get!(back, "m1.w") == 1 and Runtime.get!(back, "m1.m") == 1
      end
    end

    test "a bit newly copied out frozen holds, and a connection that cannot hold one is refused" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global l byte at panel.q.0\nvar_global k byte at panel.q.1\n" <>
          "var_global d dword at panel.q.2\n"

      second = "program m2 w with fast\n  m2.in pb\n"
      first = "program m1 x with fast\n  m1.in pb\n"
      shared = "var_input in bool\nvar_external l byte\nvar_external d dword\nvar y bool\n"
      x = "var_input in bool\nvar_output w byte 240\nvar z bool\nxic in ote w.0\n"

      plant = fn wires, x, rungs ->
        held_plant(head <> first <> wires <> second, %{"x" => x, "w" => shared <> rungs})
      end

      runtime = fn config ->
        {_outputs, runtime} = under_test(Runtime.start(config), 2, %{"pb" => 1})
        runtime
      end

      # `l` at 15, then wired from `w`, whose program writes bit 0 alone.
      moved = runtime.(plant.("", x, "xic in move 15 l\n"))
      {edit, forecast} = accepted(moved, plant.("  m1.w l\n", x, "xic in ote y\n"))

      assert for({:held, name, value} <- forecast, do: {name, value}) ==
               for(n <- 1..7, do: {"l.#{n}", if_low(n in 1..3)})

      {_edit, tested, ^forecast} = Edit.test(edit, moved)
      assert in_turn(tested, [1, 0]) == [%{"l" => 15}, %{"l" => 14}]

      # Bits no configuration drove, which `w` starts at 1, stay off too.
      kept = "xic in ote l.0\n"
      runtime_kept = runtime.(plant.("", x, kept))
      {edit, forecast} = accepted(runtime_kept, plant.("  m1.w l\n", x, kept))
      assert for({:held, name, 0} <- forecast, do: name) == for(n <- 1..7, do: "l.#{n}")
      {_edit, tested, ^forecast} = Edit.test(edit, runtime_kept)
      assert in_turn(tested, [1, 0]) == [%{"l" => 1}, %{"l" => 0}]

      # An element's connection, whose bits a write through a tag subscript reaches.
      any = "var_input in bool\nvar i int 1\nvar_output g byte[2]\nxic in ote g[1].4\n"
      wire = "  m1.g[1] l\n"
      runtime_any = runtime.(plant.(wire, any <> "xic in ote g[i].3\n", "xic in ote y\n"))
      {_edit, forecast} = accepted(runtime_any, plant.(wire, any, "xic in ote y\n"))
      assert {:held, "l.3", 1} in forecast

      # Another bit read is no refusal; that bit, its word, a second point and a word of
      # another type are.
      stops = "xic in ote y\n"

      for {wires, more, refusal} <- [
            {"  m1.w l\n", "xic w.0 ote z\n", nil},
            {"  m1.w l\n", "xic w.1 ote z\n",
             "`m1.w.1` is a bit of a var_output no rung of `x` writes and line 5 of `x` reads, " <>
               "wired to `l.1`, a global the candidate stops driving: "},
            {"  m1.w l\n", "xic in eq w 3 ote z\n",
             "`m1.w.1` is a bit of a var_output no rung of `x` writes and line 5 of `x` reads, "},
            {"  m1.w l\n  m1.w k\n", "",
             "`m1.w.1` is a bit of a var_output no rung of `x` writes, wired to `l.1`, a global " <>
               "the candidate stops driving, and to `k.1`: holding it would move `k.1`, "},
            {"  m1.w d\n", "",
             "`m1.w.1` is a bit of a byte var_output no rung of `x` writes, wired to `d.1`, a " <>
               "dword global the candidate stops driving: "}
          ] do
        written = plant.(wires, x <> more, "xic in ote l.1\nxic in ote d.1\n")
        answer = Edit.accept(runtime.(written), plant.(wires, x <> more, stops))
        assert refused_as(answer, refusal)
      end
    end

    defp if_low(true), do: 1
    defp if_low(false), do: 0

    defp in_turn(runtime, values) do
      {outputs, _runtime} =
        Enum.map_reduce(values, runtime, fn pb, runtime ->
          {runtime, outputs, _events} = Runtime.cycle(runtime, 10, %{"pb" => pb})
          {Map.take(outputs, ["l"]), runtime}
        end)

      outputs
    end

    defp refused_as({:ok, _edit, _forecast}, nil), do: true

    defp refused_as({:error, [%Diagnostic{message: message}]}, start) when start != nil,
      do: String.starts_with?(message, start)

    defp refused_as(_answer, _refusal), do: false

    test "an array an untest holds whole is reported by its other elements where it leaves " <>
           "one as it was" do
      head =
        "task stop single go priority 0\nvar_global go bool at panel.i.0\n" <>
          "var_global lamps bool[2] at panel.q.0\nvar_global pb bool at panel.i.1\n" <>
          "task fast interval 10 priority 1\n"

      frozen = "var_output ready bool 1\nvar z bool\nvar_input in bool\nxic in ote z\n"
      writer = "var_input in bool\nvar_output o bool[2]\nxic in ote o[1]\nxic in ote o[0]\n"

      original =
        held_plant(
          head <> "program m1 x with stop\n  m1.in go\n  m1.ready lamps[0]\n",
          %{"x" => frozen}
        )

      candidate =
        held_plant(
          head <>
            "program m1 x with stop\n  m1.in go\n" <>
            "program m2 w with fast\n  m2.in pb\n  m2.o lamps\n",
          %{"x" => frozen, "w" => writer}
        )

      {edit, _forecast} = accepted(Runtime.start(original), candidate)
      {edit, tested, _report} = Edit.test(edit, Runtime.start(original))
      {untested, back, report} = Edit.untest(edit, tested)
      assert report == [{:held, "lamps[1]", 0}, {:instance_stopped, "m2", "w"}]
      assert Runtime.get!(back, "m1.ready") == 1
      assert {_, _, [{:held, "lamps[1]", 0} | _]} = Edit.cancel(untested, back)
    end

    # Decision 725, in a plant: a bit no rung writes any more of a word still wired, which
    # is named by its path, and by its global's name.
    test "a bit of a word var_output the candidate writes no more is held, by its path" do
      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global lamps word at panel.q.0\nprogram m1 x with fast\n  m1.in pb\n  m1.w lamps\n"

      first = "var_input in bool\nvar_output w word\nxic in ote w.0\n"
      original = held_plant(head, %{"x" => first <> "xic in ote w.1\n"})
      {_outputs, runtime} = under_test(Runtime.start(original), 1, %{"pb" => 1})
      {_edit, forecast} = accepted(runtime, held_plant(head, %{"x" => first}))
      assert forecast == [{:held, "lamps.1", 1}, {:held, "m1.w.1", 1}]
    end

    # RV-3's review: an array var_output wired whole drives, in the configuration a step
    # starts, only the elements its program writes, so the elements an added or retyped
    # instance copies out frozen are held as element connections' are, where until then
    # one element written drove the whole array and the rest moved with nothing reported.
    @lamps3 "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
              "var_global lamps bool[3] at panel.q.0\n"
    @lit3 "var_input in bool\nvar_output o bool[3]\nxic in ote o[0]\nxic in ote o[1]\n" <>
            "xic in ote o[2]\n"

    test "an instance retyped to one that writes some elements of an array wired whole: each " <>
           "element it copies out frozen is held" do
      part = "var_input in bool\nvar_output o bool[3] 1 1 1\nxic in ote o[0]\n"

      original =
        held_plant(@lamps3 <> "program m1 w with fast\n  m1.in pb\n  m1.o lamps\n", %{
          "w" => @lit3
        })

      candidate =
        held_plant(@lamps3 <> "program m1 p with fast\n  m1.in pb\n  m1.o lamps\n", %{"p" => part})

      {runtime, %{"lamps[1]" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, forecast} = accepted(runtime, candidate)

      assert forecast == [
               {:held, "lamps[1]", 0},
               {:held, "lamps[2]", 0},
               {:holds, "m1.o[1]", 0},
               {:holds, "m1.o[2]", 0},
               {:instance_added, "m1", "p"},
               {:instance_stopped, "m1", "w"}
             ]

      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _runtime} = under_test(tested, 3, %{"pb" => 1})

      assert Enum.uniq(outputs) == [%{"lamps[0]" => 1, "lamps[1]" => 0, "lamps[2]" => 0}]

      # Every element written by its subscripts drives every element, and any written
      # through a tag subscript the array whole: nothing is held.
      for every <- [
            String.replace(@lit3, "bool[3]", "bool[3] 1 1 1"),
            "var_input in bool\nvar k int\nvar_output o bool[3] 1 1 1\nxic in ote o[k]\n"
          ] do
        candidate =
          held_plant(@lamps3 <> "program m1 p with fast\n  m1.in pb\n  m1.o lamps\n", %{
            "p" => every
          })

        assert {_edit, [{:instance_added, "m1", "p"}, {:instance_stopped, "m1", "w"}]} =
                 accepted(runtime, candidate)
      end
    end

    # RV-3's review: assemble and cancel report each held point, so each holder of the
    # configuration they keep is started at its point's value again, `:holds`, where a
    # restart since the edit's last switch started the var_output and the point each at its
    # own first value; until the review the point moved at the holder's next run.
    test "assemble and cancel after a restart under the edit hold each held point again" do
      original = held_plant(@two_motors, %{"motor" => @relay_ld})

      candidate =
        held_plant(String.replace(@two_motors, "  m1.run k1\n", "  m1.aux k1\n"), %{
          "motor" => @spare_ld
        })

      for mode <- [:warm, :cold] do
        {runtime, %{"k1" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
        {edit, _forecast} = accepted(runtime, candidate)
        {edit, tested, _report} = Edit.test(edit, runtime)
        restarted = Runtime.restart(tested, mode)
        assert restarted.instances["m1"].env["aux"] == 1
        {_config, assembled, report} = Edit.assemble(edit, restarted)
        assert report == [{:held, "k1", 0}, {:holds, "m1.aux", 0}], inspect(mode)
        {outputs, _runtime} = under_test(assembled, 3, %{"pb" => 0})
        assert Enum.map(outputs, & &1["k1"]) == [0, 0, 0]

        # A cycle after the restart ran the holder, so the point is its value already, and
        # nothing is written.
        {cycled, %{"k1" => 1}, _} = Runtime.cycle(restarted, 10, %{"pb" => 0})
        assert {_config, _assembled, [{:held, "k1", 1}]} = Edit.assemble(edit, cycled)
      end

      # Cancel after an untest, the original's spare holding the point the candidate drove.
      {runtime, _, _} = Runtime.cycle(Runtime.start(candidate), 0, %{"pb" => 0})
      {edit, _forecast} = accepted(runtime, original)
      {edit, tested, _} = Edit.test(edit, runtime)
      {tested, %{"k1" => 0}, _} = Runtime.cycle(tested, 10, %{"pb" => 0})
      {edit, untested, report} = Edit.untest(edit, tested)
      assert report == [{:held, "k1", 0}, {:holds, "m1.aux", 0}]
      restarted = Runtime.restart(untested, :cold)
      {_config, cancelled, report} = Edit.cancel(edit, restarted)
      assert report == [{:held, "k1", 0}, {:holds, "m1.aux", 0}]
      {outputs, _runtime} = under_test(cancelled, 3, %{"pb" => 1})
      assert Enum.map(outputs, & &1["k1"]) == [0, 0, 0]
    end

    # RV-3's review: the give-back reads a restart from the resource's restart count,
    # where until then it read the instance's `first`, which one cycle after the restart
    # cleared again, and which a switch before the instance's first scan found set already.
    test "no restart's value is given back, whatever cycles came after it or before the switch" do
      retained = String.replace(@spare_ld, "var_output aux", "var_output retain aux")
      original = held_plant(@swapped, %{"motor" => retained})

      candidate =
        held_plant(String.replace(@swapped, "  m1.run k1\n  m1.aux k2\n", "  m1.aux k1\n"), %{
          "motor" => retained
        })

      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})

      # Since decision 387 each untest holds `k2` too, which the candidate leaves unwired and
      # the original wires from the spare no rung writes: at the spare's 1 where the original
      # had cycled, and at 0 where it had not, the spare given back and then held at it
      # (until RV-10 `[{:hold_undone, "m1.aux", 1}]` and `[]`).
      for {start, untest} <- [
            {runtime, [{:held, "k2", 1}, {:hold_undone, "m1.aux", 1}]},
            {Runtime.start(original),
             [{:held, "k2", 0}, {:hold_undone, "m1.aux", 1}, {:holds, "m1.aux", 0}]}
          ] do
        {edit, [{:held, "k1", 0}, {:holds, "m1.aux", 0}]} = accepted(start, candidate)
        {edit, tested, _} = Edit.test(edit, start)
        {cycled, _, _} = Runtime.cycle(tested, 10, %{"pb" => 0})
        assert {_edit, _, ^untest} = Edit.untest(edit, cycled)

        restarted = Runtime.restart(tested, :warm)
        {cycled, _, _} = Runtime.cycle(restarted, 10, %{"pb" => 0})
        assert cycled.instances["m1"].env["aux"] == 0

        for after_restart <- [restarted, cycled] do
          assert {_edit, untested, [{:held, "k2", 0}]} = Edit.untest(edit, after_restart)
          assert untested.instances["m1"].env["aux"] == 0
        end
      end
    end
  end

  # Decisions 386 and 387 (the maintainer, 2026-11-01), RV-3's questions 13 and 14: a point
  # rewired from one var_output no rung writes to another, and a point no connection drove
  # that is newly wired from one, is held at its value until a rung writes the var_output,
  # and the forecast and every report say held, as decision 347 holds one: a scalar and an
  # element, both ways, given back by an untest, held again by assemble and cancel after a
  # restart, and refused where the var_output's type cannot hold the point's value
  # (decision 374). Until RV-10 each such point moved at the first cycle with an empty
  # forecast.
  describe "a point rewired between, or newly wired from, unwritten var_outputs (decisions " <>
             "386 and 387)" do
    @spares_ld "var_input start bool\nvar_output run bool\nvar_output aux bool 1\n" <>
                 "var_output aux2 bool\nvar_output lv dint 9\nvar_output o bool[2] 1 1\n" <>
                 "xic start ote run\n"

    @one_motor """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global k2 bool at panel.q.1
    var_global level dint 5
    var_global lamps bool[2] at panel.q.2
    program m1 motor with fast
      m1.start pb
      m1.run k1
    """

    defp spares(connections),
      do: held_plant(@one_motor <> connections, %{"motor" => @spares_ld})

    test "a scalar rewired from one unwritten var_output to another holds, both ways" do
      original = spares("  m1.aux k2\n")
      candidate = spares("  m1.aux2 k2\n")
      {runtime, %{"k2" => 1}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})

      forecast = [{:held, "k2", 1}, {:holds, "m1.aux2", 1}]
      {edit, ^forecast} = accepted(runtime, candidate)
      {edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, tested} = under_test(tested, 3, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [1, 1, 1]

      # The untest gives the spare back and holds k2 through the original's own spare,
      # which the candidate did not wire, at 1 already; assemble after it all again.
      {edit, untested, report} = Edit.untest(edit, tested)
      assert report == [{:held, "k2", 1}, {:hold_undone, "m1.aux2", 0}]
      {outputs, untested} = under_test(untested, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [1, 1]
      {edit, tested, _} = Edit.test(edit, untested)
      {_config, assembled, report} = Edit.assemble(edit, tested)
      assert {:held, "k2", 1} in report
      {outputs, _} = under_test(assembled, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [1, 1]
    end

    test "a scalar newly wired from an unwritten var_output holds, a bool and a dint, and " <>
           "the untest and cancel hold nothing they need not" do
      original = spares("")
      candidate = spares("  m1.aux k2\n  m1.lv level\n")
      {runtime, %{"k2" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})

      forecast = [
        {:held, "k2", 0},
        {:held, "level", 5},
        {:holds, "m1.aux", 0},
        {:holds, "m1.lv", 5}
      ]

      {edit, ^forecast} = accepted(runtime, candidate)
      {edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, tested} = under_test(tested, 3, %{"pb" => 1})
      assert Enum.map(outputs, & &1["k2"]) == [0, 0, 0]
      assert Runtime.get!(tested, "level") == 5

      # Untested, the original wires neither: each is given back, and nothing drives the
      # points, which keep their values.
      {edit, untested, report} = Edit.untest(edit, tested)
      assert report == [{:hold_undone, "m1.aux", 1}, {:hold_undone, "m1.lv", 9}]
      {_config, cancelled, []} = Edit.cancel(edit, untested)
      assert {Runtime.get!(cancelled, "k2"), Runtime.get!(cancelled, "level")} == {0, 5}
    end

    test "an element rewired, and an element of an array wired whole for the first time, hold" do
      original = spares("  m1.aux lamps[0]\n")
      candidate = spares("  m1.aux2 lamps[0]\n  m1.o[1] lamps[1]\n")

      {runtime, %{"lamps[0]" => 1, "lamps[1]" => 0}, _} =
        Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})

      forecast = [
        {:held, "lamps[0]", 1},
        {:held, "lamps[1]", 0},
        {:holds, "m1.aux2", 1},
        {:holds, "m1.o[1]", 0}
      ]

      {edit, ^forecast} = accepted(runtime, candidate)
      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _} = under_test(tested, 2, %{"pb" => 1})
      assert Enum.map(outputs, &{&1["lamps[0]"], &1["lamps[1]"]}) == [{1, 0}, {1, 0}]

      # An array var_output newly wired whole: each element its program does not write.
      whole = spares("  m1.o lamps\n")
      {edit, forecast} = accepted(runtime, whole)
      assert forecast == [{:held, "lamps", [1, 0]}, {:holds, "m1.o", [1, 0]}]
      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _} = under_test(tested, 2, %{"pb" => 1})
      assert Enum.map(outputs, &{&1["lamps[0]"], &1["lamps[1]"]}) == [{1, 0}, {1, 0}]
    end

    # Decision 387 for an array var_output wired whole whose program writes some of its
    # elements by literal subscripts: only each element it does not write is held, so
    # `lamps[0]` follows its rung from the first cycle and `lamps[1]` keeps its 0 where
    # `m1.o[1]`'s initial 1 would have moved it.
    test "an array wired whole for the first time, its program writing one element, holds " <>
           "the other" do
      writes_one =
        held_plant(@one_motor <> "  m1.o lamps\n", %{
          "motor" => @spares_ld <> "xic start ote o[0]\n"
        })

      {runtime, %{"lamps[0]" => 0, "lamps[1]" => 0}, _} =
        Runtime.cycle(Runtime.start(spares("")), 0, %{"pb" => 0})

      forecast = [{:held, "lamps[1]", 0}, {:holds, "m1.o[1]", 0}]
      {edit, ^forecast} = accepted(runtime, writes_one)
      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _} = under_test(tested, 2, %{"pb" => 1})
      assert Enum.map(outputs, &{&1["lamps[0]"], &1["lamps[1]"]}) == [{1, 0}, {1, 0}]
    end

    test "assemble and cancel after a restart under the edit hold each point again" do
      original = spares("  m1.aux k2\n")
      candidate = spares("  m1.aux2 k2\n")
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, _} = accepted(runtime, candidate)
      {edit, tested, _} = Edit.test(edit, runtime)

      # A cold restart puts k2 at 0 and the candidate's spare at its 0: held at 0, no write.
      restarted = Runtime.restart(tested, :cold)
      {_config, assembled, report} = Edit.assemble(edit, restarted)
      assert {:held, "k2", 0} in report
      refute Enum.any?(report, &match?({:holds, _, _}, &1))
      {outputs, _} = under_test(assembled, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [0, 0]

      # A warm restart of a retained spare keeps the hold's 1 while k2 goes to 0: assemble
      # starts the spare at 0 again, so k2 stays where every report says.
      retained = String.replace(@spares_ld, "var_output aux2", "var_output retain aux2")
      original = held_plant(@one_motor <> "  m1.aux k2\n", %{"motor" => retained})
      candidate = held_plant(@one_motor <> "  m1.aux2 k2\n", %{"motor" => retained})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, _} = accepted(runtime, candidate)
      {edit, tested, _} = Edit.test(edit, runtime)
      restarted = Runtime.restart(tested, :warm)
      assert {restarted.instances["m1"].env["aux2"], Runtime.get!(restarted, "k2")} == {1, 0}
      {_config, assembled, report} = Edit.assemble(edit, restarted)
      assert {:holds, "m1.aux2", 0} in report and {:held, "k2", 0} in report
      {outputs, _} = under_test(assembled, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [0, 0]

      {edit, untested, _} = Edit.untest(edit, tested)
      restarted = Runtime.restart(untested, :warm)
      {_config, cancelled, report} = Edit.cancel(edit, restarted)
      assert {:held, "k2", 0} in report
      {outputs, _} = under_test(cancelled, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [0, 0]
    end

    test "a newly wired or rewired var_output of another type than its point's is refused, " <>
           "both ways (decision 374)" do
      narrow = String.replace(@spares_ld, "xic start", "var_output small int 9\nxic start")
      plain = held_plant(@one_motor, %{"motor" => narrow})
      wired = held_plant(@one_motor <> "  m1.small level\n", %{"motor" => narrow})
      {runtime, _, _} = Runtime.cycle(Runtime.start(plain), 0, %{"pb" => 0})

      assert {:error, [%Logex.Diagnostic{line: 10, message: message}]} =
               Edit.accept(runtime, wired)

      assert message ==
               "`m1.small` is an int var_output no rung of `motor` writes, wired to `level`, " <>
                 "a dint global the candidate holds: a held point is wired to a var_output of " <>
                 "another type only with a restart"

      # The running configuration's own such wire, which an untest would hold anew.
      {runtime, _, _} = Runtime.cycle(Runtime.start(wired), 0, %{"pb" => 0})

      assert {:error, [%Logex.Diagnostic{line: nil, message: message}]} =
               Edit.accept(runtime, plain)

      assert message ==
               "`m1.small` (line 10 of the running configuration) is an int var_output no rung " <>
                 "of `motor` writes, wired to `level`, a dint global an untest holds: a held " <>
                 "point is wired to a var_output of another type only with a restart"
    end
  end

  # Decision 388 (the maintainer, 2026-11-01), RV-3's question 15: a hold starts the
  # var_output at its point's value, so where a rung of its program reads that
  # var_output, `xic aux ote lamp`, the hold would change what the rung gives, reported
  # only as `{:holds, "m1.aux", 0}`; accept refuses the edit instead, naming the
  # var_output and the line that reads it, so it is taken only with a restart: a scalar,
  # an element read by its name or through a tag subscript, and a bit of a word, both
  # ways, a decision 347 hold and a decision 387 one alike. An element the rung does not
  # read is held as before, and a kept instance's own connection both configurations make
  # is not refused. Until RV-10 the hold was taken and the lamp moved.
  describe "a held var_output a rung reads (decision 388)" do
    @reader_ld "var_input start bool\nvar_output run bool\nvar_output aux bool 1\n" <>
                 "var_output o bool[2] 1 1\nvar_output w word 8\nvar_output lamp bool\n" <>
                 "var i dint\nxic start ote run\nREAD ote lamp\n"

    @reader_plant """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global k2 bool at panel.q.1
    var_global ws word
    program m1 motor with fast
      m1.start pb
      m1.run k1
    """

    defp reader(read, connections),
      do:
        held_plant(@reader_plant <> connections, %{
          "motor" => String.replace(@reader_ld, "READ", read)
        })

    defp refusal(runtime, candidate) do
      assert {:error, diagnostics} = Edit.accept(runtime, candidate)
      for %Logex.Diagnostic{line: line, message: message} <- diagnostics, do: {line, message}
    end

    test "a scalar, an element and a word's bit a rung reads are refused, newly wired" do
      for {read, wire, held} <- [
            {"xic aux", "m1.aux k2", "k2"},
            {"xic o[1]", "m1.o[1] k2", "k2"},
            {"xic o[i]", "m1.o[1] k2", "k2"},
            {"xic w.3", "m1.w ws", "ws"}
          ] do
        member = wire |> String.split(" ") |> hd()
        {runtime, _, _} = Runtime.cycle(Runtime.start(reader(read, "")), 0, %{"pb" => 0})

        assert refusal(runtime, reader(read, "  #{wire}\n")) == [
                 {9,
                  "`#{member}` is a var_output no rung of `motor` writes and line 9 of " <>
                    "`motor` reads, wired to `#{held}`, a global the candidate holds: holding " <>
                    "it would change what that rung gives, so a held point is wired to a " <>
                    "var_output a rung reads only with a restart"}
               ],
               read
      end
    end

    test "an element the rung does not read is held as before" do
      {runtime, _, _} = Runtime.cycle(Runtime.start(reader("xic o[0]", "")), 0, %{"pb" => 0})

      assert {:ok, _edit, [{:held, "k2", 0}, {:holds, "m1.o[1]", 0}]} =
               Edit.accept(runtime, reader("xic o[0]", "  m1.o[1] k2\n"))
    end

    test "a decision 347 hold a rung reads is refused, both ways, and a kept instance's own " <>
           "source is not" do
      # The original drives k2 from m2, the candidate from m1's `aux` that line 9 reads.
      driven = @reader_plant <> "program m2 relay with fast\n  m2.start pb\n  m2.run k2\n"

      relay =
        "var_input start bool\nvar_output run bool\nxic start ote run\n"

      sources = fn connections ->
        held_plant(driven <> connections, %{
          "motor" => String.replace(@reader_ld, "READ", "xic aux"),
          "relay" => relay
        })
      end

      original = sources.("")

      candidate =
        held_plant(String.replace(driven, "  m2.run k2\n", "") <> "  m1.aux k2\n", %{
          "motor" => String.replace(@reader_ld, "READ", "xic aux"),
          "relay" => relay
        })

      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})

      assert refusal(runtime, candidate) == [
               {11,
                "`m1.aux` is a var_output no rung of `motor` writes and line 9 of `motor` " <>
                  "reads, wired to `k2`, a global the candidate stops driving: holding it " <>
                  "would change what that rung gives, so a held point is wired to a " <>
                  "var_output a rung reads only with a restart"}
             ]

      # The other way: the running configuration's own reading wire, which an untest holds.
      {runtime, _, _} = Runtime.cycle(Runtime.start(candidate), 0, %{"pb" => 1})

      assert refusal(runtime, original) == [
               {nil,
                "`m1.aux` (line 11 of the running configuration) is a var_output no rung of " <>
                  "`motor` writes and line 9 of `motor` reads, wired to `k2`, a global only " <>
                  "the candidate drives: holding it would change what that rung gives, so a " <>
                  "held point is wired to a var_output a rung reads only with a restart"}
             ]

      # A kept instance's own connection, the candidate's version reading `aux` it no longer
      # writes: it holds the point's value from its first run on, so the rung reads what it
      # read.
      writer = String.replace(@reader_ld, "READ ote lamp", "xic start ote aux")
      reads = String.replace(@reader_ld, "READ", "xic aux")
      own = @reader_plant <> "  m1.aux k2\n"

      {runtime, _, _} =
        Runtime.cycle(Runtime.start(held_plant(own, %{"motor" => writer})), 0, %{"pb" => 1})

      assert {:ok, _edit, forecast} = Edit.accept(runtime, held_plant(own, %{"motor" => reads}))
      assert {:held, "k2", 1} in forecast
    end
  end

  # The review of RV-10, decision 388's reach: a var_output a rung reads as a tag subscript,
  # in a read's slot and in a write's, as a bit number, and in a `:value` slot, a compare's,
  # an add's and a move's, is read, and so is an array var_output held whole one of whose
  # elements a rung reads; until the review only a `:read` slot's operand itself was looked
  # at, so the hold moved the lamp. And each program type is read once, whatever number of
  # held wires its instances make.
  describe "decision 388's reads (the review of RV-10)" do
    @reach_ld "var_input start bool\nvar_output run bool\nvar_output idx dint 1\n" <>
                "var_output n dint 1\nvar a bool[3] 0 1 0\nvar w word 2\n" <>
                "var_output o bool[3] 1 1 1\nvar_output y dint\nvar_output lamp bool\n" <>
                "xic start ote run\nREAD\n"

    @reach_plant """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global k2 bool at panel.q.1
    var_global lamps bool[3] at panel.q.2
    var_global g dint
    var_global y2 dint
    program m1 motor with fast
      m1.start pb
      m1.run k1
      m1.y y2
    """

    defp reaching(read, connections),
      do:
        held_plant(@reach_plant <> connections, %{
          "motor" => String.replace(@reach_ld, "READ", read)
        })

    defp read_refusal(member, held),
      do:
        "`#{member}` is a var_output no rung of `motor` writes and line 11 of `motor` reads, " <>
          "wired to `#{held}`, a global the candidate holds: holding it would change what " <>
          "that rung gives, so a held point is wired to a var_output a rung reads only with " <>
          "a restart"

    test "a tag subscript, in a read and in a write, and a bit number read their tag" do
      for {read, wire} <- [
            {"xic a[idx] ote lamp", "m1.idx g"},
            {"xic start ote o[idx]", "m1.idx g"},
            {"xic w.[n] ote lamp", "m1.n g"}
          ] do
        {runtime, _, _} = Runtime.cycle(Runtime.start(reaching(read, "")), 0, %{"pb" => 1})
        [member, held] = String.split(wire, " ")

        assert refusal(runtime, reaching(read, "  #{wire}\n")) == [
                 {12, read_refusal(member, held)}
               ],
               read
      end
    end

    test "a compare's, an add's and a move's value read their tag" do
      for read <- ["gt idx 5 ote lamp", "xic start add idx 1 y", "xic start move idx y"] do
        {runtime, _, _} = Runtime.cycle(Runtime.start(reaching(read, "")), 0, %{"pb" => 1})

        assert refusal(runtime, reaching(read, "  m1.idx g\n")) == [
                 {12, read_refusal("m1.idx", "g")}
               ],
               read
      end
    end

    test "an array var_output held whole is read by a read of any element of it" do
      for read <- ["xic o[1] ote lamp", "xic o[n] ote lamp"] do
        {runtime, _, _} = Runtime.cycle(Runtime.start(reaching(read, "")), 0, %{"pb" => 1})

        assert refusal(runtime, reaching(read, "  m1.o lamps\n")) == [
                 {12, read_refusal("m1.o", "lamps")}
               ],
               read
      end

      # A read of no element of it holds it as before.
      {runtime, _, _} =
        Runtime.cycle(Runtime.start(reaching("xic a[0] ote lamp", "")), 0, %{"pb" => 1})

      assert {:ok, _edit, [{:held, "lamps", [0, 0, 0]}, {:holds, "m1.o", [0, 0, 0]}]} =
               Edit.accept(runtime, reaching("xic a[0] ote lamp", "  m1.o lamps\n"))
    end

    # Growth: accept reads each program type once, so the cost a held wire adds grows with
    # the program's rungs by one walk of them however many instances of the type hold a
    # wire, where until the review each wire walked its program again: 40 instances of a
    # 400-rung type cost some 1.2 million reductions more than one did (the review's
    # measure). The rungs that grow write one tag, so that no state grows with them.
    test "accept reads a program type once however many of its instances hold a wire" do
      program = fn rungs ->
        source =
          "var_input start bool\nvar_output run bool\nvar_output aux bool 1\n" <>
            "var a bool[2]\nxic start ote run\n" <>
            Enum.map_join(1..rungs, "\n", fn _ -> "xic start xio a[0] ote a[1]" end) <> "\n"

        {:ok, program} = Logex.compile(source, name: "motor")
        program
      end

      plants = fn {n, rungs}, wired ->
        globals = Enum.map_join(1..n, "\n", &"var_global k#{&1} bool")

        instances =
          Enum.map_join(1..n, "\n", fn i ->
            "program m#{i} motor with fast\n  m#{i}.start 0" <> wired.(i)
          end)

        plant("task fast interval 10 priority 1\n#{globals}\n#{instances}\n", %{
          "motor" => program.(rungs)
        })
      end

      least = fn fun ->
        Enum.min(
          for _ <- 1..5 do
            {:reductions, before} = Process.info(self(), :reductions)
            fun.()
            {:reductions, later} = Process.info(self(), :reductions)
            later - before
          end
        )
      end

      # What the held wires add to an accept of `n` instances of a type of `rungs` rungs.
      held = fn size ->
        bare = plants.(size, fn _i -> "" end)
        wired = plants.(size, &"\n  m#{&1}.aux k#{&1}")
        {runtime, _, _} = Runtime.cycle(Runtime.start(bare), 0, %{})
        assert {:ok, _edit, [_ | _]} = Edit.accept(runtime, wired)

        least.(fn -> Edit.accept(runtime, wired) end) -
          least.(fn -> Edit.accept(runtime, bare) end)
      end

      one = held.({1, 400}) - held.({1, 100})
      forty = held.({40, 400}) - held.({40, 100})
      assert forty <= 2 * one, "300 rungs more, one held wire #{one}, forty #{forty}"
    end
  end

  # The review of RV-10 (decision 428): a var_output, or an element of one, that a held
  # point's connection starts at the point's value and that the configuration started
  # wires to another point too copies that value to the other point as well, so that the
  # other point moved while every report said only that the first held; accept refuses
  # such a connection as decision 374 refuses one, naming the other point, both ways, an
  # element wired alone and in its array wired whole among them. A kept instance's own
  # connections both configurations make hold one value, the var_output's, and are
  # excepted.
  describe "a held point whose var_output drives another point too (the review of RV-10)" do
    @fan_ld "var_input start bool\nvar_output run bool\nvar_output aux bool 1\n" <>
              "var_output o bool[3] 1 0 1\nxic start ote run\n"

    @fan_plant """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global k2 bool at panel.q.1
    var_global k3 bool at panel.q.2
    var_global la bool[3] at panel.q.3
    program m1 motor with fast
      m1.start pb
      m1.run k1
    """

    defp fan(connections, source \\ @fan_ld),
      do: held_plant(@fan_plant <> connections, %{"motor" => source})

    defp fan_refusal(wire, held, other, how \\ "the candidate holds"),
      do:
        "#{wire} is a var_output no rung of `motor` writes, wired to `#{held}`, a global " <>
          "#{how}, and to `#{other}`: holding it would move `#{other}`, so a held point is " <>
          "wired to a var_output that drives another point only with a restart"

    test "a var_output newly wired to a second point is refused, both ways" do
      {runtime, %{"k2" => 1, "k3" => 0}, _} =
        Runtime.cycle(Runtime.start(fan("  m1.aux k2\n")), 0, %{"pb" => 0})

      assert refusal(runtime, fan("  m1.aux k2\n  m1.aux k3\n")) == [
               {11, fan_refusal("`m1.aux`", "k3", "k2")}
             ]

      # The running configuration's own fan, which an untest would hold.
      {runtime, _, _} =
        Runtime.cycle(Runtime.start(fan("  m1.aux k2\n  m1.aux k3\n")), 0, %{"pb" => 0})

      assert refusal(runtime, fan("  m1.aux k2\n")) == [
               {nil,
                fan_refusal(
                  "`m1.aux` (line 11 of the running configuration)",
                  "k3",
                  "k2",
                  "an untest holds"
                )}
             ]
    end

    test "two points newly wired from one var_output are each refused" do
      {runtime, _, _} = Runtime.cycle(Runtime.start(fan("")), 0, %{"pb" => 0})

      assert refusal(runtime, fan("  m1.aux k2\n  m1.aux k3\n")) == [
               {10, fan_refusal("`m1.aux`", "k2", "k3")},
               {11, fan_refusal("`m1.aux`", "k3", "k2")}
             ]
    end

    test "a decision 347 hold whose var_output drives another point is refused" do
      relay = "var_input start bool\nvar_output run bool\nxic start ote run\n"
      sources = %{"motor" => @fan_ld, "relay" => relay}

      original =
        held_plant(
          @fan_plant <> "  m1.aux k2\nprogram m2 relay with fast\n  m2.start pb\n  m2.run k3\n",
          sources
        )

      candidate =
        held_plant(
          @fan_plant <> "  m1.aux k2\n  m1.aux k3\nprogram m2 relay with fast\n  m2.start pb\n",
          sources
        )

      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})

      assert refusal(runtime, candidate) == [
               {11, fan_refusal("`m1.aux`", "k3", "k2", "the candidate stops driving")}
             ]
    end

    test "an element wired alone and in its array wired whole is refused, either newly" do
      {runtime, _, _} = Runtime.cycle(Runtime.start(fan("  m1.o la\n")), 0, %{"pb" => 0})

      assert refusal(runtime, fan("  m1.o la\n  m1.o[1] k2\n")) == [
               {11, fan_refusal("`m1.o[1]`", "k2", "la[1]")}
             ]

      {runtime, _, _} = Runtime.cycle(Runtime.start(fan("  m1.o[1] k2\n")), 0, %{"pb" => 0})

      assert refusal(runtime, fan("  m1.o[1] k2\n  m1.o la\n")) == [
               {11, fan_refusal("`m1.o`", "la", "k2")}
             ]
    end

    test "a kept instance's own connections, the candidate no longer writing their " <>
           "var_output, hold its one value, nothing moving" do
      writer =
        String.replace(@fan_ld, "xic start ote run\n", "xic start ote run\nxic start ote aux\n")

      wired = "  m1.aux k2\n  m1.aux k3\n"
      {runtime, _, _} = Runtime.cycle(Runtime.start(fan(wired, writer)), 0, %{"pb" => 1})
      {edit, forecast} = accepted(runtime, fan(wired))
      assert {:held, "k2", 1} in forecast and {:held, "k3", 1} in forecast
      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _} = under_test(tested, 2, %{"pb" => 0})
      assert Enum.map(outputs, &{&1["k2"], &1["k3"]}) == [{1, 1}, {1, 1}]
    end
  end

  # The review of RV-10 (decision 424): a kept instance's own connection both
  # configurations make holds its point's value from the instance's first run since a
  # start or a restart on, which is why decision 388 excepts it; before that run, a warm
  # restart keeping a retained point and putting the var_output a rung reads at its
  # initial value, the hold would light the lamp, so accept refuses it then and takes it
  # once the instance has run; and no switch starts such a var_output at its point's
  # value, so a restart after accept leaves it as it is, the rung reading what the
  # instance holds, as decision 374 leaves its own.
  describe "a kept instance's own source a rung reads, before the instance's first run " <>
             "(the review of RV-10)" do
    @own_plant """
    task fast interval 10 priority 1
    var_global pb bool at panel.i.0
    var_global k1 bool at panel.q.0
    var_global retain k2 bool
    var_global lamp bool at panel.q.2
    program m1 motor with fast
      m1.start pb
      m1.run k1
      m1.aux k2
      m1.lamp lamp
    """

    @own_writer "var_input start bool\nvar_output run bool\nvar_output aux bool\n" <>
                  "var_output lamp bool\nxic start ote run\nxic start ote aux\n"
    @own_reader "var_input start bool\nvar_output run bool\nvar_output aux bool\n" <>
                  "var_output lamp bool\nxic start ote run\nxic aux ote lamp\n"

    test "accept refuses it before that run and takes it after" do
      original = held_plant(@own_plant, %{"motor" => @own_writer})
      candidate = held_plant(@own_plant, %{"motor" => @own_reader})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})
      restarted = Runtime.restart(runtime, :warm)
      assert {Runtime.get!(restarted, "k2"), Runtime.get!(restarted, "m1.aux")} == {1, 0}

      assert refusal(restarted, candidate) == [
               {9,
                "`m1.aux` is a var_output no rung of `motor` writes and line 6 of `motor` " <>
                  "reads, wired to `k2`, a global the candidate stops driving, and holds 0 " <>
                  "where `k2` holds 1 until `m1` first runs after a start or a restart: " <>
                  "holding it now would change what that rung gives, so the edit is accepted " <>
                  "only once `m1` has run, or with a restart"}
             ]

      {cycled, _, _} = Runtime.cycle(restarted, 10, %{"pb" => 1})
      {edit, forecast} = accepted(cycled, candidate)
      assert forecast == [{:held, "k2", 1}, {:held, "m1.aux", 1}]
      {_edit, tested, ^forecast} = Edit.test(edit, cycled)
      {outputs, _} = under_test(tested, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["lamp"]) == [1, 1]
    end

    test "a restart after accept is left as it is, the lamp reading what the instance holds" do
      original = held_plant(@own_plant, %{"motor" => @own_writer})
      candidate = held_plant(@own_plant, %{"motor" => @own_reader})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})
      {edit, _forecast} = accepted(runtime, candidate)
      restarted = Runtime.restart(runtime, :warm)
      {_edit, tested, report} = Edit.test(edit, restarted)
      refute Enum.any?(report, &match?({:holds, _, _}, &1))
      assert tested.instances["m1"].env["aux"] == 0
      {outputs, _} = under_test(tested, 2, %{"pb" => 1})
      assert Enum.map(outputs, & &1["lamp"]) == [0, 0]
    end
  end

  # The review of RV-10, found by the hold walk: assemble and cancel start each holder
  # again before they prune, so that a prune's report of the var_output a kept instance's
  # program no longer writes, `{:held, "m1.aux", 0}`, is of the value the hold leaves, as a
  # switch reports it, where until the review it gave the value the restart had left beside
  # the `:holds` that moved it.
  describe "assemble's and cancel's report of a held var_output after a restart" do
    test "is of the value the hold leaves" do
      plant_text = """
      task fast interval 10 priority 1
      var_global pb bool at panel.i.0
      var_global k1 bool at panel.q.0
      program m1 motor with fast
        m1.start pb
        m1.aux k1
      """

      writer =
        "var_input start bool\nvar_output aux bool 1\nvar x bool\nxic start ote aux\n" <>
          "xic start ote x\n"

      spare = "var_input start bool\nvar_output aux bool 1\nvar x bool\nxic start ote x\n"
      original = held_plant(plant_text, %{"motor" => writer})
      candidate = held_plant(plant_text, %{"motor" => spare})
      {runtime, %{"k1" => 0}, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 0})
      {edit, forecast} = accepted(runtime, candidate)
      assert forecast == [{:held, "k1", 0}, {:held, "m1.aux", 0}]
      {edit, tested, ^forecast} = Edit.test(edit, runtime)

      # A warm restart puts `aux` at its initial 1 and the point at 0.
      restarted = Runtime.restart(tested, :warm)
      {_config, assembled, report} = Edit.assemble(edit, restarted)
      assert report == [{:held, "k1", 0}, {:held, "m1.aux", 0}, {:holds, "m1.aux", 0}]
      assert Runtime.get!(assembled, "m1.aux") == 0
    end
  end

  # The review of RV-10: decisions 386 and 387 hold a point a connection of an instance
  # the edit retypes copies out frozen, the same connection in both among them, as
  # decision 347 holds one in an instance it retypes, since the new type's var_output is
  # another and starts at its own initial value; until RV-10 the point moved, and the
  # moduledoc and PLAN's question 4 said, wrongly, that it still did.
  describe "a retyped instance's frozen connection (decisions 386 and 387)" do
    test "the same connection of an instance the edit retypes holds its point" do
      spare =
        "var_input start bool\nvar_output run bool\nvar_output aux bool 1\n" <>
          "xic start ote run\n"

      plant_of = fn type ->
        held_plant(
          "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
            "var_global k1 bool at panel.q.0\nvar_global k2 bool at panel.q.1\n" <>
            "program m1 #{type} with fast\n  m1.start pb\n  m1.run k1\n  m1.aux k2\n",
          %{
            type =>
              String.replace(
                spare,
                "aux bool 1",
                "aux bool #{%{"motor" => 1, "pump" => 0}[type]}"
              )
          }
        )
      end

      {runtime, %{"k2" => 1}, _} =
        Runtime.cycle(Runtime.start(plant_of.("motor")), 0, %{"pb" => 0})

      {edit, forecast} = accepted(runtime, plant_of.("pump"))

      assert forecast == [
               {:held, "k2", 1},
               {:holds, "m1.aux", 1},
               {:instance_added, "m1", "pump"},
               {:instance_stopped, "m1", "motor"}
             ]

      {_edit, tested, ^forecast} = Edit.test(edit, runtime)
      {outputs, _} = under_test(tested, 2, %{"pb" => 0})
      assert Enum.map(outputs, & &1["k2"]) == [1, 1]
    end
  end

  # b5-config-edit-2: a report gives every array as a host is given one, a list, as `get/2`
  # does, where until the review it gave a global array, and a tag a prune dropped, as the
  # resource's tuple, mixed with lists in one report.
  describe "a report's arrays are lists" do
    test "a held global, a left var_external, a pruned global and a pruned tag, by edit " <>
           "of a configuration and of a lone instance" do
      {:ok, p1} =
        Logex.compile(
          "var_input in bool\nvar_output a int[3]\nvar_external h int[3]\nvar buf int[2] 3 4\n" <>
            "xic in move 5 a[1]\nxic in move 6 h[2]\nxic in move 1 buf[0]\n",
          name: "p"
        )

      {:ok, p2} =
        Logex.compile(
          "var_input in bool\nvar_output a int[3]\nvar h int[3]\nvar x bool\nxic in ote x\n",
          name: "p"
        )

      head =
        "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
          "var_global outa int[3]\nvar_global h int[3]\n"

      original =
        plant(
          head <> "var_global xs int[2] 3 4\nprogram m1 p with fast\n  m1.in pb\n  m1.a outa\n",
          %{
            "p" => p1
          }
        )

      candidate = plant(head <> "program m1 p with fast\n  m1.in pb\n", %{"p" => p2})
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"pb" => 1})
      {edit, _} = accepted(runtime, candidate)
      {edit, runtime, report} = Edit.test(edit, runtime)

      assert report == [
               {:added, "m1.x", 0},
               {:held, "h", [0, 0, 6]},
               {:held, "m1.a", [0, 5, 0]},
               {:held, "outa", [0, 5, 0]},
               {:left, "m1.h", [0, 0, 6]}
             ]

      {_config, _runtime, report} = Edit.assemble(edit, runtime)
      assert {:pruned, "xs", [3, 4]} in report
      assert {:pruned, "m1.buf", [1, 4]} in report

      state = Runtime.instance(p1)
      {_outputs, state} = Runtime.scan(p1, Runtime.put_inputs(p1, state, %{"in" => 1}))
      {:ok, lone, _} = Logex.Edit.accept(p1, p2, state)
      {lone, state, _} = Logex.Edit.test(lone, state)
      {_program, _state, report} = Logex.Edit.assemble(lone, state)
      assert {:pruned, "buf", [1, 4]} in report
    end
  end

  # A block's new version that adds an array of instances meets every instance of the
  # program that holds the block, each switched by itself. Until this was fixed every step
  # here raised a KeyError.
  describe "an array of instances a block's new version adds (decision 154)" do
    defp lane_programs(body) do
      {:ok, lane} =
        Logex.compile("function_block lane\nvar_input go bool\n" <> body, name: "lane")

      {:ok, program} =
        Logex.compile("var_input go bool\nvar s lane\ncal s go\n", name: "p", types: [lane])

      %{"p" => program}
    end

    defp lane_config(body) do
      text =
        "task fast interval 10 priority 1\nvar_global g bool at d.i.0\n" <>
          "program p1 p with fast\n  p1.go g\nprogram p2 p with fast\n  p2.go g\n"

      {:ok, config} = Configuration.compile("plant", text, lane_programs(body))
      config
    end

    @lane_array "var x bool\nvar ta ton[2]\nxic go ton ta[1] 100\nxic go ote x\n"
    @lane_bare "var x bool\nxic go ote x\n"

    defp lane_timers(runtime, name), do: runtime.instances[name].env["s"]["ta"]

    test "each instance starts it whole, at the step that first finds it missing" do
      {runtime, _} = cycles(Runtime.start(lane_config(@lane_bare)), 2, %{"g" => 1})
      {edit, forecast} = accepted(runtime, lane_config(@lane_array))
      ton = %{"acc" => 0, "dn" => 0, "en" => 0, "last" => 0, "pre" => 0, "tt" => 0}
      list = [ton, %{ton | "pre" => 100}]
      added = [{:added, "p1.s.ta", list}, {:added, "p2.s.ta", list}]
      assert forecast == added
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert report == added

      {runtime, _} = cycles(runtime, 12, %{"g" => 1})
      assert elem(lane_timers(runtime, "p2"), 1)["dn"] == 1
      {edit, runtime, []} = Edit.untest(edit, runtime)
      {runtime, _} = cycles(runtime, 2, %{"g" => 1})
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert [{:resumed, "p1.s.ta[1]", _}, {:resumed, "p2.s.ta[1]", _}] = report

      {_config, kept, []} = Edit.assemble(edit, runtime)
      {kept, _} = cycles(kept, 2, %{"g" => 1})
      assert elem(lane_timers(kept, "p1"), 1)["dn"] == 1

      {edit, runtime, back} = Edit.untest(edit, runtime)
      assert [{:resume_undone, "p1.s.ta[1]", _}, {:resume_undone, "p2.s.ta[1]", _}] = back
      {_config, pruned, report} = Edit.cancel(edit, runtime)
      assert [{:pruned, "p1.s.ta", [_, _]}, {:pruned, "p2.s.ta", [_, _]}] = report
      assert lane_timers(pruned, "p1") == nil
      {_, _} = cycles(pruned, 2, %{"g" => 1})
    end

    test "a restart under test drops one the candidate removes, and an untest starts it" do
      {runtime, _} = cycles(Runtime.start(lane_config(@lane_array)), 3, %{"g" => 1})
      {edit, _} = accepted(runtime, lane_config(@lane_bare))
      {edit, runtime, _} = Edit.test(edit, runtime)
      runtime = Runtime.restart(runtime, :cold)
      assert lane_timers(runtime, "p1") == nil
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert [{:added, "p1.s.ta", [_, _]}, {:added, "p2.s.ta", [_, _]}] = report
      {runtime, _} = cycles(runtime, 12, %{"g" => 1})
      assert elem(lane_timers(runtime, "p1"), 1)["dn"] == 1
    end
  end

  # Decision 96: a kept instance's member input that its program type's candidate version
  # writes no more keeps its value, and is reported by its path.
  describe "a member input no logic writes any more keeps its value, by path (decision 96)" do
    test "a counter's `r` and an rto's `r`, held at the switch, stay on" do
      head =
        "var_input clr bool\nvar_input go bool\nvar_output y bool\nvar boxes ctu\n" <>
          "var lube rto\n\n"

      tail = "xic go ctu boxes 3\nxic go rto lube 50\nxic boxes.q ote y\n"

      {:ok, a} =
        Logex.compile(head <> "xic clr ote boxes.r\nxic clr ote lube.r\n" <> tail, name: "a")

      {:ok, a2} = Logex.compile(head <> tail, name: "a")

      text =
        "task fast interval 10 priority 1\nvar_global c bool at d.i.0\n" <>
          "var_global g bool at d.i.1\nvar_global q bool at d.q.0\n" <>
          "program p a with fast\n  p.clr c\n  p.go g\n  p.y q\n"

      {:ok, original} = Configuration.compile("plant", text, %{"a" => a})
      {:ok, candidate} = Configuration.compile("plant", text, %{"a" => a2})
      {runtime, _} = cycles(Runtime.start(original), 2, %{"c" => 1, "g" => 1})
      {edit, forecast} = accepted(runtime, candidate)
      assert forecast == [{:unwritten, "p.boxes.r", 1}, {:unwritten, "p.lube.r", 1}]
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert report == forecast

      # The button let go and three boxes on a running motor: none counted, no time kept.
      runtime =
        Enum.reduce([0, 1, 0, 1, 0, 1], runtime, fn eye, runtime ->
          elem(cycles(runtime, 1, %{"c" => 0, "g" => eye}), 0)
        end)

      assert {Runtime.get!(runtime, "p.boxes.r"), Runtime.get!(runtime, "p.boxes.cv")} == {1, 0}
      assert {Runtime.get!(runtime, "p.lube.r"), Runtime.get!(runtime, "p.lube.acc")} == {1, 0}

      # The original writes both again: its untest reports neither.
      {_edit, _runtime, back} = Edit.untest(edit, runtime)
      refute Enum.any?(back, &match?({:unwritten, _, _}, &1))
    end
  end

  describe "a shared global across a switch (decisions 45, 49 and 55)" do
    # The motor with its `estop` its own `var`, which a rung latches from `overtemp`, so
    # its value can differ from the global's.
    defp own_estop,
      do:
        motor_ld()
        |> String.replace("var_external estop bool", "var estop bool")
        |> Kernel.<>("xic overtemp otl estop\n")

    test "a var_external become a var keeps the global's value as the instance's own, the " <>
           "global alone" do
      runtime = running(40)
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"estop" => 1})
      {edit, _} = accepted(runtime, plant(plant_text(), programs(own_estop())))
      {edit, runtime, report} = Edit.test(edit, runtime)
      assert {:left, "m1.estop", 1} in report
      assert {:left, "m2.estop", 1} in report
      assert runtime.instances["m1"].env["estop"] == 1

      # The global falls; `m1`'s own `estop` does not follow it.
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"estop" => 0})
      assert {Runtime.get!(runtime, "estop"), Runtime.get!(runtime, "m1.estop")} == {0, 1}

      # Back: `m1` reads the global again, its own value dropped and reported.
      {_edit, runtime, report} = Edit.untest(edit, runtime)
      assert {:joined, "m1.estop", {1, 0}} in report
      refute Map.has_key?(runtime.instances["m1"].env, "estop")
      assert Runtime.get!(runtime, "estop") == 0
    end

    test "a var become a var_external: the shared global wins, and no switch writes it " <>
           "(decision 55)" do
      original = plant(plant_text(), programs(own_estop()))
      runtime = Runtime.start(original)
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{"tt_1" => 1})
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{"tt_1" => 0})
      assert {runtime.instances["m1"].env["estop"], Runtime.get!(runtime, "estop")} == {1, 0}
      {edit, _} = accepted(runtime, plant())
      {_edit, runtime, report} = Edit.test(edit, runtime)
      assert {:joined, "m1.estop", {1, 0}} in report
      assert {:joined, "m2.estop", {0, 0}} in report
      assert Runtime.get!(runtime, "estop") == 0
      assert holding(runtime, "estop") == []
    end

    test "a var_external added, bound to its global, had no value of its own" do
      runtime = running(20)

      motor =
        String.replace(
          motor_ld(),
          "var_external estop bool",
          "var_external estop bool\nvar_external alarm bool\nvar_external level dint"
        )

      text =
        String.replace(
          plant_text(),
          "var_global k2_at_trip bool",
          "var_global k2_at_trip bool\nvar_global alarm bool 1\nvar_global level dint 42"
        )

      {_edit, forecast} = accepted(runtime, plant(text, programs(motor)))
      assert {:added, "alarm", 1} in forecast
      assert {:joined, "m1.alarm", {nil, 1}} in forecast
      assert {:joined, "m1.level", {nil, 42}} in forecast
    end

    test "a var_external in both, or one the candidate drops, is reported by neither" do
      runtime = running(20)
      motor = String.replace(motor_ld(), "ton t1 5000", "ton t1 6000")
      {_edit, forecast} = accepted(runtime, plant(plant_text(), programs(motor)))
      refute Enum.any?(forecast, &match?({kind, _, _} when kind in [:joined, :left], &1))

      dropped =
        String.replace(motor_ld(), "var_external estop bool\n", "")
        |> String.replace("xic estop otl fault\n", "")

      {_edit, forecast} = accepted(runtime, plant(plant_text(), programs(dropped)))
      refute Enum.any?(forecast, &match?({kind, _, _} when kind in [:joined, :left], &1))
    end
  end

  describe "a task's priority and the order of tasks and instances (decision 62)" do
    test "a priority changed is reported, and read at the next cycle's sort" do
      runtime = running(40)

      text =
        String.replace(
          plant_text(),
          "task fast interval 10 priority 1",
          "task fast interval 10 priority 5"
        )

      {edit, forecast} = accepted(runtime, plant(text))
      assert {:priority, "fast", {1, 5}} in forecast
      {_edit, runtime, _} = Edit.test(edit, runtime)
      {_runtime, _, events} = Runtime.cycle(runtime, 10, %{})
      assert for({:ran, task, _, _} <- events, do: task) == ["slow", "fast"]
    end

    test "instances reordered on a task are reported, and run in their new order" do
      one_task =
        String.replace(plant_text(), "program m2 motor with slow", "program m2 motor with fast")

      runtime = running(20, plant(one_task))

      swapped =
        String.replace(
          one_task,
          ~r/(program m1 motor with fast\n(?:  m1\..*\n)+)\n(program m2 motor with fast\n(?:  m2\..*\n)+)/,
          "\\2\n\\1"
        )

      assert swapped != one_task
      {edit, forecast} = accepted(runtime, plant(swapped))
      assert {:order, "fast", ["m2", "m1"]} in forecast
      {_edit, runtime, _} = Edit.test(edit, runtime)
      {_runtime, _, events} = Runtime.cycle(runtime, 10, %{})
      assert for({:ran, "fast", instance, _} <- events, do: instance) == ["m2", "m1"]
    end

    test "tasks reordered are reported; the task-less instances' order by :none" do
      runtime = running(20)

      text =
        plant_text()
        |> String.replace(
          "task fast interval 10 priority 1\ntask slow interval 50 priority 2",
          "task slow interval 50 priority 2\ntask fast interval 10 priority 1"
        )

      {_edit, forecast} = accepted(runtime, plant(text))
      assert {:order, :tasks, ["slow", "fast", "trip"]} in forecast

      extra =
        "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n\nprogram m4 motor\n  m4.start 0\n  m4.stop 0\n  m4.overtemp 0\n  m4.reset 0\n"

      runtime = running(20, plant(plant_text() <> extra))

      swapped =
        plant_text() <> String.replace(extra, ~r/(program m3.*?\n)\n(program m4.*)/s, "\\2\n\\1")

      {_edit, forecast} = accepted(runtime, plant(swapped))
      assert {:order, :none, ["m4", "m3"]} in forecast
    end

    test "an instance added or removed is no reorder" do
      runtime = running(20)

      text =
        without_m2() <>
          "program m9 motor with fast\n  m9.start 0\n  m9.stop 0\n  m9.overtemp 0\n  m9.reset 0\n"

      {_edit, forecast} = accepted(runtime, plant(text))
      refute Enum.any?(forecast, &match?({:order, _, _}, &1))
      refute Enum.any?(forecast, &match?({:priority, _, _}, &1))
    end
  end

  # Decision 129 (M4-2): a task's watchdog changes while the plant runs and is reported;
  # the continuous task's line is a task's, added or removed only with a restart, as is a
  # task made continuous or timed; and an instance with no `with` and one `with` the
  # continuous task run in one place, so `with main` added or taken away moves nothing.
  # The plant is §4.4's with two more instances of `motor` and its continuous line.
  describe "a watchdog and the continuous task across an edit (decision 129)" do
    @untimed "\ntask main continuous watchdog 200\n\n" <>
               "program m3 motor\n  m3.start 0\n  m3.stop 0\n  m3.overtemp 0\n  m3.reset 0\n\n" <>
               "program m4 motor\n  m4.start 0\n  m4.stop 0\n  m4.overtemp 0\n  m4.reset 0\n"

    defp untimed_plant, do: plant_text() <> @untimed

    # Ten cycles' outputs and events, a motor started, stopped and tripped among them.
    defp traced(runtime) do
      inputs = [
        %{"pb_start_1" => 1},
        %{"pb_start_1" => 0},
        %{"pb_stop_2" => 1},
        %{"estop" => 1},
        %{}
      ]

      {trace, _runtime} =
        Enum.map_reduce(inputs ++ inputs, runtime, fn image, runtime ->
          {runtime, outputs, events} = Runtime.cycle(runtime, 10, image)
          {{outputs, events}, runtime}
        end)

      trace
    end

    defp ran_in(runtime) do
      {_runtime, _, events} = Runtime.cycle(runtime, 10, %{})
      for {:ran, task, instance, _} <- events, do: {task, instance}
    end

    test "a watchdog changed is reported, in ms, 500 for none, and changes no cycle" do
      runtime = running(40)

      text =
        plant_text()
        |> String.replace(
          "task fast interval 10 priority 1",
          "task fast interval 10 priority 1 watchdog 30"
        )
        |> String.replace(
          "task slow interval 50 priority 2",
          "task slow interval 50 priority 2 watchdog 500"
        )
        |> String.replace(
          "task trip single estop priority 0",
          "task trip single estop priority 0 watchdog 5"
        )

      {edit, forecast} = accepted(runtime, plant(text))
      watched = for {:watchdog, _, _} = entry <- forecast, do: entry
      assert watched == [{:watchdog, "fast", {500, 30}}, {:watchdog, "trip", {500, 5}}]

      {edit, tested, report} = Edit.test(edit, runtime)
      assert for({:watchdog, _, _} = entry <- report, do: entry) == watched
      assert ran_in(tested) == ran_in(runtime)

      {_edit, _runtime, report} = Edit.untest(edit, tested)

      assert for({:watchdog, _, _} = entry <- report, do: entry) ==
               [{:watchdog, "fast", {30, 500}}, {:watchdog, "trip", {5, 500}}]

      # A continuous task's own, from its line's 200.
      runtime = running(20, plant(untimed_plant()))
      candidate = plant(String.replace(untimed_plant(), "continuous watchdog 200", "continuous"))
      {_edit, forecast} = accepted(runtime, candidate)
      assert {:watchdog, "main", {200, 500}} in forecast
    end

    test "the continuous line added or removed is refused as any task's, from source" do
      runtime =
        running(
          20,
          plant(
            plant_text() <> String.replace(@untimed, "task main continuous watchdog 200\n", "")
          )
        )

      text = untimed_plant()
      assert {:error, diagnostics} = Edit.accept(runtime, plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {line(text, "task main"),
                "task `main` is added: a task is added only with a restart"}
             ]

      runtime = running(20, plant(untimed_plant()))
      text = plant_text() <> String.replace(@untimed, "task main continuous watchdog 200\n", "")
      assert {:error, diagnostics} = Edit.accept(runtime, plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {nil,
                "task `main` (line #{line(untimed_plant(), "task main")} of the running " <>
                  "configuration) is removed: a task is removed only with a restart"}
             ]
    end

    test "a task made continuous, or a continuous one made timed, is refused as its kind, " <>
           "once, from source" do
      for {line_now, kind} <- [
            {"task main interval 20 priority 3", "periodic"},
            {"task main single estop priority 3", "an event task"}
          ] do
        # `m3` names the task in both and `m4` none: neither is told it moved, the task's
        # own refusal being the one mistake.
        with_main = String.replace(untimed_plant(), "program m3 motor
", "program m3 motor with main
")
        text = String.replace(with_main, "task main continuous watchdog 200", line_now)
        assert {:error, diagnostics} = Edit.accept(running(20, plant(with_main)), plant(text))

        assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
                 {line(text, "task main"),
                  "task `main` is continuous in the running configuration and #{kind} in the " <>
                    "candidate: a task's kind changes only with a restart"}
               ]
      end

      runtime = running(20)

      text =
        String.replace(plant_text(), "task trip single estop priority 0", "task trip continuous")

      text = String.replace(text, "program snap snapshot with trip", "program snap snapshot")
      assert {:error, diagnostics} = Edit.accept(runtime, plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {line(text, "task trip"),
                "task `trip` is an event task in the running configuration and continuous in " <>
                  "the candidate: a task's kind changes only with a restart"}
             ]
    end

    test "`with main` added or taken away moves nothing and reports no order" do
      runtime = running(20, plant(untimed_plant()))
      before = ran_in(runtime)
      assert {"main", "m3"} in before and {"main", "m4"} in before

      text = String.replace(untimed_plant(), "program m3 motor\n", "program m3 motor with main\n")
      {edit, forecast} = accepted(runtime, plant(text))
      assert forecast == []
      {edit, tested, report} = Edit.test(edit, runtime)
      assert report == []
      assert ran_in(tested) == before
      {_config, assembled, []} = Edit.assemble(edit, tested)
      assert ran_in(assembled) == before

      # And taken away again.
      runtime = running(20, plant(text))
      {_edit, forecast} = accepted(runtime, plant(untimed_plant()))
      assert forecast == []
    end

    # Decision 129's note: the continuous task is never due and takes part in no tie, so
    # its place among the task lines is no order of the tasks.
    test "the continuous line moved among the task lines reports nothing, and test then " <>
           "untest leaves the plant as it was" do
      runtime = running(20, plant(untimed_plant()))
      before = ran_in(runtime)

      moved =
        String.replace(
          plant_text(),
          "task fast interval 10 priority 1",
          "task main continuous watchdog 200\ntask fast interval 10 priority 1"
        ) <> String.replace(@untimed, "task main continuous watchdog 200\n", "")

      assert moved != untimed_plant()
      {edit, forecast} = accepted(runtime, plant(moved))
      assert forecast == []
      {edit, tested, report} = Edit.test(edit, runtime)
      assert report == []
      assert ran_in(tested) == before
      {_edit, untested, report} = Edit.untest(edit, tested)
      assert report == []
      assert untested.generation == runtime.generation + 2
      assert traced(tested) == traced(runtime)
      assert traced(untested) == traced(runtime)

      # Moved among the timed tasks too, only theirs is the tasks' order.
      reordered =
        String.replace(
          moved,
          "task fast interval 10 priority 1\ntask slow interval 50 priority 2",
          "task slow interval 50 priority 2\ntask fast interval 10 priority 1"
        )

      assert reordered != moved
      {_edit, forecast} = accepted(runtime, plant(reordered))
      assert forecast == [{:order, :tasks, ["slow", "fast", "trip"]}]
    end

    test "an instance moved between a timed task and the continuous one is refused, the " <>
           "continuous task named" do
      runtime = running(20, plant(untimed_plant()))

      text =
        untimed_plant()
        |> String.replace("program m1 motor with fast", "program m1 motor with main")
        |> String.replace("program m2 motor with slow", "program m2 motor")
        |> String.replace("program m3 motor\n", "program m3 motor with fast\n")

      assert {:error, diagnostics} = Edit.accept(runtime, plant(text))

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {line(text, "program m1"),
                "`m1` runs with `fast` in the running configuration and with `main` in the " <>
                  "candidate: an instance moves to another task only with a restart"},
               {line(text, "program m2"),
                "`m2` runs with `slow` in the running configuration and with `main` in the " <>
                  "candidate: an instance moves to another task only with a restart"},
               {line(text, "program m3"),
                "`m3` runs with `main` in the running configuration and with `fast` in the " <>
                  "candidate: an instance moves to another task only with a restart"}
             ]
    end

    test "the untimed instances, with no task or `with main`, are one order, under its name" do
      runtime = running(20, plant(untimed_plant()))

      swapped =
        (plant_text() <>
           String.replace(@untimed, ~r/(program m3.*?\n)\n(program m4.*)/s, "\\2\n\\1"))
        |> String.replace("program m4 motor\n", "program m4 motor with main\n")

      {edit, forecast} = accepted(runtime, plant(swapped))
      assert {:order, "main", ["m4", "m3"]} in forecast
      {_edit, tested, _report} = Edit.test(edit, runtime)
      assert for({"main", instance} <- ran_in(tested), do: instance) == ["m4", "m3"]
    end

    test "each, from Elixir data" do
      {:ok, relay} =
        Logex.compile("var_input in bool\nvar_output out bool\nxic in ote out", name: "relay")

      config = fn tasks, instances ->
        Configuration.new!(
          name: "plant",
          programs: [relay],
          tasks: tasks,
          globals: [%Configuration.Global{name: "x", type: :bool, at: "p.i.0"}],
          instances:
            for(
              {name, task} <- instances,
              do: %Configuration.Instance{name: name, type: "relay", task: task}
            ),
          connections:
            for(
              {name, _} <- instances,
              do: %Configuration.Connection{instance: name, member: "in", to: "x"}
            )
        )
      end

      main = %Configuration.Task{name: "main", continuous: true}
      fast = %Configuration.Task{name: "fast", interval: 10, priority: 1}
      runtime = Runtime.start(config.([main, fast], [{"a", nil}, {"b", "main"}, {"c", "fast"}]))

      # A watchdog, and `with main` added and taken away.
      candidate =
        config.([%{main | watchdog: 40}, fast], [{"a", "main"}, {"b", nil}, {"c", "fast"}])

      assert {:ok, _edit, [{:watchdog, "main", {500, 40}}]} = Edit.accept(runtime, candidate)

      # The continuous task made periodic: its kind, once, and `c` moved to no task, where
      # the candidate declares no continuous task.
      candidate =
        config.(
          [%Configuration.Task{name: "main", interval: 10, priority: 2}, fast],
          [{"a", nil}, {"b", "main"}, {"c", nil}]
        )

      assert {:error, diagnostics} = Edit.accept(runtime, candidate)

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {nil,
                "task `main` is continuous in the running configuration and periodic in the " <>
                  "candidate: a task's kind changes only with a restart"},
               {nil,
                "`c` runs with `fast` in the running configuration and with no task in the " <>
                  "candidate: an instance moves to another task only with a restart"}
             ]
    end
  end

  # Fix F16 for the plant: accept and every step stay linear in the instances of one type,
  # which share one plan, in the program types, each its own plan, and in a program's
  # size. Each measure is the least of three counts of reductions for accept, test,
  # untest, test and assemble, the candidate's every timer moved to a new preset and every
  # one-shot's rung changed, so each switch moves and blocks something in each instance.
  describe "growth (fix F16)" do
    defp grown(types, instances, size) do
      source = fn preset, contact ->
        decl =
          Enum.map_join(1..size, "\n", &"var t#{&1} ton\nvar s#{&1} bool\nvar_output o#{&1} bool")

        "var_input in bool\n" <>
          decl <>
          "\n\n" <>
          Enum.map_join(
            1..size,
            "\n",
            &"xic in ton t#{&1} #{preset}\n#{contact} in ons s#{&1} ote o#{&1}"
          )
      end

      config = fn preset, contact ->
        programs =
          for t <- 1..types do
            {:ok, program} = Logex.compile(source.(preset, contact), name: "p#{t}")
            program
          end

        names = for t <- 1..types, i <- 1..instances, do: {"m#{t}_#{i}", "p#{t}"}

        Configuration.new!(
          name: "plant",
          programs: programs,
          tasks: [%Configuration.Task{name: "fast", interval: 10, priority: 1}],
          instances:
            for(
              {name, type} <- names,
              do: %Configuration.Instance{name: name, type: type, task: "fast"}
            ),
          connections:
            for(
              {name, _type} <- names,
              do: %Configuration.Connection{instance: name, member: "in", to: 1}
            )
        )
      end

      {config.(30, "xic"), config.(40, "xio")}
    end

    defp reductions_to_edit({original, candidate}) do
      {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{})
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{})

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          {:ok, edit, _} = Edit.accept(runtime, candidate)
          {edit, rt, _} = Edit.test(edit, runtime)
          {edit, rt, _} = Edit.untest(edit, rt)
          {edit, rt, _} = Edit.test(edit, rt)
          {_, _, report} = Edit.assemble(edit, rt)
          {:reductions, later} = Process.info(self(), :reductions)
          assert report == []
          later - before
        end
      )
    end

    # Over 32 runs on Elixir 1.20.4, 16 alone and 16 beside a full suite, 4x the instances
    # took 3.90x to 3.95x, 4x the types 4.00x to 4.03x and 4x the program 4.01x to 4.05x;
    # each bound is a fifth above its highest.
    test "accept and its steps stay linear in the instances of one type, one plan" do
      ratio = reductions_to_edit(grown(1, 200, 4)) / reductions_to_edit(grown(1, 50, 4))
      assert ratio < 4.74, "4x the instances took #{Float.round(ratio, 2)}x the reductions"
    end

    test "accept and its steps stay linear in the program types, a plan each" do
      ratio = reductions_to_edit(grown(80, 1, 4)) / reductions_to_edit(grown(20, 1, 4))
      assert ratio < 4.84, "4x the types took #{Float.round(ratio, 2)}x the reductions"
    end

    # Tasks and instances grown together, each task running one instance and as many
    # instances running in the continuous task, declared last, the candidate moving one
    # of those to the end: decision 62's orders are found once an edit, not once an
    # instance and task.
    defp tasked(n) do
      {:ok, relay} =
        Logex.compile("var_input in bool\nvar_output out bool\nxic in ote out",
          name: "relay"
        )

      config = fn untimed ->
        timed = for i <- 1..n, do: {"m#{i}", "t#{i}"}

        Configuration.new!(
          name: "plant",
          programs: [relay],
          tasks:
            for(i <- 1..n, do: %Configuration.Task{name: "t#{i}", interval: 10, priority: 1}) ++
              [%Configuration.Task{name: "main", continuous: true}],
          instances:
            for(
              {name, task} <- timed ++ untimed,
              do: %Configuration.Instance{name: name, type: "relay", task: task}
            ),
          connections:
            for(
              {name, _task} <- timed ++ untimed,
              do: %Configuration.Connection{instance: name, member: "in", to: 0}
            )
        )
      end

      [first | rest] = for i <- 1..n, do: {"u#{i}", nil}
      {config.([first | rest]), config.(rest ++ [first])}
    end

    defp reductions_to_test({original, candidate}) do
      runtime = Runtime.start(original)

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          {:ok, edit, _} = Edit.accept(runtime, candidate)
          {edit, rt, _} = Edit.test(edit, runtime)
          {_edit, _rt, report} = Edit.untest(edit, rt)
          {:reductions, later} = Process.info(self(), :reductions)
          assert [{:order, "main", _}] = report
          later - before
        end
      )
    end

    # Over 32 runs on Elixir 1.20.4, 16 alone and 16 beside three full suites, 4x the tasks
    # and instances took 4.01x to 4.02x, and 6.85x with the continuous task looked for once
    # an instance; the bound is a fifth above the highest.
    test "accept, test and untest stay linear in the tasks and instances grown together" do
      ratio = reductions_to_test(tasked(200)) / reductions_to_test(tasked(50))

      assert ratio < 4.83,
             "4x the tasks and instances took #{Float.round(ratio, 2)}x the reductions"
    end

    test "accept and its steps stay linear in a program's size" do
      ratio = reductions_to_edit(grown(1, 2, 800)) / reductions_to_edit(grown(1, 2, 200))
      assert ratio < 4.86, "4x the program took #{Float.round(ratio, 2)}x the reductions"
    end
  end
end
