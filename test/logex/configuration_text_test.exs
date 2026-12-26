defmodule Logex.Configuration.TextTest do
  @moduledoc """
  `Logex.Configuration.Text` (M2-2, M2-3, M2-6): a configuration file read into the elements of
  a `%Logex.Configuration{}`, each with its line, every line it cannot read a diagnostic at
  its token, as whole lists from source; what a line can say, `entries!/1`; and the
  printer, whose text reads back to the very entries it printed.

  Nothing here checks what the words mean, which is `Logex.Configuration.check/1`'s
  (`configuration_test.exs`).
  """
  use ExUnit.Case, async: true

  alias Logex.Configuration.{Connection, Global, Instance, Text}
  alias Logex.Diagnostic

  # `docs/organisation.md` §4.4's plant, cut from the document, so the decided example and
  # the reader cannot drift apart.
  defp plant do
    [_before, rest] =
      String.split(File.read!("docs/organisation.md"), "```\n// plant.", parts: 2)

    [block, _after] = String.split("// plant." <> rest, "```", parts: 2)
    block
  end

  defp errors(source) do
    {:error, diagnostics, _entries} = Text.read(source)
    Enum.map(diagnostics, &Diagnostic.format/1)
  end

  defp global(line, name, type, at \\ nil),
    do: %Global{name: name, type: type, at: at, line: line}

  defp instance(line, name, type, task \\ nil),
    do: %Instance{name: name, type: type, task: task, line: line}

  defp task(line, name, interval, priority),
    do: %Logex.Configuration.Task{name: name, interval: interval, priority: priority, line: line}

  defp wire(line, instance, member, to),
    do: %Connection{instance: instance, member: member, to: to, line: line}

  defp unsaid(rule, entry),
    do: "not an entry a configuration file can say: #{rule}, got: #{inspect(entry)}"

  defp kind_rule,
    do:
      "an entry is a %Logex.Configuration.Task{}, %Logex.Configuration.Global{}, " <>
        "%Logex.Configuration.Instance{} or %Logex.Configuration.Connection{}, with its " <>
        "struct's keys"

  describe "reading (M2-2, M2-3, M2-6): the elements of a configuration, each with its line" do
    # As written: its event task, `task trip single estop priority 0`, reads since M2-6.
    test "§4.4's plant reads to its tasks, globals, instances and connections" do
      globals =
        for {name, line, type, at} <- [
              {"estop", 6, :bool, "panel.i.7"},
              {"pb_start_1", 7, :bool, "panel.i.0"},
              {"pb_stop_1", 8, :bool, "panel.i.1"},
              {"tt_1", 9, :bool, "panel.i.2"},
              {"pb_start_2", 10, :bool, "panel.i.3"},
              {"pb_stop_2", 11, :bool, "panel.i.4"},
              {"tt_2", 12, :bool, "panel.i.5"},
              {"pb_reset", 13, :bool, "panel.i.6"},
              {"k1", 14, :bool, "panel.q.0"},
              {"k2", 15, :bool, "panel.q.1"},
              {"lamp_1", 16, :bool, "panel.q.2"},
              {"lamp_2", 17, :bool, "panel.q.3"},
              {"sp_1", 18, :dint, "drive.q.0"},
              {"sp_2", 19, :dint, "drive.q.1"},
              {"k1_at_trip", 20, :bool, nil},
              {"k2_at_trip", 21, :bool, nil}
            ],
            do: global(line, name, type, at)

      trip = %Logex.Configuration.Task{name: "trip", single: "estop", priority: 0, line: 4}

      assert Text.read(plant()) ==
               {:ok,
                [task(2, "fast", 10, 1), task(3, "slow", 50, 2), trip] ++
                  globals ++
                  [
                    instance(23, "m1", "motor", "fast"),
                    wire(24, "m1", "start", "pb_start_1"),
                    wire(25, "m1", "stop", "pb_stop_1"),
                    wire(26, "m1", "overtemp", "tt_1"),
                    wire(27, "m1", "reset", "pb_reset"),
                    wire(28, "m1", "motor", "k1"),
                    wire(29, "m1", "run_lamp", "lamp_1"),
                    wire(30, "m1", "speed_sp", "sp_1"),
                    instance(32, "m2", "motor", "slow"),
                    wire(33, "m2", "start", "pb_start_2"),
                    wire(34, "m2", "stop", "pb_stop_2"),
                    wire(35, "m2", "overtemp", "tt_2"),
                    wire(36, "m2", "reset", 0),
                    wire(37, "m2", "motor", "k2"),
                    wire(38, "m2", "run_lamp", "lamp_2"),
                    wire(39, "m2", "speed_sp", "sp_2"),
                    instance(41, "snap", "snapshot", "trip"),
                    wire(42, "snap", "a", "k1"),
                    wire(43, "snap", "b", "k2"),
                    wire(44, "snap", "a_was", "k1_at_trip"),
                    wire(45, "snap", "b_was", "k2_at_trip")
                  ]}
    end

    test "keywords are matched in any case, and names are not folded" do
      source =
        "VAR_GLOBAL K1 DINT 7\nVar_Global Pb Bool At Panel.i.0\nPROGRAM M1 Motor\n" <>
          "Task Fast INTERVAL 10 Priority 1\nprogram M2 Motor WITH Fast"

      assert Text.read(source) ==
               {:ok,
                [
                  %Global{name: "K1", type: :dint, initial: 7, line: 1},
                  global(2, "Pb", :bool, "Panel.i.0"),
                  instance(3, "M1", "Motor"),
                  task(4, "Fast", 10, 1),
                  instance(5, "M2", "Motor", "Fast")
                ]}
    end

    test "a line ends at LF, CRLF or a lone CR and keeps its number, and a comment is not read" do
      {:ok, entries} = Text.read(plant())
      assert Text.read(String.replace(plant(), "\n", "\r\n")) == {:ok, entries}
      assert Text.read(String.replace(plant(), "\n", "\r")) == {:ok, entries}

      assert Text.read("// a plant\n\nvar_global k bool // the contactor\n  // nothing\nm1.x k") ==
               {:ok, [global(3, "k", :bool), wire(5, "m1", "x", "k")]}
    end

    test "a lex error stops the read and is the only diagnostic" do
      assert Text.read("program m1 motor\nvar_global a bool at %ix0.0\nm1.zz 7x") ==
               {:error,
                [
                  %Diagnostic{
                    stage: :lex,
                    line: 2,
                    column: 22,
                    message: ~s(illegal character "%")
                  }
                ], []}
    end

    # M5-7 (decision 149): a configuration's numbers are `Logex.Lexer`'s, so a based one or
    # one with `_` is the number it spells, which `print/1` writes in decimal.
    test "a number may be based or hold `_`, and prints in decimal" do
      source = "var_global mask uint 16#ffff\ntask t interval 1_000 priority 2#1\nm1.x 16#0F"

      assert {:ok, entries} = Text.read(source)

      assert entries == [
               %Global{name: "mask", type: :uint, initial: 65_535, line: 1},
               task(2, "t", 1000, 1),
               wire(3, "m1", "x", 15)
             ]

      assert Text.print(entries) ==
               "var_global mask uint 65535\ntask t interval 1000 priority 1\nm1.x 15\n"

      assert Text.read("var_global k dint 8#17") ==
               {:error,
                [
                  %Diagnostic{
                    stage: :lex,
                    line: 1,
                    column: 19,
                    message:
                      ~s("8#17" is no number: a based number is written in base 16, `16#ff`, ) <>
                        "or base 2, `2#1010`, and logex reads no other base"
                  }
                ], []}
    end

    test "a source with no line reads to no entry" do
      assert Text.read("") == {:ok, []}
      assert Text.read("\n// nothing\r\n\r") == {:ok, []}
    end
  end

  describe "a line's grammar, each mistake a :configure diagnostic at its token" do
    test "a line starts with `task`, `var_global` or `program`, or is a connection" do
      source = "progam m1 motor\nvar_globl x bool\nzzz m1 motor\n5 m1\nm1 start pb\ntsak t"

      assert errors(source) == [
               "line 1, column 1: unknown configuration line `progam` — did you mean `program`?",
               "line 2, column 1: unknown configuration line `var_globl` — did you mean " <>
                 "`var_global`?",
               "line 3, column 1: unknown configuration line `zzz`: a line starts with `task`, " <>
                 "`var_global` or `program`, or is a connection, as in `m1.start pb_start_1`",
               "line 4, column 1: unknown configuration line `5`: a line starts with `task`, " <>
                 "`var_global` or `program`, or is a connection, as in `m1.start pb_start_1`",
               "line 5, column 1: unknown configuration line `m1`: a line starts with `task`, " <>
                 "`var_global` or `program`, or is a connection, as in `m1.start pb_start_1`",
               "line 6, column 1: unknown configuration line `tsak` — did you mean `task`?"
             ]

      assert %Diagnostic{stage: :configure, line: 1, column: 1, file: nil} =
               hd(elem(Text.read("progam m1 motor"), 1))
    end

    test "`at`, `bool` and `dint` belong on a `var_global` line, and cannot start one" do
      assert errors("at panel.i.0\nbool x\nDINT y 5") ==
               for(
                 {word, line} <- [{"at", 1}, {"bool", 2}, {"DINT", 3}],
                 do:
                   "line #{line}, column 1: a line cannot start with `#{word}`: it goes on a " <>
                     "`var_global` line, as in `var_global k1 bool at panel.q.0`"
               )
    end

    test "`continuous` and `watchdog` belong on a `task` line, and neither starts one (M4-2)" do
      assert errors("continuous\nWatchdog 50") == [
               "line 1, column 1: a line cannot start with `continuous`: it goes on a `task` " <>
                 "line, as in `task fast interval 10 priority 1`",
               "line 2, column 1: a line cannot start with `Watchdog`: it goes on a `task` " <>
                 "line, as in `task fast interval 10 priority 1`"
             ]
    end

    test "`interval` and `priority` belong on a `task` line, `with` on a `program` line, " <>
           "and none starts one" do
      assert errors("interval 10\nPriority 1\nwith fast\nWITH") == [
               "line 1, column 1: a line cannot start with `interval`: it goes on a `task` " <>
                 "line, as in `task fast interval 10 priority 1`",
               "line 2, column 1: a line cannot start with `Priority`: it goes on a `task` " <>
                 "line, as in `task fast interval 10 priority 1`",
               "line 3, column 1: a line cannot start with `with`: it goes on a `program` " <>
                 "line, as in `program m1 motor with fast`",
               "line 4, column 1: a line cannot start with `WITH`: it goes on a `program` " <>
                 "line, as in `program m1 motor with fast`"
             ]
    end

    # IEC's order (Ed 2 Annex B.1.7): `single` before `interval` before `priority`, each
    # once (M2-6 brings `single`). An input left out reads as nil, for the validator to
    # refuse.
    test "a task line: a name, then `single`, `interval` and `priority`, once each, in that " <>
           "order" do
      source = """
      task
      task 5 interval 10 priority 1
      task interval 10 priority 1
      task Priority 1
      task t5 interval 10 priority 1 every 5
      task t6 interval 10 priority 1 7
      task t7 interval 10 interval 20 priority 1
      task t8 priority 1 interval 10
      task t9 priority 1 PRIORITY 2
      task t10 single 5 priority 1
      task t11 interval fast priority 1
      task t12 interval 10 priority
      task t13 interval priority 1
      task t14 interval 10 with fast
      task t15 interval 10 single go priority 1
      task t16 single a Single b priority 1
      task t17 single
      task t18 single interval 10 priority 1
      task single go priority 1
      task t20 priority 1 single go
      """

      assert errors(source) == [
               "line 1, column 1: `task` needs a name, as in `task fast interval 10 priority 1`",
               "line 2, column 6: expected a task's name after `task`, found `5`",
               "line 3, column 6: `task` needs a name before `interval`, as in " <>
                 "`task fast interval 10 priority 1`",
               "line 4, column 6: `task` needs a name before `Priority`, as in " <>
                 "`task fast interval 10 priority 1`",
               "line 5, column 32: unexpected `every` on the line of task `t5`: a task takes " <>
                 "`continuous`, `single`, `interval`, `priority` and `watchdog`",
               "line 6, column 32: unexpected `7` on the line of task `t6`: a task takes " <>
                 "`continuous`, `single`, `interval`, `priority` and `watchdog`",
               "line 7, column 21: `interval` is given twice on the line of task `t7`",
               "line 8, column 20: `interval` goes before `priority`, as in " <>
                 "`task fast interval 10 priority 1`",
               "line 9, column 20: `priority` is given twice on the line of task `t9`",
               "line 10, column 17: `single` takes a bool global's name, as in `single estop`, " <>
                 "found `5`",
               "line 11, column 19: `interval` takes a number of milliseconds, as in " <>
                 "`interval 10`, found `fast`",
               "line 12, column 22: `priority` takes a number, 0 the highest, as in `priority 1`",
               "line 13, column 19: `interval` takes a number of milliseconds, as in " <>
                 "`interval 10`, found `priority`",
               "line 14, column 22: unexpected `with` on the line of task `t14`: a task takes " <>
                 "`continuous`, `single`, `interval`, `priority` and `watchdog`",
               "line 15, column 22: `single` goes before `interval`, as in " <>
                 "`task parts single part_in interval 1000 priority 2`",
               "line 16, column 19: `single` is given twice on the line of task `t16`",
               "line 17, column 10: `single` takes a bool global's name, as in `single estop`",
               "line 18, column 17: `single` takes a bool global's name, as in `single estop`, " <>
                 "found `interval`",
               "line 19, column 6: `task` needs a name before `single`, as in " <>
                 "`task fast interval 10 priority 1`",
               "line 20, column 21: `single` goes before `priority`, as in " <>
                 "`task parts single part_in interval 1000 priority 2`"
             ]
    end

    # M2-6: a single is a name, whatever it names: check/1 reads it, a dotted one among
    # them (§4.7), and the keywords of other lines too, which name nothing in a file.
    test "a task line's single: any name, in IEC's order, in any case" do
      source = """
      task trip single estop priority 0
      task parts SINGLE part_in Interval 1000 priority 2
      task d single m1.out priority 1
      task w single with
      task e single Estop
      """

      assert Text.read(source) ==
               {:ok,
                [
                  %Logex.Configuration.Task{name: "trip", single: "estop", priority: 0, line: 1},
                  %Logex.Configuration.Task{
                    name: "parts",
                    single: "part_in",
                    interval: 1000,
                    priority: 2,
                    line: 2
                  },
                  %Logex.Configuration.Task{name: "d", single: "m1.out", priority: 1, line: 3},
                  %Logex.Configuration.Task{name: "w", single: "with", priority: nil, line: 4},
                  %Logex.Configuration.Task{name: "e", single: "Estop", priority: nil, line: 5}
                ]}
    end

    # M4-2 (decisions 109 to 111): `continuous`, a word with no value, before every input,
    # and `watchdog`, a number of milliseconds, after them, each once; what they say is
    # check/1's to judge, a continuous task with an interval or a watchdog of 0 among it.
    test "a task line's `continuous` and `watchdog`: read in their places, in any case" do
      source = """
      task main continuous watchdog 200
      task fast interval 10 priority 1 watchdog 50
      task trip SINGLE estop Priority 0 WATCHDOG 20
      task bg Continuous
      task odd continuous single x interval 5 priority 1 watchdog -9
      task w watchdog 0
      """

      task = &struct(Logex.Configuration.Task, &1)

      assert Text.read(source) ==
               {:ok,
                [
                  task.(name: "main", continuous: true, watchdog: 200, line: 1),
                  task.(name: "fast", interval: 10, priority: 1, watchdog: 50, line: 2),
                  task.(name: "trip", single: "estop", priority: 0, watchdog: 20, line: 3),
                  task.(name: "bg", continuous: true, line: 4),
                  task.(
                    name: "odd",
                    continuous: true,
                    single: "x",
                    interval: 5,
                    priority: 1,
                    watchdog: -9,
                    line: 5
                  ),
                  task.(name: "w", watchdog: 0, line: 6)
                ]}
    end

    test "`continuous` comes first and `watchdog` last of a task's words, once each" do
      source = """
      task m1 watchdog 200 continuous
      task m2 continuous Continuous
      task m3 interval 10 watchdog 5 priority 1
      task m4 watchdog
      task m5 watchdog fast
      task m6 watchdog 5 Watchdog 6
      task m7 priority 1 continuous
      task watchdog 5
      task Continuous
      task m10 single continuous priority 1
      task m11 watchdog 5 7
      task m12 single watchdog 5
      task m13 single estop watchdog 5 single x
      """

      assert errors(source) == [
               "line 1, column 22: `continuous` goes before `watchdog`, as in " <>
                 "`task main continuous watchdog 200`",
               "line 2, column 20: `continuous` is given twice on the line of task `m2`",
               "line 3, column 32: `priority` goes before `watchdog`, as in " <>
                 "`task fast interval 10 priority 1 watchdog 50`",
               "line 4, column 9: `watchdog` takes a number of milliseconds, as in `watchdog 50`",
               "line 5, column 18: `watchdog` takes a number of milliseconds, as in " <>
                 "`watchdog 50`, found `fast`",
               "line 6, column 20: `watchdog` is given twice on the line of task `m6`",
               "line 7, column 20: `continuous` goes before `priority`, as in " <>
                 "`task main continuous watchdog 200`",
               "line 8, column 6: `task` needs a name before `watchdog`, as in " <>
                 "`task fast interval 10 priority 1`",
               "line 9, column 6: `task` needs a name before `Continuous`, as in " <>
                 "`task fast interval 10 priority 1`",
               "line 10, column 17: `single` takes a bool global's name, as in `single estop`, " <>
                 "found `continuous`",
               "line 11, column 21: unexpected `7` on the line of task `m11`: a task takes " <>
                 "`continuous`, `single`, `interval`, `priority` and `watchdog`",
               "line 12, column 17: `single` takes a bool global's name, as in `single estop`, " <>
                 "found `watchdog`",
               "line 13, column 34: `single` is given twice on the line of task `m13`"
             ]

      # A broken task line still declares its task, as M2-3's does.
      assert {:error, _, [{:declared, 1, %{kind: :task, name: "m1"}} | _]} = Text.read(source)
    end

    test "a global line: a name, a type, then an initial value, a location, or both" do
      source = """
      var_global
      var_global 5 bool
      var_global bool
      var_global At dint
      var_global estop
      var_global e2 1
      var_global k1 at panel.q.0
      var_global x boolean
      var_global t1 TON
      var_global y dint at
      var_global z bool at 5
      var_global w bool 1 2
      var_global v bool at panel.q.4 x
      var_global u bool at panel.q.5 at panel.q.6
      var_global s dint DInt
      """

      assert errors(source) == [
               "line 1, column 1: `var_global` needs a name and a type, as in " <>
                 "`var_global estop bool`",
               "line 2, column 12: expected a global's name after `var_global`, found `5`",
               "line 3, column 12: `var_global` needs a name before `bool`, as in " <>
                 "`var_global estop bool`",
               "line 4, column 12: `var_global` needs a name before `At`, as in " <>
                 "`var_global estop bool`",
               "line 5, column 1: `estop` needs a type, as in `var_global estop bool` or " <>
                 "`var_global estop dint`",
               "line 6, column 15: `e2` needs a type before its initial value `1`",
               "line 7, column 15: `k1` needs a type before `at`, as in " <>
                 "`var_global k1 bool at panel.q.0`",
               "line 8, column 14: unknown type `boolean`: a global's type is `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, `lreal`, `byte`, `word`, `dword` or `lword` " <>
                 "— did you mean `bool`?",
               "line 9, column 15: `t1` cannot be a `ton`: a global's type is `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, `lreal`, `byte`, `word`, `dword` or `lword`, " <>
                 "and a ton is declared inside a program, as in `var t1 ton`",
               "line 10, column 19: `at` needs a location, as in `at panel.i.0`",
               "line 11, column 22: `at` needs a location, as in `at panel.i.0`, found `5`",
               "line 12, column 21: unexpected `2` after the declaration of `w`",
               "line 13, column 32: unexpected `x` after the declaration of `v`",
               "line 14, column 32: unexpected `at` after the declaration of `u`",
               "line 15, column 19: unexpected `DInt` after the declaration of `s`"
             ]

      # M3-2: each built-in type with its article by how its word is said, `an rto`.
      assert errors("var_global l rto\nvar_global h tp\n") == [
               "line 1, column 14: `l` cannot be an `rto`: a global's type is `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, `lreal`, `byte`, `word`, `dword` or `lword`, " <>
                 "and an rto is declared inside a program, as in `var l rto`",
               "line 2, column 14: `h` cannot be a `tp`: a global's type is `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, `lreal`, `byte`, `word`, `dword` or `lword`, " <>
                 "and a tp is declared inside a program, as in `var h tp`"
             ]

      # Both an initial value and a location read: what they mean together is the
      # validator's to refuse, not the grammar's.
      assert Text.read("var_global g bool 1 at panel.q.0\nvar_global h dint 0") ==
               {:ok,
                [
                  %Global{name: "g", type: :bool, initial: 1, at: "panel.q.0", line: 1},
                  %Global{name: "h", type: :dint, initial: 0, line: 2}
                ]}
    end

    test "a program line: an instance, its program type, then `with` and a task, or nothing" do
      source = """
      program
      program 5 motor
      program m3
      program m4 7
      program m5 motor fast
      program m6 motor 3
      program m7 With fast
      program m8 motor with
      program m9 motor with 3
      program m10 motor with fast slow
      program m11 motor with fast with slow
      """

      assert errors(source) == [
               "line 1, column 1: `program` needs an instance name and a program type, as in " <>
                 "`program m1 motor`",
               "line 2, column 9: expected an instance name after `program`, found `5`",
               "line 3, column 1: `program m3` needs a program type, as in `program m3 motor`",
               "line 4, column 12: expected a program type after `program m4`, found `7`",
               "line 5, column 18: unexpected `fast` after `program m5 motor`",
               "line 6, column 18: unexpected `3` after `program m6 motor`",
               "line 7, column 12: `program m7` needs a program type before `With`, as in " <>
                 "`program m7 motor with fast`",
               "line 8, column 18: `with` needs a task, as in `program m8 motor with fast`",
               "line 9, column 23: `with` needs a task, as in `program m9 motor with fast`, " <>
                 "found `3`",
               "line 10, column 29: unexpected `slow` after `program m10 motor with fast`",
               "line 11, column 29: unexpected `with` after `program m11 motor with fast`"
             ]

      # The type is whatever word stands third; a program type is named only there, and a
      # task only after `with`.
      assert Text.read("program motor motor\nprogram at bool\nprogram m motor with with") ==
               {:ok,
                [
                  instance(1, "motor", "motor"),
                  instance(2, "at", "bool"),
                  instance(3, "m", "motor", "with")
                ]}
    end

    test "a connection line: a path, then one global or constant" do
      assert errors("m1.motor\nm1.run_lamp k1 k2\nm1.stop 0 1") == [
               "line 1, column 1: `m1.motor` needs a global or a constant to connect, as in " <>
                 "`m1.motor pb_start_1`",
               "line 2, column 16: unexpected `k2` after `m1.run_lamp k1`",
               "line 3, column 11: unexpected `1` after `m1.stop 0`"
             ]

      # The path is split at its first `.`: whatever follows is the member, as the text
      # says it, for the validator to judge.
      assert Text.read("m1.t1.pre 5\nm1.0 k\nprogram.at bool") ==
               {:ok,
                [
                  wire(1, "m1", "t1.pre", 5),
                  wire(2, "m1", "0", "k"),
                  wire(3, "program", "at", "bool")
                ]}
    end

    test "a broken line still names what its words name: a placeholder for each" do
      source = """
      var_global a bool
      var_global estop
      var_global b float
      var_global c bool at
      program m1
      program m2 motor fast
      m1.start
      m1.stop 0 1
      var_global
      program
      program m3 motor
      task t1 interval
      task t2 priority 1 interval 10
      task t3 interval 10 single go
      task
      program m4 motor with
      program m5 motor with t1 now
      task t4 interval 10 priority 1
      """

      assert {:error, diagnostics, entries} = Text.read(source)

      assert Enum.map(diagnostics, & &1.line) ==
               [2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17]

      assert entries == [
               global(1, "a", :bool),
               {:declared, 2, %{kind: :global, name: "estop"}},
               {:declared, 3, %{kind: :global, name: "b"}},
               {:declared, 4, %{kind: :global, name: "c"}},
               {:declared, 5, %{kind: :instance, name: "m1"}},
               {:declared, 6, %{kind: :instance, name: "m2"}},
               {:declared, 7, %{kind: :connection, instance: "m1", member: "start"}},
               {:declared, 8, %{kind: :connection, instance: "m1", member: "stop"}},
               {:declared, 10, %{kind: :instance, name: nil}},
               instance(11, "m3", "motor"),
               {:declared, 12, %{kind: :task, name: "t1"}},
               {:declared, 13, %{kind: :task, name: "t2"}},
               {:declared, 14, %{kind: :task, name: "t3"}},
               {:declared, 16, %{kind: :instance, name: "m4"}},
               {:declared, 17, %{kind: :instance, name: "m5"}},
               task(18, "t4", 10, 1)
             ]
    end

    test "a line broken by a delimiter declares what its words before it name" do
      source = """
      var_global g bool )
      program m1 motor ( x
      m2.start ( g
      var_global ( h bool
      ( program m4 motor
      task fast interval 10 | priority 1
      program m5 motor with ( fast )
      """

      assert {:error, diagnostics, entries} = Text.read(source)

      assert Enum.map(diagnostics, &Diagnostic.format/1) == [
               "line 1, column 19: a configuration line cannot hold `)`",
               "line 2, column 18: a configuration line cannot hold `(`",
               "line 3, column 10: a configuration line cannot hold `(`",
               "line 4, column 12: a configuration line cannot hold `(`",
               "line 5, column 1: a configuration line cannot hold `(`",
               "line 6, column 23: a configuration line cannot hold `|`",
               "line 7, column 23: a configuration line cannot hold `(`"
             ]

      # The delimiter is the line's one diagnostic: what its words before it say is read
      # only for what they name, a line that names nothing before it names nothing, but
      # a `program` line, delimiters aside, declares a program it cannot name.
      assert entries == [
               {:declared, 1, %{kind: :global, name: "g"}},
               {:declared, 2, %{kind: :instance, name: "m1"}},
               {:declared, 3, %{kind: :connection, instance: "m2", member: "start"}},
               {:declared, 5, %{kind: :instance, name: nil}},
               {:declared, 6, %{kind: :task, name: "fast"}},
               {:declared, 7, %{kind: :instance, name: "m5"}}
             ]
    end
  end

  describe "printing, and what a line can say" do
    test "print/1 writes each entry in one canonical form, on its own line when it has one" do
      entries = [
        %Logex.Configuration.Task{name: "fast", interval: 10, priority: 1},
        %Logex.Configuration.Task{name: "t", interval: nil, priority: nil},
        %Logex.Configuration.Task{name: "trip", single: "estop", priority: 0},
        %Logex.Configuration.Task{name: "parts", single: "m1.q", interval: 1000, priority: 2},
        # M4-2: `continuous` straight after the name, `watchdog` last.
        %Logex.Configuration.Task{name: "main", continuous: true, watchdog: 200},
        %Logex.Configuration.Task{
          name: "all",
          continuous: true,
          single: "x",
          interval: 5,
          priority: 3,
          watchdog: 9
        },
        %Logex.Configuration.Task{name: "slow", interval: 50, priority: 2, watchdog: 500},
        %Global{name: "k1", type: :bool, at: "panel.q.0"},
        %Global{name: "sp", type: :dint, initial: 1200},
        %Global{name: "g", type: :bool, initial: 1, at: "panel.q.1"},
        %Instance{name: "m1", type: "motor", task: "fast"},
        %Instance{name: "m2", type: "motor"},
        %Connection{instance: "m1", member: "start", to: "k1"},
        %Connection{instance: "m1", member: "t1.pre", to: 0}
      ]

      text = """
      task fast interval 10 priority 1
      task t
      task trip single estop priority 0
      task parts single m1.q interval 1000 priority 2
      task main continuous watchdog 200
      task all continuous single x interval 5 priority 3 watchdog 9
      task slow interval 50 priority 2 watchdog 500
      var_global k1 bool at panel.q.0
      var_global sp dint 1200
      var_global g bool 1 at panel.q.1
      program m1 motor with fast
      program m2 motor
      m1.start k1
      m1.t1.pre 0
      """

      assert Text.print(entries) == text
      assert Text.print([]) == ""

      # With no line, from Elixir, on lines 1, 2, 3 and on; read back, each has that line.
      assert Text.read(text) ==
               {:ok, Enum.with_index(entries, 1) |> Enum.map(fn {e, l} -> %{e | line: l} end)}

      # With lines, as a file gives them, each on its own line and the lines between left
      # empty, so the text reads back to the very entries.
      {:ok, lined} =
        Text.read(
          "\n\nVAR_GLOBAL  K  BOOL  AT panel.i.0 // a button\n\n\nProgram M x  With  T\n" <>
            "  TASK T PRIORITY 3"
        )

      assert Text.print(lined) ==
               "\n\nvar_global K bool at panel.i.0\n\n\nprogram M x with T\ntask T priority 3\n"

      assert Text.read(Text.print(lined)) == {:ok, lined}
    end

    test "an entry no line can say raises ArgumentError, from entries!/1 and print/1 alike" do
      a = %Global{name: "a", type: :bool}
      m1 = %Instance{name: "m1", type: "motor"}
      start = %Connection{instance: "m1", member: "start", to: 0}
      fast = %Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}

      for {entry, rule} <- [
            {{:declared, 1, %{kind: :global, name: "a"}}, kind_rule()},
            {Map.delete(a, :at), kind_rule()},
            {Map.put(m1, :note, "x"), kind_rule()},
            {%{a | line: 0}, "a line is a positive integer, or nil for an entry built in Elixir"},
            {%{start | line: 1.0},
             "a line is a positive integer, or nil for an entry built in Elixir"},
            {%{a | name: "a b"}, "a name lexes as one name token"},
            {%{a | name: :a}, "a name lexes as one name token"},
            {%{a | at: "%ix0.0"}, "a name lexes as one name token"},
            {%{a | type: :float},
             "a global's type is :bool, :sint, :int, :dint, :lint, :usint, :uint, :udint, :ulint, :real, :lreal, :byte, :word, :dword or :lword, or an array of one, as in `{:array, :int, [8]}`"},
            {%{a | initial: 1.0}, "a number is an integer"},
            {%{m1 | type: "a b"}, "a name lexes as one name token"},
            {%{m1 | task: "a b"}, "a name lexes as one name token"},
            {%{m1 | task: :fast}, "a name lexes as one name token"},
            {%{m1 | type: "With"},
             "a program's type is not `with`, in any case: a line reads that word as its " <>
               "keyword"},
            {Map.delete(fast, :priority), kind_rule()},
            {%{fast | line: -1},
             "a line is a positive integer, or nil for an entry built in Elixir"},
            {%{fast | name: "t.1 x"}, "a name lexes as one name token"},
            {%{fast | name: nil}, "a name lexes as one name token"},
            {%{fast | interval: 1.5}, "a number is an integer"},
            {%{fast | priority: :high}, "a number is an integer"},
            # M2-6: a task's single, one name token, and no input's word, which a line reads
            # as the next input.
            {%{fast | single: "a b"}, "a name lexes as one name token"},
            {%{fast | single: :estop}, "a name lexes as one name token"},
            {%{fast | single: "Interval"}, single_rule()},
            # M4-2: a watchdog is a number, a continuous task true or false, and neither
            # word names a task or a single.
            {%{fast | watchdog: 1.5}, "a number is an integer"},
            {%{fast | watchdog: "50"}, "a number is an integer"},
            {%{fast | continuous: nil}, "a task's continuous is true or false"},
            {%{fast | continuous: "true"}, "a task's continuous is true or false"},
            {%{fast | name: "Watchdog"}, name_rule()},
            {%{fast | name: "CONTINUOUS"}, name_rule()},
            {%{fast | single: "watchdog"}, single_rule()},
            {%{fast | single: "Continuous"}, single_rule()},
            # A keyword a line reads in a task's name place.
            {%{fast | name: "INTERVAL"}, name_rule()},
            {%{fast | name: "priority"}, name_rule()},
            {%{start | instance: "m1.x"},
             "a connection's instance has no `.`: its first `.` begins the member"},
            {%{start | member: "start."}, "a name lexes as one name token"},
            {%{start | member: ""}, "a name lexes as one name token"},
            {%{start | member: :start}, "a name lexes as one name token"},
            {%{start | to: "x y"}, "a name lexes as one name token"},
            # M5-10: a constant may be a real, `m1.sp 37.5`, so a float is one; a real
            # global's real initial value is one its type holds, since decision 601 (RV-34)
            # `0.1` in a `real` among them, which the line spells as its nearest value.
            {%{start | to: [1]}, "a connection is to a global, by its name, or to a constant"},
            {%{a | type: :real, initial: 1.0e39},
             "a real global's real initial value is one its type holds, within its range and " <>
               "not written as 0.0"},
            {%{a | type: :real, initial: 1.0e-40},
             "a real global's real initial value is one its type holds, within its range and " <>
               "not written as 0.0"},
            {%{start | to: {:global, "g"}},
             "a connection is to a global, by its name, or to a constant"},
            # A keyword a line reads in a global's name place: no line can say these.
            {%{a | name: "AT"},
             "a global's name is not `at`, `bool`, `byte`, `dint`, `dword`, `int`, `lint`, `lreal`, `lword`, `non_retain`, `real`, `retain`, `sint`, `udint`, `uint`, `ulint`, `usint` or `word`, in any case: a line reads that " <>
               "word as its keyword"},
            {%{a | name: "bool"},
             "a global's name is not `at`, `bool`, `byte`, `dint`, `dword`, `int`, `lint`, `lreal`, `lword`, `non_retain`, `real`, `retain`, `sint`, `udint`, `uint`, `ulint`, `usint` or `word`, in any case: a line reads that " <>
               "word as its keyword"},
            {%{a | name: "Dint"},
             "a global's name is not `at`, `bool`, `byte`, `dint`, `dword`, `int`, `lint`, `lreal`, `lword`, `non_retain`, `real`, `retain`, `sint`, `udint`, `uint`, `ulint`, `usint` or `word`, in any case: a line reads that " <>
               "word as its keyword"}
          ] do
        assert_raise ArgumentError, unsaid(rule, entry), fn -> Text.entries!([m1, entry]) end
        assert_raise ArgumentError, unsaid(rule, entry), fn -> Text.print([entry]) end
      end

      # And what a line can say is taken, the words of other places among it.
      said = [
        %Logex.Configuration.Task{name: "with", interval: nil, priority: 0},
        %Logex.Configuration.Task{name: "task", interval: 2_147_483_648, priority: nil},
        %Global{name: "program", type: :dint, initial: 0, at: "at"},
        %Global{name: "var_global", type: :bool, at: "panel.i.0"},
        %Global{name: "interval", type: :bool, at: "task.i.0"},
        %Instance{name: "at", type: "bool"},
        %Instance{name: "priority", type: "task", task: "interval"},
        %Connection{instance: "bool", member: "at.0", to: "dint"},
        %Connection{instance: "with", member: "task", to: "priority"},
        # M3-3 (decision 97): a negative number lexes, so a line can say one in each place
        # a number goes, for check/1 to judge.
        %Logex.Configuration.Task{name: "slow", interval: -10, priority: -1},
        # M4-2: a watchdog a line can say, for check/1 to judge, and a continuous task.
        %Logex.Configuration.Task{name: "w", priority: 1, watchdog: -5, continuous: true},
        %Logex.Configuration.Task{name: "x", watchdog: 0},
        %Global{name: "offset", type: :dint, initial: -2_147_483_648},
        %Connection{instance: "m1", member: "sp", to: -5}
      ]

      assert Text.entries!(said) == said
      assert Text.read(Text.print(said)) == {:ok, Enum.map(Enum.with_index(said, 1), &lined/1)}
    end

    test "a nil among an array's initial values raises ArgumentError, from entries!/1 and " <>
           "print/1 alike" do
      for initial <- [[nil], [1, nil, 2], [1, 2, nil]] do
        entry = %Global{name: "g", type: {:array, :int, [3]}, initial: initial}

        message =
          unsaid(
            "an array global's initial value is nil or a list of its elements' values",
            entry
          )

        assert_raise ArgumentError, message, fn -> Text.entries!([entry]) end
        assert_raise ArgumentError, message, fn -> Text.print([entry]) end
      end
    end

    # Decision 717: read/1 refuses the line print/1 wrote for each of these.
    test "a connection to an element's instance raises ArgumentError, from entries!/1 and " <>
           "print/1 alike" do
      for instance <- ["k1[1]", "k1[n]", "k1[1,2]"] do
        entry = %Connection{instance: instance, member: "sp", to: 0}

        message =
          unsaid("a connection's instance is named whole, never by one of its elements", entry)

        assert_raise ArgumentError, message, fn -> Text.entries!([entry]) end
        assert_raise ArgumentError, message, fn -> Text.print([entry]) end

        assert_raise ArgumentError, message, fn ->
          Text.print(%Logex.Configuration{
            name: "c",
            tasks: [],
            globals: [],
            instances: [],
            connections: [entry]
          })
        end
      end

      assert_raise ArgumentError,
                   "not an entry a configuration file can say: a connection's instance is " <>
                     "named whole, never by one of its elements, got: " <>
                     "%Logex.Configuration.Connection{instance: \"k1[1]\", member: \"sp\", " <>
                     "to: 0, line: nil}",
                   fn -> Text.print([%Connection{instance: "k1[1]", member: "sp", to: 0}]) end

      # An element is still a member and the other end, and the brackets an instance's,
      # a type's, a task's and a global's name, each read back.
      said = [
        %Connection{instance: "m1", member: "a[1].b", to: "k1[1]"},
        %Instance{name: "k1[1]", type: "motor"}
      ]

      assert Text.read(Text.print(said)) == {:ok, Enum.map(Enum.with_index(said, 1), &lined/1)}
    end

    test "a number of more than 10,000 characters raises ArgumentError in every place an " <>
           "entry holds one" do
      most = Integer.pow(10, 10_000) - 1
      least = -(Integer.pow(10, 9_999) - 1)

      places = fn n ->
        [
          %Logex.Configuration.Task{name: "t", interval: n},
          %Logex.Configuration.Task{name: "t", priority: n},
          %Logex.Configuration.Task{name: "t", watchdog: n},
          %Global{name: "g", type: :dint, initial: n},
          %Global{name: "g", type: :lreal, initial: n},
          %Global{name: "g", type: {:array, :dint, [2]}, initial: [1, n]},
          %Global{name: "g", type: {:array, :dint, [2, n]}},
          %Connection{instance: "m1", member: "sp", to: n}
        ]
      end

      for n <- [most, least], entry <- places.(n) do
        assert Text.entries!([entry]) == [entry]
        assert Text.read(Text.print([entry])) == {:ok, [%{entry | line: 1}]}
      end

      rule = "a number is written in at most 10000 characters, its `-` among them"

      for n <- [most + 1, least - 1], entry <- places.(n) do
        message = "not an entry a configuration file can say: #{rule}, got: "

        for call <- [&Text.entries!/1, &Text.print/1] do
          error = assert_raise ArgumentError, fn -> call.([entry]) end
          assert Exception.message(error) == message <> Logex.Lexer.inspected(entry)
        end
      end

      assert_raise ArgumentError,
                   "not an entry a configuration file can say: a number is written in at " <>
                     "most 10000 characters, its `-` among them, got: " <>
                     "%Logex.Configuration.Global{name: \"g\", type: :dint, initial: " <>
                     "100000000000000000000000… (10001 characters), at: nil, line: nil, " <>
                     "retain: nil}",
                   fn -> Text.print([%Global{name: "g", type: :dint, initial: most + 1}]) end

      assert_raise ArgumentError,
                   "not an entry a configuration file can say: a number is written in at " <>
                     "most 10000 characters, its `-` among them, got: " <>
                     "%Logex.Configuration.Task{name: \"t\", single: nil, interval: " <>
                     "-10000000000000000000000… (10001 characters), priority: nil, " <>
                     "watchdog: nil, continuous: false, line: nil}",
                   fn ->
                     Text.print([%Logex.Configuration.Task{name: "t", interval: least - 1}])
                   end
    end

    test "lines are nil from Elixir, or rise one entry a line, as the text gives them" do
      m = fn name, line -> %Instance{name: name, type: "motor", line: line} end

      for {entries, bad, rule} <- [
            {[m.("m1", 1), m.("m2", 1)], m.("m2", 1), ", and this one comes after line 1"},
            {[m.("m1", 9), m.("m2", 4)], m.("m2", 4), ", and this one comes after line 9"},
            {[m.("m1", 3), m.("m2", nil)], m.("m2", nil), ", and this one comes after line 3"},
            {[m.("m1", nil), m.("m2", 3)], m.("m1", nil),
             ", and no line is nil beside one that is not"}
          ] do
        message =
          unsaid(
            "lines are nil for entries built in Elixir, or rise from entry to entry, one " <>
              "entry a line#{rule}",
            bad
          )

        assert_raise ArgumentError, message, fn -> Text.entries!(entries) end
        assert_raise ArgumentError, message, fn -> Text.print(entries) end
      end

      assert Text.entries!([m.("m1", nil), m.("m2", nil)]) == [m.("m1", nil), m.("m2", nil)]
      assert Text.entries!([m.("m1", 2), m.("m2", 7)]) == [m.("m1", 2), m.("m2", 7)]
    end

    test "every entry entries!/1 takes prints to text that reads back to it, keywords included" do
      :rand.seed(:exsss, {41, 42, 43})
      words = Text.keywords() ++ Enum.map(Text.keywords(), &String.capitalize/1)
      names = words ++ ["m1", "fast", "g", "Panel", "x_1", "panel.i.0", "a.b"]

      results =
        for _ <- 1..3000 do
          entries = for _ <- 1..Enum.random(1..3), do: any_entry(names)

          try do
            assert Text.entries!(entries) == entries
            numbered = Enum.map(Enum.with_index(entries, 1), &lined/1)
            assert Text.read(Text.print(entries)) == {:ok, numbered}
            assert Text.read(Text.print(numbered)) == {:ok, numbered}
            :taken
          rescue
            ArgumentError -> :refused
          end
        end

      # Both halves are reached: the property is not vacuous.
      assert :taken in results and :refused in results
    end

    test "everything read/1 reads, entries!/1 takes, and it prints back to the same text's " <>
           "entries" do
      # Every line of one to four words from a small vocabulary, M2-2's, M2-3's, M2-6's and
      # M4-2's words among them: read/1 never raises, and what it reads is what a line can
      # say.
      vocabulary =
        ~w(task var_global program Interval priority AT bool dint with single x m1.a panel.i.0 5) ++
          ~w[continuous WatchDog (]

      sources =
        for n <- 1..4,
            words <- words(vocabulary, n),
            do: Enum.join(words, " ")

      read =
        for source <- sources, reduce: 0 do
          count ->
            read_back(Text.read(source), source, count)
        end

      assert read > 100
    end
  end

  describe "host mistakes" do
    test "every public function of the text refuses a host mistake with ArgumentError" do
      improper = [%Global{name: "a", type: :bool} | :x]

      for {call, message} <- [
            {fn -> Text.read(:plant) end,
             "Logex.Configuration.Text.read/1 takes source text as a binary, got: :plant"},
            {fn -> Text.read(~c"program m1 motor") end,
             "Logex.Configuration.Text.read/1 takes source text as a binary, got: " <>
               ~s(~c"program m1 motor")},
            {fn -> Text.print(:entries) end,
             "Logex.Configuration.Text.print/1 takes a %Logex.Configuration{} or a list of " <>
               "entries, got: :entries"},
            {fn -> Text.entries!(%{}) end, "entries must be a list, got: %{}"},
            {fn -> Text.print(improper) end, "entries must be a list, got: #{inspect(improper)}"},
            {fn -> Text.entries!(improper) end,
             "entries must be a list, got: #{inspect(improper)}"}
          ] do
        assert_raise ArgumentError, message, call
      end
    end

    test "nothing but ArgumentError escapes entries!/1 or print/1, whatever they are given" do
      :rand.seed(:exsss, {29, 30, 31})

      for _ <- 1..2000, call <- [&Text.entries!/1, &Text.print/1] do
        given =
          case Enum.random(1..3) do
            1 -> for _ <- 1..Enum.random(0..3)//1, do: junk_entry()
            2 -> junk()
            3 -> [junk_entry() | junk()]
          end

        try do
          call.(given)
        rescue
          ArgumentError -> :refused
        end
      end
    end
  end

  describe "reserved words, by file kind (§4.8, decision 10)" do
    test "a configuration file's words are read as its keywords, in any case, where a line " <>
           "reads them" do
      for word <- ["at", "bool", "dint"], shown <- [word, String.upcase(word)] do
        assert [_] = errors("var_global #{shown} dint"), "#{shown} was taken as a global's name"
      end

      for word <- ["interval", "priority", "watchdog"], shown <- [word, String.upcase(word)] do
        assert [_] = errors("task #{shown} 10"), "#{shown} was taken as a task's name"
      end

      # M4-2: `continuous` names no task and no single, and is read as itself after a name.
      for shown <- ["continuous", "CONTINUOUS"] do
        assert [_] = errors("task #{shown}"), "#{shown} was taken as a task's name"
        assert [_] = errors("task t single #{shown}"), "#{shown} was taken as a single"

        assert {:ok, [%Logex.Configuration.Task{continuous: true}]} =
                 Text.read("task main #{shown}"),
               "#{shown} did not make the task continuous"
      end

      for shown <- ["with", "WITH"] do
        assert [_] = errors("program m1 #{shown} fast"), "#{shown} was taken as a program type"

        assert {:ok, [%Instance{task: "fast"}]} = Text.read("program m1 motor #{shown} fast"),
               "#{shown} did not name the task"
      end

      for word <- ["var_global", "program"], shown <- [word, String.upcase(word)] do
        assert {:ok, [_]} = Text.read("#{shown} x bool"),
               "#{shown} did not start its line"
      end

      assert {:ok, [%Logex.Configuration.Task{name: "x"}]} = Text.read("TASK x"),
             "TASK did not start its line"
    end

    # Decision 298: the qualifiers, `retain` and `non_retain`, are the one pair a
    # configuration file shares with a program's reserved words, so they are left out here
    # and pinned reserved in both below.
    test "and none is reserved in a program" do
      for word <- Text.keywords() -- (Logex.Declarations.type_words() ++ ~w(retain non_retain)) do
        assert {:ok, _} = Logex.compile("var #{word} bool\nxic #{word} ote #{word}", name: "p")
      end
    end
  end

  # An entry of every kind, from `names`: some a line can say, and some it cannot.
  defp any_entry(names) do
    pick = fn -> Enum.random(names) end

    case Enum.random(1..4) do
      1 ->
        %Global{
          name: pick.(),
          type: Enum.random([:bool, :dint]),
          initial: Enum.random([nil, 0, 7]),
          at: Enum.random([nil, pick.(), "panel.i.0"])
        }

      2 ->
        %Instance{name: pick.(), type: pick.(), task: Enum.random([nil, nil, pick.(), "fast"])}

      4 ->
        %Logex.Configuration.Task{
          name: pick.(),
          single: Enum.random([nil, nil, pick.()]),
          interval: Enum.random([nil, 0, 10, 2_147_483_648]),
          priority: Enum.random([nil, 0, 1, 65_536]),
          watchdog: Enum.random([nil, 0, 50, -5, 2_147_483_648]),
          continuous: Enum.random([false, false, true])
        }

      3 ->
        %Connection{
          instance: pick.(),
          member: Enum.random([pick.(), "0", "t1.pre"]),
          to: Enum.random([pick.(), 0, 1200])
        }
    end
  end

  defp lined({entry, line}), do: %{entry | line: line}

  # The words a line reads in a task's name place and its single's, M4-2's among them.
  defp name_rule,
    do:
      "a task's name is not `continuous`, `interval`, `priority`, `single` or `watchdog`, in " <>
        "any case: a line reads that word as its keyword"

  defp single_rule,
    do:
      "a task's single is not `continuous`, `interval`, `priority`, `single` or `watchdog`, " <>
        "in any case: a line reads that word as its keyword"

  defp words(_vocabulary, 0), do: [[]]

  defp words(vocabulary, n),
    do: for(word <- vocabulary, rest <- words(vocabulary, n - 1), do: [word | rest])

  defp read_back({:ok, entries}, source, count) do
    assert Text.entries!(entries) == entries, source
    assert Text.read(Text.print(entries)) == {:ok, entries}, source
    count + 1
  end

  defp read_back({:error, [%Diagnostic{} | _], entries}, source, count) do
    said = Enum.reject(entries, &match?({:declared, _, _}, &1))
    assert Text.read(Text.print(said)) == {:ok, said}, source
    count
  end

  # Junk for the totality test: any term, and terms shaped almost like entries.
  defp junk,
    do:
      Enum.random([
        nil,
        0,
        -1,
        1.5,
        :a,
        "",
        "m1",
        "a b",
        "AT",
        "x.y",
        "panel.i.0",
        <<255>>,
        [],
        %{},
        [:a | :b],
        {:x}
      ])

  defp junk_entry do
    case Enum.random(1..8) do
      1 ->
        %Global{
          name: junk(),
          type: Enum.random([:bool, :dint, junk()]),
          initial: junk(),
          at: junk(),
          line: Enum.random([nil, 1, 0, junk()])
        }

      2 ->
        %Instance{name: junk(), type: junk(), task: junk(), line: Enum.random([nil, 2, junk()])}

      3 ->
        %Connection{
          instance: Enum.random(["m1", junk()]),
          member: junk(),
          to: junk(),
          line: Enum.random([nil, 3])
        }

      4 ->
        %Logex.Configuration.Task{
          name: Enum.random(["t", junk()]),
          interval: junk(),
          priority: Enum.random([1, junk()]),
          watchdog: Enum.random([nil, 50, junk()]),
          continuous: Enum.random([false, true, junk()]),
          line: Enum.random([nil, 4, junk()])
        }

      5 ->
        Map.delete(%Global{name: "a", type: :bool}, Enum.random([:name, :type, :at, :line]))

      6 ->
        %{__struct__: Enum.random([Global, "x", :nope]), line: 1}

      7 ->
        junk()

      8 ->
        {:declared, 1, %{kind: :global, name: "a"}}
    end
  end
end
