defmodule Logex.ValidationTest do
  @moduledoc """
  M1-2: `instructionize/2` checks every instruction against its operand signature and
  returns located diagnostics instead of raising. M1-3: it reads the declaration lines
  into a tag table and checks every operand against it. Each case is here, driven from
  source text, and each asserts the whole diagnostic list, so a missing, extra or
  cascading diagnostic fails as surely as a wrong one.
  """
  use ExUnit.Case, async: true

  # Decision 192: a counter's slot names every type word it runs, the plain words first,
  # then each width in the type table's order.
  @runs_ctu "a ctu, ctud, ctu_int, ctud_int, ctu_lint, ctud_lint, ctu_udint, ctud_udint, ctu_ulint or ctud_ulint"
  @runs_ctd "a ctd, ctud, ctd_int, ctud_int, ctd_lint, ctud_lint, ctd_udint, ctud_udint, ctd_ulint or ctud_ulint"

  # Decision 351: what a rung of empty groups alone after line 1 is told.
  @empty_groups_after_1 "a rung of empty groups alone, after line 1, writes nothing and jumps " <>
                          "nowhere: a group holds no instruction until a leg has one. A newline " <>
                          "ends a rung, so a rung's conditions and its outputs go on one line, " <>
                          "as in `xic start ( xio stop | xic jog ) ote motor`"

  # M2-4: what a var_external named by a configuration file's keyword is told.
  @keyword "is a keyword of a configuration file, where a var_external's global is " <>
             "declared, so it cannot name a var_external"

  # M2-5: what Logex.Declarations.check/1 says an unknown function block type is not.
  @given "and the types Logex.compile/2 gives for a function block's file"

  # M3-2: logex's own type words, as an unknown type's message lists them: the elementary
  # types, then every built-in function block type, each set in order.
  @has "logex has `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, " <>
         "`real`, `lreal`, `byte`, `word`, `dword`, `lword`, " <>
         "`ctd`, `ctd_dint`, `ctd_int`, `ctd_lint`, `ctd_udint`, `ctd_ulint`, " <>
         "`ctu`, `ctu_dint`, `ctu_int`, `ctu_lint`, `ctu_udint`, `ctu_ulint`, " <>
         "`ctud`, `ctud_dint`, `ctud_int`, `ctud_lint`, `ctud_udint`, `ctud_ulint`, " <>
         "`rto`, `rto_ltime`, `tof`, `tof_ltime`, `ton`, `ton_ltime`, `tp` and `tp_ltime`"

  # The same from Elixir, each named as the value that declares it.
  # M5-5: an alias of a counter is named once, as the value its plain word gives (decision
  # 163).
  @has_elixir "logex has :bool, :sint, :int, :dint, :lint, :usint, :uint, :udint, :ulint, :real, :lreal, :byte, :word, :dword, :lword, " <>
                "Logex.FbType.ctd(), Logex.FbType.ctd_int(), Logex.FbType.ctd_lint(), " <>
                "Logex.FbType.ctd_udint(), Logex.FbType.ctd_ulint(), " <>
                "Logex.FbType.ctu(), Logex.FbType.ctu_int(), Logex.FbType.ctu_lint(), " <>
                "Logex.FbType.ctu_udint(), Logex.FbType.ctu_ulint(), " <>
                "Logex.FbType.ctud(), Logex.FbType.ctud_int(), Logex.FbType.ctud_lint(), " <>
                "Logex.FbType.ctud_udint(), Logex.FbType.ctud_ulint(), " <>
                "Logex.FbType.rto(), Logex.FbType.rto_ltime(), " <>
                "Logex.FbType.tof(), Logex.FbType.tof_ltime(), " <>
                "Logex.FbType.ton(), Logex.FbType.ton_ltime(), " <>
                "Logex.FbType.tp() and Logex.FbType.tp_ltime()"

  alias Logex.Compiler

  # The operand-shape cases below are about instructions, not tags, so their tags are
  # declared from Elixir and every line they assert stays where M1-2 put it.
  @declared Enum.map(~w(aa bb cc dd src x a b mov bst nxb), &Logex.Tag.new!(&1, :bool))

  describe "the cases that used to raise or pass silently" do
    test "an unknown mnemonic is named, with its line" do
      assert errors("zzz aa") == ["line 1: unknown instruction `zzz`"]
    end

    test "an extra tag operand is read as the next instruction, and named" do
      assert errors("xic aa bb") == ["line 1: unknown instruction `bb`"]
    end

    test "an extra literal operand, or a literal where an instruction starts, is named" do
      assert errors("xic aa 7 ote bb") == ["line 1: expected an instruction, found `7`"]
      assert errors("123 aa") == ["line 1: expected an instruction, found `123`"]
    end

    test "a missing operand is counted" do
      assert errors("ote") == ["line 1: `ote` expects 1 operand (a tag), found none"]

      assert errors("move src") == [
               "line 1: `move` expects 2 operands (a value, then a tag), found 1"
             ]
    end

    test "a mnemonic is never taken as an operand" do
      # The worst case: no exception, and a coil became a tag called `ote`.
      assert errors("move src ote") == [
               "line 1: `move` expects 2 operands (a value, then a tag), found 1 " <>
                 "before the instruction `ote`",
               "line 1: `ote` expects 1 operand (a tag), found none"
             ]

      # Stopping at the mnemonic keeps the instruction after it intact.
      assert errors("move src ote bb") == [
               "line 1: `move` expects 2 operands (a value, then a tag), found 1 " <>
                 "before the instruction `ote`"
             ]
    end

    test "a branch group is never taken as an operand" do
      assert errors("ote ( xic a )") == [
               "line 1: `ote` expects 1 operand (a tag), found none before a branch group"
             ]

      # After the group, `b` is where an instruction starts, and is reported as one: the
      # writer may have meant it as move's destination or as a new instruction.
      assert errors("move ( xic a ) b") == [
               "line 1: `move` expects 2 operands (a value, then a tag), found none " <>
                 "before a branch group",
               "line 1: unknown instruction `b`"
             ]
    end

    test "a literal where a tag must go is named" do
      assert errors("ote 7") == ["line 1: `ote` expects a tag, found `7`"]
      assert errors("OTE 7") == ["line 1: `OTE` expects a tag, found `7`"]
      assert errors("move 1 2") == ["line 1: `move` expects a tag, found `2`"]
    end
  end

  describe "mnemonics" do
    test "are matched in any case" do
      assert run("XIC aa Ote bb", %{"aa" => 1}) == %{"aa" => 1, "bb" => 1}
    end

    test "are reserved in any case: none may name a tag" do
      # Two diagnostics, because which mistake was made cannot be known: `OTE` meant as
      # a tag, or two forgotten operands. Both say only what is there.
      assert errors("xic OTE") == [
               "line 1: `xic` expects 1 operand (a tag), found none before the instruction `OTE`",
               "line 1: `OTE` expects 1 operand (a tag), found none"
             ]
    end

    test "the old `mov` is not an alias: it is named, and pointed at `move`" do
      message = "unknown instruction `mov` — did you mean `move`? (renamed to its IEC name)"
      assert errors("mov 1 aa") == ["line 1: " <> message]

      assert errors("xic bb ote cc\nMOV aa cc") == [
               "line 2: " <> String.replace(message, "`mov`", "`MOV`")
             ]
    end

    test "`mov` is an ordinary tag name again" do
      assert run("xic mov ote x", %{"mov" => 1}) == %{"mov" => 1, "x" => 1}
    end

    test "a tag may still be named after an old branch keyword" do
      assert run("xic bst ote nxb", %{"bst" => 1}) == %{"bst" => 1, "nxb" => 1}
    end
  end

  describe "diagnostics" do
    test "are all reported, in source order, each with its own line" do
      assert errors("zzz\nxic aa ote bb\n( xic cc | ote 7 )\nqqq") == [
               "line 1: unknown instruction `zzz`",
               "line 3: `ote` expects a tag, found `7`",
               "line 4: unknown instruction `qqq`"
             ]

      assert errors("xic aa ote bb\note") == [
               "line 2: `ote` expects 1 operand (a tag), found none"
             ]

      assert errors("zzz\n7 aa") == [
               "line 1: unknown instruction `zzz`",
               "line 2: expected an instruction, found `7`"
             ]
    end

    test "come from every leg of a branch group, in order" do
      assert errors("( ote 7 | xic aa )") == ["line 1: `ote` expects a tag, found `7`"]

      assert errors("( zzz | qqq )") == [
               "line 1: unknown instruction `zzz`",
               "line 1: unknown instruction `qqq`"
             ]
    end

    test "skip what follows a word that is not an instruction, up to the next one" do
      # The instruction the skip stops at has a mistake of its own, so a skip that went
      # too far would hide it.
      assert errors("zzz aa 7 bb ote 7") == [
               "line 1: unknown instruction `zzz`",
               "line 1: `ote` expects a tag, found `7`"
             ]

      assert errors("xic aa 7 ote 7") == [
               "line 1: expected an instruction, found `7`",
               "line 1: `ote` expects a tag, found `7`"
             ]

      assert errors("zzz aa OTE 7") == [
               "line 1: unknown instruction `zzz`",
               "line 1: `OTE` expects a tag, found `7`"
             ]

      assert errors("zzz aa ( xic bb ) qqq") == [
               "line 1: unknown instruction `zzz`",
               "line 1: unknown instruction `qqq`"
             ]
    end

    test "the old branch keywords name the migration, in any case" do
      assert errors("BST xic aa") == [
               "line 1: `BST` is no longer a keyword — branches are written `( … | … )`"
             ]
    end
  end

  describe "the IR" do
    test "every instruction carries its mnemonic's line" do
      assert {:ok, %Logex.Program{rungs: [{:rung, [{:xic, 3, _}, {:move, 3, _}]}]}} =
               compile("\n\nxic aa move 1 bb")
    end

    test "declaration lines become the tag table, not rungs" do
      assert {:ok, %Logex.Program{rungs: [{:rung, [{:xic, 3, _}, {:move, 3, _}]}], tags: tags}} =
               source_compile("var_input go bool\nvar_output sp dint 1200\nxic go move 0 sp")

      assert tags == %{
               "go" => %Logex.Tag{name: "go", type: :bool, section: :var_input, line: 1},
               "sp" => %Logex.Tag{
                 name: "sp",
                 type: :dint,
                 section: :var_output,
                 initial: 1200,
                 line: 2
               }
             }
    end
  end

  describe "the entry check (OE-1): only a tree Logex.Parser.parse/1 could produce" do
    # Decision 28: a tree built as data that no text could have said is a host mistake,
    # refused before any stage reads it, by an ArgumentError naming the first node that
    # parse/1 could not have produced. Logex.Parser.well_formed!/1 states the shape.
    @refused "not a tree Logex.Parser.parse/1 can produce: "

    defp refused(tree, message, declared \\ []) do
      assert_raise ArgumentError, @refused <> message, fn ->
        Compiler.instructionize(tree, declared)
      end
    end

    defp rungs(rungs), do: {:routine, {:rungs, rungs}}

    # A good rung on line 1, so a broken node is never the first thing the walk meets.
    @good {:rung, [{:name, 1, "xic"}, {:name, 1, "aa"}]}

    test "a tree that is not {:routine, {:rungs, rungs}}, checked before declared" do
      for tree <- [:motor, {:routine, []}, {:routine, {:rungs, :x}}, {:rungs, []}, [@good]] do
        refused(tree, "a tree is {:routine, {:rungs, rungs}}, got: #{inspect(tree)}")
      end

      refused(:motor, "a tree is {:routine, {:rungs, rungs}}, got: :motor", :not_a_list)
    end

    test "an empty rung, or a rung of no known shape" do
      for rung <- [{:rung, []}, {:rung, :x}, {:rung, [{:name, 1, "a"}], 1}, :x, []] do
        refused(
          rungs([@good, rung]),
          "a rung is {:rung, elements}, with one element or more, got: #{inspect(rung)}"
        )
      end
    end

    test "an element of no known shape, an instruction of the IR among them" do
      for element <- [{:xic, 2, [{:name, 2, "aa"}]}, {:name, 2}, {:name, 2, "a", 2}, "xic", nil] do
        refused(
          rungs([@good, {:rung, [{:name, 2, "xic"}, element]}]),
          "an element is {:name, line, word}, {:int_lit, line, n}, " <>
            "{:int_lit, line, n, spelling}, {:real_lit, line, x}, {:real_lit, line, x, spelling} " <>
            "or {:branches, legs}, got: #{inspect(element)}"
        )
      end
    end

    # Decision 202: a spelled literal's spelling is the one text that lexes as it, so a
    # tree holds one exactly where parse/1 would: never the plain decimal of its value,
    # never one of another value, two tokens, a name, or anything but a binary.
    test "a spelled literal whose spelling is not one literal token of its value, spelled" do
      for literal <- [
            {:int_lit, 2, 255, "255"},
            {:int_lit, 2, -5, "-5"},
            {:int_lit, 2, 255, "16#fe"},
            {:int_lit, 2, 7, "7 7"},
            {:int_lit, 2, 7, "a"},
            {:int_lit, 2, 7, "8#7"},
            {:int_lit, 2, 7, ~c"007"},
            {:int_lit, 2, 7, nil},
            {:int_lit, 2, 0, "-0 "}
          ] do
        refused(
          rungs([@good, {:rung, [{:name, 2, "move"}, literal, {:name, 2, "aa"}]}]),
          "a literal's spelling lexes as one literal token of its value, other than the " <>
            "value's plain decimal, got: #{inspect(literal)}"
        )
      end

      for literal <- [{:int_lit, 2, 7.0, "007"}, {:int_lit, 2, "7", "007"}] do
        refused(
          rungs([@good, {:rung, [{:name, 2, "move"}, literal, {:name, 2, "aa"}]}]),
          "a literal is an integer, got: #{inspect(literal)}"
        )
      end

      refused(
        rungs([@good, {:rung, [{:name, 2, "move"}, {:int_lit, 0, 255, "16#ff"}]}]),
        "a line is a positive integer, got: {:int_lit, 0, 255, \"16#ff\"}"
      )

      refused(
        rungs([@good, {:rung, [{:name, 2, "move"}, {:int_lit, 3, 255, "16#ff"}]}]),
        "a rung is one line, and this one began on line 2, got: {:int_lit, 3, 255, \"16#ff\"}"
      )

      # Each spelling parse/1 keeps is taken, and compiles to the program its value gives.
      for {spelling, value} <- [{"16#ff", 255}, {"007", 7}, {"-0", 0}, {"1_000", 1000}] do
        tree =
          rungs([{:rung, [{:name, 1, "move"}, {:int_lit, 1, value, spelling}, {:name, 1, "d"}]}])

        assert Logex.Parser.well_formed!(tree) == tree
        assert {:ok, _} = Compiler.instructionize(tree, [Logex.Tag.new!("d", :dint)])
      end
    end

    test "a name whose word does not lex as one name token" do
      for word <- ["a b", "", "7", "t1.", "a//b", "é", "a\n", "(", :aa, ~c"aa", 7] do
        name = {:name, 2, word}

        refused(
          rungs([@good, {:rung, [{:name, 2, "xic"}, name]}]),
          "a name's word lexes as one name token, got: #{inspect(name)}"
        )
      end

      # The lexer is the rule, so a name with `.` parts is a name, as in source.
      tree = rungs([{:rung, [{:name, 1, "xic"}, {:name, 1, "t1.dn"}, {:name, 1, "ote"}]}])
      assert {:error, _undeclared} = Compiler.instructionize(tree)
    end

    test "a literal that is not an integer, in a declaration line too" do
      for value <- [1.5, :x, "1", nil] do
        literal = {:int_lit, 2, value}
        message = "a literal is an integer, got: #{inspect(literal)}"

        refused(rungs([@good, {:rung, [{:name, 2, "move"}, literal, {:name, 2, "aa"}]}]), message)

        refused(
          rungs([{:rung, [{:name, 2, "var"}, {:name, 2, "k"}, {:name, 2, "dint"}, literal]}]),
          message
        )
      end

      # The lexer reads any number of digits, so a literal of any size is a tree, and the
      # compiler says what it does not fit.
      tree = rungs([{:rung, [{:name, 1, "move"}, {:int_lit, 1, 10 ** 40}, {:name, 1, "aa"}]}])

      assert {:error, [%Logex.Diagnostic{message: "`move` writes `1" <> _}]} =
               Compiler.instructionize(tree, @declared)
    end

    # M3-3 (decision 97): a negative literal lexes, so a tree may hold one, as `parse/1`
    # gives it, in a rung and in a declaration line alike.
    test "a negative literal is a tree's, as `-5` lexes" do
      declared = [Logex.Tag.new!("k", :dint)]

      for value <- [-1, -2_147_483_648, -(10 ** 40)] do
        tree = rungs([{:rung, [{:name, 1, "eq"}, {:int_lit, 1, value}, {:name, 1, "k"}]}])
        assert Logex.Parser.well_formed!(tree) == tree
        assert {_ok_or_error, _} = Compiler.instructionize(tree, declared)
      end

      {:ok, tokens, _} = Compiler.tokenize("var k dint -5\nvar x bool\neq k -5 ote x")
      assert {:ok, tree} = Compiler.parse(tokens)
      assert {:ok, program} = Compiler.instructionize(tree)
      assert program.tags["k"].initial == -5
    end

    test "a branch group with no legs, which differs from one with an empty leg" do
      for group <- [{:branches, []}, {:branches, :x}, {:branches, {[]}}] do
        refused(
          rungs([@good, {:rung, [group, {:name, 2, "ote"}, {:name, 2, "aa"}]}]),
          "a branch group is {:branches, legs}, with one leg or more: `( )` is one empty " <>
            "leg, got: #{inspect(group)}"
        )
      end

      # One empty leg is `( )`, a jumper.
      tree = rungs([{:rung, [{:branches, [[]]}, {:name, 1, "ote"}, {:name, 1, "aa"}]}])
      assert {:ok, _} = Compiler.instructionize(tree, @declared)
    end

    test "a leg that is not a list of elements" do
      for leg <- [:x, {:name, 2, "aa"}, nil] do
        refused(
          rungs([@good, {:rung, [{:branches, [[], leg]}, {:name, 2, "ote"}, {:name, 2, "aa"}]}]),
          "a leg is a list of elements, got: #{inspect(leg)}"
        )
      end
    end

    test "a line that is not a positive integer, on a name or a literal, in a group too" do
      for line <- [nil, 0, -3, 1.0, "2", :two] do
        name = {:name, line, "aa"}
        literal = {:int_lit, line, 5}
        message = &"a line is a positive integer, got: #{inspect(&1)}"

        refused(rungs([{:rung, [name]}]), message.(name))
        refused(rungs([{:rung, [literal]}]), message.(literal))
        refused(rungs([{:rung, [{:branches, [[], [{:branches, [[name]]}]]}]}]), message.(name))
      end
    end

    test "a rung over two lines, in a group nested in another too" do
      refused(
        rungs([@good, {:rung, [{:name, 2, "xic"}, {:name, 3, "aa"}]}]),
        ~s|a rung is one line, and this one began on line 2, got: {:name, 3, "aa"}|
      )

      deep = {:branches, [[{:name, 2, "xic"}], [{:branches, [[], [{:int_lit, 1, 7}]]}]]}

      refused(
        rungs([{:rung, [deep]}]),
        "a rung is one line, and this one began on line 2, got: {:int_lit, 1, 7}"
      )
    end

    test "two rungs on one line, or out of order" do
      later = {:rung, [{:name, 1, "ote"}, {:name, 1, "bb"}]}

      refused(
        rungs([@good, later]),
        ~s|each rung starts on a line of its own, after line 1, got: {:name, 1, "ote"}|
      )

      refused(
        rungs([{:rung, [{:name, 3, "xic"}, {:name, 3, "aa"}]}, @good]),
        ~s|each rung starts on a line of its own, after line 3, got: {:name, 1, "xic"}|
      )

      # From text, two rungs are on two lines, and the second `ote` is warned about; as two
      # rungs on one line built as data, it went unwarned before the entry check.
      assert source_warnings("var a bool\nxic a ote a\nxio a ote a") == [
               "line 3: warning: `a` already has an `ote` on line 2: the last one in the scan " <>
                 "decides it"
             ]
    end

    test "a rung of nothing but empty groups carries no line, but stands on a line of its own" do
      jumper = {:rung, [{:branches, [[], [{:branches, [[]]}]]}]}
      on = &{:rung, [{:name, &1, "ote"}, {:name, &1, "aa"}]}

      # From text: `ote aa`, then `( | ( ) )`, then `ote aa` on the line after: well formed,
      # and since decision 351 refused as a rung that writes nothing, at the first line
      # each can stand on.
      assert {:error,
              [
                %Logex.Diagnostic{
                  line: 2,
                  message: "a rung of empty groups alone, after line 1, " <> _
                }
              ]} =
               Compiler.instructionize(rungs([on.(1), jumper, on.(3)]), @declared)

      assert {:error,
              [
                %Logex.Diagnostic{
                  line: 1,
                  message: "a rung of empty groups alone, at the start, " <> _
                },
                %Logex.Diagnostic{
                  line: 2,
                  message: "a rung of empty groups alone, at the start, " <> _
                }
              ]} = Compiler.instructionize(rungs([jumper, jumper, on.(3)]), @declared)

      refused(
        rungs([on.(1), jumper, on.(2)]),
        ~s|each rung starts on a line of its own, after line 2, got: {:name, 2, "ote"}|
      )

      refused(
        rungs([jumper, on.(1)]),
        ~s|each rung starts on a line of its own, after line 1, got: {:name, 1, "ote"}|
      )
    end

    test "an improper list of rungs, of elements or of legs" do
      for tree <- [
            {:routine, {:rungs, [@good | :x]}},
            rungs([@good, {:rung, [{:name, 2, "ote"} | :x]}]),
            rungs([@good, {:rung, [{:branches, [[] | :x]}]}]),
            rungs([@good, {:rung, [{:branches, [[{:name, 2, "ote"} | :x]]}]}])
          ] do
        refused(tree, "every list in it ends in [], got a list ending in: :x")
      end
    end
  end

  describe "declaration lines (M1-3)" do
    test "section and type words match in any case; the tag keeps its own" do
      assert {:ok, %Logex.Program{tags: %{"Start" => %Logex.Tag{section: :var_input}}}} =
               source_compile("VAR_INPUT Start BOOL\nVar Run Bool\nxic Start ote Run")
    end

    test "a tag declared twice is named, with the first declaration's line" do
      assert source_errors("var a bool\nvar a dint") == [
               "line 2: `a` is declared twice: first on line 1"
             ]
    end

    test "two tags differing only in case are an error" do
      assert source_errors("var a bool\nvar A bool") == [
               "line 2: `A` and `a` (line 1) differ only in case: tags are case-sensitive, " <>
                 "so these would be two tags"
             ]
    end

    test "a declaration after the first rung is named, and still declares its tag" do
      assert source_errors("var a bool\nxic a ote b\nvar b bool") == [
               "line 3: `var` after the first rung (line 2): declarations come first"
             ]
    end

    test "diagnostics from declaration lines and from rungs come in line order" do
      assert source_errors("var a bool\nzzz\nvar b bool\nyyy") == [
               "line 2: unknown instruction `zzz`",
               "line 3: `var` after the first rung (line 2): declarations come first",
               "line 4: unknown instruction `yyy`"
             ]
    end

    test "a section word where an instruction starts is named as a declaration" do
      assert source_errors("var aa bool\nxic aa var bb") == [
               "line 2: `var` starts a declaration, which is a line of its own before the first rung"
             ]
    end

    test "every malformed line is named, each with its own line" do
      assert source_errors(
               "var b\nvar c dintt\nvar e bool 2\nvar f dint 3000000000\nvar ote bool\n" <>
                 "var Bool bool\nvar var_input bool\nvar 7 bool\nvar g bool 1 2\nvar x 5\n" <>
                 "var\nvar_input i bool 1\nvar h ( xic a )\nvar retain non_retain r bool\n" <>
                 "var p q bool"
             ) == [
               "line 1: `b` needs a type, as in `var b bool` or `var b dint`",
               "line 2: unknown type `dintt`: #{@has} — did you mean `dint`?",
               "line 3: `e` is a bool: its initial value must be 0 or 1, found `2`",
               "line 4: `f` is a dint: `3000000000` is outside -2147483648 to 2147483647",
               "line 5: `ote` is an instruction and cannot name a tag",
               "line 6: `Bool` is a type and cannot name a tag",
               "line 7: `var_input` is a keyword and cannot name a tag",
               "line 8: expected a tag name after `var`, found `7`",
               "line 9: unexpected `2` after the declaration of `g`",
               "line 10: `x` needs a type before its initial value `5`",
               "line 11: `var` needs a tag name and a type, as in `var fault bool`",
               "line 12: `i` is a var_input: its value comes from outside, so it takes no initial value",
               "line 13: a declaration cannot hold a branch group",
               # M6-1: `var retain r bool` is a line since `retain` landed (decision 267), and
               # the two qualifiers on one line are this line's mistake in its place.
               "line 14: a declaration takes `retain` or `non_retain`, not both: found " <>
                 "`retain` and `non_retain`",
               "line 15: `var` declares one tag: found `p` and `q` before the type"
             ]
    end

    test "a dint's largest value, and a bool's 0 and 1, are initial values" do
      assert {:ok, %Logex.Program{tags: tags}} =
               source_compile(
                 "var lo dint 0\nvar hi dint 2147483647\nvar t bool 1\nvar f bool 0\nxic t ote f"
               )

      assert Map.new(tags, fn {name, tag} -> {name, tag.initial} end) ==
               %{"lo" => 0, "hi" => 2_147_483_647, "t" => 1, "f" => 0}
    end
  end

  describe "declaration lines, the rarer shapes (M1-3)" do
    # A name with `.` parts is one token since PLAN.md §5's rule landed, and the `.` is for
    # members, so it names no tag. Until M1-6 declares members, using one is undeclared.
    test "a name with a `.` cannot be declared, and is undeclared where it is used" do
      assert source_errors("var t1.dn bool\nvar word.3 dint\nvar a bool\nxic t1.dn ote a") == [
               "line 1: `t1.dn` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`",
               "line 2: `word.3` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`",
               "line 4: `t1` is not declared"
             ]

      # Refused for its name even with no type, rather than told to add one.
      assert source_errors("var m1.t1.acc\nvar_input x.y 5\nvar a bool\nxic a ote a") == [
               "line 1: `m1.t1.acc` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`",
               "line 2: `x.y` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`"
             ]
    end

    test "a line breaking two rules gets both, in order" do
      assert source_errors("var ote bool 2") == [
               "line 1: `ote` is an instruction and cannot name a tag",
               "line 1: `ote` is a bool: its initial value must be 0 or 1, found `2`"
             ]

      assert source_errors("xic a ote a\nvar b") == [
               "line 1: `a` is not declared",
               "line 2: `var` after the first rung (line 1): declarations come first",
               "line 2: `b` needs a type, as in `var b bool` or `var b dint`"
             ]
    end

    test "a branch group anywhere in a declaration gets one message" do
      assert source_errors("var ( xic a )\nvar g bool ( xic a )\nvar h bool 1 ( xic a )") == [
               "line 1: a declaration cannot hold a branch group",
               "line 2: a declaration cannot hold a branch group",
               "line 3: a declaration cannot hold a branch group"
             ]
    end

    test "anything after a declaration's type and initial value is named" do
      assert source_errors("var g bool x\nvar h bool 1 x") == [
               "line 1: unexpected `x` after the declaration of `g`",
               "line 2: unexpected `x` after the declaration of `h`"
             ]
    end

    test "a reserved word where the tag name belongs is named for what it is" do
      assert source_errors("var bool\nvar dint 5\nvar xic\nvar var\nvar Ote bool") == [
               "line 1: `var` needs a tag name before the type `bool`, as in `var fault bool`",
               "line 2: `var` needs a tag name before the type `dint`, as in `var fault dint`",
               "line 3: `xic` is an instruction and cannot name a tag",
               "line 4: `var` is a keyword and cannot name a tag",
               "line 5: `Ote` is an instruction and cannot name a tag"
             ]
    end

    # M3-2: every built-in function block type is named, from Logex.FbType.builtins/0, and
    # the nearest of logex's type words is suggested, a built-in or an elementary one.
    test "an unknown type is told logex's type words, and the nearest of them" do
      assert source_errors("var h tpp\nvar b bol\nvar c ctud2\nvar r rtoo\nvar t timer") == [
               "line 1: unknown type `tpp`: #{@has} — did you mean `tp`?",
               "line 2: unknown type `bol`: #{@has} — did you mean `bool`?",
               "line 3: unknown type `ctud2`: #{@has} — did you mean `ctud`?",
               "line 4: unknown type `rtoo`: #{@has} — did you mean `rto`?",
               "line 5: unknown type `timer`: #{@has}"
             ]
    end

    test "two names before the type are named, however the line goes on" do
      assert source_errors("var p q bool 1\nvar p q r bool\nvar p q ote") == [
               "line 1: `var` declares one tag: found `p` and `q` before the type",
               "line 2: `var` declares one tag: found `p` and `q` before the type",
               "line 3: unknown type `q`: #{@has}"
             ]
    end

    # M6-1 (decision 267): `retain` qualifies a line in any case, where until then the line
    # was refused, and the line's words are quoted as written, the qualifier among them.
    test "`retain` is recognised in any case, and the section word is quoted as written" do
      assert source_errors("VAR RETAIN r bool\nVAR b\nVAR RETAIN c\nxic r ote r") == [
               "line 2: `b` needs a type, as in `VAR b bool` or `VAR b dint`",
               "line 3: `c` needs a type, as in `VAR RETAIN c bool` or `VAR RETAIN c dint`"
             ]

      assert {:ok, %Logex.Program{tags: %{"r" => %Logex.Tag{retain: :retain}}}} =
               source_compile("VAR RETAIN r bool\nxic r ote r")

      assert source_errors("VAR a bool\nxic a ote a\nVAR b bool") == [
               "line 3: `VAR` after the first rung (line 2): declarations come first"
             ]
    end

    test "a late declaration cites the first rung's own line, or none when it has none" do
      assert source_errors("var a bool\n( xic a ) ote a\nxic a ote a\nvar b bool") == [
               "line 4: `var` after the first rung (line 2): declarations come first"
             ]

      # Since decision 351 a rung of empty groups alone writes nothing, and is refused too,
      # at the first line it can stand on.
      assert source_errors("var a bool\n( )\nxic a ote a\nvar b bool") == [
               "line 2: " <> @empty_groups_after_1,
               "line 4: `var` after the first rung: declarations come first"
             ]

      assert source_errors("var a bool\n( )\nvar b bool") == [
               "line 2: " <> @empty_groups_after_1,
               "line 3: `var` after the first rung: declarations come first"
             ]
    end

    test "a type word where an instruction starts is an unknown instruction" do
      assert source_errors("bool a") == ["line 1: unknown instruction `bool`"]
    end

    test "the dint range ends exactly at 2147483647" do
      assert source_errors("var f dint 2147483648\nvar d dint\nmove 2147483648 d") == [
               "line 1: `f` is a dint: `2147483648` is outside -2147483648 to 2147483647",
               "line 3: `move` writes `2147483648` into `d`, a dint: it is outside -2147483648 to 2147483647"
             ]
    end

    test "after a clash the first declaration is the one in the table" do
      assert source_errors("var a bool\nvar a dint\nxic a ote a") == [
               "line 2: `a` is declared twice: first on line 1"
             ]

      assert source_errors("var a bool\nvar A bool\nxic A ote a") == [
               "line 2: `A` and `a` (line 1) differ only in case: tags are case-sensitive, " <>
                 "so these would be two tags",
               "line 3: `A` is not declared — did you mean `a`? (tags are case-sensitive)"
             ]
    end

    test "Logex.Declarations.split/2 gives its diagnostics in line order" do
      {:ok, tokens, _} = Compiler.tokenize("var a bool\nvar a bool\nvar b dintt")
      {:ok, {:routine, {:rungs, rungs}}} = Compiler.parse(tokens)
      {_tags, [], diagnostics, _untyped} = Logex.Declarations.split(rungs)
      assert Enum.map(diagnostics, & &1.line) == [2, 3]
    end
  end

  describe "strictness (M1-3): every tag a rung uses is declared" do
    test "an undeclared tag is named once, at its first use, with the nearest declared name" do
      assert source_errors("var_input start bool\nvar m bool\nxic strat ote m\nxic strat ote m") ==
               ["line 3: `strat` is not declared — did you mean `start`?"]
    end

    test "a tag far from every declared name gets no suggestion" do
      assert source_errors("var_input start bool\nxic start ote horn") ==
               ["line 2: `horn` is not declared"]
    end

    test "a tag differing from a declared one only in case is named as such" do
      assert source_errors("var motor bool\nxic Motor ote motor") == [
               "line 2: `Motor` is not declared — did you mean `motor`? (tags are case-sensitive)"
             ]
    end

    test "is checked in every leg of a branch group" do
      assert source_errors("var a bool\n( xic a | xic zz ) ote a") == [
               "line 2: `zz` is not declared"
             ]
    end

    test "a near miss is suggested, and a far one is not" do
      assert source_errors("var start bool\nxic stort ote start") == [
               "line 2: `stort` is not declared — did you mean `start`?"
             ]

      assert source_errors("var lamp bool\nxic lmp_x ote lamp") == [
               "line 2: `lmp_x` is not declared"
             ]

      # Either side of the 0.8 cut-off: a Jaro distance of 0.815, and of 0.790.
      assert source_errors("var stop bool\nxic stop_hold ote stop") == [
               "line 2: `stop_hold` is not declared — did you mean `stop`?"
             ]

      assert source_errors("var start bool\nxic stat_pb ote start") == [
               "line 2: `stat_pb` is not declared"
             ]

      # Either side of the cut-off among names of one length: 0.810 and 0.783.
      assert source_errors("var pump_on bool\nxic pxxp_on ote pump_on") == [
               "line 2: `pxxp_on` is not declared — did you mean `pump_on`?"
             ]

      assert source_errors("var stop bool\nxic stort ote stop") == [
               "line 2: `stort` is not declared"
             ]
    end

    test "the how-to note needs a program with no declaration at all, and survives other errors" do
      assert source_errors("xic zz ote a", [Logex.Tag.new!("a", :bool)]) == [
               "line 1: `zz` is not declared"
             ]

      assert source_errors("zzz\nxic a") == [
               "line 1: unknown instruction `zzz`",
               "line 2: `a` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as in `var a bool` or `var a dint`)"
             ]
    end

    test "a program that declares nothing is told how, once" do
      assert source_errors("xic a ote b") == [
               "line 1: `a` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as in `var a bool` or `var a dint`)",
               "line 1: `b` is not declared"
             ]
    end

    test "a name with a `.` is not told to declare itself; the next name is" do
      assert source_errors("xic t1.dn ote b") == [
               "line 1: `t1` is not declared",
               "line 1: `b` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as in `var b bool` or `var b dint`)"
             ]
    end

    test "a name a `ton` runs is shown the one declaration that fits it" do
      assert source_errors("ton t1 5000\nxic t1.dn ote lamp") == [
               "line 1: `t1` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var t1 ton`)",
               "line 2: `lamp` is not declared"
             ]
    end

    test "so is a timer first used as a member, or whole as a bool, that a `ton` runs" do
      assert source_errors("xio t1.dn ton t1 1000\nxic t1.dn ote pulse") == [
               "line 1: `t1` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var t1 ton`)",
               "line 2: `pulse` is not declared"
             ]

      assert source_errors("xic t1 ote x\nton t1 5000") == [
               "line 1: `t1` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var t1 ton`)",
               "line 1: `x` is not declared"
             ]
    end

    test "a program whose declarations were all wrong is not told it declares nothing" do
      # Since M2-5 `a`'s own use is excused, as the use of a line refused for its type.
      assert source_errors("var a dintt\nxic a ote a") == [
               "line 1: unknown type `dintt`: #{@has} — did you mean `dint`?"
             ]

      assert source_errors("var a dintt\nxic a ote b") == [
               "line 1: unknown type `dintt`: #{@has} — did you mean `dint`?",
               "line 2: `b` is not declared"
             ]
    end
  end

  # One mistake, one message (M2-5, docs/organisation.md §4.10 "Declarations"): a line
  # refused for its type word declares nothing, and its name's uses are not each reported
  # as undeclared, as a recursive declaration's are not, so a misspelled block name gives
  # one message.
  describe "a declaration whose type is unknown (M2-5)" do
    test "excuses its name's uses, wherever and however they are made" do
      assert source_errors(
               "var a dintt\nvar t1 timer\nvar c dintt 5\nvar d foo bar\nvar b bool\n" <>
                 "xic a ote b\nxic b ote a\n( xic c | xio d ) ote b\n" <>
                 "xic b ton t1 500\nxic t1.dn ote b\nxic b ote e\nvar e ints\nxic e ote b"
             ) == [
               "line 1: unknown type `dintt`: #{@has} — did you mean `dint`?",
               "line 2: unknown type `timer`: #{@has}",
               "line 3: unknown type `dintt`: #{@has} — did you mean `dint`?",
               "line 4: unknown type `foo`: #{@has}",
               "line 12: `var` after the first rung (line 6): declarations come first",
               "line 12: unknown type `ints`: #{@has} — did you mean `int`?"
             ]
    end

    test "excuses its own name only, as written" do
      assert source_errors("var a dintt\nvar b bool\nxic A ote b\nxic a ote b") == [
               "line 1: unknown type `dintt`: #{@has} — did you mean `dint`?",
               "line 3: `A` is not declared"
             ]
    end

    test "a line refused for anything but its type word excuses nothing" do
      assert source_errors(
               "var p q bool\nvar r retain bool\nvar c bool 2\nvar d\nvar x bool\n" <>
                 "xic p ote x\nxic q ote x\nxic r ote x\nxic retain ote x\n" <>
                 "xic c ote x\nxic d ote x"
             ) == [
               "line 1: `var` declares one tag: found `p` and `q` before the type",
               # M6-1: a qualifier after the name is this line's mistake, where until then
               # `var retain r bool` was refused (decision 267).
               "line 2: `retain` comes straight after the section word, as in " <>
                 "`var retain count dint`",
               "line 3: `c` is a bool: its initial value must be 0 or 1, found `2`",
               "line 4: `d` needs a type, as in `var d bool` or `var d dint`",
               "line 6: `p` is not declared",
               "line 7: `q` is not declared",
               # Since M6-2's review the line refused for its qualifier alone declares `r`,
               # its uses checked, as `c`'s refused for its initial value alone does
               # (provisional reading 2), where until then line 8 was told `r` is not
               # declared.
               # M6-1: `retain` is a keyword, reserved, where until then it was a name.
               "line 9: `xic` expects a tag, found the keyword `retain`",
               "line 11: `d` is not declared"
             ]
    end

    # M5-13's review (provisional): a scalar's line refused for its initial value alone
    # declares its tag with none, as an array refused for its initial list is, so its uses
    # are checked as any tag's, and told nothing of being undeclared.
    test "a scalar refused for its initial value alone is declared with none, its uses checked" do
      assert source_errors(
               "var r int 40000\nvar f real 1.0e-40\nvar c bool 2\nvar_external e int 5\n" <>
                 "var_output x bool\nvar_output y real\n" <>
                 "move r y\nadd f 1.0 y\nxic c ote x\nmove e y\nxic f ote x"
             ) == [
               "line 1: `r` is an int: `40000` is outside -32768 to 32767",
               "line 2: `f` is a real: `1.0e-40` is too near 0.0 for a real, whose smallest " <>
                 "above 0.0 is 1.1754943508222875e-38: it would be written as 0.0",
               "line 3: `c` is a bool: its initial value must be 0 or 1, found `2`",
               "line 4: `e` is a var_external: its value is the configuration's global of " <>
                 "that name, so it takes no initial value",
               "line 11: `xic` reads a bool, but `f` is a real (declared on line 2)"
             ]

      # Its line broken after its value, it declares nothing, as before.
      assert source_errors("var r int 5 7\nvar_output y int\nmove r y") == [
               "line 1: unexpected `7` after the declaration of `r`",
               "line 3: `r` is not declared"
             ]
    end
  end

  # M2-4: a program's declaration of a configuration's global (docs/naming.md,
  # `var_external`). Its binding to a global is a configuration's check
  # (Logex.Configuration), and its value at run time the scheduler's (Logex.Runtime).
  describe "var_external (M2-4)" do
    test "declares a bool or a dint that logic reads and writes, its section in any case" do
      assert {:ok, %Logex.Program{tags: tags, warnings: []}} =
               source_compile(
                 "var_external estop bool\nVAR_EXTERNAL Speed dint\nvar_output k bool\n" <>
                   "xic estop ote k\nxic k otl estop\nmove 5 Speed\neq Speed 5 otu estop"
               )

      assert Map.new(tags, fn {name, tag} -> {name, {tag.section, tag.type, tag.initial}} end) ==
               %{
                 "estop" => {:var_external, :bool, nil},
                 "Speed" => {:var_external, :dint, nil},
                 "k" => {:var_output, :bool, nil}
               }
    end

    test "is reserved in a program's file, in any case, as every section word is" do
      assert source_errors("var var_external bool\nvar Var_External bool") == [
               "line 1: `var_external` is a keyword and cannot name a tag",
               "line 2: `Var_External` is a keyword and cannot name a tag"
             ]
    end

    test "takes no initial value, no instance, and no name a configuration file reserves" do
      assert source_errors(
               "var_external a bool 1\nvar_external b dint 0\nvar_external t1 ton\n" <>
                 "var_external task bool\nvar_external Interval dint\nvar_external PRIORITY bool\n" <>
                 "var_external with bool\nvar_external program bool\nvar_external var_global bool\n" <>
                 "var_external at bool\nvar_external Bool bool\nvar_external c\n" <>
                 "var_output k bool\nxic t1.dn ote k"
             ) == [
               "line 1: `a` is a var_external: its value is the configuration's global of that " <>
                 "name, so it takes no initial value",
               "line 2: `b` is a var_external: its value is the configuration's global of that " <>
                 "name, so it takes no initial value",
               "line 3: `t1` is a ton: an instance is the program's own, declared with `var`, " <>
                 "as in `var t1 ton`, not with `var_external`",
               "line 4: `task` #{@keyword}",
               "line 5: `Interval` #{@keyword}",
               "line 6: `PRIORITY` #{@keyword}",
               "line 7: `with` #{@keyword}",
               "line 8: `program` #{@keyword}",
               "line 9: `var_global` #{@keyword}",
               "line 10: `at` #{@keyword}",
               "line 11: `Bool` is a type and cannot name a tag",
               "line 12: `c` needs a type, as in `var_external c bool` or `var_external c dint`"
             ]
    end

    # M2-6 reserves `single` in a configuration file, which breaks a var_external so named;
    # a tag of any other section may still be called it.
    test "`single`, a task line's word, names no var_external, in any case" do
      assert source_errors(
               "var_external single bool\nvar_external SINGLE dint\nvar_output k bool\nxic k ote k"
             ) ==
               ["line 1: `single` #{@keyword}", "line 2: `SINGLE` #{@keyword}"]

      assert {:ok, %Logex.Program{}} =
               source_compile("var_input single bool\nvar_output out bool\nxic single ote out")
    end

    # M4-2: `continuous` and `watchdog`, a task line's words too.
    test "`continuous` and `watchdog`, a task line's words, name no var_external, in any case" do
      assert source_errors(
               "var_external continuous bool\nvar_external WATCHDOG dint\nvar_output k bool\n" <>
                 "xic k ote k"
             ) ==
               ["line 1: `continuous` #{@keyword}", "line 2: `WATCHDOG` #{@keyword}"]

      assert {:ok, %Logex.Program{}} =
               source_compile(
                 "var_input watchdog bool\nvar_output continuous bool\nxic watchdog ote continuous"
               )
    end

    test "a configuration file's keyword still names a tag of any other section" do
      assert {:ok, %Logex.Program{}} =
               source_compile(
                 "var task bool\nvar_input with bool\nvar_output at bool\nxic with ote at\n" <>
                   "xic at ote task"
               )
    end

    test "from Elixir, by the same rules" do
      assert Logex.Tag.new!("estop", :bool, :var_external) ==
               %Logex.Tag{name: "estop", type: :bool, section: :var_external}

      for {args, message} <- [
            {["e", :bool, :var_external, 0],
             "`e` is a var_external: its value is the configuration's global of that name, " <>
               "so it takes no initial value"},
            {["Task", :dint, :var_external], "`Task` #{@keyword}"},
            {["t1", Logex.FbType.ton(), :var_external],
             "`t1` is a ton: an instance is the program's own, declared with `var`, as in " <>
               "`var t1 ton`, not with `var_external`"}
          ] do
        assert_raise ArgumentError, message, fn -> apply(Logex.Tag, :new!, args) end
      end
    end

    test "one no rung uses is warned about, as any tag is" do
      assert source_warnings("var_external estop bool\nvar_output k bool\nxic k ote k") == [
               "line 1: warning: `estop` is declared but no rung uses it"
             ]
    end
  end

  describe "types and roles (M1-3)" do
    test "a dint on a contact or coil is named, with its declaration" do
      assert source_errors("var d dint\nvar b bool\nxic d ote b\nxic b ote d") == [
               "line 3: `xic` reads a bool, but `d` is a dint (declared on line 1)",
               "line 4: `ote` writes a bool, but `d` is a dint (declared on line 1)"
             ]
    end

    test "xio, otl and otu take only a bool, as xic and ote do" do
      assert source_errors("var d dint\nvar b bool\nxic b xio d ote b\nxic b otl d\nxic b otu d") ==
               [
                 "line 3: `xio` reads a bool, but `d` is a dint (declared on line 1)",
                 "line 4: `otl` writes a bool, but `d` is a dint (declared on line 1)",
                 "line 5: `otu` writes a bool, but `d` is a dint (declared on line 1)"
               ]
    end

    test "logic cannot write a var_input, by any instruction that writes" do
      assert source_errors(
               "var_input i bool\nvar_input n dint\nvar b bool\n" <>
                 "xic b ote i\nxic b otl i\nxic b otu i\nmove 5 n"
             ) == [
               "line 4: `ote` writes `i`, a var_input (declared on line 1): logic must not write an input",
               "line 5: `otl` writes `i`, a var_input (declared on line 1): logic must not write an input",
               "line 6: `otu` writes `i`, a var_input (declared on line 1): logic must not write an input",
               "line 7: `move` writes `n`, a var_input (declared on line 2): logic must not write an input"
             ]
    end

    test "logic may read a var_input and read and write a var_output" do
      assert {:ok, _} =
               source_compile("var_input i bool\nvar_output o bool\n( xic i | xic o ) ote o")
    end

    # M5-3 (decision 147): `move` computes in its destination's type, so its source widens
    # into it or is refused; a bool and an integer have no conversion between them.
    test "move takes a source its destination's type holds, and no bool for an integer" do
      assert source_errors("var b bool\nvar d dint\nmove b d\nmove d b\nmove d d\nmove b b") == [
               "line 3: `move` writes `b`, a bool, into `d`, a dint: a bool does not widen into " <>
                 "a dint, and logex has no conversion between them",
               "line 4: `move` writes `d`, a dint, into `b`, a bool: a dint does not widen into " <>
                 "a bool, and logex has no conversion between them"
             ]
    end

    test "a literal must fit the tag move writes it into" do
      assert source_errors(
               "var b bool\nvar d dint\nmove 2 b\nmove 3000000000 d\n" <>
                 "move 1 b\nmove 0 b\nmove 2147483647 d"
             ) == [
               "line 3: `move` writes `2` into `b`, a bool: only 0 or 1 fit",
               "line 4: `move` writes `3000000000` into `d`, a dint: it is outside -2147483648 to 2147483647"
             ]
    end

    test "a literal where a tag must go is reported once, not range-checked too" do
      assert source_errors("var b bool\nxic b ote 7\nmove 3000000000 7") == [
               "line 2: `ote` expects a tag, found `7`",
               "line 3: `move` expects a tag, found `7`"
             ]
    end

    test "a keyword or type is not a tag" do
      assert source_errors("var b bool\nxic bool ote b\nxic VAR ote b\nmove Dint b") == [
               "line 2: `xic` expects a tag, found the type `bool`",
               "line 3: `xic` expects a tag, found the keyword `VAR`",
               "line 4: `move` expects a tag, found the type `Dint`"
             ]
    end

    test "a tag declared from Elixir is cited without a line" do
      declared = [Logex.Tag.new!("d", :dint), Logex.Tag.new!("i", :bool, :var_input)]

      assert source_errors("xic d ote i", declared) == [
               "line 1: `xic` reads a bool, but `d` is a dint",
               "line 1: `ote` writes `i`, a var_input: logic must not write an input"
             ]
    end
  end

  describe "warnings (M1-5): what compiles but is probably a mistake" do
    test "a tag declared but used by no rung, var_inputs included" do
      assert source_warnings(
               "var_input spare_in bool\nvar spare bool\nvar_output spare_out bool\n" <>
                 "var a bool\nxic a ote a"
             ) ==
               [
                 "line 1: warning: `spare_in` is declared but no rung uses it",
                 "line 2: warning: `spare` is declared but no rung uses it",
                 # Unused says more than unwritten, so a var_output no rung names gets this one.
                 "line 3: warning: `spare_out` is declared but no rung uses it"
               ]
    end

    test "a var_output a rung reads but none writes stays at its initial value" do
      assert source_warnings(
               "var_output lamp bool\nvar_output sp dint 1200\nvar_output m bool\n" <>
                 "var a dint\nxic lamp ote m\nmove sp a"
             ) == [
               "line 1: warning: `lamp` is a var_output, but no rung writes it: it stays at 0",
               "line 2: warning: `sp` is a var_output, but no rung writes it: it stays at 1200"
             ]
    end

    test "a var that is read and never written is not warned about" do
      assert source_warnings("var a bool\nvar b bool\nxic a ote b") == []
    end

    test "a var_output that only move, otl or otu writes is written" do
      assert source_warnings(
               "var a bool\nvar_output sp dint 1200\nvar_output on bool\nvar_output off bool\n" <>
                 "xic a move 5 sp\nxic a otl on\nxio a otu off"
             ) == []
    end

    test "a second ote on one tag cites the first, in its rung or on its line" do
      assert source_warnings(
               "var a bool\nvar m bool\nxic a ote m\n( xic a ote m | xio a )\nxic a ote m ote m"
             ) == [
               "line 4: warning: `m` already has an `ote` on line 3: the last one in the scan decides it",
               "line 5: warning: `m` already has an `ote` on line 3: the last one in the scan decides it",
               "line 5: warning: `m` already has an `ote` on line 3: the last one in the scan decides it"
             ]

      assert source_warnings("var a bool\nvar m bool\nxic a ote m ote m") == [
               "line 3: warning: `m` already has an `ote` in this rung: the last one in the scan decides it"
             ]
    end

    test "second ote warnings on one line come in rung order, however many there are" do
      # 40 tags, each given its second `ote` on one line in the reverse of their names'
      # order: an order taken from a map of more than 32 keys would not be this one.
      names = for i <- 40..1//-1, do: "m" <> String.pad_leading("#{i}", 2, "0")
      declarations = Enum.map_join(names, &"var #{&1} bool\n")
      firsts = "xic a " <> Enum.map_join(Enum.reverse(names), " ", &"ote #{&1}")
      seconds = "xic a " <> Enum.map_join(names, " ", &"ote #{&1}")

      assert source_warnings("var a bool\n" <> declarations <> firsts <> "\n" <> seconds) ==
               Enum.map(names, fn name ->
                 "line 43: warning: `#{name}` already has an `ote` on line 42: " <>
                   "the last one in the scan decides it"
               end)
    end

    test "a use inside a group nested in another group counts" do
      assert source_warnings("var a bool\nvar b bool\nxic a ( xio a | ( xic b | xio b ) ) ote a") ==
               []

      assert source_warnings(
               "var a bool\nvar m bool\nxic a ote m\nxic a ( xio a | ( xic a ote m | xio a ) )"
             ) == [
               "line 4: warning: `m` already has an `ote` on line 3: the last one in the scan decides it"
             ]
    end

    test "otl and otu may share a tag with an ote, as a latch and its reset do" do
      assert source_warnings("var a bool\nvar m bool\nxic a otl m\nxio a otu m\nxic m ote m") ==
               []
    end

    test "are in line order, stamped :validate, with severity :warning" do
      {:ok, program} =
        source_compile("var a bool\nvar m bool\nvar_output z bool\nxic a ote m\nxic a ote m")

      assert [%Logex.Diagnostic{line: 3}, %Logex.Diagnostic{line: 5}] = program.warnings

      assert Enum.all?(
               program.warnings,
               &match?(%Logex.Diagnostic{stage: :validate, severity: :warning}, &1)
             )
    end

    test "are given only when the program compiles" do
      assert {:error, diagnostics} = source_compile("var spare bool\nzzz")

      assert Enum.map(diagnostics, &Logex.Diagnostic.format/1) == [
               "line 2: unknown instruction `zzz`"
             ]
    end

    test "are never about a tag declared from Elixir" do
      declared = [Logex.Tag.new!("m", :bool), Logex.Tag.new!("unused", :bool, :var_output)]
      assert {:ok, %Logex.Program{warnings: []}} = source_compile("xic m ote m ote m", declared)
    end
  end

  # Decision 626 (RV-34): a `cal`'s write beside a coil or another `cal`'s, and a write but
  # a latch's of a bool a coil writes, are warned as two coils are, either first.
  describe "a write beside a coil (decision 626, RV-34)" do
    @later "the last one in the scan decides it"

    defp shared_warnings(source) do
      {:ok, seal} =
        Logex.compile("function_block seal\nvar_input s bool\nvar_output q bool\nxic s ote q",
          name: "seal"
        )

      {:ok, program} =
        Logex.compile(
          "var_input a bool\nvar_input i dint\nvar_input n dint\nvar belt bool\n" <>
            "var lamps bool[4]\nvar w word\nvar s1 seal\nvar s2 seal\n" <> source,
          name: "p",
          types: [seal]
        )

      for %Logex.Diagnostic{line: line, message: message} <- program.warnings,
          String.ends_with?(message, @later),
          do: {line, message}
    end

    test "a cal and an ote on one tag, either first" do
      assert shared_warnings("cal s1 a belt\nxic a ote belt") == [
               {10, "`belt` is already written by the `cal` on line 9: #{@later}"}
             ]

      assert shared_warnings("xic a ote belt\ncal s1 a belt") == [
               {10, "`belt` already has an `ote` on line 9: #{@later}"}
             ]
    end

    test "two cals on one tag, and a cal and a move" do
      assert shared_warnings("cal s1 a belt\ncal s2 a belt") == [
               {10, "`belt` is already written by the `cal` on line 9: #{@later}"}
             ]

      # Decision 645: the `cal` judged as its coil.
      assert shared_warnings("cal s1 a belt\nxic a move 0 belt") == [
               {10, "`belt` is already written by the `cal` on line 9: #{@later}"}
             ]

      assert shared_warnings("xic a move 0 belt\ncal s1 a belt") == [
               {10, "`belt` is already written by the `move` on line 9: #{@later}"}
             ]
    end

    test "a move and an ote on one bool, either first, a bool array's and a word's alike" do
      for {first, later, shown} <- [
            {"xic a move 1 belt", "xic a ote belt", "belt"},
            {"xic a move 1 lamps[2]", "xic a ote lamps[2]", "lamps[2]"},
            {"xic a move 1 w.0", "xic a ote w.0", "w.0"},
            {"xic a move 1 lamps[i]", "xic a ote lamps[i]", "lamps[i]"},
            {"xic a move 1 w.[n]", "xic a ote w.[n]", "w.[n]"},
            {"xic a not a belt", "xic a ote belt", "belt"}
          ] do
        [symbol | _] = first |> String.split() |> Enum.drop(2)

        assert shared_warnings(first <> "\n" <> later) == [
                 {10, "`#{shown}` is already written by the `#{symbol}` on line 9: #{@later}"}
               ]

        assert shared_warnings(later <> "\n" <> first) == [
                 {10, "`#{shown}` already has an `ote` on line 9: #{@later}"}
               ]
      end
    end

    test "two cals on a tag of any type, a cal and a move on a bool alone (decisions 645, 673)" do
      {:ok, gauge} =
        Logex.compile("function_block gauge\nvar_input s dint\nvar_output q dint\nmove s q",
          name: "gauge"
        )

      text = "var_input a bool\nvar n dint\nvar g1 gauge\nvar g2 gauge\n"

      told = fn rungs ->
        {:ok, program} = Logex.compile(text <> rungs, name: "p", types: [gauge])
        for %{line: line, message: m} <- program.warnings, m =~ @later, do: {line, m}
      end

      assert told.("cal g1 1 n\ncal g2 2 n") == [
               {6, "`n` is already written by the `cal` on line 5: #{@later}"}
             ]

      assert told.("cal g1 1 n\nxic a move 3 n") == []
    end

    # RV-34's review: a `cal`'s write of a bit, of a bit of an element or of an element
    # through a tag subscript is its coil in every rule of two coils, of a coil and a write
    # of its word or element whole and of a coil through a tag subscript, as an `ote`'s is;
    # on 0eb9909 each `cal` row here was taken unwarned. The `cal` is told "is already
    # written by the `cal`" where the `ote` is told "already has an `ote`".
    test "a cal's bit and element outputs warned as an ote's, either first" do
      text =
        "var_input a bool\nvar_input b bool\nvar s1 seal\nvar s2 seal\nvar w word\n" <>
          "var lamps bool[4]\nvar i dint\nvar j dint\nvar fl word[2]\n"

      {:ok, seal} =
        Logex.compile("function_block seal\nvar_input s bool\nvar_output q bool\nxic s ote q",
          name: "seal"
        )

      told = fn rungs ->
        {:ok, program} = Logex.compile(text <> rungs, name: "p", types: [seal])
        for %{line: line, message: m} <- program.warnings, m =~ @later, do: {line, m}
      end

      ote = "already has an `ote` on line 10"
      cal = "is already written by the `cal` on line 10"
      whole = "`w.3` is a bit of `w`, which the `move` on line 10 writes whole"
      element = "`fl[1].3` is a bit of `fl[1]`, which the `move` on line 10 writes whole"
      numbered = "`w.3` is a bit of `w`, and the `ote` on line 10 writes one bit of it, `w.[i]`, "
      through = "is in `lamps`, which the `%s` on line 10 may write through a tag subscript"

      for {first, later, told_later} <- [
            {"xic a ote w.3", "xic b move 0 w",
             "`w` is written whole by the `move`, and its bit `w.3` #{ote}"},
            {"xic a cal s1 b w.3", "xic b move 0 w",
             "`w` is written whole by the `move`, and its bit `w.3` #{cal}"},
            {"xic b move 0 w", "xic a ote w.3", whole},
            {"xic b move 0 w", "xic a cal s1 b w.3", whole},
            {"xic a ote fl[1].3", "xic b move 0 fl[1]",
             "`fl[1]` is written whole by the `move`, and its bit `fl[1].3` #{ote}"},
            {"xic a cal s1 b fl[1].3", "xic b move 0 fl[1]",
             "`fl[1]` is written whole by the `move`, and its bit `fl[1].3` #{cal}"},
            {"xic b move 0 fl[1]", "xic a ote fl[1].3", element},
            {"xic b move 0 fl[1]", "xic a cal s1 b fl[1].3", element},
            {"xic a ote w.3", "xic b ote w.[i]", "`w.3` #{ote}"},
            {"xic a cal s1 b w.3", "xic b ote w.[i]", "`w.3` #{cal}"},
            {"xic b ote w.[i]", "xic a ote w.3", numbered <> "which a tag numbers"},
            {"xic b ote w.[i]", "xic a cal s1 b w.3", numbered <> "which a tag numbers"},
            {"xic a ote lamps[i]", "xic b move 0 lamps[j]",
             "`lamps[j]` " <> String.replace(through, "%s", "ote")},
            {"xic a cal s1 b lamps[i]", "xic b move 0 lamps[j]",
             "`lamps[j]` " <> String.replace(through, "%s", "cal")},
            {"xic b move 0 lamps[j]", "xic a ote lamps[i]",
             "`lamps[i]` " <> String.replace(through, "%s", "move")},
            {"xic b move 0 lamps[j]", "xic a cal s1 b lamps[i]",
             "`lamps[i]` " <> String.replace(through, "%s", "move")}
          ] do
        rungs = first <> "\n" <> later
        assert {rungs, told.(rungs)} == {rungs, [{11, "#{told_later}: #{@later}"}]}
      end
    end

    # RV-34's review, its mutation table: a `cal`'s coil through a tag subscript and on a
    # member's word judged as a word array (decision 431), told once and in its own words.
    test "a cal's coils in an array and a member's word, told once, as the cal's" do
      text =
        "var_input a bool\nvar_input b bool\nvar_input i dint\nvar_input n dint\n" <>
          "var s1 seal\nvar s2 seal\nvar w word\nvar lamps bool[4]\nvar lc ctu[3]\n"

      {:ok, seal} =
        Logex.compile("function_block seal\nvar_input s bool\nvar_output q bool\nxic s ote q",
          name: "seal"
        )

      told = fn rungs ->
        {:ok, program} =
          Logex.compile(
            text <> rungs <> "\nxic a ctu lc[0] 3\nxic a ctu lc[1] 3\nxic a ctu lc[2] 3",
            name: "p",
            types: [seal]
          )

        for %{line: line, message: m} <- program.warnings, m =~ @later, do: {line, m}
      end

      for {rungs, warned} <- [
            # Two cals on a bit and on a bit a tag numbers: once, not again as a whole write.
            {"xic a cal s1 b w.3\nxic b cal s2 b w.[n]",
             "`w.3` is already written by the `cal` on line 10"},
            # A literal element, then a coil through a tag subscript: the cal named as a write.
            {"xic a cal s1 b lamps[2]\nxic b ote lamps[i]",
             "`lamps[i]` is in `lamps`, as `lamps[2]` is, which the `cal` on line 10 writes"},
            # A member's word of an element, judged as a word array, either first.
            {"xic a cal s1 b lc[1].pv.3\nxic b move 0 lc[i].pv",
             "`lc[i].pv` is in `lc`, as `lc[1].pv.3` is, which the `cal` on line 10 writes"},
            {"xic b move 0 lc[i].pv\nxic a cal s1 b lc[1].pv.3",
             "`lc[1].pv.3` is in `lc`, which the `move` on line 10 may write through a tag " <>
               "subscript"}
          ] do
        assert {rungs, told.(rungs)} == {rungs, [{11, "#{warned}: #{@later}"}]}
      end
    end

    test "a coil after a coil is told once, by the second-ote warning" do
      assert shared_warnings("xic a move 1 belt\nxic a ote belt\nxic a ote belt") == [
               {10, "`belt` is already written by the `move` on line 9: #{@later}"},
               {11, "`belt` already has an `ote` on line 10: #{@later}"}
             ]
    end

    test "latches, two moves and writes of other bools stay quiet" do
      for rungs <- [
            "xic a ote belt\nxic a otl belt\nxio a otu belt",
            "xic a move 1 belt\nxic a move 0 belt",
            "xic a otl belt\nxic a move 0 belt",
            "xic a ote lamps[1]\nxic a move 1 lamps[2]",
            "xic a ote lamps[i]\nxic a otl lamps[i]",
            "xic a ote w.0\nxic a move 1 w.1",
            "cal s1 a belt\nxic a otl belt"
          ] do
        assert {rungs, shared_warnings(rungs)} == {rungs, []}
      end
    end

    # A coil on a member of an element, `ote cs[1].r`, beside a write of it, as on a
    # scalar instance's member, is told as the scalar's is (decision 626).
    test "a write beside a coil on a member of an element, as on a scalar's member" do
      warned = fn source ->
        {:ok, program} = Logex.compile("var_input a bool\n" <> source, name: "p")
        Enum.map(program.warnings, &Logex.Diagnostic.format/1)
      end

      assert warned.(
               "var cs ctu[2]\nxic a ote cs[1].r\nxic a move 1 cs[1].r\nxic a ctu cs[1] 3\nxic a ctu cs[0] 3"
             ) ==
               ["line 4: warning: `cs[1].r` already has an `ote` on line 3: #{@later}"]

      assert warned.("var c ctu\nxic a ote c.r\nxic a move 1 c.r\nxic a ctu c 3") ==
               ["line 4: warning: `c.r` already has an `ote` on line 3: #{@later}"]

      # Another element's member is another bool.
      assert warned.(
               "var cs ctu[2]\nxic a ote cs[1].r\nxic a move 1 cs[0].r\nxic a ctu cs[1] 3\nxic a ctu cs[0] 3"
             ) ==
               []
    end

    test "each write is told the earliest it meets, a coil none where a coil came first" do
      # Since RV-34's review the `cal` is a coil in every rule, so after the `ote` it is told
      # the `ote`, by the second-ote warning, as a third coil is.
      assert shared_warnings("xic a move 1 belt\nxic a ote belt\ncal s1 a belt") == [
               {10, "`belt` is already written by the `move` on line 9: #{@later}"},
               {11, "`belt` already has an `ote` on line 10: #{@later}"}
             ]

      assert shared_warnings("xic a ote belt\nxic a ote belt\nxic a move 1 belt") == [
               {10, "`belt` already has an `ote` on line 9: #{@later}"},
               {11, "`belt` already has an `ote` on line 9: #{@later}"}
             ]

      # Two `move`s before the coil meet each other not: the coil alone is told, of the first.
      assert shared_warnings("xic a move 1 belt\nxio a move 0 belt\nxic a ote belt") == [
               {11, "`belt` is already written by the `move` on line 9: #{@later}"}
             ]

      # In one rung, and a pulse coil's bit.
      assert shared_warnings("xic a ote belt move 1 belt") == [
               {9, "`belt` already has an `ote` in this rung: #{@later}"}
             ]

      assert shared_warnings("var st bool\nxic a osr st belt\nxic a move 0 belt") == [
               {11, "`belt` is already the pulse bit of the `osr` on line 10: #{@later}"}
             ]
    end

    test "a one-shot's storage bit and a tag declared from Elixir are judged elsewhere" do
      assert shared_warnings("var st bool\nxic a ons st ote belt\nxic a move 1 st") == []

      {:ok, program} =
        source_compile("xic a ote d\nxic a move 1 d", [
          Logex.Tag.new!("a", :bool),
          Logex.Tag.new!("d", :bool)
        ])

      assert program.warnings == []
    end

    # The look costs a routine with no coil on what it names by its name and no `cal` one
    # pass, and grows linearly where it looks.
    test "grows linearly, in reductions" do
      compile = fn n ->
        text =
          Enum.map_join(1..n, "", &"var b#{&1} bool\n") <>
            "var_input a bool\n" <>
            Enum.map_join(1..n, "\n", &"xic a ote b#{&1}\nxic a move 1 b#{&1}")

        {:reductions, before} = Process.info(self(), :reductions)
        {:ok, %{warnings: warnings}} = Logex.compile(text, name: "p")
        {:reductions, later} = Process.info(self(), :reductions)
        assert length(warnings) == n
        later - before
      end

      _warm = compile.(10)
      assert compile.(400) / compile.(200) < 2.4
    end
  end

  describe "messages made true, warnings found and refusals that help (decisions 597 to 599, RV-34)" do
    defp told(source), do: told_of(Logex.compile(source, name: "p"))

    defp told_of({:ok, program}), do: Enum.map(program.warnings, &Logex.Diagnostic.format/1)
    defp told_of({:error, diagnostics}), do: Enum.map(diagnostics, &Logex.Diagnostic.format/1)

    # Decision 597: `not` and the shifts compute in their source's type (decision 214), so
    # a source that does not widen into the destination is told so, where it was told the
    # instruction computes in the destination's.
    test "not and the shifts are told they compute in the source's type" do
      for {word, rung} <- [
            {"not", "not w d"},
            {"shl", "shl w 1 d"},
            {"shr", "shr w 1 d"},
            {"rol", "rol w 1 d"},
            {"ror", "ror w 1 d"}
          ] do
        assert told("var_input w word\nvar_output d byte\n" <> rung) == [
                 "line 3: `#{word}` computes in `w`'s type, a word (declared on line 1), and " <>
                   "writes its result into `d`, a byte: a word does not widen into a byte, so " <>
                   "convert it first, with `word_to_byte`"
               ]
      end

      # A source that widens into the destination is taken, as it was.
      assert told("var_input w int\nvar_output d dint\nnot w d") == []
    end

    # Decision 597: a coil on a bit a tag numbers, `otl out.[sel]`, writes one bit and not
    # `out` whole; and a write of the word whole after a coil on a bit of it is told at the
    # write's line, naming the coil's bit.
    test "a bit coil's warning names the one bit it writes, and a whole write names the coil's bit" do
      later = "the last one in the scan decides it"

      assert told(
               "var_input a bool\nvar_input b bool\nvar_input sel int\nvar_input other int\n" <>
                 "var_output out word\nxic a otl out.[sel]\nxic b ote out.[other]"
             ) == [
               "line 7: warning: `out.[other]` is a bit of `out`, and the `otl` on line 6 " <>
                 "writes one bit of it, `out.[sel]`, which a tag numbers: #{later}"
             ]

      assert told(
               "var_input a bool\nvar_output faults word[4]\nxic a ote faults[1].0\n" <>
                 "xic a move 0 faults[1]"
             ) == [
               "line 4: warning: `faults[1]` is written whole by the `move`, and its bit " <>
                 "`faults[1].0` already has an `ote` on line 3: #{later}"
             ]

      # A write of the word whole, `move 1 w`, first is still told it writes the word whole.
      assert told("var_input a bool\nvar_output w word\nmove 1 w\nxic a ote w.3") == [
               "line 4: warning: `w.3` is a bit of `w`, which the `move` on line 3 writes " <>
                 "whole: #{later}"
             ]
    end

    # Decision 597: the value a `var_output` nothing writes holds, as a real keeps it.
    test "a var_output nothing writes is told the value it holds, not its spelling" do
      assert told(
               "var_input a bool\nvar_output g real 16777217.0\nvar_output m bool\n" <>
                 "xic a gt g 1.0 ote m"
             ) == [
               "line 2: warning: `16777217.0` is more precise than a real keeps: it is held as " <>
                 "16777216.0",
               "line 2: warning: `g` is a var_output, but no rung writes it: it stays at " <>
                 "16777216.0"
             ]

      assert told(
               "var_input a bool\nvar_output g lreal 0.1\nvar_output m bool\nxic a gt g 1.0 ote m"
             ) == ["line 2: warning: `g` is a var_output, but no rung writes it: it stays at 0.1"]
    end

    # Decision 598: a real's limit compare is warned as an integer's is.
    test "a compare with a real's limit, which never changes its result, is warned" do
      never = fn word, limit, type, side ->
        "line 3: warning: `#{word}` compares `speed` with `#{limit}`, and #{type} holds " <>
          "nothing #{side} `#{limit}`: its result never changes"
      end

      head = "var_input speed real\nvar_output m bool\n"

      assert told(head <> "ge speed -3.4028235e38 ote m") ==
               [never.("ge", "-3.4028235e38", "a real", "below")]

      assert told(head <> "lt speed -3.4028235e38 ote m") ==
               [never.("lt", "-3.4028235e38", "a real", "below")]

      assert told(head <> "le speed 3.4028235e38 ote m") ==
               [never.("le", "3.4028235e38", "a real", "above")]

      # The literal first, read in its order.
      assert told(head <> "le -3.4028235e38 speed ote m") == [
               "line 3: warning: `le` compares `-3.4028235e38` with `speed`, and a real holds " <>
                 "nothing below `-3.4028235e38`: its result never changes"
             ]

      assert told(
               "var_input speed lreal\nvar_output m bool\nge speed -1.7976931348623157e308 ote m"
             ) == [never.("ge", "-1.7976931348623157e308", "an lreal", "below")]

      # Inside the range, nothing.
      assert told(head <> "ge speed -3.0e38 ote m") == []
      assert told(head <> "gt speed -3.4028235e38 ote m") == []

      # As an int's is.
      assert told("var_input speed int\nvar_output m bool\nge speed -32768 ote m") ==
               [never.("ge", "-32768", "an int", "below")]
    end

    # Decision 599: an unknown instruction is offered the nearest mnemonic by the bounded
    # search a tag's name has (decision 520), its word read in any case.
    test "an unknown instruction is offered a did-you-mean" do
      head = "var_input a bool\nvar_output x bool\n"

      assert told(head <> "xic a otee x") ==
               ["line 3: unknown instruction `otee` — did you mean `ote`?"]

      assert told(head <> "XICC a ote x") ==
               ["line 3: unknown instruction `XICC` — did you mean `xic`?"]

      assert told("zzz aa") == ["line 1: unknown instruction `zzz`"]

      # A renamed mnemonic keeps its own advice.
      assert told("var_input a dint\nvar_output x dint\nmov a x") ==
               [
                 "line 3: unknown instruction `mov` — did you mean `move`? (renamed to its IEC name)"
               ]
    end

    # Decision 643: a conversion logex lacks is told the conversions from its source type,
    # truncations among a real's, the word read in any case; a bool has none; a word whose
    # source is no type keeps the nearest mnemonic.
    test "a conversion logex lacks is told the conversions from its source type" do
      head = "var_input a bool\nvar_output x bool\n"
      int = ~w(sint dint lint usint uint udint ulint real lreal byte word dword lword)
      int_list = Enum.map_join(int, ", ", &"`int_to_#{&1}`")

      for word <- ~w(int_to_bool INT_TO_STRING int_to_int int_trunc_sint) do
        assert told(head <> "xic a #{word} x") == [
                 "line 3: unknown instruction `#{word}` — the conversions from `int` are " <>
                   int_list
               ]
      end

      integers = ~w(sint int dint lint usint uint udint ulint)

      real_list =
        Enum.map_join(
          Enum.map(integers ++ ["lreal"], &"real_to_#{&1}") ++
            Enum.map(integers, &"real_trunc_#{&1}"),
          ", ",
          &"`#{&1}`"
        )

      assert told(head <> "xic a real_to_bool x") == [
               "line 3: unknown instruction `real_to_bool` — the conversions from `real` are " <>
                 real_list
             ]

      assert told(head <> "xic a bool_to_int x") ==
               ["line 3: unknown instruction `bool_to_int`"]

      assert told(head <> "xic a itn_to_int x") ==
               ["line 3: unknown instruction `itn_to_int` — did you mean `dint_to_int`?"]
    end

    # Decision 686 (RV-36; the maintainer, 2026-12-24): a conversion mistyped, its end no
    # type's word, is told the nearest conversion from its source type and the list too,
    # where one between two types logex lacks keeps the list alone.
    test "a conversion mistyped is told the nearest one from its source type, and the list" do
      head = "var_input a bool\nvar_output x bool\n"
      int = ~w(sint dint lint usint uint udint ulint real lreal byte word dword lword)
      int_list = Enum.map_join(int, ", ", &"`int_to_#{&1}`")

      for {word, nearest} <- [
            {"int_to_dnt", "int_to_dint"},
            {"INT_TO_DNIT", "int_to_dint"},
            {"int_to_ulnt", "int_to_ulint"}
          ] do
        assert told(head <> "xic a #{word} x") == [
                 "line 3: unknown instruction `#{word}` — did you mean `#{nearest}`? The " <>
                   "conversions from `int` are " <> int_list
               ]
      end

      [message] = told(head <> "xic a real_trunc_dnt x")

      assert message =~
               "`real_trunc_dnt` — did you mean `real_trunc_dint`? The conversions from `real`"

      # IEC's words logex has no type for name types all the same.
      for word <- ~w(int_to_string int_to_time uint_to_bcd_word int_to_bool) do
        [message] = told(head <> "xic a #{word} x")
        refute message =~ "did you mean"
        assert message =~ "`#{word}` — the conversions from"
      end

      # A bool has none to offer, mistyped or not (decision 687).
      assert told(head <> "xic a bool_to_itn x") ==
               ["line 3: unknown instruction `bool_to_itn`"]
    end

    # Decision 686 within decision 520: past a hundred unknown words no nearest conversion
    # is looked for, and a list is given once.
    test "past a hundred unknown words, a mistyped conversion is offered nothing" do
      head = "var_input a bool\nvar_output x bool\n"
      rungs = head <> Enum.map_join(1..101, "\n", fn _ -> "xic a int_to_dnt x" end)
      told = told(rungs)

      assert Enum.map(told, &(&1 =~ "did you mean `int_to_dint`?")) ==
               List.duplicate(true, 100) ++ [false]

      assert List.last(told) == "line 103: unknown instruction `int_to_dnt`"
    end

    # Decision 643 within decision 520: each of the first hundred unknown words is given
    # its list, and after them a list is given once.
    test "past a hundred unknown words, a conversions' list is given once" do
      head = "var_input a bool\nvar_output x bool\n"
      rungs = fn words -> head <> Enum.map_join(words, "\n", &"xic a #{&1} x") end

      words = List.duplicate("int_to_bool", 102) ++ ["byte_to_bool", "byte_to_bool", "otx"]
      told = told(rungs.(words))

      assert Enum.map(told, &(&1 =~ "the conversions from `int`")) ==
               List.duplicate(true, 100) ++ List.duplicate(false, 5)

      assert Enum.drop(told, 100) == [
               "line 103: unknown instruction `int_to_bool`",
               "line 104: unknown instruction `int_to_bool`",
               "line 105: unknown instruction `byte_to_bool` — the conversions from `byte` are " <>
                 Enum.map_join(
                   ~w(sint int dint lint usint uint udint ulint word dword lword),
                   ", ",
                   &"`byte_to_#{&1}`"
                 ),
               "line 106: unknown instruction `byte_to_bool`",
               "line 107: unknown instruction `otx`"
             ]
    end

    # Decision 644: where the search offers none, a word of three letters is offered the
    # mnemonic one edit away, a letter changed, left out or added, a coil before any other;
    # since decision 688 two letters swapped count as one edit, after those; a word of two
    # or four letters is searched alone.
    test "a word of three letters is offered the mnemonic one edit away, the coils first" do
      head = "var_input a bool\nvar_output x bool\n"

      offered = fn word, mnemonic ->
        assert told(head <> "xic a #{word} x") == [
                 "line 3: unknown instruction `#{word}` — did you mean `#{mnemonic}`?"
               ]
      end

      # `ote`, `otl`, `otu` are each one edit from `otx`: the first coil is offered.
      offered.("otx", "ote")
      offered.("OTX", "ote")
      # `otd` is `ctd` with a letter changed, and `ote` too: the coil, though `ctd` comes
      # first in the alphabet.
      offered.("otd", "ote")
      # No coil is one edit away: the first mnemonic in the alphabet's order, `xic` of
      # `xic` and `xio`.
      offered.("xit", "xic")
      # The search's own suggestion stands, as before decision 644: `sqr` is told `sqrt`,
      # though `shr` is one edit away too, and `lte` `lt`, though `ote` is.
      offered.("sqr", "sqrt")
      offered.("lte", "lt")
      offered.("nex", "ne")
      offered.("mve", "move")

      # Decision 688: two letters next to each other swapped, the first two or the last
      # two; a letter's edit stands before a swap, `tno` of `ton` and `cta` of `ctd` alike.
      offered.("oet", "ote")
      offered.("ixc", "xic")
      offered.("TNO", "ton")
      offered.("jpm", "jmp")
      # Decision 695: `out`, other vendors' energize coil, is told `ote` and not `otu`,
      # the unlatch, which its swap gives.
      offered.("out", "ote")
      offered.("OUT", "ote")
      # The first and the last swapped are no neighbours.
      assert told(head <> "xic a dda x") == ["line 3: unknown instruction `dda`"]
      # Two letters of a two-letter word are not looked for.
      assert told(head <> "xic a qe x") == ["line 3: unknown instruction `qe`"]
      # Two letters: `eq` with one changed, which the search does not offer.
      assert told(head <> "xic a ex x") == ["line 3: unknown instruction `ex`"]
      assert told(head <> "xic a zzz x") == ["line 3: unknown instruction `zzz`"]
    end

    # Decision 644 within decision 520: past a hundred unknown words the mnemonic one
    # edit away is not looked for, so a word of three letters costs what one of four does.
    test "past a hundred unknown words, none of three letters is looked for" do
      cost = fn word, n ->
        source =
          "var_input a bool\nvar_output x bool\n" <> String.duplicate("xic a #{word} x\n", n)

        {:reductions, before} = Process.info(self(), :reductions)
        {:error, _diagnostics} = Logex.compile(source, name: "p")
        {:reductions, later} = Process.info(self(), :reductions)
        later - before
      end

      past = fn word -> cost.(word, 2_100) - cost.(word, 100) end
      {three, four} = {past.("qqq"), past.("qqqq")}

      assert three < 1.3 * four, "2,000 `qqq` took #{three}, 2,000 `qqqq` #{four}"
    end

    # Decision 644 within decision 520: past a hundred unknown words none is offered.
    test "past a hundred unknown words, a word of three letters is offered nothing" do
      head = "var_input a bool\nvar_output x bool\n"
      rungs = head <> Enum.map_join(1..101, "\n", fn _ -> "xic a otx x" end)

      assert Enum.map(told(rungs), &(&1 =~ "did you mean")) ==
               List.duplicate(true, 100) ++ [false]
    end
  end

  # Decision 636 (RV-34): a list of names a diagnostic gives shows the first hundred in its
  # order and how many more there are, each name it quotes whole (decision 633), so a
  # block of 10,000 members is told in about the bytes of one of 101.
  describe "a diagnostic that lists names (decision 636, RV-34)" do
    defp member_names(n), do: for(i <- 1..n, do: "i#{String.pad_leading("#{i}", 5, "0")}")

    defp big_block(n) do
      source =
        "function_block big\n" <>
          Enum.map_join(member_names(n), "", &"var_input #{&1} bool\n") <>
          "var_output q bool\nxic i00001 ote q"

      {:ok, big} = Logex.compile(source, name: "big")
      big
    end

    defp listed_names(names), do: Enum.map_join(names, ", ", &"`#{&1}`")

    defp told_with(source, types) do
      {:error, diagnostics} = Logex.compile(source, name: "p", types: types)
      Enum.map(diagnostics, &Logex.Diagnostic.format/1)
    end

    test "a block's members, at 100 and past it, and at 10,000" do
      members = fn n ->
        told_with("var s big\nvar_output o bool\nxic s.zz ote o", [big_block(n)])
      end

      # 99 var_inputs and its output, 100 in all: every one, the last two joined by `and`.
      names = member_names(99) ++ ["q"]

      assert members.(99) == [
               "line 3: `s.zz` is not a member of `s`, an instance of `big`: its members are " <>
                 listed_names(Enum.drop(names, -1)) <> " and `q`"
             ]

      # 101: the first hundred and the one more.
      assert members.(100) == [
               "line 3: `s.zz` is not a member of `s`, an instance of `big`: its members are " <>
                 listed_names(member_names(100)) <> " and 1 more, not listed"
             ]

      # 10,001: the same hundred, and the count.
      assert members.(10_000) == [
               "line 3: `s.zz` is not a member of `s`, an instance of `big`: its members are " <>
                 listed_names(member_names(100)) <> " and 9901 more, not listed"
             ]
    end

    test "a cal's formals, past a hundred" do
      formal = fn name -> "`#{name}` (var_input bool)" end

      assert told_with("var s big\ncal s", [big_block(101)]) == [
               "line 2: `cal s` expects 102 operands after its instance, " <>
                 Enum.map_join(member_names(100), ", then ", formal) <>
                 " and 2 more, not listed: found none"
             ]
    end

    # RV-34's review: a chain of blocks among the types given, each holding the next and the
    # last the block compiled, is told by its first hundred names and a count, where it was
    # every name.
    test "a chain of blocks given that holds the block compiled, at 100 names and past it" do
      leaf = "function_block x\nvar_input a bool\nvar_output q bool\n"

      chain = fn n ->
        {:ok, x} = Logex.compile(leaf <> "xic a ote q", name: "x")

        last =
          Enum.reduce(1..n, x, fn i, held ->
            {:ok, block} =
              Logex.compile(
                "function_block b#{i}\nvar_input a bool\nvar_output q bool\n" <>
                  "var h #{held.name}\nxic a cal h a q",
                name: "b#{i}",
                types: [held]
              )

            block
          end)

        {:error, [diagnostic]} =
          Logex.compile(leaf <> "var h b#{n}\nxic a cal h a q", name: "x", types: [last])

        Logex.Diagnostic.format(diagnostic)
      end

      told = fn n, listed ->
        "line 4: `x` cannot hold an instance of `b#{n}` (#{listed}): " <>
          "a function block never holds an instance of itself, at any depth"
      end

      down = fn n -> Enum.map(n..1//-1, &"b#{&1}") end

      # 98 blocks: x → b98 → … → b1 → x, 100 names, every one.
      assert chain.(98) == told.(98, Enum.join(["x" | down.(98)] ++ ["x"], " → "))

      # 99 blocks: 101 names, the first hundred and the one more.
      assert chain.(99) ==
               told.(99, Enum.join(["x" | down.(99)], " → ") <> " and 1 more, not listed")
    end

    test "the function blocks given, past a hundred" do
      blocks =
        for name <- member_names(101) do
          {:ok, block} =
            Logex.compile(
              "function_block b#{name}\nvar_input x bool\nvar_output y bool\nxic x ote y",
              name: "b#{name}"
            )

          block
        end

      [told] = told_with("var s zzzzzz\nvar_output o bool\nxic o ote o", blocks)
      assert told =~ ~r/^line 1: unknown type `zzzzzz`: logex has `bool`, /

      assert String.ends_with?(
               told,
               ", and the function blocks " <>
                 listed_names(Enum.map(member_names(100), &"b#{&1}")) <>
                 " and 1 more, not listed"
             )
    end
  end

  describe "ons (M1-6)" do
    test "its storage bit is a bool tag it writes: M1-3's rules refuse anything else" do
      assert source_errors(
               "var_input i bool\nvar d dint\nvar a bool\nxic a ons i\nxic a ons d\nxic a ons 5\nons"
             ) == [
               "line 4: `ons` writes `i`, a var_input (declared on line 1): " <>
                 "logic must not write an input",
               "line 5: `ons` writes a bool, but `d` is a dint (declared on line 2)",
               "line 6: `ons` expects a tag, found `5`",
               "line 7: `ons` expects 1 operand (a tag), found none"
             ]
    end

    test "its storage bit may be a var or a var_output, and is read freely elsewhere" do
      assert source_warnings(
               "var_input go bool\nvar s1 bool\nvar_output s2 bool\nvar_output p bool\n" <>
                 "xic go ons s1 ote p\nxio go ons s2 ote p\nxic s1 xic s2 ote p"
             ) == [
               "line 6: warning: `p` already has an `ote` on line 5: the last one in the scan decides it",
               "line 7: warning: `p` already has an `ote` on line 5: the last one in the scan decides it"
             ]
    end

    test "is reserved in any case" do
      assert source_errors("var ons bool\nvar Ons bool") == [
               "line 1: `ons` is an instruction and cannot name a tag",
               "line 2: `Ons` is an instruction and cannot name a tag"
             ]
    end

    test "another write to its storage bit, before or after it, is warned about at the write" do
      assert source_warnings(
               "var go bool\nvar s1 bool\nvar d bool\nxio go otu s1\nxic go ons s1 ote d\n" <>
                 "xic d ote s1\nxic d otl s1\nxic d move 1 s1"
             ) == [
               "line 4: warning: `otu` writes `s1`, the storage bit of the `ons` on line 5: " <>
                 "the one-shot then fires on the wrong scans",
               "line 6: warning: `ote` writes `s1`, the storage bit of the `ons` on line 5: " <>
                 "the one-shot then fires on the wrong scans",
               "line 7: warning: `otl` writes `s1`, the storage bit of the `ons` on line 5: " <>
                 "the one-shot then fires on the wrong scans",
               "line 8: warning: `move` writes `s1`, the storage bit of the `ons` on line 5: " <>
                 "the one-shot then fires on the wrong scans"
             ]
    end

    test "a second ons on one storage bit is an error citing the first, in its rung or on its line" do
      # The false one clears the bit every scan, so the true one fires every scan.
      assert source_errors(
               "var go bool\nvar s1 bool\nvar d bool\nxic go ons s1 ons s1 ote d\n" <>
                 "( xio go ons s1 | xic d ) ote d\nxic d ( xic go | ( xio d | ons s1 ) )"
             ) == [
               "line 4: `s1` is already the storage bit of the `ons` in this rung: " <>
                 "each `ons` needs a storage bit of its own",
               "line 5: `s1` is already the storage bit of the `ons` on line 4: " <>
                 "each `ons` needs a storage bit of its own",
               "line 6: `s1` is already the storage bit of the `ons` on line 4: " <>
                 "each `ons` needs a storage bit of its own"
             ]
    end

    test "a second ons is an error however its storage bit was declared" do
      declared = [Logex.Tag.new!("go", :bool), Logex.Tag.new!("s1", :bool)]

      assert source_errors("xic go ons s1\nxio go ons s1", declared) == [
               "line 2: `s1` is already the storage bit of the `ons` on line 1: " <>
                 "each `ons` needs a storage bit of its own"
             ]

      # A var_input bool is still a bool the ons names: two mistakes on line 3.
      assert source_errors("var_input i bool\nxic i ons i\nxio i ons i") == [
               "line 2: `ons` writes `i`, a var_input (declared on line 1): " <>
                 "logic must not write an input",
               "line 3: `ons` writes `i`, a var_input (declared on line 1): " <>
                 "logic must not write an input",
               "line 3: `i` is already the storage bit of the `ons` on line 2: " <>
                 "each `ons` needs a storage bit of its own"
             ]
    end

    test "an ons on a tag that cannot be a storage bit is reported once, not as a second ons" do
      assert source_errors(
               "var d dint\nvar a bool\nxic a ons d\nxic a ons d\nxic a ons zz ons zz"
             ) ==
               [
                 "line 3: `ons` writes a bool, but `d` is a dint (declared on line 1)",
                 "line 4: `ons` writes a bool, but `d` is a dint (declared on line 1)",
                 "line 5: `zz` is not declared"
               ]
    end

    test "two otes on a storage bit get one warning each, never the second ote's" do
      # The ons on line 6 writes s1 last, so the line-5 ote does not decide it.
      assert source_warnings(
               "var go bool\nvar b bool\nvar s1 bool\nxic b ote s1\nxio b ote s1\n" <>
                 "xic go ons s1 ote b\nxic s1 ote b"
             ) == [
               "line 4: warning: `ote` writes `s1`, the storage bit of the `ons` on line 6: " <>
                 "the one-shot then fires on the wrong scans",
               "line 5: warning: `ote` writes `s1`, the storage bit of the `ons` on line 6: " <>
                 "the one-shot then fires on the wrong scans",
               "line 7: warning: `b` already has an `ote` on line 6: the last one in the scan decides it"
             ]
    end

    test "a write to a storage bit in the ons's own rung cites it there" do
      assert source_warnings("var go bool\nvar s1 bool\nxic go ons s1 ( otl s1 | otu s1 )") == [
               "line 3: warning: `otl` writes `s1`, the storage bit of the `ons` in this rung: " <>
                 "the one-shot then fires on the wrong scans",
               "line 3: warning: `otu` writes `s1`, the storage bit of the `ons` in this rung: " <>
                 "the one-shot then fires on the wrong scans"
             ]
    end

    test "storage warnings on one line come in rung order, however many there are" do
      # 40 storage bits, written on one line in the reverse of their names' order: an order
      # taken from a map of more than 32 keys would not be this one.
      names = for i <- 40..1//-1, do: "s" <> String.pad_leading("#{i}", 2, "0")
      declarations = Enum.map_join(names, &"var #{&1} bool\n")
      shots = Enum.map_join(names, "\n", &"xic go ons #{&1}")
      writes = "xic go " <> Enum.map_join(names, " ", &"ote #{&1}")

      assert source_warnings("var go bool\n" <> declarations <> shots <> "\n" <> writes) ==
               Enum.map(names, fn name ->
                 "line 82: warning: `ote` writes `#{name}`, the storage bit of the `ons` " <>
                   "on line #{42 + Enum.find_index(names, &(&1 == name))}: " <>
                   "the one-shot then fires on the wrong scans"
               end)
    end

    test "is never warned about for a storage bit declared from Elixir" do
      declared = [Logex.Tag.new!("go", :bool), Logex.Tag.new!("s1", :bool)]

      assert {:ok, %Logex.Program{warnings: []}} =
               source_compile("xic go ons s1\nxic go ote s1 otl s1", declared)
    end
  end

  # M3-4: the pulse coils, `osr` and `osf` (decisions 80, 100 and 101): a storage bit under
  # every rule an `ons` bit has, and a pulse bit written as an `ote` writes its tag.
  describe "pulse coils (M3-4)" do
    test "take a storage bit and a pulse bit, each a bool tag it writes: M1-3's rules refuse " <>
           "anything else" do
      assert source_errors(
               "var_input i bool\nvar d dint\nvar a bool\nvar q bool\nvar r bool\n" <>
                 "xic a osr i q\nxic a osf d q\nxic a osr 5 q\nxic a osf r 0\nxic a osr q\n" <>
                 "osf\nxic a osr a i"
             ) == [
               "line 6: `osr` writes `i`, a var_input (declared on line 1): " <>
                 "logic must not write an input",
               "line 7: `osf` writes a bool, but `d` is a dint (declared on line 2)",
               "line 8: `osr` expects a tag, found `5`",
               "line 9: `osf` expects a tag, found `0`",
               "line 10: `osr` expects 2 operands (a tag, then a tag), found 1",
               "line 11: `osf` expects 2 operands (a tag, then a tag), found none",
               "line 12: `osr` writes `i`, a var_input (declared on line 1): " <>
                 "logic must not write an input"
             ]
    end

    test "are reserved in any case" do
      assert source_errors("var osr bool\nvar Osf bool\nvar OSR bool") == [
               "line 1: `osr` is an instruction and cannot name a tag",
               "line 2: `Osf` is an instruction and cannot name a tag",
               "line 3: `OSR` is an instruction and cannot name a tag"
             ]
    end

    test "a storage bit may be a var or a var_output and a pulse bit a member logic may " <>
           "write, each read freely, and anything may follow a coil on its path " <>
           "(decision 100)" do
      outputs = Enum.map_join(1..5, &"var_output y#{&1} bool\n")

      assert source_warnings(
               "var_input go bool\nvar s1 bool\nvar_output s2 bool\nvar_output p bool\n" <>
                 "var c ctud\nvar l rto\nvar s3 bool\nvar s4 bool\n" <>
                 outputs <>
                 "xic go osr s1 p ote y1\nxic go osf s2 c.r ( xic s1 | xic s2 ) ote y2\n" <>
                 "( xic go osr s3 l.r | xic p ) xic c.qu ote y3\nxic go osf s4 c.ld ote y4\n" <>
                 "xic go ctu c 3\nxic go ctd c 3\nxic go rto l 9\nxic l.dn xic s3 xio s4 ote y5"
             ) == []
    end

    test "a second one-shot on one storage bit, an `ons`, an `osr` or an `osf`, is an error " <>
           "citing the first, in the words of the two (decision 80)" do
      assert source_errors(
               "var go bool\nvar s bool\nvar t bool\nvar u bool\nvar q bool\n" <>
                 "xic go ons s\nxic go osr s q\nxic go osf s q\nxic go osr t q osr t q\n" <>
                 "xic go osf u q\n( xic go ons u | xio go osf u q )"
             ) == [
               "line 7: `s` is already the storage bit of the `ons` on line 6: " <>
                 "each `ons`, `osr` or `osf` needs a storage bit of its own",
               "line 8: `s` is already the storage bit of the `ons` on line 6: " <>
                 "each `ons`, `osr` or `osf` needs a storage bit of its own",
               "line 9: `t` is already the storage bit of the `osr` in this rung: " <>
                 "each `osr` needs a storage bit of its own",
               "line 11: `u` is already the storage bit of the `osf` on line 10: " <>
                 "each `ons`, `osr` or `osf` needs a storage bit of its own",
               "line 11: `u` is already the storage bit of the `osf` on line 10: " <>
                 "each `osf` needs a storage bit of its own"
             ]

      # A coil's storage bit taken first, then an `ons`'s.
      assert source_errors("var go bool\nvar s bool\nvar q bool\nxic go osf s q\nxio go ons s") ==
               [
                 "line 5: `s` is already the storage bit of the `osf` on line 4: " <>
                   "each `ons`, `osr` or `osf` needs a storage bit of its own"
               ]
    end

    test "a storage bit is never a member, even one logic may write, and a pulse bit never " <>
           "one logic may not write" do
      assert source_errors(
               "var a bool\nvar c ctu\nvar l rto\nvar t ton\nvar q bool\nvar s bool\n" <>
                 "var w bool\nxic a osr c.r q\nxic a osf l.r q\nxic a osr s t.dn\n" <>
                 "xic a osf w c.q\nxic a ctu c 3\nxic a rto l 5\nxic a ton t 3"
             ) == [
               "line 8: `osr` keeps its storage bit in a bool of its own, not in `c.r`, a member " <>
                 "of `c`, which its instance reads",
               "line 9: `osf` keeps its storage bit in a bool of its own, not in `l.r`, a member " <>
                 "of `l`, which its instance reads",
               "line 10: `osr` writes `t.dn`, but logic may write only `.pre` and `.acc` of a ton",
               "line 11: `osf` writes `c.q`, but logic may write only `.r` and `.pv` of a ctu"
             ]
    end

    test "a coil's storage bit and pulse bit are two tags (decision 101), told once, and " <>
           "only of a declared bool" do
      assert source_errors(
               "var a bool\nvar d dint\nvar s bool\nxic a osr a a\nxic a osf s s\n" <>
                 "xic a osf zz zz\nxic a osr d d"
             ) == [
               "line 4: `a` is both the storage bit and the pulse bit of this `osr`: its pulse " <>
                 "bit is another tag, which it sets for one scan on an edge",
               "line 5: `s` is both the storage bit and the pulse bit of this `osf`: its pulse " <>
                 "bit is another tag, which it sets for one scan on an edge",
               "line 6: `zz` is not declared",
               "line 7: `osr` writes a bool, but `d` is a dint (declared on line 2)",
               "line 7: `osr` writes a bool, but `d` is a dint (declared on line 2)"
             ]
    end

    test "another write to a coil's storage bit, before or after it, another coil's pulse bit " <>
           "among them, is warned about at the write, citing the coil" do
      assert source_warnings(
               "var go bool\nvar s bool\nvar q bool\nvar d bool\nvar t bool\nxio go otu s\n" <>
                 "xic go osr s q\nxic d ote s\nxic d otl s\nxic d move 1 s\nxic d osf d s\n" <>
                 "xic go osf t go ( ote t | otl t )"
             ) == [
               "line 6: warning: `otu` writes `s`, the storage bit of the `osr` on line 7: " <>
                 "the one-shot then fires on the wrong scans",
               "line 8: warning: `ote` writes `s`, the storage bit of the `osr` on line 7: " <>
                 "the one-shot then fires on the wrong scans",
               "line 9: warning: `otl` writes `s`, the storage bit of the `osr` on line 7: " <>
                 "the one-shot then fires on the wrong scans",
               "line 10: warning: `move` writes `s`, the storage bit of the `osr` on line 7: " <>
                 "the one-shot then fires on the wrong scans",
               "line 11: warning: `osf` writes `s`, the storage bit of the `osr` on line 7: " <>
                 "the one-shot then fires on the wrong scans",
               "line 12: warning: `ote` writes `t`, the storage bit of the `osf` in this rung: " <>
                 "the one-shot then fires on the wrong scans",
               "line 12: warning: `otl` writes `t`, the storage bit of the `osf` in this rung: " <>
                 "the one-shot then fires on the wrong scans"
             ]

      # So for an `ons`'s storage bit that a coil's pulse bit is.
      assert source_warnings("var go bool\nvar s bool\nvar t bool\nxic go ons s\nxic go osr t s") ==
               [
                 "line 5: warning: `osr` writes `s`, the storage bit of the `ons` on line 4: " <>
                   "the one-shot then fires on the wrong scans"
               ]
    end

    test "a pulse bit is written as an `ote` writes its tag: a second coil on it, an `ote` " <>
           "among them, cites the first in its words, a member by its path (decision 101)" do
      assert source_warnings(
               "var go bool\nvar a bool\nvar b bool\nvar q bool\nvar p bool\nvar c ctud\n" <>
                 "var s1 bool\nvar s2 bool\nvar s3 bool\nvar s4 bool\nvar s5 bool\n" <>
                 "xic go ote q\nxic a osr s1 q\nxic b osf s2 p\nxic go ote p osr s3 p\n" <>
                 "xic a osr s4 c.r\nxic b osf s5 c.ld\nxic go ote c.r\n" <>
                 "xic a ctu c 4\nxic b ctd c 4"
             ) == [
               "line 13: warning: `q` already has an `ote` on line 12: the last one in the scan " <>
                 "decides it",
               "line 15: warning: `p` is already the pulse bit of the `osf` on line 14: the last " <>
                 "one in the scan decides it",
               "line 15: warning: `p` is already the pulse bit of the `osf` on line 14: the last " <>
                 "one in the scan decides it",
               "line 18: warning: `c.r` is already the pulse bit of the `osr` on line 16: the " <>
                 "last one in the scan decides it"
             ]
    end

    test "a var_output a coil writes, as its storage or its pulse bit, is written" do
      assert source_warnings(
               "var_input go bool\nvar_output s bool\nvar_output p bool\nxic go osf s p\n" <>
                 "xic s xic p ote p"
             ) == [
               "line 5: warning: `p` is already the pulse bit of the `osf` on line 4: the last " <>
                 "one in the scan decides it"
             ]
    end

    test "is never warned about for bits declared from Elixir" do
      declared = Enum.map(~w(go s q), &Logex.Tag.new!(&1, :bool))

      assert {:ok, %Logex.Program{warnings: []}} =
               source_compile("xic go osr s q\nxic go ote s ote q otl q", declared)
    end
  end

  describe "jumps (M3-5)" do
    test "are reserved in any case" do
      assert source_errors("var jmp bool\nvar Lbl bool\nvar JMP bool") == [
               "line 1: `jmp` is an instruction and cannot name a tag",
               "line 2: `Lbl` is an instruction and cannot name a tag",
               "line 3: `JMP` is an instruction and cannot name a tag"
             ]
    end

    test "each takes one operand, a label: a name with no `.` and no reserved word, never a " <>
           "literal (decision 105)" do
      assert source_errors(
               "var a bool\nlbl 5\nxic a jmp -2\nlbl bool\nlbl var_output\nxic a jmp a.b\n" <>
                 "lbl\nxic a jmp ote a\nlbl a.b\nlbl a.b"
             ) == [
               "line 2: `lbl` expects a label, found `5`",
               "line 3: `jmp` expects a label, found `-2`",
               "line 4: `lbl` takes a label, found the type `bool`",
               "line 5: `lbl` takes a label, found the keyword `var_output`",
               "line 6: `jmp` takes a label, a name with no `.`, found `a.b`",
               "line 7: `lbl` expects 1 operand (a label), found none",
               "line 8: `jmp` expects 1 operand (a label), found none before the instruction `ote`",
               "line 9: `lbl` takes a label, a name with no `.`, found `a.b`",
               "line 10: `lbl` takes a label, a name with no `.`, found `a.b`"
             ]
    end

    test "a label is a namespace of its own: it may share a tag's name, and is no use of it" do
      assert source_warnings(
               "var_input skip bool\nvar_output done bool\nvar spare bool\n" <>
                 "xic skip jmp done\nxic skip ote done\nlbl done xic skip jmp spare\n" <>
                 "lbl spare xio skip otu done"
             ) == ["line 3: warning: `spare` is declared but no rung uses it"]
    end

    test "a label stands first on its rung: elsewhere on it, after an instruction, on a leg or " <>
           "after another, it is an error at its line, and it still labels its rung" do
      assert source_errors(
               "var a bool\nxic a lbl one ote a\n( lbl two | xic a ) ote a\n" <>
                 "lbl three lbl four ote a\nxic a jmp five\nxic a ( xic a | lbl five ) ote a"
             ) == [
               "line 2: `lbl one` is not first on its rung: a label stands at the head of the " <>
                 "rung it names, before any other instruction or branch group",
               "line 3: `lbl two` is not first on its rung: a label stands at the head of the " <>
                 "rung it names, before any other instruction or branch group",
               "line 4: `lbl four` is not first on its rung: a label stands at the head of the " <>
                 "rung it names, before any other instruction or branch group",
               "line 6: `lbl five` is not first on its rung: a label stands at the head of the " <>
                 "rung it names, before any other instruction or branch group"
             ]
    end

    test "one label names one rung: a label used twice, or two that differ only in case, is " <>
           "an error at the second" do
      assert source_errors(
               "var a bool\nxic a jmp done\nlbl done ote a\nlbl done ote a\nlbl Done ote a\n" <>
                 "lbl x xic a ( lbl x | xic a ) ote a"
             ) == [
               "line 4: `done` already labels the rung on line 3: a label names one rung",
               "line 5: the labels `Done` and `done` (line 3) differ only in case: labels are " <>
                 "case-sensitive, so these would be two labels",
               "line 6: `lbl x` is not first on its rung: a label stands at the head of the " <>
                 "rung it names, before any other instruction or branch group",
               "line 6: `x` already labels this rung: a label names one rung"
             ]
    end

    test "a jmp names a label of its routine, exactly, with the nearest suggested, and one " <>
           "whose label was refused for its shape is told nothing more" do
      assert source_errors(
               "var a bool\nxic a jmp dne\nxic a jmp Done\nxic a jmp nowhere\nxic a jmp a.b\n" <>
                 "lbl done xic a ote a"
             ) == [
               "line 2: `jmp dne` names no label: no rung of this program begins `lbl dne` " <>
                 "— did you mean `done`?",
               "line 3: `jmp Done` names no label: no rung of this program begins `lbl Done` " <>
                 "— did you mean `done`? (labels are case-sensitive)",
               "line 4: `jmp nowhere` names no label: no rung of this program begins " <>
                 "`lbl nowhere`",
               "line 5: `jmp` takes a label, a name with no `.`, found `a.b`"
             ]
    end

    test "a jmp's nearest label is suggested among the labels on later rungs alone, since " <>
           "one back is refused" do
      assert source_errors(
               "var a bool\nlbl done xic a ote a\nxic a jmp donee\nxic a jmp Done\n" <>
                 "lbl here xic a jmp her\nxic a jmp ender\nxic a jmp endd\nlbl end xic a ote a"
             ) == [
               "line 3: `jmp donee` names no label: no rung of this program begins `lbl donee`",
               "line 4: `jmp Done` names no label: no rung of this program begins `lbl Done`",
               "line 5: `jmp her` names no label: no rung of this program begins `lbl her`",
               "line 6: `jmp ender` names no label: no rung of this program begins " <>
                 "`lbl ender` — did you mean `end`?",
               "line 7: `jmp endd` names no label: no rung of this program begins `lbl endd` " <>
                 "— did you mean `end`?"
             ]
    end

    test "a jump goes forward only: one back, or to its own rung, is an error at its line " <>
           "(decision 81)" do
      assert source_errors(
               "var a bool\nlbl top xic a ote a\nxic a jmp top\nlbl here xic a jmp here\n" <>
                 "( xic a jmp there | xic a ) ote a\nlbl there xic a ote a"
             ) == [
               "line 3: `jmp top` jumps back, to the rung on line 2: a jump goes forward only, " <>
                 "to a label on a later rung, since one back could loop for ever",
               "line 4: `jmp here` jumps to its own rung: a jump goes forward only, to a label " <>
                 "on a later rung, since one back could loop for ever"
             ]
    end

    test "a rung holds one jmp: a second, in series or on another leg, is an error at its " <>
           "line, and is not looked at further" do
      assert source_errors(
               "var a bool\nxic a jmp one jmp two\n( xic a jmp one | xio a jmp nowhere )\n" <>
                 "lbl one xic a ote a"
             ) == [
               "line 2: `jmp two` is a second `jmp` in this rung, after `jmp one`: a rung holds " <>
                 "one, since which of two would win is not settled",
               "line 3: `jmp nowhere` is a second `jmp` in this rung, after `jmp one`: a rung " <>
                 "holds one, since which of two would win is not settled"
             ]
    end

    test "anything may follow a jmp or a lbl on its path, and a jmp may follow anything but " <>
           "an instruction whose power out is not settled (decision 104)" do
      assert source_warnings(
               "var_input a bool\nvar_output y bool\nvar_output z bool\nvar_output w bool\n" <>
                 "var t1 ton\nvar s bool\n" <>
                 "lbl top xic a jmp done ote y ( xic a | xio a ) ote z\nxic a move 1 t1.pre\n" <>
                 "lbl done xic a jmp end2 osr s w\nlbl end2 xic a ton t1 5"
             ) == [
               "line 7: warning: `top` labels this rung, but no `jmp` names it: nothing jumps here"
             ]

      assert [
               "line 3: `jmp done` follows `ton t1` on its path: what passes on after a " <>
                 "`ton` is not settled" <> _
             ] =
               source_errors(
                 "var a bool\nvar t1 ton\nxic a ton t1 5 jmp done\nlbl done xic t1.dn ote a"
               )
    end

    test "a label no jmp names compiles, with a warning at its line" do
      assert source_warnings(
               "var_input a bool\nvar_output y bool\nlbl first xic a ote y\nxic a jmp used\n" <>
                 "lbl used xic a otl y\nlbl last xio a otu y"
             ) == [
               "line 3: warning: `first` labels this rung, but no `jmp` names it: nothing " <>
                 "jumps here",
               "line 6: warning: `last` labels this rung, but no `jmp` names it: nothing jumps here"
             ]
    end

    test "a write on a rung a jump may skip is a write: two otes on one tag, one in a " <>
           "skipped section, are the second-ote warning (decision 107)" do
      assert source_warnings(
               "var_input manual bool\nvar_input jog bool\nvar_input run bool\n" <>
                 "var_output motor bool\nxio manual jmp auto\nxic jog ote motor\n" <>
                 "lbl auto xic manual jmp done\nxic run ote motor\nlbl done xio run otu motor"
             ) == [
               "line 8: warning: `motor` already has an `ote` on line 6: the last one in the " <>
                 "scan decides it"
             ]
    end

    test "in a function block's file the word that heads it names no label, in any case, " <>
           "as it names no tag there, and a program's file takes it (docs/organisation.md §4.8)" do
      assert {:error, diagnostics} =
               Logex.compile(
                 "function_block skip\nvar_input a bool\nvar_output y bool\n" <>
                   "xic a jmp function_block\nlbl Function_Block xic a ote y\n" <>
                   "xic a jmp FUNCTION_BLOCK\nlbl FUNCTION_BLOCK xio a otu y",
                 name: "skip"
               )

      assert Enum.map(diagnostics, &Logex.Diagnostic.format/1) == [
               "line 4: `function_block` heads a function block's file and cannot name a " <>
                 "label in one",
               "line 5: `Function_Block` heads a function block's file and cannot name a " <>
                 "label in one",
               "line 6: `FUNCTION_BLOCK` heads a function block's file and cannot name a " <>
                 "label in one",
               "line 7: `FUNCTION_BLOCK` heads a function block's file and cannot name a " <>
                 "label in one"
             ]

      for word <- ~w(function_block Function_Block) do
        assert source_warnings(
                 "var_input a bool\nvar_output y bool\nxic a jmp #{word}\nlbl #{word} xic a ote y"
               ) == []
      end
    end

    test "a function block's labels are its body's own: a jump in it to a label of the " <>
           "program, or the reverse, names no label (decision 105)" do
      assert {:error, [diagnostic]} =
               Logex.compile(
                 "function_block skip\nvar_input a bool\nvar_output y bool\n" <>
                   "xic a jmp done\nxic a ote y",
                 name: "skip"
               )

      assert Logex.Diagnostic.format(diagnostic) ==
               "line 4: `jmp done` names no label: no rung of this function block's body " <>
                 "begins `lbl done`"

      {:ok, block} =
        Logex.compile(
          "function_block skip\nvar_input a bool\nvar_output y bool\nlbl done xic a ote y",
          name: "skip"
        )

      assert {:error, [%Logex.Diagnostic{line: 4, message: "`jmp done` names no label: " <> _}]} =
               Logex.compile(
                 "var_input a bool\nvar_output y bool\nvar s skip\nxic a jmp done\ncal s a y",
                 name: "m",
                 types: [block]
               )
    end
  end

  describe "comparisons (M1-6)" do
    # M5-4 (decision 147): two integers compare by value whatever their types, so two
    # literals need only be integers of some type, -2^63 to 2^64 - 1; and since decision
    # 183 a literal compared with a tag must be a value of the tag's type.
    test "take two numbers, each a tag or a literal, a literal beside a tag of its type" do
      assert source_errors(
               "var b bool\nvar d dint\nvar_input i dint\nvar_output o dint\n" <>
                 "eq b d ote b\ngt d 3000000000 ote b\nge d ote b\n" <>
                 "lt 2147483647 i le o i ote b\nlt -2147483649 d ote b\n" <>
                 "gt 18446744073709551616 5 ote b\nlt -9223372036854775809 0 ote b\n" <>
                 "gt 18446744073709551615 -9223372036854775808 ote b"
             ) == [
               "line 5: `eq` reads a number or a bit string, but `b` is a bool (declared on line 1)",
               "line 6: `gt` compares `3000000000` with `d`, a dint (declared on line 2), " <>
                 "which never holds it: `3000000000` is outside -2147483648 to 2147483647",
               "line 7: `ge` expects 2 operands (a value, then a value), found 1 " <>
                 "before the instruction `ote`",
               "line 9: `lt` compares `-2147483649` with `d`, a dint (declared on line 2), " <>
                 "which never holds it: `-2147483649` is outside -2147483648 to 2147483647",
               "line 10: `gt` reads a number or a bit string: `18446744073709551616` is outside " <>
                 "-9223372036854775808 to 18446744073709551615, every integer type's values",
               "line 11: `lt` reads a number or a bit string: `-9223372036854775809` is outside " <>
                 "-9223372036854775808 to 18446744073709551615, every integer type's values"
             ]
    end

    # Since decision 187 `lt 2147483647 i` with a dint `i` never passes power and is warned
    # of, so a literal one below the dint's top stands on the left.
    test "a literal may stand on either side, and a var_input or var_output be read" do
      assert source_warnings(
               "var_input i dint\nvar_output o dint\nvar b bool\n" <>
                 "lt 2147483646 i le o i ne i 0 ote b\nmove i o"
             ) == []
    end

    test "are reserved in any case" do
      assert source_errors(
               "var eq bool\nvar NE bool\nvar lt dint\nvar Gt dint\nvar le bool\nvar gE bool"
             ) ==
               for(
                 {word, line} <- Enum.with_index(~w(eq NE lt Gt le gE), 1),
                 do: "line #{line}: `#{word}` is an instruction and cannot name a tag"
               )
    end

    test "two literals compile, with a warning, in a branch leg too" do
      assert source_warnings("var b bool\neq 1 1 ote b\n( ge 0 5 | xic b ) ote b") == [
               "line 2: warning: `eq` compares two literals, `1` and `1`: its result never changes",
               "line 3: warning: `b` already has an `ote` on line 2: the last one in the scan decides it",
               "line 3: warning: `ge` compares two literals, `0` and `5`: its result never changes"
             ]

      assert source_warnings("var b bool\nxic b ( xic b | ( lt 2 3 | xio b ) ) ote b") == [
               "line 2: warning: `lt` compares two literals, `2` and `3`: its result never changes"
             ]
    end
  end

  # M3-3: IEC's arithmetic, `add`, `sub`, `mul`, `div` and `mod`, and `neg` and `abs`
  # (decisions 77 to 79 and 98).
  describe "arithmetic (M3-3)" do
    # Each slot of each instruction meets a bool in one of these three tests, so every
    # slot's type is pinned: a slot widened to `:any` lets its bool through.
    test "takes two number sources, each a tag, a member or a literal, and a number it writes" do
      assert source_errors(
               "var b bool\nvar d dint\nvar_input i dint\nvar t1 ton\nvar c ctu\n" <>
                 "add b d d\nsub d 2147483648 d\nmul d -2147483649 d\nadd d d\n" <>
                 "sub d 1 5\nmul d 1 b\nadd d 1 i\nsub d 1 t1.dn\nmul 2 d c.cv\nadd t1 1 d\n" <>
                 "add d b d\nadd d 1 b\nsub b 1 d\nsub d b d\nmul b 1 d\nmul d b d"
             ) == [
               "line 6: `add` reads a number, but `b` is a bool (declared on line 1)",
               "line 7: `sub` computes in `d`'s type, a dint: `2147483648` is outside " <>
                 "-2147483648 to 2147483647",
               "line 8: `mul` computes in `d`'s type, a dint: `-2147483649` is outside " <>
                 "-2147483648 to 2147483647",
               "line 9: `add` expects 3 operands (a value, then a value, then a tag), found 2",
               "line 10: `sub` expects a tag, found `5`",
               "line 11: `mul` writes a number, but `b` is a bool (declared on line 1)",
               "line 12: `add` writes `i`, a var_input (declared on line 3): logic must not " <>
                 "write an input",
               "line 13: `sub` writes a number, but `t1.dn` is a bool",
               "line 13: `sub` writes `t1.dn`, but logic may write only `.pre` and `.acc` of a ton",
               "line 14: `mul` writes `c.cv`, but logic may write only `.r` and `.pv` of a ctu",
               "line 15: `add` reads a number, but `t1` is a ton (declared on line 4): name one " <>
                 "of its members, as in `t1.acc`",
               "line 16: `add` reads a number, but `b` is a bool (declared on line 1)",
               "line 17: `add` writes a number, but `b` is a bool (declared on line 1)",
               "line 18: `sub` reads a number, but `b` is a bool (declared on line 1)",
               "line 19: `sub` reads a number, but `b` is a bool (declared on line 1)",
               "line 20: `mul` reads a number, but `b` is a bool (declared on line 1)",
               "line 21: `mul` reads a number, but `b` is a bool (declared on line 1)"
             ]
    end

    # Decision 98: the power out is IEC's ENO, settled, so nothing on its path is refused,
    # as after a `ton` (decision 73), and a source may be its destination.
    test "anything may follow it on its path, and its destination may be a source" do
      assert source_warnings(
               "var_input flow dint\nvar_output total dint\nvar_output ok bool\n" <>
                 "var t1 ton\nadd total flow total ote ok\n" <>
                 "( sub total 1 total | mul total 2 total ) ton t1 10\n" <>
                 "add 0 total total mul total -1 total xic t1.dn ote ok"
             ) == [
               "line 7: warning: `ok` already has an `ote` on line 5: the last one in the " <>
                 "scan decides it"
             ]
    end

    test "`div` takes two number sources and writes a number, as `add` does, and `mod` integers" do
      assert source_errors(
               "var b bool\nvar d dint\nvar_input i dint\n" <>
                 "div d b d\nmod b 2 d\ndiv d 2 i\nmod d 2 5\ndiv d 2 b\n" <>
                 "div b 2 d\nmod d b d\nmod d 2 b"
             ) == [
               "line 4: `div` reads a number, but `b` is a bool (declared on line 1)",
               "line 5: `mod` reads an integer, but `b` is a bool (declared on line 1)",
               "line 6: `div` writes `i`, a var_input (declared on line 3): logic must not " <>
                 "write an input",
               "line 7: `mod` expects a tag, found `5`",
               "line 8: `div` writes a number, but `b` is a bool (declared on line 1)",
               "line 9: `div` reads a number, but `b` is a bool (declared on line 1)",
               "line 10: `mod` reads an integer, but `b` is a bool (declared on line 1)",
               "line 11: `mod` writes an integer, but `b` is a bool (declared on line 1)"
             ]
    end

    # Decision 78: a literal zero divisor, `-0` among them, could never divide. A divisor
    # that is a tag, or a zero dividend, compiles. Since decision 202 each is quoted as
    # written, `-0`, `16#0` and `0_0` among them.
    test "a literal zero divisor is refused, at its line" do
      assert source_errors(
               "var d dint\ndiv d 0 d\nmod 7 -0 d\n( div d 1 d | mod d 0 d )\ndiv 0 d d\n" <>
                 "div d 16#0 d\nmod d 0_0 d"
             ) == [
               "line 2: `div` divides by the literal `0`: a zero divisor gives 0 and passes no " <>
                 "power on every scan, so a literal one is refused",
               "line 3: `mod` divides by the literal `-0`: a zero divisor gives 0 and passes no " <>
                 "power on every scan, so a literal one is refused",
               "line 4: `mod` divides by the literal `0`: a zero divisor gives 0 and passes no " <>
                 "power on every scan, so a literal one is refused",
               "line 6: `div` divides by the literal `16#0`: a zero divisor gives 0 and passes " <>
                 "no power on every scan, so a literal one is refused",
               "line 7: `mod` divides by the literal `0_0`: a zero divisor gives 0 and passes " <>
                 "no power on every scan, so a literal one is refused"
             ]

      assert source_warnings("var d dint\ndiv 0 d d\nmod d d d\nadd 0 d d\nsub d 0 d") == []
    end

    test "`neg` and `abs` take a number source, a tag, a member or a literal, and a number they write" do
      assert source_errors(
               "var b bool\nvar d dint\nvar_input i dint\nvar t1 ton\n" <>
                 "neg b d\nabs 2147483648 d\nneg d\nabs d 5\nneg d i\nabs d t1.dn\nneg d d d\n" <>
                 "neg d b\nabs b d"
             ) == [
               "line 5: `neg` reads a number, but `b` is a bool (declared on line 1)",
               "line 6: `abs` computes in `d`'s type, a dint: `2147483648` is outside " <>
                 "-2147483648 to 2147483647",
               "line 7: `neg` expects 2 operands (a value, then a tag), found 1",
               "line 8: `abs` expects a tag, found `5`",
               "line 9: `neg` writes `i`, a var_input (declared on line 3): logic must not " <>
                 "write an input",
               "line 10: `abs` writes a number, but `t1.dn` is a bool",
               "line 10: `abs` writes `t1.dn`, but logic may write only `.pre` and `.acc` of a ton",
               "line 11: unknown instruction `d`",
               "line 12: `neg` writes a number, but `b` is a bool (declared on line 1)",
               "line 13: `abs` reads a number, but `b` is a bool (declared on line 1)"
             ]

      assert source_warnings(
               "var d dint\nvar b bool\nvar t1 ton\nxic b ton t1 5\nneg t1.acc d ote b\n" <>
                 "abs -2147483648 d\nneg d d\nneg 5 t1.pre"
             ) ==
               [
                 "line 6: warning: `abs` reads a literal, `-2147483648`: its result never changes",
                 "line 8: warning: `neg` reads a literal, `5`: its result never changes"
               ]
    end

    test "are reserved in any case" do
      assert source_errors(
               "var add dint\nvar SUB bool\nvar Mul dint\nvar DIV dint\nvar Mod bool\n" <>
                 "var neg dint\nvar ABS dint"
             ) ==
               for(
                 {word, line} <- Enum.with_index(~w(add SUB Mul DIV Mod neg ABS), 1),
                 do: "line #{line}: `#{word}` is an instruction and cannot name a tag"
               )

      assert source_errors("var d dint\nADD d 1 d\nSub d 1 d\nmUL d 2 add d 1 d") == [
               "line 4: `mUL` expects 3 operands (a value, then a value, then a tag), found 2 " <>
                 "before the instruction `add`"
             ]
    end

    # Decision 98: every source a literal warns, for each of the five; one literal does not,
    # nor a divide by a literal 1, which is harmless.
    test "two literal sources compile, with a warning, and one literal does not warn, " <>
           "a divide by 1 among them" do
      assert source_warnings(
               "var d dint\nadd 2 3 d\n( sub -1 1 d | mul 0 d d )\nadd d 1 d\n" <>
                 "div 7 2 d mod -7 2 d\ndiv d 2 d mod 7 d d\ndiv d 1 d mod d 1 d\nmul 2 3 d"
             ) == [
               "line 2: warning: `add` reads two literals, `2` and `3`: its result never changes",
               "line 3: warning: `sub` reads two literals, `-1` and `1`: its result never changes",
               "line 5: warning: `div` reads two literals, `7` and `2`: its result never changes",
               "line 5: warning: `mod` reads two literals, `-7` and `2`: its result never changes",
               "line 8: warning: `mul` reads two literals, `2` and `3`: its result never changes"
             ]
    end
  end

  describe "timers declared (M1-6)" do
    test "`var t1 ton` declares a timer, the type word in any case" do
      assert {:ok, program} =
               source_compile("var t1 ton\nVAR T2 TON\nvar a bool\nxic t1.dn xic T2.dn ote a")

      assert %Logex.Tag{type: %Logex.FbType{name: "ton"}, section: :var} = program.tags["t1"]
      assert %Logex.Tag{type: %Logex.FbType{name: "ton"}, line: 2} = program.tags["T2"]
      assert "ton" in Logex.Declarations.keywords()
    end

    test "only with `var`, and with no initial value, but still declared, so its uses " <>
           "are not each undeclared" do
      assert source_errors(
               "var_input t1 ton\nvar_output t2 ton\nvar t3 ton 5000\nvar a bool\n" <>
                 "xic t1.dn xic t2.dn xic t3.dn ote a"
             ) == [
               "line 1: `t1` is a ton: an instance is the program's own, declared with `var`, " <>
                 "as in `var t1 ton`, not with `var_input`",
               "line 2: `t2` is a ton: an instance is the program's own, declared with `var`, " <>
                 "as in `var t2 ton`, not with `var_output`",
               "line 3: `t3` is a ton: its preset is the number on its `ton` instruction, " <>
                 "as in `ton t3 5000`, not an initial value on its declaration"
             ]
    end

    test "a misdeclared timer enters the table as `var t1 ton` would" do
      rungs = fn source ->
        {:ok, tokens, _} = Compiler.tokenize(source)
        {:ok, {:routine, {:rungs, rungs}}} = Compiler.parse(tokens)
        rungs
      end

      {tags, [], [_, _], _untyped} =
        Logex.Declarations.split(rungs.("var_input t1 ton\nvar t2 ton 5"))

      ton = Logex.FbType.ton()
      assert %Logex.Tag{type: ^ton, section: :var, initial: nil, line: 1} = tags["t1"]
      assert %Logex.Tag{type: ^ton, section: :var, initial: nil, line: 2} = tags["t2"]
    end

    test "so is a timer whose line breaks after its type word" do
      assert source_errors(
               "var t1 ton 5 6\nvar t2 ton x\nvar t3 ton ( xic a )\nvar_input t4 ton 5 6\n" <>
                 "var a bool\nxic a ton t1 5\nxic t1.dn xic t2.dn xic t3.dn xic t4.dn ote a"
             ) == [
               "line 1: unexpected `6` after the declaration of `t1`",
               "line 2: unexpected `x` after the declaration of `t2`",
               "line 3: a declaration cannot hold a branch group",
               "line 4: unexpected `6` after the declaration of `t4`"
             ]

      # Declared on its own line, as any source tag is, which a later message cites.
      assert source_errors("var t1 ton 5 6\nvar t1 bool\nvar a bool\nxic t1 ote a") == [
               "line 1: unexpected `6` after the declaration of `t1`",
               "line 2: `t1` is declared twice: first on line 1",
               "line 4: `xic` reads a bool, but `t1` is a ton (declared on line 1): " <>
                 "name one of its members, as in `t1.dn`"
             ]

      # A bad name is not salvaged: not offered to a near miss, and no clash.
      assert source_errors(
               "var tt.x ton 5 6\nvar Var ton 5 6\nvar VAR ton 5 6\nvar a bool\nxic a ton tt 5"
             ) == [
               "line 1: unexpected `6` after the declaration of `tt.x`",
               "line 2: unexpected `6` after the declaration of `Var`",
               "line 3: unexpected `6` after the declaration of `VAR`",
               "line 5: `tt` is not declared"
             ]
    end

    test "a misdeclared timer with a name that cannot be a tag is not declared" do
      assert source_errors("var_input var ton\nvar a bool\nxic a ote a") == [
               "line 1: `var` is a keyword and cannot name a tag",
               "line 1: `var` is a ton: an instance is the program's own, declared with " <>
                 "`var`, as in `var var ton`, not with `var_input`"
             ]

      # Not in the table, so not offered to a near miss either.
      assert source_errors("var_input t1.x ton\nvar a bool\nxic t1 ote a") == [
               "line 1: `t1.x` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`",
               "line 1: `t1.x` is a ton: an instance is the program's own, declared with " <>
                 "`var`, as in `var t1.x ton`, not with `var_input`",
               "line 3: `t1` is not declared"
             ]
    end

    test "the rarer shapes of a timer's declaration line" do
      assert source_errors(
               "var ton\nvar p q ton\nvar t6 timer\nvar t7.x ton\nvar ton bool\nvar a bool\nxic a ote a"
             ) == [
               "line 1: `var` needs a tag name before the type `ton`, as in `var t1 ton`",
               "line 2: `var` declares one tag: found `p` and `q` before the type",
               "line 3: unknown type `timer`: #{@has}",
               "line 4: `t7.x` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`",
               "line 5: `ton` is an instruction and cannot name a tag"
             ]

      # With no name, a timer in another section is shown the declaration that works.
      assert source_errors("var_input ton\nvar_output TON\nVAR Ton\nvar a bool\nxic a ote a") == [
               "line 1: `var_input` needs a tag name before the type `ton`; " <>
                 "a ton is declared with `var`, as in `var t1 ton`",
               "line 2: `var_output` needs a tag name before the type `TON`; " <>
                 "a ton is declared with `var`, as in `var t1 TON`",
               "line 3: `VAR` needs a tag name before the type `Ton`, as in `VAR t1 Ton`"
             ]
    end

    test "from Elixir, a timer is a tag whose type is Logex.FbType.ton(), checked alike" do
      ton = Logex.FbType.ton()
      assert %Logex.Tag{name: "t1", type: ^ton, section: :var} = Logex.Tag.new!("t1", ton)

      for {args, message} <- [
            {["t1", :ton],
             "unknown type :ton: #{@has_elixir} — did you mean `Logex.FbType.ton()`?"},
            {["t1", ton, :var_input],
             "`t1` is a ton: an instance is the program's own, declared with `var`, " <>
               "as in `var t1 ton`, not with `var_input`"},
            {["t1", ton, :input], "unknown section :input"},
            {["t1", ton, :var, 5000],
             "`t1` is a ton: its preset is the number on its `ton` instruction, " <>
               "as in `ton t1 5000`, not an initial value on its declaration"},
            {["t1", %{ton | name: "tonr"}],
             ~s|unknown function block type "tonr": logex has the built-in types of Logex.FbType.builtins/0 | <>
               @given},
            {["t1", %{ton | members: []}],
             ~s|unknown function block type "ton": logex has the built-in types of Logex.FbType.builtins/0 | <>
               @given},
            # A hand-built schema may hold anything, and is refused, never looked up by it.
            {["t1", %{ton | name: nil}],
             "unknown function block type nil: logex has the built-in types of Logex.FbType.builtins/0 " <>
               @given},
            {["t1", %{ton | name: 5}, :var_input],
             "unknown function block type 5: logex has the built-in types of Logex.FbType.builtins/0 " <>
               @given},
            # Nor is it looked into, where a name that cannot be printed would escape.
            {["t1", %{ton | name: %{}}, :var_input],
             "unknown function block type %{}: logex has the built-in types of Logex.FbType.builtins/0 " <>
               @given},
            {["t1", %{ton | name: {:a}}, :var, 5],
             "unknown function block type {:a}: logex has the built-in types of Logex.FbType.builtins/0 " <>
               @given},
            # Whatever an unknown schema's members hold, and a struct is never taken for a
            # map of inputs.
            {["t1", %{ton | members: :junk}, :var, %{"acc" => 1}],
             ~s|unknown function block type "ton": logex has the built-in types of Logex.FbType.builtins/0 | <>
               @given},
            {["t1", %{ton | members: [1]}, :var, %{"acc" => 1}],
             ~s|unknown function block type "ton": logex has the built-in types of Logex.FbType.builtins/0 | <>
               @given},
            {["t1", ton, :var, %Logex.Scan{now: 0, first: true}],
             "`t1` is a ton: its preset is the number on its `ton` instruction, " <>
               "as in `ton t1 5000`, not an initial value on its declaration"}
          ] do
        assert_raise ArgumentError, message, fn -> apply(Logex.Tag, :new!, args) end
      end

      # A name that is not a string is refused first, and the other messages name it as
      # given, suggesting `t1` in its place.
      assert Logex.Declarations.check(%Logex.Tag{name: :t1, type: ton, section: :var_output}) ==
               [
                 ":t1 is not a tag name",
                 ":t1 is a ton: an instance is the program's own, declared with `var`, " <>
                   "as in `var t1 ton`, not with `var_output`"
               ]
    end

    test "a timer declared and used by no rung is warned about; a member's use is a use" do
      assert source_warnings("var t1 ton\nvar t2 ton\nvar a bool\nxic t2.dn ote a") == [
               "line 1: warning: `t1` is declared but no rung uses it",
               "line 2: warning: `t2` is a ton, but no `ton` runs it: it never times"
             ]
    end
  end

  describe "ton (M1-6)" do
    @timer "var t1 ton\nvar a bool\nvar d dint\n"

    test "runs a declared timer with a literal preset, in any case" do
      assert {:ok, program} = source_compile(@timer <> "xic a ton t1 5000\nxic t1.dn ote a")
      assert {:ok, _} = source_compile(@timer <> "xic a TON t1 0")
      # The preset is the timer's starting .pre, carried by the compiled tag. Only the
      # compiler gives that map (OE-1): as a declaration, the one validator refuses it.
      assert %Logex.Tag{initial: %{"pre" => 5000}} = program.tags["t1"]

      assert Logex.Declarations.check(program.tags["t1"]) == [
               "`t1` is a ton: its preset is the number on its `ton` instruction, " <>
                 "as in `ton t1 5000`, not an initial value on its declaration"
             ]
    end

    test "its first operand is a declared timer, and nothing else" do
      assert source_errors(
               @timer <> "ton a 5\nton t1.acc 5\nton 5 5000\nton t1\nton t9 5\nton d 5"
             ) == [
               "line 4: `ton` runs a ton or ton_ltime, but `a` is a bool (declared on line 2)",
               "line 5: `ton` runs a ton or ton_ltime, but `t1.acc` is a dint",
               "line 6: `ton` expects a ton or ton_ltime, found `5`",
               "line 7: `ton` expects 2 operands (a ton or ton_ltime, then a preset), found 1",
               "line 8: `t9` is not declared",
               "line 9: `ton` runs a ton or ton_ltime, but `d` is a dint (declared on line 3)"
             ]
    end

    test "its preset is a number of 0 to 2147483647 ms, and one from a tag is moved " <>
           "into .pre instead" do
      assert source_errors(@timer <> "ton t1 d\nton t1 zz\nton t1 2147483648\nton 5 d") == [
               "line 4: `ton` takes its preset as a number of milliseconds, found `d`: " <>
                 "to preset `t1` from a tag, `move d t1.pre` on a rung above",
               "line 5: `ton` takes its preset as a number of milliseconds, found `zz`: " <>
                 "to preset `t1` from a tag, `move zz t1.pre` on a rung above",
               "line 5: `t1` is already run by the `ton` on line 4: one `ton` runs a timer",
               "line 6: `ton` takes a preset of 0 to 2147483647 ms, found `2147483648`",
               "line 6: `t1` is already run by the `ton` on line 4: one `ton` runs a timer",
               "line 7: `ton` expects a ton or ton_ltime, found `5`",
               "line 7: `ton` takes its preset as a number of milliseconds, found `d`"
             ]

      # The range ends exactly at 2147483647, the one place a preset is given (OE-1).
      assert {:ok, program} = source_compile(@timer <> "xic a ton t1 2147483647")
      assert %{"pre" => 2_147_483_647} = Logex.Program.initial_env(program)["t1"]
    end

    test "the move for a tag preset is named only where that move would compile" do
      # Into a timer, from a dint: a tag, a member, or a name not declared yet.
      assert source_errors(@timer <> "var t2 ton\nton t1 t2.acc\nton t9 d") == [
               "line 5: `ton` takes its preset as a number of milliseconds, found `t2.acc`: " <>
                 "to preset `t1` from a tag, `move t2.acc t1.pre` on a rung above",
               "line 6: `t9` is not declared",
               "line 6: `ton` takes its preset as a number of milliseconds, found `d`: " <>
                 "to preset `t9` from a tag, `move d t9.pre` on a rung above"
             ]

      # From a bool, a timer named whole, a bool member or a type word, or into what is
      # not a timer, the move would be refused in its turn.
      for {rung, found, also} <- [
            {"ton t1 a", "a", []},
            {"ton t1 t2", "t2", []},
            {"ton t1 t2.dn", "t2.dn", []},
            {"ton t1 bool", "bool", []},
            {"ton d t2.acc", "t2.acc",
             ["`ton` runs a ton or ton_ltime, but `d` is a dint (declared on line 3)"]},
            {"ton t1.dn d", "d", ["`ton` runs a ton or ton_ltime, but `t1.dn` is a bool"]},
            {"ton dint d", "d", ["`ton` expects a tag, found the type `dint`"]},
            # One name cannot be both the timer and the dint moved into it.
            {"ton b b", "b", ["`b` is not declared"]},
            # Nor two that differ only in case, which cannot both be declared.
            {"ton b B", "B", ["`b` is not declared"]},
            {"ton T9 t9", "t9", ["`T9` is not declared"]},
            # A case-only twin of a declared tag can never be declared.
            {"ton t1 D", "D", []},
            {"ton T1 d", "d",
             ["`T1` is not declared — did you mean `t1`? (tags are case-sensitive)"]}
          ] do
        assert source_errors(@timer <> "var t2 ton\n" <> rung) ==
                 Enum.map(also, &"line 5: #{&1}") ++
                   [
                     "line 5: `ton` takes its preset as a number of milliseconds, found `#{found}`"
                   ],
               rung
      end

      # A twin is a twin whichever of the two is in capitals, the declared or the used.
      assert source_errors("var T1 ton\nvar D dint\nton T1 d\nton t1 D") == [
               "line 3: `ton` takes its preset as a number of milliseconds, found `d`",
               "line 4: `t1` is not declared — did you mean `T1`? (tags are case-sensitive)",
               "line 4: `ton` takes its preset as a number of milliseconds, found `D`"
             ]

      assert source_errors("ton b b") == [
               "line 1: `b` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var b ton`)",
               "line 1: `ton` takes its preset as a number of milliseconds, found `b`"
             ]
    end

    # M3-3 (decision 97): `-1` lexes, and a preset stays 0 or more, so a negative one is
    # refused at its line, as one too large is, a timer's in milliseconds and a counter's a
    # count.
    # Since decision 191 a counter's preset is any value of its type, a dint counter's
    # -2147483648 among them; a timer's is never negative.
    test "a negative preset is refused at its line, as one too large is" do
      assert source_errors("var t1 ton\nvar c ctu\nton t1 -1\nctu c -2147483649") == [
               "line 3: `ton` takes a preset of 0 to 2147483647 ms, found `-1`",
               "line 4: `ctu` takes a preset of -2147483648 to 2147483647, found `-2147483649`"
             ]
    end

    test "one ton runs a timer: a second is an error, citing the first" do
      assert source_errors(
               @timer <>
                 "xic a ton t1 5\n( xic a ton t1 6 | xio a )\nxic a ( ton t1 7 | ton t1 8 )"
             ) == [
               "line 5: `t1` is already run by the `ton` on line 4: one `ton` runs a timer",
               "line 6: `t1` is already run by the `ton` on line 4: one `ton` runs a timer",
               "line 6: `t1` is already run by the `ton` on line 4: one `ton` runs a timer"
             ]

      assert source_errors(@timer <> "xic a ( ton t1 5 | ton t1 5 )") == [
               "line 4: `t1` is already run by the `ton` in this rung: one `ton` runs a timer"
             ]
    end

    test "a ton with a wrong preset still runs its timer, so a second ton is reported too" do
      # A tag, a number out of range, and no preset at all.
      for preset <- ["d", "3000000000", ""] do
        assert [_, "line 5: `t1` is already run by the `ton` on line 4: one `ton` runs a timer"] =
                 source_errors(@timer <> "xic a ton t1 #{preset}\nxic a ton t1 5000")
      end
    end

    test "a ton on a declared tag that is not a timer runs nothing, so a second is not counted" do
      assert source_errors(@timer <> "xic a ton a 5\nxic a ton d 6\nxic a ton a 7") == [
               "line 4: `ton` runs a ton or ton_ltime, but `a` is a bool (declared on line 2)",
               "line 5: `ton` runs a ton or ton_ltime, but `d` is a dint (declared on line 3)",
               "line 6: `ton` runs a ton or ton_ltime, but `a` is a bool (declared on line 2)"
             ]
    end

    test "a ton in a group nested in another group carries its preset, and is counted" do
      assert {:ok, program} =
               source_compile(@timer <> "xic a ( xic a | ( xio a | ton t1 5000 ) )")

      assert %Logex.Tag{initial: %{"pre" => 5000}} = program.tags["t1"]

      assert source_errors(@timer <> "( xic a | ( ton t1 5 | xio a ) )\n( ( ton t1 6 ) )") == [
               "line 5: `t1` is already run by the `ton` on line 4: one `ton` runs a timer"
             ]
    end

    test "is reserved in any case, as an instruction as well as a type" do
      assert source_errors("var ton bool\nvar TON dint\nvar tOn ton") == [
               "line 1: `ton` is an instruction and cannot name a tag",
               "line 2: `TON` is an instruction and cannot name a tag",
               "line 3: `tOn` is an instruction and cannot name a tag"
             ]
    end

    test "a timer read but run by no ton is warned about; one run is not" do
      assert source_warnings(
               "var t1 ton\nvar t2 ton\nvar a bool\nxic a ton t1 5\nxic t1.dn xic t2.dn ote a"
             ) == ["line 2: warning: `t2` is a ton, but no `ton` runs it: it never times"]

      declared = [Logex.Tag.new!("t3", Logex.FbType.ton()), Logex.Tag.new!("a", :bool)]
      assert {:ok, %Logex.Program{warnings: []}} = source_compile("xic t3.dn ote a", declared)
    end

    test "from Elixir, a timer takes no preset: that is the number on the ton that runs it" do
      # OE-1 (decision 24) withdrew M1-6's `%{"pre" => ms}`: a ton on the rung silently
      # replaced it, and with none no text could give that .pre. Any initial value on an
      # instance gets the message its declaration line would, whatever the value.
      ton = Logex.FbType.ton()

      assert source_errors("var t1 ton 50
var a bool
xic a ton t1 7") == [
               "line 1: `t1` is a ton: its preset is the number on its `ton` instruction, " <>
                 "as in `ton t1 5000`, not an initial value on its declaration"
             ]

      for initial <- [
            %{"pre" => 50},
            %{"pre" => 2_147_483_647},
            %{"pre" => 0},
            %{"acc" => 5},
            %{"pre" => -5},
            %{},
            0
          ] do
        assert_raise ArgumentError,
                     "`t1` is a ton: its preset is the number on its `ton` instruction, " <>
                       "as in `ton t1 5000`, not an initial value on its declaration",
                     fn -> Logex.Tag.new!("t1", ton, :var, initial) end
      end

      # So a timer from Elixir starts where a declaration line's does: at the preset of the
      # ton that runs it, or at 0 with none.
      declared = [Logex.Tag.new!("t1", ton), Logex.Tag.new!("a", :bool)]
      {:ok, unrun} = source_compile("xic t1.dn ote a", declared)
      assert %{"pre" => 0} = Logex.Program.initial_env(unrun)["t1"]
      {:ok, run} = source_compile("xic a ton t1 7", declared)
      assert %{"pre" => 7} = Logex.Program.initial_env(run)["t1"]
    end
  end

  describe "nothing may follow a ton on its path (M1-6)" do
    @paths "var_input go bool\nvar_input b bool\nvar_output lamp bool\nvar t1 ton\nvar t2 ton\n"

    # Whether the power after a ton is the rung's or the timer's .dn is not settled, so a
    # ton ends its path, and the message says what to write instead.
    defp after_ton(line, element, timer \\ "t1"),
      do:
        "line #{line}: #{element} follows `ton #{timer}` on its path: what passes on after a " <>
          "`ton` is not settled, so a `ton` ends its path; read the timer with " <>
          "`xic #{timer}.dn` on a rung below"

    test "an element in series after a ton is an error at its line, each one, citing the ton" do
      assert source_errors(@paths <> "xic go ton t1 5000 ote lamp") == [
               after_ton(6, "`ote lamp`")
             ]

      assert source_errors(@paths <> "xic go ton t1 5000 xic b ote lamp\nTON t2 5 XIC t1.dn") == [
               after_ton(6, "`xic b`"),
               after_ton(6, "`ote lamp`"),
               after_ton(7, "`xic t1.dn`", "t2")
             ]
    end

    test "so is one after a group one of whose legs ends in a ton, or holds one" do
      assert source_errors(
               @paths <>
                 "xic go ( ton t1 5000 | xic b ) ote lamp\n( xic b | xio go ton t2 5 ) move 1 lamp"
             ) == [
               after_ton(6, "`ote lamp`"),
               after_ton(7, "`move 1 lamp`", "t2")
             ]
    end

    test "and one after a group nested in another, however deep the ton, once, in its own " <>
           "series" do
      assert source_errors(
               @paths <>
                 "xic go ( xic b | ( xio b | ton t1 5000 ) ) ote lamp\n" <>
                 "xic go ( ( ton t2 5 ) xic b | xio b )"
             ) == [
               after_ton(6, "`ote lamp`"),
               after_ton(7, "`xic b`", "t2")
             ]
    end

    test "a group, or a second ton, after a ton is one element, and cites the first ton" do
      assert source_errors(@paths <> "xic go ton t1 5 ( ote lamp | xic b ) ton t2 5 ote lamp") ==
               [
                 after_ton(6, "a branch group"),
                 after_ton(6, "`ton t2 5`"),
                 after_ton(6, "`ote lamp`")
               ]
    end

    test "a group with a ton in more than one leg cites the first of them" do
      assert source_errors(@paths <> "xic go ( ton t1 5000 | ton t2 3000 ) ote lamp") == [
               after_ton(6, "`ote lamp`")
             ]
    end

    test "the timer to read is named only when the ton runs one" do
      unnamed =
        "on its path: what passes on after a `ton` is not settled, so a `ton` ends its " <>
          "path; read the timer's `.dn` on a rung below"

      assert source_errors(
               @paths <>
                 "xic go ton b 5 ote lamp\nxic go ton t1.dn 5 ote lamp\nxic go ton bool 5 ote lamp"
             ) == [
               "line 6: `ton` runs a ton or ton_ltime, but `b` is a bool (declared on line 2)",
               "line 6: `ote lamp` follows `ton b` " <> unnamed,
               "line 7: `ton` runs a ton or ton_ltime, but `t1.dn` is a bool",
               "line 7: `ote lamp` follows `ton t1.dn` " <> unnamed,
               "line 8: `ton` expects a tag, found the type `bool`",
               "line 8: `ote lamp` follows `ton bool` " <> unnamed
             ]

      # A case-only twin of a declared timer can never be declared, whichever of the two
      # is in capitals.
      assert source_errors(@paths <> "xic go ton T1 5000 ote lamp") == [
               "line 6: `T1` is not declared — did you mean `t1`? (tags are case-sensitive)",
               "line 6: `ote lamp` follows `ton T1` " <> unnamed
             ]

      assert source_errors(@paths <> "var T3 ton\nxic go ton t3 5000 ote lamp") == [
               "line 7: `t3` is not declared — did you mean `T3`? (tags are case-sensitive)",
               "line 7: `ote lamp` follows `ton t3` " <> unnamed
             ]
    end

    test "in rung order: a group's own error, then each leg's, then what follows the group" do
      assert source_errors(
               @paths <>
                 "var t3 ton\n" <>
                 "xic go ton t1 5 ( xic b ton t2 5 ote lamp | ton t3 5 xic b ) ote lamp"
             ) == [
               after_ton(7, "a branch group"),
               after_ton(7, "`ote lamp`", "t2"),
               after_ton(7, "`xic b`", "t3"),
               after_ton(7, "`ote lamp`")
             ]
    end

    test "a leg beside a ton is not on its path" do
      assert {:ok, _} =
               source_compile(
                 @paths <>
                   "xic go ( ton t1 5000 | ote lamp )\n( xic b | ( ton t2 5 | xio b ) )\n" <>
                   "xic t1.dn xic t2.dn ote lamp"
               )
    end

    test "a rung over two lines never reaches the path check: it is refused on entry" do
      # A rung is one line, so every element after a ton shares the ton's line. A rung over
      # two lines, which once showed an element cited at its own, is built only as data,
      # and instructionize/2 refuses it (OE-1, decision 28) until PLAN.md §5's line
      # continuations land; the citing of an element's own line is kept for them.
      {:ok, tokens, _} = Compiler.tokenize("var t1 ton\nvar a bool")
      {:ok, {:routine, {:rungs, declarations}}} = Compiler.parse(tokens)

      rung =
        {:rung,
         [
           {:name, 3, "ton"},
           {:name, 3, "t1"},
           {:int_lit, 3, 5},
           {:name, 4, "ote"},
           {:name, 4, "a"}
         ]}

      assert_raise ArgumentError,
                   "not a tree Logex.Parser.parse/1 can produce: a rung is one line, and this " <>
                     ~s|one began on line 3, got: {:name, 4, "ote"}|,
                   fn -> Compiler.instructionize({:routine, {:rungs, declarations ++ [rung]}}) end
    end

    test "a ton with a mistake of its own is still the end of its path" do
      assert source_errors(@paths <> "xic go ton t9 5 ote lamp\nxic go ton ote lamp") == [
               "line 6: `t9` is not declared",
               after_ton(6, "`ote lamp`", "t9"),
               "line 7: `ton` expects 2 operands (a ton or ton_ltime, then a preset), found none " <>
                 "before the instruction `ote`",
               "line 7: `ote lamp` follows `ton` on its path: what passes on after a `ton` is " <>
                 "not settled, so a `ton` ends its path; read the timer's `.dn` on a rung below"
             ]
    end
  end

  describe "timers (M3-2)" do
    @timers "var f tof\nvar t1 ton\nvar c ctu\nvar a bool\nvar n dint\n"

    test "each runs a timer of its own type only, and starts its `.pre` from its preset" do
      assert source_errors(
               @timers <>
                 "xic a tof t1 5\nxic a ton f 5\nxic a tof c 5\nxic a ctu f 5\nxic a tof a 5\n" <>
                 "tof 5 5\ntof f"
             ) == [
               "line 6: `tof` runs a tof or tof_ltime, but `t1` is a ton (declared on line 2)",
               "line 7: `ton` runs a ton or ton_ltime, but `f` is a tof (declared on line 1)",
               "line 8: `tof` runs a tof or tof_ltime, but `c` is a ctu (declared on line 3)",
               "line 9: `ctu` runs #{@runs_ctu}, but `f` is a tof (declared on line 1)",
               "line 10: `tof` runs a tof or tof_ltime, but `a` is a bool (declared on line 4)",
               "line 11: `tof` expects a tof or tof_ltime, found `5`",
               "line 12: `tof` expects 2 operands (a tof or tof_ltime, then a preset), found 1"
             ]

      assert {:ok, program} =
               source_compile(@timers <> "xic a TOF f 30\nxic a ton t1 5\nxic a ctu c 1")

      assert %{"f" => %{"pre" => 30, "acc" => 0}} = Logex.Program.initial_env(program)
    end

    test "one runs a timer, its preset a number of milliseconds, one from a tag moved into " <>
           "`.pre`" do
      assert source_errors(
               @timers <> "xic a tof f 5\nxic a tof f 6\nxic a tof f n\nxic a tof f 2147483648"
             ) == [
               "line 7: `f` is already run by the `tof` on line 6: one `tof` runs a timer",
               "line 8: `tof` takes its preset as a number of milliseconds, found `n`: to " <>
                 "preset `f` from a tag, `move n f.pre` on a rung above",
               "line 8: `f` is already run by the `tof` on line 6: one `tof` runs a timer",
               "line 9: `tof` takes a preset of 0 to 2147483647 ms, found `2147483648`",
               "line 9: `f` is already run by the `tof` on line 6: one `tof` runs a timer"
             ]
    end

    test "nothing may follow one on its path (decision 73), read by its `.dn`" do
      assert source_errors(@timers <> "xic a tof f 5 ote a\nxic a ( tof f 5 | xic a ) ote a") ==
               [
                 "line 6: `ote a` follows `tof f` on its path: what passes on after a `tof` is " <>
                   "not settled, so a `tof` ends its path; read the timer with `xic f.dn` on a " <>
                   "rung below",
                 "line 7: `f` is already run by the `tof` on line 6: one `tof` runs a timer",
                 "line 7: `ote a` follows `tof f` on its path: what passes on after a `tof` is " <>
                   "not settled, so a `tof` ends its path; read the timer with `xic f.dn` on a " <>
                   "rung below"
               ]

      assert source_errors("var a bool\nxic a tof a 3 ote a") == [
               "line 2: `tof` runs a tof or tof_ltime, but `a` is a bool (declared on line 1)",
               "line 2: `ote a` follows `tof a` on its path: what passes on after a `tof` is not " <>
                 "settled, so a `tof` ends its path; read the timer's `.dn` on a rung below"
             ]
    end

    test "logic writes only `.pre` and `.acc` (decision 9), and reads every member" do
      assert source_errors(
               @timers <> "xic a tof f 5\nxic a ote f.dn\nxic a ote f.tt\nxic a ote f.en"
             ) ==
               [
                 "line 7: `ote` writes `f.dn`, but logic may write only `.pre` and `.acc` of a tof",
                 "line 8: `ote` writes `f.tt`, but logic may write only `.pre` and `.acc` of a tof",
                 "line 9: `ote` writes `f.en`, but logic may write only `.pre` and `.acc` of a tof"
               ]

      assert source_warnings(
               "var_input a bool\nvar_output y bool\nvar f tof\nxic a tof f 5\n" <>
                 "xic a move 9 f.pre\nxic a move 1 f.acc\nxic f.dn xic f.tt xic f.en ge f.acc 1 ote y"
             ) == []
    end

    test "a timer no instruction of its type runs is a warning" do
      assert source_warnings("var f tof\nvar_input a bool\nxic a move 4 f.pre") == [
               "line 1: warning: `f` is a tof, but no `tof` runs it: it never times"
             ]
    end

    test "an undeclared timer is offered its declaration, and its word names no tag" do
      assert source_errors("tof run_on 5") == [
               "line 1: `run_on` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var run_on tof`)"
             ]

      assert source_errors("var tof bool\nvar TOF dint\nvar a bool\nxic a ote a") == [
               "line 1: `tof` is an instruction and cannot name a tag",
               "line 2: `TOF` is an instruction and cannot name a tag"
             ]

      assert source_errors(@timers <> "xic a tof f 5\ncal f a") == [
               "line 7: `cal` runs an instance of a user function block, but `f` is a tof " <>
                 "(declared on line 1), which `tof f` and its preset run"
             ]
    end

    test "a tp runs a tp only, once, its preset in ms, nothing after it on its path, read " <>
           "by its pulse `.tt` (decisions 73 and 74)" do
      assert source_errors(
               "var h tp\nvar f tof\nvar a bool\nvar n dint\n" <>
                 "xic a tp f 5\nxic a tof h 5\nxic a tp h 5\nxic a tp h 6\nxic a tp h n\n" <>
                 "xic a tp h 2147483648\nxic a tp h 5 ote a\nxic a ote h.tt\nxic a ote h.dn\n" <>
                 "xic a tp a 1 xic a"
             ) == [
               "line 5: `tp` runs a tp or tp_ltime, but `f` is a tof (declared on line 2)",
               "line 6: `tof` runs a tof or tof_ltime, but `h` is a tp (declared on line 1)",
               "line 8: `h` is already run by the `tp` on line 7: one `tp` runs a timer",
               "line 9: `tp` takes its preset as a number of milliseconds, found `n`: to preset " <>
                 "`h` from a tag, `move n h.pre` on a rung above",
               "line 9: `h` is already run by the `tp` on line 7: one `tp` runs a timer",
               "line 10: `tp` takes a preset of 0 to 2147483647 ms, found `2147483648`",
               "line 10: `h` is already run by the `tp` on line 7: one `tp` runs a timer",
               "line 11: `h` is already run by the `tp` on line 7: one `tp` runs a timer",
               "line 11: `ote a` follows `tp h` on its path: what passes on after a `tp` is not " <>
                 "settled, so a `tp` ends its path; read the timer with `xic h.tt` on a rung below",
               "line 12: `ote` writes `h.tt`, but logic may write only `.pre` and `.acc` of a tp",
               "line 13: `ote` writes `h.dn`, but logic may write only `.pre` and `.acc` of a tp",
               "line 14: `tp` runs a tp or tp_ltime, but `a` is a bool (declared on line 3)",
               "line 14: `xic a` follows `tp a` on its path: what passes on after a `tp` is not " <>
                 "settled, so a `tp` ends its path; read the timer's `.tt` on a rung below"
             ]

      assert source_warnings("var h tp\nvar_input a bool\nxic a move 4 h.pre") == [
               "line 1: warning: `h` is a tp, but no `tp` runs it: it never times"
             ]

      assert source_errors("tp horn_pulse 5") == [
               "line 1: `horn_pulse` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var horn_pulse tp`)"
             ]

      assert source_errors("var tp bool\nvar Tp dint\nvar a bool\nxic a ote a") == [
               "line 1: `tp` is an instruction and cannot name a tag",
               "line 2: `Tp` is an instruction and cannot name a tag"
             ]

      assert {:ok, program} = source_compile("var h tp\nvar a bool\nxic a TP h 3000")
      assert %{"h" => %{"pre" => 3000, "tt" => 0}} = Logex.Program.initial_env(program)
    end

    test "an rto runs an rto only, once, nothing after it, logic writing `.pre`, `.acc` and " <>
           "its reset `r` (decision 90), which is no storage bit" do
      assert source_errors(
               "var l rto\nvar t1 ton\nvar a bool\n" <>
                 "xic a rto t1 5\nxic a ton l 5\nxic a rto l 5\nxic a rto l 5\n" <>
                 "xic a rto l 5 ote a\nxic a ote l.dn\nxic a ons l.r ote a"
             ) == [
               "line 4: `rto` runs an rto or rto_ltime, but `t1` is a ton (declared on line 2)",
               "line 5: `ton` runs a ton or ton_ltime, but `l` is an rto (declared on line 1)",
               "line 7: `l` is already run by the `rto` on line 6: one `rto` runs a timer",
               "line 8: `l` is already run by the `rto` on line 6: one `rto` runs a timer",
               "line 8: `ote a` follows `rto l` on its path: what passes on after an `rto` is not " <>
                 "settled, so an `rto` ends its path; read the timer with `xic l.dn` on a rung below",
               "line 9: `ote` writes `l.dn`, but logic may write only `.pre`, `.acc` and `.r` of " <>
                 "an rto",
               "line 10: `ons` keeps its storage bit in a bool of its own, not in `l.r`, a member " <>
                 "of `l`, which its instance reads"
             ]

      assert source_warnings(
               "var_input a bool\nvar_input g bool\nvar_output y bool\nvar l rto\n" <>
                 "xic g ote l.r\nxic a rto l 360000000\nxic l.dn xic l.r ote y"
             ) == []

      assert source_warnings("var l rto\nvar_input a bool\nxic a ote l.r") == [
               "line 1: warning: `l` is an rto, but no `rto` runs it: it never times"
             ]

      assert source_errors("var rto bool\nvar RTO dint\nvar a bool\nxic a ote a") == [
               "line 1: `rto` is an instruction and cannot name a tag",
               "line 2: `RTO` is an instruction and cannot name a tag"
             ]
    end

    # Every built-in type word, and each elementary one, takes its article by how it is
    # said: `an rto`, said letter by letter, and `a` for each other. A new built-in fails
    # here until its row is written (Logex.Declarations.a_or_an/2).
    test "each of logex's type words takes its article by how it is said, `an rto`" do
      words = ~w(bool dint) ++ Map.keys(Logex.FbType.builtins())

      assert Map.new(words, &{&1, Logex.Declarations.a_or_an(&1)}) == %{
               "bool" => "a bool",
               "dint" => "a dint",
               "ton" => "a ton",
               "tof" => "a tof",
               "tp" => "a tp",
               "rto" => "an rto",
               "ctu" => "a ctu",
               "ctd" => "a ctd",
               "ctud" => "a ctud",
               "ctu_int" => "a ctu_int",
               "ctu_dint" => "a ctu_dint",
               "ctu_lint" => "a ctu_lint",
               "ctu_udint" => "a ctu_udint",
               "ctu_ulint" => "a ctu_ulint",
               "ctd_int" => "a ctd_int",
               "ctd_dint" => "a ctd_dint",
               "ctd_lint" => "a ctd_lint",
               "ctd_udint" => "a ctd_udint",
               "ctd_ulint" => "a ctd_ulint",
               "ctud_int" => "a ctud_int",
               "ctud_dint" => "a ctud_dint",
               "ctud_lint" => "a ctud_lint",
               "ctud_udint" => "a ctud_udint",
               "ctud_ulint" => "a ctud_ulint",
               # M5-6: the long timers, `an rto_ltime` said as `an rto` is.
               "ton_ltime" => "a ton_ltime",
               "tof_ltime" => "a tof_ltime",
               "tp_ltime" => "a tp_ltime",
               "rto_ltime" => "an rto_ltime"
             }

      assert Logex.Declarations.a_or_an("rto", "`rto`") == "an `rto`"
    end

    test "from Elixir, a timer takes no preset: that is the number on its instruction" do
      for {type, named} <- [{"tof", "a tof"}, {"tp", "a tp"}, {"rto", "an rto"}] do
        tag = %Logex.Tag{
          name: "f",
          type: Logex.FbType.builtin(type),
          section: :var,
          initial: %{"pre" => 4}
        }

        assert Logex.Declarations.check(tag) == [
                 "`f` is #{named}: its preset is the number on its `#{type}` instruction, " <>
                   "as in `#{type} f 5000`, not an initial value on its declaration"
               ]
      end
    end
  end

  describe "counters (M3-1)" do
    @counters "var c ctu\nvar h ctd\nvar k ctud\nvar t1 ton\nvar a bool\nvar n dint\n"

    test "each runs a counter of its own kind or a ctud, a ctu or a ctd of the other kind " <>
           "told how to count both ways (decisions 67 and 85)" do
      assert source_errors(
               @counters <>
                 "xic a ctd c 5\nxic a ctu h 5\nxic a ton k 5\nxic a ctu t1 5\nxic a ctu a 5\n" <>
                 "ctu n 5\nctu 5 5\nctu c"
             ) == [
               "line 7: `ctd` runs #{@runs_ctd}, but `c` is a ctu (declared on line 1): a ctu " <>
                 "only counts up; declare it `var c ctud` to count both ways",
               "line 8: `ctu` runs #{@runs_ctu}, but `h` is a ctd (declared on line 2): a ctd " <>
                 "only counts down; declare it `var h ctud` to count both ways",
               "line 9: `ton` runs a ton or ton_ltime, but `k` is a ctud (declared on line 3)",
               "line 10: `ctu` runs #{@runs_ctu}, but `t1` is a ton (declared on line 4)",
               "line 11: `ctu` runs #{@runs_ctu}, but `a` is a bool (declared on line 5)",
               "line 12: `ctu` runs #{@runs_ctu}, but `n` is a dint (declared on line 6)",
               "line 13: `ctu` expects #{@runs_ctu}, found `5`",
               "line 14: `ctu` expects 2 operands (#{@runs_ctu}, then a preset), found 1"
             ]

      assert {:ok, program} =
               source_compile(
                 @counters <> "xic a ctu c 5\nxic a CTD h 0\nxic a ctu k 7\nxio a ctd k 7"
               )

      assert %{"c" => %{"pv" => 5}, "h" => %{"pv" => 0}, "k" => %{"pv" => 7}} =
               Logex.Program.initial_env(program)
    end

    test "one `ctu` and one `ctd` an instance, a ctud's two agreeing on its preset " <>
           "(decision 85)" do
      assert source_errors(
               @counters <>
                 "xic a ctu c 5\nxic a ctu c 6\nxic a ctd h 1\nxic a ctd h 1\nxic a ctu k 5\n" <>
                 "xic a ctd k 6\nxic a ctd k 5"
             ) == [
               "line 8: `c` is already run by the `ctu` on line 7: one `ctu` runs a counter's " <>
                 "count up",
               "line 10: `h` is already run by the `ctd` on line 9: one `ctd` runs a counter's " <>
                 "count down",
               "line 12: `k` already has the preset 5 from the `ctu` on line 11: the `ctu` and " <>
                 "the `ctd` of a ctud give it one preset, so this `ctd` takes 5 too",
               "line 13: `k` is already run by the `ctd` on line 12: one `ctd` runs a counter's " <>
                 "count down"
             ]

      # The `ctd` first, the `ctu` second: the second is cited, in its own words.
      assert source_errors(@counters <> "xic a ctd k 4 \nxic a ctu k 2\nxic a ctu c 1") == [
               "line 8: `k` already has the preset 4 from the `ctd` on line 7: the `ctu` and " <>
                 "the `ctd` of a ctud give it one preset, so this `ctu` takes 4 too"
             ]
    end

    test "its preset is a count of -2147483648 to 2147483647, and one from a tag is moved into `pv`" do
      assert source_errors(
               @counters <>
                 "xic a ctu c n\nxic a ctd h 2147483648\nxic a ctu k zz\nxic a ctd h n"
             ) == [
               "line 7: `ctu` takes its preset as a number, a count, found `n`: to preset `c` " <>
                 "from a tag, `move n c.pv` on a rung above",
               "line 8: `ctd` takes a preset of -2147483648 to 2147483647, found `2147483648`",
               "line 9: `ctu` takes its preset as a number, a count, found `zz`: to preset `k` " <>
                 "from a tag, `move zz k.pv` on a rung above",
               "line 10: `ctd` takes its preset as a number, a count, found `n`: to preset `h` " <>
                 "from a tag, `move n h.pv` on a rung above",
               "line 10: `h` is already run by the `ctd` on line 8: one `ctd` runs a counter's " <>
                 "count down"
             ]

      assert {:ok, program} = source_compile(@counters <> "xic a ctu c 2147483647")
      assert %{"pv" => 2_147_483_647} = Logex.Program.initial_env(program)["c"]
    end

    test "nothing may follow one on its path (decision 73), read by its own done member" do
      assert source_errors(
               @counters <>
                 "xic a ctu c 5 ote a\nxic a ( ctd h 5 | xic a ) ote a\nxic a ctu k 3\n" <>
                 "xic a ctd k 3 xic a"
             ) == [
               "line 7: `ote a` follows `ctu c` on its path: what passes on after a `ctu` is " <>
                 "not settled, so a `ctu` ends its path; read the counter with `xic c.q` on a " <>
                 "rung below",
               "line 8: `ote a` follows `ctd h` on its path: what passes on after a `ctd` is " <>
                 "not settled, so a `ctd` ends its path; read the counter with `xic h.q` on a " <>
                 "rung below",
               "line 10: `xic a` follows `ctd k` on its path: what passes on after a `ctd` is " <>
                 "not settled, so a `ctd` ends its path; read the counter with `xic k.qd` on a " <>
                 "rung below"
             ]

      # A name that runs no counter is read by the counter's `.q`.
      assert source_errors("var a bool\nxic a ctu a 3 ote a") == [
               "line 2: `ctu` runs #{@runs_ctu}, but `a` is a bool (declared on line 1)",
               "line 2: `ote a` follows `ctu a` on its path: what passes on after a `ctu` is not " <>
                 "settled, so a `ctu` ends its path; read the counter's `.q` on a rung below"
             ]
    end

    test "logic writes only its inputs `r`, `ld` and `pv` (decision 86), and reads every " <>
           "member" do
      runs = "xic a ctu c 5\nxic a ctd h 5\nxic a ctu k 5\nxic a ctd k 5\n"

      assert source_errors(
               @counters <>
                 runs <>
                 "move 1 c.cv\nxic a ote c.q\nxic a ote c.cu\nxic a ote h.un\nxic a ote k.ov\n" <>
                 "xic a ote k.qd\nmove 4 k.cv"
             ) == [
               "line 11: `move` writes `c.cv`, but logic may write only `.r` and `.pv` of a ctu",
               "line 12: `ote` writes `c.q`, but logic may write only `.r` and `.pv` of a ctu",
               "line 13: `ote` writes `c.cu`, but logic may write only `.r` and `.pv` of a ctu",
               "line 14: `ote` writes `h.un`, but logic may write only `.ld` and `.pv` of a ctd",
               "line 15: `ote` writes `k.ov`, but logic may write only `.r`, `.ld` and `.pv` of a " <>
                 "ctud",
               "line 16: `ote` writes `k.qd`, but logic may write only `.r`, `.ld` and `.pv` of a " <>
                 "ctud",
               "line 17: `move` writes `k.cv`, but logic may write only `.r`, `.ld` and `.pv` of a " <>
                 "ctud"
             ]

      # A ctud's `r` and `ld` are two bits, so an `ote` on each is no second `ote`.
      assert {:ok, []} =
               {:ok,
                source_warnings(
                  "var_input a bool\nvar_input b bool\nvar_output y bool\nvar k ctud\n" <>
                    runs_k() <>
                    "xic a ote k.r\nxic b ote k.ld\nmove 3 k.pv\n" <>
                    "xic k.qu xic k.qd xic k.ov xic k.un xic k.cu xic k.cd ge k.cv 1 ote y"
                )}
    end

    test "a storage bit is no counter's input" do
      assert source_errors(@counters <> "xic a ons c.r ote a\nxic a ctu c 3") == [
               "line 7: `ons` keeps its storage bit in a bool of its own, not in `c.r`, a member " <>
                 "of `c`, which its instance reads"
             ]
    end

    test "a counter no `ctu` or `ctd` runs is a warning, a reset alone running none" do
      assert source_warnings(
               "var c ctu\nvar h ctd\nvar k ctud\nvar_input a bool\n" <>
                 "xic a ote c.r\nxic a ote h.ld\nxic a ote k.r"
             ) == [
               "line 1: warning: `c` is a ctu, but no `ctu` runs it: it never counts",
               "line 2: warning: `h` is a ctd, but no `ctd` runs it: it never counts",
               "line 3: warning: `k` is a ctud, but no `ctu` or `ctd` runs it: it never counts"
             ]
    end

    test "an undeclared counter is offered its declaration, and a counter's word names no tag" do
      assert source_errors("ctu boxes 5") == [
               "line 1: `boxes` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var boxes ctu`)"
             ]

      assert source_errors("var ctu bool\nvar Ctd bool\nvar CTUD dint\nvar a bool\nxic a ote a") ==
               [
                 "line 1: `ctu` is an instruction and cannot name a tag",
                 "line 2: `Ctd` is an instruction and cannot name a tag",
                 "line 3: `CTUD` is a type and cannot name a tag"
               ]

      assert source_errors(@counters <> "xic a ctu k 5\ncal k a") == [
               "line 8: `cal` runs an instance of a user function block, but `k` is a ctud " <>
                 "(declared on line 3), which `ctu k` and `ctd k`, each with its preset, run"
             ]
    end

    test "from Elixir, a counter takes no preset: that is the number on its instruction" do
      for {type, word} <- [{"ctu", "ctu"}, {"ctd", "ctd"}, {"ctud", "ctu"}] do
        tag = %Logex.Tag{
          name: "c",
          type: Logex.FbType.builtin(type),
          section: :var,
          initial: %{"pv" => 4}
        }

        assert Logex.Declarations.check(tag) == [
                 "`c` is a #{type}: its preset is the number on its `#{word}` instruction, " <>
                   "as in `#{word} c 10`, not an initial value on its declaration"
               ]
      end
    end
  end

  describe "members (M1-6)" do
    @timer "var t1 ton\nvar a bool\nvar d dint\n"

    test "are typed, read anywhere, and written only where logic may: .pre and .acc" do
      assert {:ok, _} =
               source_compile(
                 @timer <>
                   "xic t1.dn xio t1.tt xic t1.en ote a\nmove t1.acc d\nmove t1.pre d\n" <>
                   "move 3000 t1.pre\nmove d t1.acc\neq t1.acc 5 ote a\nmove t1.acc t1.pre"
               )
    end

    test "take their type from the schema, as a tag takes its declaration's" do
      assert source_errors(
               @timer <>
                 "xic t1.acc ote a\nmove t1.dn d\nmove 2147483648 t1.pre\nlt t1.tt 5 ote a"
             ) == [
               "line 4: `xic` reads a bool, but `t1.acc` is a dint",
               "line 5: `move` writes `t1.dn`, a bool, into `d`, a dint: a bool does not widen " <>
                 "into a dint, and logex has no conversion between them",
               "line 6: `move` writes `2147483648` into `t1.pre`, a dint: it is outside -2147483648 to 2147483647",
               "line 7: `lt` reads a number or a bit string, but `t1.tt` is a bool"
             ]
    end

    test "a write to .dn, .tt or .en is one diagnostic, by every instruction that writes" do
      assert source_errors(
               @timer <>
                 "xic a ote t1.dn\nxic a otl t1.tt\nxic a otu t1.en\nmove 5 t1.dn\nxic a ons t1.en"
             ) ==
               for(
                 {word, member, line} <- [
                   {"ote", "dn", 4},
                   {"otl", "tt", 5},
                   {"otu", "en", 6},
                   {"move", "dn", 7},
                   {"ons", "en", 8}
                 ],
                 do:
                   "line #{line}: `#{word}` writes `t1.#{member}`, but logic may write only " <>
                     "`.pre` and `.acc` of a ton"
               )
    end

    test "an unknown member gets the member it is near, matched on its own name, or the list" do
      assert source_errors(
               @timer <>
                 "xic t1.dne ote a\nxic t1.DN ote a\nxic t1.et ote a\nxic t1.pt ote a\n" <>
                 "xic t1.in ote a\nxic t1.last ote a\nxic t1.q ote a"
             ) ==
               [
                 "line 4: `t1.dne` is not a member of `t1`, a ton — did you mean `t1.dn`?",
                 "line 5: `t1.DN` is not a member of `t1`, a ton — did you mean `t1.dn`? " <>
                   "(members are case-sensitive)"
               ] ++
                 for(
                   {member, line} <- [{"et", 6}, {"pt", 7}, {"in", 8}, {"last", 9}, {"q", 10}],
                   do:
                     "line #{line}: `t1.#{member}` is not a member of `t1`, a ton: " <>
                       "its members are `pre`, `acc`, `dn`, `tt` and `en`"
                 )
    end

    test "a dotted name on a tag that is not an instance, or past a member, is named" do
      assert source_errors(
               @timer <>
                 "xic a.b ote a\nxic d.3 ote a\nmove t1.acc.x d\nxic a.dn.x ote a\nxic t1.dn.x ote a"
             ) == [
               "line 4: `a.b` names a member of `a`, but `a` is a bool (declared on line 2): " <>
                 "only an instance of a function block has members",
               "line 6: `t1.acc.x` goes too deep: `t1.acc` is a dint, which has no members",
               "line 7: `a.dn.x` names a member of `a`, but `a` is a bool (declared on line 2): " <>
                 "only an instance of a function block has members",
               "line 8: `t1.dn.x` goes too deep: `t1.dn` is a bool, which has no members"
             ]
    end

    test "a bit of a member is bit access, as a bit of a tag is, and a bool has none" do
      assert source_errors(
               @timer <>
                 "move t1.acc.3 d\nxic t1.dn.0 ote a\nxic a.0 ote a\nmove t1.acc.3.x d\nmove t1.acc.3.4 d"
             ) == [
               "line 4: `move` writes `t1.acc.3`, a bool, into `d`, a dint: a bool does not widen " <>
                 "into a dint, and logex has no conversion between them",
               "line 5: `t1.dn.0` names a bit of `t1.dn`, a bool, which has no bits",
               "line 6: `a.0` names a bit of `a`, a bool, which has no bits",
               # Past a bit, as past a member, a path goes too deep, bit access or none.
               "line 7: `t1.acc.3.x` goes too deep: `t1.acc` is a dint, which has no members",
               "line 8: `t1.acc.3.4` goes too deep: `t1.acc` is a dint, which has no members"
             ]

      assert source_errors(
               @timer <> "move d.3.x d\nmove d.3.4 d\nxic a.0.1 ote a\nxic a.b.1 ote a"
             ) ==
               [
                 "line 4: `d.3.x` goes too deep: `d` is a dint, which has no members",
                 "line 5: `d.3.4` goes too deep: `d` is a dint, which has no members",
                 "line 6: `a.0.1` goes too deep: `a` is a bool, which has no members",
                 "line 7: `a.b.1` names a member of `a`, but `a` is a bool (declared on " <>
                   "line 2): only an instance of a function block has members"
               ]
    end

    test "a dotted name on a reserved word is named as such, never as undeclared" do
      assert source_errors(
               @timer <>
                 "xic ton.dn ote a\nxic VAR.dn xic bool.x ote a\nxic bool.3 xic ton.3.x ote a"
             ) == [
               "line 4: `ton.dn` begins with `ton`, an instruction, which cannot name a tag",
               "line 5: `VAR.dn` begins with `VAR`, a keyword, which cannot name a tag",
               "line 5: `bool.x` begins with `bool`, a type, which cannot name a tag",
               "line 6: `bool.3` begins with `bool`, a type, which cannot name a tag",
               "line 6: `ton.3.x` begins with `ton`, an instruction, which cannot name a tag"
             ]
    end

    test "an undeclared instance is named once, whichever members are used, and never " <>
           "reached into from another" do
      assert source_errors(
               "var timer1 ton\nvar a bool\nxic t9.dn ote a\nxic t9.tt ote a\nxic t9 ote a\n" <>
                 "xic timr1.dn ote a\nxic m1.t1.acc ote a\nxic timer1.dn ote a"
             ) == [
               "line 3: `t9` is not declared",
               "line 6: `timr1` is not declared — did you mean `timer1`?",
               "line 7: `m1` is not declared"
             ]
    end

    test "an instance named whole is refused, with a member suggested where one fits" do
      assert source_errors(
               @timer <>
                 "xic t1 ote a\nmove t1 d\nmove d t1\nxic a ote t1\neq t1 5 ote a\nmove t1 a"
             ) == [
               "line 4: `xic` reads a bool, but `t1` is a ton (declared on line 1): " <>
                 "name one of its members, as in `t1.dn`",
               "line 5: `move` reads a value, but `t1` is a ton (declared on line 1): " <>
                 "name one of its members, as in `t1.acc`",
               "line 6: `move` writes a value, but `t1` is a ton (declared on line 1): " <>
                 "name one of its members, as in `t1.pre`",
               "line 7: `ote` writes a bool, but `t1` is a ton (declared on line 1)",
               "line 8: `eq` reads a number or a bit string, but `t1` is a ton (declared on line 1): " <>
                 "name one of its members, as in `t1.acc`",
               # One diagnostic: an instance named whole is not also unified with `a`.
               "line 9: `move` reads a value, but `t1` is a ton (declared on line 1): " <>
                 "name one of its members, as in `t1.acc`"
             ]
    end

    test "of a timer declared from Elixir, cited without a line" do
      declared = [Logex.Tag.new!("t1", Logex.FbType.ton()), Logex.Tag.new!("a", :bool)]

      assert source_errors("xic t1 ote a\nxic a.dn ote a", declared) == [
               "line 1: `xic` reads a bool, but `t1` is a ton: name one of its members, " <>
                 "as in `t1.dn`",
               "line 2: `a.dn` names a member of `a`, but `a` is a bool: only an instance of a function block has members"
             ]

      assert {:ok, _} = source_compile("xic t1.dn ote a", declared)
    end
  end

  # A program never names a point: a configuration connects one to a var_input or a
  # var_output through the global at it (docs/organisation.md §4.5), so a name shaped like
  # a location, whose first part is not declared, is named as one (§4.7).
  describe "a location in a rung (M2-2)" do
    @located "is a location, written only after `at` on a configuration's `var_global` " <>
               "line: a program reaches a point through a var_input or var_output that the " <>
               "configuration connects to the global at it"

    test "is named as one, once a device, as any undeclared name" do
      source = """
      var_input go bool
      var_output lamp bool
      xic panel.i.0 ote lamp
      xic go ote panel.Q.3
      xic panel.q.1 ote drive.x.0
      xic go ote m1.i.x
      """

      assert source_errors(source) == [
               "line 3: `panel.i.0` #{@located}",
               "line 5: `drive` is not declared",
               "line 6: `m1` is not declared"
             ]

      # Whichever reading comes first, a device is reported once.
      assert source_errors("var_output lamp bool\nxic panel ote lamp\nxic panel.i.0 ote lamp") ==
               ["line 2: `panel` is not declared"]
    end

    test "in any spelling, and only in a location's shape: a device, `i` or `q`, then " <>
           "whole numbers" do
      source = """
      var_input go bool
      var_output lamp bool
      var d dint
      xic rack.Q.03 ote lamp
      move drive.i.0.7 d
      xic go ote panel.i
      xic go ote cell.q.1.x
      xic go ote io.iq.0
      xic bool.i.0 ote lamp
      """

      assert source_errors(source) == [
               "line 4: `rack.Q.03` #{@located}",
               "line 5: `drive.i.0.7` #{@located}",
               "line 6: `panel` is not declared",
               "line 7: `cell` is not declared",
               "line 8: `io` is not declared",
               "line 9: `bool.i.0` begins with `bool`, a type, which cannot name a tag"
             ]
    end

    test "a name whose first part is declared keeps that part's reading" do
      source = """
      var panel bool
      var t1 ton
      var_output lamp bool
      xic panel.i.0 ote lamp
      xic t1.q.0 ote lamp
      """

      assert source_errors(source) == [
               "line 4: `panel.i.0` names a member of `panel`, but `panel` is a bool " <>
                 "(declared on line 1): only an instance of a function block has members",
               "line 5: `t1.q.0` is not a member of `t1`, a ton: its members are `pre`, " <>
                 "`acc`, `dn`, `tt` and `en`"
             ]

      # An instance of a user function block keeps its member reading too (M2-5); a block's
      # name is no reserved word, so where no tag has it, it is a device like any other.
      {:ok, seal} =
        Logex.compile("function_block seal\nvar_input s bool\nvar_output q bool\nxic s ote q",
          name: "seal"
        )

      {:error, diagnostics} =
        Logex.compile(
          "var s1 seal\nvar_output lamp bool\nxic s1.i.0 ote lamp\nxic seal.q.1 ote lamp",
          name: "m",
          types: [seal]
        )

      assert Enum.map(diagnostics, &Logex.Diagnostic.format/1) == [
               "line 3: `s1.i.0` is not a member of `s1`, an instance of `seal`: its " <>
                 "members are `s` and `q`",
               "line 4: `seal.q.1` #{@located}"
             ]
    end

    # A location's message advises no declaration, so the note waits for the next name; and
    # a name a `ton` runs is shown the declaration that fits it, whatever its first use.
    test "the how-to note goes to the next name, and a name a `ton` runs is a timer" do
      assert source_errors("xic panel.i.0 ote b") == [
               "line 1: `panel.i.0` #{@located}",
               "line 1: `b` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as in `var b bool` or `var b dint`)"
             ]

      assert source_errors("xic panel.i.0 ote lamp\nton panel 1000") == [
               "line 1: `panel` is not declared (this program declares no tags: each is now " <>
                 "declared before the first rung, as `var panel ton`)",
               "line 1: `lamp` is not declared"
             ]
    end
  end

  describe "tags declared from Elixir (M1-3)" do
    test "are checked by the same rules as a declaration line" do
      assert source_errors("var ote bool") == [
               "line 1: `ote` is an instruction and cannot name a tag"
             ]

      assert_raise ArgumentError, "`ote` is an instruction and cannot name a tag", fn ->
        Logex.Tag.new!("ote", :bool)
      end

      assert_raise ArgumentError, ~s("t1 x" is not a tag name), fn ->
        Logex.Tag.new!("t1 x", :bool)
      end

      assert_raise ArgumentError,
                   "`i` is a var_input: its value comes from outside, " <>
                     "so it takes no initial value",
                   fn ->
                     Logex.Tag.new!("i", :bool, :var_input, 1)
                   end
    end

    test "are returned as declared, and start at their initial value" do
      assert Logex.Tag.new!("x", :bool) ==
               %Logex.Tag{name: "x", type: :bool, section: :var, initial: nil, line: nil}

      assert Logex.Tag.new!("x", :dint, :var, 2_147_483_647).initial == 2_147_483_647
      assert Logex.Tag.new!("x", :dint, :var, 0).initial == 0

      {:ok, program} =
        source_compile("var Lamp bool 1\nxic Lamp ote Lamp ote x\nmove 5 sp", [
          Logex.Tag.new!("x", :bool),
          Logex.Tag.new!("sp", :dint, :var_output, 5)
        ])

      assert Logex.Program.initial_env(program) == %{"Lamp" => 1, "x" => 0, "sp" => 5}
    end

    test "raise ArgumentError for every rule they break, whatever the argument" do
      for {args, message} <- [
            {["x", :bool, :input], "unknown section :input"},
            {["x", :dintt], "unknown type :dintt: #{@has_elixir} — did you mean `:dint`?"},
            # M3-2: a type spelled as one of logex's, in any case, is told the value that
            # declares it, and one near one, the nearest.
            {["x", :tof],
             "unknown type :tof: #{@has_elixir} — did you mean `Logex.FbType.tof()`?"},
            {["x", :Tp], "unknown type :Tp: #{@has_elixir} — did you mean `Logex.FbType.tp()`?"},
            {["x", "bool"], ~s(unknown type "bool": #{@has_elixir} — did you mean `:bool`?)},
            {["x", :ctuu],
             "unknown type :ctuu: #{@has_elixir} — did you mean `Logex.FbType.ctu()`?"},
            {["x", {:tof}], "unknown type {:tof}: #{@has_elixir}"},
            {["ote", :int], "`ote` is an instruction and cannot name a tag"},
            {[{:a}, :bool, :var_input, 1], "{:a} is not a tag name"},
            # 0 is the default, and still not the program's to give.
            {["i", :bool, :var_input, 0],
             "`i` is a var_input: its value comes from outside, so it takes no initial value"},
            {["a", :dint, :var, {1}], "the initial value of `a` must be an integer, found {1}"},
            {["a", :bool, :var, "1"], ~s(the initial value of `a` must be an integer, found "1")},
            {["x", :dint, :var, -2_147_483_649],
             "`x` is a dint: `-2147483649` is outside -2147483648 to 2147483647"},
            {["x", :bool, :var, -1],
             "`x` is a bool: its initial value must be 0 or 1, found `-1`"},
            {["x", :dintt, :var, 5],
             "unknown type :dintt: #{@has_elixir} — did you mean `:dint`?"},
            {[" a", :bool], ~s(" a" is not a tag name)},
            {["t1.dn", :bool],
             "`t1.dn` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`"},
            {["m1.t1.acc", :bool],
             "`m1.t1.acc` cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`"},
            {["a b", :bool], ~s("a b" is not a tag name)}
          ] do
        assert_raise ArgumentError, message, fn -> apply(Logex.Tag, :new!, args) end
      end

      # M3-3 (decision 97): a negative initial value is one a line can say now, `var x dint
      # -1`, so from Elixir too a dint may start negative.
      assert %Logex.Tag{initial: -1} = Logex.Tag.new!("x", :dint, :var, -1)

      assert %Logex.Tag{initial: -2_147_483_648} =
               Logex.Tag.new!("x", :dint, :var_output, -2_147_483_648)
    end

    test "are checked again as they enter the table, however they were built" do
      for {declared, message} <- [
            {[%Logex.Tag{name: "a", type: :float, section: :var}],
             "unknown type :float: #{@has_elixir}"},
            {[%Logex.Tag{name: "a", type: :bool, section: :var, initial: 7}],
             "`a` is a bool: its initial value must be 0 or 1, found `7`"},
            {[%Logex.Tag{name: "a", type: :bool, section: :var, initial: -7}],
             "`a` is a bool: its initial value must be 0 or 1, found `-7`"},
            {[
               %Logex.Tag{
                 name: "a",
                 type: Logex.FbType.ton(),
                 section: :var,
                 initial: %{"pre" => 5000}
               }
             ],
             "`a` is a ton: its preset is the number on its `ton` instruction, " <>
               "as in `ton a 5000`, not an initial value on its declaration"},
            {[%Logex.Tag{name: "a", type: %Logex.FbType{name: nil, members: nil}, section: :var}],
             "unknown function block type nil: logex has the built-in types of Logex.FbType.builtins/0 " <>
               @given},
            {[
               %Logex.Tag{
                 name: "a",
                 type: %Logex.FbType{name: "ton", members: :junk},
                 section: :var,
                 initial: %{"acc" => 1}
               }
             ],
             ~s|unknown function block type "ton": logex has the built-in types of Logex.FbType.builtins/0 | <>
               @given},
            # A line marks a tag declared in source, which the warnings would then cite.
            {[%Logex.Tag{name: "a", type: :bool, section: :var, line: 2}],
             "a tag declared from Elixir has no line, got: 2"},
            {["a"], ~s(expected a %Logex.Tag{}, got: "a")},
            {%Logex.Tag{name: "a", type: :bool, section: :var},
             "declared must be a list of %Logex.Tag{}, got: " <>
               inspect(%Logex.Tag{name: "a", type: :bool, section: :var})}
          ] do
        assert_raise ArgumentError, message, fn -> source_compile("xic a ote a", declared) end
      end
    end

    test "enter the table before the source's own, which may not clash with them" do
      declared = [Logex.Tag.new!("a", :bool), Logex.Tag.new!("Start", :bool)]

      assert source_errors("var a bool\nvar start bool", declared) == [
               "line 1: `a` is declared twice: the caller's table already has it",
               "line 2: `start` and `Start` (the caller's table) differ only in case: " <>
                 "tags are case-sensitive, so these would be two tags"
             ]
    end

    test "that clash among themselves raise" do
      assert_raise ArgumentError,
                   "`a` is declared twice: the caller's table already has it",
                   fn ->
                     source_compile("ote a", [
                       Logex.Tag.new!("a", :bool),
                       Logex.Tag.new!("a", :dint)
                     ])
                   end
    end
  end

  defp compile(source) do
    {:ok, tokens, _} = Compiler.tokenize(source)
    {:ok, ast} = Compiler.parse(tokens)
    Compiler.instructionize(ast, @declared)
  end

  # From source alone, or with a table declared from Elixir: the M1-3 cases.
  defp source_compile(source, declared \\ []) do
    {:ok, tokens, _} = Compiler.tokenize(source)
    {:ok, ast} = Compiler.parse(tokens)
    Compiler.instructionize(ast, declared)
  end

  defp runs_k, do: "xic a ctu k 5\nxic b ctd k 5\n"

  defp source_warnings(source) do
    {:ok, program} = source_compile(source)
    Enum.map(program.warnings, &Logex.Diagnostic.format/1)
  end

  defp source_errors(source, declared \\ []) do
    {:error, diagnostics} = source_compile(source, declared)
    Enum.map(diagnostics, &Logex.Diagnostic.format/1)
  end

  defp errors(source) do
    {:error, diagnostics} = compile(source)
    Enum.map(diagnostics, &Logex.Diagnostic.format/1)
  end

  defp run(source, env) do
    {:ok, program} = compile(source)
    state = %Logex.Instance{type: program.name, env: env, now: 0, first: true}
    {_outputs, state} = Logex.Runtime.call(program, state, %{}, %Logex.Scan{now: 0, first: true})
    state.env
  end
end
