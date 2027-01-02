defmodule Logex.EditTest do
  @moduledoc """
  OE-1: `Logex.Edit`, a staged edit of one program instance (docs/organisation.md §4.9).
  Every message a host mistake raises is pinned here, every `:edit` diagnostic, and every
  rule a switch or a prune applies, each by a test that fails when the rule alone is
  reverted. Programs come from `Logex.compile/2`, or unnamed from
  `Logex.Compiler.instructionize/2`, never from editing a struct (fix F12).
  """
  use ExUnit.Case, async: true

  alias Logex.{Compiler, Diagnostic, Edit, Instance, Runtime, Tag}

  defp c!(src, name \\ "m") do
    {:ok, program} = Logex.compile(src, name: name)
    program
  end

  # An unnamed program, within the contract: instructionize/2 names none.
  defp unnamed!(src, declared \\ []) do
    {:ok, tokens, _} = Compiler.tokenize(src)
    {:ok, ast} = Compiler.parse(tokens)
    {:ok, program} = Compiler.instructionize(ast, declared)
    program
  end

  # Scans `program` from `state`, each step `{elapsed_ms, inputs}`: the last outputs and
  # the state after.
  defp drive(program, state, steps),
    do:
      Enum.reduce(steps, {%{}, state}, fn {ms, inputs}, {_, state} ->
        Runtime.scan(program, Runtime.put_inputs(program, state, inputs), ms)
      end)

  defp run(program, steps), do: drive(program, Runtime.instance(program), steps)

  defp accept!(running, candidate, state) do
    {:ok, edit, _forecast} = Edit.accept(running, candidate, state)
    edit
  end

  defp raises(message, fun), do: assert_raise(ArgumentError, message, fun)

  # A host mistake the type checker can see is a warning on every run; this hides it.
  defp opaque(value), do: Process.get(:__opaque_to_the_type_checker__, value)

  @motor """
  var_input start bool
  var_input stop bool
  var_output motor bool
  var_output lamp bool
  var t1 ton

  ( xic start | xic motor ) xio stop ote motor
  xic motor ote lamp
  xic motor ton t1 5000
  """

  describe "accept" do
    test "refuses a type change, every one, at the candidate's line, in line order" do
      v1 = c!("var_input go bool\nvar z dint\nvar t1 ton\nvar k bool\nxic go ton t1 5\nmove 1 z")

      # Declared z, t1, k: line order, which is not name order.
      v2 =
        c!("var_input go bool\nvar z bool\nvar t1 bool\nvar k ton\nxic go ton k 5\nxic t1 ote z")

      assert {:error, diagnostics} = Edit.accept(v1, v2, Runtime.instance(v1))

      assert Enum.map(diagnostics, &{&1.stage, &1.severity, Diagnostic.format(&1)}) == [
               {:edit, :error,
                "line 2: `z` is a dint in the running program and a bool in the candidate: " <>
                  "a tag's type changes only with a restart"},
               {:edit, :error,
                "line 3: `t1` is a ton in the running program and a bool in the candidate: " <>
                  "a tag's type changes only with a restart"},
               {:edit, :error,
                "line 4: `k` is a bool in the running program and a ton in the candidate: " <>
                  "a tag's type changes only with a restart"}
             ]

      assert Enum.all?(diagnostics, &(&1.file == nil and &1.column == nil))
    end

    test "cites a tag declared from Elixir without a line, after every tag with one, by name" do
      # More than 32 tags, so the order comes from the sort and not from a small map's.
      names = Enum.map(1..40, &"x#{&1}")
      v1 = unnamed!("var n dint\nmove 1 n", Enum.map(names, &Tag.new!(&1, :bool)))
      v2 = unnamed!("var n bool\nvar m bool\nxic m ote n", Enum.map(names, &Tag.new!(&1, :dint)))

      assert {:error, [%Diagnostic{line: 1} = first | elixir]} =
               Edit.accept(v1, v2, Runtime.instance(v1))

      assert Diagnostic.format(first) =~ "line 1: `n` is a dint in the running program"
      assert Enum.map(elixir, & &1.line) == List.duplicate(nil, 40)
      cited = Enum.map(elixir, &hd(String.split(Diagnostic.format(&1), " ")))
      assert cited == Enum.map(Enum.sort(names), &"`#{&1}`")

      assert Diagnostic.format(hd(elixir)) ==
               "`x1` is a bool in the running program and a dint in the candidate: " <>
                 "a tag's type changes only with a restart"
    end

    test "takes a section change, keeping its value, and a candidate with a warning" do
      v1 = c!("var_input a bool\nvar f bool\nxic a otl f")
      v2 = c!("var_input a bool\nvar_output f bool\nvar spare bool\nxic a otl f")
      assert [%Diagnostic{severity: :warning}] = v2.warnings
      {_, state} = run(v1, [{0, %{"a" => 1}}, {10, %{"a" => 0}}])
      {_edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:added, "spare", 0}]
      assert {%{"f" => 1}, _} = Runtime.scan(v2, state, 10)
    end

    test "changes nothing, and forecasts the report a test taken now gives" do
      v1 = c!("var_input go bool\nvar_output y bool\nvar_output n dint 3\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output n dint 4\nvar k dint 9\nmove 1 n")
      {_, state} = run(v1, [{0, %{"go" => 1}}])

      assert {:ok, edit, forecast} = Edit.accept(v1, v2, state)

      assert forecast == [
               {:added, "k", 9},
               {:held, "y", 1},
               {:initial_changed, "n", {3, 4}}
             ]

      assert Edit.stage(edit) == :accepted
      assert {_edit, _state, ^forecast} = Edit.test(edit, state)
    end

    test "a test taken later reads the state as it is then, not as accept saw it" do
      v1 = c!("var_input go bool\nvar_output y bool\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output z bool\nxic go ote z")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {:ok, edit, [{:added, "z", 0}, {:held, "y", 1}]} = Edit.accept(v1, v2, state)
      {_, state} = drive(v1, state, [{10, %{"go" => 0}}])
      assert {_, _, [{:added, "z", 0}, {:held, "y", 0}]} = Edit.test(edit, state)
    end
  end

  describe "host mistakes" do
    setup do
      v1 = c!(@motor, "motor")
      v2 = c!(String.replace(@motor, "var t1 ton", "var t1 ton\nvar k dint"), "motor")
      {_, state} = run(v1, [{0, %{"start" => 1}}])
      %{v1: v1, v2: v2, state: state}
    end

    test "accept takes two programs of one name and the running program's state", %{
      v1: v1,
      v2: v2,
      state: s
    } do
      raises("expected a %Logex.Program{} from Logex.compile/2, got: :x", fn ->
        Edit.accept(opaque(:x), v2, s)
      end)

      raises("expected a %Logex.Program{} from Logex.compile/2, got: :y", fn ->
        Edit.accept(v1, opaque(:y), s)
      end)

      # A program's struct is not enough: its tags must be a map and its rungs a list,
      # checked before anything walks either.
      for {running, candidate, bad} <- [
            {%{v1 | tags: nil}, v2, %{v1 | tags: nil}},
            {v1, %{v2 | tags: nil}, %{v2 | tags: nil}},
            {v1, %{v2 | rungs: nil}, %{v2 | rungs: nil}}
          ] do
        raises("expected a %Logex.Program{} from Logex.compile/2, got: #{inspect(bad)}", fn ->
          Edit.accept(opaque(running), opaque(candidate), s)
        end)
      end

      raises(
        "the candidate is `pump`, but the running program is `motor`: " <>
          "an edit keeps the program's name",
        fn -> Edit.accept(v1, c!(@motor, "pump"), s) end
      )

      raises(
        "the candidate is an unnamed program, but the running program is `motor`: " <>
          "an edit keeps the program's name",
        fn -> Edit.accept(v1, unnamed!(@motor), s) end
      )

      raises(
        "the candidate is `motor`, but the running program is an unnamed program: " <>
          "an edit keeps the program's name",
        fn -> Edit.accept(unnamed!(@motor), v1, s) end
      )

      raises("this state is an instance of `motor`, not of `pump`", fn ->
        Edit.accept(c!(@motor, "pump"), c!(@motor, "pump"), s)
      end)

      raises("expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: nil", fn ->
        Edit.accept(v1, v2, opaque(nil))
      end)

      raises("state.ons_blocked must be a list of storage bit names, got: nil", fn ->
        Edit.accept(v1, v2, %{s | ons_blocked: nil})
      end)

      raises(
        "state.env holds :jump, the runtime's own key for a record a scan keeps and takes " <>
          "out before it ends: an env is keyed by tag names",
        fn -> Edit.accept(v1, v2, %{s | env: Map.put(s.env, :jump, "done")}) end
      )
    end

    test "accept checks the running program, the candidate, the name, then the state", %{
      v1: v1,
      state: s
    } do
      raises("expected a %Logex.Program{} from Logex.compile/2, got: :x", fn ->
        Edit.accept(opaque(:x), opaque(:y), opaque(nil))
      end)

      raises("expected a %Logex.Program{} from Logex.compile/2, got: :y", fn ->
        Edit.accept(v1, opaque(:y), opaque(nil))
      end)

      raises(
        "the candidate is `pump`, but the running program is `motor`: " <>
          "an edit keeps the program's name",
        fn -> Edit.accept(v1, c!(@motor, "pump"), opaque(nil)) end
      )

      # A host mistake comes before a refused candidate: the state is checked first.
      retyped = fn name ->
        @motor
        |> String.replace("var_output lamp bool", "var_output lamp dint")
        |> String.replace("ote lamp", "move 1 lamp")
        |> c!(name)
      end

      assert {:error, [%Diagnostic{stage: :edit}]} = Edit.accept(v1, retyped.("motor"), s)

      raises("this state is an instance of `motor`, not of `pump`", fn ->
        Edit.accept(c!(@motor, "pump"), retyped.("pump"), s)
      end)

      raises("state.now must be a non-negative integer of milliseconds, got: -1", fn ->
        Edit.accept(v1, retyped.("motor"), %{s | now: -1})
      end)
    end

    test "two unnamed programs are one name" do
      v1 = unnamed!("var_input go bool\nvar_output y bool\nxic go ote y")
      v2 = unnamed!("var_input go bool\nvar_output y bool\nvar k dint 4\nxic go ote y")
      state = Runtime.instance(v1)
      assert state.type == nil
      assert {:ok, edit, [{:added, "k", 4}]} = Edit.accept(v1, v2, state)
      assert {_, %Instance{env: %{"k" => 4}}, _} = Edit.test(edit, state)
    end

    test "a step takes an edit, then the state of the program it runs, then its stage", %{
      v1: v1,
      v2: v2,
      state: s
    } do
      edit = accept!(v1, v2, s)

      for step <- [:test, :untest, :assemble, :cancel] do
        raises("expected a %Logex.Edit{} from Logex.Edit.accept/3, got: :x", fn ->
          apply(Edit, step, [opaque(:x), opaque(nil)])
        end)

        raises("expected a %Logex.Edit{} from Logex.Edit.accept/3, got: nil", fn ->
          apply(Edit, step, [opaque(nil), s])
        end)
      end

      for f <- [&Edit.running/1, &Edit.stage/1] do
        raises("expected a %Logex.Edit{} from Logex.Edit.accept/3, got: %{stage: :testing}", fn ->
          f.(opaque(%{stage: :testing}))
        end)
      end

      # The state is checked before the stage, against the program the edit runs.
      raises("expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: nil", fn ->
        Edit.untest(edit, opaque(nil))
      end)

      raises("this state is an instance of `pump`, not of `motor`", fn ->
        Edit.assemble(edit, Runtime.instance(c!(@motor, "pump")))
      end)

      raises("state.switched must be true or false, got: nil", fn ->
        Edit.test(edit, %{s | switched: nil})
      end)

      for step <- [:test, :cancel] do
        raises(
          "state.env holds :faults, the runtime's own key for a record a scan keeps and " <>
            "takes out before it ends: an env is keyed by tag names",
          fn -> apply(Edit, step, [edit, %{s | env: Map.put(s.env, :faults, div: 3)}]) end
        )
      end
    end

    test "a step taken at the wrong stage", %{v1: v1, v2: v2, state: s} do
      accepted = accept!(v1, v2, s)
      {testing, s, _} = Edit.test(accepted, s)
      {untested, s, _} = Edit.untest(testing, s)

      for {edit, step, message} <- [
            {accepted, :untest, "untest takes an edit under test, but this one is accepted"},
            {accepted, :assemble, "assemble takes an edit under test, but this one is accepted"},
            {testing, :test,
             "test takes an edit accepted or untested, but this one is under test"},
            {testing, :cancel,
             "cancel takes an edit accepted or untested, but this one is under test"},
            {untested, :untest, "untest takes an edit under test, but this one is untested"},
            {untested, :assemble, "assemble takes an edit under test, but this one is untested"}
          ] do
        raises(message, fn -> apply(Edit, step, [edit, s]) end)
      end
    end

    test "running/1 and stage/1 say which program the host scans", %{v1: v1, v2: v2, state: s} do
      edit = accept!(v1, v2, s)
      assert {Edit.stage(edit), Edit.running(edit)} == {:accepted, v1}
      {edit, s, _} = Edit.test(edit, s)
      assert {Edit.stage(edit), Edit.running(edit)} == {:testing, v2}
      {edit, _s, _} = Edit.untest(edit, s)
      assert {Edit.stage(edit), Edit.running(edit)} == {:untested, v1}
    end
  end

  describe "state moves by name" do
    # M3-3: arithmetic keeps no state of its own, and what it writes is a tag's ordinary
    # state: an edit that adds, changes or removes an `add` moves its total by name, as any
    # dint, blocks nothing and reports nothing, and the next scan runs the candidate's.
    test "a total an arithmetic instruction writes is a tag's, kept across a switch" do
      v1 = c!("var_input flow dint\nvar_output total dint\nadd total flow total")

      v2 =
        c!(
          "var_input flow dint\nvar_output total dint\nvar_output ok bool\n" <>
            "var_output flow2 dint\nmul flow 2 flow2\nadd total flow2 total ote ok"
        )

      v3 = c!("var_input flow dint\nvar_output total dint")

      {_, state} = run(v1, [{0, %{"flow" => 5}}, {10, %{}}])
      assert state.env["total"] == 10
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:added, "flow2", 0}, {:added, "ok", 0}]
      assert state.ons_blocked == [] and state.env["total"] == 10
      assert {%{"total" => 20, "flow2" => 10, "ok" => 1}, state} = Runtime.scan(v2, state, 10)
      {_program, state, []} = Edit.assemble(edit, state)

      {edit, state, report} = Edit.test(accept!(v2, v3, state), state)
      assert report == [{:held, "flow2", 10}, {:held, "ok", 1}, {:held, "total", 20}]
      assert {%{"total" => 20}, state} = Runtime.scan(v3, state, 10)
      {_program, state, _} = Edit.assemble(edit, state)
      refute Map.has_key?(state.env, "flow2")
    end

    test "an added tag starts at its initial value, an added timer at its preset" do
      v1 = c!("var_input go bool\nvar_output y bool\nxic go ote y")

      v2 =
        c!(
          "var_input go bool\nvar_output y bool\nvar_output k dint 42\nvar t2 ton\n" <>
            "xic go ote y\nxic t2.dn move 7 k\nxic go ton t2 5000"
        )

      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {_edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      fresh = Runtime.instance(v2)
      assert report == [{:added, "k", 42}, {:added, "t2", fresh.env["t2"]}]
      assert %{"pre" => 5000, "dn" => 0} = fresh.env["t2"]
      assert state.env == %{fresh.env | "go" => 1, "y" => 1}
      assert {%{"y" => 1, "k" => 42}, state} = Runtime.scan(v2, state, 10)
      assert %{"pre" => 5000, "dn" => 0} = state.env["t2"]
    end

    test "at the first test, a tag the candidate adds starts so over what a plain swap left" do
      v0 = c!("var_input go bool\nvar k dint\nxic go move 9 k")
      v1 = c!("var_input go bool\nvar_output y bool\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output y bool\nvar_output k dint 42\nxic go ote y")
      {_, state} = run(v0, [{0, %{"go" => 1}}])
      # A plain swap, within the runtime's contract: v1 runs over v0's state, k kept.
      {_, state} = Runtime.scan(v1, state, 10)
      assert state.env["k"] == 9
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {_edit, state, report} = Edit.test(edit, state)
      assert report == [{:added, "k", 42}] and report == forecast
      assert {%{"k" => 42}, _} = Runtime.scan(v2, state, 10)
    end

    test "a later test keeps what the first added, as logic left it" do
      v1 = c!("var_input go bool\nvar_output y bool\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output y bool\nvar k dint 42\nxic go ote y\nmove 7 k")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, _} = Edit.untest(edit, state)
      {edit, state, report} = Edit.test(edit, state)
      assert report == []
      assert state.env["k"] == 7
      {_program, state, report} = Edit.assemble(edit, state)
      assert report == [] and state.env["k"] == 7
    end

    test "at the first test, a value a plain swap left that does not fit its type starts " <>
           "again (decision 26)" do
      v0 =
        c!(
          "var_input go bool\nvar k rto\nvar b ton\nvar t1 ton\nvar_output n dint\n" <>
            "xic go rto k 3\nxic go ton b 5\nxic go ton t1 50"
        )

      # A plain swap that leaves b's map under a bool and t1's under a dint is refused at
      # its next call: neither is an integer (decision 173), where until then the first test
      # started each again. (A 5 under a bool is an integer outside its type, the host's
      # mistake since decision 171.)
      narrowed =
        c!(
          "var_input go bool\nvar k ton\nvar b bool\nvar t1 dint 3\nvar_output n dint\n" <>
            "xic go move 4 n"
        )

      {_, state} = run(v0, [{0, %{"go" => 1}}])

      assert_raise ArgumentError,
                   "state.env holds `b` outside its type: it is a bool, and only 0 or 1 fit, " <>
                     "found #{inspect(state.env["b"])}\nstate.env holds `k` with `r`, a " <>
                     "retentive timer's reset: it is a ton, a timer, which has none, so what " <>
                     "it holds is another timer's\nstate.env holds `t1` outside its " <>
                     "type: it is a dint, and its value must be an integer, found " <>
                     inspect(state.env["t1"]),
                   fn -> Runtime.scan(narrowed, state, 10) end

      # An integer a plain swap keeps under an instance's tag, a dint's 7 under what is now
      # a timer, is refused at its next call too (decision 184).
      v1 =
        c!(
          "var_input go bool\nvar k ton\nvar b ton\nvar t1 ton\nvar_output n dint\n" <>
            "xic go move 4 n"
        )

      sevened = %{state | env: %{state.env | "k" => 7}}

      assert_raise ArgumentError,
                   "state.env holds `k` outside its type: it is a ton, and its value must " <>
                     "be a map of its members, found 7",
                   fn -> Runtime.scan(v1, sevened, 10) end

      # So decision 26 is reached by a map with a member more than its type has, which only
      # a host's own state gives: k's retentive timer under what is now a ton is refused
      # (decision 699), as a counter's map, which lacks members, is (decision 690). A
      # well-typed n is kept, and b and t1, kept as instances, fit.
      v2 = String.replace(v1.source, "move 4 n", "move 4 n\nxic go ton k 5000")
      v2 = c!(v2)

      assert_raise ArgumentError,
                   "state.env holds `k` with `r`, a retentive timer's reset: it is a ton, a " <>
                     "timer, which has none, so what it holds is another timer's",
                   fn -> Runtime.scan(v1, state, 10) end

      retentive = state.env["k"] |> Map.delete("r") |> Map.put("spare", 0)
      state = put_in(state.env["k"], retentive)
      {_, state} = Runtime.scan(v1, state, 10)

      assert %{"k" => ^retentive, "b" => %{"pre" => 5}, "t1" => %{"pre" => 50}, "n" => 4} =
               state.env

      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {_edit, state, report} = Edit.test(edit, state)
      fresh = Runtime.instance(v2).env
      assert report == [{:added, "k", fresh["k"]}]
      assert report == forecast
      assert %{"b" => %{"pre" => 5}, "t1" => %{"pre" => 50}, "n" => 4} = state.env
      assert %{"pre" => 5000} = state.env["k"]
    end

    # Decision 690 (RV-36): a counter's map a plain swap left under a timer is refused at
    # the next call, so no edit meets one under a tag both programs declare; an edit whose
    # candidate adds the timer starts it over what was left.
    test "a counter's map that a plain swap left under a timer is refused, and an edit that " <>
           "adds the timer starts it" do
      v0 = c!("var_input go bool\nvar t1 ctu\nxic go ctu t1 3")
      v1 = c!("var_input go bool\nvar t1 ton\nxic go move 40 t1.pre")
      bare = c!("var_input go bool\nvar y bool\nxic go ote y")
      v2 = c!("var_input go bool\nvar t1 ton\nxic go move 40 t1.pre\nxic go ton t1 300")
      {_, state} = run(v0, [{0, %{"go" => 1}}])

      told =
        "state.env holds `t1` without `pre`, `acc`, `dn`, `tt`, `en` and `last`: it is a " <>
          "ton, a timer, whose every member a state holds, as `Logex.Runtime.instance/1` " <>
          "makes it"

      assert_raise ArgumentError, told, fn -> Runtime.scan(v1, state, 10) end
      assert_raise ArgumentError, told, fn -> Edit.accept(v1, v2, state) end

      {_, state} = Runtime.scan(bare, state, 10)
      {:ok, edit, forecast} = Edit.accept(bare, v2, state)
      {_edit, state, report} = Edit.test(edit, state)
      assert report == [{:added, "t1", Runtime.instance(v2).env["t1"]}] and report == forecast
      assert %{"pre" => 300, "acc" => 0, "en" => 0} = state.env["t1"]
    end

    # Decision 690 (RV-36): a counter changed to a timer by way of a plain swap, or in a
    # block's version, arrays of them among them, goes through every step, each switch
    # leaving a state the next step takes.
    test "a counter's leftovers under timers an edit adds start new, in a block too" do
      block = fn body ->
        {:ok, b} = Logex.compile("function_block b\nvar_input en bool\n" <> body, name: "b")
        b
      end

      counting = block.("var c ctu\nvar ca ctu[2]\nxic en ctu c 5\nxic en ctu ca[0] 5\n")
      empty = block.("var y bool\nxic en ote y\n")

      timing =
        block.("var c ton\nvar ca ton[2]\nxic en ton c 5000\nxic en ton ca[0] 5000\n")

      program = fn top, rungs, b ->
        {:ok, p} =
          Logex.compile("var_input go bool\nvar m b\n" <> top <> "xic go cal m go\n" <> rungs,
            name: "p",
            types: [b]
          )

        p
      end

      v0 =
        program.(
          "var t ctu\nvar ta ctu[2]\n",
          "xic go ctu t 5\nxic go ctu ta[0] 5\n",
          counting
        )

      v1 = program.("", "", empty)

      v2 =
        program.(
          "var t ton\nvar ta ton[2]\n",
          "xic go ton t 5000\nxic go ton ta[0] 5000\n",
          timing
        )

      {_, state} = run(v0, [{0, %{"go" => 1}}])
      {_, state} = Runtime.scan(v1, state, 10)
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, _} = Edit.untest(edit, state)
      {_, state} = Runtime.scan(v1, state, 10)
      {edit, state, _} = Edit.test(edit, state)
      {_, state} = Runtime.scan(v2, state, 10)
      {_program, state, _} = Edit.assemble(edit, state)
      {_, state} = Runtime.scan(v2, state, 10)

      assert %{"pre" => 5000, "dn" => 0} = state.env["t"]
      assert %{"pre" => 5000, "dn" => 0} = state.env["m"]["c"]
      assert [%{"dn" => 0}, %{"dn" => 0}] = Tuple.to_list(state.env["ta"])
      assert [%{"dn" => 0}, %{"dn" => 0}] = Tuple.to_list(state.env["m"]["ca"])
    end

    test "a kept timer fits, whatever values logic gave its members" do
      v1 = c!("var_input go bool\nvar_input sp dint\nvar t1 ton\nxio go move sp t1.pre")
      v2 = c!("var_input go bool\nvar_input sp dint\nvar t1 ton\nxic go ton t1 50")
      {_, state} = run(v1, [{0, %{"sp" => -5}}])
      assert state.env["t1"]["pre"] == -5

      # Kept, not started again: the ton the candidate adds then gives it its preset, and
      # no logic of the candidate writes `.pre` (decision 96).
      assert {_, %Instance{env: %{"t1" => t1}},
              [{:preset, "t1", {-5, 50}}, {:unwritten, "t1.pre", 50}]} =
               Edit.test(accept!(v1, v2, state), state)

      assert t1 == %{state.env["t1"] | "pre" => 50}
    end

    test "a value that does not fit is started only at the first test, and only for the " <>
           "candidate's tags" do
      # A host's state holds a member more under `k`, a ton of the original the candidate
      # drops, which does not fit it by its member keys: the first test leaves it alone,
      # and so does the untest, which starts nothing. (A counter's map left there by a
      # plain swap is refused at its next call since decision 690, a retentive timer's
      # since decision 699, a timer's left under a bool since decision 173, and a dint's 9
      # under the timer since decision 184.)
      v0 = c!("var_input go bool\nvar k ton\nxic go ton k 3")
      v1 = c!("var_input go bool\nvar k ton\nvar_output y bool\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output y bool\nxic go ote y")
      {_, state} = run(v0, [{0, %{"go" => 1}}])
      retentive = Map.put(state.env["k"], "spare", 0)
      {_, state} = Runtime.scan(v1, put_in(state.env["k"], retentive), 10)
      retentive = state.env["k"]
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      assert {_, %Instance{env: %{"k" => ^retentive}}, []} = Edit.untest(edit, state)
    end

    test "a restart during the test drops what only the original declares, and untest " <>
           "starts it again" do
      v1 =
        c!(
          "var_input go bool\nvar_input jog bool\nvar_output lamp bool\nvar n dint 5\n" <>
            "( xic go | xic jog ) ote lamp\nmove 6 n"
        )

      v2 = c!("var_input go bool\nvar_output lamp bool\nxic go ote lamp")
      {_, state} = run(v1, [{0, %{"go" => 1, "jog" => 1}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      state = Runtime.restart(Edit.running(edit), state, :cold)
      refute Map.has_key?(state.env, "n") or Map.has_key?(state.env, "jog")
      {edit, state, report} = Edit.untest(edit, state)
      # A var_input it starts is an input: its value is the host's.
      assert report == [{:added, "n", 5}, {:input, "jog", 0}]
      assert Edit.stage(edit) == :untested
      assert {_, %{env: %{"n" => 6}}} = Runtime.scan(v1, state, 10)
    end

    test "a removed tag is kept, unused, through the test, so the original finds it at untest" do
      v1 =
        c!(
          "var_input go bool\nvar n dint 5\nvar_output lamp bool\nxic go move 6 n\nxic go ote lamp"
        )

      v2 = c!("var_input go bool\nvar_output lamp bool\nxic go ote lamp")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      assert state.env["n"] == 6
      {_edit, state, []} = Edit.untest(edit, state)
      assert state.env["n"] == 6
    end

    test "assemble prunes what only the original declares, cancel after an untest what " <>
           "only the candidate does, and cancel from accept changes nothing" do
      v1 =
        c!("var_input go bool\nvar_output lamp bool\nvar old dint 3\nxic go ote lamp\nmove 4 old")

      v2 = c!("var_input go bool\nvar_output lamp bool\nvar new dint 8\nxic go ote lamp")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      edit = accept!(v1, v2, state)
      assert Edit.cancel(edit, state) == {v1, state, []}

      # Not even an output the candidate drives and the original shows but does not drive.
      v3 = c!("var_input go bool\nvar_output lamp bool\nvar_output y bool\nxic go ote lamp")
      v4 = c!("var_input go bool\nvar_output lamp bool\nvar_output y bool\nxic go ote y")
      {_, s3} = run(v3, [{0, %{"go" => 1}}])
      {testing, s4, _} = Edit.test(accept!(v3, v4, s3), s3)
      assert {_, _, [{:held, "y", 0}]} = Edit.untest(testing, s4)
      assert Edit.cancel(accept!(v3, v4, s3), s3) == {v3, s3, []}

      {testing, tested, [{:added, "new", 8}]} = Edit.test(edit, state)
      assert {^v2, assembled, [{:pruned, "old", 4}]} = Edit.assemble(testing, tested)
      assert assembled == %{tested | env: Map.delete(tested.env, "old")}
      assert Enum.sort(Map.keys(assembled.env)) == Enum.sort(Map.keys(v2.tags))

      {untested, back, []} = Edit.untest(testing, tested)
      assert {^v1, cancelled, [{:pruned, "new", 8}]} = Edit.cancel(untested, back)
      assert cancelled == %{back | env: Map.delete(back.env, "new")}
      assert Enum.sort(Map.keys(cancelled.env)) == Enum.sort(Map.keys(v1.tags))
    end

    test "a switch sets the instance's switched and touches neither now nor first; a " <>
           "prune touches none of them" do
      v1 = c!(@motor)
      {_, state} = run(v1, [{0, %{"start" => 1}}, {10, %{}}])
      v2 = c!(String.replace(@motor, "var t1 ton", "var t1 ton\nvar k dint 1"))
      {edit, tested, _} = Edit.test(accept!(v1, v2, state), state)
      assert {tested.now, tested.first, tested.switched} == {10, false, true}
      {_, assembled, _} = Edit.assemble(edit, tested)
      assert {assembled.now, assembled.first, assembled.switched} == {10, false, true}
      {_, scanned} = Runtime.scan(v2, assembled, 10)
      assert scanned.switched == false

      fresh = Runtime.instance(v1)
      {_, untested, _} = Edit.untest(elem(Edit.test(accept!(v1, v2, fresh), fresh), 0), fresh)
      assert {untested.now, untested.first, untested.switched} == {0, true, true}
    end
  end

  describe "a var_input across a switch (decision 22)" do
    @seal "var_input start bool\nvar_output motor bool\n"
    @stop "var_input stop bool\n"

    test "one the candidate removes is unread at test, and live again at untest with the " <>
           "value the host last sent" do
      v1 = c!(@seal <> @stop <> "( xic start | xic motor ) xio stop ote motor")
      v2 = c!(@seal <> "( xic start | xic motor ) ote motor")

      {%{"motor" => 1}, state} =
        run(v1, [{0, %{"start" => 1, "stop" => 1}}, {10, %{"start" => 1, "stop" => 0}}])

      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:unread, "stop", 0}]

      # The host's duty under test: send only the running program's inputs.
      raises("input `stop` is not declared: the var_inputs are `start`", fn ->
        Runtime.put_inputs(v2, state, %{"stop" => 1})
      end)

      {edit, state, report} = Edit.untest(edit, state)
      assert report == [{:input, "stop", 0}]
      assert Edit.running(edit) == v1
      # The report tells the host to send it before the next scan.
      state = Runtime.put_inputs(v1, state, %{"stop" => 1})
      assert {%{"motor" => 0}, _} = Runtime.scan(v1, state, 10)
    end

    test "an added one reads 0 until the host sends it, and is reported once" do
      v1 = c!(@seal <> "xic start ote motor")
      v2 = c!(@seal <> "var_input jog bool\n( xic start | xic jog ) ote motor")
      {_, state} = run(v1, [{0, %{}}])
      {_edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:input, "jog", 0}]
      assert state.env["jog"] == 0
    end

    test "a section change keeps the value, and is reported as the input it becomes or " <>
           "stops being (decision 25)" do
      v1 = c!(@seal <> "var_input a bool\nvar b bool\nxic a ote motor\nxic start ote b")
      v2 = c!(@seal <> "var a bool\nvar_input b bool\nxic b ote motor\nxic start ote a")
      {_, state} = run(v1, [{0, %{"start" => 1, "a" => 1}}])
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:input, "b", 1}, {:unread, "a", 1}]
      assert %{"a" => 1, "b" => 1} = state.env
      assert {_, _, [{:input, "a", 1}, {:unread, "b", 1}]} = Edit.untest(edit, state)
    end

    # M2-4: a lone instance's var_external is a tag of its own (Logex.Runtime), so an edit
    # moves it as any tag: no rule of the edit names the section.
    test "a var_external run alone is a section like any other: a change to or from one " <>
           "keeps the value, and one that becomes a var_input is reported (decision 25)" do
      v1 = c!(@seal <> "var g bool\nxic start otl g\nxic g ote motor")
      v2 = c!(@seal <> "var_external g bool\nxic start otl g\nxic g ote motor")
      v3 = c!(@seal <> "var_input g bool\nxic g ote motor")
      {_, state} = run(v1, [{0, %{"start" => 1}}, {10, %{"start" => 0}}])
      assert state.env["g"] == 1
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert {report, state.env["g"]} == {[], 1}
      {v2, state, []} = Edit.assemble(edit, state)
      {_edit, state, report} = Edit.test(accept!(v2, v3, state), state)
      assert {report, state.env["g"]} == {[{:input, "g", 1}], 1}
    end

    test "one the state lacks after a plain swap is unread at 0" do
      v0 = c!(@seal <> "xic start ote motor")
      v1 = c!(@seal <> @stop <> "xic start xio stop ote motor")
      v2 = c!(@seal <> "xic start ote motor")
      {_, state} = run(v0, [{0, %{"start" => 1}}])
      {_, state} = Runtime.scan(v1, state, 10)
      refute Map.has_key?(state.env, "stop")

      assert {_, %Instance{env: env}, [{:unread, "stop", 0}]} =
               Edit.test(accept!(v1, v2, state), state)

      refute Map.has_key?(env, "stop")
    end

    test "one the state lacks after a plain swap, that the candidate keeps as a var, is " <>
           "unread at the value the switch starts it at" do
      v0 = c!(@seal <> "xic start ote motor")
      v1 = c!(@seal <> @stop <> "xic start xio stop ote motor")
      v2 = c!(@seal <> "var stop bool 1\nxic start xio stop ote motor")
      {_, state} = run(v0, [{0, %{"start" => 1}}])
      {_, state} = Runtime.scan(v1, state, 10)
      refute Map.has_key?(state.env, "stop")

      # The report states the state it leaves: `stop` holds 1 after the test, not the 0 a
      # read of the state before the start rules would give.
      assert {_, %Instance{env: %{"stop" => 1}}, report} =
               Edit.test(accept!(v1, v2, state), state)

      assert report == [{:added, "stop", 1}, {:unread, "stop", 1}]
    end
  end

  describe "an output an edit leaves undriven holds its value, and is reported (F4)" do
    @out "var_input go bool\nvar_output y bool\n"

    test "one still declared but no longer written, at test and at assemble" do
      v1 = c!(@out <> "xic go ote y")
      v2 = c!(@out <> "var_output z bool\nxic go ote z")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:added, "z", 0}, {:held, "y", 1}]
      {out, state} = Runtime.scan(v2, Runtime.put_inputs(v2, state, %{"go" => 0}), 10)
      assert out == %{"y" => 1, "z" => 0}
      assert {_, _, [{:held, "y", 1}]} = Edit.assemble(edit, state)
    end

    # Decision 725: where the candidate still drives the output, each part it drives no
    # more: an element, or a bit of a word or of an element, told from each program's
    # writes, one through a tag subscript or a tag's bit number a write of every part.
    test "a part of one still driven, an element of an array or a bit of a word, at every step" do
      head =
        "var_input go bool\nvar_input i int\nvar_input v byte\nvar z bool\n" <>
          "var_output w byte\nvar_output g byte[3]\nvar_output o bool[2,2]\n"

      bits_at = fn word, numbers, value ->
        for n <- numbers, do: {:held, "#{word}.#{n}", value}
      end

      bits = &bits_at.(&1, &2, 1)

      for {was, now, held} <- [
            {"xic go ote o[0,1]\nxic go ote o[1,0]", "xic go ote o[0,1]", [{:held, "o[1,0]", 1}]},
            {"xic go ote w.1\nxic go ote w.2", "xic go ote w.2", bits.("w", [1])},
            {"move v w", "xic go ote w.2", bits.("w", [0, 1, 3, 4, 5, 6, 7])},
            {"xic go ote w.1", "xic go ote w.2\nmove v w", []},
            {"xic go ote w.1", "xic go ote w.[i]", []},
            {"xic go ote g[1].3\nxic go ote g[1].4", "xic go ote g[1].4", bits.("g[1]", [3])},
            {"move v g[1]\nmove v g[2]", "xic go ote g[1].3\nmove v g[0]",
             bits.("g[1]", [0, 1, 2, 4, 5, 6, 7]) ++ [{:held, "g[2]", 255}]},
            {"xic go ote g[1].3", "move v g[1]", []},
            {"xic go ote g[1].3", "xic go ote g[1].[i]", []},
            {"move v g[i]", "move v g[0]", [{:held, "g[1]", 255}, {:held, "g[2]", 0}]},
            {"move v g[1]", "move v g[i]", []},
            {"move v g[i]", "xic go ote g[0].3",
             bits_at.("g[0]", [0, 1, 2, 4, 5, 6, 7], 0) ++
               [{:held, "g[1]", 255}, {:held, "g[2]", 0}]},
            {"move v g[i]", "xic go ote g[i].3",
             bits_at.("g[0]", [0, 1, 2, 4, 5, 6, 7], 0) ++
               bits.("g[1]", [0, 1, 2, 4, 5, 6, 7]) ++
               bits_at.("g[2]", [0, 1, 2, 4, 5, 6, 7], 0)},
            {"xic go ote g[1].4\nxic go ote g[i].3", "xic go ote g[i].3", bits.("g[1]", [4])},
            {"xic go ote g[i].3\nxic go ote g[1].4", "xic go ote g[1].4",
             [{:held, "g[0]", 0}, {:held, "g[1].3", 1}, {:held, "g[2]", 0}]},
            {"xic go ote g[1].4", "xic go ote g[1].4\nxic go ote g[i].3", []},
            {"xic go ote w.1", "xic go ote z", [{:held, "w", 2}]}
          ] do
        {v1, v2} = {c!(head <> was), c!(head <> now)}
        {_, state} = run(v1, [{0, %{"go" => 1, "i" => 1, "v" => 255}}])
        edit = accept!(v1, v2, state)
        {edit, state, report} = Edit.test(edit, state)
        assert report == held, was <> "\n-- then --\n" <> now
        assert {_, _, ^held} = Edit.assemble(edit, state)
      end

      # A bit the output of a `cal` fills is its program's write.
      block = "function_block s\nvar_input i bool\nvar_output q bool\nxic i ote q\n"
      {:ok, block} = Logex.compile(block, name: "s")
      calls = "var_input go bool\nvar s1 s\nvar_output w word\nxic go cal s1 go "

      {:ok, v1} = Logex.compile(calls <> "w.1\nxic go ote w.2", name: "p", types: [block])
      {:ok, v2} = Logex.compile(calls <> "w.2", name: "p", types: [block])
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      assert {_, _, [{:held, "w.1", 1}]} = Edit.test(accept!(v1, v2, state), state)

      # A `var` made a var_output drove no output.
      spare = c!("var_input go bool\nvar w byte\nvar_output q bool\nxic go ote w.1\nxic go ote q")

      shown =
        c!(
          "var_input go bool\nvar_output w byte\nvar_output q bool\nxic go ote w.2\nxic go ote q"
        )

      {_, state} = run(spare, [{0, %{"go" => 1}}])
      assert {_, _, []} = Edit.test(accept!(spare, shown, state), state)

      # An untest holds what the candidate alone drove.
      {v1, v2} = {c!(head <> "xic go ote w.2"), c!(head <> "xic go ote w.1\nxic go ote w.2")}
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      assert {edit, state, [{:held, "w.1", 1}]} = Edit.untest(edit, state)
      assert {_, _, [{:held, "w.1", 1}]} = Edit.cancel(edit, state)
    end

    test "one that stops being a var_output holds what its point last received, though " <>
           "logic then writes it as a var" do
      v1 = c!(@out <> "xic go ote y")
      v2 = c!("var_input go bool\nvar y bool\nvar_output z bool\nxio go ote y\nxic y ote z")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:added, "z", 0}, {:held, "y", 1}]
      {out, state} = Runtime.scan(v2, state, 10)
      assert out == %{"z" => 0} and state.env["y"] == 0
      assert {_, _, [{:held, "y", 1}]} = Edit.assemble(edit, state)
    end

    test "one that becomes a var_output no logic writes holds the state's value" do
      v1 = c!("var_input go bool\nvar_output y bool\nvar w bool\nxic go ote y\nxic go ote w")
      v2 = c!("var_input go bool\nvar y bool\nvar_output w bool\nxic go ote y")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:held, "w", 1}, {:held, "y", 1}]

      assert {%{"w" => 1}, state} =
               Runtime.scan(v2, Runtime.put_inputs(v2, state, %{"go" => 0}), 10)

      # After a restart the candidate shows w's initial value, and that is what it holds.
      state = Runtime.restart(v2, state, :cold)
      assert {_, _, [{:held, "w", 0}, {:held, "y", 1}]} = Edit.assemble(edit, state)
    end

    test "at untest, one the candidate added and drove; one never driven is never reported, " <>
           "though read" do
      v1 = c!(@out <> "var_output idle bool\nxic go xio idle ote y")
      v2 = c!(@out <> "var_output idle bool\nvar_output blip bool\nxic go ote y\nxic go ote blip")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, [{:added, "blip", 0}]} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, [{:held, "blip", 1}]} = Edit.untest(edit, state)
      assert {_, _, [{:held, "blip", 1}, {:pruned, "blip", 1}]} = Edit.cancel(edit, state)
    end

    test "one driven only in a group nested in another is driven" do
      v1 = c!(@out <> "var a bool\n( ( xic go ote y | xic a ) | xic a ) ote a")
      v2 = c!(@out <> "var a bool\nxic a ote a")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      assert {_, _, [{:held, "y", 1}]} = Edit.test(accept!(v1, v2, state), state)
      # And driven there, it is not held.
      assert {_, _, []} = Edit.test(accept!(v1, v1, state), state)
    end

    test "a restart does not make up a value: the recorded one stands, and nothing it " <>
           "dropped is pruned" do
      v1 = c!("var_input go bool\nvar_output run_lamp bool\nxic go ote run_lamp")
      v2 = c!("var_input go bool\nvar_output m bool\nxic go ote m")
      {_, state} = run(v1, [{0, %{"go" => 1}}])

      {edit, state, [{:added, "m", 0}, {:held, "run_lamp", 1}]} =
        Edit.test(accept!(v1, v2, state), state)

      state = Runtime.restart(Edit.running(edit), state, :cold)
      refute Map.has_key?(state.env, "run_lamp")
      assert {_, _, [{:held, "run_lamp", 1}]} = Edit.assemble(edit, state)
    end

    test "nothing is known of a point a restart cleared after the scan that showed it" do
      v1 = c!(@out <> "xic go ote y")
      v2 = c!(@out <> "var_output blip bool\nxic go ote y\nxic go ote blip")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {%{"blip" => 1}, state} = Runtime.scan(v2, state, 10)
      # Shown 1, then cleared: the point holds 1, which the state no longer says.
      state = Runtime.restart(v2, state, :cold)
      assert {_, _, []} = Edit.untest(edit, state)
      # A scan since the restart shows it again, so it is known.
      {%{"blip" => 1}, state} = Runtime.scan(v2, state, 10)
      assert {_, _, [{:held, "blip", 1}]} = Edit.untest(edit, state)
    end

    test "a restart since the last scan forgets what the record knew of a point" do
      v1 = c!("var_input go bool\nvar_output y bool 1\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output z bool\nxic go ote z")
      {_, state} = run(v1, [{0, %{"go" => 1}}])

      {edit, state, [{:added, "z", 0}, {:held, "y", 1}]} =
        Edit.test(accept!(v1, v2, state), state)

      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, _} = Edit.untest(edit, state)
      # The original shows y as 0, then a restart puts the state back at 1: the point holds
      # the 0, which neither the state nor the record says, so y is not reported.
      {%{"y" => 0}, state} = drive(v1, state, [{10, %{"go" => 0}}])
      state = Runtime.restart(v1, state, :cold)
      assert state.env["y"] == 1
      assert {_, _, [{:added, "z", 0}]} = Edit.test(edit, state)
    end

    test "with no scan since the last switch, the point is as that switch found it" do
      v1 = c!(@out <> "xic go ote y")
      v2 = c!("var_input go bool\nvar y bool\nvar_output z bool\nxio go ote y\nxic y ote z")
      {_, state} = run(v1, [{0, %{"go" => 1}}])

      {edit, state, [{:added, "z", 0}, {:held, "y", 1}]} =
        Edit.test(accept!(v1, v2, state), state)

      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, _} = Edit.untest(edit, state)
      assert state.env["y"] == 0
      # The original has not scanned since the untest, so the point still holds 1.
      assert {edit, state, [{:held, "y", 1}]} = Edit.test(edit, state)
      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, _} = Edit.untest(edit, state)
      {%{"y" => 1}, state} = Runtime.scan(v1, state, 10)
      {_, state} = Runtime.scan(v1, Runtime.put_inputs(v1, state, %{"go" => 0}), 10)
      # And once it has, the point holds what it showed last.
      assert {_, _, [{:held, "y", 0}]} = Edit.test(edit, state)
    end

    test "a restart after a switch, with no scan since, leaves the record standing at the " <>
           "next switch" do
      v1 = c!(@out <> "xic go ote y")
      v2 = c!(@out <> "var_output blip bool\nxic go ote y\nxic go ote blip")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {%{"blip" => 1}, state} = Runtime.scan(v2, state, 10)
      {edit, state, [{:held, "blip", 1}]} = Edit.untest(edit, state)
      {edit, state, []} = Edit.test(edit, state)
      # The restart clears the state, not the point: nothing has scanned since the
      # candidate showed blip as 1, so the point still holds it.
      state = Runtime.restart(Edit.running(edit), state, :cold)
      assert %Instance{switched: true, env: %{"blip" => 0}} = state
      assert {_, _, [{:held, "blip", 1}]} = Edit.untest(edit, state)
    end

    test "before any scan, a point no program has shown is not reported" do
      v1 = c!(@out <> "xic go ote y")
      v2 = c!(@out <> "var_output z bool\nvar w bool\nxic go ote w")
      fresh = Runtime.instance(v1)
      # y is still shown by the candidate, which holds it at the state's value.
      assert {:ok, _edit, [{:added, "w", 0}, {:added, "z", 0}, {:held, "y", 0}]} =
               Edit.accept(v1, v2, fresh)

      v3 = c!("var_input go bool\nvar_output z bool\nxic go ote z")
      assert {:ok, _edit, [{:added, "z", 0}]} = Edit.accept(v1, v3, fresh)
    end
  end

  describe "a changed initial value (decision 29)" do
    test "for a kept var or var_output, keeps the running value, is reported at each " <>
           "switch, and applies at a restart" do
      # A timer's preset is not the initial value of a bool or a dint.
      v1 =
        c!("var_input go bool\nvar_output sp dint 1200\nvar b bool\nvar t1 ton\nxic go ton t1 50")

      v2 =
        c!(
          "var_input go bool\nvar_output sp dint 900\nvar b bool 1\nvar t1 ton\nxic go ton t1 80"
        )

      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)

      assert report == [
               {:initial_changed, "b", {0, 1}},
               {:initial_changed, "sp", {1200, 900}},
               {:preset, "t1", {50, 80}}
             ]

      assert %{"sp" => 1200, "b" => 0} = state.env
      {edit, back, report} = Edit.untest(edit, state)

      assert report == [
               {:initial_changed, "b", {1, 0}},
               {:initial_changed, "sp", {900, 1200}},
               {:preset, "t1", {80, 50}}
             ]

      assert back.env == %{state.env | "t1" => %{state.env["t1"] | "pre" => 50}}
      {edit, state, _} = Edit.test(edit, back)
      assert {_, _, []} = Edit.assemble(edit, state)
      assert %{"sp" => 900, "b" => 1} = Runtime.restart(v2, state, :cold).env
    end

    # Until decision 173 a timer's map a plain swap left under the bool `x` reached the
    # first test, which started it again and reported it :added, not :initial_changed; now
    # a value that is no integer under a bool never reaches an edit: the plain swap's scan
    # and the accept both refuse it, so a tag with an initial value is started again by
    # nothing that a state can hold.
    test "is not reported for a tag the first test would start again, which no state reaches" do
      p0 = c!("var x ton\nvar_output y bool\nxio y ton x 7")
      v1 = c!("var x bool\nvar_output y bool\nxic x ote y")
      v2 = c!("var x bool 1\nvar_output y bool\nxic x ote y")
      {_, state} = run(p0, [{0, %{}}])

      message =
        "state.env holds `x` outside its type: it is a bool, and only 0 or 1 fit, found " <>
          inspect(state.env["x"])

      assert_raise ArgumentError, message, fn -> drive(v1, state, [{0, %{}}]) end
      assert_raise ArgumentError, message, fn -> Edit.accept(v1, v2, state) end
    end

    test "is not reported for a var_input of the program started, whose value a restart keeps" do
      v1 = c!("var sp dint 100\nvar_output out dint\nmove sp out")
      v2 = c!("var_input sp dint\nvar_output out dint\nmove sp out")
      {_, state} = run(v1, [{0, %{}}])
      {edit, state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:input, "sp", 100}]
      assert Runtime.restart(v2, state, :cold).env["sp"] == 100

      assert {_, _, [{:initial_changed, "sp", {0, 100}}, {:unread, "sp", 100}]} =
               Edit.untest(edit, state)
    end

    test "is not reported for a tag only one program declares" do
      v1 = c!("var_input go bool\nvar_output sp dint 1200\nxic go move sp sp")
      v2 = c!("var_input go bool\nvar_output sq dint 900\nxic go move sq sq")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {_edit, _state, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:added, "sq", 900}, {:held, "sp", 1200}]
    end
  end

  describe "a timer's .pre across a switch (decision 23, fix F1)" do
    @timed "var_input go bool\nvar_input w bool\nvar_input sp dint\nvar t1 ton\n" <>
             "xic w move sp t1.pre\n"

    test "follows the new preset where it still holds the old one, and untest gives it back" do
      v1 = c!(@timed <> "xic go ton t1 5000")
      v2 = c!(@timed <> "xic go ton t1 9000")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      assert forecast == [{:preset, "t1", {5000, 9000}}]
      {edit, state, ^forecast} = Edit.test(edit, state)
      assert state.env["t1"]["pre"] == 9000
      {_, state} = Runtime.scan(v2, state, 10)
      {edit, state, [{:preset, "t1", {9000, 5000}}]} = Edit.untest(edit, state)
      assert state.env["t1"]["pre"] == 5000

      assert {_, %Instance{env: %{"t1" => %{"pre" => 9000}}}, [{:preset, "t1", {5000, 9000}}]} =
               Edit.test(edit, state)
    end

    test "is kept where logic changed it, as the test finds it and not as accept did " <>
           "(decision 27)" do
      v1 = c!(@timed <> "xic go ton t1 5000")
      v2 = c!(@timed <> "xic go ton t1 9000")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {:ok, edit, [{:preset, "t1", {5000, 9000}}]} = Edit.accept(v1, v2, state)
      {_, state} = drive(v1, state, [{10, %{"w" => 1, "sp" => 7000}}, {10, %{"w" => 0}}])
      {_edit, state, report} = Edit.test(edit, state)
      assert report == [{:preset_kept, "t1", {7000, 9000}}]
      assert state.env["t1"]["pre"] == 7000
    end

    test "untest gives back exactly the .pre its test found, where the test moved none (F1)" do
      r =
        "var_input go bool\nvar_input up bool\nvar_output lamp bool\nvar t1 ton\n" <>
          "xic up move 8000 t1.pre\n"

      v1 = c!(r <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      v2 = c!(r <> "xic go ton t1 8000\nxic t1.dn ote lamp")
      {_, state} = run(v1, [{0, %{"go" => 1, "up" => 1}}, {10, %{"up" => 0}}, {6000, %{}}])
      assert %{"pre" => 8000, "acc" => 6010, "dn" => 0} = state.env["t1"]
      # Logic gave .pre the candidate's preset: the test moves nothing, and reports nothing.
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:preset_kept, "t1", {8000, 5000}}]
      assert state.env["t1"]["pre"] == 8000
      # The original's next scan, as if no edit had been taken: the lamp stays off.
      assert {%{"lamp" => 0}, _} = Runtime.scan(v1, state, 10)
    end

    test "a .pre logic changed since the last switch is not given back: the preset rules " <>
           "apply instead" do
      v1 = c!(@timed <> "xic go ton t1 5000")
      v2 = c!(@timed <> "xic go ton t1 9000")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, [{:preset, "t1", {5000, 9000}}]} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = drive(v2, state, [{10, %{"w" => 1, "sp" => 7000}}, {10, %{"w" => 0}}])
      {edit, state, report} = Edit.untest(edit, state)
      assert report == [{:preset_kept, "t1", {7000, 5000}}]
      assert state.env["t1"]["pre"] == 7000
      # What this untest found, the next test gives back.
      assert {_, _, [{:preset_kept, "t1", {7000, 9000}}]} = Edit.test(edit, state)
    end

    test "a timer whose ton the candidate removes keeps its .pre frozen (decision 23)" do
      e = "var_input go bool\nvar_output early bool\nvar t1 ton\nge t1.acc t1.pre ote early\n"
      v1 = c!(e <> "xic go ton t1 5000")
      v2 = c!(e)
      {%{"early" => 0}, state} = run(v1, [{0, %{"go" => 1}}, {3000, %{}}])
      assert state.env["t1"]["acc"] == 3000
      {_edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      assert state.env["t1"]["pre"] == 5000
      # At a .pre of 0 the candidate's first scan would turn `early` on.
      assert {%{"early" => 0}, _} = Runtime.scan(v2, state, 10)
    end

    test "a ton the switch restores, where logic changed the frozen .pre, takes its preset " <>
           "outright" do
      tb = "var_input go bool\nvar_input w bool\nvar_output y bool\nvar t1 ton\n"
      v1 = c!(tb <> "xic go ton t1 5000\nxic t1.dn ote y")
      v2 = c!(tb <> "xic w move 3000 t1.pre\nxic t1.dn ote y")
      {_, state} = run(v1, [{0, %{"go" => 1}}, {100, %{}}])
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = drive(v2, state, [{10, %{"w" => 1}}])
      assert state.env["t1"]["pre"] == 3000
      {_edit, untested, report} = Edit.untest(edit, state)

      assert report == [
               {:preset, "t1", {3000, 5000}},
               {:resumed, "t1", 10},
               {:unwritten, "t1.pre", 5000}
             ]

      assert untested == %{state | env: rebuilt(state.env, report), switched: true}
      assert %{"pre" => 5000, "last" => 110} = untested.env["t1"]
    end

    test "a ton removed, assembled and restored at a new preset takes it outright, as a " <>
           "restart would (decision 23)" do
      tb = "var_input go bool\nvar_output y bool\nvar t1 ton\nxic t1.dn ote y\n"
      v1 = c!(tb <> "xic go ton t1 5000")
      v2 = c!(tb)
      v3 = c!(tb <> "xic go ton t1 8000")
      {_, state} = run(v1, [{0, %{"go" => 1}}, {100, %{}}])
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {^v2, state, []} = Edit.assemble(edit, state)
      {_, state} = Runtime.scan(v2, state, 10)
      assert state.env["t1"]["pre"] == 5000
      {_edit, state, report} = Edit.test(accept!(v2, v3, state), state)
      assert report == [{:preset, "t1", {5000, 8000}}, {:resumed, "t1", 10}]
      assert state.env["t1"]["pre"] == Runtime.restart(v3, state, :cold).env["t1"]["pre"]
    end

    test "a ton the candidate adds on a timer no ton ran takes its preset outright, and " <>
           "untest gives back the .pre it found, with no forecast of .dn" do
      v1 = c!("var_input go bool\nvar_output y bool\nvar t1 ton\nxic t1.dn ote y")

      v2 =
        c!("var_input go bool\nvar_output y bool\nvar t1 ton\nxic go ton t1 300\nxic t1.dn ote y")

      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, [{:preset, "t1", {0, 300}}]} = Edit.test(accept!(v1, v2, state), state)
      {%{"y" => 0}, state} = Runtime.scan(v2, state, 10)
      assert %{"en" => 1, "dn" => 0, "acc" => 0} = state.env["t1"]
      # Back at 0, with .acc at it: .dn would rise, if a ton of the original counted it.
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:preset, "t1", {300, 0}}]
      assert state.env["t1"]["pre"] == 0
    end

    test "a later test gives a timer the original runs no ton on the .pre it had under the " <>
           "candidate (F1)" do
      timed = "var_output y bool\n" <> @timed
      v1 = c!(timed <> "xic t1.dn ote y")
      v2 = c!(timed <> "xic go ton t1 9000\nxic t1.dn ote y")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, [{:preset, "t1", {0, 9000}}]} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = drive(v2, state, [{10, %{"w" => 1, "sp" => 7000}}, {10, %{"w" => 0}}])
      # Frozen under the original, which runs no ton on it.
      {edit, state, []} = Edit.untest(edit, state)
      assert state.env["t1"]["pre"] == 7000
      assert {_, state, [{:preset_kept, "t1", {7000, 9000}}]} = Edit.test(edit, state)
      assert state.env["t1"]["pre"] == 7000
    end

    test "untest gives back the .pre of a timer the candidate drops, though logic changed it" do
      d = "var_input go bool\nvar_input w bool\nvar_output y bool\n"
      v1 = c!(d <> "var t1 ton\nxic w move 7000 t1.pre\nxic go ton t1 5000\nxic go ote y")
      v2 = c!(d <> "xic go ote y")
      {_, state} = run(v1, [{0, %{"go" => 1, "w" => 1}}, {10, %{"w" => 0}}])
      assert state.env["t1"]["pre"] == 7000
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:preset_kept, "t1", {7000, 5000}}, {:resumed, "t1", 10}]
      assert state.env["t1"]["pre"] == 7000
    end

    test "a timer the candidate removes is kept, unused, through the test, and the original " <>
           "finds it as it was" do
      v1 =
        c!(
          "var_input go bool\nvar_output lamp bool\nvar t1 ton\n" <>
            "xic go ton t1 5000\nxic t1.dn ote lamp"
        )

      v2 = c!("var_input go bool\nvar_output lamp bool\nxic go ote lamp")
      {_, state} = run(v1, [{0, %{"go" => 1}}, {10, %{}}])
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = Runtime.scan(v2, state, 10)
      assert %{"pre" => 5000, "acc" => 10, "en" => 1} = state.env["t1"]
      {_edit, state, [{:resumed, "t1", 10}]} = Edit.untest(edit, state)
      {%{"lamp" => 0}, state} = Runtime.scan(v1, state, 10)
      assert %{"pre" => 5000, "acc" => 20, "dn" => 0} = state.env["t1"]
    end
  end

  describe "a timer's .dn after its .pre moves (fix F6)" do
    defp lamp(preset),
      do:
        c!(
          "var_input go bool\nvar_input sp dint\nvar_output lamp bool\nvar t1 ton\n" <>
            "xic go ton t1 #{preset}\nxic t1.dn ote lamp"
        )

    test "a preset raised over a done timer's .acc drops .dn at the next scan with its rung " <>
           "true, and the report says so" do
      {%{"lamp" => 1}, state} = run(lamp(1000), [{0, %{"go" => 1}}, {1500, %{}}])
      assert %{"acc" => 1000, "dn" => 1} = state.env["t1"]
      {:ok, edit, forecast} = Edit.accept(lamp(1000), lamp(5000), state)
      assert forecast == [{:dn_drops, "t1", {1000, 5000}}, {:preset, "t1", {1000, 5000}}]
      {edit, tested, ^forecast} = Edit.test(edit, state)
      assert {%{"lamp" => 0}, scanned} = Runtime.scan(lamp(5000), tested, 10)
      assert %{"acc" => 1010, "dn" => 0} = scanned.env["t1"]
      # Given back with no scan between, at its .acc: still done, so no news of .dn.
      assert {_, _, [{:preset, "t1", {5000, 1000}}]} = Edit.untest(edit, tested)
    end

    test "unless .pre - .acc ms have passed by that scan" do
      {_, state} = run(lamp(1000), [{0, %{"go" => 1}}, {1500, %{}}])

      {_edit, state, [{:dn_drops, "t1", {1000, 1005}}, {:preset, "t1", {1000, 1005}}]} =
        Edit.test(accept!(lamp(1000), lamp(1005), state), state)

      assert {%{"lamp" => 0}, _} = Runtime.scan(lamp(1005), state, 4)
      assert {%{"lamp" => 1}, _} = Runtime.scan(lamp(1005), state, 5)
    end

    test "a preset lowered under a timing timer's .acc raises .dn at that scan; lowered on " <>
           "a done timer, .dn stays" do
      {_, timing} = run(lamp(5000), [{0, %{"go" => 1}}, {2000, %{}}])
      {_edit, state, report} = Edit.test(accept!(lamp(5000), lamp(1000), timing), timing)
      assert report == [{:dn_rises, "t1", {2000, 1000}}, {:preset, "t1", {5000, 1000}}]
      assert {%{"lamp" => 1}, state} = Runtime.scan(lamp(1000), state, 0)
      assert %{"dn" => 1, "acc" => 1000} = state.env["t1"]

      {_, done} = run(lamp(5000), [{0, %{"go" => 1}}, {6000, %{}}])

      assert {_, _, [{:preset, "t1", {5000, 1000}}]} =
               Edit.test(accept!(lamp(5000), lamp(1000), done), done)
    end

    # The review after Milestone 6 (b4-edit-3): a timer timing at its last run catches up,
    # at its next run with its rung true, the time from that run to the switch, which its
    # own jump held it from counting here, so a drop that catch-up makes impossible is not
    # forecast, where until then it was, and one it leaves possible still is.
    test "is not forecast where the time a frozen timer catches up reaches the new .pre" do
      for kind <- ["ton", "rto"],
          {held, forecast, q} <- [
            {100, [{:preset, "t", {20, 50}}], 1},
            {10, [{:dn_drops, "t", {20, 50}}, {:preset, "t", {20, 50}}], 0}
          ] do
        frozen = fn preset ->
          c!(
            "var_input j bool\nvar_input a bool\nvar_output q bool\nvar t #{kind}\n" <>
              "xic j jmp over\nxic a #{kind} t #{preset}\nlbl over xic t.dn ote q"
          )
        end

        {_, state} = run(frozen.(20), [{0, %{"a" => 1}}, {30, %{}}, {held, %{"j" => 1}}])
        assert %{"acc" => 20, "dn" => 1, "en" => 1, "last" => 30} = state.env["t"]
        assert state.now == 30 + held

        {:ok, edit, ^forecast} = Edit.accept(frozen.(20), frozen.(50), state)
        {_edit, tested, ^forecast} = Edit.test(edit, state)

        {%{"q" => ^q}, _} =
          Runtime.scan(frozen.(50), Runtime.put_inputs(frozen.(50), tested, %{"j" => 0}), 1)
      end
    end

    # Decision 381 (the maintainer, 2026-11-01), RV-3's question 8: a timer timing at its
    # last run, `.dn` 0, whose `.acc` is below the raised `.pre` but reaches it with the
    # time its own jump held it from counting, sets `.dn` at its next run with its rung
    # true, the first scan after the test, and the forecast says so, `:dn_rises` with the
    # state's `.acc`, a `ton`'s and an `rto`'s; one the catch-up does not bring there is
    # forecast nothing. Until RV-10 neither was forecast.
    test "a rise the catch-up alone makes is forecast, and borne out at the first scan" do
      for kind <- ["ton", "rto"],
          {held, forecast, q} <- [
            {100, [{:dn_rises, "t", {10, 50}}, {:preset, "t", {40, 50}}], 1},
            {20, [{:preset, "t", {40, 50}}], 0}
          ] do
        frozen = fn preset ->
          c!(
            "var_input j bool\nvar_input a bool\nvar_output q bool\nvar t #{kind}\n" <>
              "xic j jmp over\nxic a #{kind} t #{preset}\nlbl over xic t.dn ote q"
          )
        end

        {_, state} = run(frozen.(40), [{0, %{"a" => 1}}, {10, %{}}, {held, %{"j" => 1}}])
        assert %{"acc" => 10, "dn" => 0, "en" => 1, "last" => 10} = state.env["t"]

        {:ok, edit, ^forecast} = Edit.accept(frozen.(40), frozen.(50), state)
        {_edit, tested, ^forecast} = Edit.test(edit, state)

        {%{"q" => ^q}, _} =
          Runtime.scan(frozen.(50), Runtime.put_inputs(frozen.(50), tested, %{"j" => 0}), 1)
      end
    end

    # RV-3's review: only a timer timing at its last run, `.en` 1, catches up; an rto
    # stopped done, `.en` 0, counts none of the time it was frozen, so a preset raised past
    # its `.acc` still drops its `.dn`, and the forecast says so.
    test "is forecast for an rto stopped done and frozen, which catches up no time" do
      frozen = fn preset ->
        c!(
          "var_input j bool\nvar_input a bool\nvar_output q bool\nvar t rto\n" <>
            "xic j jmp over\nxic a rto t #{preset}\nlbl over xic t.dn ote q"
        )
      end

      {_, state} =
        run(frozen.(20), [{0, %{"a" => 1}}, {30, %{}}, {10, %{"a" => 0}}, {100, %{"j" => 1}}])

      assert %{"acc" => 20, "dn" => 1, "en" => 0, "last" => 40} = state.env["t"]
      forecast = [{:dn_drops, "t", {20, 50}}, {:preset, "t", {20, 50}}]
      {:ok, edit, ^forecast} = Edit.accept(frozen.(20), frozen.(50), state)
      {_edit, tested, ^forecast} = Edit.test(edit, state)
      inputs = %{"j" => 0, "a" => 1}

      assert {%{"q" => 0}, %{env: %{"t" => %{"acc" => 20, "dn" => 0}}}} =
               Runtime.scan(frozen.(50), Runtime.put_inputs(frozen.(50), tested, inputs), 1)
    end

    test "is not forecast for an idle timer, which starts timing against whatever .pre it has" do
      {_, idle} = run(lamp(5000), [{0, %{"go" => 0}}])
      assert %{"en" => 0, "dn" => 0, "acc" => 0} = idle.env["t1"]

      assert {_, _, [{:preset, "t1", {5000, 0}}]} =
               Edit.test(accept!(lamp(5000), lamp(0), idle), idle)
    end

    test "counts a negative .acc as 0, as ton does" do
      neg = fn preset ->
        c!(
          "var_input go bool\nvar_input sp dint\nvar t1 ton\n" <>
            "xic go ton t1 #{preset}\nxic go move sp t1.acc"
        )
      end

      {_, state} = run(neg.(5000), [{0, %{"go" => 1, "sp" => -5}}, {10, %{}}])
      assert %{"acc" => -5, "dn" => 0, "en" => 1} = state.env["t1"]
      {_edit, state, report} = Edit.test(accept!(neg.(5000), neg.(0), state), state)
      assert report == [{:dn_rises, "t1", {0, 0}}, {:preset, "t1", {5000, 0}}]
      {_, state} = Runtime.scan(neg.(0), state, 10)
      assert state.env["t1"]["dn"] == 1
    end
  end

  describe "a timer the switch gives back its ton resumes from the switch (§4.9's Resume rule)" do
    @back "var_input go bool\nvar_output lamp bool\nvar t1 ton\n"

    test "so the time no ton ran it is not caught up" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {990, %{}}])
      assert %{"acc" => 990, "en" => 1} = state.env["t1"]
      {edit, state, []} = Edit.test(accept!(b1, b2, state), state)
      {_, state} = drive(b2, state, List.duplicate({1000, %{}}, 58))
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:resumed, "t1", 58_000}]
      assert state.env["t1"]["last"] == state.now
      {%{"lamp" => 0}, state} = Runtime.scan(b1, state, 10)
      assert %{"acc" => 1000, "dn" => 0} = state.env["t1"]
    end

    test "and so does one the candidate added, frozen while the original ran" do
      v1 = c!("var_input go bool\nvar_output y bool\nxic go ote y")
      v2 = c!("var_input go bool\nvar_output y bool\nvar t2 ton\nxic go ote y\nxic go ton t2 900")
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = drive(v2, state, List.duplicate({10, %{}}, 3))
      {edit, state, []} = Edit.untest(edit, state)
      {_, state} = drive(v1, state, List.duplicate({10, %{}}, 50))
      {_edit, state, report} = Edit.test(edit, state)
      assert report == [{:resumed, "t2", 500}]
      {_, state} = Runtime.scan(v2, state, 10)
      assert state.env["t2"]["acc"] == 30
    end

    test "and an untest with no scan since gives the resume back, so a plain swap after " <>
           "catches up as it would have (F11)" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {1000, %{}}])
      {edit, state, _} = Edit.test(accept!(b1, b2, state), state)
      {^b2, state, _} = Edit.assemble(edit, state)
      {_, frozen} = Runtime.scan(b2, state, 3000)
      assert %{"en" => 1, "last" => 1000} = frozen.env["t1"]
      {edit, tested, [{:resumed, "t1", 3000}]} = Edit.test(accept!(b2, b1, frozen), frozen)
      {edit, untested, report} = Edit.untest(edit, tested)
      assert report == [{:resume_undone, "t1", 3000}]
      assert untested == %{tested | env: rebuilt(tested.env, report)}
      assert untested.env == frozen.env
      {^b2, cancelled, []} = Edit.cancel(edit, untested)
      {_, cancelled} = Runtime.scan(b2, cancelled, 1000)
      {_, frozen} = Runtime.scan(b2, frozen, 1000)
      assert cancelled == frozen
      assert {%{"lamp" => 1}, _} = Runtime.scan(b1, cancelled, 1000)
    end

    test "but not after a scan of the program the test started" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {1000, %{}}])
      {edit, state, _} = Edit.test(accept!(b1, b2, state), state)
      {^b2, state, _} = Edit.assemble(edit, state)
      {_, state} = Runtime.scan(b2, state, 3000)
      {edit, state, [{:resumed, "t1", 3000}]} = Edit.test(accept!(b2, b1, state), state)
      {_, state} = Runtime.scan(b1, state, 0)
      assert {_, %{env: %{"t1" => %{"last" => 4000}}}, []} = Edit.untest(edit, state)
    end

    test "nor after a restart of it, which started the timer again" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {1000, %{}}])
      {edit, state, _} = Edit.test(accept!(b1, b2, state), state)
      {^b2, state, _} = Edit.assemble(edit, state)
      {_, state} = Runtime.scan(b2, state, 3000)
      {edit, state, [{:resumed, "t1", 3000}]} = Edit.test(accept!(b2, b1, state), state)
      state = Runtime.restart(b1, state, :cold)
      assert {_, ^state, []} = Edit.untest(edit, state)
    end

    test "but not one that was not timing when it last ran" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 0}}, {10, %{}}])
      {edit, state, []} = Edit.test(accept!(b1, b2, state), state)
      {_, state} = drive(b2, state, List.duplicate({10, %{}}, 5))
      assert {_, _, []} = Edit.untest(edit, state)
    end

    test "nor one a ton ran at the last scan: a switch with no scan since resumes nothing" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {10, %{}}])
      {edit, state, []} = Edit.test(accept!(b1, b2, state), state)
      assert {_, _, []} = Edit.untest(edit, state)
    end

    test "nor one the program started runs no ton on" do
      b1 = c!(@back <> "xic go ton t1 5000\nxic t1.dn ote lamp")
      b2 = c!(@back <> "xic t1.dn ote lamp")
      b3 = c!(@back <> "var_output z bool\nxic t1.dn ote lamp\nxic go ote z")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {10, %{}}])
      {edit, state, []} = Edit.test(accept!(b1, b2, state), state)
      {^b2, state, []} = Edit.assemble(edit, state)
      {_, state} = Runtime.scan(b2, state, 10)
      assert %{"en" => 1, "last" => 10} = state.env["t1"]
      assert {_, _, [{:added, "z", 0}]} = Edit.test(accept!(b2, b3, state), state)
    end
  end

  describe "a resume asks who has held the instance since the last switch (decision 336)" do
    # The configuration edit's case is `config_edit_test.exs`'s, of the same name. A lone
    # instance's clock moves only by its own scans, so no program holds it unscanned for
    # any time and the time a resume takes is the program stopped's by construction: the
    # same sequence finishes on time, as it did before decision 336.
    test "a conveyor's lube timer, tested, untested, 30 ms with no scan, and tested and " <>
           "untested at once, finishes on time" do
      head = "var_input run bool\nvar_output oiled bool\nvar lube rto\n\n"
      original = c!(head <> "xic run rto lube 30\nxic lube.dn ote oiled", "conveyor")
      candidate = c!(head <> "xic lube.dn ote oiled", "conveyor")
      {_, state} = run(original, [{0, %{"run" => 1}}, {10, %{}}])
      assert %{"acc" => 10, "en" => 1, "last" => 10} = state.env["lube"]

      {edit, state, _} = Edit.test(accept!(original, candidate, state), state)
      {_, state} = Runtime.scan(candidate, state, 0)
      {edit, state, report} = Edit.untest(edit, state)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))

      # 30 ms in which the host scans nothing, as an event task's instance, then a test
      # and an untest at once: the timer is given back exactly.
      {edit, state, _} = Edit.test(edit, state)
      {_edit, state, report} = Edit.untest(edit, state)
      refute Enum.any?(report, &match?({:resumed, _, _}, &1))
      assert %{"acc" => 10, "last" => 10} = state.env["lube"]

      # Its next scan, 35 ms on, catches up the 35 ms, and the lube is done.
      assert {%{"oiled" => 1}, %{env: %{"lube" => %{"dn" => 1}}}} =
               Runtime.scan(original, state, 35)
    end

    # Decision 339: a resume counts from the last switch whether or not a scan has run
    # since, so a lone instance's timer frozen by the original's own jump when tested
    # keeps that frozen time, which it catches up as decision 82 has a skipped timer do.
    test "a lube timer the original's jump froze before the test catches up that time " <>
           "after the candidate's scans (decision 339)" do
      head = "var_input run bool\nvar_input hold bool\nvar_output oiled bool\nvar lube rto\n\n"
      oiled = "lbl skip xic lube.dn ote oiled"
      original = c!(head <> "xic hold jmp skip\nxic run rto lube 1000\n" <> oiled, "conveyor")
      candidate = c!(head <> "xic hold jmp skip\n" <> oiled, "conveyor")

      # Timing 10 ms, then frozen by `hold` from 10 to the test at 30.
      {_, state} = run(original, [{0, %{"run" => 1}}, {10, %{}}, {20, %{"hold" => 1}}])
      assert %{"acc" => 10, "en" => 1, "last" => 10} = state.env["lube"]
      assert state.now == 30

      # The candidate holds it from 30 and scans it at 50; the untest resumes by its 20 ms
      # alone, where until decision 339 a scan since the test moved `last` to 50.
      {edit, state, _} = Edit.test(accept!(original, candidate, state), state)
      {_, state} = Runtime.scan(candidate, state, 20)
      {_edit, state, report} = Edit.untest(edit, state)
      assert {:resumed, "lube", 20} in report
      assert %{"acc" => 10, "last" => 30} = state.env["lube"]

      # `hold` let go at 55: the 20 ms the original froze it and the 5 since the untest.
      {_, state} = Runtime.scan(original, Runtime.put_inputs(original, state, %{"hold" => 0}), 5)
      assert state.env["lube"]["acc"] == 10 + 20 + 5
    end

    # A switch that only gives the instance back, with no scan since the last, resumes
    # nothing more: it gives back what the last switch moved, so an untest that resumed,
    # a test and an untest at once leave the timer where that untest left it.
    test "a test and an untest at once after an untest that resumed give the lube timer " <>
           "back exactly (decision 339, fix F11)" do
      head = "var_input run bool\nvar_input hold bool\nvar_output oiled bool\nvar lube rto\n\n"
      oiled = "lbl skip xic lube.dn ote oiled"
      original = c!(head <> "xic hold jmp skip\nxic run rto lube 1000\n" <> oiled, "conveyor")
      candidate = c!(head <> "xic hold jmp skip\n" <> oiled, "conveyor")

      # Timing 10 ms, frozen by `hold` from 10 to the test at 20; the candidate's scan at
      # 40, untested: resumed by its 20 ms, `last` 30, behind the clock by the original's
      # frozen 10 ms.
      {_, state} = run(original, [{0, %{"run" => 1}}, {10, %{}}, {10, %{"hold" => 1}}])
      {edit, state, _} = Edit.test(accept!(original, candidate, state), state)
      {_, state} = Runtime.scan(candidate, state, 20)
      {edit, state, report} = Edit.untest(edit, state)
      assert {:resumed, "lube", 20} in report
      assert %{"acc" => 10, "last" => 30} = state.env["lube"]

      # Tested and untested at once: the test gives the resume back, and the untest gives
      # that back and resumes nothing more, the timer where the first untest left it.
      {edit, state, report} = Edit.test(edit, state)
      assert {:resume_undone, "lube", 20} in report
      {_edit, state, report} = Edit.untest(edit, state)
      assert {:resumed, "lube", 20} in report
      assert %{"acc" => 10, "last" => 30} = state.env["lube"]

      # `hold` let go at 45: the original's frozen 10 ms and the 5 since the untest.
      {_, state} = Runtime.scan(original, Runtime.put_inputs(original, state, %{"hold" => 0}), 5)
      assert state.env["lube"]["acc"] == 10 + 10 + 5
    end

    # Two switches that only give the instance back each swap who holds it from when, so
    # a later hold's end counts from the hold the original began before them.
    test "a test and an untest at once leave the original holding from its own untest, " <>
           "which a later test's resume counts from (decision 339)" do
      head = "var_input run bool\nvar_input hold bool\nvar_output oiled bool\nvar lube rto\n\n"
      oiled = "lbl skip xic lube.dn ote oiled"
      timing = c!(head <> "xic run rto lube 1000\n" <> oiled, "conveyor")
      original = c!(head <> "xic hold jmp skip\n" <> oiled, "conveyor")
      candidate = c!(head <> "xic hold jmp skip\nxic run rto lube 1000\n" <> oiled, "conveyor")

      # The lube timed 10 ms by a program swapped out at 20 for the original, which does
      # not run it; tested at 20, resumed by the 10 ms the original held it.
      {_, state} = run(timing, [{0, %{"run" => 1}}, {10, %{}}])
      {_, state} = Runtime.scan(original, state, 10)
      {edit, state, report} = Edit.test(accept!(original, candidate, state), state)
      assert {:resumed, "lube", 10} in report

      # The candidate, `hold` set, freezes it from 20 to the untest at 30; a test and an
      # untest at once give the instance back each way, the original holding it from 30.
      {_, state} =
        Runtime.scan(candidate, Runtime.put_inputs(candidate, state, %{"hold" => 1}), 10)

      {edit, state, _} = Edit.untest(edit, state)
      {edit, state, _} = Edit.test(edit, state)
      {edit, state, _} = Edit.untest(edit, state)
      assert %{"acc" => 10, "last" => 20} = state.env["lube"]

      # The original holds it to 50; tested there, resumed by its 20 ms since 30 alone, so
      # the candidate's frozen 10 ms are caught up when `hold` lets go at 55.
      {_, state} = Runtime.scan(original, state, 20)
      {_edit, state, report} = Edit.test(edit, state)
      assert {:resumed, "lube", 20} in report
      assert %{"acc" => 10, "last" => 40} = state.env["lube"]

      {_, state} =
        Runtime.scan(candidate, Runtime.put_inputs(candidate, state, %{"hold" => 0}), 5)

      assert state.env["lube"]["acc"] == 10 + 10 + 5
    end

    # A switch that only gives the instance back after two hold's ends gives it to the
    # program that held it before the second, from when that hold began, so a later hold's
    # end counts from there and never from before it.
    test "a give-back after two holds' ends counts the original's hold from its own " <>
           "untest, not from the timer's last run (decision 339)" do
      head = "var_input run bool\nvar_input hold bool\nvar_output oiled bool\nvar lube rto\n\n"
      oiled = "lbl skip xic lube.dn ote oiled"
      timing = c!(head <> "xic run rto lube 1000\n" <> oiled, "conveyor")
      original = c!(head <> "xic hold jmp skip\n" <> oiled, "conveyor")
      candidate = c!(head <> "xic hold jmp skip\nxic run rto lube 1000\n" <> oiled, "conveyor")

      # The lube timed 10 ms by a program swapped out at 20 for the original; tested at 20,
      # resumed by the 10 ms the original held it.
      {_, state} = run(timing, [{0, %{"run" => 1}}, {10, %{}}])
      {_, state} = Runtime.scan(original, state, 10)
      {edit, state, report} = Edit.test(accept!(original, candidate, state), state)
      assert {:resumed, "lube", 10} in report

      # The candidate freezes it, `hold` set, from 20 to its untest at 30, a hold's end; the
      # original holds it to 40, tested there, a second hold's end, resumed by its 10 ms
      # since 30, and untested at once, a give-back: the original holds it from 30 again.
      {_, state} =
        Runtime.scan(candidate, Runtime.put_inputs(candidate, state, %{"hold" => 1}), 10)

      {edit, state, _} = Edit.untest(edit, state)
      {_, state} = Runtime.scan(original, state, 10)
      {edit, state, report} = Edit.test(edit, state)
      assert {:resumed, "lube", 10} in report
      {edit, state, report} = Edit.untest(edit, state)
      assert {:resume_undone, "lube", 10} in report
      assert %{"acc" => 10, "last" => 20} = state.env["lube"]

      # Held to 50 and tested: resumed by the original's 20 ms since its untest at 30, not
      # by the 30 since the timer last ran at 20, the candidate's frozen 10 among them.
      {_, state} = Runtime.scan(original, state, 10)
      {_edit, state, report} = Edit.test(edit, state)
      assert {:resumed, "lube", 20} in report
      assert %{"acc" => 10, "last" => 40} = state.env["lube"]

      {_, state} =
        Runtime.scan(candidate, Runtime.put_inputs(candidate, state, %{"hold" => 0}), 5)

      assert state.env["lube"]["acc"] == 10 + 10 + 5
    end

    # Decision 339's rule never moves `last` by more than the time since it, so a timer
    # a warm restart under test rebased to the restart's `now` (decision 273) is resumed by
    # the candidate's hold since the restart alone, never past the untest's `now`.
    test "a retained lube timer warm restarted under test resumes from the restart, not " <>
           "from the test (decision 339)" do
      head = "var_input run bool\nvar_output oiled bool\nvar retain lube rto\n\n"
      original = c!(head <> "xic run rto lube 1000\nxic lube.dn ote oiled", "conveyor")
      candidate = c!(head <> "xic lube.dn ote oiled", "conveyor")
      {_, state} = run(original, [{0, %{"run" => 1}}, {10, %{}}])
      assert %{"acc" => 10, "en" => 1, "last" => 10} = state.env["lube"]

      # Tested at 10; the candidate scans to 30, is restarted warm there, `last` 30, and
      # scans to 50; the untest resumes by the 20 ms since the restart.
      {edit, state, _} = Edit.test(accept!(original, candidate, state), state)
      {_, state} = Runtime.scan(candidate, state, 20)
      state = Runtime.restart(candidate, state, :warm)
      assert %{"acc" => 10, "en" => 1, "last" => 30} = state.env["lube"]
      {_, state} = Runtime.scan(candidate, state, 20)
      {_edit, state, report} = Edit.untest(edit, state)
      assert {:resumed, "lube", 20} in report
      assert %{"acc" => 10, "last" => 50} = state.env["lube"]
      {_, state} = Runtime.scan(original, state, 5)
      assert state.env["lube"]["acc"] == 15
    end
  end

  describe "an ons across a switch (decision 21; fixes F2, F3, F7)" do
    @d "var_input go bool\nvar_input a bool\nvar_input b bool\nvar_input q bool\nvar s9 bool\n" <>
         "var_output pulse bool\nvar_output y bool\n"

    # Runs `src1` through `before`, tests `src2` over its state, then drives `src2` through
    # `after_`: the last outputs, the test's report, and its state.
    defp switched(src1, src2, before, after_) do
      v1 = c!(@d <> src1)
      v2 = c!(@d <> src2)
      {_, state} = run(v1, before)
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {_edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      {out, _} = drive(v2, tested, after_)
      {out, report, tested}
    end

    test "one the edit adds on a tag that already exists does not fire on the next scan " <>
           "(decision 21), and the next real edge fires" do
      src1 = "xio go ote s9\nxic a ote pulse"
      src2 = "xic go ons s9 ote pulse"
      before = [{0, %{"go" => 1}}, {10, %{}}]

      assert {%{"pulse" => 0}, [{:ons_blocked, "s9", 0}], %Instance{ons_blocked: ["s9"]}} =
               switched(src1, src2, before, [{10, %{}}])

      assert {%{"pulse" => 1}, _, _} =
               switched(src1, src2, before, [{10, %{}}, {10, %{"go" => 0}}, {10, %{"go" => 1}}])
    end

    test "one on a storage bit the edit adds is blocked too, and reported at the bit's " <>
           "initial value" do
      src2 = "var s8 bool 1\nxic go ons s8 ote pulse"

      assert {%{"pulse" => 0}, report, %Instance{ons_blocked: ["s8"]}} =
               switched("xic go ote y", src2, [{0, %{"go" => 1}}], [{10, %{}}])

      assert report == [{:added, "s8", 1}, {:held, "y", 1}, {:ons_blocked, "s8", 1}]
    end

    test "nor one whose condition the edit changed (decision 21), which fires on the next " <>
           "real edge" do
      src1 = "xic a ons s9 ote pulse\nxic b ote y"
      src2 = "xic b ons s9 ote pulse\nxic b ote y"
      before = [{0, %{"b" => 1}}, {50, %{}}]

      assert {%{"pulse" => 0}, [{:ons_blocked, "s9", 0}], _} =
               switched(src1, src2, before, [{10, %{}}])

      assert {%{"pulse" => 1}, _, _} =
               switched(src1, src2, before, [{10, %{}}, {10, %{"b" => 0}}, {10, %{"b" => 1}}])
    end

    test "one the edit leaves alone keeps a real edge on the switch scan, though its rung " <>
           "moved" do
      for src2 <- ["xic go ons s9 ote pulse\nxic b ote y", "xic b ote y\nxic go ons s9 ote pulse"] do
        assert {%{"pulse" => 1}, [], %Instance{ons_blocked: []}} =
                 switched(
                   "xic go ons s9 ote pulse\nxic a ote y",
                   src2,
                   [{0, %{}}, {10, %{}}],
                   [{10, %{"go" => 1}}]
                 )
      end
    end

    test "one whose rung the edit changes in its ton's preset alone keeps a real edge on the " <>
           "switch scan (decision 87)" do
      src1 = "var t1 ton\nxic go ons s9 ton t1 500\nxic t1.en ote pulse"
      src2 = String.replace(src1, "t1 500", "t1 600")

      assert {%{"pulse" => 1}, [{:preset, "t1", {500, 600}}], %Instance{ons_blocked: []}} =
               switched(src1, src2, [{0, %{}}, {10, %{}}], [{10, %{"go" => 1}}])
    end

    test "no switch writes a storage bit, so a rung that reads one sees no phantom write" do
      assert {%{"y" => 0, "pulse" => 0}, [{:ons_blocked, "s9", 0}], %Instance{env: env}} =
               switched(
                 "xic a ons s9 ote pulse",
                 "xic s9 ote y\nxic b ons s9 ote pulse",
                 [{0, %{}}, {10, %{}}],
                 [{10, %{"b" => 1}}]
               )

      assert env["s9"] == 0
    end

    test "untest blocks one the candidate changed, the candidate having last scanned" do
      v1 = c!(@d <> "xic a ons s9 ote pulse")
      v2 = c!(@d <> "xic b ons s9 ote pulse")
      {_, state} = run(v1, [{0, %{}}, {10, %{}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = drive(v2, state, [{10, %{}}])
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:ons_blocked, "s9", 0}]
      assert {%{"pulse" => 0}, state} = drive(v1, state, [{10, %{"a" => 1}}])
      assert {%{"pulse" => 1}, _} = drive(v1, state, [{10, %{"a" => 0}}, {10, %{"a" => 1}}])
    end

    test "a test then an untest with no scan between blocks nothing at the untest, so the " <>
           "original loses no real edge (fix F3)" do
      v1 = c!(@d <> "xic a ons s9 ote pulse")
      v2 = c!(@d <> "xic b ons s9 ote pulse")
      {_, state} = run(v1, [{0, %{}}, {10, %{}}])
      {edit, tested, [{:ons_blocked, "s9", 0}]} = Edit.test(accept!(v1, v2, state), state)
      {edit, state, report} = Edit.untest(edit, tested)
      assert report == [] and state.ons_blocked == []
      assert {%{"pulse" => 1}, _} = drive(v1, state, [{10, %{"a" => 1}}])

      # Nor a test after an untest with no scan between, where the candidate last scanned:
      # its storage bit is as it left it.
      {edit, state, _} = Edit.test(edit, state)
      {_, state} = drive(v2, state, [{10, %{}}])
      {edit, state, [{:ons_blocked, "s9", 0}]} = Edit.untest(edit, state)
      {_edit, state, report} = Edit.test(edit, state)
      assert report == [] and state.ons_blocked == []
      assert {%{"pulse" => 1}, _} = drive(v2, state, [{10, %{"b" => 1}}])
    end

    test "a block no scan has used survives a second edit, wherever the program started " <>
           "still has that ons (fix F2)" do
      decl =
        "var_input go bool\nvar_output q bool\nvar s1 bool\nvar s2 bool\nvar s3 bool\n" <>
          "var_output p1 bool\nvar_output p2 bool\nvar_output p3 bool\nxic go ote q\n"

      o = c!(decl)
      c1 = c!(decl <> "xic go ons s1 ote p1\nxic go ons s3 ote p3")
      {_, state} = run(o, [{0, %{"go" => 1}}, {10, %{}}])
      {edit, state, _} = Edit.test(accept!(o, c1, state), state)
      {^c1, state, _} = Edit.assemble(edit, state)
      assert state.ons_blocked == ["s1", "s3"]

      # The second edit adds an ons on s2 and changes s3's: each bit is listed once.
      c2 = c!(decl <> "xic go ons s1 ote p1\nxic go ons s2 ote p2\nxic q ons s3 ote p3")
      {edit, tested, report} = Edit.test(accept!(c1, c2, state), state)
      assert for({:ons_blocked, bit, 0} <- report, do: bit) == ["s1", "s2", "s3"]
      assert tested.ons_blocked == ["s1", "s2", "s3"]
      assert {%{"p1" => 0, "p2" => 0, "p3" => 0}, _} = Runtime.scan(c2, tested, 10)

      # Given back with no scan, the untest leaves the list the test found.
      assert {_, %Instance{ons_blocked: ["s1", "s3"]}, _} = Edit.untest(edit, tested)

      # A pending bit the program started has no ons on is dropped.
      c3 = c!(decl <> "xic go ons s1 ote p1")
      {_edit, tested, report} = Edit.test(accept!(c1, c3, state), state)
      assert for({:ons_blocked, bit, _} <- report, do: bit) == ["s1"]
      assert tested.ons_blocked == ["s1"]
    end

    test "one whose storage bit the program that last scanned also writes another way is " <>
           "blocked (fix F7)" do
      v1 = c!(@d <> "xic a ons s9 ote pulse")
      v2 = c!(@d <> "xic a ons s9 ote pulse\nxic q otu s9")
      assert Enum.any?(v2.warnings, &(&1.message =~ "the one-shot then fires on the wrong scans"))
      {_, state} = run(v1, [{0, %{"a" => 1, "q" => 1}}, {10, %{}}])
      # The original writes s9 through its ons alone, so the test blocks nothing.
      {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
      {%{"pulse" => 0}, state} = drive(v2, state, [{10, %{}}])
      assert state.env["s9"] == 0
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:ons_blocked, "s9", 0}]
      # a has been 1 throughout: no real edge, so no pulse.
      assert {%{"pulse" => 0}, _} = drive(v1, state, [{10, %{}}])
    end
  end

  # The review after Milestone 6 (a4-warnings-walk-2): fix F7's "written alone?" reads the
  # word a storage bit is in from the bit's path, which inside an element of an array of
  # blocks, `gs[1].e[1]`, it cut at its first `[`, `gs`, comparing each element's one-shot
  # with the writes of every element. Each chain below holds the one leaf block at another
  # depth, a scalar's, an array of blocks', one inside a block, an array of blocks inside an
  # element of one and three levels down, each element's one-shot blocked exactly as the
  # scalar's is.
  describe "a one-shot inside an element of an array of blocks, at any depth (fix F7)" do
    @chains [
      {"s1", "var s1 leaf\n", "cal s1 go k q\n"},
      {"gs[1]", "var gs leaf[2]\n", "cal gs[1] go k q\n"},
      {"o.gs[1]", "var o mid\n", "cal o go k q\n"},
      {"hs[1].gs[1]", "var hs mid[2]\n", "cal hs[1] go k q\n"},
      {"ts[0].hs[1].gs[1]", "var ts top[2]\n", "cal ts[0] go k q\n"}
    ]

    @head "var_input go bool\nvar_input k dint\nvar_output q bool\n"

    # The leaf, `xic go ons e[1] ote q` and `rest`, under `mid`, which holds two of it, and
    # `top`, which holds two of `mid`; and the program of one chain over them.
    defp chain_program(chain, rest) when is_binary(rest),
      do: chain_program(chain, {"var e bool[2]\nvar w word\nxic go ons e[1] ote q\n", rest})

    defp chain_program({_path, declared, called}, {leaf_text, rest}) do
      {:ok, leaf} =
        Logex.compile("function_block leaf\n" <> @head <> leaf_text <> rest, name: "leaf")

      {:ok, mid} =
        Logex.compile("function_block mid\n" <> @head <> "var gs leaf[2]\ncal gs[1] go k q\n",
          name: "mid",
          types: [leaf]
        )

      {:ok, top} =
        Logex.compile("function_block top\n" <> @head <> "var hs mid[2]\ncal hs[1] go k q\n",
          name: "top",
          types: [mid]
        )

      {:ok, program} =
        Logex.compile(@head <> declared <> called, name: "m", types: [leaf, mid, top])

      program
    end

    # Each chain's block list after the test, and the candidate's outputs at the scans after.
    defp chained(chain, {old, new}, {before, after_}) do
      v1 = chain_program(chain, old)
      v2 = chain_program(chain, new)
      {_, state} = run(v1, before)
      {_edit, tested, report} = Edit.test(accept!(v1, v2, state), state)
      assert for({:ons_blocked, bit, _} <- report, do: bit) == tested.ons_blocked
      outputs = for step <- after_, do: elem(drive(v2, tested, [step]), 0)["q"]
      {tested.ons_blocked, outputs}
    end

    test "a stray otu removed: every element's one-shot is blocked as the scalar's is, and " <>
           "fires on no held input" do
      held = [{0, %{"go" => 1, "k" => 1}}, {10, %{}}]

      for {path, _, _} = chain <- @chains do
        assert chained(chain, {"xic go otu e[k]\n", ""}, {held, [{10, %{}}]}) ==
                 {[path <> ".e[1]"], [0]},
               path
      end
    end

    test "a one-shot on a bit of an element whose element a stray move wrote whole: every " <>
           "element's blocked as the scalar's is" do
      held = [{0, %{"go" => 1, "k" => 1}}, {10, %{}}]
      shot = "var e word[2]\nvar w word\nxic go ons e[1].3 ote q\n"

      for {path, _, _} = chain <- @chains do
        assert chained(chain, {{shot, "xic go move 0 e[1]\n"}, {shot, ""}}, {held, [{10, %{}}]}) ==
                 {[path <> ".e[1].3"], [0]},
               path
      end
    end

    test "another bit of the block's word edited: no element's one-shot is blocked, and a real " <>
           "press on the first scan fires" do
      for {path, _, _} = chain <- @chains do
        assert chained(
                 chain,
                 {"xic go ote w.3\n", "xic go ote w.4\n"},
                 {[{0, %{"go" => 0, "k" => 1}}, {10, %{}}], [{10, %{"go" => 1}}]}
               ) == {[], [1]},
               path
      end
    end
  end

  # M3-4: a pulse coil's storage bit is under every rule an `ons` bit has (decision 80): on
  # decision 21's block list by name, its rung compared without presets (decision 87), and
  # blocked inside a block until a scan runs its body (decision 32). Its pulse bit is an
  # ordinary bool, held where an edit stops driving it (decision 20).
  describe "a pulse coil across a switch (decisions 21, 80 and 87)" do
    @p "var_input go bool\nvar_input a bool\nvar_input b bool\nvar s9 bool\n" <>
         "var_output pulse bool\nvar_output y bool\n"

    # Runs `src1` through `before`, tests `src2` over its state, then drives `src2` through
    # `after_`: the outputs of each scan after the switch, the test's report and its state.
    defp coil_switched(src1, src2, before, after_) do
      v1 = c!(@p <> src1)
      v2 = c!(@p <> src2)
      {_, state} = run(v1, before)
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {_edit, tested, report} = Edit.test(edit, state)
      assert report == forecast

      {outs, _} =
        Enum.map_reduce(after_, tested, fn step, state -> drive(v2, state, [step]) end)

      {outs, report, tested}
    end

    test "an osr the edit adds while its rung is true gives no pulse at the switch, and the " <>
           "next real edge pulses" do
      assert {[%{"pulse" => 0, "y" => 1}, %{"pulse" => 0}, %{"pulse" => 1}],
              [{:ons_blocked, "s9", 0}], %Instance{ons_blocked: ["s9"]}} =
               coil_switched(
                 "xio go ote s9\nxic a ote pulse",
                 "xic go osr s9 pulse ote y",
                 [{0, %{"go" => 1}}, {10, %{}}],
                 [{10, %{}}, {10, %{"go" => 0}}, {10, %{"go" => 1}}]
               )
    end

    test "an osf the edit adds where its storage bit holds 1 and its rung is false gives no " <>
           "pulse at the switch, and the next real fall pulses" do
      assert {[%{"pulse" => 0, "y" => 0}, %{"pulse" => 0}, %{"pulse" => 1}],
              [{:ons_blocked, "s9", 1}], _} =
               coil_switched(
                 "xic a ote s9\nxic b ote pulse",
                 "xic go osf s9 pulse ote y",
                 [{0, %{"a" => 1}}, {10, %{}}],
                 [{10, %{}}, {10, %{"go" => 1}}, {10, %{"go" => 0}}]
               )
    end

    test "one whose rung the edit changes is blocked, its condition, its kind or its pulse " <>
           "bit, the whole rung compared as an `ons`'s is, each where an unblocked one pulses" do
      for {src2, a, after_} <- [
            {"xic b osr s9 pulse", 0, [{10, %{"b" => 1}}]},
            {"xic a osf s9 pulse", 1, [{10, %{"a" => 0}}]},
            {"xic a osr s9 y", 0, [{10, %{"a" => 1}}]}
          ] do
        before = [{0, %{}}, {10, %{"a" => a}}]
        assert {[out], report, _} = coil_switched("xic a osr s9 pulse", src2, before, after_)
        assert {:ons_blocked, "s9", a} in report, src2
        assert out["pulse"] == 0 and Map.get(out, "y", 0) == 0, src2
      end
    end

    test "one the edit leaves alone keeps a real edge on the switch scan, though its rung " <>
           "moved, and so does one whose rung changes in a timer's preset alone (decision 87)" do
      for {src1, src2} <- [
            {"xic go osr s9 pulse\nxic a ote y", "xic a ote y\nxic go osr s9 pulse"},
            {"var t1 ton\nxic go osr s9 pulse ton t1 500",
             "var t1 ton\nxic go osr s9 pulse ton t1 600"}
          ] do
        assert {[%{"pulse" => 1}], report, %Instance{ons_blocked: []}} =
                 coil_switched(src1, src2, [{0, %{}}, {10, %{}}], [{10, %{"go" => 1}}])

        refute Enum.any?(report, &match?({:ons_blocked, _, _}, &1))
      end

      assert {[%{"pulse" => 1}], [], _} =
               coil_switched(
                 "xic go osf s9 pulse\nxic a ote y",
                 "xic a ote y\nxic go osf s9 pulse",
                 [{0, %{"go" => 1}}, {10, %{}}],
                 [{10, %{"go" => 0}}]
               )
    end

    test "no switch writes a storage bit or a pulse bit, so a rung that reads either sees " <>
           "no write that no logic made" do
      assert {[%{"y" => 0, "pulse" => 0}], [{:ons_blocked, "s9", 0}], %Instance{env: env}} =
               coil_switched(
                 "xic a osr s9 pulse",
                 "xic s9 ote y\nxic b osr s9 pulse",
                 [{0, %{}}, {10, %{}}],
                 [{10, %{"b" => 1}}]
               )

      assert env["s9"] == 0 and env["pulse"] == 0
    end

    test "one removed at its pulse leaves the pulse bit held at 1, reported as an output an " <>
           "edit stops driving (decision 20)" do
      assert {[%{"y" => 0}, %{"y" => 1}], report, %Instance{env: %{"pulse" => 1}}} =
               coil_switched(
                 "xic go osr s9 pulse",
                 "xic go ote y",
                 [{0, %{}}, {10, %{"go" => 1}}],
                 [{10, %{"go" => 0}}, {10, %{"go" => 1}}]
               )

      assert {:held, "pulse", 1} in report
    end

    test "one the test removes and the untest restores is blocked at the untest, the " <>
           "candidate having last scanned, so its stale storage bit gives no pulse" do
      v1 = c!(@p <> "xic go osr s9 pulse")
      v2 = c!(@p <> "xic go ote y")
      {_, state} = run(v1, [{0, %{}}, {10, %{"go" => 1}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      # The rung falls and rises again while the coil is gone: the storage bit still says 1.
      {_, state} = drive(v2, state, [{10, %{"go" => 0}}, {10, %{"go" => 1}}])
      assert state.env["s9"] == 1
      {_edit, state, report} = Edit.untest(edit, state)
      assert {:ons_blocked, "s9", 1} in report
      # The rung is true and the bit says 1: an unblocked coil would give none either, so
      # drop the rung and raise it again for a real edge.
      assert {%{"pulse" => 0}, state} = drive(v1, state, [{10, %{"go" => 0}}])
      assert {%{"pulse" => 1}, _} = drive(v1, state, [{10, %{"go" => 1}}])

      # An osf so: the candidate leaves its bit at 0, though the rung rose meanwhile, and the
      # restored coil's first run, on a falling rung, is blocked.
      v1 = c!(@p <> "xic go osf s9 pulse")
      v2 = c!(@p <> "xic go ote y\nxic b ote s9")
      {_, state} = run(v1, [{0, %{}}, {10, %{}}])
      {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
      {_, state} = drive(v2, state, [{10, %{"go" => 1, "b" => 1}}])
      {_edit, state, report} = Edit.untest(edit, state)
      assert {:ons_blocked, "s9", 1} in report
      assert {%{"pulse" => 0}, state} = drive(v1, state, [{10, %{"go" => 0}}])
      assert {%{"pulse" => 1}, _} = drive(v1, state, [{10, %{"go" => 1}}, {10, %{"go" => 0}}])
    end

    # As an `ons`'s (fix F7): the candidate's other write leaves the storage bit at a value
    # that is not the power its coil last received, so the untest blocks the restored coil.
    test "one whose storage bit the program that last scanned also writes another way is " <>
           "blocked (fix F7)" do
      for {coil, other, a, bit} <- [
            {"xic a osr s9 pulse", "xic b otu s9", 1, 0},
            {"xic a osf s9 pulse", "xic b otl s9", 0, 1}
          ] do
        v1 = c!(@p <> coil)
        v2 = c!(@p <> coil <> "\n" <> other)
        assert Enum.any?(v2.warnings, &(&1.message =~ "the one-shot then fires on the wrong"))
        {_, state} = run(v1, [{0, %{"a" => a, "b" => 1}}, {10, %{}}])
        # The original writes s9 through its coil alone, so the test blocks nothing.
        {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
        {%{"pulse" => 0}, state} = drive(v2, state, [{10, %{}}])
        assert state.env["s9"] == bit, coil
        {_edit, state, report} = Edit.untest(edit, state)
        assert report == [{:ons_blocked, "s9", bit}], coil
        # a has held its value throughout: no real edge, so no pulse.
        assert {%{"pulse" => 0}, _} = drive(v1, state, [{10, %{}}]), coil
      end
    end

    test "one inside a block is blocked by its path until a scan runs its body, the block " <>
           "frozen meanwhile (decision 32)" do
      {:ok, edge} =
        Logex.compile(
          "function_block edge\nvar_input in bool\nvar_output up bool\nvar s bool\n" <>
            "xic in ote s\nxic s ote up",
          name: "edge"
        )

      {:ok, coiled} =
        Logex.compile(
          "function_block edge\nvar_input in bool\nvar_output up bool\nvar s bool\n" <>
            "xic in osr s up",
          name: "edge"
        )

      d = "var_input on bool\nvar_input go bool\nvar_output up bool\nvar e edge\n"
      {:ok, v1} = Logex.compile(d <> "xic on cal e go up", name: "m", types: [edge])
      {:ok, v2} = Logex.compile(d <> "xic on cal e go up", name: "m", types: [coiled])

      # The original leaves `e.s` at 0 with `go` low, then the block freezes.
      {_, state} = run(v1, [{0, %{"on" => 1}}, {10, %{"on" => 0}}])
      {_edit, tested, report} = Edit.test(accept!(v1, v2, state), state)
      assert {:ons_blocked, "e.s", 0} in report
      {%{"up" => 0}, frozen} = drive(v2, tested, [{10, %{"go" => 1}}])
      assert frozen.ons_blocked == ["e.s"]
      {%{"up" => 0}, ran} = drive(v2, frozen, [{10, %{"on" => 1}}])
      assert ran.ons_blocked == [] and ran.env["e"]["s"] == 1
      assert {%{"up" => 1}, _} = drive(v2, ran, [{10, %{"go" => 0}}, {10, %{"go" => 1}}])
    end
  end

  # M3-1: a counter across a switch: its `pv` by decisions 23 and 27, its forecast
  # (decision 88), and its edge memory on decision 21's block list by path (decision 87).
  describe "a counter across a switch (decisions 87 and 88)" do
    @c "var_input eye bool\nvar_input rst bool\nvar_input out bool\nvar_input g bool\n" <>
         "var_output y bool\n"

    defp counter_switched(src1, src2, before, after_) do
      v1 = c!(@c <> src1)
      v2 = c!(@c <> src2)
      {_, state} = run(v1, before)
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      {_, later} = drive(v2, tested, after_)
      {report, tested, later, edit}
    end

    @boxes "var boxes ctu\nxic rst ote boxes.r\nxic eye ctu boxes 3\nxic boxes.q ote y"
    @counted [{0, %{}}, {10, %{"eye" => 1}}, {10, %{"eye" => 0}}, {10, %{"eye" => 1}}]

    test "a preset moved keeps the count, moves `pv`, and forecasts `q` at the next run, " <>
           "whatever its rung" do
      down = String.replace(@boxes, "ctu boxes 3", "ctu boxes 2")

      assert {[{:dn_rises, "boxes", {2, 2}}, {:preset, "boxes", {3, 2}}], tested, later, _} =
               counter_switched(@boxes, down, @counted, [{10, %{"eye" => 0}}])

      assert %{"cv" => 2, "pv" => 2, "q" => 0} = tested.env["boxes"]
      assert %{"cv" => 2, "q" => 1} = later.env["boxes"]

      up = String.replace(@boxes, "ctu boxes 3", "ctu boxes 5")
      three = @counted ++ [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}]

      assert {[{:dn_drops, "boxes", {3, 5}}, {:preset, "boxes", {3, 5}}], _, later, _} =
               counter_switched(@boxes, up, three, [{10, %{}}])

      assert %{"cv" => 3, "q" => 0} = later.env["boxes"]

      # A `pv` moved to the count itself leaves `q` on: no forecast.
      four = three ++ [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}]
      to_four = String.replace(@boxes, "ctu boxes 3", "ctu boxes 4")

      assert {[{:preset, "boxes", {3, 4}}], _, later, _} =
               counter_switched(@boxes, to_four, four, [{10, %{}}])

      assert %{"cv" => 4, "q" => 1} = later.env["boxes"]
    end

    test "the forecast is the next run's unless that run counts, resets or loads" do
      to_four = String.replace(@boxes, "ctu boxes 3", "ctu boxes 4")
      three = @counted ++ [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}, {10, %{"eye" => 0}}]

      # `q` would drop at 3 against 4, but the next run counts the box to 4.
      assert {[{:dn_drops, "boxes", {3, 4}}, {:preset, "boxes", {3, 4}}], _, later, _} =
               counter_switched(@boxes, to_four, three, [{10, %{"eye" => 1}}])

      assert %{"cv" => 4, "q" => 1} = later.env["boxes"]

      # `q` would rise at 2 against 2, but the reset, on its rung above, clears the count.
      down = String.replace(@boxes, "ctu boxes 3", "ctu boxes 2")

      assert {[{:dn_rises, "boxes", {2, 2}}, {:preset, "boxes", {3, 2}}], _, later, _} =
               counter_switched(@boxes, down, @counted, [{10, %{"eye" => 0, "rst" => 1}}])

      assert %{"cv" => 0, "q" => 0} = later.env["boxes"]
    end

    test "a ctud's preset moved forecasts its `qu`, the done output its `ctu` side sets" do
      stock = "var stock ctud\nxic rst ote stock.ld\nxic eye ctu stock 5\nxic out ctd stock 5"
      to = fn pv -> String.replace(stock, "stock 5", "stock #{pv}") end
      loaded = [{0, %{"rst" => 1}}, {10, %{"rst" => 0}}]

      assert {[{:dn_drops, "stock", {5, 7}}, {:preset, "stock", {5, 7}}], tested, later, _} =
               counter_switched(stock, to.(7), loaded, [{10, %{}}])

      assert %{"cv" => 5, "pv" => 7, "qu" => 1} = tested.env["stock"]
      assert %{"cv" => 5, "qu" => 0, "qd" => 0} = later.env["stock"]

      assert {[{:dn_rises, "stock", {0, 0}}, {:preset, "stock", {5, 0}}], _, later, _} =
               counter_switched(stock, to.(0), [{0, %{}}], [{10, %{}}])

      assert %{"cv" => 0, "qu" => 1, "qd" => 1} = later.env["stock"]
    end

    test "a `pv` logic moved is kept and reported, and a ctd's preset moves no forecast" do
      moved = "var_input more bool\n" <> @boxes <> "\nxic more move 9 boxes.pv"
      to = String.replace(moved, "ctu boxes 3", "ctu boxes 4")

      assert {[{:preset_kept, "boxes", {9, 4}}], _, _, _} =
               counter_switched(moved, to, [{0, %{"more" => 1}}, {10, %{"more" => 0}}], [])

      hopper = "var hopper ctd\nxic g ote hopper.ld\nxic eye ctd hopper 3"
      refilled = [{0, %{"g" => 1}}, {10, %{"g" => 0}}]

      assert {[{:preset, "hopper", {3, 1}}], _, _, _} =
               counter_switched(
                 hopper,
                 String.replace(hopper, "hopper 3", "hopper 1"),
                 refilled,
                 []
               )
    end

    test "a counter whose kind changes is refused at accept: a restart changes a type" do
      v1 = c!(@c <> "var boxes ctu\nxic eye ctu boxes 3")
      v2 = c!(@c <> "var boxes ctud\nxic eye ctu boxes 3")

      assert {:error,
              [
                %Diagnostic{
                  stage: :edit,
                  line: 6,
                  message:
                    "`boxes` is a ctu in the running program and a ctud in the candidate: a " <>
                      "tag's type changes only with a restart"
                }
              ]} = Edit.accept(v1, v2, Runtime.instance(v1))
    end

    test "one the edit adds while its rung is true counts nothing at the switch, and the " <>
           "next real edge counts" do
      assert {[{:added, "boxes", _}, {:ons_blocked, "boxes.cu", 0}], tested, later, _} =
               counter_switched("xic eye ote y", @boxes, [{0, %{"eye" => 1}}, {10, %{}}], [
                 {10, %{}}
               ])

      assert tested.ons_blocked == ["boxes.cu"]
      assert %{"cv" => 0, "cu" => 1} = later.env["boxes"]
      assert later.ons_blocked == []

      {_, _, later, _} =
        counter_switched(
          "xic eye ote y",
          @boxes,
          [{0, %{"eye" => 1}}],
          [{10, %{}}, {10, %{"eye" => 0}}, {10, %{"eye" => 1}}]
        )

      assert later.env["boxes"]["cv"] == 1
    end

    test "one whose rung the edit changes is blocked; one it leaves alone, or changes in its " <>
           "preset alone, keeps a real edge at the switch, though a reset writes its instance" do
      before = [{0, %{}}, {10, %{"eye" => 0, "g" => 1}}]
      switch = [{10, %{"eye" => 1}}]
      gated = String.replace(@boxes, "xic eye ctu", "xic eye xic g ctu")

      assert {[{:ons_blocked, "boxes.cu", 0}], _, later, _} =
               counter_switched(@boxes, gated, before, switch)

      assert later.env["boxes"]["cv"] == 0

      for same <- [@boxes <> "\nxic g ote y", String.replace(@boxes, "boxes 3", "boxes 7")] do
        assert {report, %Instance{ons_blocked: []}, later, _} =
                 counter_switched(@boxes, same, before, switch)

        refute Enum.any?(report, &match?({:ons_blocked, _, _}, &1))
        assert later.env["boxes"]["cv"] == 1
      end
    end

    test "a ctud's two sides are blocked alone: an edit of its infeed loses no outfeed edge" do
      stock = "var stock ctud\nxic rst ote stock.ld\nxic eye ctu stock 5\nxic out ctd stock 5"
      gated = String.replace(stock, "xic eye ctu", "xic eye xic g ctu")
      before = [{0, %{"rst" => 1}}, {10, %{"rst" => 0}}]

      # Loaded to 5, then both edges in one scan: the infeed's is blocked, the outfeed's
      # counts.
      assert {[{:ons_blocked, "stock.cu", 0}], _, later, _} =
               counter_switched(stock, gated, before, [{10, %{"eye" => 1, "g" => 1, "out" => 1}}])

      assert later.env["stock"]["cv"] == 4
    end

    test "one inside a block is blocked by its path until its body runs (decision 32)" do
      {:ok, cell} =
        Logex.compile(
          "function_block cell\nvar_input eye bool\nvar_output full bool\nvar c ctu\n" <>
            "xic eye ctu c 2\nxic c.q ote full",
          name: "cell"
        )

      {:ok, gated} =
        Logex.compile(
          "function_block cell\nvar_input eye bool\nvar_input g bool\nvar_output full bool\n" <>
            "var c ctu\nxic eye xic g ctu c 2\nxic c.q ote full",
          name: "cell"
        )

      d = "var_input on bool\nvar_input eye bool\nvar_output full bool\nvar s1 cell\n"
      {:ok, v1} = Logex.compile(d <> "xic on cal s1 eye full", name: "m", types: [cell])

      {:ok, v2} =
        Logex.compile(d <> "xic on cal s1 eye on full", name: "m", types: [gated])

      {_, state} = run(v1, [{0, %{"on" => 1}}, {10, %{"on" => 0}}])
      {_edit, tested, report} = Edit.test(accept!(v1, v2, state), state)
      assert {:ons_blocked, "s1.c.cu", 0} in report
      {_, frozen} = drive(v2, tested, [{10, %{"eye" => 1}}])
      assert frozen.ons_blocked == ["s1.c.cu"]
      {_, ran} = drive(v2, frozen, [{10, %{"on" => 1}}])
      assert ran.ons_blocked == []
      assert ran.env["s1"]["c"]["cv"] == 0
      {_, later} = drive(v2, ran, [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}])
      assert later.env["s1"]["c"]["cv"] == 1
    end

    test "one removed keeps its count, frozen, and restored takes its preset outright " <>
           "(decision 23)" do
      gone = "var boxes ctu\nxic boxes.q ote y"
      back = String.replace(@boxes, "ctu boxes 3", "ctu boxes 6")
      v1 = c!(@c <> @boxes)
      v2 = c!(@c <> gone)
      v3 = c!(@c <> back)
      {_, state} = run(v1, @counted)

      {program, state, _} =
        Edit.assemble(Edit.test(accept!(v1, v2, state), state) |> elem(0), state)

      {_, state} = drive(program, state, [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}])
      assert state.env["boxes"]["cv"] == 2
      {_edit, state, report} = Edit.test(accept!(program, v3, state), state)
      assert {:preset, "boxes", {3, 6}} in report
      assert %{"cv" => 2, "pv" => 6} = state.env["boxes"]
    end
  end

  # M3-2: the timers beside `ton` across a switch: each a timer by decision 23, its forecast
  # and its resume by its own type (decisions 93 on).
  describe "the other timers across a switch (decision 23, decisions 93 on)" do
    @t "var_input go bool\nvar_output y bool\n"
    @fan "var r tof\nxic go tof r 30\nxic r.dn ote y"

    defp timer_switched(src1, src2, before, after_) do
      v1 = c!(@t <> src1)
      v2 = c!(@t <> src2)
      {_, state} = run(v1, before)
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      {_, later} = drive(v2, tested, after_)
      {report, tested, later, edit}
    end

    @falling [{0, %{"go" => 1}}, {10, %{"go" => 0}}, {10, %{}}, {10, %{}}]

    test "a tof's `.pre` moved during its delay forecasts `.dn` dropping at its next run, " <>
           "unless that run finds its rung true (decision 93)" do
      shorter = String.replace(@fan, "tof r 30", "tof r 15")

      assert {[{:dn_drops, "r", {20, 15}}, {:preset, "r", {30, 15}}], tested, later, _} =
               timer_switched(@fan, shorter, @falling, [{10, %{}}])

      assert %{"acc" => 20, "dn" => 1, "tt" => 1, "pre" => 15} = tested.env["r"]
      assert %{"acc" => 15, "dn" => 0, "tt" => 0} = later.env["r"]

      assert {_, _, later, _} = timer_switched(@fan, shorter, @falling, [{10, %{"go" => 1}}])
      assert %{"acc" => 0, "dn" => 1} = later.env["r"]

      # At the new preset itself, as at a preset of 20 the delay ends at 20.
      exact = String.replace(@fan, "tof r 30", "tof r 20")

      assert {[{:dn_drops, "r", {20, 20}}, {:preset, "r", {30, 20}}], _, later, _} =
               timer_switched(@fan, exact, @falling, [{10, %{}}])

      assert %{"dn" => 0} = later.env["r"]

      # Still short of the new preset: no forecast.
      longer = String.replace(@fan, "tof r 30", "tof r 40")

      assert {[{:preset, "r", {30, 40}}], _, later, _} =
               timer_switched(@fan, longer, @falling, [{10, %{}}, {10, %{}}])

      assert %{"acc" => 40, "dn" => 0} = later.env["r"]
    end

    test "a tof's `.pre` moved while its rung is true forecasts nothing, and its delay " <>
           "runs to the new preset" do
      shorter = String.replace(@fan, "tof r 30", "tof r 5")

      assert {[{:preset, "r", {30, 5}}], _, later, _} =
               timer_switched(@fan, shorter, [{0, %{"go" => 1}}], [{10, %{}}])

      assert %{"dn" => 1, "acc" => 0} = later.env["r"]

      assert {_, _, later, _} =
               timer_switched(@fan, shorter, [{0, %{"go" => 1}}], [{10, %{"go" => 0}}])

      assert %{"dn" => 1, "tt" => 1, "acc" => 0} = later.env["r"]
    end

    test "a tof's `.pre` moved to 0 while its rung is true forecasts `.dn` dropping at its " <>
           "next run with its rung false, the falling edge's own scan (decision 93)" do
      zero = String.replace(@fan, "tof r 30", "tof r 0")
      on = [{0, %{"go" => 1}}]

      assert {[{:dn_drops, "r", {0, 0}}, {:preset, "r", {30, 0}}], tested, later, _} =
               timer_switched(@fan, zero, on, [{10, %{"go" => 0}}])

      assert %{"dn" => 1, "en" => 1, "tt" => 0, "pre" => 0} = tested.env["r"]
      assert %{"dn" => 0, "tt" => 0, "acc" => 0} = later.env["r"]

      # The original, run on from the same state, holds `.dn` through its 30 ms delay.
      v1 = c!(@t <> @fan)
      {_, state} = run(v1, on)
      {_, original} = drive(v1, state, [{10, %{"go" => 0}}])
      assert %{"dn" => 1, "tt" => 1} = original.env["r"]

      # Runs with its rung true first keep `.dn` set, and the next false one drops it.
      assert {_, _, later, _} =
               timer_switched(@fan, zero, on, [{10, %{}}, {10, %{}}, {10, %{"go" => 0}}])

      assert %{"dn" => 0, "tt" => 0} = later.env["r"]
      assert {_, _, later, _} = timer_switched(@fan, zero, on, [{10, %{}}, {10, %{}}])
      assert %{"dn" => 1, "en" => 1} = later.env["r"]
    end

    test "a tof's `.pre` moved at rest forecasts nothing, and starts no delay" do
      rested = @falling ++ [{10, %{}}, {10, %{}}]

      # At rest, `.acc` at 30, past a new preset of 10: no forecast, and `.dn` stays 0.
      assert {[{:preset, "r", {30, 10}}], _, later, _} =
               timer_switched(@fan, String.replace(@fan, "tof r 30", "tof r 10"), rested, [
                 {10, %{}}
               ])

      assert %{"dn" => 0} = later.env["r"]
      longer = String.replace(@fan, "tof r 30", "tof r 90")

      assert {[{:preset, "r", {30, 90}}], _, later, _} =
               timer_switched(@fan, longer, rested, [{10, %{}}])

      assert %{"dn" => 0, "tt" => 0, "acc" => 30} = later.env["r"]
    end

    test "a ton made a tof is refused at accept: a restart changes a type" do
      v1 = c!(@t <> "var r ton\nxic go ton r 30")
      v2 = c!(@t <> "var r tof\nxic go tof r 30")

      assert {:error, [%Diagnostic{stage: :edit, line: 3, message: message}]} =
               Edit.accept(v1, v2, Runtime.instance(v1))

      assert message ==
               "`r` is a ton in the running program and a tof in the candidate: a tag's " <>
                 "type changes only with a restart"
    end

    test "a tof the edit adds starts at rest and blocks nothing; one whose rung it drops " <>
           "starts its delay, `.dn` held through it" do
      assert {[{:added, "r", _}], tested, later, _} =
               timer_switched("xic go ote y", @fan, [{0, %{"go" => 1}}], [{10, %{}}])

      assert tested.ons_blocked == []
      assert %{"dn" => 1, "en" => 1} = later.env["r"]

      gated = String.replace(@fan, "xic go tof", "xic go xio go tof")

      assert {[], _, later, _} =
               timer_switched(@fan, gated, [{0, %{"go" => 1}}], [{10, %{}}, {10, %{}}])

      assert %{"dn" => 1, "tt" => 1, "acc" => 10} = later.env["r"]
    end

    @horn "var h tp\nxic go tp h 30\nxic h.tt ote y"
    @pulsing [{0, %{}}, {10, %{"go" => 1}}, {10, %{}}, {10, %{}}]

    test "a tp's `.pre` moved during its pulse forecasts its end at its next run, `.dn` " <>
           "rising unless that run finds its rung false (decision 94)" do
      shorter = String.replace(@horn, "tp h 30", "tp h 15")

      assert {[{:dn_rises, "h", {20, 15}}, {:preset, "h", {30, 15}}], tested, later, _} =
               timer_switched(@horn, shorter, @pulsing, [{10, %{}}])

      assert %{"acc" => 20, "tt" => 1, "dn" => 0} = tested.env["h"]
      assert %{"acc" => 15, "tt" => 0, "dn" => 1} = later.env["h"]

      assert {_, _, later, _} = timer_switched(@horn, shorter, @pulsing, [{10, %{"go" => 0}}])
      assert %{"acc" => 0, "tt" => 0, "dn" => 0} = later.env["h"]

      exact = String.replace(@horn, "tp h 30", "tp h 20")

      assert {[{:dn_rises, "h", {20, 20}}, {:preset, "h", {30, 20}}], _, _, _} =
               timer_switched(@horn, exact, @pulsing, [])

      # Short of the new preset, or once the pulse has ended, no forecast and no new pulse.
      longer = String.replace(@horn, "tp h 30", "tp h 40")

      assert {[{:preset, "h", {30, 40}}], _, _, _} =
               timer_switched(@horn, longer, @pulsing, [])

      ended = @pulsing ++ [{10, %{}}, {10, %{}}]

      assert {[{:preset, "h", {30, 10}}], _, later, _} =
               timer_switched(@horn, String.replace(@horn, "tp h 30", "tp h 10"), ended, [
                 {10, %{}}
               ])

      assert %{"tt" => 0, "dn" => 1, "acc" => 30} = later.env["h"]
    end

    test "a tp the edit adds while its rung is true starts no pulse at the switch, its edge " <>
           "memory blocked by its path, and the next real edge does (decision 94)" do
      assert {[{:added, "h", _}, {:ons_blocked, "h.en", 0}], tested, later, _} =
               timer_switched("xic go ote y", @horn, [{0, %{}}, {10, %{"go" => 1}}], [{10, %{}}])

      assert tested.ons_blocked == ["h.en"]
      assert %{"tt" => 0, "en" => 1} = later.env["h"]
      assert later.ons_blocked == []

      {_, _, later, _} =
        timer_switched("xic go ote y", @horn, [{0, %{}}, {10, %{"go" => 1}}], [
          {10, %{}},
          {10, %{"go" => 0}},
          {10, %{"go" => 1}}
        ])

      assert later.env["h"]["tt"] == 1
    end

    test "a tp whose rung the edit changes is blocked; one whose preset alone changes keeps " <>
           "a real edge at the switch" do
      before = [{0, %{}}, {10, %{"go" => 0}}]
      gated = String.replace(@horn, "xic go tp", "xic go xio y tp")

      assert {[{:ons_blocked, "h.en", 0}], _, later, _} =
               timer_switched(@horn, gated, before, [{10, %{"go" => 1}}])

      assert later.env["h"]["tt"] == 0

      assert {[{:preset, "h", {30, 50}}], %Instance{ons_blocked: []}, later, _} =
               timer_switched(@horn, String.replace(@horn, "tp h 30", "tp h 50"), before, [
                 {10, %{"go" => 1}}
               ])

      assert later.env["h"]["tt"] == 1
    end

    test "a tof made a tp is refused at accept" do
      v1 = c!(@t <> "var h tof\nxic go tof h 30")
      v2 = c!(@t <> "var h tp\nxic go tp h 30")

      assert {:error, [%Diagnostic{stage: :edit, line: 3, message: message}]} =
               Edit.accept(v1, v2, Runtime.instance(v1))

      assert message =~ "`h` is a tof in the running program and a tp in the candidate"
    end

    test "a tp the switch gives back resumes from the switch where its pulse ran (`.tt`), " <>
           "and not where only its rung was true, its edge blocked against the program that " <>
           "ran without it" do
      v1 = c!(@t <> @horn)
      v2 = c!(@t <> "var h tp\nxic h.tt ote y")

      for {before, resumed} <- [
            {[{0, %{}}, {10, %{"go" => 1}}], [{:ons_blocked, "h.en", 1}, {:resumed, "h", 500}]},
            {[{0, %{}}, {10, %{"go" => 1}}, {10, %{}}, {10, %{}}, {10, %{}}],
             [{:ons_blocked, "h.en", 1}]}
          ] do
        {_, state} = run(v1, before)
        {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
        {_, state} = drive(v2, state, List.duplicate({10, %{}}, 50))
        {_edit, _state, report} = Edit.untest(edit, state)
        assert report == resumed
      end
    end

    @lube "var_input g bool\nvar l rto\nxic g ote l.r\nxic go rto l 30\nxic l.dn ote y"

    test "an rto's `.pre` moved forecasts `.dn` at its next run with its rung true: a drop " <>
           "where it is set, a rise where `.acc` is past it, its rung false or not " <>
           "(decision 95)" do
      done = [{0, %{"go" => 1}}, {10, %{}}, {10, %{}}, {10, %{}}, {10, %{"go" => 0}}]
      longer = String.replace(@lube, "rto l 30", "rto l 50")

      assert {[{:dn_drops, "l", {30, 50}}, {:preset, "l", {30, 50}}], _, later, _} =
               timer_switched(@lube, longer, done, [{10, %{}}])

      # A false rung keeps `.dn`; the next true one drops it.
      assert %{"dn" => 1, "acc" => 30} = later.env["l"]
      {_, later} = drive(c!(@t <> longer), later, [{10, %{"go" => 1}}])
      assert %{"dn" => 0, "acc" => 30} = later.env["l"]

      # Paused at 20 with its rung false, a preset moved to 20 or below rises at the next
      # true run, though `.en` is 0.
      paused = [{0, %{"go" => 1}}, {10, %{}}, {10, %{}}, {10, %{"go" => 0}}]

      for {to, acc} <- [{"20", 20}, {"15", 20}] do
        shorter = String.replace(@lube, "rto l 30", "rto l " <> to)
        pre = String.to_integer(to)

        assert {[{:dn_rises, "l", {^acc, ^pre}}, {:preset, "l", {30, ^pre}}], tested, later, _} =
                 timer_switched(@lube, shorter, paused, [{10, %{}}, {10, %{"go" => 1}}])

        assert tested.env["l"]["en"] == 0
        assert %{"dn" => 1, "acc" => ^pre} = later.env["l"]
      end

      # Short of a new preset with `.dn` 0, or done and still done: no forecast.
      assert {[{:preset, "l", {30, 40}}], _, _, _} =
               timer_switched(@lube, String.replace(@lube, "rto l 30", "rto l 40"), paused, [])

      assert {[{:preset, "l", {30, 25}}], _, _, _} =
               timer_switched(@lube, String.replace(@lube, "rto l 30", "rto l 25"), done, [])

      # Done, `.acc` moved by logic to the new preset itself while the rung is false: `.dn`
      # stays, so no drop.
      moved = "var_input k bool\n" <> @lube <> "\nxic k move 20 l.acc"
      to_20 = String.replace(moved, "rto l 30", "rto l 20")
      paused_done = done ++ [{10, %{"k" => 1}}, {10, %{"k" => 0}}]

      assert {[{:preset, "l", {30, 20}}], tested, later, _} =
               timer_switched(moved, to_20, paused_done, [{10, %{"go" => 1}}])

      assert %{"dn" => 1, "acc" => 20} = tested.env["l"]
      assert %{"dn" => 1, "acc" => 20} = later.env["l"]
    end

    test "an rto keeps its time and its reset `r` across a switch, 0 in one the edit adds, " <>
           "and blocks nothing (decision 95)" do
      held = [{0, %{"go" => 1}}, {10, %{}}, {10, %{"g" => 1}}, {10, %{"g" => 0}}]

      assert {[], tested, later, _} =
               timer_switched(@lube, @lube <> "\nxic go ote y", held, [{10, %{}}])

      assert %{"acc" => 10, "r" => 0, "en" => 1} = tested.env["l"]
      assert later.env["l"]["acc"] == 20

      # Its reset held at the switch stays held under a candidate that writes `r` no more,
      # which the switch reports (decision 96).
      unreset = String.replace(@lube, "xic g ote l.r\n", "")
      resetting = [{0, %{"go" => 1}}, {10, %{"g" => 1}}]

      assert {[{:unwritten, "l.r", 1}], tested, later, _} =
               timer_switched(@lube, unreset, resetting, [{10, %{}}])

      assert tested.env["l"]["r"] == 1
      assert %{"acc" => 0, "r" => 1} = later.env["l"]

      assert {[{:added, "l", added}, {:input, "g", 0}], %Instance{ons_blocked: []}, _, _} =
               timer_switched("xic go ote y", @lube, [{0, %{"go" => 1}}], [])

      assert added["r"] == 0
    end

    test "a ton made an rto is refused at accept" do
      v1 = c!(@t <> "var l ton\nxic go ton l 30")
      v2 = c!(@t <> "var l rto\nxic go rto l 30")

      assert {:error, [%Diagnostic{stage: :edit, line: 3, message: message}]} =
               Edit.accept(v1, v2, Runtime.instance(v1))

      assert message ==
               "`l` is a ton in the running program and an rto in the candidate: a tag's " <>
                 "type changes only with a restart"
    end

    test "an rto the switch gives back resumes from the switch where its rung was true " <>
           "(`.en`), and not where it was paused" do
      v1 = c!(@t <> @lube)
      v2 = c!(@t <> "var_input g bool\nvar l rto\nxic g ote l.r\nxic l.dn ote y")

      for {before, resumed} <- [
            {[{0, %{"go" => 1}}], [{:resumed, "l", 500}]},
            {[{0, %{"go" => 1}}, {10, %{"go" => 0}}], []}
          ] do
        {_, state} = run(v1, before)
        {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
        {_, state} = drive(v2, state, List.duplicate({10, %{}}, 50))
        {_edit, _state, report} = Edit.untest(edit, state)
        assert report == resumed
      end
    end

    test "a tof the switch gives back resumes from the switch where its delay ran (`.tt`), " <>
           "and not where only its rung was true" do
      gone = "var r tof\nxic r.dn ote y"
      v1 = c!(@t <> @fan)
      v2 = c!(@t <> gone)

      for {before, resumed} <- [
            {[{0, %{"go" => 1}}, {10, %{"go" => 0}}], [{:resumed, "r", 500}]},
            {[{0, %{"go" => 1}}], []}
          ] do
        {_, state} = run(v1, before)
        {edit, state, []} = Edit.test(accept!(v1, v2, state), state)
        {_, state} = drive(v2, state, List.duplicate({10, %{}}, 50))
        {_edit, state, report} = Edit.untest(edit, state)
        assert report == resumed
        assert state.env["r"]["last"] < state.now or resumed != []
      end
    end
  end

  # Decision 96: a member input logic writes, which an edit leaves no rung writing, keeps
  # its value, as an output an edit stops driving does (decision 20), and the switch reports
  # it, so whoever made the edit sees a reset left on.
  describe "a member input an edit stops writing keeps its value, and is reported (decision 96)" do
    @boxes_r "var_input clr bool\nvar_input eye bool\nvar boxes ctu\n"
    @lube_r "var_input greased bool\nvar_input motor bool\nvar lube rto\n"

    defp unwritten(report), do: for({:unwritten, _, _} = entry <- report, do: entry)

    test "a counter's `r` held at the switch stays on, and the counter counts nothing" do
      v1 = c!(@boxes_r <> "xic clr ote boxes.r\nxic eye ctu boxes 3")
      v2 = c!(@boxes_r <> "xic eye ctu boxes 3")
      {_, state} = run(v1, [{0, %{"clr" => 1}}])
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      assert forecast == [{:unwritten, "boxes.r", 1}]
      {edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      assert tested.env["boxes"]["r"] == 1

      # The button let go and three boxes: none counted while `r` stays on.
      steps = [{10, %{"clr" => 0, "eye" => 1}}, {10, %{"eye" => 0}}, {10, %{"eye" => 1}}]
      {_, later} = drive(v2, tested, steps ++ [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}])
      assert %{"r" => 1, "cv" => 0} = later.env["boxes"]

      # The original writes it again, so its untest reports none; a restart puts it to 0.
      {_edit, _, back} = Edit.untest(edit, later)
      assert unwritten(back) == []
      restarted = Runtime.restart(v2, later, :warm)
      {_, counted} = drive(v2, restarted, [{10, %{"eye" => 0}}, {10, %{"eye" => 1}}])
      assert %{"r" => 0, "cv" => 1} = counted.env["boxes"]
    end

    test "an rto's `r` held at the switch stays on, and the timer stays at 0" do
      v1 = c!(@lube_r <> "xic greased ote lube.r\nxic motor rto lube 50")
      v2 = c!(@lube_r <> "xic motor rto lube 50")
      {_, state} = run(v1, [{0, %{"greased" => 1, "motor" => 1}}, {10, %{}}])
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      assert forecast == [{:unwritten, "lube.r", 1}]
      {_edit, tested, ^forecast} = Edit.test(edit, state)
      {_, later} = drive(v2, tested, [{10, %{"greased" => 0}} | List.duplicate({10, %{}}, 9)])
      assert %{"r" => 1, "acc" => 0, "dn" => 0, "en" => 1} = later.env["lube"]
    end

    test "each is reported whatever its value, a counter's `ld` and `pv` and a timer's `.pre` " <>
           "too, by path inside a block" do
      src =
        "var_input a bool\nvar_input eye bool\nvar hop ctd\nvar t1 ton\n" <>
          "xic a ote hop.ld\nxic a move 7 hop.pv\nxic eye ctd hop 4\n" <>
          "xic a move 9 t1.pre\nxic eye ton t1 40"

      v2 =
        c!(
          "var_input a bool\nvar_input eye bool\nvar hop ctd\nvar t1 ton\n" <>
            "xic eye ctd hop 4\nxic eye ton t1 40"
        )

      v1 = c!(src)
      {_, state} = run(v1, [{0, %{}}])

      assert unwritten(Edit.test(accept!(v1, v2, state), state) |> elem(2)) ==
               [{:unwritten, "hop.ld", 0}, {:unwritten, "hop.pv", 4}, {:unwritten, "t1.pre", 40}]

      {_, state} = run(v1, [{0, %{"a" => 1}}])

      assert unwritten(Edit.test(accept!(v1, v2, state), state) |> elem(2)) ==
               [{:unwritten, "hop.ld", 1}, {:unwritten, "hop.pv", 7}, {:unwritten, "t1.pre", 9}]

      body = fn rung ->
        {:ok, block} =
          Logex.compile(
            "function_block hold\nvar_input clr bool\nvar_input go bool\nvar_output q bool\n" <>
              "var c ctu\n" <> rung <> "xic go ctu c 3\nxic c.q ote q",
            name: "hold"
          )

        {:ok, program} =
          Logex.compile("var_input x bool\nvar_output y bool\nvar h hold\ncal h x x y",
            name: "m",
            types: [block]
          )

        program
      end

      {w1, w2} = {body.("xic clr ote c.r\n"), body.("")}
      {_, state} = run(w1, [{0, %{"x" => 1}}])

      assert unwritten(Edit.test(accept!(w1, w2, state), state) |> elem(2)) == [
               {:unwritten, "h.c.r", 1}
             ]
    end

    test "one the candidate writes another way, one it no longer declares, and a timer's " <>
           "`.acc` are not reported" do
      v1 = c!(@boxes_r <> "xic clr ote boxes.r\nxic eye ctu boxes 3")
      {_, state} = run(v1, [{0, %{"clr" => 1}}])

      for other <- [
            @boxes_r <> "xic clr otl boxes.r\nxio clr otu boxes.r\nxic eye ctu boxes 3",
            "var_input clr bool\nvar_input eye bool\nvar_output lamp bool\nxic eye ote lamp"
          ] do
        v2 = c!(other)
        assert {_, _, report} = Edit.test(accept!(v1, v2, state), state)
        assert unwritten(report) == []
      end

      t1 = c!("var_input a bool\nvar t1 ton\nxic a move 5 t1.acc\nxic a ton t1 40")
      t2 = c!("var_input a bool\nvar t1 ton\nxic a ton t1 40")
      {_, state} = run(t1, [{0, %{"a" => 1}}])
      assert {_, _, []} = Edit.test(accept!(t1, t2, state), state)
    end
  end

  describe "a jump across a switch (decisions 82 and 106)" do
    @dj "var_input skip bool\nvar_input go bool\nvar_input b bool\nvar_output pulse bool\n" <>
          "var_output y bool\nvar s9 bool\nvar boxes ctu\nvar t1 ton\nvar landed bool\n"

    # Runs `src1` through `before`, tests `src2` over its state: the test's report, its
    # state, and the candidate.
    defp jump_switched(src1, src2, before) do
      v1 = c!(@dj <> src1)
      v2 = c!(@dj <> src2)
      {_, state} = run(v1, before)
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {_edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      {report, tested, v2}
    end

    test "a one-shot whose rung the edit changes on a skipped rung stays blocked over every " <>
           "scan that skips it, and its first run passes no power, though its condition rose " <>
           "meanwhile" do
      src1 = "xic skip jmp done\nxic go ons s9 ote pulse\nlbl done ote landed"
      src2 = "xic skip jmp done\nxic go xio b ons s9 ote pulse\nlbl done ote landed"

      {report, tested, v2} = jump_switched(src1, src2, [{0, %{"skip" => 1}}, {10, %{}}])
      assert report == [{:ons_blocked, "s9", 0}]

      {_, skipped} = drive(v2, tested, [{10, %{"go" => 1}}, {10, %{}}])
      assert skipped.ons_blocked == ["s9"]

      assert {%{"pulse" => 0}, %Instance{ons_blocked: []}} =
               drive(v2, skipped, [{10, %{"skip" => 0}}])

      # The same switch, its rung unchanged: no block, and the edge that rose while it was
      # skipped is seen at its first run, as in a block whose `cal` was false.
      {[], tested, v2} = jump_switched(src1, src1, [{0, %{"skip" => 1}}, {10, %{}}])
      assert {%{"pulse" => 1}, _} = drive(v2, tested, [{10, %{"go" => 1}}, {10, %{"skip" => 0}}])
    end

    test "a counter whose rung the edit changes on a skipped rung stays blocked until it runs" do
      src1 = "xic skip jmp done\nxic go ctu boxes 5\nlbl done ote landed"
      src2 = "xic skip jmp done\nxic go xio b ctu boxes 5\nlbl done ote landed"
      {report, tested, v2} = jump_switched(src1, src2, [{0, %{"skip" => 1}}, {10, %{}}])
      assert report == [{:ons_blocked, "boxes.cu", 0}]
      {_, skipped} = drive(v2, tested, [{10, %{"go" => 1}}])
      assert skipped.ons_blocked == ["boxes.cu"]
      {_, ran} = drive(v2, skipped, [{10, %{"skip" => 0}}])
      assert {ran.ons_blocked, ran.env["boxes"]["cv"]} == {[], 0}
    end

    test "a jmp the edit adds freezes its section from the switch, a timer in it catching up " <>
           "when it next runs, and blocks no one-shot whose rung it leaves alone" do
      src1 = "xic go ons s9 ote pulse\nxic go ton t1 1000"
      src2 = "xic skip jmp done\nxic go ons s9 ote pulse\nxic go ton t1 1000\nlbl done ote landed"
      {report, tested, v2} = jump_switched(src1, src2, [{0, %{"go" => 1}}, {100, %{}}])
      assert report == []
      {_, frozen} = drive(v2, tested, [{100, %{"skip" => 1, "go" => 0}}, {100, %{}}])
      assert Map.take(frozen.env, ~w(t1 s9)) == Map.take(tested.env, ~w(t1 s9))
      {_, ran} = drive(v2, frozen, [{100, %{"skip" => 0, "go" => 1}}])
      assert {ran.env["t1"]["acc"], ran.env["pulse"]} == {400, 0}
    end

    test "a label the edit puts on a one-shot's rung, or a jmp it adds to it, blocks the " <>
           "one-shot: a rung is compared whole (decision 106)" do
      src1 = "xic go ons s9 ote pulse\nxic go jmp done\nlbl done ote landed"

      for src2 <- [
            "lbl here xic go ons s9 ote pulse\nxic go jmp done\nlbl done ote landed",
            "xic go ons s9 ote pulse jmp done\nxic go jmp done\nlbl done ote landed"
          ] do
        assert {[{:ons_blocked, "s9", 0}], _, _} = jump_switched(src1, src2, [{0, %{}}])
      end
    end

    # Confirmed by the maintainer after M3-5's review (decision 106): an edit that only
    # labels a pulse coil's rung, or adds a `jmp` to it, blocks the coil once, one rule with
    # decision 101's rung compared whole, at the cost of one possible press.
    test "a label or jmp the edit puts on a pulse coil's rung blocks it once: a press that " <>
           "rises on the first scan after the switch sets no pulse, and the next sets one" do
      src1 = "xic go osr s9 pulse\nxic go jmp done\nlbl done ote landed"

      for src2 <- [
            "lbl here xic go osr s9 pulse\nxic go jmp done\nlbl done ote landed",
            "xic go osr s9 pulse jmp done\nxic go jmp done\nlbl done ote landed"
          ] do
        {report, tested, v2} = jump_switched(src1, src2, [{0, %{}}])
        assert report == [{:ons_blocked, "s9", 0}]

        presses = [{10, %{"go" => 1}}, {10, %{"go" => 0}}, {10, %{"go" => 1}}]
        assert pulses(v2, tested, presses) == [0, 0, 1], src2
      end

      # Its rung unchanged, the coil is not blocked, and the first press pulses.
      {[], tested, v1} = jump_switched(src1, src1, [{0, %{}}])
      assert pulses(v1, tested, [{10, %{"go" => 1}}]) == [1]
    end

    defp pulses(program, state, steps) do
      {pulses, _state} =
        Enum.map_reduce(steps, state, fn step, state ->
          {outputs, state} = drive(program, state, [step])
          {outputs["pulse"], state}
        end)

      pulses
    end

    test "a rung the edit adds above a jump, or a label moved down, leaves every jump going " <>
           "to its label by name, and blocks no one-shot whose rung is unchanged" do
      src1 = "xic skip jmp done\nxic b ote y\nlbl done xic go ons s9 ote pulse"

      src2 =
        "xio b ote y\nxic skip jmp done\nxic b ote y\nxic b ote y\n" <>
          "lbl done xic go ons s9 ote pulse"

      {report, tested, v2} = jump_switched(src1, src2, [{0, %{}}, {10, %{}}])
      assert for({:ons_blocked, _, _} = entry <- report, do: entry) == []

      assert {%{"pulse" => 1, "y" => 0}, _} =
               drive(v2, tested, [{10, %{"skip" => 1, "go" => 1, "b" => 1}}])
    end
  end

  describe "the report" do
    test "is sorted, past the 32 keys where a map stops being" do
      many = Enum.map_join(1..40, fn i -> "var x#{i} dint #{i}\n" end)
      m1 = c!("var a bool\nxic a ote a", "many")

      m2 =
        c!(
          many <>
            "var a bool\nxic a ote a\n" <> Enum.map_join(1..40, "\n", &"xic a move x#{&1} x#{&1}"),
          "many"
        )

      state = Runtime.instance(m1)
      {_edit, _state, report} = Edit.test(accept!(m1, m2, state), state)
      assert length(report) == 40
      assert report == Enum.sort(report)
    end

    test "its writes, applied to the state before the step, give the state after it" do
      v1 = c!(@motor)

      v2 =
        @motor
        |> String.replace("var_output lamp bool", "var_input jog bool\nvar k dint 3")
        |> String.replace("xic motor ote lamp\n", "")
        |> c!()

      {_, state} = run(v1, [{0, %{"start" => 1}}])
      {edit, tested, report} = Edit.test(accept!(v1, v2, state), state)
      assert report == [{:added, "k", 3}, {:held, "lamp", 1}, {:input, "jog", 0}]
      assert tested == %{state | env: rebuilt(state.env, report), switched: true}
      {_, assembled, report} = Edit.assemble(edit, tested)
      assert report == [{:held, "lamp", 1}, {:pruned, "lamp", 1}]
      assert assembled == %{tested | env: rebuilt(tested.env, report)}
    end
  end

  defp rebuilt(env, report),
    do:
      Enum.reduce(report, env, fn
        {kind, name, value}, env when kind in [:added, :input] -> Map.put(env, name, value)
        {:preset, name, {_from, to}}, env -> put_in(env, [name, "pre"], to)
        {:resumed, name, gap}, env -> update_in(env, [name, "last"], &(&1 + gap))
        {:resume_undone, name, gap}, env -> update_in(env, [name, "last"], &(&1 - gap))
        {:pruned, name, _value}, env -> Map.delete(env, name)
        _fact, env -> env
      end)

  # F16: accept builds its plans once, linear in the two programs, and a switch and a prune
  # are linear too. Counted in reductions rather than time, as logex_test.exs counts a
  # compile, and the least of three counts.
  # An array of instances a block declares is state inside each instance of the block, so a
  # version that adds one, or a state a restart dropped it from, meets the array tag's
  # rules: it starts whole. Until this was fixed a switch raised a KeyError.
  describe "an array of instances inside a user block, added or missing (decision 154)" do
    # A lane run under each chain of instances: the path of the one run, every lane its
    # program holds, and the program's declaration and `cal`.
    @lane_chains [
      {["s1"], ["s1"], "var s1 lane\n", "cal s1 go\n"},
      {["gs[1]"], ["gs[0]", "gs[1]"], "var gs lane[2]\n", "cal gs[1] go\n"},
      {["o", "gs[1]"], ["o.gs[0]", "o.gs[1]"], "var o bay\n", "cal o go\n"},
      {["hs[1]", "gs[1]"], ["hs[0].gs[0]", "hs[0].gs[1]", "hs[1].gs[0]", "hs[1].gs[1]"],
       "var hs bay[2]\n", "cal hs[1] go\n"}
    ]

    @arrays "var ta ton[2]\nvar ca ctu[2]\nvar ra rto[2,2]\nvar ws pair[2]\n" <>
              "xic go ton ta[0] 100\nxic go ton ta[1] 200\nxic go ctu ca[1] 3\n" <>
              "xic go rto ra[1,0] 100\nxic go cal ws[1] go\n"

    defp fb!(name, body, types) do
      {:ok, type} =
        Logex.compile("function_block #{name}\nvar_input go bool\n" <> body,
          name: name,
          types: types
        )

      type
    end

    defp program!(source, types) do
      {:ok, program} = Logex.compile(source, name: "m", types: types)
      program
    end

    # `pair` holds a block instance of its own, so that one started inside an array finds
    # its type in the program's one table.
    defp lane_program({_path, _lanes, declared, called}, body) do
      one = fb!("one", "var t ton\nxic go ton t 50\n", [])
      pair = fb!("pair", "var u one\ncal u go\n", [one])
      lane = fb!("lane", "var x bool\n" <> body <> "xic go ote x\n", [pair])
      bay = fb!("bay", "var gs lane[2]\ncal gs[1] go\n", [lane])

      {:ok, program} =
        Logex.compile("var_input go bool\n" <> declared <> called,
          name: "m",
          types: [lane, bay]
        )

      program
    end

    defp held_at(value, []), do: value

    defp held_at(env, [key | rest]),
      do: held_at(element(Regex.run(~r/^(\w+)\[(\d)\]$/, key), env, key), rest)

    defp element(nil, env, key), do: env[key]
    defp element([_, array, i], env, _key), do: elem(env[array], String.to_integer(i))

    # The four arrays as a report gives a host an added one, new.
    defp new_arrays do
      ton = %{"acc" => 0, "dn" => 0, "en" => 0, "last" => 0, "pre" => 0, "tt" => 0}
      ctu = %{"cu" => 0, "cv" => 0, "ov" => 0, "pv" => 0, "q" => 0, "r" => 0}
      rto = Map.put(ton, "r", 0)
      pair = %{"go" => 0, "u" => %{"go" => 0, "t" => %{ton | "pre" => 50}}}

      %{
        "ca" => [ctu, %{ctu | "pv" => 3}],
        "ra" => [[rto, rto], [%{rto | "pre" => 100}, rto]],
        "ta" => [%{ton | "pre" => 100}, %{ton | "pre" => 200}],
        "ws" => [pair, pair]
      }
    end

    # The report's entries for the arrays of every lane of a chain.
    defp added_arrays(lanes),
      do:
        Enum.sort(
          for lane <- lanes, {name, list} <- new_arrays(), do: {:added, lane <> "." <> name, list}
        )

    defp array_paths(lanes),
      do: for(lane <- lanes, name <- ["ca", "ra", "ta", "ws"], do: lane <> "." <> name)

    test "starts whole at each depth, reported once by its path, and runs" do
      for {path, lanes, _, _} = chain <- @lane_chains do
        v1 = lane_program(chain, "")
        v2 = lane_program(chain, @arrays)
        dotted = Enum.join(path, ".")
        {_, state} = run(v1, [{0, %{"go" => 1}}, {10, %{}}])
        assert {:ok, edit, forecast} = Edit.accept(v1, v2, state)
        {edit, state, report} = Edit.test(edit, state)
        assert report == forecast

        added = added_arrays(lanes)
        assert Enum.filter(report, &match?({:added, _, _}, &1)) == added

        # Only the counter's edge memory is blocked beside them.
        assert report -- added == [{:ons_blocked, dotted <> ".ca[1].cu", 0}]

        lane = held_at(state.env, path)
        new = held_at(Runtime.instance(v2).env, path)
        assert Map.take(lane, Map.keys(new_arrays())) == Map.take(new, Map.keys(new_arrays()))

        # The candidate runs them, and an untest and a test again start none afresh.
        {_, state} = drive(v2, state, [{10, %{}}, {100, %{}}])
        assert elem(held_at(state.env, path)["ta"], 0)["dn"] == 1
        timed = held_at(state.env, path)
        {edit, state, back} = Edit.untest(edit, state)
        {_, state} = drive(v1, state, [{10, %{}}])
        {edit, state, again} = Edit.test(edit, state)
        refute Enum.any?(back ++ again, &match?({:added, _, _}, &1))

        assert elem(held_at(state.env, path)["ws"], 1)["u"]["t"]["acc"] ==
                 elem(timed["ws"], 1)["u"]["t"]["acc"]

        assert elem(held_at(state.env, path)["ta"], 0)["acc"] == 100

        {^v2, kept, []} = Edit.assemble(edit, state)
        {_, _} = drive(v2, kept, [{10, %{}}])

        {edit, state, _} = Edit.untest(edit, state)
        {^v1, pruned, report} = Edit.cancel(edit, state)

        assert Enum.map(report, &elem(&1, 1)) == array_paths(lanes)

        assert held_at(pruned.env, path) == %{"go" => 1, "x" => 1}
        {_, _} = drive(v1, pruned, [{10, %{}}])
      end
    end

    # Decision 715: what a switch starts is given to a host as its input takes it, an
    # array of an elementary type a list, a list of its rows for more dimensions, at any
    # depth of an instance's map, where the state holds it as tuples.
    test "an added instance's map, and an array or an instance a block gains, give their " <>
           "arrays as lists" do
      arrays = "var lim int[2] 3 4\nvar grid int[2,2] 1 2 3 4\n"
      plain = fb!("lane", "", [])
      lane = fb!("lane", arrays, [])
      bare = fb!("box", "var inner lane\ncal inner go\n", [plain])

      grown =
        fb!("box", "var inner lane\nvar more lane\ncal inner go\ncal more go\n", [lane])

      started = %{"go" => 0, "grid" => [[1, 2], [3, 4]], "lim" => [3, 4]}

      v1 = program!("var_input go bool\nvar one box\ncal one go\n", [bare])

      v2 =
        program!(
          "var_input go bool\nvar one box\nvar two box\nvar ws int[2] 5 6\ncal one go\ncal two go\n",
          [grown]
        )

      {:ok, _edit, forecast} = Edit.accept(v1, v2, Runtime.instance(v1))

      assert Enum.filter(forecast, &match?({:added, _, _}, &1)) == [
               {:added, "one.inner.grid", [[1, 2], [3, 4]]},
               {:added, "one.inner.lim", [3, 4]},
               {:added, "one.more", started},
               {:added, "two", %{"go" => 0, "inner" => started, "more" => started}},
               {:added, "ws", [5, 6]}
             ]
    end

    test "one the state holds keeps its elements, each moved by its own rules" do
      chain = hd(@lane_chains)
      v1 = lane_program(chain, @arrays)
      v2 = lane_program(chain, String.replace(@arrays, "ta[1] 200", "ta[1] 300"))
      {_, state} = run(v1, [{0, %{"go" => 1}}, {60, %{}}])
      {:ok, edit, _} = Edit.accept(v1, v2, state)
      {_edit, after_, report} = Edit.test(edit, state)
      assert report == [{:preset, "s1.ta[1]", {200, 300}}]
      assert elem(after_.env["s1"]["ta"], 0) == elem(state.env["s1"]["ta"], 0)
    end

    test "one a restart dropped starts again when an untest gives it back" do
      for {path, lanes, _, _} = chain <- @lane_chains do
        v1 = lane_program(chain, @arrays)
        v2 = lane_program(chain, "")
        {_, state} = run(v1, [{0, %{"go" => 1}}, {60, %{}}])
        {edit, state, _} = Edit.test(accept!(v1, v2, state), state)
        state = Runtime.restart(v2, state, :cold)
        refute Map.has_key?(held_at(state.env, path), "ta")
        {edit, state, report} = Edit.untest(edit, state)

        assert Enum.filter(report, &match?({:added, _, _}, &1)) == added_arrays(lanes)

        {_, state} = drive(v1, state, [{10, %{"go" => 1}}])
        {_edit, _state, _} = Edit.test(edit, state)
      end
    end

    # A state a plain swap handed on holds what the program swapped out left under the
    # name: another kind of value, or an array of the same shape, timed.
    test "at the first test it starts over what a plain swap left under its name" do
      chain = hd(@lane_chains)
      v1 = lane_program(chain, "")
      v2 = lane_program(chain, @arrays)

      for body <- ["var ta int\nmove 5 ta\n", "var ta int[1]\nmove 5 ta[0]\n", @arrays] do
        v0 = lane_program(chain, body)
        {_, left} = run(v0, [{0, %{"go" => 1}}, {60, %{}}])
        {_, state} = drive(v1, left, [{10, %{}}])
        assert state.env["s1"]["ta"] == left.env["s1"]["ta"]
        {:ok, edit, _} = Edit.accept(v1, v2, state)
        {_edit, state, report} = Edit.test(edit, state)

        assert [{:added, "s1.ta", new_arrays()["ta"]}] ==
                 Enum.filter(report, &String.starts_with?(elem(&1, 1), "s1.ta"))

        assert state.env["s1"]["ta"] == Runtime.instance(v2).env["s1"]["ta"]
      end
    end

    # Decision 53's reason, as an instance's type: a plan holds an array's element type with
    # no table of its own, so an edit copied flat grows with the program, not with the
    # program's table once for each array planned.
    test "an edit holds no copy of the program's block types for an array it plans" do
      size = fn n ->
        leaf = fb!("leaf", "var t ton\nxic go ton t 50\n", [])

        types =
          for i <- 1..n, do: fb!("b#{i}", "var xs leaf[2]\ncal xs[0] go\n", [leaf])

        source =
          "var_input go bool\n" <>
            Enum.map_join(1..n, &"var p#{&1} b#{&1}\n") <>
            Enum.map_join(1..n, &"cal p#{&1} go\n")

        {:ok, program} = Logex.compile(source, name: "m", types: types)
        {:ok, edit, _} = Edit.accept(program, program, Runtime.instance(program))
        :erts_debug.flat_size(edit)
      end

      ratio = size.(32) / size.(8)
      assert ratio < 6, "4x the arrays took #{Float.round(ratio, 2)}x the words of an edit"
    end

    test "a member of an element of one, no longer written, is reported by its path " <>
           "(decision 96)" do
      chain = hd(@lane_chains)
      held = "var ta ton[2]\nxic go ton ta[1] 100\n"
      v1 = lane_program(chain, held <> "xic go move 700 ta[1].pre\n")
      v2 = lane_program(chain, held)
      {_, state} = run(v1, [{0, %{"go" => 1}}])
      assert {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      assert {:unwritten, "s1.ta[1].pre", 700} in forecast
      {_edit, _state, report} = Edit.test(edit, state)
      assert report == forecast

      # The array itself removed with the write: nothing left to report it of.
      assert {:ok, _edit, []} = Edit.accept(v1, lane_program(chain, ""), state)
    end
  end

  describe "growth (F16)" do
    defp edited(n) do
      o =
        Enum.map_join(1..n, "\n", fn i ->
          "var_input i#{i} bool\nvar_output o#{i} bool\nvar_output k#{i} dint 1\nvar t#{i} ton\n" <>
            "var s#{i} bool\nvar u#{i} bool"
        end) <>
          "\n" <>
          Enum.map_join(1..n, "\n", fn i ->
            "xic i#{i} ote o#{i}\nxic i#{i} move 5 k#{i}\nxic i#{i} ons s#{i} move 7 k#{i}\n" <>
              "xic i#{i} ons u#{i} move 8 k#{i}\nxic i#{i} ton t#{i} 50"
          end)

      c =
        Enum.map_join(1..n, "\n", fn i ->
          "var_input i#{i} bool\nvar_input j#{i} bool\nvar_output k#{i} dint 2\n" <>
            "var t#{i} ton\nvar a#{i} dint 4\nvar s#{i} bool\nvar u#{i} bool"
        end) <>
          "\n" <>
          Enum.map_join(1..n, "\n", fn i ->
            "xic j#{i} move 6 k#{i}\nxic i#{i} move a#{i} a#{i}\nxic j#{i} ons s#{i} move 7 k#{i}\n" <>
              "xic i#{i} ons u#{i} move 8 k#{i}\nxic i#{i} ton t#{i} 60"
          end)

      {c!(o, "big"), c!(c, "big")}
    end

    defp reductions_to_edit({original, candidate}) do
      {_, state} = Runtime.scan(original, Runtime.instance(original))

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          {:ok, edit, _} = Edit.accept(original, candidate, state)
          {edit, s, _} = Edit.test(edit, state)
          {edit, s, _} = Edit.untest(edit, s)
          {edit, s, _} = Edit.test(edit, s)
          {_, _, report} = Edit.assemble(edit, s)
          {:reductions, later} = Process.info(self(), :reductions)
          assert length(report) > 0
          later - before
        end
      )
    end

    # At 500 and 2,000 of each tag a linear edit grows about 4x; one that walks a list for
    # every tag grows about 16x. Every timer's preset changes, so each switch moves every
    # `.pre`, and the untest and second test give each back from the record; and every
    # program has two `ons` per input, one whose rung the candidate changes, which each
    # test blocks, and one it leaves alone. Over 96 runs of the suite on Elixir 1.20.4, 32
    # alone, 32 two at once and 32 four at once, it grew 4.45x to 6.06x, the highest four
    # at once; alone, 4.45x to 4.83x. The bound is a fifth above the highest, where 6, the
    # bound it had, failed now and then with suites running at once.
    test "accept and its steps stay linear in the program's size" do
      ratio = reductions_to_edit(edited(2000)) / reductions_to_edit(edited(500))
      assert ratio < 7.3, "4x the tags took #{Float.round(ratio, 1)}x the reductions"
    end

    defp deep(depth) do
      nest =
        Enum.reduce(1..depth, "xic a ons s ote y", fn _, inner ->
          "( #{inner} | xic b ote z ) xic a"
        end)

      decl = "var a bool\nvar b bool\nvar s bool\nvar_output y bool\nvar_output z bool\n"
      {c!(decl <> nest <> " ote b", "deep"), c!(decl <> "xic a ote b", "deep")}
    end

    # At 500 and 8,000 levels a linear walk grows about 16x; one that copies what it found
    # in a group at every level grows 20x or more (CONTRIBUTING.md). Over the same 96 runs
    # it grew 15.27x to 15.78x; the bound is a fifth above the highest.
    test "accept stays linear in the depth of nesting" do
      ratio = reductions_to_edit(deep(8000)) / reductions_to_edit(deep(500))
      assert ratio < 19, "16x the depth took #{Float.round(ratio, 1)}x the reductions"
    end

    # A program of n rungs on `go`, edited to one whose every rung gains a one-shot, all of
    # which the test blocks: the reductions of the scan after the switch, with `go` set so
    # that every `ons` is energised and looks its bit up in the block list.
    defp reductions_to_scan_blocked(n) do
      decl =
        "var_input go bool\n" <> Enum.map_join(1..n, "\n", &"var s#{&1} bool\nvar p#{&1} bool")

      original = c!(decl <> "\n" <> Enum.map_join(1..n, "\n", &"xic go ote p#{&1}"), "big")

      candidate =
        c!(decl <> "\n" <> Enum.map_join(1..n, "\n", &"xic go ons s#{&1} ote p#{&1}"), "big")

      {_, state} = Runtime.scan(original, Runtime.instance(original))
      {:ok, edit, _} = Edit.accept(original, candidate, state)
      {_edit, state, _report} = Edit.test(edit, state)
      assert length(state.ons_blocked) == n
      state = Runtime.put_inputs(candidate, state, %{"go" => 1})

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          {_, %Instance{env: env}} = Runtime.scan(candidate, state, 10)
          {:reductions, later} = Process.info(self(), :reductions)
          assert env["s#{n}"] == 1 and env["p#{n}"] == 0
          later - before
        end
      )
    end

    # At 500 and 8,000 one-shots a scan that looks each blocked bit up grows 16.4x to 17.9x
    # over 78 runs on Elixir 1.20.4; one that walks the block list for every `ons`, as the
    # scan did before the review of OE-1, grows 65.4x to 65.8x over 25. The figure moves by
    # about 10% from run to run, with garbage collection, and more with suites running at
    # once: over 96 runs of the suite, 32 alone, 32 two at once and 32 four at once, it
    # grew 15.96x to 20.27x, the highest four at once; alone, 15.96x to 17.21x. The bound
    # is a fifth above the highest, where 18.5, the bound this test landed with, was 3%
    # above the highest of the 78, and still well below the walk's lowest.
    test "the scan after a switch stays linear in the one-shots it blocks" do
      ratio = reductions_to_scan_blocked(8000) / reductions_to_scan_blocked(500)
      assert ratio < 24.4, "16x the one-shots took #{Float.round(ratio, 1)}x the reductions"
    end

    # Three versions of n one-shots: the first edit changes every `ons` rung and is kept
    # with no scan after, so its n blocks are still pending; the second leaves those rungs
    # alone and changes one other, so only the pending path keeps the blocks (F2).
    defp pending(n) do
      decl =
        "var_input a bool\nvar_input b bool\nvar_output q bool\n" <>
          Enum.map_join(1..n, "\n", &"var s#{&1} bool\nvar_output p#{&1} bool")

      version = fn edge, other ->
        decl <>
          "\nxic #{other} ote q\n" <>
          Enum.map_join(1..n, "\n", &"xic #{edge} ons s#{&1} ote p#{&1}")
      end

      {c!(version.("a", "a"), "big"), c!(version.("b", "a"), "big"),
       c!(version.("b", "b"), "big")}
    end

    defp reductions_to_second_edit({original, first, second}) do
      {_, state} = Runtime.scan(original, Runtime.instance(original))
      {edit, state, _} = Edit.test(accept!(original, first, state), state)
      {^first, state, _} = Edit.assemble(edit, state)
      assert state.ons_blocked != []

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          {:ok, edit, _} = Edit.accept(first, second, state)
          {edit, s, report} = Edit.test(edit, state)
          {edit, s, _} = Edit.untest(edit, s)
          {edit, s, _} = Edit.test(edit, s)
          {_, _, _} = Edit.assemble(edit, s)
          {:reductions, later} = Process.info(self(), :reductions)
          assert for({:ons_blocked, bit, _} <- report, do: bit) == state.ons_blocked
          later - before
        end
      )
    end

    # Every switch of a second edit taken before any scan filters the first edit's pending
    # bits by its plan's one-shots. At 500 and 8,000 bits that grows 16.2x to 17.8x, over
    # 111 runs on Elixir 1.20.4, its sort being n log n. A filter that walks a list of the
    # one-shots, built once, for every bit grows 36.5x to 38.3x over 25, the lowest of the
    # quadratic filters measured; one that builds that list again for every bit, 108x to
    # 121x. Over 96 runs of the suite, 32 alone, 32 two at once and 32 four at once, it
    # grew 17.15x to 23.32x, the highest four at once; alone, 17.38x to 18.36x. The bound
    # is a fifth above the highest, and the list walk's lowest is 1.3 times the bound. At
    # 500 and 2,000 the two quadratic filters grow 5.1x and 6.8x, too near a linear
    # switch's 4x.
    test "a second edit before any scan stays linear in the bits still pending (F2)" do
      ratio = reductions_to_second_edit(pending(8000)) / reductions_to_second_edit(pending(500))
      assert ratio < 28, "16x the pending bits took #{Float.round(ratio, 1)}x the reductions"
    end
  end

  describe "the labels this work cites" do
    @root Path.expand("../..", __DIR__)

    # The code, the tests and CLAUDE.md cite decisions and fixes by the names
    # docs/organisation.md §7 gives them, a number for a decision and F and a number for a
    # fix, and cite them only where §7 defines that number. A label only the design pass's
    # own notes define, a lettered hazard or a numbered review finding, cannot be resolved
    # from the repository, so none may be cited: a hazard in the singular or the plural,
    # its letter bare or in brackets, and R and a number. A decision is checked by its
    # number alone, since the design decisions of PLAN.md M1-6, cited in places, share
    # §7's numbers; the other labels of PLAN.md and of commit messages are not checked.
    test "are only those docs/organisation.md defines" do
      [_, rest] =
        String.split(File.read!(Path.join(@root, "docs/organisation.md")), "\n## 7. Decisions\n")

      [seven | _] = String.split(rest, "\n## 8. ")
      decisions = numbered(~r/^(\d+)\. \*\*/m, seven)
      fixes = numbered(~r/^- \*\*F(\d+)\.\*\*/m, seven)
      assert decisions != [] and decisions == Enum.to_list(1..length(decisions))
      assert fixes != [] and fixes == Enum.to_list(1..length(fixes))

      files =
        Path.wildcard(Path.join(@root, "{lib,test}/**/*.{ex,exs}")) ++
          [Path.join(@root, "CLAUDE.md")]

      cited =
        for file <- files,
            text = joined(File.read!(file)),
            label <- refused(text) ++ undefined(text, decisions, fixes),
            do: {Path.relative_to(file, @root), label}

      assert cited == []
    end

    defp numbered(regex, text),
      do: Enum.sort(for [_, n] <- Regex.scan(regex, text), do: String.to_integer(n))

    # A label may wrap onto the next line of a comment or a paragraph, so each line break,
    # with the indent and comment marker after it, reads as one space.
    defp joined(text), do: String.replace(text, ~r/\s*\n\s*(?:#+\s*)?/, " ")

    defp refused(text),
      do: for([label] <- Regex.scan(~r/\b[Hh]azards?\s+\(?[A-Z]\d?\b|\bR\d+\b/, text), do: label)

    # "decision 21", "decisions 24 and 28", "decisions 21, 24, and 28", "decisions 24 or
    # 28", and a range, "decisions 21–29", "21-29" or "21 to 29". A range is checked at its
    # two ends, which is enough: §7 numbers its decisions 1 to N with none missing.
    defp undefined(text, decisions, fixes) do
      list =
        ~r/\b[Dd]ecisions?\s+(\d+(?:(?:\s*[–,-]\s*(?:(?:and|or)\s+)?|\s+(?:and|or|to)\s+)\d+)*)/u

      for(
        [label, numbers] <- Regex.scan(list, text),
        [n] <- Regex.scan(~r/\d+/, numbers),
        String.to_integer(n) not in decisions,
        do: label
      ) ++
        for [label, n] <- Regex.scan(~r/\bF(\d+)\b/, text),
            String.to_integer(n) not in fixes,
            do: label
    end
  end
end
