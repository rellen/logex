defmodule Logex.RuntimeTest do
  @moduledoc """
  M1-5: `Logex.Runtime`, an instance at a time. A mistake by the host raises
  `ArgumentError` with the message pinned here, never anything else.
  """
  use ExUnit.Case, async: true

  alias Logex.{Instance, Runtime, Scan}

  @motor """
  var_input start bool
  var_input stop bool
  var_input sp_in dint
  var_output motor bool
  var_output speed_sp dint 1200
  var fault bool

  ( xic start | xic motor ) xio stop ote motor
  xic fault move 0 speed_sp
  xic motor move sp_in speed_sp
  xic motor xio motor ote fault
  """

  setup do
    {:ok, motor} = Logex.compile(@motor, name: "motor")
    %{motor: motor, state: Runtime.instance(motor)}
  end

  defp raises(message, fun), do: assert_raise(ArgumentError, message, fun)

  # A host mistake the type checker can see is a warning on every run; this hides the
  # deliberately wrong argument from it, since Process.get/2 may return anything.
  defp opaque(value), do: Process.get(:__opaque_to_the_type_checker__, value)

  describe "instance/1" do
    test "every tag at its initial value, before a first scan at 0 ms", %{motor: motor} do
      assert Runtime.instance(motor) == %Instance{
               type: "motor",
               now: 0,
               first: true,
               ons_blocked: [],
               switched: false,
               env: %{
                 "start" => 0,
                 "stop" => 0,
                 "sp_in" => 0,
                 "motor" => 0,
                 "speed_sp" => 1200,
                 "fault" => 0
               }
             }
    end

    test "raises for anything but a program" do
      raises("expected a %Logex.Program{} from Logex.compile/2, got: :motor", fn ->
        Runtime.instance(opaque(:motor))
      end)
    end

    # The program is checked first everywhere, so a good state is never blamed for it.
    test "every function blames a non-program before a good state", %{state: s} do
      motor = opaque(:motor)

      for f <- [
            fn -> Runtime.call(motor, s, %{}, %Scan{now: 0, first: true}) end,
            fn -> Runtime.put_inputs(motor, s, %{}) end,
            fn -> Runtime.scan(motor, s) end,
            fn -> Runtime.scan(motor, s, 5) end,
            fn -> Runtime.restart(motor, s, :cold) end
          ] do
        raises("expected a %Logex.Program{} from Logex.compile/2, got: :motor", f)
      end
    end
  end

  describe "call/4" do
    test "copies inputs in, runs every rung, and gives back the var_outputs", %{
      motor: m,
      state: s
    } do
      {outputs, s} =
        Runtime.call(m, s, %{"start" => 1, "sp_in" => 900}, %Scan{now: 0, first: true})

      assert outputs == %{"motor" => 1, "speed_sp" => 900}
      assert %Instance{now: 0, first: false} = s
      assert s.env["fault"] == 0
    end

    test "inputs merge: one left out keeps its value", %{motor: m, state: s} do
      {_, s} = Runtime.call(m, s, %{"start" => 1, "sp_in" => 900}, %Scan{now: 0, first: true})
      {outputs, s} = Runtime.call(m, s, %{"start" => 0}, %Scan{now: 10, first: false})
      assert outputs == %{"motor" => 1, "speed_sp" => 900}
      assert s.env["sp_in"] == 900
      assert s.now == 10
    end

    test "a var_output a hand-built env leaves out reads 0", %{motor: m, state: s} do
      s = %{s | env: Map.delete(s.env, "speed_sp")}
      assert {%{"speed_sp" => 0}, _} = Runtime.call(m, s, %{}, %Scan{now: 0, first: true})
    end

    test "time never goes backwards, and first must agree with the instance", %{
      motor: m,
      state: s
    } do
      {_, s} = Runtime.call(m, s, %{}, %Scan{now: 10, first: true})

      raises(
        "time went backwards: this scan is at 9 ms, but the instance was last scanned at 10 ms",
        fn ->
          Runtime.call(m, s, %{}, %Scan{now: 9, first: false})
        end
      )

      raises(
        "scan.first is true, but the instance has been scanned since it started or restarted",
        fn ->
          Runtime.call(m, s, %{}, %Scan{now: 10, first: true})
        end
      )

      raises(
        "scan.first is false, but this is the instance's first scan since it started or restarted",
        fn ->
          Runtime.call(m, Runtime.instance(m), %{}, %Scan{now: 0, first: false})
        end
      )
    end

    test "a scan that is not a scan, or not a valid one, raises", %{motor: m, state: s} do
      raises("expected a %Logex.Scan{}, got: 0", fn -> Runtime.call(m, s, %{}, 0) end)

      for {scan, message} <- [
            {%Scan{now: -1, first: true},
             "scan.now must be a non-negative integer of milliseconds, got: -1"},
            {%Scan{now: 1.5, first: true},
             "scan.now must be a non-negative integer of milliseconds, got: 1.5"},
            {%Scan{now: 0, first: nil}, "scan.first must be true or false, got: nil"},
            # OE-1: the block list is the instance's, which call/4 puts in the scan itself,
            # as a map of its bits.
            {%Scan{now: 0, first: true, ons_blocked: ["s1"]},
             "scan.ons_blocked is the runtime's, taken from the instance: " <>
               ~s|a host leaves it out, got: ["s1"]|},
            {%Scan{now: 0, first: true, ons_blocked: nil},
             "scan.ons_blocked is the runtime's, taken from the instance: " <>
               "a host leaves it out, got: nil"}
          ] do
        raises(message, fn -> Runtime.call(m, s, %{}, scan) end)
      end
    end

    test "a state that is not an instance of this program raises", %{motor: m, state: s} do
      {:ok, pump} = Logex.compile(@motor, name: "pump")

      raises("this state is an instance of `motor`, not of `pump`", fn ->
        Runtime.call(pump, s, %{}, %Scan{now: 0, first: true})
      end)

      unnamed = %{m | name: nil}

      raises("this state is an instance of `motor`, not of an unnamed program", fn ->
        Runtime.call(unnamed, s, %{}, %Scan{now: 0, first: true})
      end)

      raises(
        ~s|expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: %{"fault" => 0}|,
        fn ->
          Runtime.call(m, %{"fault" => 0}, %{}, %Scan{now: 0, first: true})
        end
      )

      for {state, message} <- [
            {%{s | type: :motor}, "state.type must be a program name, got: :motor"},
            {%{s | env: nil}, "state.env must be a map of tag names to values, got: nil"},
            {%{s | env: %Scan{now: 0, first: true}},
             "state.env must be a map of tag names to values, " <>
               "got: %Logex.Scan{now: 0, first: true, ons_blocked: [], tags: nil, blocks: nil, units: nil, reals: nil}"},
            # M3-5's review: the keys a scan keeps its own records under, which no tag can
            # be, and which it takes out before it ends, so no state holds one.
            {%{s | env: Map.put(s.env, :jump, "nowhere")},
             "state.env holds :jump, the runtime's own key for a record a scan keeps and " <>
               "takes out before it ends: an env is keyed by tag names"},
            {%{s | env: Map.put(s.env, :faults, div: 3)},
             "state.env holds :faults, the runtime's own key for a record a scan keeps and " <>
               "takes out before it ends: an env is keyed by tag names"},
            {%{s | env: Map.put(s.env, :ran, %{"s1" => :skipped})},
             "state.env holds :ran, the runtime's own key for a record a scan keeps and " <>
               "takes out before it ends: an env is keyed by tag names"},
            {%{s | env: Map.merge(s.env, %{ran: nil, jump: nil, faults: nil})},
             "state.env holds :faults, :jump and :ran, the runtime's own keys for records a " <>
               "scan keeps and takes out before it ends: an env is keyed by tag names"},
            # RV-6 (decision 352): the record of the elements a routine wrote of its large
            # arrays, which it takes out as it ends.
            {%{s | env: Map.put(s.env, :open, %{"t" => %{[0] => 1}})},
             "state.env holds :open, the runtime's own key for a record a scan keeps and " <>
               "takes out before it ends: an env is keyed by tag names"},
            {%{s | env: Map.merge(s.env, %{ran: nil, jump: nil, faults: nil, open: nil})},
             "state.env holds :faults, :jump, :ran and :open, the runtime's own keys for " <>
               "records a scan keeps and takes out before it ends: an env is keyed by tag names"},
            {%{s | now: nil},
             "state.now must be a non-negative integer of milliseconds, got: nil"},
            {%{s | now: -5}, "state.now must be a non-negative integer of milliseconds, got: -5"},
            {%{s | now: -1}, "state.now must be a non-negative integer of milliseconds, got: -1"},
            {%{s | first: nil}, "state.first must be true or false, got: nil"},
            # OE-1: an edit's switch sets it and a scan clears it.
            {%{s | switched: nil}, "state.switched must be true or false, got: nil"},
            {%{s | switched: 1}, "state.switched must be true or false, got: 1"},
            # OE-1, F8: a proper list of names, or a blocked `ons` would raise unpinned.
            {%{s | ons_blocked: nil},
             "state.ons_blocked must be a list of storage bit names, got: nil"},
            {%{s | ons_blocked: "s1"},
             ~s|state.ons_blocked must be a list of storage bit names, got: "s1"|},
            {%{s | ons_blocked: %{"s1" => true}},
             ~s|state.ons_blocked must be a list of storage bit names, got: %{"s1" => true}|},
            {%{s | ons_blocked: ["s1" | "x"]},
             ~s|state.ons_blocked must be a list of storage bit names, got: ["s1" \| "x"]|},
            {%{s | ons_blocked: [:s1]},
             "state.ons_blocked must be a list of storage bit names, got: [:s1]"},
            {%{s | ons_blocked: ["s1", 7]},
             ~s|state.ons_blocked must be a list of storage bit names, got: ["s1", 7]|},
            # M3-3 (decision 99): the last scan's faults, a proper list of them, whose
            # values are not looked into, since the next scan replaces them.
            {%{s | faults: nil}, "state.faults must be a list of %Logex.Fault{}, got: nil"},
            {%{s | faults: :x}, "state.faults must be a list of %Logex.Fault{}, got: :x"},
            {%{s | faults: [nil]}, "state.faults must be a list of %Logex.Fault{}, got: [nil]"},
            {%{s | faults: [%{kind: :divide_by_zero}]},
             "state.faults must be a list of %Logex.Fault{}, got: [%{kind: :divide_by_zero}]"},
            {%{s | faults: [nil | :tail]},
             "state.faults must be a list of %Logex.Fault{}, got: [nil | :tail]"}
          ] do
        raises(message, fn -> Runtime.call(m, state, %{}, %Scan{now: 0, first: true}) end)
      end

      # The state's own fields are checked before its owner, the block list and the faults
      # among them.
      raises("state.ons_blocked must be a list of storage bit names, got: [:s1]", fn ->
        Runtime.call(pump, %{s | ons_blocked: [:s1]}, %{}, %Scan{now: 0, first: true})
      end)

      raises("state.faults must be a list of %Logex.Fault{}, got: nil", fn ->
        Runtime.call(pump, %{s | faults: nil}, %{}, %Scan{now: 0, first: true})
      end)

      raises("state.switched must be true or false, got: nil", fn ->
        Runtime.call(pump, %{s | switched: nil}, %{}, %Scan{now: 0, first: true})
      end)

      # The env's keys are checked with its shape: after the type, before the clock and
      # the owner.
      jumped = Map.put(s.env, :jump, "nowhere")

      raises("state.type must be a program name, got: :motor", fn ->
        Runtime.call(m, %{s | type: :motor, env: jumped}, %{}, %Scan{now: 0, first: true})
      end)

      for {state, program} <- [{%{s | env: jumped, now: -1}, m}, {%{s | env: jumped}, pump}] do
        raises(
          "state.env holds :jump, the runtime's own key for a record a scan keeps and " <>
            "takes out before it ends: an env is keyed by tag names",
          fn -> Runtime.call(program, state, %{}, %Scan{now: 0, first: true}) end
        )
      end
    end

    test "every entry point that takes a state refuses one whose env holds the runtime's " <>
           "own key, and a key no tag is but none of those is never read",
         %{motor: m, state: s} do
      held = opaque(%{s | env: Map.put(s.env, :jump, "nowhere")})

      for f <- [
            fn -> Runtime.call(m, held, %{}, %Scan{now: 0, first: true}) end,
            fn -> Runtime.put_inputs(m, held, %{}) end,
            fn -> Runtime.scan(m, held) end,
            fn -> Runtime.scan(m, held, 5) end,
            fn -> Runtime.restart(m, held, :cold) end
          ] do
        raises(
          "state.env holds :jump, the runtime's own key for a record a scan keeps and " <>
            "takes out before it ends: an env is keyed by tag names",
          f
        )
      end

      other = %{s | env: Map.merge(s.env, %{:skipped => 1, 7 => 1})}

      assert {%{"motor" => 1}, %{env: env}} =
               Runtime.call(m, other, %{"start" => 1}, %Scan{now: 0, first: true})

      assert {env[:skipped], env[7]} == {1, 1}
    end

    # Decision 171: an integer outside its tag's type is the host's mistake; and since
    # decision 173 so is a value that is no integer, which M1-4 read as it was, a 1.5 in
    # `start` closing its contact and a nil in `stop` leaving its xio closed.
    test "a value that is no integer is refused, as an integer outside its type is",
         %{motor: m, state: s} do
      s = %{s | env: %{s.env | "start" => 1.5, "stop" => nil}}

      raises(
        "state.env holds `start` outside its type: it is a bool, and only 0 or 1 fit, found " <>
          "1.5\nstate.env holds `stop` outside its type: it is a bool, and only 0 or 1 fit, " <>
          "found nil",
        fn -> Runtime.call(m, s, %{}, %Scan{now: 0, first: true}) end
      )
    end
  end

  # The review after Milestone 6 (a5-data-model-7, c4-api-fuzz-9): a state or a scan that
  # names its struct but lacks one of its keys, as Map.delete/2 makes one, is refused as
  # anything that is no state or scan is, at every door, where until then the missing
  # field escaped as a KeyError, a MatchError or a FunctionClauseError.
  describe "a state or a scan that lacks a key" do
    test "is refused at every entry point that takes it", %{motor: m, state: s} do
      for key <- [:type, :env, :now, :first, :ons_blocked, :switched, :faults] do
        lacking = Map.delete(s, key)

        message =
          "expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: #{inspect(lacking)}"

        for door <- [
              fn -> Runtime.call(m, lacking, %{}, %Scan{now: 0, first: true}) end,
              fn -> Runtime.scan(m, lacking) end,
              fn -> Runtime.put_inputs(m, lacking, %{}) end,
              fn -> Runtime.restart(m, lacking, :warm) end,
              fn -> Runtime.retained(m, lacking) end,
              fn -> Logex.Edit.accept(m, m, lacking) end
            ],
            do: raises(message, door)
      end

      raises(
        "expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: " <>
          inspect(Map.put(s, :extra, 1)),
        fn -> Runtime.scan(m, opaque(Map.put(s, :extra, 1))) end
      )

      for key <- [:now, :first, :ons_blocked, :tags, :blocks, :units, :reals] do
        lacking = Map.delete(%Scan{now: 0, first: true}, key)

        raises("expected a %Logex.Scan{}, got: #{inspect(lacking)}", fn ->
          Runtime.call(m, s, %{}, opaque(lacking))
        end)
      end

      # One with a key its struct does not have, as the state's twin above (RV-3's review).
      extra = Map.put(%Scan{now: 0, first: true}, :extra, 1)

      raises("expected a %Logex.Scan{}, got: #{inspect(extra)}", fn ->
        Runtime.call(m, s, %{}, opaque(extra))
      end)
    end
  end

  describe "a state's values (decision 171)" do
    @held """
    var_input go bool
    var_output q bool
    var n dint
    var t ton
    xic go ton t 100
    xic t.dn ote q
    """

    @holder """
    var_input a bool
    var_output y bool
    var p held
    cal p a y
    """

    defp holder do
      {:ok, held} = Logex.compile("function_block held\n" <> @held, name: "held")
      {:ok, holder} = Logex.compile(@holder, name: "holder", types: [held])
      holder
    end

    defp outside(name, type, value),
      do: "state.env holds `#{name}` outside its type: it is #{type}, and #{misfit(type, value)}"

    defp misfit("a bool", value), do: "only 0 or 1 fit, found #{value}"
    defp misfit("a dint", value), do: "#{value} is outside -2147483648 to 2147483647"

    test "an integer outside its tag's type is refused by every entry point that takes a state",
         %{motor: m, state: s} do
      bad = %{s | env: %{s.env | "speed_sp" => 5_000_000_000}}
      message = outside("speed_sp", "a dint", 5_000_000_000)
      {:ok, edit, _} = Logex.Edit.accept(m, m, s)

      for call <- [
            fn -> Runtime.call(m, bad, %{}, %Scan{now: 0, first: true}) end,
            fn -> Runtime.put_inputs(m, bad, %{}) end,
            fn -> Runtime.scan(m, bad) end,
            fn -> Runtime.scan(m, bad, 10) end,
            fn -> Runtime.restart(m, bad, :cold) end,
            fn -> Logex.Edit.accept(m, m, bad) end,
            fn -> Logex.Edit.test(edit, bad) end,
            fn -> Logex.Edit.cancel(edit, bad) end
          ] do
        raises(message, call)
      end
    end

    test "each limit fits and one past it does not, a bool's and a dint's", %{
      motor: m,
      state: s
    } do
      for {tag, value} <- [
            {"start", 0},
            {"start", 1},
            {"sp_in", -2_147_483_648},
            {"sp_in", 2_147_483_647}
          ] do
        assert %Instance{} = Runtime.put_inputs(m, %{s | env: %{s.env | tag => value}}, %{})
      end

      for {tag, type, value} <- [
            {"start", "a bool", -1},
            {"fault", "a bool", 2},
            {"motor", "a bool", 5},
            {"sp_in", "a dint", -2_147_483_649},
            {"speed_sp", "a dint", 2_147_483_648}
          ] do
        raises(outside(tag, type, value), fn ->
          Runtime.put_inputs(m, %{s | env: %{s.env | tag => value}}, %{})
        end)
      end
    end

    test "every value outside is a line of one message, in path order, a member's and a " <>
           "block's by their paths" do
      p = holder()
      s = Runtime.instance(p)
      inner = s.env["p"]
      inner = %{inner | "n" => -5_000_000_000, "t" => %{inner["t"] | "acc" => 2 ** 40}}
      bad = %{s | env: %{s.env | "y" => 3, "p" => %{inner | "q" => 7}}}

      raises(
        Enum.join(
          [
            outside("p.n", "a dint", -5_000_000_000),
            outside("p.q", "a bool", 7),
            outside("p.t.acc", "a dint", 2 ** 40),
            outside("y", "a bool", 3)
          ],
          "\n"
        ),
        fn -> Runtime.put_inputs(p, bad, %{}) end
      )
    end

    test "is checked after the state's owner, and after its shape", %{motor: m, state: s} do
      {:ok, other} = Logex.compile(@motor, name: "other")
      bad = %{s | env: %{s.env | "speed_sp" => 5_000_000_000}}

      raises("this state is an instance of `motor`, not of `other`", fn ->
        Runtime.put_inputs(other, bad, %{})
      end)

      raises("state.now must be a non-negative integer of milliseconds, got: -1", fn ->
        Runtime.put_inputs(m, %{bad | now: -1}, %{})
      end)
    end

    test "a tag the program lacks and one the env leaves out are not looked into, but a " <>
           "value that is no integer is (decision 173)",
         %{motor: m, state: s} do
      p = holder()
      ps = Runtime.instance(p)

      raises(
        "state.env holds `sp_in` outside its type: it is a dint, and its value must be an " <>
          "integer, found 1.0e20\nstate.env holds `start` outside its type: it is a bool, and " <>
          "only 0 or 1 fit, found \"x\"",
        fn ->
          Runtime.put_inputs(m, %{s | env: %{s.env | "sp_in" => 1.0e20, "start" => "x"}}, %{})
        end
      )

      raises(
        "state.env holds `p.n` outside its type: it is a dint, and its value must be an " <>
          "integer, found nil",
        fn ->
          Runtime.put_inputs(p, %{ps | env: %{ps.env | "p" => %{ps.env["p"] | "n" => nil}}}, %{})
        end
      )

      for env <- [
            Map.put(s.env, "extra", 5_000_000_000),
            Map.delete(s.env, "fault")
          ] do
        assert %Instance{} = Runtime.put_inputs(m, %{s | env: env}, %{})
      end

      inner = Map.delete(ps.env["p"], "n")
      assert %Instance{} = Runtime.put_inputs(p, %{ps | env: %{ps.env | "p" => inner}}, %{})

      # Decision 654: a timer the state lacks is the host's mistake, at any depth.
      raises(
        "state.env lacks `p.t`: it is a ton, a timer, which a state holds, as " <>
          "`Logex.Runtime.instance/1` makes it",
        fn ->
          inner = Map.delete(ps.env["p"], "t")
          Runtime.put_inputs(p, %{ps | env: %{ps.env | "p" => inner}}, %{})
        end
      )
    end

    # Decision 654 (RV-35; the maintainer, 2026-11-27): a state that lacks a timer is the
    # host's mistake, where its preset read as 0 and a `ton` was done at once: a timer of
    # each kind, and one inside a block's instance the state lacks; since decision 690 a
    # counter too, and `restart/3` and `retained/2` take the state.
    test "a state that lacks a timer is refused, and restart/3 and retained/2 take it" do
      {:ok, blk} =
        Logex.compile("function_block blk\nvar_input en bool\nvar t ton\nxic en ton t 5\n",
          name: "blk"
        )

      {:ok, p} =
        Logex.compile(
          "var_input go bool\nvar a ton\nvar b tof\nvar c tp\nvar d rto\nvar retain e " <>
            "ton_ltime\nvar n ctu\nvar m blk\nxic go ton a 5\nxic go tof b 5\nxic go tp c 5\n" <>
            "xic go rto d 5\nxic go ton e 5\nxic go ctu n 5\nxic go cal m go\n",
          name: "p",
          types: [blk]
        )

      state = Runtime.instance(p)
      lacking = %{state | env: Map.drop(state.env, ["a", "b", "c", "d", "e", "m", "n"])}

      message =
        Enum.map_join(
          [
            {"a", "a ton"},
            {"b", "a tof"},
            {"c", "a tp"},
            {"d", "an rto"},
            {"e", "a ton_ltime"},
            {"m.t", "a ton"},
            {"n", "a ctu"}
          ],
          "\n",
          fn {path, type} ->
            kind = kind_of(type)

            "state.env lacks `#{path}`: it is #{type}, a #{kind}, which a state holds, as " <>
              "`Logex.Runtime.instance/1` makes it"
          end
        )

      for call <- [
            fn -> Runtime.scan(p, lacking) end,
            fn -> Runtime.put_inputs(p, lacking, %{}) end,
            fn -> Runtime.call(p, lacking, %{}, %Logex.Scan{now: 0, first: true}) end,
            fn -> Logex.Edit.accept(p, p, lacking) end
          ] do
        raises(message, call)
      end

      assert %{program: "p"} = Runtime.retained(p, lacking)
      restarted = Runtime.restart(p, lacking, :warm)
      assert restarted.env["a"]["pre"] == 5
      assert restarted.env["m"]["t"]["pre"] == 5
      assert {%{}, %Instance{}} = Runtime.scan(p, restarted)
    end

    # Decision 690 (RV-36; the maintainer, 2026-12-24): a counter the state lacks, `ctu n
    # 5` done at once, and a timer's or a counter's map that lacks a member, a counter's
    # left under a timer by a plain swap among them, are refused as a missing timer is, at
    # any depth and in each element of an array; `restart/3` starts a new one, a retained
    # one's too, and `retained/2` leaves it out of the image.
    test "a state that lacks a counter, or a member of a timer or a counter, is refused" do
      counting = fn source, blocks ->
        {:ok, p} = Logex.compile(source, name: "p", types: blocks)
        p
      end

      {:ok, inner} =
        Logex.compile(
          "function_block blk\nvar_input en bool\nvar retain c ctu\nvar retain a ctu[2]\n" <>
            "xic en ctu c 5\nxic en ctu a[0] 5\n",
          name: "blk"
        )

      p =
        counting.(
          "var_input go bool\nvar retain n ctu\nvar d ctd\nvar u ctud\nvar i ctu_int\n" <>
            "var retain a ctu[2]\nvar m blk\nxic go ctu n 5\nxic go ctd d 5\n" <>
            "xic go ctu u 5\nxic go ctu i 5\nxic go ctu a[0] 5\nxic go cal m go\n",
          [inner]
        )

      state = Runtime.instance(p)

      missing = fn path, type ->
        "state.env lacks `#{path}`: it is #{type}, a counter, which a state holds, as " <>
          "`Logex.Runtime.instance/1` makes it"
      end

      raises(
        Enum.join(
          [
            missing.("d", "a ctd"),
            missing.("i", "a ctu_int"),
            missing.("m.c", "a ctu"),
            missing.("n", "a ctu"),
            missing.("u", "a ctud")
          ],
          "\n"
        ),
        fn ->
          env = Map.drop(state.env, ["n", "d", "u", "i"])
          env = %{env | "m" => Map.delete(env["m"], "c")}
          Runtime.scan(p, %{state | env: env})
        end
      )

      # A plain swap to a program that declares a timer where this one declares a counter:
      # the counter's map stays under the name, where the timer was done at once.
      timing =
        counting.(
          "var_input go bool\nvar retain n ton\nvar retain a ton[2]\nxic go ton n 5000\n" <>
            "xic go ton a[0] 5000\n",
          []
        )

      without = fn path, type, kind, lacked ->
        "state.env holds `#{path}` without #{lacked}: it is #{type}, a #{kind}, whose every " <>
          "member a state holds, as `Logex.Runtime.instance/1` makes it"
      end

      every = "`pre`, `acc`, `dn`, `tt`, `en` and `last`"
      counted = %{state | env: Map.put(state.env, "go", 1)}

      message =
        Enum.join(
          [
            without.("a[0]", "a ton", "timer", every),
            without.("a[1]", "a ton", "timer", every),
            without.("n", "a ton", "timer", every)
          ],
          "\n"
        )

      for call <- [
            fn -> Runtime.scan(timing, counted) end,
            fn -> Runtime.put_inputs(timing, counted, %{}) end,
            fn -> Runtime.call(timing, counted, %{}, %Scan{now: 0, first: true}) end,
            fn -> Logex.Edit.accept(timing, timing, counted) end
          ] do
        raises(message, call)
      end

      # One member gone, from a scalar, from an element and from a member of a block's.
      cut = fn env, path -> update_in(env, path, &Map.delete(&1, "cv")) end
      {first, second} = state.env["a"]
      env = cut.(state.env, ["n"])
      env = %{env | "a" => {Map.delete(first, "cv"), second}}
      env = cut.(env, ["m", "c"])

      raises(
        Enum.join(
          [
            without.("a[0]", "a ctu", "counter", "`cv`"),
            without.("m.c", "a ctu", "counter", "`cv`"),
            without.("n", "a ctu", "counter", "`cv`")
          ],
          "\n"
        ),
        fn -> Runtime.scan(p, %{state | env: env}) end
      )

      # `retained/2` takes it and leaves each out, the rest kept; `instance/2` then starts
      # them, and `restart/3`, warm, starts a new one of each and keeps the whole ones.
      {_, ran} = Runtime.scan(p, state)
      {_, ran} = Runtime.scan(p, Runtime.put_inputs(p, ran, %{"go" => 1}), 10)
      {first, second} = ran.env["a"]
      env = cut.(ran.env, ["n"])
      env = %{env | "a" => {Map.delete(first, "cv"), second}}
      env = cut.(env, ["m", "c"])
      short = %{ran | env: env}
      image = Runtime.retained(p, short)

      refute Map.has_key?(image.kinds, "n") or Map.has_key?(image.kinds, "m.c")
      paths = Map.keys(image.values)
      refute Enum.any?(paths, &String.starts_with?(&1, ["n.", "m.c.", "a[0]."]))
      assert "a[1].cv" in paths and "m.a[0].cv" in paths

      assert {%Instance{} = started, []} = Runtime.instance(p, image)
      assert {%{}, %Instance{}} = Runtime.scan(p, started)

      warm = Runtime.restart(p, short, :warm)
      fresh = Runtime.instance(p).env
      assert warm.env["n"] == fresh["n"]
      assert elem(warm.env["a"], 0) == elem(fresh["a"], 0)
      assert warm.env["m"]["c"] == fresh["m"]["c"]
      assert warm.env["m"]["a"] == ran.env["m"]["a"]
      assert elem(ran.env["m"]["a"], 0)["cv"] == 1
      assert {%{}, %Instance{}} = Runtime.scan(p, warm)

      # A counter's map under a retained timer starts a new timer at a warm restart.
      warm = Runtime.restart(timing, counted, :warm)
      assert warm.env["n"] == Runtime.instance(timing).env["n"]
      assert warm.env["a"] == Runtime.instance(timing).env["a"]
      assert {%{}, %Instance{}} = Runtime.scan(timing, warm)
    end

    # Decision 184: an instance's tag holds a map of its members, a built-in's and a user
    # block's, at any depth, and one that holds anything else is the host's mistake.
    test "an instance that is no map is refused, a built-in's and a user block's, at any " <>
           "depth (decision 184)" do
      p = holder()
      ps = Runtime.instance(p)
      {:ok, m} = Logex.compile("var_input go bool\nvar t1 ctu\nxic go ctu t1 3", name: "m")
      s = Runtime.instance(m)

      for value <- [5, nil, 1.5, "x", [], {}] do
        raises(
          "state.env holds `t1` outside its type: it is a ctu, and its value must be a map " <>
            "of its members, found #{inspect(value)}",
          fn -> Runtime.put_inputs(m, %{s | env: %{s.env | "t1" => value}}, %{}) end
        )

        raises(
          "state.env holds `p` outside its type: it is an instance of `held`, and its " <>
            "value must be a map of its members, found #{inspect(value)}",
          fn -> Runtime.put_inputs(p, %{ps | env: %{ps.env | "p" => value}}, %{}) end
        )

        raises(
          "state.env holds `p.t` outside its type: it is a ton, and its value must be a map " <>
            "of its members, found #{inspect(value)}",
          fn ->
            Runtime.put_inputs(
              p,
              %{ps | env: %{ps.env | "p" => %{ps.env["p"] | "t" => value}}},
              %{}
            )
          end
        )
      end

      # Each entry point that takes a state, with every other value outside a line of the
      # one message, in path order.
      bad = %{ps | env: %{ps.env | "y" => 2, "p" => %{ps.env["p"] | "t" => 9, "n" => nil}}}

      message =
        Enum.join(
          [
            "state.env holds `p.n` outside its type: it is a dint, and its value must be an " <>
              "integer, found nil",
            "state.env holds `p.t` outside its type: it is a ton, and its value must be a " <>
              "map of its members, found 9",
            outside("y", "a bool", 2)
          ],
          "\n"
        )

      raises(message, fn -> Runtime.put_inputs(p, bad, %{}) end)
      raises(message, fn -> Runtime.call(p, bad, %{}, %Scan{now: 0, first: true}) end)
      raises(message, fn -> Runtime.scan(p, bad) end)
      raises(message, fn -> Runtime.restart(p, bad, :cold) end)
    end

    # Decision 186: a timer's `last`, the time it last ran on the scan's clock, is an
    # integer as every other member's value is, any integer, the clock being unbounded,
    # and since decision 188 none later than the instance's `now`.
    # Decision 699 (RV-37): a plain swap of `var t rto` to `var t ton`, a `tof` or a `tp`
    # leaves the elapsed time under `t`, and the new timer finished early.
    test "an rto's map under another timer is refused, restart/3 starts a new one and " <>
           "retained/2 leaves it out" do
      program = fn kind, unit, qualifier ->
        {:ok, p} =
          Logex.compile(
            "var_input go bool\nvar #{qualifier}t #{kind}#{unit}\nxic go #{kind} t 10000",
            name: "m"
          )

        p
      end

      told = fn word ->
        "state.env holds `t` with `r`, a retentive timer's reset: it is #{word}, a timer, " <>
          "which has none, so what it holds is another timer's"
      end

      for {unit, to, word} <- [
            {"", "ton", "a ton"},
            {"", "tof", "a tof"},
            {"", "tp", "a tp"},
            {"_ltime", "ton", "a ton_ltime"}
          ] do
        retentive = program.("rto", unit, "retain ")
        other = program.(to, unit, "retain ")

        {_, state} =
          Runtime.call(retentive, Runtime.instance(retentive), %{"go" => 1}, %Scan{
            now: 0,
            first: true
          })

        {_, state} = Runtime.scan(retentive, state, 8000)
        fresh = Runtime.instance(other).env["t"]

        raises(told.(word), fn -> Runtime.scan(other, state, 9000) end)
        raises(told.(word), fn -> Runtime.put_inputs(other, state, %{}) end)
        assert Runtime.restart(other, state, :cold).env["t"] == fresh
        assert Runtime.restart(other, state, :warm).env["t"] == fresh
        assert %{values: values, kinds: kinds} = Runtime.retained(other, state)
        assert values == %{} and kinds == %{}
      end
    end

    test "a timer's `last` that is no integer is refused, and any integer taken (decision 186)" do
      p = holder()
      ps = Runtime.instance(p)
      {:ok, m} = Logex.compile("var_input go bool\nvar t1 rto\nxic go rto t1 3", name: "m")
      s = Runtime.instance(m)

      for value <- [nil, 1.5, "x", %{}, :never] do
        raises(
          "state.env holds `t1.last` outside its type: it is a clock, and its value must be " <>
            "an integer, found #{inspect(value)}",
          fn ->
            Runtime.put_inputs(
              m,
              %{s | env: %{s.env | "t1" => %{s.env["t1"] | "last" => value}}},
              %{}
            )
          end
        )

        inner = %{ps.env["p"] | "t" => %{ps.env["p"]["t"] | "last" => value}}

        raises(
          "state.env holds `p.t.last` outside its type: it is a clock, and its value must be " <>
            "an integer, found #{inspect(value)}",
          fn -> Runtime.put_inputs(p, %{ps | env: %{ps.env | "p" => inner}}, %{}) end
        )
      end

      for value <- [-5, 0, 2 ** 70] do
        assert %Instance{} =
                 Runtime.put_inputs(
                   m,
                   %{s | now: 2 ** 70, env: %{s.env | "t1" => %{s.env["t1"] | "last" => value}}},
                   %{}
                 )
      end

      # Decision 188: none later than the instance's `now`, a time the timer cannot have
      # run at yet, a block's timer by its path, a line of the one message.
      for {now, value} <- [{0, 1}, {1000, 1001}, {0, 2 ** 70}] do
        raises(
          "state.env holds `t1.last` outside its type: it is a clock, and #{value} is later " <>
            "than the instance's now, #{now}",
          fn ->
            Runtime.put_inputs(
              m,
              %{s | now: now, env: %{s.env | "t1" => %{s.env["t1"] | "last" => value}}},
              %{}
            )
          end
        )
      end

      inner = %{ps.env["p"] | "t" => %{ps.env["p"]["t"] | "last" => 41}}

      raises(
        "state.env holds `p.t.last` outside its type: it is a clock, and 41 is later than " <>
          "the instance's now, 40",
        fn ->
          Runtime.call(p, %{ps | now: 40, env: %{ps.env | "p" => inner}}, %{}, %Scan{
            now: 50,
            first: true
          })
        end
      )

      assert {_, %Instance{}} =
               Runtime.call(
                 p,
                 %{ps | now: 41, env: %{ps.env | "p" => inner}},
                 %{},
                 %Scan{now: 50, first: true}
               )

      # A member of a type edited by hand whose name is no text is quoted as a value is.
      hostile = %Logex.FbType.Member{name: {1, 2}, type: :bool, role: :output}

      edited =
        update_in(m.tags["t1"].type.members, fn members -> members ++ [hostile] end)

      raises(
        "state.env holds `t1` without {1, 2}: it is an rto, a timer, whose every member a " <>
          "state holds, as `Logex.Runtime.instance/1` makes it",
        fn -> Runtime.put_inputs(edited, s, %{}) end
      )

      # One the timer's map leaves out is a member it lacks, refused (decision 690).
      raises(
        "state.env holds `t1` without `last`: it is an rto, a timer, whose every member a " <>
          "state holds, as `Logex.Runtime.instance/1` makes it",
        fn ->
          Runtime.put_inputs(
            m,
            %{s | env: %{s.env | "t1" => Map.delete(s.env["t1"], "last")}},
            %{}
          )
        end
      )
    end

    test "a plain swap that narrows a tag over a value outside it is refused at its next call" do
      {:ok, v1} = Logex.compile("var_input go bool\nvar k dint\nxic go move 7 k", name: "m")
      {:ok, v2} = Logex.compile("var_input go bool\nvar k bool\nxic go ote k", name: "m")

      {_, state} =
        Runtime.call(v1, Runtime.instance(v1), %{"go" => 1}, %Scan{now: 0, first: true})

      raises(outside("k", "a bool", 7), fn -> Runtime.scan(v2, state) end)
      raises(outside("k", "a bool", 7), fn -> Runtime.restart(v2, state, :cold) end)

      # Restarted under the program whose values it holds, it is taken.
      restarted = Runtime.restart(v1, state, :cold)
      assert {_, %Instance{env: %{"k" => 1}}} = Runtime.scan(v2, restarted)
    end

    test "a resource's instance is checked as each scan takes it, a var_external's global with it" do
      {:ok, m} =
        Logex.compile("var_external e dint\nvar_output y dint\nvar k dint\nmove e y",
          name: "m"
        )

      config =
        Logex.Configuration.new!(
          name: "plant",
          programs: [m],
          globals: [
            %Logex.Configuration.Global{name: "e", type: :dint},
            %Logex.Configuration.Global{name: "o", type: :dint}
          ],
          instances: [%Logex.Configuration.Instance{name: "m1", type: "m"}],
          connections: [%Logex.Configuration.Connection{instance: "m1", member: "y", to: "o"}]
        )

      runtime = Runtime.start(config)
      %Runtime{instances: %{"m1" => m1}, globals: globals} = runtime
      by_hand = %{runtime | instances: %{"m1" => %{m1 | env: %{m1.env | "k" => 2 ** 32}}}}
      raises(outside("k", "a dint", 2 ** 32), fn -> Runtime.cycle(by_hand, 0, %{}) end)
      raises(outside("k", "a dint", 2 ** 32), fn -> Runtime.restart(by_hand, :cold) end)
      # The review after Milestone 6 (b2-resource-6): a var_external's global is told as
      # the global it is, checked before it is merged into the state, where until then
      # the state's check told it as `state.env holds `e``, a place the host never wrote.
      by_hand = %{runtime | globals: %{globals | "e" => -(2 ** 32)}}

      e =
        "runtime.globals holds `e` outside its type: it is a dint, and -4294967296 is outside -2147483648 to 2147483647"

      raises(e, fn -> Runtime.cycle(by_hand, 0, %{}) end)
      raises(e, fn -> Runtime.restart(by_hand, :warm) end)
      raises(e, fn -> Runtime.restart(by_hand, :cold) end)

      # Beside a misfit of the instance's own, the global is told first, as the scan
      # checks it before it takes the state.
      both = %{by_hand | instances: %{"m1" => %{m1 | env: %{m1.env | "k" => 2 ** 32}}}}
      raises(e, fn -> Runtime.cycle(both, 0, %{}) end)
    end

    test "a var_external's global and a connection's are told in one message, in name order" do
      {:ok, m} =
        Logex.compile("var_external e dint
var_input i dint
var_output y dint
add e i y",
          name: "m"
        )

      {:ok, config} =
        Logex.Configuration.compile(
          "plant",
          "var_global e dint\nvar_global a dint\nvar_global y dint\nprogram m1 m\n" <>
            "m1.i a\nm1.y y",
          %{"m" => m}
        )

      runtime = Runtime.start(config)
      by_hand = %{runtime | globals: %{runtime.globals | "e" => 2 ** 40, "a" => nil}}

      both =
        "runtime.globals holds `a` outside its type: it is a dint, and its value must be an " <>
          "integer, found nil\n" <>
          "runtime.globals holds `e` outside its type: it is a dint, and 1099511627776 is " <>
          "outside -2147483648 to 2147483647"

      raises(both, fn -> Runtime.cycle(by_hand, 0, %{}) end)

      # The same under a timed task, whose step is the task's run, and an event task's.
      for task <- ["task t interval 10 priority 1", "task t single g priority 1"] do
        {:ok, config} =
          Logex.Configuration.compile(
            "plant",
            "#{task}\nvar_global g bool\nvar_global e dint\nvar_global a dint\n" <>
              "var_global y dint\nprogram m1 m with t\nm1.i a\nm1.y y",
            %{"m" => m}
          )

        runtime = Runtime.start(config)
        globals = %{runtime.globals | "e" => 2 ** 40, "g" => 1}

        raises(both, fn ->
          Runtime.cycle(%{runtime | globals: %{globals | "a" => nil}}, 0, %{})
        end)

        raises(
          "runtime.globals holds `e` outside its type: it is a dint, and 1099511627776 is " <>
            "outside -2147483648 to 2147483647",
          fn -> Runtime.cycle(%{runtime | globals: globals}, 0, %{}) end
        )
      end
    end

    test "a global a connection copies in is checked against its own type, narrower than its var_input" do
      {:ok, m} =
        Logex.compile(
          "var_input i dint\nvar_input j lint\nvar_input k dint\nvar_output o lint\n" <>
            "move i o",
          name: "m"
        )

      {:ok, config} =
        Logex.Configuration.compile(
          "plant",
          "var_global a uint\nvar_global s sint\nvar_global b lint\nprogram m1 m\n" <>
            "program m2 m\nm1.i a\nm1.j s\nm1.k a\nm1.o b\nm2.i a\nm2.j s\nm2.k a",
          %{"m" => m}
        )

      runtime = Runtime.start(config)
      %Runtime{globals: globals} = runtime

      # Each global's value fits its var_input, so only its own type refuses it, every
      # one a line in name order, `a`, read twice, told once; nothing is copied out.
      by_hand = %{runtime | globals: %{globals | "a" => 70000, "s" => -129}}

      raises(
        "runtime.globals holds `a` outside its type: it is a uint, and 70000 is outside 0 to 65535\n" <>
          "runtime.globals holds `s` outside its type: it is an sint, and -129 is outside -128 to 127",
        fn -> Runtime.cycle(by_hand, 0, %{}) end
      )

      # A value that is no integer is outside its type too (decision 173), shown as given.
      no_integer = %{runtime | globals: %{globals | "a" => 37.5, "s" => nil}}

      raises(
        "runtime.globals holds `a` outside its type: it is a uint, and its value must be an " <>
          "integer, found 37.5\n" <>
          "runtime.globals holds `s` outside its type: it is an sint, and its value must be an " <>
          "integer, found nil",
        fn -> Runtime.cycle(no_integer, 0, %{}) end
      )

      # At its limits it is taken and widened.
      at_limits = %{runtime | globals: %{globals | "a" => 65535, "s" => -128}}
      {ran, _outputs, _events} = Runtime.cycle(at_limits, 0, %{})
      assert Runtime.get(ran, "b") == {:ok, 65535}
    end

    # A state of n dints and n timers, checked whole by put_inputs/3 with no inputs: linear
    # in the tags. 4x the tags took 3.99x to 4.02x over five runs on Elixir 1.20.4; the
    # bound is a fifth above the highest.
    defp reductions_to_check(n) do
      {:ok, p} =
        Logex.compile(
          Enum.map_join(1..n, "\n", &"var d#{&1} dint\nvar t#{&1} ton") <>
            "\n" <> Enum.map_join(1..n, "\n", &"xic t#{&1}.dn move 1 d#{&1}"),
          name: "m"
        )

      s = Runtime.instance(p)

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          Runtime.put_inputs(p, s, %{})
          {:reductions, later} = Process.info(self(), :reductions)
          later - before
        end
      )
    end

    test "is linear in the state it checks" do
      ratio = reductions_to_check(2000) / reductions_to_check(500)
      assert ratio < 4.8, "4x the tags took #{Float.round(ratio, 2)}x the reductions"
    end
  end

  # The review after Milestone 6 (b6-configuration-11): a program whose table of block
  # types is no map, or whose retained paths are an improper list, edited by hand, is a
  # pinned line where it is first handed in, an instance's start and a configuration's
  # compile, where it raised Protocol.UndefinedError or the BEAM's own ArgumentError.
  describe "a program's block types or retained paths edited into no shape" do
    test "are refused in the edit-by-hand words, at instance/1 and at a configuration" do
      {:ok, p} =
        Logex.compile("var_input go bool\nvar_output retain o dint\nxic go move 1 o\n",
          name: "p"
        )

      for {edited, line} <- [
            {%{p | blocks: :x},
             "`p`'s block types are no map of the types it holds by name, got: :x: `p` was " <>
               "edited by hand after it compiled"},
            {%{p | retained: ["o" | "x"]},
             "`p`'s retained paths are neither nil nor a list of paths, got: [\"o\" | \"x\"]: " <>
               "`p` was edited by hand after it compiled"}
          ] do
        raises(line, fn -> Runtime.instance(edited) end)

        raises(line, fn ->
          Logex.Configuration.compile("plant", "var_global g bool\nprogram m p\nm.go g\n", %{
            "p" => edited
          })
        end)
      end
    end
  end

  describe "a program edited by hand after it compiled (decision 182)" do
    # An arithmetic instruction computes in its destination's type, looked up in the
    # routine's tag table on each run. No compile gives a destination the table does not
    # hold, or holds as no integer; a program edited by hand does, and since decision 182
    # it is refused, a line for each such destination, where M5-4's review read the dint,
    # since decision 190 once, where the program is first handed in: `Runtime.instance/1`,
    # an edit's candidate, a configuration's check. A program swapped in by hand after that
    # check is trusted, its scan raising only where it reaches such a destination.
    @sums """
    var_input go bool
    var d sint
    var c1 ctu
    var_output ok bool
    var_output ok2 bool

    xic go add 100 100 d ote ok
    xic go mul 100 2 c1.pv ote ok2
    """

    defp scanned(program) do
      {outputs, state} =
        Runtime.call(program, Runtime.instance(program), %{"go" => 1}, %Scan{now: 0, first: true})

      {outputs, state.env["d"], state.env["c1"]["pv"]}
    end

    # The state `s` as `program` needs it where `program` declares `c1` a timer.
    defp held_under(%{tags: %{"c1" => %{type: %Logex.FbType{name: "ton"} = ton}}}, s),
      do: %{s | env: %{s.env | "c1" => Logex.FbType.initial(ton)}}

    defp held_under(_program, s), do: s

    defp kind_of("a ctu"), do: "counter"
    defp kind_of(_timer), do: "timer"

    defp retyped(program, name, type),
      do: %{program | tags: Map.update!(program.tags, name, &%{&1 | type: type})}

    defp edited(line), do: line <> ": `m` was edited by hand after it compiled"

    @d "`m`'s `add` on line 7 computes in the type of `d`"
    @pv "`m`'s `mul` on line 8 computes in the type of `c1.pv`"

    # Where the program is first handed in it is refused before anything else of the
    # arguments: a lone instance's `instance/1`, an edit's candidate, and since decision
    # 200 the program an edit's accept is told is running.
    defp refused_everywhere(edited, compiled, message) do
      s = Runtime.instance(compiled)

      for call <- [
            fn -> Runtime.instance(edited) end,
            fn -> Logex.Edit.accept(compiled, edited, s) end,
            fn -> Logex.Edit.accept(edited, compiled, s) end,
            fn -> Logex.Edit.accept(compiled, edited, opaque(:not_a_state)) end
          ] do
        assert_raise ArgumentError, message, call
      end
    end

    test "as compiled, each computes in its destination's type" do
      {:ok, p} = Logex.compile(@sums, name: "m")
      assert Logex.Program.edited_by_hand(p) == []
      assert scanned(p) == {%{"ok" => 0, "ok2" => 1}, -56, 200}
    end

    test "a destination retyped as no integer is refused where the program is handed in" do
      {:ok, p} = Logex.compile(@sums, name: "m")

      for {type, word} <- [
            {:bool, "a bool"},
            {Logex.FbType.ton(), "a ton"},
            {{:block, "seal"}, "an instance of `seal`"}
          ] do
        refused_everywhere(
          retyped(p, "d", type),
          p,
          edited(@d <> ", #{word}, which is no integer type")
        )
      end
    end

    test "a destination taken out of the table is refused" do
      {:ok, p} = Logex.compile(@sums, name: "m")

      refused_everywhere(
        %{p | tags: Map.delete(p.tags, "d")},
        p,
        edited(@d <> ", which `m` does not declare")
      )

      unnamed = %{p | name: nil, tags: Map.delete(p.tags, "d")}

      assert_raise ArgumentError,
                   "an unnamed program's `add` on line 7 computes in the type of `d`, which " <>
                     "the program does not declare: the program was edited by hand after it " <>
                     "compiled",
                   fn -> Runtime.instance(unnamed) end
    end

    test "a member's instance taken out, retyped as no built-in, or without the member, or " <>
           "the member of no integer type" do
      {:ok, p} = Logex.compile(@sums, name: "m")
      counter = Logex.FbType.ctu()

      bool_pv = %{
        counter
        | members: Enum.map(counter.members, &%{&1 | type: pv_type(&1)})
      }

      for {edited, told} <- [
            {%{p | tags: Map.delete(p.tags, "c1")}, ", and `m` declares no `c1`"},
            {retyped(p, "c1", :bool), ", and `c1` is a bool, not a built-in's instance"},
            {retyped(p, "c1", :sint), ", and `c1` is an sint, not a built-in's instance"},
            {retyped(p, "c1", {:block, "seal"}),
             ", and `c1` is an instance of `seal`, not a built-in's instance"},
            {retyped(p, "c1", Logex.FbType.ton()), ", and a ton has no `pv`"},
            {retyped(p, "c1", bool_pv), ", a bool, which is no integer type"}
          ] do
        refused_everywhere(edited, p, edited(@pv <> told))
      end
    end

    defp pv_type(%{name: "pv"}), do: :bool
    defp pv_type(%{type: type}), do: type

    test "every such destination is a line of one message, the program's first, in rung " <>
           "order, then each block's body by the block's name" do
      {:ok, seal} =
        Logex.compile(
          "function_block seal\nvar_input a bool\nvar_output q bool\nvar n int\n" <>
            "xic a add 1 n n ote q\n",
          name: "seal"
        )

      {:ok, h} =
        Logex.compile(
          "var_input go bool\nvar_output y bool\nvar s seal\nvar s2 seal\nvar t dint\n" <>
            "var u dint\ncal s go y\ncal s2 go y\nsub t 1 t\n( xic go neg 5 u | abs 5 t )\n",
          name: "h",
          types: [seal]
        )

      held = h.blocks["seal"]

      held = %{
        held
        | body: %{held.body | tags: Map.update!(held.body.tags, "n", &%{&1 | type: :bool})}
      }

      tags =
        h.tags
        |> Map.update!("t", &%{&1 | type: :bool})
        |> Map.delete("u")

      edited = %{h | blocks: %{h.blocks | "seal" => held}, tags: tags}

      message =
        Enum.join(
          [
            "`h`'s `sub` on line 9 computes in the type of `t`, a bool, which is no integer " <>
              "type: `h` was edited by hand after it compiled",
            "`h`'s `neg` on line 10 computes in the type of `u`, which `h` does not declare: " <>
              "`h` was edited by hand after it compiled",
            "`h`'s `abs` on line 10 computes in the type of `t`, a bool, which is no integer " <>
              "type: `h` was edited by hand after it compiled",
            "`add` on line 5 of `seal`'s body computes in the type of `n`, a bool, which is " <>
              "no integer type: `h` was edited by hand after it compiled"
          ],
          "\n"
        )

      assert_raise ArgumentError, message, fn -> Runtime.instance(edited) end

      # A body a tag holds as its type itself, which only a program built by hand gives,
      # is walked too, where a `cal` runs it, once, however many `cal`s run it.
      direct = %{
        h
        | tags: %{
            h.tags
            | "s" => %{h.tags["s"] | type: held},
              "s2" => %{h.tags["s2"] | type: held}
          }
      }

      assert_raise ArgumentError,
                   "`add` on line 5 of `seal`'s body computes in the type of `n`, a bool, " <>
                     "which is no integer type: `h` was edited by hand after it compiled",
                   fn -> Runtime.instance(%{direct | blocks: %{}}) end
    end

    test "a configuration refuses it at its check, as decision 169 refuses a port" do
      {:ok, p} = Logex.compile(@sums, name: "m")
      edited = retyped(p, "d", :bool)

      assert_raise ArgumentError,
                   edited(@d <> ", a bool, which is no integer type"),
                   fn ->
                     Logex.Configuration.new!(
                       name: "plant",
                       programs: [edited],
                       instances: [%Logex.Configuration.Instance{name: "m1", type: "m"}]
                     )
                   end
    end

    # Decision 194: a scan that reaches such a destination raises there, as the maintainer
    # confirmed.
    test "a program swapped in by hand after its check is trusted: no other entry point " <>
           "walks it, and a scan raises only where it reaches such a destination" do
      {:ok, p} = Logex.compile(@sums, name: "m")
      s = Runtime.instance(p)
      scan = %Scan{now: 0, first: true}
      edited = retyped(p, "d", :bool)

      # The rung that holds the `add` is false: nothing reaches it, and the scan runs.
      assert {%{"ok" => 0, "ok2" => 0}, _} = Runtime.call(edited, s, %{"go" => 0}, scan)
      assert %Instance{} = Runtime.put_inputs(edited, s, %{"go" => 1})
      assert %Instance{} = Runtime.restart(edited, s, :cold)
      assert {%{"ok" => 0}, _} = Runtime.scan(edited, s, 10)

      # Decision 200: the program running an edit is checked at the edit's accept, so one
      # swapped in by hand is refused there, before an edit plans from it.
      assert_raise ArgumentError, edited(@d <> ", a bool, which is no integer type"), fn ->
        Logex.Edit.accept(edited, p, s)
      end

      assert_raise ArgumentError,
                   "a scan's `add` on line 7 computes in the type of `d`, a bool, which is no " <>
                     "integer type: the program was edited by hand after it was handed in and " <>
                     "checked",
                   fn -> Runtime.call(edited, s, %{"go" => 1}, scan) end

      for {program, told} <- [
            {%{p | tags: Map.delete(p.tags, "d")}, "`d`, which the program does not declare"},
            {%{p | tags: Map.delete(p.tags, "c1")}, "`c1.pv`, and the program declares no `c1`"},
            {retyped(p, "c1", Logex.FbType.ton()), "`c1.pv`, and a ton has no `pv`"}
          ] do
        at = if String.starts_with?(told, "`d`"), do: "`add` on line 7", else: "`mul` on line 8"

        # Under the program that retypes `c1` the state holds a ton's map there, or the
        # state is refused before any rung runs (decision 690).
        held = held_under(program, s)

        assert_raise ArgumentError,
                     "a scan's #{at} computes in the type of #{told}: the program was edited " <>
                       "by hand after it was handed in and checked",
                     fn -> Runtime.call(program, held, %{"go" => 1}, scan) end
      end
    end

    # Decision 200: an edit's accept checks the program running as well as its candidate,
    # the program running first, before the names and the state.
    test "an edit's accept refuses a program running that was edited by hand, before its " <>
           "candidate, its name and its state" do
      {:ok, p} = Logex.compile(@sums, name: "m")
      s = Runtime.instance(p)
      running = retyped(p, "d", :bool)
      candidate = %{p | tags: Map.delete(p.tags, "d")}
      told = edited(@d <> ", a bool, which is no integer type")

      assert_raise ArgumentError, told, fn -> Logex.Edit.accept(running, candidate, s) end
      assert_raise ArgumentError, told, fn -> Logex.Edit.accept(running, %{p | name: "x"}, s) end

      assert_raise ArgumentError, told, fn ->
        Logex.Edit.accept(running, p, opaque(:not_a_state))
      end

      # The candidate is checked after it: a running program as compiled passes.
      assert_raise ArgumentError, edited(@d <> ", which `m` does not declare"), fn ->
        Logex.Edit.accept(p, candidate, s)
      end
    end

    test "a configuration edit's accept refuses a program type the resource runs that was " <>
           "edited by hand, after the runtime and before its elapsed time and its candidate" do
      {:ok, p} = Logex.compile(@sums, name: "m")

      configuration =
        Logex.Configuration.new!(
          name: "plant",
          programs: [p],
          tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
          instances: [%Logex.Configuration.Instance{name: "m1", type: "m", task: "fast"}],
          connections: [%Logex.Configuration.Connection{instance: "m1", member: "go", to: 1}]
        )

      runtime = Runtime.start(configuration)
      programs = %{"m" => retyped(p, "d", :bool)}
      edited_runtime = %{runtime | config: %{runtime.config | programs: programs}}
      told = edited(@d <> ", a bool, which is no integer type")

      assert_raise ArgumentError, told, fn ->
        Logex.Configuration.Edit.accept(edited_runtime, configuration)
      end

      assert_raise ArgumentError, told, fn ->
        Logex.Configuration.Edit.accept(edited_runtime, configuration, -1)
      end

      assert_raise ArgumentError, told, fn ->
        Logex.Configuration.Edit.accept(edited_runtime, opaque(:not_a_configuration))
      end

      # As started, the resource's program types pass, and the edit is accepted.
      assert {:ok, _edit, _forecast} = Logex.Configuration.Edit.accept(runtime, configuration)
    end

    # Decision 200: the program types the resource runs are checked in name order, every
    # line of each in one message. Over 32 of them a map's keys come in no name order, so
    # the order is the check's own.
    test "a configuration edit's accept names every program type edited by hand, in name " <>
           "order" do
      names = for i <- 1..33, do: "p" <> String.pad_leading("#{i}", 2, "0")
      programs = for name <- names, do: elem(Logex.compile(@sums, name: name), 1)

      configuration =
        Logex.Configuration.new!(
          name: "plant",
          programs: programs,
          tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
          instances:
            for(
              name <- names,
              do: %Logex.Configuration.Instance{name: "i" <> name, type: name, task: "fast"}
            ),
          connections:
            for(
              name <- names,
              do: %Logex.Configuration.Connection{instance: "i" <> name, member: "go", to: 1}
            )
        )

      runtime = Runtime.start(configuration)
      edited_programs = Map.new(programs, &{&1.name, retyped(&1, "d", :bool)})
      assert Map.keys(edited_programs) != names
      edited_runtime = %{runtime | config: %{runtime.config | programs: edited_programs}}

      told =
        Enum.map_join(
          names,
          "\n",
          &("`#{&1}`'s `add` on line 7 computes in the type of `d`, a bool, which is no " <>
              "integer type: `#{&1}` was edited by hand after it compiled")
        )

      assert_raise ArgumentError, told, fn ->
        Logex.Configuration.Edit.accept(edited_runtime, configuration)
      end
    end

    # The check walks the program's rungs and each body once, where the program is first
    # handed in: linear in the program.
    defp reductions_for(n, fun) do
      src =
        "var_input go bool\n" <>
          Enum.map_join(1..n, "\n", &"var d#{&1} sint\nvar c#{&1} ctu") <>
          "\n" <>
          Enum.map_join(1..n, "\n", &"xic go add 1 d#{&1} d#{&1}\nmul 2 3 c#{&1}.pv")

      {:ok, p} = Logex.compile(src, name: "m")

      Enum.min(
        for _ <- 1..3 do
          {:reductions, before} = Process.info(self(), :reductions)
          fun.(p)
          {:reductions, later} = Process.info(self(), :reductions)
          later - before
        end
      )
    end

    test "the check is linear in the program" do
      check = &Logex.Program.edited_by_hand/1
      ratio = reductions_for(2000, check) / reductions_for(500, check)
      assert ratio < 4.8, "4x the instructions took #{Float.round(ratio, 2)}x the reductions"
    end
  end

  describe "the inputs a host may set" do
    defp put(m, s, inputs), do: Runtime.put_inputs(m, s, inputs)

    test "only a declared var_input, with a value that fits its type exactly", %{
      motor: m,
      state: s
    } do
      for {inputs, message} <- [
            {%{"strat" => 1}, "input `strat` is not declared — did you mean `start`?"},
            {%{"Stop" => 1},
             "input `Stop` is not declared — did you mean `stop`? (tags are case-sensitive)"},
            {%{"b" => 1},
             "input `b` is not declared: the var_inputs are `sp_in`, `start`, `stop`"},
            # Close to a var_output and a var: the did-you-mean offers only a var_input.
            {%{"moter" => 1},
             "input `moter` is not declared: the var_inputs are `sp_in`, `start`, `stop`"},
            {%{"Fault" => 1},
             "input `Fault` is not declared: the var_inputs are `sp_in`, `start`, `stop`"},
            {%{"stop_pb" => 1}, "input `stop_pb` is not declared — did you mean `stop`?"},
            {%{"start\n" => 1}, ~s(input "start\\n" is not declared — did you mean `start`?)},
            {%{"a b" => 1},
             ~s(input "a b" is not declared: the var_inputs are `sp_in`, `start`, `stop`)},
            {%{"motor" => 1},
             "input `motor` is a var_output (declared on line 4), not a var_input: only a var_input is set from outside"},
            {%{"fault" => 1},
             "input `fault` is a var (declared on line 6), not a var_input: only a var_input is set from outside"},
            {%{"start" => 2}, "input `start` is a bool: only 0 or 1 fit, found 2"},
            {%{"start" => true}, "input `start` is a bool: only 0 or 1 fit, found true"},
            {%{"start" => 1.0}, "input `start` is a bool: only 0 or 1 fit, found 1.0"},
            {%{"sp_in" => 2_147_483_648},
             "input `sp_in` is a dint: 2147483648 is outside -2147483648 to 2147483647"},
            {%{"sp_in" => -2_147_483_649},
             "input `sp_in` is a dint: -2147483649 is outside -2147483648 to 2147483647"},
            {%{"sp_in" => 2.0},
             "input `sp_in` is a dint: its value must be an integer, found 2.0"},
            {%{"sp_in" => "12"},
             ~s(input `sp_in` is a dint: its value must be an integer, found "12")},
            {%{"sp_in" => %{}},
             "input `sp_in` is a dint: its value must be an integer, found %{}"},
            {%{start: 1},
             ~s|input :start is not a tag name: inputs are keyed by tag name, as a string, as in %{"start" => 1}|}
          ] do
        raises(message, fn -> put(m, s, inputs) end)
      end
    end

    test "the widest dint values fit", %{motor: m, state: s} do
      assert put(m, s, %{"sp_in" => -2_147_483_648}).env["sp_in"] == -2_147_483_648
      assert put(m, s, %{"sp_in" => 2_147_483_647}).env["sp_in"] == 2_147_483_647
    end

    test "every problem comes in one raise, a line each, in key order", %{motor: m, state: s} do
      inputs = %{"strat" => 1, "motor" => 1, 7 => 1, "start" => 2}

      raises(
        Enum.join(
          [
            ~s|input 7 is not a tag name: inputs are keyed by tag name, as a string, as in %{"start" => 1}|,
            "input `motor` is a var_output (declared on line 4), not a var_input: only a var_input is set from outside",
            "input `start` is a bool: only 0 or 1 fit, found 2",
            "input `strat` is not declared — did you mean `start`?"
          ],
          "\n"
        ),
        fn -> put(m, s, inputs) end
      )
    end

    test "key order holds past 32 inputs, where a map's own order stops being sorted", %{
      motor: m,
      state: s
    } do
      names = for i <- 1..40, do: "x#{String.pad_leading(Integer.to_string(i), 2, "0")}"

      # The var_inputs are listed once, on the first line that needs them, so a refusal of
      # n keys against n var_inputs is n lines, not n lists of n names.
      message =
        Enum.join(
          [
            "input `x01` is not declared: the var_inputs are `sp_in`, `start`, `stop`"
            | for(name <- tl(names), do: "input `#{name}` is not declared")
          ],
          "\n"
        )

      raises(message, fn -> put(m, s, Map.new(names, &{&1, 0})) end)
    end

    test "the var_inputs are listed in order in a program of more than 32 tags" do
      # A map of 32 keys or fewer iterates in key order, so only a larger tag table can
      # show whether the list is sorted.
      spares = for i <- 1..40, do: "v#{String.pad_leading(Integer.to_string(i), 2, "0")}"

      source =
        "var_input start bool\nvar_input stop bool\nvar_input sp_in dint\n" <>
          Enum.map_join(spares, &"var #{&1} bool\n") <>
          "xic start xio stop " <> Enum.map_join(spares, " ", &"ote #{&1}")

      {:ok, p} = Logex.compile(source, name: "p")

      raises("input `b` is not declared: the var_inputs are `sp_in`, `start`, `stop`", fn ->
        put(p, Runtime.instance(p), %{"b" => 1, "sp_in" => 0})
      end)
    end

    test "a tag declared from Elixir is cited without a line", %{motor: m} do
      {:ok, tokens, _} = Logex.Compiler.tokenize("xic a ote b")
      {:ok, ast} = Logex.Compiler.parse(tokens)
      declared = [Logex.Tag.new!("a", :bool, :var_input), Logex.Tag.new!("b", :bool, :var_output)]
      {:ok, p} = Logex.Compiler.instructionize(ast, declared)

      raises(
        "input `b` is a var_output, not a var_input: only a var_input is set from outside",
        fn -> put(p, Runtime.instance(p), %{"b" => 1}) end
      )

      raises("this state is an instance of an unnamed program, not of `motor`", fn ->
        put(m, Runtime.instance(p), %{"start" => 1})
      end)
    end

    test "the state and its owner are checked before the inputs", %{motor: m, state: s} do
      {:ok, pump} = Logex.compile(@motor, name: "pump")

      # A bad input as well, so the owner must be checked first to be the one blamed.
      raises("this state is an instance of `motor`, not of `pump`", fn ->
        put(pump, s, %{"zz" => 1})
      end)

      raises("expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: nil", fn ->
        put(m, nil, %{"start" => 1})
      end)
    end

    test "a key that is not valid UTF-8 is named, not a crash", %{motor: m, state: s} do
      raises(
        "input `strat` is not declared — did you mean `start`?\n" <>
          "input <<255>> is not declared: the var_inputs are `sp_in`, `start`, `stop`",
        fn -> put(m, s, %{<<255>> => 1, "strat" => 1}) end
      )
    end

    test "a program with no var_input says so" do
      {:ok, p} = Logex.compile("var a bool\nxic a ote a", name: "p")

      raises("input `b` is not declared: this program has no var_input", fn ->
        put(p, Runtime.instance(p), %{"b" => 1})
      end)
    end

    test "inputs must be a map, and not a struct", %{motor: m, state: s} do
      raises(
        ~s|inputs must be a map of var_input names to values, as in %{"start" => 1}, got: [start: 1]|,
        fn ->
          put(m, s, start: 1)
        end
      )

      raises(
        ~s|inputs must be a map of var_input names to values, as in %{"start" => 1}, got: | <>
          inspect(%Scan{now: 0, first: true}),
        fn -> put(m, s, %Scan{now: 0, first: true}) end
      )
    end
  end

  describe "the task-less sugar" do
    test "put_inputs/3 then scan/2 and scan/3, with the instance's own clock", %{
      motor: m,
      state: s
    } do
      s = Runtime.put_inputs(m, s, %{"start" => 1})
      assert {%{"motor" => 1}, s} = Runtime.scan(m, s)
      assert %Instance{now: 0, first: false} = s
      s = Runtime.put_inputs(m, s, %{"start" => 0})
      assert {%{"motor" => 1}, s} = Runtime.scan(m, s, 25)
      assert {_, %Instance{now: 35}} = Runtime.scan(m, s, 10)
    end

    test "scan hands call/4 the instance's first and its time", %{motor: m, state: s} do
      {_, s} = Runtime.scan(m, s, 40)
      assert %Instance{now: 40, first: false} = s
    end

    test "scan/2 and scan/3 check the state before reading its clock", %{motor: m, state: s} do
      raises("expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: nil", fn ->
        Runtime.scan(m, opaque(nil))
      end)

      raises("state.now must be a non-negative integer of milliseconds, got: nil", fn ->
        Runtime.scan(m, %{s | now: nil}, 5)
      end)
    end

    test "elapsed_ms must be a non-negative integer", %{motor: m, state: s} do
      raises("elapsed_ms must be a non-negative integer of milliseconds, got: -1", fn ->
        Runtime.scan(m, s, -1)
      end)

      raises("elapsed_ms must be a non-negative integer of milliseconds, got: 2.5", fn ->
        Runtime.scan(m, s, opaque(2.5))
      end)
    end

    test "one program runs as many independent instances", %{motor: m} do
      a = Runtime.put_inputs(m, Runtime.instance(m), %{"start" => 1})
      b = Runtime.instance(m)
      assert {%{"motor" => 1}, _} = Runtime.scan(m, a)
      assert {%{"motor" => 0}, _} = Runtime.scan(m, b)
    end
  end

  describe "restart/3" do
    setup %{motor: m, state: s} do
      s = Runtime.put_inputs(m, s, %{"start" => 1, "sp_in" => 900})
      {_, s} = Runtime.scan(m, s, 30)
      {_, s} = Runtime.scan(m, s, 20)
      %{running: s}
    end

    test "puts every tag but the var_inputs back at its initial value", %{motor: m, running: s} do
      assert %{"motor" => 1, "speed_sp" => 900} = s.env
      restarted = Runtime.restart(m, s, :cold)

      assert restarted.env == %{
               "start" => 1,
               "stop" => 0,
               "sp_in" => 900,
               "motor" => 0,
               "speed_sp" => 1200,
               "fault" => 0
             }
    end

    test "marks the next scan first, and keeps the clock", %{motor: m, running: s} do
      assert %Instance{now: 50, first: true} = Runtime.restart(m, s, :cold)
    end

    test "keeps the input image, so scan/2 still sees what the host holds", %{
      motor: m,
      running: s
    } do
      # A configuration copies its inputs in on every scan, so after a restart its instance
      # sees `start` still held; the sugar must agree (docs/organisation.md §4.6).
      assert {%{"motor" => 1, "speed_sp" => 900}, _} =
               Runtime.scan(m, Runtime.restart(m, s, :cold))
    end

    # M6-2 (decision 266): a program that marks nothing keeps nothing warm; what a warm
    # restart keeps of a marked one is retain_test.exs's.
    test "a program with no `retain` restarts warm as it restarts cold", %{motor: m, running: s} do
      assert Runtime.restart(m, s, :warm) == Runtime.restart(m, s, :cold)
    end

    test "raises for another mode, or a state that is not this program's", %{motor: m, running: s} do
      raises("restart takes :cold or :warm, got: :hot", fn -> Runtime.restart(m, s, :hot) end)
      {:ok, pump} = Logex.compile(@motor, name: "pump")

      raises("this state is an instance of `motor`, not of `pump`", fn ->
        Runtime.restart(pump, s, :cold)
      end)

      raises("expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: nil", fn ->
        Runtime.restart(m, opaque(nil), :cold)
      end)

      raises("state.now must be a non-negative integer of milliseconds, got: nil", fn ->
        Runtime.restart(m, %{s | now: nil}, :cold)
      end)
    end
  end

  # M2-4: outside a configuration, a var_external is a tag of its own at 0, which its host
  # cannot set: exactly a one-instance configuration whose global is unlocated, with no
  # initial value, that no other instance uses (docs/organisation.md §4.10, M2-4).
  describe "a var_external run alone (M2-4)" do
    setup do
      {:ok, alarm} =
        Logex.compile(
          "var_input trip bool\nvar_output lamp bool\nvar_external estop bool\n" <>
            "var_external count dint\nxic trip otl estop\nxic estop ote lamp\n" <>
            "xic trip move 3 count",
          name: "alarm"
        )

      %{alarm: alarm}
    end

    test "starts at 0, as its own tag, and keeps what logic writes", %{alarm: a} do
      state = Runtime.instance(a)
      assert state.env == %{"trip" => 0, "lamp" => 0, "estop" => 0, "count" => 0}
      {_, state} = Runtime.scan(a, Runtime.put_inputs(a, state, %{"trip" => 1}), 10)
      {outputs, state} = Runtime.scan(a, Runtime.put_inputs(a, state, %{"trip" => 0}), 10)
      assert outputs == %{"lamp" => 1}
      assert %{"estop" => 1, "count" => 3} = state.env
    end

    test "is no input: its host cannot set it", %{alarm: a} do
      state = Runtime.instance(a)

      raises(
        "input `count` is a var_external (declared on line 4), not a var_input: only a " <>
          "var_input is set from outside\n" <>
          "input `estop` is a var_external (declared on line 3), not a var_input: only a " <>
          "var_input is set from outside",
        fn -> Runtime.put_inputs(a, state, %{"estop" => 1, "count" => 2}) end
      )

      raises(
        "input `estop` is a var_external (declared on line 3), not a var_input: only a " <>
          "var_input is set from outside",
        fn -> Runtime.call(a, state, %{"estop" => 0}, %Scan{now: 0, first: true}) end
      )
    end

    test "restart/3 puts it back at 0, keeping only the var_inputs", %{alarm: a} do
      state = Runtime.put_inputs(a, Runtime.instance(a), %{"trip" => 1})
      {_, state} = Runtime.scan(a, state, 10)
      assert %{"estop" => 1, "count" => 3} = state.env

      assert Runtime.restart(a, state, :cold).env ==
               %{"trip" => 1, "lamp" => 0, "estop" => 0, "count" => 0}
    end
  end

  describe "a timer in an instance (M1-6)" do
    @timed """
    var_input go bool
    var_input sp dint
    var_output done bool
    var t1 ton

    xic go move sp t1.pre
    xic t1.dn ote done
    """

    setup do
      {:ok, timed} = Logex.compile(@timed, name: "timed")
      %{timed: timed}
    end

    test "is a map of its members in state.env, every key a string, and never an output", %{
      timed: p
    } do
      state = Runtime.instance(p)

      assert state.env["t1"] ==
               %{"pre" => 0, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => 0}

      assert {%{"done" => 0}, _} = Runtime.scan(p, state)
    end

    test "restart puts it back at its initial state, and keeps the input image", %{timed: p} do
      state = Runtime.put_inputs(p, Runtime.instance(p), %{"go" => 1, "sp" => 700})
      {_, state} = Runtime.scan(p, state)
      assert %{"pre" => 700} = state.env["t1"]
      restarted = Runtime.restart(p, state, :cold)
      assert %{"pre" => 0} = restarted.env["t1"]
      assert %{"go" => 1, "sp" => 700} = restarted.env
    end

    test "a member is not an input: the host sets none, nor the instance whole", %{timed: p} do
      state = Runtime.instance(p)

      raises(
        "input `t1.dn` names a member of `t1`, a ton: only a var_input is set from outside",
        fn ->
          Runtime.put_inputs(p, state, %{"t1.dn" => 1})
        end
      )

      raises(
        "input `t1` is a var (declared on line 4), not a var_input: " <>
          "only a var_input is set from outside",
        fn -> Runtime.put_inputs(p, state, %{"t1" => 1}) end
      )

      raises("input `zz.dn` is not declared: the var_inputs are `go`, `sp`", fn ->
        Runtime.put_inputs(p, state, %{"zz.dn" => 1})
      end)

      raises(
        ~s|input "t1.1x" reaches into `t1`, a ton: only a var_input is set from outside|,
        fn ->
          Runtime.call(p, state, %{"t1.1x" => 1}, %Scan{now: 0, first: true})
        end
      )

      # Called a member only where the compiler would take it for one: `last` is internal.
      for key <- ~w(t1.last t1.zz t1.dn.x t1.DN) do
        raises(
          "input `#{key}` reaches into `t1`, a ton: only a var_input is set from outside",
          fn -> Runtime.put_inputs(p, state, %{key => 1}) end
        )
      end

      raises(
        "input `t1.pre` names a member of `t1`, a ton: only a var_input is set from outside",
        fn -> Runtime.put_inputs(p, state, %{"t1.pre" => 1}) end
      )

      raises(~s|input "go." is not declared — did you mean `go`?|, fn ->
        Runtime.put_inputs(p, state, %{"go." => 1})
      end)
    end
  end

  describe "Logex.FbType (M1-6)" do
    alias Logex.FbType
    alias Logex.FbType.Member

    test "the ton's members, and which a program may name and write" do
      ton = FbType.ton()
      assert Enum.map(ton.members, & &1.name) == ~w(pre acc dn tt en last)
      assert Enum.map(FbType.public(ton), & &1.name) == ~w(pre acc dn tt en)
      assert Enum.map(FbType.writable(ton), & &1.name) == ~w(pre acc)
      assert {:ok, %Member{name: "dn", type: :bool, role: :output}} = FbType.member(ton, "dn")
      assert FbType.member(ton, "last") == :error
      assert FbType.member(ton, "DN") == :error
      assert FbType.builtin("TON") == ton
      assert FbType.builtin("tonr") == nil

      assert FbType.builtins() == %{
               "ton" => ton,
               "tof" => FbType.tof(),
               "tp" => FbType.tp(),
               "rto" => FbType.rto(),
               "ctu" => FbType.ctu(),
               "ctd" => FbType.ctd(),
               "ctud" => FbType.ctud(),
               # M5-5: IEC's typed counters (decision 158), and the dint's words, each the
               # very type its plain word gives (decision 163).
               "ctu_int" => FbType.ctu_int(),
               "ctu_lint" => FbType.ctu_lint(),
               "ctu_udint" => FbType.ctu_udint(),
               "ctu_ulint" => FbType.ctu_ulint(),
               "ctd_int" => FbType.ctd_int(),
               "ctd_lint" => FbType.ctd_lint(),
               "ctd_udint" => FbType.ctd_udint(),
               "ctd_ulint" => FbType.ctd_ulint(),
               "ctud_int" => FbType.ctud_int(),
               "ctud_lint" => FbType.ctud_lint(),
               "ctud_udint" => FbType.ctud_udint(),
               "ctud_ulint" => FbType.ctud_ulint(),
               "ctu_dint" => FbType.ctu(),
               "ctd_dint" => FbType.ctd(),
               "ctud_dint" => FbType.ctud(),
               # M5-6: the long timers (decision 158).
               "ton_ltime" => FbType.ton_ltime(),
               "tof_ltime" => FbType.tof_ltime(),
               "tp_ltime" => FbType.tp_ltime(),
               "rto_ltime" => FbType.rto_ltime()
             }
    end

    # M5-6 (decision 158): each long timer is its kind's members with `pre` and `acc` lint
    # nanoseconds, named by its word, and its kind's rules under its `family`, its
    # `counts` a lint and a millisecond adding 1,000,000 ns to it, where a plain timer's
    # `counts` is a dint and a millisecond adds 1.
    test "the long timers' members and rules, each its kind's but for its type and unit" do
      for kind <- ~w(ton tof tp rto) do
        plain = FbType.builtin(kind)
        long = FbType.builtin("#{kind}_ltime")
        assert long.name == "#{kind}_ltime"
        assert Enum.map(long.members, & &1.name) == Enum.map(plain.members, & &1.name)
        assert Enum.map(long.members, & &1.role) == Enum.map(plain.members, & &1.role)
        assert Enum.map(long.members, & &1.write) == Enum.map(plain.members, & &1.write)

        for {one, other} <- Enum.zip(long.members, plain.members) do
          assert one.type == if(one.name in ~w(pre acc), do: :lint, else: other.type)
        end

        assert Map.drop(FbType.rules(long), [:counts, :per_ms]) ==
                 Map.drop(FbType.rules(plain), [:counts, :per_ms])

        assert {FbType.rules(long).counts, FbType.rules(long).per_ms} == {:lint, 1_000_000}
        assert {FbType.rules(plain).counts, FbType.rules(plain).per_ms} == {:dint, 1}
        assert FbType.family(long) == kind
        assert FbType.initial(long) == FbType.initial(plain)
        refute long == plain
      end

      assert FbType.rules(FbType.ctu()).per_ms == nil
      assert FbType.rules(FbType.ctu_lint()).per_ms == nil
      assert FbType.runners() == [:ctd, :ctu, :rto, :tof, :ton, :tp]
    end

    # M5-5 (decision 158): each typed counter is its kind's members with `pv` and `cv` of
    # its type, named by its word, and its kind's rules under its `family`, so the one
    # instruction of its kind runs it.
    test "the typed counters' members and rules, each its kind's but for its type" do
      for kind <- ~w(ctu ctd ctud), count <- ~w(int lint udint ulint)a do
        plain = FbType.builtin(kind)
        typed = FbType.builtin("#{kind}_#{count}")
        assert typed.name == "#{kind}_#{count}"
        assert Enum.map(typed.members, & &1.name) == Enum.map(plain.members, & &1.name)
        assert Enum.map(typed.members, & &1.role) == Enum.map(plain.members, & &1.role)
        assert Enum.map(typed.members, & &1.write) == Enum.map(plain.members, & &1.write)

        for member <- typed.members,
            do: assert(member.type == if(member.name in ~w(pv cv), do: count, else: :bool))

        assert Map.delete(FbType.rules(typed), :counts) ==
                 Map.delete(FbType.rules(plain), :counts)

        assert {FbType.rules(typed).counts, FbType.rules(plain).counts} == {count, :dint}
        assert FbType.family(typed) == kind
        assert FbType.initial(typed) == FbType.initial(plain)
        refute typed == plain
      end

      assert FbType.family(FbType.ton()) == "ton"
      assert FbType.family(FbType.ctu()) == "ctu"
      assert FbType.rules(FbType.ctu_int()).family == "ctu"
      # M5-6: a timer's `counts` is the type of its `pre` and `acc`.
      assert FbType.rules(FbType.ton()).counts == :dint
    end

    # M3-2: the other timers keep the ton's members (decision 68), each its own type.
    test "the other timers' members, and which a program may name and write" do
      for {type, times} <- [{FbType.tof(), "tt"}, {FbType.tp(), "tt"}] do
        assert Enum.map(type.members, & &1.name) == ~w(pre acc dn tt en last)
        assert Enum.map(FbType.public(type), & &1.name) == ~w(pre acc dn tt en)
        assert Enum.map(FbType.writable(type), & &1.name) == ~w(pre acc)
        assert FbType.builtin(String.upcase(type.name)) == type
        assert FbType.initial(type) == FbType.initial(FbType.ton())
        assert %{kind: :timer, preset: "pre", done: "dn", times: ^times} = FbType.rules(type)
        refute type == FbType.ton()
      end
    end

    # M3-1: IEC's pins lowercased (decision 68), and the inputs only written (decision 86).
    test "the counters' members, and which a program may name and write" do
      for {type, members, writable} <- [
            {FbType.ctu(), ~w(cu r pv q cv ov), ~w(r pv)},
            {FbType.ctd(), ~w(cd ld pv q cv un), ~w(ld pv)},
            {FbType.ctud(), ~w(cu cd r ld pv qu qd cv ov un), ~w(r ld pv)}
          ] do
        assert Enum.map(type.members, & &1.name) == members
        assert Enum.map(FbType.public(type), & &1.name) == members
        assert Enum.map(FbType.writable(type), & &1.name) == writable
        assert FbType.builtin(String.upcase(type.name)) == type
        assert FbType.initial(type) == Map.new(members, &{&1, 0})
      end

      assert FbType.rules(FbType.ctud()).runs == %{ctu: {"cu", "qu"}, ctd: {"cd", "qd"}}
      assert FbType.runners() == [:ctd, :ctu, :rto, :tof, :ton, :tp]

      # An rto adds its reset input, which logic writes (decision 90).
      rto = FbType.rto()
      assert Enum.map(rto.members, & &1.name) == ~w(pre acc dn tt en r last)
      assert Enum.map(FbType.writable(rto), & &1.name) == ~w(pre acc r)
      assert {:ok, %Member{type: :bool, role: :input}} = FbType.member(rto, "r")
      assert FbType.builtin("RTO") == rto
      assert %{kind: :timer, times: "en", forecast: :retentive} = FbType.rules(rto)
      assert FbType.initial(rto) == Map.put(FbType.initial(FbType.ton()), "r", 0)
    end

    test "a new instance starts where its type says, overridden member by member, and " <>
           "nested" do
      ton = FbType.ton()
      base = %{"pre" => 0, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => 0}
      assert FbType.initial(ton) == base
      assert FbType.initial(ton, %{"pre" => 50}) == %{base | "pre" => 50}

      outer = %FbType{
        name: "outer",
        members: [
          %Member{name: "t", type: ton, role: :output, initial: %{"pre" => 9}},
          %Member{name: "n", type: :dint, role: :output, initial: 7}
        ]
      }

      assert FbType.initial(outer) == %{"t" => %{base | "pre" => 9}, "n" => 7}
    end
  end

  describe "an instance's one-shot block list (OE-1)" do
    @ons "var_input go bool\nvar_output pulse bool\nvar s1 bool\nxic go ons s1 ote pulse"

    # Only Logex.Edit's switch sets it (edit_test.exs); here it is set by hand, after a
    # first scan, to see what the runtime does with it.
    setup do
      {:ok, p} = Logex.compile(@ons, name: "o")

      {%{"pulse" => 0}, running} =
        Runtime.call(p, Runtime.instance(p), %{}, %Scan{now: 0, first: true})

      %{ons: p, blocked: %{running | ons_blocked: ["s1"]}}
    end

    test "blocks each ons it names for one scan, which still writes the storage bit", %{
      ons: p,
      blocked: b
    } do
      # A real edge, blocked.
      {%{"pulse" => 0}, s} = Runtime.call(p, b, %{"go" => 1}, %Scan{now: 10, first: false})
      assert s.ons_blocked == [] and s.env["s1"] == 1
      # The bit was written, so `go` held is no edge; and the next edge fires.
      {%{"pulse" => 0}, s} = Runtime.call(p, s, %{}, %Scan{now: 20, first: false})
      {%{"pulse" => 0}, s} = Runtime.call(p, s, %{"go" => 0}, %Scan{now: 30, first: false})
      assert {%{"pulse" => 1}, _} = Runtime.call(p, s, %{"go" => 1}, %Scan{now: 40, first: false})
    end

    test "an ons it does not name fires on a real edge", %{ons: p, blocked: b} do
      other = %{b | ons_blocked: ["s9", "pulse"]}

      assert {%{"pulse" => 1}, _} =
               Runtime.call(p, other, %{"go" => 1}, %Scan{now: 10, first: false})
    end

    test "put_inputs/3 keeps it, and scan/2 and scan/3 use it, as call/4 does", %{
      ons: p,
      blocked: b
    } do
      s = Runtime.put_inputs(p, b, %{"go" => 1})
      assert s.ons_blocked == ["s1"]
      assert {%{"pulse" => 0}, %Instance{ons_blocked: []}} = Runtime.scan(p, s, 10)
      assert {%{"pulse" => 0}, %Instance{ons_blocked: []}} = Runtime.scan(p, s)
      assert {%{"pulse" => 1}, _} = Runtime.scan(p, %{s | ons_blocked: []})
    end

    test "restart/3 empties it", %{ons: p, blocked: b} do
      assert %Instance{ons_blocked: [], first: true} = Runtime.restart(p, b, :cold)
    end

    test "a host fills in no scan's list, not even the instance's own", %{ons: p, blocked: b} do
      raises(
        "scan.ons_blocked is the runtime's, taken from the instance: " <>
          ~s|a host leaves it out, got: ["s1"]|,
        fn -> Runtime.call(p, b, %{}, %Scan{now: 10, first: false, ons_blocked: ["s1"]}) end
      )

      assert {_, _} = Runtime.call(p, b, %{}, %Scan{now: 10, first: false, ons_blocked: []})
    end
  end

  describe "an instance's `switched` (OE-1)" do
    # Only Logex.Edit's switch sets it (edit_test.exs); here it is set by hand, to see what
    # the runtime does with it.
    setup %{motor: m, state: s} do
      {_, running} = Runtime.scan(m, s)
      %{switched: %{running | switched: true}}
    end

    test "a new instance has none, and a scan clears it", %{motor: m, switched: s} do
      assert %Instance{switched: false} = Runtime.instance(m)
      assert {_, %Instance{switched: false}} = Runtime.scan(m, s, 10)

      assert {_, %Instance{switched: false}} =
               Runtime.call(m, s, %{}, %Scan{now: 10, first: false})
    end

    test "put_inputs/3 and restart/3 keep it, as neither is a scan", %{motor: m, switched: s} do
      assert %Instance{switched: true} = Runtime.put_inputs(m, s, %{"start" => 1})
      assert %Instance{switched: true, first: true} = Runtime.restart(m, s, :cold)
    end
  end

  describe "a resource's host contract (M2-1)" do
    alias Logex.Configuration
    alias Logex.Configuration.{Connection, Global, Instance}

    # The motor, one task-less instance: its two bools wired to input points, its dint to
    # an unlocated global, its outputs to an output point and an unlocated dint.
    defp plant(motor),
      do:
        Configuration.new!(
          name: "plant",
          programs: [motor],
          tasks: [%Configuration.Task{name: "fast", interval: 10, priority: 0}],
          globals: [
            %Global{name: "pb_start", type: :bool, at: "panel.i.0"},
            %Global{name: "pb_stop", type: :bool, at: "panel.i.1"},
            %Global{name: "sp", type: :dint, at: "drive.i.0"},
            %Global{name: "k", type: :bool, at: "panel.q.0"},
            %Global{name: "speed", type: :dint}
          ],
          instances: [%Instance{name: "m1", type: "motor", task: "fast"}],
          connections: [
            %Connection{instance: "m1", member: "start", to: "pb_start"},
            %Connection{instance: "m1", member: "stop", to: "pb_stop"},
            %Connection{instance: "m1", member: "sp_in", to: "sp"},
            %Connection{instance: "m1", member: "motor", to: "k"},
            %Connection{instance: "m1", member: "speed_sp", to: "speed"}
          ]
        )

    test "start/1 takes a configuration, checked again", %{motor: motor} do
      raises(
        "expected a %Logex.Configuration{} from Logex.Configuration.new!/1, got: 5",
        fn -> Runtime.start(opaque(5)) end
      )

      config = %{plant(motor) | instances: [], connections: []}

      raises("this configuration declares no `program`: it would run nothing", fn ->
        Runtime.start(config)
      end)
    end

    test "every call takes a runtime from start/1, checked first", %{motor: motor} do
      message = "expected a %Logex.Runtime{} from Logex.Runtime.start/1, got: 5"
      raises(message, fn -> Runtime.cycle(opaque(5), -1, []) end)
      raises(message, fn -> Runtime.next_due_in(opaque(5)) end)
      raises(message, fn -> Runtime.overlaps(opaque(5)) end)
      raises(message, fn -> Runtime.get!(opaque(5), opaque(5)) end)
      raises(message, fn -> Runtime.get(opaque(5), "m1") end)
      error = assert_raise ArgumentError, fn -> Runtime.cycle(opaque(plant(motor)), 0, %{}) end

      assert "expected a %Logex.Runtime{} from Logex.Runtime.start/1, got: %Logex.Configuration{" <>
               _ = error.message
    end

    test "cycle/3 takes elapsed time, then inputs", %{motor: motor} do
      runtime = Runtime.start(plant(motor))

      for elapsed <- [-1, 1.5, nil],
          do:
            raises(
              "elapsed_ms must be a non-negative integer of milliseconds, got: #{inspect(elapsed)}",
              fn -> Runtime.cycle(runtime, opaque(elapsed), []) end
            )

      # A struct is a map, but no input image: it is refused as a list is.
      for inputs <- [[], %Scan{now: 0, first: true}],
          do:
            raises(
              ~s|inputs must be a map of input-point names to values, as in | <>
                ~s|%{"pb_start_1" => 1}, got: #{inspect(inputs)}|,
              fn -> Runtime.cycle(runtime, 0, opaque(inputs)) end
            )
    end

    test "only an input point is set, with a value that fits it, every problem in one raise, " <>
           "in key order",
         %{motor: motor} do
      runtime = Runtime.start(plant(motor))

      inputs = %{
        5 => 1,
        "k" => 1,
        "speed" => 1,
        "m1.start" => 1,
        "pb_strat" => 1,
        "zz" => 0,
        "pb_start" => 2,
        "sp" => 1.5,
        "pb_stop" => 1
      }

      raises(
        Enum.join(
          [
            ~s|input 5 is not a point name: inputs are keyed by input-point name, as a string, | <>
              ~s|as in %{"pb_start_1" => 1}|,
            "input `k` is an output point (at `panel.q.0`), not an input point: only an input " <>
              "point is set from outside",
            "input `m1.start` reaches into the program instance `m1`: only an input point is " <>
              "set from outside",
            "input `pb_start` is a bool: only 0 or 1 fit, found 2",
            "input `pb_strat` is not an input point — did you mean `pb_start`?",
            "input `sp` is a dint: its value must be an integer, found 1.5",
            "input `speed` is a global with no location, not an input point: only an input " <>
              "point is set from outside",
            "input `zz` is not an input point: the input points are `pb_start`, `pb_stop` and `sp`"
          ],
          "\n"
        ),
        fn -> Runtime.cycle(runtime, 0, inputs) end
      )

      raises("input `sp` is a dint: 3000000000 is outside -2147483648 to 2147483647", fn ->
        Runtime.cycle(runtime, 0, %{"sp" => 3_000_000_000})
      end)

      no_points =
        Configuration.new!(
          name: "plant",
          programs: [motor],
          instances: [%Instance{name: "m1", type: "motor"}],
          connections:
            for(m <- ~w(start stop sp_in), do: %Connection{instance: "m1", member: m, to: 0})
        )

      raises("input `x` is not an input point: this configuration has no input point", fn ->
        Runtime.cycle(Runtime.start(no_points), 0, %{"x" => 1})
      end)
    end

    test "get/2 reads a global, a tag or a public member, and refuses anything else" do
      timed =
        String.replace(@motor, "var fault bool\n", "var fault bool\nvar t1 ton\n") <>
          "xic motor ton t1 100\n"

      {:ok, timed} = Logex.compile(timed, name: "motor")
      runtime = Runtime.start(plant(timed))
      {runtime, _outputs, _events} = Runtime.cycle(runtime, 0, %{"pb_start" => 1, "sp" => 7})

      assert Runtime.get!(runtime, "pb_start") == 1
      assert Runtime.get!(runtime, "speed") == 7
      assert Runtime.get!(runtime, "m1.sp_in") == 7
      assert Runtime.get!(runtime, "m1.motor") == 1
      assert Runtime.get!(runtime, "m1.fault") == 0
      assert Runtime.get!(runtime, "m1.t1.en") == 1
      assert Runtime.get!(runtime, "m1.t1.pre") == 100

      path =
        ~s|is not an access path: a global, or a program instance, its tag and the members | <>
          ~s|below it, joined by `.`, as in "m1.t1.acc"|

      for {bad, message} <- [
            {5, "5 " <> path},
            {"m1..x", ~s|"m1..x" | <> path},
            {"", ~s|"" | <> path},
            {"m1 t1", ~s|"m1 t1" | <> path},
            {"zz", "`zz` is neither a global nor a program instance"},
            {"pb_strat",
             "`pb_strat` is neither a global nor a program instance — did you mean " <>
               "`pb_start`?"},
            {"m11", "`m11` is neither a global nor a program instance — did you mean `m1`?"},
            {"k.x", "`k.x` goes too deep: `k` is a bool global, which has no members"},
            {"m1",
             "`m1` is a program instance of `motor`: an access path names one of its " <>
               "tags, as in `m1.fault`"},
            {"m1.strat",
             "`m1` is a program instance of `motor`, which declares no `strat` — did you " <>
               "mean `start`?"},
            {"m1.fault.x",
             "`m1.fault.x` goes too deep: `m1.fault` is a bool, which has no members"},
            {"m1.t1",
             "`m1.t1` is a ton: an access path names one of its members, as in " <>
               "`m1.t1.acc`"},
            {"m1.t1.last",
             "`m1.t1.last` is internal to `m1.t1`: an access path reads only its public " <>
               "members, `pre`, `acc`, `dn`, `tt` and `en`"},
            {"m1.t1.zz",
             "`m1.t1.zz` is not a member of `m1.t1`, a ton: its members are " <>
               "`pre`, `acc`, `dn`, `tt` and `en`"},
            {"m1.t1.Acc",
             "`m1.t1.Acc` is not a member of `m1.t1`, a ton — did you mean " <>
               "`m1.t1.acc`? (members are case-sensitive)"},
            {"m1.t1.acc.x",
             "`m1.t1.acc.x` goes too deep: `m1.t1.acc` is a dint, which has no " <>
               "members"}
          ],
          do: raises(message, fn -> Runtime.get!(runtime, opaque(bad)) end)
    end

    # Decision 41: get/2 gives what get!/2 reads as {:ok, value}, and the reason get!/2
    # raises as {:error, reason} for any string; a path that is not a string is the
    # host's mistake, raised by both.
    test "get/2 gives {:ok, value} or {:error, reason}, the reason get!/2 raises" do
      timed =
        String.replace(@motor, "var fault bool\n", "var fault bool\nvar t1 ton\n") <>
          "xic motor ton t1 100\n"

      {:ok, timed} = Logex.compile(timed, name: "motor")
      runtime = Runtime.start(plant(timed))
      {runtime, _outputs, _events} = Runtime.cycle(runtime, 0, %{"pb_start" => 1, "sp" => 7})

      for {path, value} <- [{"pb_start", 1}, {"m1.sp_in", 7}, {"m1.t1.pre", 100}],
          do: assert(Runtime.get(runtime, opaque(path)) == {:ok, value})

      for bad <- ["m1..x", "", "zz", "m1", "m1.t1.last", "m1.t1.acc.x"] do
        error = assert_raise ArgumentError, fn -> Runtime.get!(runtime, opaque(bad)) end
        assert Runtime.get(runtime, opaque(bad)) == {:error, error.message}
      end

      raises(
        ~s|5 is not an access path: a global, or a program instance, its tag and the | <>
          ~s|members below it, joined by `.`, as in "m1.t1.acc"|,
        fn -> Runtime.get(runtime, opaque(5)) end
      )
    end
  end

  describe "a name that is no input point and no global" do
    alias Logex.Configuration
    alias Logex.Configuration.{Connection, Global, Instance}

    defp named_plant(motor, name),
      do:
        Configuration.new!(
          name: name,
          programs: [motor],
          tasks: [%Configuration.Task{name: "fast", interval: 10, priority: 0}],
          globals: [%Global{name: "pb", type: :bool, at: "panel.i.0"}],
          instances: [%Instance{name: "m1", type: "motor", task: "fast"}],
          connections:
            for(m <- ~w(start stop sp_in), do: %Connection{instance: "m1", member: m, to: 0})
        )

    # Tasks, globals and program instances share one namespace, and the configuration has
    # a name: a key or a path that names one of them is told which it is.
    test "is told what it names: a program instance, a task, or the configuration", %{
      motor: motor
    } do
      runtime = Runtime.start(named_plant(motor, "plant"))
      outside = "not an input point: only an input point is set from outside"

      for {key, message} <- [
            {"m1", "input `m1` is a program instance of `motor`, " <> outside},
            {"fast", "input `fast` is a task, " <> outside},
            {"plant", "input `plant` is the configuration's name, " <> outside}
          ],
          do: raises(message, fn -> Runtime.cycle(runtime, 0, %{key => 1}) end)

      raises(
        "`fast` is a task, not a global or a program instance: an access path starts at one " <>
          "of those, and overlaps/1 reads a task's overlap count",
        fn -> Runtime.get!(runtime, "fast") end
      )

      raises(
        "`plant` is the configuration's name, which an access path leaves out: it starts at " <>
          "a global or a program instance",
        fn -> Runtime.get!(runtime, "plant") end
      )
    end

    # The configuration's name is outside the namespace, so a task may share it: the name
    # is then the task's.
    test "a task that shares the configuration's name is the task", %{motor: motor} do
      runtime = Runtime.start(named_plant(motor, "fast"))

      raises(
        "input `fast` is a task, not an input point: only an input point is set from outside",
        fn -> Runtime.cycle(runtime, 0, %{"fast" => 1}) end
      )

      raises(
        "`fast` is a task, not a global or a program instance: an access path starts at one " <>
          "of those, and overlaps/1 reads a task's overlap count",
        fn -> Runtime.get!(runtime, "fast") end
      )
    end

    # The input points are listed once, on the first line that needs them.
    test "a refusal lists the input points once", %{motor: motor} do
      runtime = Runtime.start(named_plant(motor, "plant"))

      raises(
        "input `aa` is not an input point: the input points are `pb`\n" <>
          "input `zz` is not an input point",
        fn -> Runtime.cycle(runtime, 0, %{"zz" => 1, "aa" => 1}) end
      )
    end

    # A map of 32 keys or fewer iterates in key order, so only more keys show whether the
    # lines are sorted.
    test "key order holds past 32 keys, the input points listed once", %{motor: motor} do
      runtime = Runtime.start(named_plant(motor, "plant"))
      names = for i <- 1..40, do: "wrong_#{String.pad_leading(Integer.to_string(i), 2, "0")}"

      raises(
        Enum.join(
          [
            "input `wrong_01` is not an input point: the input points are `pb`"
            | for(name <- tl(names), do: "input `#{name}` is not an input point")
          ],
          "\n"
        ),
        fn -> Runtime.cycle(runtime, 0, Map.new(names, &{&1, 1})) end
      )
    end

    # n wrong keys against n input points: the message grows with n, not with n * n.
    test "a refusal of many keys grows linearly in its size", %{motor: motor} do
      bytes = fn n ->
        config =
          Configuration.new!(
            name: "plant",
            programs: [motor],
            globals: for(i <- 1..n, do: %Global{name: "pt#{i}", type: :bool, at: "io.i.#{i}"}),
            instances: [%Instance{name: "m1", type: "motor"}],
            connections:
              for(m <- ~w(start stop sp_in), do: %Connection{instance: "m1", member: m, to: 0})
          )

        runtime = Runtime.start(config)
        inputs = Map.new(1..n, &{"wrong_#{&1}", 1})
        error = assert_raise ArgumentError, fn -> Runtime.cycle(runtime, 0, inputs) end
        byte_size(error.message)
      end

      ratio = bytes.(400) / bytes.(100)
      assert ratio < 6, "4x the keys made a message #{Float.round(ratio, 1)}x the size"
    end
  end

  describe "a resource's host contract (M2-1), the rest" do
    alias Logex.Configuration
    alias Logex.Configuration.{Connection, Global, Instance}

    test "restart/2 takes a runtime, then :cold or :warm", %{motor: motor} do
      config =
        Configuration.new!(
          name: "plant",
          programs: [motor],
          instances: [%Instance{name: "m1", type: "motor"}],
          connections:
            for(m <- ~w(start stop sp_in), do: %Connection{instance: "m1", member: m, to: 0})
        )

      runtime = Runtime.start(config)

      raises("expected a %Logex.Runtime{} from Logex.Runtime.start/1, got: 5", fn ->
        Runtime.restart(opaque(5), :hot)
      end)

      for mode <- [:hot, nil, "cold"],
          do:
            raises("restart takes :cold or :warm, got: #{inspect(mode)}", fn ->
              Runtime.restart(runtime, opaque(mode))
            end)

      assert %Runtime{} = Runtime.restart(runtime, :warm)
    end
  end

  describe "get/2 of an instance whole" do
    # A program may declare no tag at all, and then there is no tag to give as an example.
    test "names one of its tags, or says it declares none" do
      {:ok, empty} = Logex.compile("", name: "empty")

      config =
        Logex.Configuration.new!(
          name: "plant",
          programs: [empty],
          instances: [%Logex.Configuration.Instance{name: "e", type: "empty"}]
        )

      raises(
        "`e` is a program instance of `empty`: an access path names one of its tags, and it " <>
          "declares none",
        fn -> Runtime.get!(Runtime.start(config), "e") end
      )
    end
  end

  describe "the public surface (B5)" do
    # Decision 514 (RV-20): the host contract is `Logex`, `Logex.Runtime`, `Logex.Edit`,
    # `Logex.Configuration` and `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and
    # `Logex.Tag.new!/5`; every other documented module of lib/ says in one text, the same
    # everywhere, that it takes logex's own data unguarded and names the contract.
    # Read from every module the application holds, its moduledoc as compiled. Inside the
    # contract too, decision 523's, taken as built (RV-20's readings):
    # the configuration's elements, `Logex.Configuration`'s own data which its `new!/1`
    # checks; `Logex.IO.Point`, what `Logex.IO`'s behaviour hands an adapter; and the
    # host's tools README's examples call, each of which refuses a host's mistake with a
    # pinned message, `Logex.IO.Sim` and the runner's clocks.
    @contract [
      Logex,
      Logex.Runtime,
      Logex.Edit,
      Logex.Configuration,
      Logex.Configuration.Edit,
      Logex.Runner,
      Logex.IO,
      Logex.Tag
    ]

    @decided [
      Logex.Configuration.Task,
      Logex.Configuration.Global,
      Logex.Configuration.Instance,
      Logex.Configuration.Connection,
      Logex.IO.Point,
      Logex.IO.Sim,
      Logex.Runner.Clock,
      Logex.Runner.Clock.Manual,
      Logex.Runner.Clock.Monotonic
    ]

    @outside "This module is outside the host contract. It takes the data of logex and " <>
               "does not check it. Other data can raise an exception, as in any Elixir " <>
               "code. The entry points for a host are `Logex`, `Logex.Runtime`, " <>
               "`Logex.Edit`, `Logex.Configuration`, `Logex.Configuration.Edit`, " <>
               "`Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`."

    # Decisions 513, 518 and 520 (RV-20) are documents: the cost an accept pays over a
    # large array, in each of the three accepts' docs; decision 500's two readings no
    # longer provisional, in the runner's moduledoc; and a compile's own process and the
    # cost a compile's refusal leaves, in `Logex`'s and the configuration's.
    test "the docs decisions 513, 518 and 520 owe say what they decided" do
      doc = fn module, name, arity ->
        {:docs_v1, _, :elixir, _, _, _, docs} = Code.fetch_docs(module)
        [text] = for {{:function, ^name, ^arity}, _, _, %{"en" => text}, _} <- docs, do: text
        String.replace(text, ~r/\s+/, " ")
      end

      moduledoc = fn module ->
        {:docs_v1, _, :elixir, _, %{"en" => text}, _, _} = Code.fetch_docs(module)
        String.replace(text, ~r/\s+/, " ")
      end

      for {module, arity, heading} <- [
            {Logex.Edit, 3, "**Its cost.** An accept walks what both programs write."},
            {Logex.Configuration.Edit, 3,
             "**Its cost.** An accept plans each program type 1 time, and walks what both"},
            {Logex.Runner, 2,
             "**Its cost.** It is the cost of `Logex.Configuration.Edit.accept/3`."}
          ] do
        assert doc.(module, :accept, arity) =~ heading
        assert doc.(module, :accept, arity) =~ "`var lane_t ton[4096]` with 40 such rungs"
      end

      assert moduledoc.(Logex.Runner) =~
               "A trip notice that comes in this time changes nothing, because the runner is " <>
                 "tripped already."

      refute moduledoc.(Logex.Runner) =~ "The readings no decision has taken yet"

      assert moduledoc.(Logex) =~
               "## A separate process for each compile Each of the 3 functions runs the compile " <>
                 "in a new process"

      assert doc.(Logex, :compile, 2) =~
               "## Cost A compile grows linearly in the length of its text"

      assert doc.(Logex.Configuration, :compile, 3) =~
               "## Cost A compile grows linearly in the length of its text"
    end

    # DOC-1's close (decision 596): `Logex.IO.Point` says that it is inside the host
    # contract (decision 523), where no sentence put it inside or outside.
    test "Logex.IO.Point's moduledoc puts it inside the host contract" do
      {:docs_v1, _, :elixir, _, %{"en" => doc}, _, _} = Code.fetch_docs(Logex.IO.Point)

      assert String.replace(doc, ~r/\s+/, " ") =~
               "This struct is inside the host contract. `Logex.IO` gives it to an adapter."
    end

    test "every documented module outside the host contract says so, and none inside it" do
      documented =
        for module <- Application.spec(:logex, :modules),
            {:docs_v1, _, :elixir, _, %{"en" => doc}, _, _} <- [Code.fetch_docs(module)],
            do: {module, String.replace(doc, ~r/\s+/, " ")}

      inside = @contract ++ @decided

      assert Enum.sort(for {module, _doc} <- documented, module not in inside, do: module) ==
               Enum.sort([
                 Logex.Compiler,
                 Logex.Configuration.Text,
                 Logex.Declarations,
                 Logex.Diagnostic,
                 Logex.Fault,
                 Logex.FbType,
                 Logex.FbType.Member,
                 Logex.Instance,
                 Logex.Lexer,
                 Logex.Parser,
                 Logex.Printer,
                 Logex.Program,
                 Logex.Scan,
                 Logex.Walk,
                 Logex.Warnings
               ])

      for {module, doc} <- documented do
        assert String.contains?(doc, @outside) == module not in inside,
               "#{inspect(module)}'s moduledoc and the host contract (decision 514)"
      end

      assert Enum.all?(inside, &(&1 in Enum.map(documented, fn {module, _doc} -> module end)))
    end

    # Decision 515 (c) (RV-24): typespecs on the host contract, which Dialyzer reads
    # (`scripts/dialyzer.sh`, the gate's fifth step and CI's). Every public function of a
    # module inside the contract has a spec, but a callback of a behaviour the module
    # implements, which the behaviour's own spec covers (`GenServer`'s, `Logex.IO`'s,
    # `Logex.Runner.Clock`'s), and every type it exports has a typedoc, `@typedoc false`
    # for one internal to logex. The internal functions among them have specs too
    # (decision 552).
    test "every public function of the host contract has a spec, every type a typedoc" do
      unspecced =
        for module <- @contract ++ @decided,
            {:ok, specs} = Code.Typespec.fetch_specs(module),
            callbacks =
              for(
                {:behaviour, behaviours} <- module.module_info(:attributes),
                behaviour <- behaviours,
                callback <- behaviour.behaviour_info(:callbacks),
                do: callback
              ),
            function <- module.__info__(:functions),
            function not in [__struct__: 0, __struct__: 1],
            function not in callbacks,
            function not in Enum.map(specs, &elem(&1, 0)),
            do: {module, function}

      undocumented =
        for module <- @contract ++ @decided,
            {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(module),
            {{:type, name, arity}, _, _, :none, _} <- docs,
            do: {module, name, arity}

      assert {unspecced, undocumented} == {[], []}
    end

    # Decision 515 (c) (RV-24): opaque where the record says a value is: the resource and
    # the two edits, each a host's to hold and hand back, read through its module alone,
    # which Dialyzer holds every other module of logex to (`Logex.Runtime.fields/1`).
    test "the resource and the two edits are opaque types" do
      opaque =
        for module <- [Runtime, Logex.Edit, Logex.Configuration.Edit],
            {:ok, types} = Code.Typespec.fetch_types(module),
            {:opaque, {:t, _, []}} <- types,
            do: module

      assert opaque == [Runtime, Logex.Edit, Logex.Configuration.Edit]
    end

    test "is exactly this: every evaluate clause is private, in Logex.Runtime" do
      # M2-2: compile_files/1, the loader's one memo over several files, which a
      # configuration's loader goes through. Since decision 432 each of the three is
      # Logex.Compiler's, and since decision 520 (RV-20) run in a process of its own by
      # Logex.Compiler.Worker, to which Logex delegates.
      assert Enum.sort(Logex.__info__(:functions)) ==
               [compile: 2, compile_file: 1, compile_files: 1]

      # M2-1: the scheduler, and its resource, `%Logex.Runtime{}`, opaque as an edit is.
      # OE-2: edited/2, internal (no doc), the one writer of a configuration edit's step
      # into the resource. M4-3: the cycle in steps, internal too (decision 118), which the
      # runner times: cycle_steps/3, cycle_step/2 and cycle_outputs/1. Decision 190:
      # fresh/1, internal, a new instance of a program a configuration's check has checked.
      # M6-4 (decision 282): the retained image, retained/1 and /2 taking it out, start/2
      # and instance/2 laying it over a new resource or instance. Decision 488 (RV-18):
      # retained_values/1 and retained_image/1, internal, the retained values the runner's
      # period hands its writer and the image the writer makes of them. Decision 515 (c)
      # (RV-24): fields/1, internal, the one reader of the resource's fields for a
      # configuration edit's step, as edited/2 is its one writer, so that Dialyzer holds
      # every other module to the resource's opacity.
      assert Enum.sort(Runtime.__info__(:functions)) ==
               [
                 __struct__: 0,
                 __struct__: 1,
                 call: 4,
                 cycle: 3,
                 cycle_outputs: 1,
                 cycle_step: 2,
                 cycle_steps: 3,
                 edited: 2,
                 fields: 1,
                 fresh: 1,
                 get: 2,
                 get!: 2,
                 instance: 1,
                 instance: 2,
                 next_due_in: 1,
                 overlaps: 1,
                 put_inputs: 3,
                 restart: 2,
                 restart: 3,
                 retained: 1,
                 retained: 2,
                 retained_image: 1,
                 retained_values: 1,
                 scan: 2,
                 scan: 3,
                 start: 1,
                 start: 2
               ]

      # M2-1: the configuration, its one validator and its constructor from Elixir; M2-2:
      # its compile from a configuration file's text, and from its file on disk.
      # M4-2: watchdog/1, the one rule for a task's watchdog. initial/1's rule with none of
      # its host checks, which the resource reads (b6-configuration-6), is the resource's own
      # since RV-3's review, which found it a public function no host needs.
      assert Enum.sort(Logex.Configuration.__info__(:functions)) == [
               __struct__: 0,
               __struct__: 1,
               check: 1,
               compile: 3,
               compile_file: 1,
               initial: 1,
               location: 1,
               new!: 1,
               watchdog: 1
             ]

      assert Enum.sort(Map.keys(Logex.Configuration.__struct__())) ==
               [:__struct__, :connections, :file, :globals, :instances, :name, :programs] ++
                 [:tasks, :warnings]

      # M2-2: a configuration file's text, read and printed back.
      assert Enum.sort(Logex.Configuration.Text.__info__(:functions)) ==
               [entries!: 1, keywords: 0, print: 1, read: 1, read_rounded: 1]

      for {module, keys} <- [
            {Logex.Configuration.Task,
             [:continuous, :interval, :line, :name, :priority, :single, :watchdog]},
            {Logex.Configuration.Global, [:at, :initial, :line, :name, :retain, :type]},
            {Logex.Configuration.Instance, [:line, :name, :task, :type]},
            {Logex.Configuration.Connection, [:instance, :line, :member, :to]}
          ],
          do: assert(Enum.sort(Map.keys(Map.from_struct(struct(module)))) == keys)

      # M2-6: a task needs an interval, a single or both, which check/1 says, so a struct
      # literal enforces its name and its priority only; struct/1 above ignores which.
      # M4-2: a continuous task has no priority, so its name alone.
      enforced =
        for %{field: field, required: true} <- Logex.Configuration.Task.__info__(:struct),
            do: field

      assert Enum.sort(enforced) == [:name]

      # M2-5: an instruction's slots, the one lookup of Logex.Warnings and Logex.Edit;
      # instructionize/3, which takes the function blocks a routine may declare instances
      # of; and lowered?/1, the definition of a compiled body, which a type given must have.
      # Decision 54: recompiled/3, a block's body from its source text over the types it
      # names, trusted, which Logex.FbType.check/2 asks a type given to be. Decision 371:
      # loaded/2, internal (no doc), instructionize/3 for the loader's own types alone;
      # since decision 432 instructionize/3 exactly, each type checked, the loader never
      # calling it. Decision 432: compile/2, compile_file/1 and compile_files/1, internal
      # (no doc), Logex's three, so that the loader is in the module that compiles and its
      # own compile private code no term a host hands in reaches; since decision 520 each
      # run in a process of its own (Logex.Compiler.Worker).
      assert Enum.sort(Logex.Compiler.__info__(:functions)) == [
               compile: 2,
               compile_file: 1,
               compile_files: 1,
               instructionize: 1,
               instructionize: 2,
               instructionize: 3,
               instructions: 0,
               literal_real: 4,
               loaded: 2,
               lowered?: 1,
               parse: 1,
               recompiled: 3,
               recompiled: 4,
               signature: 2,
               tokenize: 1
             ]

      # M2-4: B5's one walk of a program's IR, which the compiler, Logex.Warnings,
      # Logex.Edit and Logex.Configuration read.
      # M3-1: presets/1, every built-in instance a program runs, and counters/1 beside
      # timers/1. Decision 96: member_writes/1, the members a program writes, by path.
      # M3-4: one_shots/0 and storage_bits/1, every one-shot's storage bit, and uses_of/2,
      # one instruction's uses; since its review one_shots/1, the one-shots a program runs,
      # at any depth (decision 103).
      assert Enum.sort(Logex.Walk.__info__(:functions)) == [
               bit_name: 1,
               bit_writes: 1,
               counters: 1,
               element_writes: 1,
               instructions: 1,
               member_writes: 1,
               one_shots: 0,
               one_shots: 1,
               presets: 1,
               storage_bits: 1,
               timers: 1,
               uses: 2,
               uses_of: 2,
               writes: 1
             ]

      assert Logex.Walk.one_shots() == [:ons, :osr, :osf]

      # The two structs a host holds and builds; OE-1 gave both `ons_blocked`, and the
      # instance `switched`; M3-3 the instance `faults`, its last scan's (decision 99).
      assert Enum.sort(Map.keys(Instance.__struct__())) ==
               [:__struct__, :env, :faults, :first, :now, :ons_blocked, :switched, :type]

      # M3-3: a minor fault, as a scan's state and a cycle's events give it, plain data;
      # since M5-9 its severity, and what the scan read out of range (decisions 153 and 160).
      assert Enum.sort(Map.keys(Logex.Fault.__struct__())) ==
               [:__struct__, :file, :instruction, :kind, :line, :path, :read, :severity]

      assert Logex.Fault.__info__(:functions) == [__struct__: 0, __struct__: 1]

      # M2-5: the scan also carries the tag table of the routine it runs, and the block types
      # it holds, the runtime's; since decision 197 the routine's timer units too, and since
      # M5-10 its reals' types.
      assert Enum.sort(Map.keys(Scan.__struct__())) ==
               [:__struct__, :blocks, :first, :now, :ons_blocked, :reals, :tags, :units]

      # M2-5 (fix F15): a program keeps the file it was read from; a program, and a block's
      # body, hold the block types their instances reach in one table, `blocks` (decision
      # 53).
      # Decision 197: and each timer's unit where it is not the millisecond, `units`.
      # M5-10: and each real's type, `reals`. M5-11: and each array's type, `arrays`.
      # M6-1: and each path a warm restart keeps, `retained` (decision 270).
      assert Enum.sort(Map.keys(Logex.Program.__struct__())) ==
               [:__struct__, :arrays, :blocks, :file, :name, :reals, :retained, :rungs] ++
                 [:source, :tags, :units, :warnings]

      # M6-1: a tag, and a block's member, keep their line's qualifier, `retain`.
      assert Enum.sort(Map.keys(Logex.Tag.__struct__())) ==
               [:__struct__, :initial, :line, :name, :retain, :section, :type]

      assert Enum.sort(Map.keys(Logex.FbType.Member.__struct__())) ==
               [:__struct__, :initial, :name, :retain, :role, :type, :write]

      # OE-1: the staged edit of one instance, whose struct is opaque.
      assert Enum.sort(Logex.Edit.__info__(:functions)) == [
               __struct__: 0,
               __struct__: 1,
               accept: 3,
               assemble: 2,
               cancel: 2,
               running: 1,
               stage: 1,
               test: 2,
               untest: 2
             ]

      # OE-2: the per-instance half of an edit, internal (no moduledoc), which Logex.Edit
      # calls, and a configuration's edit is to: the type-change refusals, a plan per
      # direction, the empty record, a switch and a prune.
      assert Enum.sort(Logex.Edit.Plan.__info__(:functions)) ==
               [
                 lost: 3,
                 part_writes: 1,
                 plans: 2,
                 plans: 3,
                 prune: 3,
                 record: 0,
                 retyped: 2,
                 switch: 4,
                 switch: 5
               ]

      assert {:docs_v1, _, _, _, :hidden, _, _} = Code.fetch_docs(Logex.Edit.Plan)

      {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(Runtime)

      assert [{{:function, :edited, 2}, _, _, :hidden, _}] =
               for({{_, :edited, _}, _, _, _, _} = doc <- docs, do: doc)

      assert Enum.sort(
               for {{:function, name, arity}, _, _, :hidden, _} <- docs,
                   name in [:cycle_steps, :cycle_step, :cycle_outputs, :fields, :fresh],
                   do: {name, arity}
             ) == [cycle_outputs: 1, cycle_step: 2, cycle_steps: 3, fields: 1, fresh: 1]

      # OE-2: the staged edit of a running configuration, whose struct is opaque; since
      # M4-5, accept, test and untest take the step's time too (decision 139).
      assert Enum.sort(Logex.Configuration.Edit.__info__(:functions)) == [
               __struct__: 0,
               __struct__: 1,
               accept: 2,
               accept: 3,
               assemble: 2,
               cancel: 2,
               running: 1,
               stage: 1,
               test: 2,
               test: 3,
               untest: 2,
               untest: 3
             ]

      # OE-1: the definition of a well-formed tree, which instructionize/2 checks on entry.
      # Decision 202: a literal's value and spelling whichever its shape, the one rule for a
      # spelling, and the guard, the one macro.
      # M5-10: plain_real?/1, the rule for a real literal written as its float's plain text,
      # and the guards of a real literal and of a literal of either kind.
      # Decision 231: underflowed?/1, the one rule for a literal no double holds but 0.0, and
      # its guard, a spelled zero.
      assert Enum.sort(Logex.Parser.__info__(:functions)) ==
               [format_error: 1, parse: 1, plain_real?: 1, spelled?: 2, spelling: 1] ++
                 [underflowed?: 1, value: 1, well_formed!: 1]

      assert Enum.sort(Logex.Parser.__info__(:macros)) ==
               [is_int_lit: 1, is_literal: 1, is_real_lit: 1, is_zero_real: 1]

      # M2-5: same?/2, the one definition of one version of a block, which a compile's
      # one-version check uses. Decision 53: held/1 and within/2, a type as the one table
      # holds it and as it reads inside the table, and check/2, user?/1 across the types a
      # compile is given. M3-1: the three counters, and rules/1, runners/0 and runs?/2, each
      # built-in type as data. M3-2: the other timers. M5-5: the typed counters, and
      # family/1. M5-5's review: built/0, hidden, the table builtins/0 gives, which
      # Logex.FbType.Builtins builds once as logex compiles and gives as table/0.
      assert Enum.sort(Logex.FbType.__info__(:functions)) == [
               __struct__: 0,
               __struct__: 1,
               built: 0,
               builtin: 1,
               builtins: 0,
               check: 2,
               ctd: 0,
               ctd_int: 0,
               ctd_lint: 0,
               ctd_udint: 0,
               ctd_ulint: 0,
               ctu: 0,
               ctu_int: 0,
               ctu_lint: 0,
               ctu_udint: 0,
               ctu_ulint: 0,
               ctud: 0,
               ctud_int: 0,
               ctud_lint: 0,
               ctud_udint: 0,
               ctud_ulint: 0,
               family: 1,
               held: 1,
               initial: 1,
               initial: 2,
               member: 2,
               of: 1,
               public: 1,
               rto: 0,
               rto_ltime: 0,
               rtos?: 2,
               rules: 1,
               runners: 0,
               runs?: 2,
               same?: 2,
               signature: 1,
               started: 2,
               tof: 0,
               tof_ltime: 0,
               ton: 0,
               ton_ltime: 0,
               tp: 0,
               tp_ltime: 0,
               type_of: 2,
               user?: 1,
               within: 2,
               writable: 1
             ]

      assert Logex.FbType.Builtins.__info__(:functions) == [table: 0]
      assert {:docs_v1, _, _, _, :hidden, _, _} = Code.fetch_docs(Logex.FbType.Builtins)

      {:docs_v1, _, _, _, _, _, type_docs} = Code.fetch_docs(Logex.FbType)

      assert for({{:function, :built, 0}, _, _, doc, _} <- type_docs, do: doc) == [:hidden]

      # M4-1: the clock the wall-clock runner reads, a behaviour whose three checks, hidden,
      # give both clocks one message a rule, and its two clocks, the manual one a GenServer.
      assert Enum.sort(Logex.Runner.Clock.__info__(:functions)) ==
               [receiver!: 1, time!: 1, timer!: 1]

      # Since M6-5 an optional fourth, the wall clock a store's header is written by.
      assert Enum.sort(Logex.Runner.Clock.behaviour_info(:callbacks)) ==
               [cancel: 2, now_ms: 1, wake_at: 4, wall_ms: 1]

      {:docs_v1, _, _, _, _, _, clock_docs} = Code.fetch_docs(Logex.Runner.Clock)

      assert Enum.sort(
               for {{:function, name, arity}, _, _, :hidden, _} <- clock_docs, do: {name, arity}
             ) ==
               [receiver!: 1, time!: 1, timer!: 1]

      assert Enum.sort(Logex.Runner.Clock.Monotonic.__info__(:functions)) ==
               [cancel: 2, now_ms: 1, wake_at: 4, wall_ms: 1]

      assert Enum.sort(Logex.Runner.Clock.Manual.__info__(:functions)) == [
               advance: 2,
               cancel: 2,
               child_spec: 1,
               code_change: 3,
               handle_call: 3,
               handle_cast: 2,
               handle_info: 2,
               init: 1,
               now_ms: 1,
               pass: 2,
               pending: 1,
               start_link: 0,
               start_link: 1,
               terminate: 2,
               wake_at: 4,
               wall_ms: 1
             ]

      # M4-1: the adapter behaviour, with a point as plain data, a configuration's points
      # by device and a host's bindings checked against them, and the simulated device, an
      # adapter whose device is a GenServer of its own; since M4-1's review an adapter's
      # optional check/3 of its own options, which the simulated device has.
      assert Enum.sort(Logex.IO.__info__(:functions)) == [bind!: 2, points: 1]

      assert Enum.sort(Logex.IO.behaviour_info(:callbacks)) ==
               [check: 3, close: 1, init: 3, read: 1, report: 2, write: 2]

      assert Enum.sort(Map.keys(Logex.IO.Point.__struct__())) ==
               [:__struct__, :address, :direction, :name, :type]

      assert Logex.IO.Point.__info__(:functions) == [__struct__: 0, __struct__: 1]

      # Decision 462 (RV-17): hold/1, let_go/1 and holding?/1, a hold on the next reread.
      assert Enum.sort(Logex.IO.Sim.__info__(:functions)) == [
               check: 3,
               child_spec: 1,
               close: 1,
               closed?: 1,
               code_change: 3,
               fail: 3,
               handle_call: 3,
               handle_cast: 2,
               handle_info: 2,
               hold: 1,
               holding?: 1,
               init: 1,
               init: 3,
               let_go: 1,
               outputs: 1,
               read: 1,
               reads: 1,
               report: 2,
               set: 2,
               set: 3,
               start_link: 0,
               start_link: 1,
               terminate: 2,
               write: 2,
               writes: 1
             ]

      # M4-3: the wall-clock runner, a GenServer, its every call through its mailbox; and
      # M4-4's restart/2; and M4-5's forcing and an edit's steps.
      assert Enum.sort(Logex.Runner.__info__(:functions)) == [
               accept: 2,
               assemble: 1,
               cancel: 1,
               child_spec: 1,
               code_change: 3,
               force: 3,
               get: 2,
               get!: 2,
               handle_call: 3,
               handle_cast: 2,
               handle_info: 2,
               init: 1,
               restart: 2,
               start_link: 1,
               status: 1,
               stop: 1,
               stop: 2,
               subscribe: 1,
               subscribe: 2,
               terminate: 2,
               test: 1,
               unforce: 2,
               unforce_all: 1,
               unsubscribe: 1,
               untest: 1
             ]

      # M4-3: each bound device's process, internal (no moduledoc), which the runner starts.
      assert Enum.sort(Logex.Runner.Device.__info__(:functions)) == [
               child_spec: 1,
               close: 1,
               close: 2,
               code_change: 3,
               handle_call: 3,
               handle_cast: 2,
               handle_info: 2,
               init: 1,
               open: 1,
               open: 2,
               refresh: 3,
               refused: 2,
               release: 2,
               release: 3,
               reread: 1,
               reread: 2,
               start_link: 1,
               taken: 2,
               terminate: 2,
               write: 2,
               write: 3,
               zero: 1,
               zero: 2
             ]

      assert {:docs_v1, _, _, _, :hidden, _, _} = Code.fetch_docs(Logex.Runner.Device)

      # M6-5: the store, internal (no moduledoc), which the runner alone reads and writes;
      # since decision 517 (c) (RV-21) the program a store names, written and read, and the
      # warning a fresh start gives where it is another than the start's; and since decision
      # 530 (RV-26) the program a store of version 2 names, compared by its types' bytes;
      # and since decision 641 (RV-34) the one table of the schemes a store's digests name.
      assert Enum.sort(Logex.Retain.__info__(:functions)) ==
               [
                 at: 1,
                 compared: 3,
                 decode!: 2,
                 decoded!: 2,
                 encode: 2,
                 encode: 3,
                 number: 1,
                 schemes: 0,
                 warning: 3,
                 written: 2,
                 written_by: 1
               ]

      assert {:docs_v1, _, _, _, :hidden, _, _} = Code.fetch_docs(Logex.Retain)
    end
  end
end

# RV-15's review: the test of decision 190's check traces `Logex.Program.edited_by_hand/1`,
# which every instance's start runs, so it runs in a module of its own, `async: false`,
# alone (CONTRIBUTING.md, "A trace pattern moves every process's reductions"), in the
# describe it was written in, so that its name is one.
defmodule Logex.RuntimeTest.Traced do
  use ExUnit.Case, async: false

  alias Logex.{Runtime, Scan}

  @sums """
  var_input go bool
  var d sint
  var c1 ctu
  var_output ok bool
  var_output ok2 bool

  xic go add 100 100 d ote ok
  xic go mul 100 2 c1.pv ote ok2
  """

  describe "a program edited by hand after it compiled (decision 182)" do
    # Decision 190: the check is made once, where the program is first handed in, and on no
    # scan, a lone instance's or a resource's, so that a scan costs what it did before
    # decision 182 (`jump_test.exs` holds a skipped rung to decision 171's bound again).
    test "the check runs where a program is handed in, and on no scan" do
      {:ok, p} = Logex.compile(@sums, name: "m")
      s = Runtime.instance(p)
      scan = %Scan{now: 0, first: true}

      configuration =
        Logex.Configuration.new!(
          name: "plant",
          programs: [p],
          tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
          instances: [%Logex.Configuration.Instance{name: "m1", type: "m", task: "fast"}],
          connections: [%Logex.Configuration.Connection{instance: "m1", member: "go", to: 1}]
        )

      runtime = Runtime.start(configuration)
      # Loaded first: a pattern names only the functions of a module loaded.
      Code.ensure_loaded!(Logex.Program)
      assert :erlang.trace_pattern({Logex.Program, :edited_by_hand, 1}, true, [:global]) == 1

      try do
        assert checks(fn -> Runtime.instance(p) end) == 1
        assert checks(fn -> Runtime.call(p, s, %{"go" => 1}, scan) end) == 0
        assert checks(fn -> Runtime.put_inputs(p, s, %{"go" => 1}) end) == 0
        assert checks(fn -> Runtime.scan(p, s, 10) end) == 0
        assert checks(fn -> Runtime.restart(p, s, :cold) end) == 0
        # Decision 200: an edit's accept checks the program running and its candidate.
        assert checks(fn -> Logex.Edit.accept(p, p, s) end) == 2
        assert checks(fn -> Runtime.start(configuration) end) == 1
        assert checks(fn -> Runtime.cycle(runtime, 10, %{}) end) == 0
        assert checks(fn -> Runtime.cycle(runtime, 20, %{}) end) == 0

        # A configuration edit checks its candidate's program types once, at its accept,
        # and since decision 200 the program types the resource runs, once each, and its
        # switch starts the instance it adds with no check of its own.
        candidate = %{
          configuration
          | instances:
              configuration.instances ++
                [%Logex.Configuration.Instance{name: "m2", type: "m", task: "fast"}],
            connections:
              configuration.connections ++
                [%Logex.Configuration.Connection{instance: "m2", member: "go", to: 0}]
        }

        assert checks(fn -> Logex.Configuration.Edit.accept(runtime, candidate) end) == 2
        {:ok, edit, _} = Logex.Configuration.Edit.accept(runtime, candidate)
        assert checks(fn -> Logex.Configuration.Edit.test(edit, runtime) end) == 0
      after
        :erlang.trace_pattern({Logex.Program, :edited_by_hand, 1}, false, [:global])
      end
    end

    # How often `fun`, run in a process of its own that this one traces, checks a program.
    defp checks(fun) do
      parent = self()
      ref = make_ref()

      pid =
        spawn_link(fn ->
          receive do
            :go -> send(parent, {ref, fun.()})
          end
        end)

      :erlang.trace(pid, true, [:call])
      send(pid, :go)
      assert_receive {^ref, _}, 5000
      counted(pid, 0)
    end

    defp counted(pid, n) do
      receive do
        {:trace, ^pid, :call, {Logex.Program, :edited_by_hand, _}} -> counted(pid, n + 1)
      after
        100 -> n
      end
    end
  end

  describe "the core reads no clock (DOC-1's close, decision 596)" do
    # CLAUDE.md and `Logex.Runtime`'s moduledoc: the runtime reads no clock, the host
    # giving it the time. Held here on the compiled code: every remote call each module of
    # logex makes, from its BEAM's imports, and no module but the runner's forces
    # file, its writer and the machine's clock calls a function that reads the time, so that a clock read in
    # the runtime, the compiler, an edit or a configuration is found, written in Elixir or
    # Erlang. The functions that wait, `Process.sleep/1` and `Process.send_after/3`, read
    # no time and are not counted.
    @clock_reads [
      {:erlang, :monotonic_time},
      {:erlang, :system_time},
      {:erlang, :now},
      {:erlang, :timestamp},
      {:erlang, :time},
      {:erlang, :date},
      {:erlang, :localtime},
      {:erlang, :universaltime},
      {:os, :system_time},
      {:os, :timestamp},
      {:os, :perf_counter},
      {System, :monotonic_time},
      {System, :system_time},
      {System, :os_time},
      {DateTime, :utc_now},
      {DateTime, :now},
      {NaiveDateTime, :utc_now},
      {NaiveDateTime, :local_now},
      {Time, :utc_now},
      {Date, :utc_today},
      {:calendar, :local_time},
      {:calendar, :universal_time},
      # RV-34's review: a run's wall clock and a call timed read the time too.
      {:erlang, :statistics},
      {:timer, :tc}
    ]

    defp clock_readers(clock_reads) do
      for module <- Application.spec(:logex, :modules),
          {:ok, {_, [imports: imports]}} = :beam_lib.chunks(:code.which(module), [:imports]),
          reads = for({m, f, _a} <- imports, {m, f} in clock_reads, uniq: true, do: {m, f}),
          reads != [],
          into: %{},
          do: {module, reads}
    end

    test "only the runner, its writer and the machine's clock read the time" do
      assert clock_readers(@clock_reads) == %{
               Logex.Runner.Forces => [{System, :monotonic_time}],
               Logex.Runner.Writer => [{System, :monotonic_time}],
               Logex.Runner.Clock.Monotonic => [{System, :monotonic_time}, {System, :os_time}]
             }
    end

    # `System.monotonic_time/0` is compiled to `:erlang.monotonic_time/0`, which the list
    # holds too.
    test "the reading sees a call to a clock in a compiled module" do
      [{module, binary}] =
        Code.compile_string("""
        defmodule Logex.RuntimeTest.Clocked do
          def now, do: {System.monotonic_time(), :os.timestamp()}
        def ran, do: :erlang.statistics(:wall_clock)
        def timed(f), do: :timer.tc(f)
        end
        """)

      {:ok, {_, [imports: imports]}} = :beam_lib.chunks(binary, [:imports])
      reads = for {m, f, _a} <- imports, {m, f} in @clock_reads, uniq: true, do: {m, f}

      assert {module, Enum.sort(reads)} ==
               {Logex.RuntimeTest.Clocked,
                Enum.sort([
                  {:erlang, :monotonic_time},
                  {:os, :timestamp},
                  {:erlang, :statistics},
                  {:timer, :tc}
                ])}
    end

    # RV-34's review: a call through `apply/3` names no function the reading can see, so
    # only the device's process, which calls its adapter's callbacks so, holds one.
    test "only the device's process calls through apply/3, which the reading cannot see" do
      applying =
        for module <- Application.spec(:logex, :modules),
            {:ok, {_, [imports: imports]}} = :beam_lib.chunks(:code.which(module), [:imports]),
            {:erlang, :apply, 3} in imports,
            do: module

      assert applying == [Logex.Runner.Device]
    end
  end
end
