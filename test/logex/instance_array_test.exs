defmodule Logex.InstanceArrayTest do
  @moduledoc """
  PLAN M5-14: arrays of function block instances (`docs/organisation.md` §4.12, decision
  154), every rule from source through `Logex.compile/2`, `Logex.Runtime.call/4`,
  `Logex.Edit`, `Logex.Configuration` and `Logex.Runtime.get/2`: an array of timers, of
  counters or of a user block's instances, `var lane_t ton[4]`, `var lane_c ctu_int[4]` or
  `var lanes seal[4]`, of one to three dimensions, the long and the typed variants among
  them, each element an instance of its own with its own path, `lane_t[2]`; a literal
  subscript on every instruction that runs one, `ton lane_t[2] 500`, `ctu lane_c[1] 5` or
  `cal lanes[2] …`, and one a tag subscripts refused, told why; a member read or written by
  literal subscripts or through a tag subscript, `xic lane_t[slot].dn` or `move 0
  lane_c[i].pv`, one outside its dimension M5-12's index fault; M1-6's one-run rule and
  decision 85's two counter rungs per element; an edit's preset, resume and block list by
  the element's path; the warnings and the event task's warnings naming each element; the
  host contract and the state check of an array of instances, at depth for user blocks
  holding arrays; and a configuration, where an array of instances is never a global, a
  connection or located.

  Each element's behaviour is restated here as a scalar instance's of its type, never read
  from `Logex.Runtime`.
  """
  use ExUnit.Case, async: true

  alias Logex.{Configuration, Edit, Fault, Runtime, Scan, Walk}

  @seal "function_block seal\nvar_input s bool\nvar_output q bool\nvar t ton\nvar e bool\n" <>
          "xic s ton t 30\nxic t.dn ote q\nxic s ons e\n"

  defp seal do
    {:ok, seal} = Logex.compile(@seal, name: "seal")
    seal
  end

  defp program(source, types \\ [], name \\ "p") do
    {:ok, program} = Logex.compile(source, name: name, types: types)
    program
  end

  defp messages(source, types \\ []) do
    {:error, diagnostics} = Logex.compile(source, name: "p", types: types)
    Enum.map(diagnostics, &{&1.line, &1.message})
  end

  defp warnings(source, types \\ []),
    do: Enum.map(program(source, types).warnings, &{&1.line, &1.message})

  # Scans of one instance through call/4 at the times given, the first a first scan, each
  # with its inputs: the last outputs and the state.
  defp run(program, scans, state \\ nil) do
    state = state || Runtime.instance(program)

    Enum.reduce(scans, {nil, state}, fn {now, inputs}, {_outputs, state} ->
      Runtime.call(program, state, inputs, %Scan{now: now, first: state.first})
    end)
  end

  defp element(state, array, i), do: elem(state.env[array], i)

  defp fault(instruction, line, read, path \\ nil, file \\ nil),
    do: %Fault{
      severity: :major,
      kind: :index_out_of_range,
      instruction: instruction,
      path: path,
      file: file,
      line: line,
      read: List.to_tuple(read)
    }

  # Restated: a ton's state, IEC's TON with logex's members (docs/naming.md, `ton`), as a
  # scalar `ton` keeps it.
  defp ton(pre, acc, dn, tt, en, last),
    do: %{"pre" => pre, "acc" => acc, "dn" => dn, "tt" => tt, "en" => en, "last" => last}

  describe "the declaration (decision 154)" do
    test "an array of timers, counters or a user block's instances, of one to three dimensions, starts each element as an instance of its own" do
      p =
        program(
          "var lane_t ton[4]\nvar lane_c ctu_int[2]\nvar grid ctud[2,3]\nvar cube tof[2,2,2]\n" <>
            "var cure ton_ltime[2]\nvar lanes seal[3]\nvar go bool\n" <>
            "xic go ton lane_t[2] 500\nxic go ctu lane_c[1] 7\nxic go ctu grid[1,2] 4\n" <>
            "xic go ctd grid[1,2] 4\nxic go tof cube[1,0,1] 20\nxic go ton cure[0] 3000000\n" <>
            "cal lanes[2] go go",
          [seal()]
        )

      state = Runtime.instance(p)
      assert tuple_size(state.env["lane_t"]) == 4
      # Each element's preset is the number on the instruction that runs it; the others
      # start at their type's 0.
      assert element(state, "lane_t", 2) == ton(500, 0, 0, 0, 0, 0)

      for i <- [0, 1, 3], do: assert(element(state, "lane_t", i) == ton(0, 0, 0, 0, 0, 0))

      assert %{"pv" => 7, "cv" => 0, "ov" => 0} = element(state, "lane_c", 1)
      assert %{"pv" => 0} = element(state, "lane_c", 0)
      assert %{"pv" => 4, "qd" => 0, "qu" => 0} = elem(element(state, "grid", 1), 2)
      assert %{"pre" => 20} = state.env["cube"] |> elem(1) |> elem(0) |> elem(1)
      assert %{"pre" => 3_000_000} = element(state, "cure", 0)
      assert %{"s" => 0, "q" => 0, "e" => 0, "t" => %{"pre" => 30}} = element(state, "lanes", 2)
    end

    test "an array of instances takes no initial list and no section but var, and its sizes meet every array's rule, each at its line" do
      assert messages("var lane_t ton[4] 1 2 3 4\nvar a bool\nxic a ton lane_t[2] 500") == [
               {1,
                "`lane_t` is an array of 4 tons, which takes no initial values: each " <>
                  "element's preset is the number on its `ton` instruction, as in " <>
                  "`ton lane_t[0] 5000`"}
             ]

      # Whatever the list holds, a word among its literals too.
      assert messages("var lane_t ton[2] 1 x\nvar a bool\nxic a ton lane_t[1] 500") == [
               {1,
                "`lane_t` is an array of 2 tons, which takes no initial values: each " <>
                  "element's preset is the number on its `ton` instruction, as in " <>
                  "`ton lane_t[0] 5000`"}
             ]

      assert messages("var lanes seal[2] 1 2\nvar a bool\ncal lanes[1] a a", [seal()]) == [
               {1,
                "`lanes` is an array of 2 instances of `seal`, which takes no initial values: " <>
                  "each element's members start where its type says"}
             ]

      for section <- ~w(var_input var_output var_external) do
        assert messages("#{section} lane_c ctud[2]\nvar a bool\nxic a ctu lane_c[1] 5") == [
                 {1,
                  "`lane_c` is an array of 2 ctuds: an array of instances is the program's " <>
                    "own, declared with `var`, as in `var lane_c ctud[2]`, not with `#{section}`"}
               ]
      end

      assert messages("var t ton[0]\nvar a bool\nxic a ton t[0] 5") == [
               {1,
                "`t` is declared with a dimension of 0, `[0]`: each dimension of an array " <>
                  "holds 1 element or more"}
             ]

      assert messages("var t ton[2,2,2,2]\nvar a bool\nxic a ton t[0,0,0,0] 5") == [
               {1,
                "`t` is declared with 4 dimensions, `[2,2,2,2]`: an array has one to three, " <>
                  "as in `int[8]`, `int[4,8]` or `int[2,3,4]`"}
             ]

      assert messages("var t ton[300,300]\nvar a bool\nxic a ton t[0,0] 5") == [
               {1, "`t` would hold 90000 elements, `[300,300]`: an array holds 65536 at most"}
             ]

      assert messages("var t ton[n]\nvar a bool\nxic a ton t[0] 5") == [
               {1,
                "`t` is declared `ton[n]`, sized by `n`: an array's sizes are literal " <>
                  "numbers, as in `int[8]`, fixed when the program compiles"}
             ]

      assert [{1, "unknown type `tonn`: logex has " <> _}] =
               messages("var t tonn[2]\nvar a bool\nxic a ton t[0] 5")
    end

    test "a block never holds an array of instances of itself, at any depth" do
      {:error, [diagnostic]} =
        Logex.compile("function_block seal\nvar_output q bool\nvar s2 seal[2]\nxic q ote q",
          name: "seal"
        )

      assert {diagnostic.line, diagnostic.message} ==
               {3,
                "`seal` cannot hold an instance of `seal`: a function block never holds an " <>
                  "instance of itself"}

      inner = program("function_block inner\nvar_output q bool\nxic q ote q", [], "inner")

      {:ok, outer} =
        Logex.compile("function_block outer\nvar_output q bool\nvar i inner[2]\nxic q ote q",
          name: "outer",
          types: [inner]
        )

      {:error, [diagnostic]} =
        Logex.compile(
          "function_block inner\nvar_output q bool\nvar o outer[2]\nxic q ote q",
          name: "inner",
          types: [outer]
        )

      assert diagnostic.message =~ "never holds an instance of itself"
    end

    test "from Elixir, an array of instances is declared as an instance is, and each rule refuses it in the host's words" do
      ton = Logex.FbType.ton()
      tag = Logex.Tag.new!("lane_t", {:array, ton, [2]}, :var)
      assert tag.type == {:array, ton, [2]}

      assert_raise ArgumentError,
                   "`lane_t` is an array of 2 tons: an array of instances is the program's own, " <>
                     "declared with `var`, as in `var lane_t ton[2]`, not with `var_input`",
                   fn -> Logex.Tag.new!("lane_t", {:array, ton, [2]}, :var_input) end

      assert_raise ArgumentError,
                   "`lane_t` is an array of 2 tons, which takes no initial values: each " <>
                     "element's preset is the number on its `ton` instruction, as in " <>
                     "`ton lane_t[0] 5000`",
                   fn -> Logex.Tag.new!("lane_t", {:array, ton, [2]}, :var, %{[0] => %{}}) end

      assert_raise ArgumentError,
                   "`lane_t` is declared with a dimension of 0, `[0]`: each dimension of an " <>
                     "array holds 1 element or more",
                   fn -> Logex.Tag.new!("lane_t", {:array, ton, [0]}, :var) end

      assert_raise ArgumentError, ~r/^unknown function block type "tonx"/, fn ->
        Logex.Tag.new!("lane_t", {:array, %{ton | name: "tonx"}, [2]}, :var)
      end

      # M5-14's review: an array of a user block's instances declared from Elixir holds the
      # one version of its block the types given hold, as a scalar instance does.
      {:ok, other} =
        Logex.compile(String.replace(@seal, "ton t 30", "ton t 40"), name: "seal")

      routine = Logex.Compiler.parse(elem(Logex.Compiler.tokenize("xic go ote q"), 1))
      go = [Logex.Tag.new!("go", :bool, :var_input), Logex.Tag.new!("q", :bool, :var_output)]

      for tag <- [
            Logex.Tag.new!("lanes", {:array, other, [2]}, :var),
            Logex.Tag.new!("lane", other, :var)
          ] do
        assert_raise ArgumentError,
                     "a tag declared from Elixir holds a function block named `seal` other " <>
                       "than the one of that name in the types given or in another tag: give " <>
                       "every instance of a block the same version, compiled against the same " <>
                       "types",
                     fn ->
                       Logex.Compiler.instructionize(elem(routine, 1), [tag | go], [seal()])
                     end
      end
    end
  end

  # Decisions 370 and 403: a declaration counts every tag, element and instance its first
  # state holds, at every depth, summed, an elementary tag, an element, a timer or a
  # counter one each and an instance of a user block one and what its type holds, and past
  # 65,536 it is refused at its line, as one array past it is.
  describe "an instance's size at every depth (decisions 370 and 403)" do
    @deep "a declaration holds 65536 at most, counting every tag, element and instance it " <>
            "holds at every depth"

    defp block!(source, name, types \\ []) do
      {:ok, type} = Logex.compile(source, name: name, types: types)
      type
    end

    # `k` holds two bools and `ton[253]`, 255, and `cell` two bools and 255 of `k`, 65,282:
    # an instance of `cell` holds 65,283, within the bound, and two do not.
    defp nest do
      k =
        block!(
          "function_block k\nvar_input x bool\nvar_output y bool\nvar t ton[253]\n" <>
            "xic x ton t[0] 10\nxic t[0].dn ote y",
          "k"
        )

      cell =
        block!(
          "function_block cell\nvar_input x bool\nvar_output y bool\nvar c k[255]\ncal c[0] x y",
          "cell",
          [k]
        )

      {k, cell}
    end

    # RV-9's `k`, two bools and `ton[256]`, 258.
    defp k256,
      do:
        block!(
          "function_block k\nvar_input x bool\nvar_output y bool\nvar t ton[256]\n" <>
            "xic x ton t[0] 10\nxic t[0].dn ote y",
          "k"
        )

    defp held(declaration), do: "var_input x bool\nvar_output y bool\n#{declaration}\n"

    test "an array of blocks each holding 255 blocks of ton[253] is refused at its line" do
      {k, cell} = nest()
      assert {k.elements, cell.elements} == {255, 65_282}

      assert messages(held("var row cell[256]") <> "cal row[0] x y", [cell]) == [
               {3,
                "`row` would hold 16712448 elements at every depth, 256 instances of `cell`, " <>
                  "`[256]`, each counting itself and the 65282 its type holds: " <> @deep}
             ]
    end

    # Decision 403's own: `cell[256]` of a block holding `ton[256]` alone holds 256
    # instances and 65,536 timers, 65,792, refused in a block's file and in a program,
    # where RV-9's count took it at 65,536.
    test "cell[256] of a block holding ton[256] alone is refused at 65,792" do
      k =
        block!(
          "function_block k\nvar t ton[256]\nxic t[1].dn ton t[0] 10\nxic t[0].dn ton t[1] 10",
          "k"
        )

      assert k.elements == 256

      assert {:error, [%Logex.Diagnostic{line: 2, message: message}]} =
               Logex.compile("function_block cell\nvar c k[256]\ncal c[0]",
                 name: "cell",
                 types: [k]
               )

      assert message ==
               "`c` would hold 65792 elements at every depth, 256 instances of `k`, `[256]`, " <>
                 "each counting itself and the 256 its type holds: " <> @deep

      assert messages(held("var cell k[256]") <> "cal cell[0]\nxic x ote y", [k]) == [
               {3,
                "`cell` would hold 65792 elements at every depth, 256 instances of `k`, " <>
                  "`[256]`, each counting itself and the 256 its type holds: " <> @deep}
             ]

      assert %Logex.Program{} =
               program(held("var cell k[255]") <> "cal cell[0]\nxic x ote y", [k])
    end

    # Decision 403's own: a single instance counts what its type holds, so a block holding
    # two `int[40000]` alone compiles, its own declarations each within the bound, and an
    # instance of it is refused, the instance and its 80,000 elements; the instance itself
    # counted as an element of an array of instances is (decision 429).
    test "var x two, two holding two int[40000] alone, is refused at 80,001 (decision 429)" do
      two =
        block!(
          "function_block two\nvar a int[40000]\nvar b int[40000]\nxic a[0].0 ote b[0].1",
          "two"
        )

      assert two.elements == 80_000

      assert messages("var x two\nvar_input go bool\nvar_output q bool\nxic go ote q", [two]) == [
               {1,
                "`x` would hold 80001 elements at every depth, the instance itself and the " <>
                  "80000 its type `two` holds: " <> @deep}
             ]

      assert_raise ArgumentError,
                   "`x` would hold 80001 elements at every depth, the instance itself and the " <>
                     "80000 its type `two` holds: " <> @deep,
                   fn -> Logex.Tag.new!("x", two) end
    end

    test "exactly 65,536 at every depth are taken, and 65,537 refused, an array's and an instance's" do
      {k, cell} = nest()

      assert %Logex.Program{} = program(held("var row cell[1]") <> "cal row[0] x y", [cell])
      assert %Logex.Program{} = program(held("var one cell") <> "cal one x y", [cell])
      assert %Logex.Program{} = program(held("var row k[256]") <> "cal row[0] x y", [k])

      # RV-9's `k[256]`, 256 blocks of two bools and `ton[256]`, taken at 65,536 by its
      # count, is 66,304 by decision 403's.
      assert messages(held("var row k[256]") <> "cal row[0] x y", [k256()]) == [
               {3,
                "`row` would hold 66304 elements at every depth, 256 instances of `k`, " <>
                  "`[256]`, each counting itself and the 258 its type holds: " <> @deep}
             ]

      assert messages(held("var row k[257]") <> "cal row[0] x y", [k256()]) == [
               {3,
                "`row` would hold 66563 elements at every depth, 257 instances of `k`, " <>
                  "`[257]`, each counting itself and the 258 its type holds: " <> @deep}
             ]

      big =
        block!(
          "function_block big\nvar_input x bool\nvar_output y bool\nvar a int[65536]\n" <>
            "var b int[1]\nxic x ote y",
          "big"
        )

      assert messages(held("var one big") <> "cal one x y", [big]) == [
               {3,
                "`one` would hold 65540 elements at every depth, the instance itself and the " <>
                  "65539 its type `big` holds: " <> @deep}
             ]

      assert messages(held("var row big[1]") <> "cal row[0] x y", [big]) == [
               {3,
                "`row` would hold 65540 elements at every depth, 1 instance of `big`, `[1]`, " <>
                  "each counting itself and the 65539 its type holds: " <> @deep}
             ]

      # Counted decision 403's way: two bools and `int[65533]` are 65,535, an instance of
      # them 65,536, taken alone and as an array of one; a bool more is 65,537, refused.
      edge = fn extra ->
        block!(
          "function_block edge\nvar_input x bool\nvar_output y bool\nvar a int[65533]\n" <>
            extra <> "xic x ote y",
          "edge"
        )
      end

      taken = edge.("")
      over = edge.("var b bool\n")
      assert {taken.elements, over.elements} == {65_535, 65_536}
      assert %Logex.Program{} = program(held("var one edge") <> "cal one x y", [taken])
      assert %Logex.Program{} = program(held("var row edge[1]") <> "cal row[0] x y", [taken])

      assert messages(held("var one edge") <> "cal one x y", [over]) == [
               {3,
                "`one` would hold 65537 elements at every depth, the instance itself and the " <>
                  "65536 its type `edge` holds: " <> @deep}
             ]

      assert messages(held("var row edge[1]") <> "cal row[0] x y", [over]) == [
               {3,
                "`row` would hold 65537 elements at every depth, 1 instance of `edge`, `[1]`, " <>
                  "each counting itself and the 65536 its type holds: " <> @deep}
             ]

      assert_raise ArgumentError,
                   "`one` would hold 65537 elements at every depth, the instance itself and " <>
                     "the 65536 its type `edge` holds: " <> @deep,
                   fn -> Logex.Tag.new!("one", over) end

      assert %Logex.Tag{} = Logex.Tag.new!("one", taken)

      # A block of one tag alone holds 1, so an array of 32,768 of it holds 65,536, taken,
      # and one of 32,769, 65,538, is refused.
      one = block!("function_block one\nvar_output q bool\nxio q ote q", "one")
      assert one.elements == 1

      assert %Logex.Program{} =
               program(held("var row one[32768]") <> "cal row[0] y", [one])

      assert messages(held("var row one[32769]") <> "cal row[0] y", [one]) == [
               {3,
                "`row` would hold 65538 elements at every depth, 32769 instances of `one`, " <>
                  "`[32769]`, each counting itself and the 1 its type holds: " <> @deep}
             ]

      # A built-in type's members are not counted: an array of 65,536 timers is the single
      # array's bound, 65,537 refused in its words.
      assert %Logex.Program{} =
               program(held("var t ton[65536]") <> "xic x ton t[0] 5\nxic t[0].dn ote y")

      assert messages(held("var t ton[65537]") <> "xic x ton t[0] 5") == [
               {3, "`t` would hold 65537 elements, `[65537]`: an array holds 65536 at most"}
             ]
    end

    # The review's shape (a6-compile-scale-8): `cell` holds two bools, a dint and one
    # timer and no array, 4, so an array of cells counts each element and the 4 it holds,
    # `row` holding 1,282, and 256 rows, which RV-9's count took at 65,536, hold 328,448:
    # refused in a program and in a block's file, where RV-9's refused only 256 of those.
    test "an array of blocks whose type holds no array counts each element and what it holds, at any depth" do
      cell =
        block!(
          "function_block cell\nvar_input x bool\nvar_output y bool\nvar retain k dint\n" <>
            "var t ton\nxic x ton t 100\nxic t.dn ote y",
          "cell"
        )

      row =
        block!(
          "function_block row\nvar_input x bool\nvar_output y bool\nvar c cell[256]\ncal c[0] x y",
          "row",
          [cell]
        )

      assert {cell.elements, row.elements} == {4, 1_282}
      assert %Logex.Program{} = program(held("var r row[51]") <> "cal r[0] x y", [row])

      assert messages(held("var r row[256]") <> "cal r[0] x y", [row]) == [
               {3,
                "`r` would hold 328448 elements at every depth, 256 instances of `row`, " <>
                  "`[256]`, each counting itself and the 1282 its type holds: " <> @deep}
             ]

      assert {:error, [%Logex.Diagnostic{line: 4, message: message}]} =
               Logex.compile(
                 "function_block grid\nvar_input x bool\nvar_output y bool\nvar r row[256]\n" <>
                   "cal r[0] x y",
                 name: "grid",
                 types: [row]
               )

      assert message ==
               "`r` would hold 328448 elements at every depth, 256 instances of `row`, " <>
                 "`[256]`, each counting itself and the 1282 its type holds: " <> @deep
    end

    # Decision 403, which settles the reading RV-9's review left (decision 370 counted
    # only through arrays): an instance that is no array's element counts itself and what
    # its type holds, so a block of two single timers holds 4 with its two bools, and an
    # array of 65,536 of them is refused; a chain of blocks each holding two single
    # instances of the one below holds 124 at depth 4, and 65,536 of it are refused.
    test "an instance that is no array's element counts itself and what its type holds (decision 403)" do
      pair =
        block!(
          "function_block pair\nvar_input x bool\nvar_output y bool\nvar a ton\nvar b ton\n" <>
            "xic x ton a 10\nxic x ton b 10\nxic a.dn xic b.dn ote y",
          "pair"
        )

      chain =
        Enum.reduce(1..4, pair, fn i, below ->
          block!(
            "function_block d#{i}\nvar_input x bool\nvar_output y bool\n" <>
              "var l #{below.name}\nvar r #{below.name}\ncal l x y\ncal r x y",
            "d#{i}",
            [below]
          )
        end)

      assert {pair.elements, chain.elements} == {4, 124}
      assert %Logex.Program{} = program(held("var w pair[13107]") <> "cal w[0] x y", [pair])
      assert %Logex.Program{} = program(held("var top d4[524]") <> "cal top[0] x y", [chain])

      assert messages(held("var w pair[65536]") <> "cal w[0] x y", [pair]) == [
               {3,
                "`w` would hold 327680 elements at every depth, 65536 instances of `pair`, " <>
                  "`[65536]`, each counting itself and the 4 its type holds: " <> @deep}
             ]

      assert messages(held("var top d4[65536]") <> "cal top[0] x y", [chain]) == [
               {3,
                "`top` would hold 8192000 elements at every depth, 65536 instances of `d4`, " <>
                  "`[65536]`, each counting itself and the 124 its type holds: " <> @deep}
             ]
    end

    # Decision 403's own: a block of 200 single timers alone holds 200, and `wide[65536]`,
    # 13,107,200 timers that RV-9's count took, is refused at 13,172,736, the 65,536
    # instances among them.
    test "a block of 200 single timers alone: wide[65536] is refused" do
      timers = for i <- 1..200, do: "t#{i}"

      wide =
        block!(
          "function_block wide\n" <>
            Enum.map_join(timers, &"var #{&1} ton\n") <>
            "xic t200.dn ton t1 10\n" <>
            Enum.map_join(Enum.zip(timers, tl(timers)), fn {a, b} ->
              "xic #{a}.dn ton #{b} 10\n"
            end),
          "wide"
        )

      assert wide.elements == 200

      assert %Logex.Program{} =
               program(held("var w wide[326]") <> "cal w[0]\nxic x ote y", [wide])

      assert messages(held("var w wide[65536]") <> "cal w[0]\nxic x ote y", [wide]) == [
               {3,
                "`w` would hold 13172736 elements at every depth, 65536 instances of `wide`, " <>
                  "`[65536]`, each counting itself and the 200 its type holds: " <> @deep}
             ]

      assert_raise ArgumentError,
                   "`w` would hold 13172736 elements at every depth, 65536 instances of " <>
                     "`wide`, `[65536]`, each counting itself and the 200 its type holds: " <>
                     @deep,
                   fn -> Logex.Tag.new!("w", {:array, wide, [65_536]}) end
    end

    # Decision 403's own: a chain of blocks each holding two single instances of the one
    # below, `d1` two timers alone, holds 2^(n + 1) - 2 at depth n, so an instance of
    # `d15` holds 65,535 and is taken, one of `d16` 131,071 and is refused, and so is
    # `d17`'s own declaration of one, at its line. Nothing is built: the refused compile
    # at depth 16 costs no more than the compile at depth 1 taken beside it, given the
    # same types, the least of five runs of each, in a process of its own whose heap the
    # collector never visits.
    test "a chain of blocks each holding two of the one below is refused at the depth that passes 65,536" do
      d1 =
        block!(
          "function_block d1\nvar l ton\nvar r ton\nxic l.dn ton r 10\nxic r.dn ton l 10",
          "d1"
        )

      chain =
        Enum.scan(2..16, d1, fn i, below ->
          block!(
            "function_block d#{i}\nvar l d#{i - 1}\nvar r d#{i - 1}\ncal l\ncal r",
            "d#{i}",
            [
              below
            ]
          )
        end)

      [d15, d16] = Enum.take(chain, -2)
      assert {d1.elements, d15.elements, d16.elements} == {2, 65_534, 131_070}
      types = [d1, d15, d16]
      source = fn type -> held("var top #{type.name}") <> "cal top\nxic x ote y" end
      assert %Logex.Program{} = program(source.(d15), types)

      assert messages(source.(d16), types) == [
               {3,
                "`top` would hold 131071 elements at every depth, the instance itself and the " <>
                  "131070 its type `d16` holds: " <> @deep}
             ]

      assert {:error, diagnostics} =
               Logex.compile("function_block d17\nvar l d16\nvar r d16\ncal l\ncal r",
                 name: "d17",
                 types: [d16]
               )

      assert for(
               %Logex.Diagnostic{line: line, message: message} <- diagnostics,
               do: {line, message}
             ) ==
               for(
                 {line, tag} <- [{2, "l"}, {3, "r"}],
                 do:
                   {line,
                    "`#{tag}` would hold 131071 elements at every depth, the instance itself " <>
                      "and the 131070 its type `d16` holds: " <> @deep}
               )

      cost = fn type ->
        parent = self()

        Enum.min(
          for _run <- 1..5 do
            {_pid, ref} =
              :erlang.spawn_opt(
                fn ->
                  {:reductions, before} = Process.info(self(), :reductions)
                  result = Logex.compile(source.(type), name: "p", types: types)
                  {:reductions, later} = Process.info(self(), :reductions)
                  send(parent, {:compiled, elem(result, 0), later - before})
                end,
                [:monitor, min_heap_size: 4_000_000]
              )

            assert_receive {:compiled, _outcome, reductions}, 10_000
            assert_receive {:DOWN, ^ref, :process, _, :normal}, 10_000
            reductions
          end
        )
      end

      deep = cost.(d16)
      shallow = cost.(d1)
      assert deep <= shallow, "#{deep} refused at depth 16, #{shallow} taken at depth 1"
    end

    test "in a block's file, the block declaring it is refused at its line" do
      {_k, cell} = nest()

      assert {:error, [%Logex.Diagnostic{line: 4, message: message}]} =
               Logex.compile(
                 "function_block grid\nvar_input x bool\nvar_output y bool\n" <>
                   "var r cell[2]\ncal r[0] x y",
                 name: "grid",
                 types: [cell]
               )

      assert message ==
               "`r` would hold 130566 elements at every depth, 2 instances of `cell`, `[2]`, " <>
                 "each counting itself and the 65282 its type holds: " <> @deep
    end

    test "from Elixir, a host's mistake, in the same words" do
      {_k, cell} = nest()

      assert_raise ArgumentError,
                   "`row` would hold 130566 elements at every depth, 2 instances of `cell`, " <>
                     "`[2]`, each counting itself and the 65282 its type holds: " <> @deep,
                   fn -> Logex.Tag.new!("row", {:array, cell, [2]}) end

      assert %Logex.Tag{} = Logex.Tag.new!("row", {:array, cell, [1]})

      # RV-9's review: an array of a block that holds an array, counted at every depth,
      # still takes no initial values, from Elixir as in the source, whatever its count.
      for {dims, initial, instances} <- [
            {[1], [0], "1 instance"},
            {[2], [0, 0], "2 instances"},
            {[2], %{[0] => %{}}, "2 instances"}
          ] do
        assert_raise ArgumentError,
                     "`row` is an array of #{instances} of `cell`, which takes no initial " <>
                       "values: each element's members start where its type says",
                     fn -> Logex.Tag.new!("row", {:array, cell, dims}, :var, initial) end
      end

      assert messages(held("var row cell[1] 0") <> "cal row[0] x y", [cell]) == [
               {3,
                "`row` is an array of 1 instance of `cell`, which takes no initial values: " <>
                  "each element's members start where its type says"}
             ]
    end

    @tag :tmp_dir
    test "through compile_file/1's loader, and a configuration's program that holds one", %{
      tmp_dir: dir
    } do
      File.write!(
        Path.join(dir, "k.ld"),
        "function_block k\nvar_input x bool\nvar_output y bool\nvar t ton[253]\n" <>
          "xic x ton t[0] 10\nxic t[0].dn ote y\n"
      )

      File.write!(
        Path.join(dir, "cell.ld"),
        "function_block cell\nvar_input x bool\nvar_output y bool\nvar c k[255]\ncal c[0] x y\n"
      )

      File.write!(Path.join(dir, "fine.ld"), held("var row cell[1]") <> "cal row[0] x y\n")
      File.write!(Path.join(dir, "deep.ld"), held("var row cell[256]") <> "cal row[0] x y\n")
      deep = Path.join(dir, "deep.ld")

      assert {:ok, %Logex.Program{}} = Logex.compile_file(Path.join(dir, "fine.ld"))

      assert {:error, [%Logex.Diagnostic{file: ^deep, line: 3, message: message}]} =
               Logex.compile_file(deep)

      assert message ==
               "`row` would hold 16712448 elements at every depth, 256 instances of `cell`, " <>
                 "`[256]`, each counting itself and the 65282 its type holds: " <> @deep

      File.write!(
        Path.join(dir, "plant.logex"),
        "var_global g bool\ntask t interval 10 priority 1\nprogram m1 deep with t\nm1.x g\n"
      )

      assert {:error, diagnostics} =
               Logex.Configuration.compile_file(Path.join(dir, "plant.logex"))

      assert %Logex.Diagnostic{file: ^deep, line: 3, message: ^message} =
               Enum.find(diagnostics, &(&1.file == deep))

      # RV-9's files, `cell.ld` holding 256 of a `k` of `ton[256]`, are refused in the
      # block's own file now, at its line, and the program that holds it with them.
      File.write!(
        Path.join(dir, "k.ld"),
        "function_block k\nvar_input x bool\nvar_output y bool\nvar t ton[256]\n" <>
          "xic x ton t[0] 10\nxic t[0].dn ote y\n"
      )

      File.write!(
        Path.join(dir, "cell.ld"),
        "function_block cell\nvar_input x bool\nvar_output y bool\nvar c k[256]\ncal c[0] x y\n"
      )

      cell = Path.join(dir, "cell.ld")

      assert {:error, [%Logex.Diagnostic{file: ^cell, line: 4, message: message}]} =
               Logex.compile_file(Path.join(dir, "fine.ld"))

      assert message ==
               "`c` would hold 66304 elements at every depth, 256 instances of `k`, `[256]`, " <>
                 "each counting itself and the 258 its type holds: " <> @deep
    end

    # A type's count is kept in its schema, `elements`, counted from its members as it is
    # built, each type it names read in its table, so it is counted once a type and a
    # declaration reads it in constant time: a chain of types each holding two instances of
    # the type below holds 5 x 2^d - 3, read at depth 14 in what it costs at depth 7,
    # where counting each holder's types anew would cost 2^d. Decision 403 counts each
    # instance too, so the chain passes the bound at depth 14 where RV-9's did at 17.
    # Counted in a process of its own with a heap the collector never visits, the least of
    # five runs.
    test "a type keeps its count in its schema, read at any depth in constant time" do
      chain = fn d ->
        bottom =
          block!("function_block t0\nvar_input x bool\nvar a bool[1]\nxic x ote a[0]", "t0")

        Enum.reduce(1..d, bottom, fn i, below ->
          block!(
            "function_block t#{i}\nvar_input x bool\nvar a t#{i - 1}\nvar b t#{i - 1}\n" <>
              "cal a x\ncal b x",
            "t#{i}",
            [below]
          )
        end)
      end

      cost = fn type ->
        parent = self()

        runs =
          for _run <- 1..5 do
            {_pid, ref} =
              :erlang.spawn_opt(
                fn ->
                  {:reductions, before} = Process.info(self(), :reductions)
                  count = Logex.Array.deep_size(type)
                  {:reductions, later} = Process.info(self(), :reductions)
                  send(parent, {:counted, count, later - before})
                end,
                [:monitor, min_heap_size: 1_000_000]
              )

            assert_receive {:counted, count, reductions}, 10_000
            assert_receive {:DOWN, ^ref, :process, _, :normal}, 10_000
            {count, reductions}
          end

        {Enum.min(Enum.map(runs, &elem(&1, 1))), elem(hd(runs), 0)}
      end

      seven_type = chain.(7)
      fourteen_type = chain.(14)
      assert {seven_type.elements, fourteen_type.elements} == {637, 81_917}
      assert Logex.FbType.ton().elements == 0
      {seven, 638} = cost.(seven_type)
      {fourteen, 81_918} = cost.(fourteen_type)
      assert fourteen <= seven, "#{seven} at depth 7, #{fourteen} at depth 14"

      thirteen = chain.(13)
      assert %Logex.Program{} = program(held("var one t13") <> "cal one x", [thirteen])

      assert messages(held("var one t14") <> "cal one x", [fourteen_type]) == [
               {3,
                "`one` would hold 81918 elements at every depth, the instance itself and the " <>
                  "81917 its type `t14` holds: " <> @deep}
             ]
    end

    # `Logex.FbType.of/1` reads a body inside its own table: one with none, a held type's,
    # counts each instance of a block it names as one that holds nothing, the instance
    # alone, and so gives a type no check takes.
    test "a body read with no table counts each instance of a block it names as the instance alone" do
      {k, cell} = nest()
      assert cell.elements == 2 + 255 * (1 + k.elements)
      held = Logex.FbType.held(cell)
      assert Logex.FbType.of(held.body).elements == 2 + 255
      assert Logex.FbType.user?(Logex.FbType.of(held.body)) == false
    end

    # The count is part of the type a check compares (decision 54): a type handed in with
    # another, the outermost's or a type its table holds, is not the one its text compiles
    # to, and is refused as any type edited by hand is.
    test "a count a host edits is refused, so the bound is not escaped by a type handed in" do
      {_k, cell} = nest()
      source = held("var row cell[256]") <> "cal row[0] x y"

      for forged <- [
            %{cell | elements: 0},
            put_in(cell.body.blocks["k"].elements, 0)
          ] do
        assert_raise ArgumentError,
                     ~r/^types must be function block types from Logex.compile\/2, got: /,
                     fn -> Logex.compile(source, name: "p", types: [forged]) end
      end
    end

    # Nothing is built: the refused compile of 16,712,448 elements costs no more than the
    # compile of 65,283 it is refused beside, the least of five runs of each.
    test "the refusal builds nothing: it costs what the compile of an array of one does" do
      {_k, cell} = nest()

      cost = fn source ->
        parent = self()

        Enum.min(
          for _run <- 1..5 do
            {_pid, ref} =
              :erlang.spawn_opt(
                fn ->
                  {:reductions, before} = Process.info(self(), :reductions)
                  result = Logex.compile(source, name: "p", types: [cell])
                  {:reductions, later} = Process.info(self(), :reductions)
                  send(parent, {:compiled, elem(result, 0), later - before})
                end,
                [:monitor, min_heap_size: 4_000_000]
              )

            assert_receive {:compiled, _outcome, reductions}, 10_000
            assert_receive {:DOWN, ^ref, :process, _, :normal}, 10_000
            reductions
          end
        )
      end

      refused = cost.(held("var row cell[256]") <> "cal row[0] x y")
      taken = cost.(held("var row cell[1]") <> "cal row[0] x y")
      assert refused <= taken, "#{refused} refused, #{taken} taken"
    end
  end

  describe "the instruction that runs an element (decision 154)" do
    @runs "var_input go bool\nvar_input i dint\nvar_output q bool\n"

    test "every instruction that runs an instance runs an element by literal subscripts, and one a tag subscripts is refused, told why" do
      for {word, symbol, preset} <- [
            {"ton", "ton", "500"},
            {"tof", "tof", "500"},
            {"tp", "tp", "500"},
            {"rto", "rto", "500"},
            {"ton_ltime", "ton", "500"},
            {"ctu", "ctu", "5"},
            {"ctd_int", "ctd", "5"},
            {"ctud_ulint", "ctu", "5"}
          ] do
        source = @runs <> "var x #{word}[3]\n"
        assert {:ok, _} = Logex.compile(source <> "xic go #{symbol} x[2] #{preset}", name: "p")

        assert messages(source <> "xic go #{symbol} x[i] #{preset}") == [
                 {5,
                  "`#{symbol}` runs `x[i]`, whose subscript `i` holds: an instruction that runs " <>
                    "an instance takes an element of an array of instances by literal " <>
                    "subscripts, as in `#{symbol} x[0]`, so that each element is one instance, " <>
                    "run by one instruction whatever the program does"}
               ]
      end

      assert messages(@runs <> "var lanes seal[2,2]\ncal lanes[1,i] go q", [seal()]) == [
               {5,
                "`cal` runs `lanes[1,i]`, whose subscript `i` holds: an instruction that runs " <>
                  "an instance takes an element of an array of instances by literal " <>
                  "subscripts, as in `cal lanes[1,0]`, so that each element is one instance, " <>
                  "run by one instruction whatever the program does"}
             ]
    end

    test "an array of instances is run an element at a time, each subscript within its dimension and one a dimension" do
      source = @runs <> "var t ton[2,3]\nvar lanes seal[2]\n"

      assert messages(source <> "xic go ton t 500", [seal()]) == [
               {6,
                "`ton` runs one tag, but `t` is an array of 2 by 3 tons (declared on line 4): " <>
                  "an instruction takes one of its elements, as in `t[0,0]`"}
             ]

      assert messages(source <> "cal lanes go q", [seal()]) == [
               {6,
                "`cal` runs one instance of a function block, but `lanes` is an array of 2 " <>
                  "instances of `seal` (declared on line 5): `cal` runs one of its elements, " <>
                  "as in `cal lanes[0]`"}
             ]

      assert messages(source <> "xic go ton t[1,3] 500", [seal()]) == [
               {6,
                "`t[1,3]`'s subscript `3` is outside the second dimension of `t`, 0 to 2: `t` " <>
                  "is an array of 2 by 3 tons (declared on line 4)"}
             ]

      assert messages(source <> "xic go ton t[1] 500", [seal()]) == [
               {6,
                "`t[1]` names an element of `t`, an array of 2 by 3 tons (declared on line 4), " <>
                  "by 1 subscript, where it takes 2, one a dimension, as in `t[0,0]`"}
             ]

      assert messages(source <> "cal lanes[2] go q", [seal()]) == [
               {6,
                "`lanes[2]`'s subscript `2` is outside the elements of `lanes`, 0 to 1: " <>
                  "`lanes` is an array of 2 instances of `seal` (declared on line 5)"}
             ]

      # An element runs only by its own type's instruction.
      assert messages(source <> "cal t[1,1] go q", [seal()]) == [
               {6,
                "`cal` runs an instance of a user function block, but `t[1,1]` is a ton " <>
                  "(declared on line 4), which `ton t[1,1]` and its preset run"}
             ]

      assert messages(source <> "xic go ton lanes[1] 5", [seal()]) == [
               {6,
                "`ton` runs a ton or ton_ltime, but `lanes[1]` is an instance of `seal` " <>
                  "(declared on line 5)"}
             ]
    end

    test "M1-6's one-run rule holds per element: `ton lane_t[2] 500` twice is refused, however its subscript is spelled" do
      source = @runs <> "var lane_t ton[4]\nvar lanes seal[2]\n"

      assert messages(source <> "xic go ton lane_t[2] 500\nxic go ton lane_t[2] 500", [seal()]) ==
               [
                 {7, "`lane_t[2]` is already run by the `ton` on line 6: one `ton` runs a timer"}
               ]

      assert messages(source <> "xic go ton lane_t[2] 500\nxio go ton lane_t[16#2] 700", [seal()]) ==
               [{7, "`lane_t[2]` is already run by the `ton` on line 6: one `ton` runs a timer"}]

      assert messages(source <> "cal lanes[1] go q\ncal lanes[01] go q", [seal()]) == [
               {7, "`lanes[1]` is already run by the `cal` on line 6: one `cal` runs an instance"}
             ]

      # Each element is its own instance: four timers, each by one `ton`.
      p =
        program(
          source <>
            Enum.map_join(0..3, "\n", &"xic go ton lane_t[#{&1}] #{100 * (&1 + 1)}") <>
            "\ncal lanes[0] go q\ncal lanes[1] go q",
          [seal()]
        )

      assert Enum.map(0..3, &element(Runtime.instance(p), "lane_t", &1)["pre"]) ==
               [100, 200, 300, 400]
    end

    test "decision 85's two counter rungs hold per element: each element's ctu and ctd give it one preset" do
      source = @runs <> "var both ctud[2]\nvar up ctu[2]\n"

      p = program(source <> "xic go ctu both[1] 5\nxio go ctd both[1] 5\nxic go ctu both[0] 9")
      state = Runtime.instance(p)
      assert {element(state, "both", 1)["pv"], element(state, "both", 0)["pv"]} == {5, 9}

      assert messages(source <> "xic go ctu both[1] 5\nxio go ctd both[1] 6") == [
               {7,
                "`both[1]` already has the preset 5 from the `ctu` on line 6: the `ctu` and the " <>
                  "`ctd` of a ctud give it one preset, so this `ctd` takes 5 too"}
             ]

      assert messages(source <> "xic go ctu both[1] 5\nxio go ctu both[1] 5") == [
               {7,
                "`both[1]` is already run by the `ctu` on line 6: one `ctu` runs a counter's " <>
                  "count up"}
             ]

      assert messages(source <> "xic go ctd up[1] 5") == [
               {6,
                "`ctd` runs a ctd, ctud, ctd_int, ctud_int, ctd_lint, ctud_lint, ctd_udint, " <>
                  "ctud_udint, ctd_ulint or ctud_ulint, but `up[1]` is a ctu (declared on line " <>
                  "5): a ctu only counts up; declare its array `var up ctud[2]` to count both " <>
                  "ways"}
             ]
    end

    test "nothing follows an element's instruction on its path, and an element's member keeps no storage bit" do
      source = @runs <> "var lane_t ton[2]\nvar lane_c ctu[2]\n"

      assert messages(source <> "xic go ton lane_t[1] 500 ote q") == [
               {6,
                "`ote q` follows `ton lane_t[1]` on its path: what passes on after a `ton` is " <>
                  "not settled, so a `ton` ends its path; read the timer with `xic lane_t[1].dn` on a " <>
                  "rung below"}
             ]

      assert messages(source <> "xic go ons lane_c[1].r ote q") == [
               {6,
                "`ons` keeps its storage bit in a bool of its own, not in `lane_c[1].r`, a " <>
                  "member of `lane_c[1]`, which its instance reads"}
             ]
    end
  end

  # RV-2 (the review after Milestone 6, M1): a bit of a member of an element keeps no
  # storage bit, refused in its scalar twin's words, `ons c.pv.3`'s, where it compiled and
  # its one-shot rewrote the counter's preset, 5 and 13 in turn, and escaped an edit's block
  # list; and (M2) a pulse bit in a member an element a tag subscripts holds, or a bit of
  # one, moves as the tag does, refused as `osr s e[i]` is, where the pulse stayed in the
  # element it left and held that lane's counter reset for good.
  describe "a one-shot in a member of an element (RV-2, M1 and M2)" do
    @one_shot "var_input b bool\nvar_input i int\nvar_output o bool\nvar s bool\n" <>
                "var cl ctu[2]\nvar tl ton[2]\nvar c ctu\n"

    test "a storage bit in a bit of a member of an element is refused in its scalar twin's words" do
      for {storage, rung} <- [
            {"cl[1].pv.3", "xic b ons cl[1].pv.3 ote o"},
            {"cl[i].pv.3", "xic b ons cl[i].pv.3 ote o"},
            {"cl[1].pv.3", "xic b osr cl[1].pv.3 s"},
            {"cl[1].pv.3", "xic b osf cl[1].pv.3 s"},
            {"tl[1].pre.3", "xic b ons tl[1].pre.3 ote o"},
            {"tl[i].acc.3", "xic b ons tl[i].acc.3 ote o"}
          ] do
        [symbol] = Regex.run(~r/o(ns|sr|sf)/, rung, capture: :first)
        [instance | _] = String.split(storage, ".")

        assert messages(@one_shot <> rung) == [
                 {8,
                  "`#{symbol}` keeps its storage bit in a bool or a bit of a tag of its own, not " <>
                    "in `#{storage}`, a bit of a member of `#{instance}`, which its instance reads"}
               ],
               rung
      end

      # The scalar twin, as it was.
      assert messages(@one_shot <> "xic b ons c.pv.3 ote o") == [
               {8,
                "`ons` keeps its storage bit in a bool or a bit of a tag of its own, not in " <>
                  "`c.pv.3`, a bit of a member of `c`, which its instance reads"}
             ]
    end

    test "a pulse bit in a member of an element a tag subscripts, or in a bit of one, is refused" do
      for {pulse, example} <- [
            {"cl[i].r", "cl[0].r"},
            {"cl[i].pv.3", "cl[0].pv.3"},
            {"tl[i].pre.0", "tl[0].pre.0"}
          ] do
        assert messages(@one_shot <> "xic b osr s #{pulse}") == [
                 {8,
                  "`osr` sets its pulse bit in `#{pulse}`, whose subscript `i` holds: a pulse " <>
                    "coil's pulse bit is a bool, a bit with a literal number or an element with " <>
                    "literal subscripts, as in `#{example}`, so that it is one bit whatever the " <>
                    "program does"}
               ],
               pulse
      end

      # As a bool element's is.
      assert messages(@one_shot <> "var e bool[2]\nxic b osf s e[i]") == [
               {9,
                "`osf` sets its pulse bit in `e[i]`, whose subscript `i` holds: a pulse coil's " <>
                  "pulse bit is a bool, a bit with a literal number or an element with literal " <>
                  "subscripts, as in `e[0]`, so that it is one bit whatever the program does"}
             ]
    end

    test "a pulse bit in a member of an element by literal subscripts is still one bit" do
      p =
        program(
          @one_shot <>
            "xic b osr s cl[1].r\nxic b ctu cl[1] 5\nxic b ctu cl[0] 5\nxic cl[1].r ote o\n" <>
            "xic b ton tl[1] 5\nxic b ton tl[0] 5\nxic b ctu c 5"
        )

      {outputs, state} = run(p, [{0, %{"b" => 0, "i" => 0}}, {1, %{"b" => 1}}])
      assert outputs["o"] == 1
      assert element(state, "cl", 1)["r"] == 1
      {outputs, _state} = run(p, [{2, %{"b" => 1}}], state)
      assert outputs["o"] == 0
    end
  end

  describe "a member of an element (decision 154)" do
    @members "var_input go bool\nvar_input slot dint\nvar_output q bool\nvar_output n dint\n" <>
               "var lane_t ton[3]\nvar lane_c ctu_int[3]\nvar lanes seal[2]\n"

    test "is read and written by literal subscripts or through a tag subscript, as the member of an instance is" do
      p =
        program(
          @members <>
            "xic go ton lane_t[1] 20\nxic lane_t[slot].dn ote q\nmove lane_t[slot].acc n\n" <>
            "xic go move 7 lane_c[slot].pv\nxic go add lane_c[2].pv 1 lane_c[2].pv",
          [seal()]
        )

      {outputs, state} = run(p, [{0, %{"go" => 1, "slot" => 1}}, {30, %{}}])
      assert outputs == %{"q" => 1, "n" => 20}
      assert element(state, "lane_t", 1) == ton(20, 20, 1, 0, 1, 30)
      # Through the tag subscript, `slot` 1, and by a literal one, `lane_c[2]`.
      assert Enum.map(0..2, &element(state, "lane_c", &1)["pv"]) == [0, 7, 2]

      {outputs, _state} = run(p, [{40, %{"slot" => 0}}], state)
      assert outputs == %{"q" => 0, "n" => 0}
    end

    test "a member of an element of two dimensions is written through its tag subscripts, the rest kept" do
      p =
        program(
          "var_input go bool\nvar_input k dint\nvar grid ctu[2,2]\n" <>
            "xic go move 7 grid[k,1].pv\nxic go move 1 grid[1,k].r"
        )

      {_, state} = run(p, [{0, %{"go" => 1, "k" => 1}}])
      pvs = for row <- Tuple.to_list(state.env["grid"]), c <- Tuple.to_list(row), do: c["pv"]
      cvs = for row <- Tuple.to_list(state.env["grid"]), c <- Tuple.to_list(row), do: c["r"]
      assert pvs == [0, 0, 0, 7]
      assert cvs == [0, 0, 0, 1]
      {_, state} = run(p, [{10, %{"k" => 0}}], state)
      pvs = for row <- Tuple.to_list(state.env["grid"]), c <- Tuple.to_list(row), do: c["pv"]
      assert pvs == [0, 7, 0, 7]
    end

    test "a member is written where logic may write it, and its bits are read and written as a member's are" do
      assert messages(@members <> "move 1 lane_t[slot].dn", [seal()]) == [
               {8,
                "`move` writes `lane_t[slot].dn`, but logic may write only `.pre` and `.acc` of a ton"}
             ]

      assert messages(@members <> "move 1 lanes[1].s", [seal()]) == [
               {8,
                "`move` writes `lanes[1].s`, but `lanes[1]` is an instance of `seal`, whose " <>
                  "members only its body writes"}
             ]

      assert messages(@members <> "xic lane_t[1].last ote q", [seal()]) == [
               {8,
                "`lane_t[1].last` is not a member of `lane_t[1]`, a ton: its members are `pre`, " <>
                  "`acc`, `dn`, `tt` and `en`"}
             ]

      assert messages(@members <> "move lane_t[1] n", [seal()]) == [
               {8,
                "`move` reads a value, but `lane_t[1]` is a ton (declared on line 5): name one " <>
                  "of its members, as in `lane_t[1].acc`"}
             ]

      p =
        program(
          @members <>
            "xic go ote lane_c[1].pv.3\nxic go ote lane_c[slot].pv.[slot]\n" <>
            "xic lane_c[2].pv.2 ote q\nmove lane_c[1].pv n",
          [seal()]
        )

      {outputs, state} = run(p, [{0, %{"go" => 1, "slot" => 2}}])
      assert Enum.map(0..2, &element(state, "lane_c", &1)["pv"]) == [0, 8, 4]
      assert outputs == %{"q" => 1, "n" => 8}
    end

    test "a member of a user block's element is read as its instance's public member" do
      p = program(@members <> "cal lanes[1] go q\nxic lanes[01].q ote q", [seal()])
      {:rung, [{:xic, 9, [member]} | _]} = List.last(p.rungs)
      # The member is held in its element, which keeps its name as written.
      assert member == {:member, 9, {:element, 9, "lanes", [1], "lanes[01]"}, ["q"]}
      {outputs, state} = run(p, [{0, %{"go" => 1}}, {30, %{}}])
      assert outputs["q"] == 1
      assert %{"q" => 1, "t" => %{"dn" => 1}} = element(state, "lanes", 1)
    end
  end

  describe "a scan (decision 154)" do
    test "each element times as a scalar ton would, on its own rung, the others left as they were" do
      source =
        "var_input a bool\nvar_input b bool\nvar_output q0 bool\nvar_output q1 bool\n" <>
          "var lane_t ton[3]\nvar t0 ton\nvar t1 ton\n" <>
          "xic a ton lane_t[0] 50\nxic b ton lane_t[1] 20\nxic a ton t0 50\nxic b ton t1 20\n" <>
          "xic lane_t[0].dn ote q0\nxic lane_t[1].dn ote q1"

      p = program(source)

      draws = [
        {0, %{"a" => 1, "b" => 1}},
        {10, %{}},
        {25, %{"b" => 0}},
        {60, %{"b" => 1}},
        {90, %{}}
      ]

      Enum.reduce(draws, Runtime.instance(p), fn {now, inputs}, state ->
        {_outputs, state} = Runtime.call(p, state, inputs, %Scan{now: now, first: state.first})
        # Restated: each element is the very state its scalar twin, on the same rung, keeps.
        assert element(state, "lane_t", 0) == state.env["t0"]
        assert element(state, "lane_t", 1) == state.env["t1"]
        assert element(state, "lane_t", 2) == ton(0, 0, 0, 0, 0, 0)
        state
      end)
    end

    test "an element of an array of pulse timers starts no pulse on a first scan, nor without a rising edge, as a scalar tp" do
      source =
        "var_input a bool\nvar horn tp[2]\nvar one tp\nxic a tp horn[1] 50\nxic a tp one 50"

      p = program(source)

      draws = [
        {0, %{"a" => 1}},
        {10, %{}},
        {20, %{"a" => 0}},
        {30, %{"a" => 1}},
        {40, %{}},
        {90, %{}}
      ]

      states =
        Enum.map_reduce(draws, Runtime.instance(p), fn {now, inputs}, state ->
          {_outputs, state} = Runtime.call(p, state, inputs, %Scan{now: now, first: state.first})
          # Restated: the element is the very state its scalar twin, on the same rung, keeps.
          assert element(state, "horn", 1) == state.env["one"]
          {element(state, "horn", 1)["tt"], state}
        end)
        |> elem(0)

      # A first scan's high rung pulses nothing; the edge at 30 pulses for 50 ms.
      assert states == [0, 0, 0, 1, 1, 0]
    end

    test "each element counts its own rising edges, never on a first scan, and stops at its type's limits" do
      source =
        "var_input a bool\nvar_input b bool\nvar_input r bool\nvar lane_c ctu_int[2]\n" <>
          "var down ctd_udint[2]\nxic a ctu lane_c[0] 2\nxic b ctu lane_c[1] 2\n" <>
          "xic r ote lane_c[1].r\nxic a ctd down[1] 0"

      p = program(source)

      {_, state} =
        run(p, [{0, %{"a" => 1, "b" => 0, "r" => 0}}, {10, %{"a" => 0}}, {20, %{"a" => 1}}])

      # The first scan's rising rung counts nothing; the second edge of `a` counts once.
      assert %{"cv" => 1, "q" => 0} = element(state, "lane_c", 0)
      assert %{"cv" => 0} = element(state, "lane_c", 1)
      assert %{"cv" => 0, "un" => 1, "q" => 1} = element(state, "down", 1)
      assert element(state, "down", 0)["un"] == 0

      {_, state} =
        run(
          p,
          [{30, %{"b" => 1}}, {40, %{"b" => 0}}, {50, %{"b" => 1}}],
          state
        )

      assert %{"cv" => 2, "q" => 1} = element(state, "lane_c", 1)
      # Its reset, written after its rung, resets it at its next run.
      {_, state} = run(p, [{60, %{"r" => 1}}, {65, %{}}], state)
      assert %{"cv" => 0, "q" => 0, "r" => 1} = element(state, "lane_c", 1)
      assert element(state, "lane_c", 0)["cv"] == 1

      # A typed counter's element stops at its type's top, 32767, `ov` latched.
      full =
        Map.put(
          state.env,
          "lane_c",
          put_elem(state.env["lane_c"], 0, %{element(state, "lane_c", 0) | "cv" => 32_767})
        )

      {_, state} = run(p, [{70, %{"a" => 0}}, {80, %{"a" => 1}}], %{state | env: full})
      assert %{"cv" => 32_767, "ov" => 1, "q" => 1} = element(state, "lane_c", 0)
    end

    test "a `cal` of an element runs its instance alone, its body over the element's own state" do
      source =
        "var_input a bool\nvar_input b bool\nvar_output q0 bool\nvar_output q1 bool\n" <>
          "var lanes seal[3]\ncal lanes[0] a q0\ncal lanes[2] b q1"

      p = program(source, [seal()])
      {outputs, state} = run(p, [{0, %{"a" => 1, "b" => 0}}, {40, %{}}])
      assert outputs == %{"q0" => 1, "q1" => 0}

      assert %{"s" => 1, "q" => 1, "e" => 1, "t" => %{"acc" => 30, "dn" => 1}} =
               element(state, "lanes", 0)

      # `lanes[1]` no `cal` runs, and `lanes[2]`'s body ran on a false input.
      assert element(state, "lanes", 1) == Logex.FbType.initial(seal())
      assert %{"s" => 0, "e" => 0, "t" => %{"en" => 0, "last" => 40}} = element(state, "lanes", 2)

      # A false `cal` runs nothing: its element and every output it fills keep their values.
      p = program(source <> "\nxic b cal lanes[1] a q1", [seal()])
      {_outputs, state} = run(p, [{0, %{"a" => 1, "b" => 0}}, {40, %{}}])
      assert element(state, "lanes", 1) == Logex.FbType.initial(seal())
    end

    test "a fault in an element's body is placed at the element, by its path, in its body's file" do
      blk = "function_block bad\nvar_input s dint\nvar_output q dint\ndiv 10 s q\n"
      {:ok, bad} = Logex.compile(blk, name: "bad")

      p =
        program("var_input z dint\nvar_output q dint\nvar lanes bad[2]\ncal lanes[1] z q", [bad])

      {_outputs, state} = run(p, [{0, %{"z" => 0}}])

      assert state.faults == [
               %Fault{
                 severity: :minor,
                 kind: :divide_by_zero,
                 instruction: :div,
                 path: "lanes[1]",
                 file: nil,
                 line: 4,
                 read: nil
               }
             ]
    end

    test "a block holding arrays of instances runs each element of its own, at depth" do
      blk =
        "function_block bank\nvar_input s bool\nvar_input k dint\nvar_output q bool\n" <>
          "var t ton[2]\nvar c ctu[2]\nxic s ton t[1] 10\nxic s ctu c[0] 3\nxic t[k].dn ote q\n"

      {:ok, bank} = Logex.compile(blk, name: "bank")

      p =
        program(
          "var_input s bool\nvar_input k dint\nvar_output q bool\nvar banks bank[2]\ncal banks[1] s k q",
          [bank]
        )

      {outputs, state} = run(p, [{0, %{"s" => 1, "k" => 1}}, {10, %{}}])
      assert outputs == %{"q" => 1}
      inner = element(state, "banks", 1)
      assert elem(inner["t"], 1) == ton(10, 10, 1, 0, 1, 10)
      assert elem(inner["c"], 0)["pv"] == 3
      assert element(state, "banks", 0) == Logex.FbType.initial(bank)

      # The index fault inside the body is placed at the element that ran it.
      {outputs, state} = run(p, [{20, %{"k" => 2}}], state)
      assert outputs == %{"q" => 0}
      assert state.faults == [fault(:xic, 9, [2], "banks[1]")]
    end
  end

  describe "the index fault (decision 153) of a member through a tag subscript" do
    @fault "var_input go bool\nvar_input slot dint\nvar_output q bool\nvar_output n dint\n" <>
             "var lane_t ton[3]\nvar lane_c ctu[3]\n"

    test "an instruction whose element is outside its dimension does nothing, passes no power and records the major fault with the subscript read" do
      p =
        program(
          @fault <>
            "xic go ton lane_t[1] 20\nxic lane_t[slot].dn ote q\nxic go move lane_t[slot].acc n\n" <>
            "xic go move 7 lane_c[slot].pv\nxic go move 3 n"
        )

      {outputs, state} = run(p, [{0, %{"go" => 1, "slot" => 3}}])
      # The contact passes no power, so `ote q` writes 0; the moves write nothing; the rung
      # after each runs on.
      assert outputs == %{"q" => 0, "n" => 3}
      assert Enum.map(0..2, &element(state, "lane_c", &1)["pv"]) == [0, 0, 0]
      assert state.faults == [fault(:xic, 8, [3]), fault(:move, 9, [3]), fault(:move, 10, [3])]

      {_outputs, state} = run(p, [{0, %{"go" => 1, "slot" => -1}}])
      assert state.faults == [fault(:xic, 8, [-1]), fault(:move, 9, [-1]), fault(:move, 10, [-1])]
    end

    test "a de-energised instruction that reads and writes nothing, a rung a jump skips and a block whose `cal` is false check nothing" do
      p =
        program(
          @fault <>
            "xic go move 7 lane_c[slot].pv\nxio go jmp past\nxic lane_t[slot].dn ote q\n" <>
            "lbl past xio go ote n.0"
        )

      {_outputs, state} = run(p, [{0, %{"go" => 0, "slot" => 9}}])
      assert state.faults == []

      blk =
        "function_block reader\nvar_input k dint\nvar_output q bool\nvar t ton[2]\nxic t[k].dn ote q\n"

      {:ok, reader} = Logex.compile(blk, name: "reader")

      p =
        program(
          "var_input go bool\nvar_input k dint\nvar_output q bool\nvar r reader[1]\nxic go cal r[0] k q",
          [reader]
        )

      {_outputs, state} = run(p, [{0, %{"go" => 0, "k" => 5}}])
      assert state.faults == []
      {_outputs, state} = run(p, [{0, %{"go" => 1, "k" => 5}}])
      assert state.faults == [fault(:xic, 5, [5], "r[0]")]
    end

    test "a member through a tag subscript as any of an instruction's first three operands is checked, nothing escaping" do
      p =
        program(
          @fault <>
            "var_input x dint\nxic go add lane_c[slot].pv 1 n\nxic go add x lane_c[slot].pv n\n" <>
            "xic go add x 1 lane_c[slot].pv\nxic go and x 3 lane_c[slot].pv\n" <>
            "xic go shl x 1 lane_c[slot].pv\nxic go move 3 n"
        )

      {outputs, state} = run(p, [{0, %{"go" => 1, "slot" => 5, "x" => 1}}])
      assert outputs == %{"q" => 0, "n" => 3}
      assert Enum.map(0..2, &element(state, "lane_c", &1)["pv"]) == [0, 0, 0]

      assert state.faults == [
               fault(:add, 8, [5]),
               fault(:add, 9, [5]),
               fault(:add, 10, [5]),
               fault(:and, 11, [5]),
               fault(:shl, 12, [5])
             ]

      {_outputs, state} = run(p, [{0, %{"go" => 1, "slot" => 2, "x" => 1}}])
      assert state.faults == []
      assert element(state, "lane_c", 2)["pv"] == 2
    end

    test "an element of two dimensions is checked subscript by subscript, every subscript read" do
      p =
        program(
          "var_input i dint\nvar_input j dint\nvar_output q bool\nvar grid tp[2,3]\n" <>
            "xic grid[i,j].tt ote q"
        )

      {_outputs, state} = run(p, [{0, %{"i" => 1, "j" => 3}}])
      assert state.faults == [fault(:xic, 5, [1, 3])]
      {_outputs, state} = run(p, [{0, %{"i" => 1, "j" => 2}}])
      assert state.faults == []
    end
  end

  # RV-6 (decision 352): a routine that writes an element of an array of more than 256
  # elements opens the array, each write a map's, and builds it again once as it ends, where
  # a put into its tuple copied the whole array each write. Each rule is restated here by
  # the same rungs over as many scalar instances, `t_0` to `t_299`, scanned alike, every
  # element ending as its scalar twin does, at every scan; nothing here reads how.
  describe "a large array (decision 352)" do
    @large 300

    defp twins(kind, rungs, extra \\ "", scans \\ nil) do
      head = "var_input a bool\nvar_input b bool\nvar_input k dint\nvar_output e dint\n" <> extra
      element = fn array -> &"#{array}[#{&1}]" end
      scalar = fn array -> &"#{array}_#{&1}" end

      arrayed =
        program(
          head <>
            "var t #{kind}[#{@large}]\nvar q bool[#{@large}]\n" <>
            Enum.map_join(
              0..(@large - 1),
              "\n",
              &rungs.(element.("t").(&1), element.("q").(&1), &1)
            ),
          [seal()]
        )

      scalars =
        program(
          head <>
            Enum.map_join(0..(@large - 1), "", &"var t_#{&1} #{kind}\nvar q_#{&1} bool\n") <>
            Enum.map_join(
              0..(@large - 1),
              "\n",
              &rungs.(scalar.("t").(&1), scalar.("q").(&1), &1)
            ),
          [seal()]
        )

      scans =
        scans ||
          for {now, a, b} <- [
                {0, 1, 0},
                {10, 1, 1},
                {25, 0, 1},
                {40, 1, 0},
                {90, 1, 1},
                {95, 0, 0}
              ],
              do: {now, %{"a" => a, "b" => b, "k" => 7}}

      Enum.reduce(scans, {Runtime.instance(arrayed), Runtime.instance(scalars)}, fn {now, inputs},
                                                                                    {sa, ss} ->
        {oa, sa} = Runtime.call(arrayed, sa, inputs, %Scan{now: now, first: sa.first})
        {os, ss} = Runtime.call(scalars, ss, inputs, %Scan{now: now, first: ss.first})
        assert oa == os, "#{kind} at #{now}: outputs #{inspect(oa)} against #{inspect(os)}"
        refute is_map_key(sa.env, :open)
        assert tuple_size(sa.env["t"]) == @large and tuple_size(sa.env["q"]) == @large

        for i <- 0..(@large - 1) do
          assert {element(sa, "t", i), element(sa, "q", i)} ==
                   {ss.env["t_#{i}"], ss.env["q_#{i}"]},
                 "#{kind} at #{now}: element #{i}"
        end

        {sa, ss}
      end)
    end

    # Each element's rungs, of its instance and its coil, whatever its index.
    defp each(rungs), do: fn instance, coil, _i -> rungs.(instance, coil) end

    test "each element of an array of timers, counters or blocks runs as a scalar instance does" do
      twins("ton", each(&"xic a ton #{&1} 30\nxic #{&1}.dn ote #{&2}"))
      twins("tof", each(&"xic a tof #{&1} 30\nxic #{&1}.dn ote #{&2}"))
      twins("tp", each(&"xic a tp #{&1} 30\nxic #{&1}.dn ote #{&2}"))
      twins("rto", each(&"xic a rto #{&1} 30\nxic #{&1}.dn ote #{&2}"))
      twins("ctu", each(&"xic a ctu #{&1} 2\nxic #{&1}.q ote #{&2}"))
      twins("ctd", each(&"xic a ctd #{&1} 2\nxic #{&1}.q ote #{&2}"))
      twins("ctud", each(&"xic a ctu #{&1} 2\nxic b ctd #{&1} 2\nxic #{&1}.qu ote #{&2}"))
      twins("seal", each(&"cal #{&1} a #{&2}"))
    end

    test "an element read after the routine wrote it, by literal subscripts or a tag's, reads what it wrote" do
      # The array element `t[k]`, k 7, is the scalar `t_7`; each rung reads the element the
      # rungs before it wrote, through the routine's record, within the one scan.
      twins("ton", fn timer, coil, i ->
        tagged = String.replace(timer, ~r/\[\d+\]$/, "[k]") |> String.replace(~r/_\d+$/, "_7")

        "xic a ton #{timer} 30\nxic #{timer}.tt ote #{coil}\n" <>
          "xic b move #{i} #{tagged}.pre\nmove #{tagged}.pre e\nxic #{coil} move #{timer}.acc e"
      end)
    end

    test "a bit of an element and an element of more dimensions are written as a scalar's" do
      twins("ton", fn timer, coil, _i -> "xic a ton #{timer} 30\nxic #{timer}.dn ote #{coil}" end)

      grid =
        "var_input a bool\nvar g ton[20,15]\nvar w word[20,15]\n" <>
          Enum.map_join(for(i <- 0..19, j <- 0..14, do: {i, j}), "\n", fn {i, j} ->
            "xic a ton g[#{i},#{j}] #{i + j}\nxic g[#{i},#{j}].tt ote w[#{i},#{j}].3"
          end)

      flat =
        "var_input a bool\n" <>
          Enum.map_join(for(i <- 0..19, j <- 0..14, do: {i, j}), "", fn {i, j} ->
            "var g_#{i}_#{j} ton\nvar w_#{i}_#{j} word\n"
          end) <>
          Enum.map_join(for(i <- 0..19, j <- 0..14, do: {i, j}), "\n", fn {i, j} ->
            "xic a ton g_#{i}_#{j} #{i + j}\nxic g_#{i}_#{j}.tt ote w_#{i}_#{j}.3"
          end)

      scans = [{0, %{"a" => 1}}, {5, %{"a" => 1}}, {12, %{"a" => 1}}, {40, %{"a" => 0}}]
      {_, sg} = run(program(grid), scans)
      {_, sf} = run(program(flat), scans)

      for i <- 0..19, j <- 0..14 do
        assert {elem(elem(sg.env["g"], i), j), elem(elem(sg.env["w"], i), j)} ==
                 {sf.env["g_#{i}_#{j}"], sf.env["w_#{i}_#{j}"]}
      end

      refute is_map_key(sg.env, :open)
    end

    test "an element a tag subscripts outside its dimension faults, the elements written before it kept" do
      p =
        program(
          "var_input a bool\nvar_input k dint\nvar t ton[#{@large}]\n" <>
            "xic a ton t[0] 30\nxic a move 5 t[k].pre\nxic a ton t[1] 30"
        )

      {_, state} = run(p, [{0, %{"a" => 1, "k" => @large}}])
      assert [%Fault{kind: :index_out_of_range, read: {@large}}] = state.faults
      assert element(state, "t", 0)["en"] == 1 and element(state, "t", 1)["en"] == 1
      refute is_map_key(state.env, :open)
    end

    # A program edited by hand to jump to a label no rung heads skips the rest of its
    # routine, which then ends there, its array built again all the same.
    test "a routine a jump ends builds its array again" do
      p =
        program(
          "var_input a bool\nvar t ton[#{@large}]\n" <>
            "xic a ton t[3] 30\nxic a jmp done\nxic a ton t[4] 30\nlbl done\nxic a ton t[5] 30"
        )

      hand = %{p | rungs: Enum.reject(p.rungs, &match?({:rung, [{:lbl, _, _} | _]}, &1))}
      {_, state} = run(hand, [{0, %{"a" => 1}}])
      assert {element(state, "t", 3)["en"], element(state, "t", 4)["en"]} == {1, 0}
      assert element(state, "t", 5)["en"] == 0
      refute is_map_key(state.env, :open)
    end

    test "a block instance's map holding the record's key has it dropped" do
      p = program("var_input a bool\nvar_output q bool\nvar s seal\ncal s a q", [seal()])
      fresh = Runtime.instance(p)
      held = %{fresh | env: Map.update!(fresh.env, "s", &Map.put(&1, :open, %{"t" => %{}}))}
      {_, state} = run(p, [{0, %{"a" => 1}}], held)
      assert Enum.all?(Map.keys(state.env["s"]), &is_binary/1)
    end
  end

  describe "the long and typed variants (decisions 158 and 154)" do
    test "an element of an array of long timers times in nanoseconds, a millisecond adding 1,000,000" do
      p =
        program(
          "var_input go bool\nvar_output q bool\nvar cure ton_ltime[2]\nvar press tof_ltime[2]\n" <>
            "xic go ton cure[1] 3000000\nxic go tof press[0] 2000000\nxic cure[1].dn ote q"
        )

      assert p.units == %{"cure" => 1_000_000, "press" => 1_000_000}
      {outputs, state} = run(p, [{0, %{"go" => 1}}, {2, %{}}])
      assert outputs == %{"q" => 0}
      assert element(state, "cure", 1)["acc"] == 2_000_000
      {outputs, state} = run(p, [{3, %{}}, {4, %{"go" => 0}}, {5, %{}}], state)
      assert outputs == %{"q" => 0}
      assert %{"acc" => 1_000_000, "dn" => 1} = element(state, "press", 0)
      {_outputs, state} = run(p, [{6, %{}}], state)
      assert %{"acc" => 2_000_000, "dn" => 0} = element(state, "press", 0)
    end

    test "a typed counter's element takes a preset of its type and counts in its width" do
      assert messages("var_input go bool\nvar c ctu_int[2]\nxic go ctu c[0] 32768") == [
               {3, "`ctu` takes a preset of -32768 to 32767 for a counter of ints, found `32768`"}
             ]

      p = program("var_input go bool\nvar c ctd_int[2]\nxic go ctd c[1] -5")
      assert element(Runtime.instance(p), "c", 1)["pv"] == -5
    end
  end

  describe "an online edit (decisions 32, 87, 106 and 157)" do
    @lanes "var_input go bool\nvar_input k dint\nvar_output lamp bool\nvar lane_t ton[4]\n" <>
             "var lane_c ctu[2]\n"

    defp accept!(running, candidate, state) do
      {:ok, edit, _forecast} = Edit.accept(running, candidate, state)
      edit
    end

    test "an element's timer moves its preset, and resumes, by its path `lane_t[2]`" do
      b1 = program(@lanes <> "xic go ton lane_t[2] 5000\nxic lane_t[2].dn ote lamp")
      b2 = program(@lanes <> "xic lane_t[2].dn ote lamp")
      {_, state} = run(b1, [{0, %{"go" => 1}}, {990, %{}}])
      assert %{"acc" => 990, "en" => 1} = element(state, "lane_t", 2)
      edit = accept!(b1, b2, state)
      {edit, state, []} = Edit.test(edit, state)
      {_, state} = Enum.reduce(1..58, {nil, state}, fn _, {_, s} -> Runtime.scan(b2, s, 1000) end)
      {_edit, state, report} = Edit.untest(edit, state)
      assert report == [{:resumed, "lane_t[2]", 58_000}]
      assert element(state, "lane_t", 2)["last"] == state.now
      {%{"lamp" => 0}, state} = Runtime.scan(b1, state, 10)
      assert %{"acc" => 1000, "dn" => 0} = element(state, "lane_t", 2)

      b3 = program(@lanes <> "xic go ton lane_t[2] 8000\nxic lane_t[2].dn ote lamp")
      {_edit, state, report} = Edit.test(accept!(b1, b3, state), state)
      assert report == [{:preset, "lane_t[2]", {5000, 8000}}]
      assert element(state, "lane_t", 2)["pre"] == 8000
      assert Enum.map([0, 1, 3], &element(state, "lane_t", &1)["pre"]) == [0, 0, 0]
    end

    test "a counter's edge memory on an element is on the block list by its path, until a scan runs it" do
      b1 = program(@lanes <> "xic go ctu lane_c[1] 3")
      b2 = program(@lanes <> "xic go xic go ctu lane_c[1] 3")
      {_, state} = run(b1, [{0, %{"go" => 0}}, {10, %{}}])
      {edit, state, report} = Edit.test(accept!(b1, b2, state), state)
      assert report == [{:ons_blocked, "lane_c[1].cu", 0}]
      assert state.ons_blocked == ["lane_c[1].cu"]
      # The rising rung its next scan finds counts no edge, and the scan drops the block.
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"go" => 1}), 10)
      assert %{"cv" => 0, "cu" => 1} = element(state, "lane_c", 1)
      assert state.ons_blocked == []
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"go" => 0}), 10)
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"go" => 1}), 10)
      assert element(state, "lane_c", 1)["cv"] == 1
      assert {^b2, _state, []} = Edit.assemble(edit, state)
    end

    test "a memory blocked on a rung a jump skips stays listed until a scan runs its instruction" do
      b1 = program(@lanes <> "xic go ctu lane_c[0] 3")

      b2 =
        program(
          @lanes <> "xic k.0 jmp past\nxio lamp xic go ctu lane_c[0] 3\nlbl past xic go ote lamp"
        )

      {_, state} = run(b1, [{0, %{"go" => 0, "k" => 1}}])
      {_edit, state, _} = Edit.test(accept!(b1, b2, state), state)
      assert state.ons_blocked == ["lane_c[0].cu"]
      {_, state} = Runtime.scan(b2, state, 10)
      assert state.ons_blocked == ["lane_c[0].cu"]
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"k" => 0}), 10)
      assert state.ons_blocked == []
    end

    test "a ctud element's two sides are each kept by its own rung, one skipped and one run" do
      b1 = program(@lanes <> "var both ctud[2]\nxic go ctu both[1] 3\nxic go ctd both[1] 3")

      b2 =
        program(
          @lanes <>
            "var both ctud[2]\nxic k.0 jmp past\nxio lamp xic go ctu both[1] 3\n" <>
            "lbl past xic go ctd both[1] 3"
        )

      {_, state} = run(b1, [{0, %{"go" => 0, "k" => 1}}])
      {_edit, state, _} = Edit.test(accept!(b1, b2, state), state)
      assert state.ons_blocked == ["both[1].cd", "both[1].cu"]
      # The skipped `ctu` keeps its side blocked; the `ctd` that ran used its own up.
      {_, state} = Runtime.scan(b2, state, 10)
      assert state.ons_blocked == ["both[1].cu"]
    end

    # Decision 690: one left over counters lacks members and is refused at the next call.
    test "an array of timers with a member more does not fit, and starts again at the first test (decision 26), where retentive timers left under it are refused (decision 699)" do
      counting = program("var_input go bool\nvar t ctu[2]\nxic go ctu t[0] 3")
      v0 = program("var_input go bool\nvar t rto[2]\nxic go rto t[0] 3")
      v1 = program("var_input go bool\nvar t ton[2]\nxic go move 40 t[0].pre")

      v2 =
        program("var_input go bool\nvar t ton[2]\nxic go move 40 t[0].pre\nxic go ton t[0] 300")

      {_, counted} = run(counting, [{0, %{"go" => 1}}])

      assert_raise ArgumentError, ~r/^state.env holds `t\[0\]` without /, fn ->
        Runtime.scan(v1, counted, 10)
      end

      {_, state} = run(v0, [{0, %{"go" => 1}}])

      assert_raise ArgumentError, ~r/^state.env holds `t\[0\]` with `r`, /, fn ->
        Runtime.scan(v1, state, 10)
      end

      longer =
        state.env["t"]
        |> Tuple.to_list()
        |> Enum.map(&(&1 |> Map.delete("r") |> Map.put("spare", 0)))
        |> List.to_tuple()

      {_, state} = Runtime.scan(v1, put_in(state.env["t"], longer), 10)
      assert Map.has_key?(element(state, "t", 0), "spare")
      {:ok, edit, forecast} = Edit.accept(v1, v2, state)
      {_edit, state, report} = Edit.test(edit, state)
      assert report == forecast
      assert [{:added, "t", _}] = report
      assert %{"pre" => 300, "acc" => 0, "en" => 0} = element(state, "t", 0)
    end

    test "a pulse timer's edge memory on an element is on the block list by its path, `horn[1].en`" do
      b1 = program(@lanes <> "var horn tp[2]\nxic go tp horn[1] 50")
      b2 = program(@lanes <> "var horn tp[2]\nxic go xic go tp horn[1] 50")
      {_, state} = run(b1, [{0, %{"go" => 0}}, {10, %{}}])
      {_edit, state, report} = Edit.test(accept!(b1, b2, state), state)
      assert report == [{:ons_blocked, "horn[1].en", 0}]
      # The rising rung its next scan finds starts no pulse, and the scan drops the block.
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"go" => 1}), 10)
      assert %{"tt" => 0, "en" => 1} = element(state, "horn", 1)
      assert state.ons_blocked == []
    end

    test "a one-shot in an element of an array of user blocks is blocked by its path, `lanes[1].e`" do
      blk2 = String.replace(@seal, "xic s ons e", "xic s xic s ons e")
      {:ok, seal2} = Logex.compile(blk2, name: "seal")
      source = @lanes <> "var lanes seal[2]\ncal lanes[1] go lamp\ncal lanes[0] go lamp"
      b1 = program(source, [seal()])
      b2 = program(source, [seal2])
      {_, state} = run(b1, [{0, %{"go" => 0}}])
      {_edit, _state, report} = Edit.test(accept!(b1, b2, state), state)

      assert Enum.filter(report, &match?({:ons_blocked, _, _}, &1)) ==
               [{:ons_blocked, "lanes[0].e", 0}, {:ons_blocked, "lanes[1].e", 0}]
    end

    test "a one-shot blocked in an element of user blocks passes no power at its next run, as a scalar instance's, and the scan that runs it drops the block" do
      shot = "function_block shot\nvar_input s bool\nvar_output q bool\nvar e bool\n"
      {:ok, v1} = Logex.compile(shot <> "xic s ons e ote q\n", name: "shot")
      {:ok, v2} = Logex.compile(shot <> "xic s xic s ons e ote q\n", name: "shot")

      source =
        "var_input go bool\nvar_input a bool\nvar_output q bool\nvar_output q1 bool\n" <>
          "var l shot[2]\nvar one shot\nxic go cal l[1] a q\nxic go cal one a q1"

      b1 = program(source, [v1])
      b2 = program(source, [v2])
      {_, state} = run(b1, [{0, %{"go" => 1, "a" => 0}}])
      {_edit, state, report} = Edit.test(accept!(b1, b2, state), state)

      assert Enum.filter(report, &match?({:ons_blocked, _, _}, &1)) ==
               [{:ons_blocked, "l[1].e", 0}, {:ons_blocked, "one.e", 0}]

      # A scan whose `cal` is false keeps both blocks; the rising rung of the next scan that
      # runs the body passes no power, and that scan drops each block.
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"go" => 0, "a" => 1}), 10)
      assert Enum.sort(state.ons_blocked) == ["l[1].e", "one.e"]
      {outputs, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"go" => 1}), 20)
      assert outputs == %{"q" => 0, "q1" => 0}
      assert state.ons_blocked == []
      # Its next rising edge fires, the element's as its twin's.
      {_, state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"a" => 0}), 30)
      {outputs, _state} = Runtime.scan(b2, Runtime.put_inputs(b2, state, %{"a" => 1}), 40)
      assert outputs == %{"q" => 1, "q1" => 1}
    end

    # M5-14's review: each element of an array of user blocks is migrated member by member,
    # a member the candidate's version adds started and reported by the element's path,
    # and pruned by it when the edit is cancelled, as a scalar instance's is.
    test "a member a block's new version adds starts in each element of its array, and a cancel prunes it" do
      shot = "function_block shot\nvar_input s bool\nvar_output q bool\nvar e bool\n"
      {:ok, v1} = Logex.compile(shot <> "xic s ons e ote q\n", name: "shot")

      {:ok, v2} =
        Logex.compile(shot <> "var n dint 7\nxic s ons e ote q\nxic s move 3 n\n",
          name: "shot"
        )

      source =
        "var_input go bool\nvar_output q bool\nvar_output q1 bool\nvar l shot[2]\n" <>
          "var one shot\nxic go cal l[1] go q\nxic go cal one go q1"

      b1 = program(source, [v1])
      b2 = program(source, [v2])
      {_, state} = run(b1, [{0, %{"go" => 1}}])
      {edit, state, report} = Edit.test(accept!(b1, b2, state), state)

      assert Enum.filter(report, &match?({:added, _, _}, &1)) ==
               [{:added, "l[0].n", 7}, {:added, "l[1].n", 7}, {:added, "one.n", 7}]

      assert element(state, "l", 1)["n"] == 7
      assert element(state, "l", 0)["n"] == 7
      {edit, state, _report} = Edit.untest(edit, state)
      {_edit, state, report} = Edit.cancel(edit, state)

      assert Enum.filter(report, &match?({:pruned, _, _}, &1)) ==
               [{:pruned, "l[0].n", 7}, {:pruned, "l[1].n", 7}, {:pruned, "one.n", 7}]

      refute Map.has_key?(element(state, "l", 1), "n")
      refute Map.has_key?(state.env["one"], "n")
    end

    test "a timer inside a block's array of instances resumes by its path, `s1.t[1]`" do
      inner = "function_block bank\nvar_input s bool\nvar_output q bool\nvar t ton[2]\n"
      {:ok, v1} = Logex.compile(inner <> "xic s ton t[1] 5000\nxic t[1].dn ote q\n", name: "bank")
      {:ok, v2} = Logex.compile(inner <> "xic t[1].dn ote q\n", name: "bank")
      outer = "var_input go bool\nvar_output lamp bool\nvar s1 bank\ncal s1 go lamp"
      b1 = program(outer, [v1])
      b2 = program(outer, [v2])
      {_, state} = run(b1, [{0, %{"go" => 1}}, {100, %{}}])
      {edit, state, []} = Edit.test(accept!(b1, b2, state), state)
      {_, state} = Runtime.scan(b2, state, 500)
      {_edit, _state, report} = Edit.untest(edit, state)
      assert report == [{:resumed, "s1.t[1]", 500}]
    end

    test "a member input the candidate no longer writes is reported by the element's path, a tag subscript's for each element" do
      b1 =
        program(
          @lanes <>
            "xic go ctu lane_c[1] 3\nxic go move 9 lane_c[1].pv\nxic go move 2 lane_c[k].pv"
        )

      b2 = program(@lanes <> "xic go ctu lane_c[1] 3")
      {_, state} = run(b1, [{0, %{"go" => 1, "k" => 0}}])
      {_edit, _state, report} = Edit.test(accept!(b1, b2, state), state)

      assert Enum.filter(report, &match?({:unwritten, _, _}, &1)) ==
               [{:unwritten, "lane_c[0].pv", 2}, {:unwritten, "lane_c[1].pv", 9}]
    end

    test "an array of instances changes its sizes or type only with a restart, a user block's elements by their members' kinds" do
      b1 = program(@lanes <> "xic go ton lane_t[2] 5000")
      state = Runtime.instance(b1)

      for {word, rung} <- [
            {"ton[5]", "xic go ton lane_t[2] 5000"},
            {"tof[4]", "xic go tof lane_t[2] 5000"},
            {"ton", "xic go ton lane_t 5000"}
          ] do
        b2 = program(String.replace(@lanes, "lane_t ton[4]", "lane_t #{word}") <> rung)
        assert {:error, [diagnostic]} = Edit.accept(b1, b2, state)
        assert diagnostic.message =~ "`lane_t` is an array of 4 tons in the running program and "
        assert diagnostic.message =~ "a tag's type changes only with a restart"
      end

      {:ok, w1} =
        Logex.compile(
          "function_block w\nvar_input s bool\nvar_output q bool\nvar x bool\nxic s ote x\nxic x ote q",
          name: "w"
        )

      {:ok, w2} =
        Logex.compile(
          "function_block w\nvar_input s bool\nvar_output q bool\nvar x dint\nxic s move 1 x\nxic s ote q",
          name: "w"
        )

      outer = "var_input go bool\nvar_output lamp bool\nvar ws w[3]\ncal ws[2] go lamp"
      p1 = program(outer, [w1])
      p2 = program(outer, [w2])

      assert {:error, [%{message: message}]} = Edit.accept(p1, p2, Runtime.instance(p1))

      # Decision 254, superseding M5-14's provisional reading, which cited it by the first
      # element's path, `ws[0].x`: once, for the array; since decision 259 by one path, its
      # subscripts `[*]`, where decision 254 cited "`x` of every element of `ws`".
      assert message ==
               "`ws[*].x` is a bool in the running program and a dint in the candidate, in " <>
                 "every element: a member's type changes only with a restart"

      # So in a block's instance, by its path, and in an array of blocks that hold one, by
      # one path through both arrays (decision 259), each cited once.
      holder = fn w ->
        {:ok, h} =
          Logex.compile(
            "function_block h\nvar_input s bool\nvar_output q bool\nvar ws w[2]\ncal ws[1] s q",
            name: "h",
            types: [w]
          )

        h
      end

      held =
        "var_input go bool\nvar_output lamp bool\nvar b h\nvar hs h[2]\n" <>
          "cal b go lamp\ncal hs[0] go lamp"

      h1 = holder.(w1)
      h2 = holder.(w2)

      assert {:error, diagnostics} =
               Edit.accept(
                 program(held, [h1]),
                 program(held, [h2]),
                 Runtime.instance(program(held, [h1]))
               )

      assert Enum.map(diagnostics, &{&1.line, &1.message}) == [
               {3,
                "`b.ws[*].x` is a bool in the running program and a dint in the candidate, in " <>
                  "every element: a member's type changes only with a restart"},
               {4,
                "`hs[*].ws[*].x` is a bool in the running program and a dint in the " <>
                  "candidate, in every element: a member's type changes only with a restart"}
             ]

      # A body changed with its members' kinds kept is no type change.
      {:ok, w3} =
        Logex.compile(
          "function_block w\nvar_input s bool\nvar_output q bool\nvar x bool\nxio s ote x\nxic x ote q",
          name: "w"
        )

      assert {:ok, _edit, _} = Edit.accept(p1, program(outer, [w3]), Runtime.instance(p1))
    end

    test "an element the candidate adds a ton for takes its preset outright, and an array the candidate adds starts whole" do
      b1 = program(@lanes <> "xic go ton lane_t[2] 5000")
      b2 = program(@lanes <> "xic go ton lane_t[2] 5000\nxic go ton lane_t[0] 300")
      state = Runtime.instance(b1)
      {_edit, state, report} = Edit.test(accept!(b1, b2, state), state)
      assert report == [{:preset, "lane_t[0]", {0, 300}}]
      assert element(state, "lane_t", 0)["pre"] == 300

      b3 = program(@lanes <> "var more ctud[2]\nxic go ton lane_t[2] 5000\nxic go ctu more[1] 4")

      {_edit, state, report} =
        Edit.test(accept!(b1, b3, Runtime.instance(b1)), Runtime.instance(b1))

      # Its counter's edge memory is blocked, as a counter's the edit adds is.
      assert [{:added, "more", [_, %{"pv" => 4}]}, {:ons_blocked, "more[1].cu", 0}] = report
      assert element(state, "more", 1)["pv"] == 4
    end
  end

  describe "the warnings" do
    test "an array of instances is told the elements no instruction runs, in the elements' order, ten and then a count" do
      source =
        "var_input go bool\nvar_output q bool\nvar lane_t ton[4]\nvar lane_c ctu[12]\n" <>
          "var lanes seal[3]\nvar grid tp[2,2]\nvar idle ton[2]\nvar unused ctud[2]\n" <>
          "xic go ton lane_t[2] 500\nxic go ctu lane_c[1] 5\ncal lanes[1] go q\n" <>
          "xic grid[0,1].dn ote q\nxic go tp grid[1,1] 5"

      assert warnings(source, [seal()]) ==
               [
                 {3,
                  "`lane_t` is an array of 4 tons, but no `ton` runs `lane_t[0]`, `lane_t[1]` or " <>
                    "`lane_t[3]`: they never time"},
                 {4,
                  "`lane_c` is an array of 12 ctus, but no `ctu` runs `lane_c[0]`, `lane_c[2]`, " <>
                    "`lane_c[3]`, `lane_c[4]`, `lane_c[5]`, `lane_c[6]`, `lane_c[7]`, " <>
                    "`lane_c[8]`, `lane_c[9]`, `lane_c[10]` or 1 more: they never count"},
                 {5,
                  "`lanes` is an array of 3 instances of `seal`, but no `cal` runs `lanes[0]` or " <>
                    "`lanes[2]`: they never run, and their members stay at their initial values"},
                 {6,
                  "`grid` is an array of 2 by 2 tps, but no `tp` runs `grid[0,0]`, `grid[0,1]` or `grid[1,0]`: they never time"},
                 {7, "`idle` is declared but no rung uses it"},
                 {8, "`unused` is declared but no rung uses it"},
                 # Decision 626 (RV-34): the `cal`'s write of `q` and the `ote` on it.
                 {12,
                  "`q` is already written by the `cal` on line 11: the last one in the scan " <>
                    "decides it"}
               ]

      assert warnings(
               "var_input go bool\nvar_output q bool\nvar both ctud[1]\nxic both[0].qu xic go ote q"
             ) ==
               [
                 {3,
                  "`both` is an array of 1 ctud, but no `ctu` or `ctd` runs any of its elements: it never counts"}
               ]
    end

    test "a long timer's element is told a preset that is no whole number of milliseconds, and a literal beside its `.acc`" do
      assert warnings(
               "var_input go bool\nvar_output q bool\nvar cure ton_ltime[1]\n" <>
                 "xic go ton cure[0] 1500000\nge cure[0].acc 3000 ote q"
             ) == [
               {4,
                "`ton` gives `cure[0]` a preset of 1500000 ns, which is no whole number of " <>
                  "milliseconds: a ton_ltime counts whole milliseconds, so it times as the " <>
                  "next whole millisecond, 2 ms"},
               {5,
                "`ge` compares `cure[0].acc` with `3000`, where `cure[0].acc` is a " <>
                  "ton_ltime's time in nanoseconds: 3000 ns is no whole number of " <>
                  "milliseconds, and a ton_ltime counts whole milliseconds"}
             ]
    end

    test "a second coil on a member of an element is the second-`ote` warning, by its path, through the very tags" do
      source =
        "var_input go bool\nvar_input i dint\nvar_output q bool\nvar lane_c ctu[2]\n" <>
          "xic go ctu lane_c[0] 1\nxic go ctu lane_c[1] 1\nxic lane_c[0].q ote q\n"

      assert warnings(source <> "xic go ote lane_c[1].r\nxio go ote lane_c[01].r") == [
               {2, "`i` is declared but no rung uses it"},
               {9,
                "`lane_c[01].r` already has an `ote` on line 8: the last one in the scan decides it"}
             ]

      assert warnings(source <> "xic go ote lane_c[i].r\nxio go ote lane_c[i].r") == [
               {9,
                "`lane_c[i].r` already has an `ote` on line 8: the last one in the scan decides it"}
             ]

      # Decision 253, superseding M5-14's provisional reading that a literal element's
      # member beside one through a tag subscript is not compared: they are, as decision 235
      # compares a bool array's elements, either first.
      assert warnings(source <> "xic go ote lane_c[i].r\nxio go ote lane_c[1].r") == [
               {9,
                "`lane_c[1].r` is in `lane_c`, which the `ote` on line 8 may write through a " <>
                  "tag subscript: the last one in the scan decides it"}
             ]

      assert warnings(source <> "xic go ote lane_c[1].r\nxio go ote lane_c[i].r") == [
               {9,
                "`lane_c[i].r` is in `lane_c`, as `lane_c[1].r` is, which already has an `ote` " <>
                  "on line 8: the last one in the scan decides it"}
             ]
    end

    # Decision 253: any write of a member through a tag subscript beside a coil on that
    # member of a literal element, and a write of a literal element's member beside a coil
    # through a tag subscript, either first, is the second-`ote` warning, as for a bool
    # array's element (decision 235); the very member through the very tags is warned of
    # nothing (decision 246), and through other tags it is.
    test "a member through a tag subscript and a literal element's member compared, as a bool array's elements" do
      source =
        "var_input go bool\nvar_input i dint\nvar_input j dint\nvar_output q bool\n" <>
          "var_output p bool\nvar lane_c ctud[2]\nxic go ctu lane_c[0] 1\n" <>
          "xic go ctu lane_c[1] 1\nxic lane_c[0].qu ote q\nge i j ote p\n"

      may = fn shown, symbol ->
        "`#{shown}` is in `lane_c`, which the `#{symbol}` on line 11 may write through a tag " <>
          "subscript: the last one in the scan decides it"
      end

      as = fn shown ->
        "`#{shown}` is in `lane_c`, as `lane_c[1].r` is, which already has an `ote` on line " <>
          "11: the last one in the scan decides it"
      end

      for {rungs, expected} <- [
            {"xic go otl lane_c[i].r\nxio go ote lane_c[1].r",
             [{12, may.("lane_c[1].r", "otl")}]},
            {"xic go ote lane_c[1].r\nxio go otl lane_c[i].r", [{12, as.("lane_c[i].r")}]},
            {"xic go ote lane_c[i].r\nxio go otl lane_c[1].r",
             [{12, may.("lane_c[1].r", "ote")}]},
            {"xic go otl lane_c[1].r\nxio go ote lane_c[i].r",
             [
               {12,
                "`lane_c[i].r` is in `lane_c`, as `lane_c[1].r` is, which the `otl` on line 11 " <>
                  "writes: the last one in the scan decides it"}
             ]},
            {"xic go ote lane_c[i].r\nxio go ote lane_c[j].r",
             [{12, may.("lane_c[j].r", "ote")}]},
            {"xic go ote lane_c[i].r\nxio go otl lane_c[j].r",
             [{12, may.("lane_c[j].r", "ote")}]},
            {"xic go ote lane_c[i].r\nxio go otl lane_c[i].r", []},
            {"xic go otl lane_c[i].r\nxio go ote lane_c[i].r", []},
            {"xic go otl lane_c[1].r\nxio go ote lane_c[1].r", []},
            {"xic go ote lane_c[i].r\nxio go ote lane_c[1].ld", []},
            {"xic go ote lane_c[i].ld\nxio go move 1 lane_c[0].r", []}
          ] do
        assert warnings(source <> rungs) == expected, rungs
      end
    end

    # Decision 257, superseding M5-14's provisional reading that a bit of a member of an
    # element is not compared: two coils on it, `ote lane_c[1].pv.3` twice, and a coil on it
    # beside a write of the member whole, are the second-`ote` warning, as on a scalar
    # instance's member's bit, `c.pv.3` (M5-8's review); and through a tag subscript in
    # decisions 253's and 256's words, the bit's number one more part of the member's path.
    test "a bit of a member of an element is compared as a scalar instance's member's bit, and through a tag subscript as a member" do
      source =
        "var_input go bool\nvar_input i dint\nvar_input j dint\nvar_output q bool\n" <>
          "var_output p bool\nvar lane_c ctu[2]\nvar c ctu\nxic go ctu lane_c[0] 1\n" <>
          "xic go ctu lane_c[1] 1\nxic go ctu c 1\nge i j ote p xic c.q ote q\n"

      last = "the last one in the scan decides it"

      may = fn shown, symbol ->
        "`#{shown}` is in `lane_c`, which the `#{symbol}` on line 12 may write through a tag " <>
          "subscript: #{last}"
      end

      as = fn shown ->
        "`#{shown}` is in `lane_c`, as `lane_c[1].pv.3` is, which already has an `ote` on " <>
          "line 12: #{last}"
      end

      for {rungs, expected} <- [
            # The scalar twin, as M5-8's review built it.
            {"xic go ote c.pv.3\nxio go ote c.pv.3",
             [{13, "`c.pv.3` already has an `ote` on line 12: #{last}"}]},
            {"xic go move 5 c.pv\nxio go ote c.pv.3",
             [
               {13,
                "`c.pv.3` is a bit of `c.pv`, which the `move` on line 12 writes whole: #{last}"}
             ]},
            # A literal element's, by its path, the bit keyed by its number's value.
            {"xic go ote lane_c[1].pv.3\nxio go ote lane_c[1].pv.3",
             [{13, "`lane_c[1].pv.3` already has an `ote` on line 12: #{last}"}]},
            {"xic go ote lane_c[1].pv.3\nxio go ote lane_c[01].pv.03",
             [{13, "`lane_c[01].pv.03` already has an `ote` on line 12: #{last}"}]},
            # Decision 597 (RV-34): told at the write's line that it writes the word whole.
            {"xic go ote lane_c[1].pv.3\nxio go move 5 lane_c[1].pv",
             [
               {13,
                "`lane_c[1].pv` is written whole by the `move`, and its bit `lane_c[1].pv.3` " <>
                  "already has an `ote` on line 12: #{last}"}
             ]},
            {"xic go move 5 lane_c[1].pv\nxio go ote lane_c[1].pv.3",
             [
               {13,
                "`lane_c[1].pv.3` is a bit of `lane_c[1].pv`, which the `move` on line 12 " <>
                  "writes whole: #{last}"}
             ]},
            # Through a tag subscript: the very tags "already has", other tags "may".
            {"xic go ote lane_c[i].pv.3\nxio go ote lane_c[i].pv.3",
             [{13, "`lane_c[i].pv.3` already has an `ote` on line 12: #{last}"}]},
            {"xic go ote lane_c[i].pv.3\nxio go ote lane_c[j].pv.3",
             [{13, may.("lane_c[j].pv.3", "ote")}]},
            {"xic go ote lane_c[i].pv.3\nxio go otl lane_c[j].pv.3",
             [{13, may.("lane_c[j].pv.3", "ote")}]},
            {"xic go ote lane_c[i].pv.3\nxio go otl lane_c[i].pv.3", []},
            {"xic go otl lane_c[i].pv.3\nxio go ote lane_c[i].pv.3", []},
            # A literal element's beside one through a tag subscript, either first.
            {"xic go ote lane_c[i].pv.3\nxio go ote lane_c[1].pv.3",
             [{13, may.("lane_c[1].pv.3", "ote")}]},
            {"xic go ote lane_c[1].pv.3\nxio go ote lane_c[i].pv.3",
             [{13, as.("lane_c[i].pv.3")}]},
            {"xic go ote lane_c[1].pv.3\nxio go otl lane_c[i].pv.3",
             [{13, as.("lane_c[i].pv.3")}]},
            {"xic go otl lane_c[i].pv.3\nxio go ote lane_c[1].pv.3",
             [{13, may.("lane_c[1].pv.3", "otl")}]},
            {"xic go ote lane_c[i].pv.3\nxio go otl lane_c[1].pv.3",
             [{13, may.("lane_c[1].pv.3", "ote")}]},
            {"xic go otl lane_c[1].pv.3\nxio go ote lane_c[i].pv.3",
             [
               {13,
                "`lane_c[i].pv.3` is in `lane_c`, as `lane_c[1].pv.3` is, which the `otl` on " <>
                  "line 12 writes: #{last}"}
             ]},
            # A write of a literal element's bit beside its own coil, as a member's, nothing;
            # another bit, another element or a member of another name, nothing.
            {"xic go ote lane_c[1].pv.3\nxio go otl lane_c[1].pv.3", []},
            {"xic go ote lane_c[1].pv.3\nxio go ote lane_c[1].pv.4", []},
            {"xic go ote lane_c[1].pv.3\nxio go ote lane_c[0].pv.3", []},
            {"xic go ote lane_c[i].pv.3\nxio go ote lane_c[i].pv.4", []},
            {"xic go ote lane_c[i].pv.3\nxio go ote lane_c[1].r", []},
            # A bit a tag numbers of a literal element's member, `lane_c[1].pv.[i]`, keyed by
            # the member's path, as `c.pv.[n]` is by `c.pv` (M5-9).
            {"xic go ote c.pv.3\nxio go ote c.pv.[i]",
             [{13, "`c.pv.3` already has an `ote` on line 12: #{last}"}]},
            {"xic go ote lane_c[1].pv.3\nxio go ote lane_c[1].pv.[i]",
             [{13, "`lane_c[1].pv.3` already has an `ote` on line 12: #{last}"}]},
            {"xic go ote lane_c[1].pv.[i]\nxio go ote lane_c[1].pv.[j]",
             [{13, "`lane_c[1].pv.[j]` already has an `ote` on line 12: #{last}"}]},
            {"xic go ote lane_c[1].pv.[i]\nxio go ote lane_c[1].pv.[i]",
             [{13, "`lane_c[1].pv.[i]` already has an `ote` on line 12: #{last}"}]},
            {"xic go ote lane_c[1].pv.[i]\nxio go otl lane_c[1].pv.[i]", []},
            {"xic go ote lane_c[1].pv.[i]\nxio go ote lane_c[0].pv.[i]", []},
            # Decision 288, superseding the provisional reading that left it uncompared: a
            # member's whole write beside a coil on its bit through a tag subscript, either
            # first, "may" where the write may come through a tag subscript (decision 257's
            # words; the whole write first "…writes whole"); through the very tags
            # nothing (decision 246). Since decision 431 a whole write through a tag
            # subscript beside a coil on a literal element's bit, which a provisional pin
            # left uncompared until then, is compared as a word array's is, either first.
            {"xic go move 5 lane_c[1].pv\nxio go ote lane_c[i].pv.3",
             [
               {13,
                "`lane_c[i].pv.3` is in `lane_c`, as `lane_c[1].pv` is, which the `move` on " <>
                  "line 12 writes whole: #{last}"}
             ]},
            {"xic go ote lane_c[i].pv.3\nxio go move 5 lane_c[1].pv",
             [{13, may.("lane_c[1].pv", "ote")}]},
            {"xic go move 5 lane_c[j].pv\nxio go ote lane_c[i].pv.3",
             [{13, may.("lane_c[i].pv.3", "move")}]},
            {"xic go ote lane_c[i].pv.3\nxio go move 5 lane_c[j].pv",
             [{13, may.("lane_c[j].pv", "ote")}]},
            {"xic go move 5 lane_c[0].pv\nxio go ote lane_c[i].pv.4",
             [
               {13,
                "`lane_c[i].pv.4` is in `lane_c`, as `lane_c[0].pv` is, which the `move` on " <>
                  "line 12 writes whole: #{last}"}
             ]},
            {"xic go ote lane_c[i].pv.3\nxio go move 5 lane_c[i].pv", []},
            {"xic go move 5 lane_c[i].pv\nxio go ote lane_c[i].pv.3", []},
            {"xic go ote lane_c[1].pv.3\nxio go move 5 lane_c[i].pv",
             [{13, as.("lane_c[i].pv")}]},
            {"xic go move 5 lane_c[i].pv\nxio go ote lane_c[1].pv.3",
             [{13, may.("lane_c[1].pv.3", "move")}]}
          ] do
        assert warnings(source <> rungs) == expected, rungs
      end
    end
  end

  describe "the walks (Logex.Walk)" do
    test "each element is a fact of its own by its path, a block's at depth, and a write of its array" do
      p =
        program(
          "var_input go bool\nvar_input k dint\nvar_output q bool\nvar lane_t tof[3]\n" <>
            "var lane_c ctud[2]\nvar lanes seal[2]\nxic go tof lane_t[16#2] 500\n" <>
            "xic go ctu lane_c[1] 4\nxio go ctd lane_c[1] 4\ncal lanes[1] go q\n" <>
            "xic go move 3 lane_c[k].pv\nxic go move 3 lane_c[0].pv",
          [seal()]
        )

      assert Walk.timers(p) == %{"lane_t[2]" => {7, 500}, "lanes[1].t" => {6, 30}}
      assert Walk.counters(p) == %{"lane_c[1]" => {8, 4}}
      assert Walk.one_shots(p) == %{"lanes[1].e" => {8, :ons}}
      assert Walk.writes(p)["lane_c"] == [8, 9, 11, 12]
      assert Walk.writes(p)["lanes"] == [10]

      assert Walk.member_writes(p) == %{
               "lane_c[0].pv" => [11, 12],
               "lane_c[1].pv" => [11]
             }

      assert Walk.element_writes(p)["lane_c[0]"] == [12]
      assert Walk.element_writes(p)["lane_c"] == [11]

      # A member through a tag subscript is a use of its array with its slot's access and
      # of the subscript's tag read.
      assert Enum.filter(
               Walk.uses(p.rungs, Logex.Program.typed_tags(p)),
               &match?({_, _, 11, :move}, &1)
             ) == [{:write, "lane_c", 11, :move}, {:read, "k", 11, :move}]
    end
  end

  describe "the host contract" do
    @hosted "var_input go bool\nvar_output q bool\nvar cure ton_ltime[2]\nvar c ctu_int[2]\n" <>
              "xic go ton cure[1] 3000000\nxic cure[1].dn ote q\nxic go add c[1].cv 1 c[1].pv"

    defp refused(program, state, inputs \\ %{}) do
      error =
        assert_raise ArgumentError, fn ->
          Runtime.call(program, state, inputs, %Scan{now: 0, first: true})
        end

      Exception.message(error)
    end

    test "a state's array of instances is held whole, a tuple of its sizes, each element its type's map, at depth for a block holding one" do
      p = program(@hosted)
      s = Runtime.instance(p)

      put = fn array, i, value ->
        %{s | env: Map.put(s.env, array, put_elem(s.env[array], i, value))}
      end

      assert refused(p, %{s | env: Map.delete(s.env, "cure")}) ==
               "state.env lacks `cure`: it is an array of 2 ton_ltimes, which a state holds " <>
                 "whole, as `Logex.Runtime.instance/1` makes it"

      assert refused(p, %{s | env: Map.put(s.env, "c", [1, 2])}) ==
               "state.env holds `c` outside its type: it is an array of 2 ctu_ints, and its " <>
                 "value must be a tuple of 2 elements, found [1, 2]"

      assert refused(p, put.("c", 0, %{elem(s.env["c"], 0) | "cv" => 40_000})) ==
               "state.env holds `c[0].cv` outside its type: it is an int, and 40000 is " <>
                 "outside -32768 to 32767"

      assert refused(p, put.("c", 1, 5)) ==
               "state.env holds `c[1]` outside its type: it is a ctu_int, and its value must " <>
                 "be a map of its members, found 5"

      assert refused(p, put.("cure", 1, %{elem(s.env["cure"], 1) | "last" => 5})) ==
               "state.env holds `cure[1].last` outside its type: it is a clock, and 5 is " <>
                 "later than the instance's now, 0"

      blk =
        "function_block bank\nvar_input s bool\nvar_output q bool\nvar t ton[2]\nxic s ton t[1] 10\nxic t[1].dn ote q\n"

      {:ok, bank} = Logex.compile(blk, name: "bank")

      deep =
        program("var_input s bool\nvar_output q bool\nvar banks bank[2]\ncal banks[1] s q", [bank])

      s = Runtime.instance(deep)
      inner = elem(s.env["banks"], 1)
      bad = %{inner | "t" => put_elem(inner["t"], 0, %{elem(inner["t"], 0) | "dn" => 2})}

      assert refused(deep, %{s | env: %{s.env | "banks" => put_elem(s.env["banks"], 1, bad)}}) ==
               "state.env holds `banks[1].t[0].dn` outside its type: it is a bool, and only 0 " <>
                 "or 1 fit, found 2"
    end

    # RV-3's review: a plain swap that adds an instance of a block holding an array of
    # instances leaves a state that lacks the block, which reads its scalars as 0, as any
    # tag the swap adds, and lacks its array, which every door refuses by its path, as one
    # that lacks an array at the top level; until the review a scan of the body raised a
    # KeyError on the array. Since decision 716 `restart/3` and `retained/2` take one that
    # lacks an array of instances.
    test "a block instance the state lacks is refused for each array it holds, by its path" do
      {:ok, blk} =
        Logex.compile("function_block blk\nvar_input en bool\nvar n dint\nxic en add n 1 n\n",
          name: "blk"
        )

      {:ok, mid} =
        Logex.compile(
          "function_block mid\nvar_input en bool\nvar k dint\nvar gs blk[2]\n" <>
            "xic en cal gs[1] en\nxic en add k 1 k\n",
          name: "mid",
          types: [blk]
        )

      v1 = program("var_input go bool\nvar c dint\nxic go add c 1 c\n")

      v2 =
        program(
          "var_input go bool\nvar c dint\nvar mm mid\nxic go add c 1 c\nxic go cal mm go\n",
          [blk, mid]
        )

      {_, state} = Runtime.scan(v1, Runtime.put_inputs(v1, Runtime.instance(v1), %{"go" => 1}))

      message =
        "state.env lacks `mm.gs`: it is an array of 2 instances of `blk`, which a state holds " <>
          "whole, as `Logex.Runtime.instance/1` makes it"

      assert refused(v2, state, %{"go" => 1}) == message

      for door <- [
            fn -> Runtime.scan(v2, state, 10) end,
            fn -> Runtime.put_inputs(v2, state, %{"go" => 1}) end
          ],
          do: assert_raise(ArgumentError, message, door)

      # Decision 716: the block holds no array of an elementary type, so the two that take a
      # state lacking a timer take this one.
      assert Runtime.retained(v2, state) == Runtime.retained(v2, Runtime.instance(v2))

      for mode <- [:warm, :cold] do
        assert Runtime.restart(v2, state, mode).env["mm"] == Runtime.instance(v2).env["mm"]
      end

      # So is one a program built by hand gives the block's type itself, as
      # `Logex.Tag.new!/2` takes it, where a compiled program names it `{:block, "mid"}`.
      hand = %{v2 | tags: Map.put(v2.tags, "mm", %{v2.tags["mm"] | type: mid})}
      assert refused(hand, state, %{"go" => 1}) == message
      assert_raise ArgumentError, message, fn -> Runtime.scan(hand, state, 10) end

      # A member a block's new version adds, `o.m`, of a block holding one, told by its path.
      {:ok, outer_v1} =
        Logex.compile("function_block outer\nvar_input en bool\nvar k dint\nxic en add k 1 k\n",
          name: "outer"
        )

      {:ok, outer_v2} =
        Logex.compile(
          "function_block outer\nvar_input en bool\nvar k dint\nvar m mid\n" <>
            "xic en add k 1 k\nxic en cal m en\n",
          name: "outer",
          types: [blk, mid]
        )

      v1 = program("var_input go bool\nvar o outer\nxic go cal o go\n", [outer_v1])
      v2 = program("var_input go bool\nvar o outer\nxic go cal o go\n", [blk, mid, outer_v2])
      {_, held} = Runtime.scan(v1, Runtime.put_inputs(v1, Runtime.instance(v1), %{"go" => 1}))

      assert_raise ArgumentError,
                   "state.env lacks `o.m.gs`: it is an array of 2 instances of `blk`, which a " <>
                     "state holds whole, as `Logex.Runtime.instance/1` makes it",
                   fn -> Runtime.scan(v2, held, 10) end

      # One whose block holds scalars alone is taken on, each read as 0.
      {:ok, flat} =
        Logex.compile("function_block flat\nvar_input en bool\nvar k dint\nxic en add k 1 k\n",
          name: "flat"
        )

      v3 =
        program(
          "var_input go bool\nvar c dint\nvar mm flat\nxic go add c 1 c\nxic go cal mm go\n",
          [flat]
        )

      {_, scanned} = Runtime.scan(v3, Runtime.put_inputs(v3, state, %{"go" => 1}))
      assert scanned.env["mm"]["k"] == 1
    end

    # Decision 716: a conveyor's host swaps in a program that adds `var dwell ton[4]` and
    # calls `restart/3`, which took one added timer and refused the array.
    test "restart/3 and retained/2 take a state that lacks an added array of instances" do
      {:ok, lane} =
        Logex.compile(
          "function_block lane\nvar_input en bool\nvar retain k dint 7\nvar t ton[2]\n" <>
            "xic en ton t[0] 5\nxic en add k 1 k\n",
          name: "lane"
        )

      v1 = program("var_input go bool\nvar_output q bool\nvar retain c dint\nxic go ote q\n")

      v2 =
        program(
          "var_input go bool\nvar_output q bool\nvar retain c dint\nvar dwell ton[4]\n" <>
            "var retain held rto[2]\nvar n ctu[2]\nvar gs lane[2]\nvar retain hs lane[2]\n" <>
            "xic go ote q\nxic go ton dwell[0] 50\nxic go rto held[1] 50\n" <>
            "xic go ctu n[1] 3\nxic go cal gs[1] go\nxic go cal hs[0] go\n",
          [lane]
        )

      {_, state} = Runtime.scan(v1, Runtime.put_inputs(v1, Runtime.instance(v1), %{"go" => 1}))
      state = %{state | env: %{state.env | "c" => 9}}

      message =
        Enum.map_join(
          [
            {"dwell", "an array of 4 tons"},
            {"gs", "an array of 2 instances of `lane`"},
            {"held", "an array of 2 rtos"},
            {"hs", "an array of 2 instances of `lane`"},
            {"n", "an array of 2 ctus"}
          ],
          "\n",
          fn {name, type} ->
            "state.env lacks `#{name}`: it is #{type}, which a state holds whole, as " <>
              "`Logex.Runtime.instance/1` makes it"
          end
        )

      for door <- [
            fn -> Runtime.call(v2, state, %{}, %Scan{now: 0, first: true}) end,
            fn -> Runtime.put_inputs(v2, state, %{}) end,
            fn -> Runtime.scan(v2, state) end,
            fn -> Runtime.scan(v2, state, 10) end,
            fn -> Logex.Edit.accept(v2, v2, state) end
          ],
          do: assert_raise(ArgumentError, message, door)

      fresh = Runtime.instance(v2).env
      added = ["dwell", "held", "n", "gs", "hs"]

      for {mode, kept} <- [warm: 9, cold: 0] do
        restarted = Runtime.restart(v2, state, mode)
        assert Map.take(restarted.env, added) == Map.take(fresh, added)
        assert restarted.env["c"] == kept
        assert {%{"q" => 1}, _} = Runtime.scan(v2, restarted, 10)
      end

      image = Runtime.retained(v2, state)
      assert image == %{program: "p", kinds: %{}, values: %{"c" => {:dint, 9}}}
      assert {%{env: started}, []} = Runtime.instance(v2, image)
      assert Map.take(started, added) == Map.take(fresh, added)
    end

    # Decision 716: a block's new version adds the array to an instance the state holds.
    test "restart/3 takes a state that lacks an array of timers inside a block's instance" do
      version = fn declared, rungs ->
        {:ok, blk} =
          Logex.compile(
            "function_block blk\nvar_input en bool\nvar retain k dint\n" <>
              declared <> "xic en add k 1 k\n" <> rungs,
            name: "blk"
          )

        program("var_input go bool\nvar retain b blk\nxic go cal b go\n", [blk])
      end

      v1 = version.("", "")
      v2 = version.("var retain ts ton[2]\n", "xic en ton ts[1] 5\n")
      {_, state} = Runtime.scan(v1, Runtime.put_inputs(v1, Runtime.instance(v1), %{"go" => 1}))

      assert_raise ArgumentError,
                   "state.env lacks `b.ts`: it is an array of 2 tons, which a state holds " <>
                     "whole, as `Logex.Runtime.instance/1` makes it",
                   fn -> Runtime.scan(v2, state, 10) end

      for {mode, kept} <- [warm: 1, cold: 0] do
        restarted = Runtime.restart(v2, state, mode)
        assert restarted.env["b"]["ts"] == Runtime.instance(v2).env["b"]["ts"]
        assert restarted.env["b"]["k"] == kept
      end

      assert Runtime.retained(v2, state).values == %{"b.en" => {:bool, 1}, "b.k" => {:dint, 1}}
    end

    # Decision 716: no more than one instance of the same type is taken, whose block's
    # array of an elementary type refuses it, as such an array itself is refused.
    test "restart/3 and retained/2 refuse an added array of an elementary type, and of blocks " <>
           "that hold one" do
      {:ok, store} =
        Logex.compile(
          "function_block store\nvar_input en bool\nvar w int[3]\nxic en add 1 0 w[0]\n",
          name: "store"
        )

      v1 = program("var_input go bool\nvar c dint\nxic go add c 1 c\n")

      for {declared, types, line} <- [
            {"var w int[3]\n", [], "`w`: it is an array of 3 ints"},
            {"var s store\n", [store], "`s.w`: it is an array of 3 ints"},
            {"var ss store[2]\n", [store], "`ss`: it is an array of 2 instances of `store`"}
          ] do
        v2 = program("var_input go bool\nvar c dint\n" <> declared <> "xic go add c 1 c\n", types)

        message =
          "state.env lacks #{line}, which a state holds whole, as " <>
            "`Logex.Runtime.instance/1` makes it"

        for door <- [
              fn -> Runtime.restart(v2, Runtime.instance(v1), :warm) end,
              fn -> Runtime.restart(v2, Runtime.instance(v1), :cold) end,
              fn -> Runtime.retained(v2, Runtime.instance(v1)) end
            ],
            do: assert_raise(ArgumentError, message, door)
      end
    end

    test "an array of instances is no input, whole or by an element" do
      p = program(@hosted)

      assert refused(p, Runtime.instance(p), %{"cure" => 1}) ==
               "input `cure` is a var (declared on line 3), not a var_input: only a var_input " <>
                 "is set from outside"

      assert refused(p, Runtime.instance(p), %{"cure[1]" => 1}) ==
               "input \"cure[1]\" names an element of `cure`, a var (declared on line 3), not a " <>
                 "var_input: only a var_input is set from outside"
    end

    test "a program edited by hand after it compiled is refused where it is handed in" do
      p = program(@hosted)

      assert_raise ArgumentError,
                   "`p`'s units give `cure` no unit, where each element of an array of 2 " <>
                     "ton_ltimes adds 1000000 to its `acc` each millisecond: `p` was edited by " <>
                     "hand after it compiled",
                   fn -> Runtime.instance(%{p | units: nil}) end

      retyped = %{
        p
        | tags: Map.put(p.tags, "c", %{p.tags["c"] | type: {:array, Logex.FbType.ton(), [2]}})
      }

      assert_raise ArgumentError,
                   "`p`'s `add` on line 7 computes in the type of `c[1].pv`, and a ton has no " <>
                     "`pv`: `p` was edited by hand after it compiled",
                   fn -> Runtime.instance(retyped) end
    end

    test "a block holding an array of instances is the type its source compiles to, and its body a compiled body" do
      blk =
        "function_block bank\nvar_input s bool\nvar_input k dint\nvar_output q bool\nvar t ton[2]\nvar c ctud[2]\n" <>
          "xic s ton t[1] 10\nxic s ctu c[0] 3\nxic s ctd c[0] 3\nxic t[k].dn ote q\n"

      {:ok, bank} = Logex.compile(blk, name: "bank")
      assert Logex.FbType.user?(bank)
      assert Logex.Compiler.lowered?(bank.body)

      refute Logex.FbType.user?(%{
               bank
               | body: %{bank.body | tags: Map.delete(bank.body.tags, "c")}
             })

      # A preset edited by hand is no compiled body's.
      [t | _] = for %{name: "t"} = m <- bank.members, do: m

      edited = %{
        bank.body
        | tags: %{
            bank.body.tags
            | "t" => %{bank.body.tags["t"] | initial: %{[1] => %{"pre" => 11}}}
          }
      }

      refute Logex.Compiler.lowered?(edited)
      assert t.initial == %{[1] => %{"pre" => 10}}
    end
  end

  describe "a configuration (decision 154)" do
    @plant "var_input go bool\nvar_input k dint\nvar_output q bool\nvar lane_t ton[2]\n" <>
             "var lane_c ctu[2]\nvar lanes seal[2]\nxic go ton lane_t[1] 20\nxic go ctu lane_c[0] 2\n" <>
             "cal lanes[1] go q\nxic lane_t[k].dn ote q"

    test "an array of instances is never a global, a connection or located" do
      m = program(@plant, [seal()], "m")

      base =
        "var_global g bool\ntask t interval 10 priority 1\nprogram m1 m with t\nm1.go g\nm1.k 1\n"

      refusals = fn text ->
        {:error, diagnostics} = Logex.Configuration.compile("c", text, %{"m" => m})
        Enum.map(diagnostics, & &1.message)
      end

      assert refusals.("var_global w ton[2]\n" <> base) == [
               "`w` cannot be an array of tons, `ton[2]`: a global array's type is `bool`, " <>
                 "`sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, " <>
                 "`lreal`, `byte`, `word`, `dword` or `lword` with its sizes, and an array of " <>
                 "tons is declared inside a program, as in `var w ton[2]`"
             ]

      assert refusals.("var_global w ton[2] at card.i.0\n" <> base) == [
               "`w` cannot be an array of tons, `ton[2]`: a global array's type is `bool`, " <>
                 "`sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, " <>
                 "`lreal`, `byte`, `word`, `dword` or `lword` with its sizes, and an array of " <>
                 "tons is declared inside a program, as in `var w ton[2]`"
             ]

      assert refusals.(base <> "m1.lane_t g\n") == [
               "`m1.lane_t` is internal to `m` (declared `var`): only a var_input or var_output connects"
             ]

      assert refusals.(base <> "m1.lane_t[1].pre g\n") == [
               "`m1.lane_t[1].pre` goes too deep: a connection names an instance's var_input " <>
                 "or var_output, as in `m1.start`"
             ]
    end

    test "an event task's timer, counter and one-shot warnings name each element" do
      m = program(@plant, [seal()], "m")

      {:ok, config} =
        Logex.Configuration.compile(
          "c",
          "var_global g bool\nvar_global trip bool\ntask t single trip priority 1\nprogram m1 m with t\nm1.go g\nm1.k 1\n",
          %{"m" => m}
        )

      assert Enum.map(config.warnings, & &1.message) == [
               "`m1` runs under the event task `t`, and `m` runs the timer `lane_t[1]` on its " <>
                 "line 7: a ton times across the task's runs, and one whose rung is true on two " <>
                 "runs in a row counts the whole time between them",
               "`m1` runs under the event task `t`, and `m` runs the timer `lanes[1].t` on line " <>
                 "6 of block `seal`: a ton times across the task's runs, and one whose rung is " <>
                 "true on two runs in a row counts the whole time between them",
               "`m1` runs under the event task `t`, and `m` runs the counter `lane_c[0]` on its " <>
                 "line 8: a counter sees its rung only at the task's runs, so a pulse between two " <>
                 "runs is never counted, and a rung that is the task's trigger is true at every " <>
                 "run and never counts",
               "`m1` runs under the event task `t`, and `m` runs an `ons` on line 8 of block " <>
                 "`seal`, whose storage bit is `lanes[1].e`: an ons sees its rung only at the " <>
                 "task's runs, so a pulse between two runs never fires it, and a rung that is " <>
                 "the task's trigger is true at every run and never fires it",
               # Decision 638 (RV-34): the program type's own warnings, after the
               # configuration's, each naming it.
               "program type `m`: `lane_t` is an array of 2 tons, but no `ton` runs " <>
                 "`lane_t[0]`: it never times",
               "program type `m`: `lane_c` is an array of 2 ctus, but no `ctu` runs " <>
                 "`lane_c[1]`: it never counts",
               "program type `m`: `lanes` is an array of 2 instances of `seal`, but no `cal` " <>
                 "runs `lanes[0]`: it never runs, and its members stay at their initial values",
               "program type `m`: `q` is already written by the `cal` on line 9: the last one " <>
                 "in the scan decides it"
             ]
    end

    test "`get/2` names a member of an element, `m1.lane_t[1].acc`, and never an element or its array whole" do
      m = program(@plant, [seal()], "m")

      {:ok, config} =
        Logex.Configuration.compile(
          "c",
          "var_global g bool 1\ntask t interval 10 priority 1\nprogram m1 m with t\nm1.go g\nm1.k 1\n",
          %{"m" => m}
        )

      runtime = Runtime.start(config)
      {runtime, _, _} = Runtime.cycle(runtime, 0, %{})
      {runtime, _, _} = Runtime.cycle(runtime, 10, %{})
      assert Runtime.get(runtime, "m1.lane_t[1].acc") == {:ok, 10}
      assert Runtime.get(runtime, "m1.lane_t[01].pre") == {:ok, 20}
      assert Runtime.get(runtime, "m1.lanes[1].q") == {:ok, 0}
      assert Runtime.get(runtime, "m1.lane_c[0].pv") == {:ok, 2}

      for {path, reason} <- [
            {"m1.lane_t",
             "`m1.lane_t` is an array of 2 tons: an access path names a member of one of its " <>
               "elements, as in `m1.lane_t[0].acc`"},
            {"m1.lane_t[1]",
             "`m1.lane_t[1]` is a ton: an access path names one of its members, as in " <>
               "`m1.lane_t[1].acc`"},
            {"m1.lane_t[2].acc",
             "`m1.lane_t[2]`'s subscript `2` is outside 0 to 1: `m1.lane_t` is an array of 2 tons"},
            {"m1.lane_t[k].acc",
             "`m1.lane_t[k]`'s subscript `k` is a tag's name: an access path names an element by " <>
               "literal subscripts, as in `m1.lane_t[0]`"},
            {"m1.lane_t[1].last",
             "`m1.lane_t[1].last` is internal to `m1.lane_t[1]`: an access path reads only its " <>
               "public members, `pre`, `acc`, `dn`, `tt` and `en`"},
            {"m1.lanes[1].t",
             "`m1.lanes[1].t` is a `var` of `seal`, hidden outside it: an access path reads only " <>
               "its public members, `s` and `q`"}
          ] do
        assert Runtime.get(runtime, path) == {:error, reason}
      end
    end
  end

  describe "growth, in reductions" do
    # Counted in a process of its own with a heap the collector never visits, so that no
    # collection's work is in a count: a scan's reductions for each rung, the difference of
    # 200 rungs and 100 over 100, the same from run to run but for the hundredths a map of
    # more than 32 keys or the VM's own state moves (`CONTRIBUTING.md`, "A count moves with
    # the VM's own state").
    defp per_rung(head, rung) do
      cost = fn n ->
        source = head.(n) <> Enum.map_join(1..n, "\n", rung)
        {:ok, p} = Logex.compile(source, name: "p", types: [cost_seal()])
        state = Runtime.instance(p)
        inputs = for {k, %{section: :var_input}} <- p.tags, into: %{}, do: {k, 1}
        parent = self()

        {_pid, ref} =
          :erlang.spawn_opt(
            fn ->
              {:reductions, before} = Process.info(self(), :reductions)
              Runtime.call(p, state, inputs, %Scan{now: 0, first: true})
              {:reductions, later} = Process.info(self(), :reductions)
              send(parent, {:reductions, later - before})
            end,
            [:monitor, min_heap_size: 8_000_000]
          )

        assert_receive {:reductions, r}, 10_000
        assert_receive {:DOWN, ^ref, :process, _, :normal}, 10_000
        r
      end

      # Measured once to warm what the first scan of each loads, and then counted.
      _warm = cost.(10)
      (cost.(200) - cost.(100)) / 100
    end

    defp cost_seal do
      {:ok, seal} =
        Logex.compile(
          "function_block seal\nvar_input s bool\nvar_output q bool\nvar t ton\n" <>
            "xic s ton t 10\nxic t.dn ote q",
          name: "seal"
        )

      seal
    end

    defp scalars(kind),
      do: fn n ->
        "var_input a bool\nvar_input k dint\nvar_output q bool\nvar_output d dint\n" <>
          Enum.map_join(1..n, "\n", &"var t#{&1} #{kind}") <> "\n"
      end

    defp arrayed(kind),
      do: fn n ->
        "var_input a bool\nvar_input k dint\nvar_output q bool\nvar_output d dint\n" <>
          "var t #{kind}[#{n}]\n"
      end

    # Both kinds declared, so that a rung of scalar instances and one of elements are counted
    # over one table: 200 of each kind and an array of 200 of it.
    defp declared(kind),
      do: fn _n ->
        "var_input a bool\nvar_input k dint\nvar_input i int\nvar off bool\n" <>
          "var_output q bool\nvar_output d dint\n" <>
          Enum.map_join(1..200, "\n", &"var t#{&1} #{kind}") <> "\nvar t #{kind}[200]\n"
      end

    # A program with no array of instances scans as it did before M5-14 (`aa41f4d`): an
    # element's clauses are told by their heads, so a scalar instance's run, read and write
    # pay nothing for elements, and an instruction on a member of an element a tag
    # subscripts is caught where none other is. Since decision 357 each scalar rung is held
    # against the same rung on a literal element, measured in the same run over one table
    # holding both, where the exact figures it took at `aa41f4d` were pinned (112.01 to
    # 343.01 a rung): a scalar costs what an element does but what each measured apart,
    # a reduction for a scalar member's or timer's `Map.get/3` where an element's is
    # `elem/2` of its array, and one to four less where an element's run puts it back in its
    # array. A scalar told from an element by a call costs a reduction a read or write more,
    # and a reduction more for a call both rungs of a pair make moves both. The catch is held
    # as `tag_bit_test.exs` holds it: on a de-energised rung no operand is read, so a contact
    # on a scalar's member costs one reduction less than one on an element a tag subscripts.
    # Each bound leaves half a reduction a rung for the hundredths by which a rung's count
    # moves as the bigger program's maps grow.
    test "a program of none scans as it did before M5-14" do
      for {kind, scalar, element, apart} <- [
            {"ton", &"xic a ton t#{&1} 100", &"xic a ton t[#{&1 - 1}] 100", 1},
            {"ton_ltime", &"xic a ton t#{&1} 100", &"xic a ton t[#{&1 - 1}] 100", 1},
            {"tp", &"xic a tp t#{&1} 100", &"xic a tp t[#{&1 - 1}] 100", 0},
            {"ctu", &"xic a ctu t#{&1} 5", &"xic a ctu t[#{&1 - 1}] 5", -1},
            {"ctud", &"xic a ctu t#{&1} 5\nxic a ctd t#{&1} 5",
             &"xic a ctu t[#{&1 - 1}] 5\nxic a ctd t[#{&1 - 1}] 5", -2},
            {"seal", &"cal t#{&1} a q", &"cal t[#{&1 - 1}] a q", -4},
            {"ton", &"xic t#{&1}.dn ote q", &"xic t[#{&1 - 1}].dn ote q", 1},
            {"ctu", &"move t#{&1}.cv d", &"move t[#{&1 - 1}].cv d", 1}
          ] do
        {s, e} = {per_rung(declared(kind), scalar), per_rung(declared(kind), element)}

        assert s <= e + apart + 0.5,
               "#{kind}: `#{scalar.(1)}` took #{s} a rung, `#{element.(1)}` #{e}"
      end

      plain = per_rung(declared("ton"), &"xic off xic t#{&1}.dn ote q")
      caught = per_rung(declared("ton"), fn _ -> "xic off xic t[i].dn ote q" end)

      assert plain <= caught - 0.5,
             "a scalar's member took #{plain} a rung, as caught as #{caught}"
    end

    # Measured: each element costs its instruction's run and some 9 to 14 reductions more
    # than a scalar instance of its type, its read from its array's tuple and its write back,
    # and the state's check of the array, one element's map a rung; a member through a tag
    # subscript 5 more than a literal one, the subscript's read, its check and the
    # instruction's catch, held at those 5, which the read measured exactly, until RV-7's
    # review, and since then with half a reduction a rung for the hundredths a rung's count
    # moves, decision 357's allowance. The subscript's read is a read the literal element
    # does not make, and an element's run reads its element from its array and writes it
    # back, reads and writes a scalar's run does not make, so a read or a write made dearer
    # moves these bounds.
    test "an element runs in a bounded few reductions more than a scalar instance of its type, linear in the elements" do
      for {kind, scalar_rung, element_rung} <- [
            {"ton", &"xic a ton t#{&1} 100", &"xic a ton t[#{&1 - 1}] 100"},
            {"ton_ltime", &"xic a ton t#{&1} 100", &"xic a ton t[#{&1 - 1}] 100"},
            {"tp", &"xic a tp t#{&1} 100", &"xic a tp t[#{&1 - 1}] 100"},
            {"ctu", &"xic a ctu t#{&1} 5", &"xic a ctu t[#{&1 - 1}] 5"},
            {"ctud", &"xic a ctu t#{&1} 5\nxic a ctd t#{&1} 5",
             &"xic a ctu t[#{&1 - 1}] 5\nxic a ctd t[#{&1 - 1}] 5"},
            {"seal", &"cal t#{&1} a q", &"cal t[#{&1 - 1}] a q"},
            {"ton", &"xic t#{&1}.dn ote q", &"xic t[#{&1 - 1}].dn ote q"},
            {"ctu", &"move t#{&1}.cv d", &"move t[#{&1 - 1}].cv d"}
          ] do
        scalar = per_rung(scalars(kind), scalar_rung)
        element = per_rung(arrayed(kind), element_rung)
        assert element <= scalar + 15, "#{element_rung.(1)}: #{element} against #{scalar}"
      end

      literal = per_rung(arrayed("ton"), &"xic t[#{&1 - 1}].dn ote q")
      tagged = per_rung(arrayed("ton"), fn _ -> "xic t[k].dn ote q" end)
      assert tagged <= literal + 5 + 0.5, "#{tagged} against #{literal}"
      write = per_rung(arrayed("ctu"), &"move d t[#{&1 - 1}].pv")
      tagged_write = per_rung(arrayed("ctu"), fn _ -> "move d t[k].pv" end)
      assert tagged_write <= write + 5 + 0.5, "#{tagged_write} against #{write}"
    end
  end

  describe "a scan's check and an edit's switch, in reductions (decision 352)" do
    # Counted in a process of its own whose heap no collection visits, the least of three.
    defp counted(step) do
      parent = self()

      for _ <- 1..3 do
        {_pid, ref} =
          :erlang.spawn_opt(
            fn ->
              {:reductions, before} = Process.info(self(), :reductions)
              step.()
              {:reductions, later} = Process.info(self(), :reductions)
              send(parent, {:counted, later - before})
            end,
            [:monitor, min_heap_size: 8_000_000]
          )

        assert_receive {:counted, r}, 60_000
        assert_receive {:DOWN, ^ref, :process, _, :normal}, 60_000
        r
      end
      |> Enum.min()
    end

    # RV-6 (decision 352): the check of a state handed in, which a cycle makes as each scan
    # takes an instance (decision 174), built each element's name, `t[3]`, for a message it
    # would give only were the element outside its type, so that an element of an array of
    # timers cost some 67 reductions against a scalar timer's 57; it builds one only for a
    # message, and an element now costs 49, 8 less, held so, half a reduction an element
    # the allowance (decision 357). Each the difference of 600 and 300 over 300.
    test "the check of a state builds no element's name where every element fits" do
      checked = fn declared ->
        cost = fn n ->
          p = program("var_input a bool\nvar_output q bool\n" <> declared.(n) <> "xic a ote q")
          state = Runtime.instance(p)
          counted(fn -> Runtime.call(p, state, %{"a" => 1}, %Scan{now: 0, first: true}) end)
        end

        (cost.(600) - cost.(300)) / 300
      end

      array = checked.(&"var t ton[#{&1}]\n")
      scalars = checked.(fn n -> Enum.map_join(0..(n - 1), "", &"var t#{&1} ton\n") end)
      assert array <= scalars - 8 + 0.5, "#{array} an element against #{scalars} a scalar"
    end

    # A configuration edit whose candidate changes every timer's preset, over `n` timers
    # declared by `declared` and each run by `rung`: each switch's reductions a timer, the
    # difference of 600 and 300 over 300.
    defp switched(declared, rung) do
      cost = fn n ->
        source = fn pre ->
          "var_input in bool\n" <>
            declared.(n) <> Enum.map_join(0..(n - 1), "\n", &rung.(&1, pre))
        end

        text =
          "task fast interval 100 priority 1\nvar_global x bool at panel.i.0\n" <>
            "program a1 big with fast\n  a1.in x\n"

        {:ok, running} =
          Configuration.compile("plant", text, %{"big" => program(source.(100), [], "big")})

        {:ok, candidate} =
          Configuration.compile("plant", text, %{"big" => program(source.(200), [], "big")})

        {runtime, _, _} = Runtime.cycle(Runtime.start(running), 100, %{"x" => 1})
        {:ok, edit, _} = Configuration.Edit.accept(runtime, candidate)
        {tested, after_test, _} = Configuration.Edit.test(edit, runtime)

        {counted(fn -> Configuration.Edit.test(edit, runtime) end),
         counted(fn -> Configuration.Edit.untest(tested, after_test) end)}
      end

      {{test_300, untest_300}, {test_600, untest_600}} = {cost.(300), cost.(600)}
      {(test_600 - test_300) / 300, (untest_600 - untest_300) / 300}
    end

    # RV-6 (decision 352): a switch read each element it moves by its name, `t[3]`, through
    # the lexer and three times a timer, so that over an array of timers it cost some 197
    # reductions a timer at the first test and 181 at an untest, against 136 and 120 over as
    # many scalar timers; it reads each element's name once, with no lexer for a name logex
    # spelled (Logex.Name.spelled/1), and moves an array's elements in a map beside it
    # (M5-14's review), so that over the array it now costs 100 and 95 against 122 and 118
    # over the scalars, 22 and 23 less: held so, half a reduction a timer the allowance
    # (decision 357), so that a read of the element's name more a timer, some 20, is seen.
    test "a switch over an array of timers costs no more a timer than over scalar timers" do
      {test_array, untest_array} =
        switched(&"var t ton[#{&1}]\n", &"xic in ton t[#{&1}] #{&2}")

      {test_scalars, untest_scalars} =
        switched(
          fn n -> Enum.map_join(0..(n - 1), "", &"var t#{&1} ton\n") end,
          &"xic in ton t#{&1} #{&2}"
        )

      assert test_array <= test_scalars - 22 + 0.5,
             "a test: #{test_array} a timer of an array against #{test_scalars} of scalars"

      assert untest_array <= untest_scalars - 23 + 0.5,
             "an untest: #{untest_array} a timer of an array against #{untest_scalars} of scalars"
    end
  end

  describe "the code" do
    # CLAUDE.md: multiple function clauses, not conditionals. M5-14 brought seven `case`
    # expressions into `lib/`, which its review found; the three this test names are older,
    # the parser's, and no new one joins them unseen. Since RV-34 (decision 596, DOC-1's
    # close) each is found in its file's syntax tree, as `clauses_test.exs` finds them, so
    # that an example in a moduledoc, the runner's, which a reading of lines took for code,
    # is none, and a conditional written inline, `if(x, do: 1)`, is one.
    # Decision 655: a `with` and a `&&` are conditionals too, as `clauses_test.exs` has it.
    test "lib/ holds no conditional but the parser's three `case`s" do
      found =
        for path <- Path.wildcard("lib/**/*.ex"),
            {kind, line} <- conditionals(Code.string_to_quoted!(File.read!(path))),
            do: {path, kind, line}

      assert Enum.map(found, &Tuple.delete_at(&1, 2)) |> Enum.sort() ==
               List.duplicate({"lib/logex/parser.ex", :case}, 3)
    end

    test "the reading finds a conditional inline and none in a string or a moduledoc" do
      source = ~S'''
      defmodule M do
        @moduledoc """
            case x do
              _ -> 1
            end
        """
        def f(x), do: if(x, do: "case x do")
        def g(x), do: Kernel.unless(x, do: 1)
        def h(x), do: with({:ok, y} <- x, do: y)
        def i(x), do: x && 1
        def j(x), do: Kernel.&&(x, 1)
        def k(x), do: x || "x && y"
        def l(x), do: Kernel.SpecialForms.cond(do: (true -> x))
      end
      '''

      assert conditionals(Code.string_to_quoted!(source)) == [
               {:if, 7},
               {:unless, 8},
               {:with, 9},
               {:&&, 10},
               {:&&, 11},
               {:cond, 13}
             ]
    end
  end

  @conditionals [:case, :cond, :if, :unless, :with, :&&]

  # Each `case`, `cond`, `if`, `unless`, `with` and `&&` of a syntax tree, written bare or through
  # `Kernel`, with its line, in the order the tree holds them.
  defp conditionals(ast) do
    {_ast, found} = Macro.prewalk(ast, [], &conditional/2)
    Enum.reverse(found)
  end

  defp conditional({kind, meta, args} = node, found)
       when kind in @conditionals and is_list(args),
       do: {node, [{kind, meta[:line]} | found]}

  defp conditional({{:., _, [{:__aliases__, _, parts}, kind]}, meta, _args} = node, found)
       when parts in [[:Kernel], [:Kernel, :SpecialForms]] and kind in @conditionals,
       do: {node, [{kind, meta[:line]} | found]}

  defp conditional(node, found), do: {node, found}

  describe "growth, in the words a step allocates" do
    # M5-14's review: an edit that moved each element by a put into its array's tuple copied
    # the array once an element, quadratic in wall time, while the reductions, which count
    # a tuple's copy as about one, grew linearly, so no reduction count could see it. A
    # step's allocation can: counted here as the words its process's heap gains while the
    # step runs, in a process given a heap the collector never visits during it, which the
    # count checks, so each count is the same on every run. Its data are built first, and
    # collected, in that process.
    defp allocated(prepare, step) do
      parent = self()

      {pid, ref} =
        :erlang.spawn_opt(
          fn ->
            arguments = prepare.()
            :erlang.garbage_collect()
            send(parent, {:ready, self()})
            assert_receive :go, 60_000
            result = step.(arguments)
            send(parent, {:done, self()})
            assert_receive :stop, 60_000
            exit({:ok, :erlang.phash2(result)})
          end,
          [:monitor, min_heap_size: 6_000_000]
        )

      assert_receive {:ready, ^pid}, 60_000
      before = heap(pid)
      send(pid, :go)
      assert_receive {:done, ^pid}, 60_000
      later = heap(pid)
      send(pid, :stop)
      assert_receive {:DOWN, ^ref, :process, ^pid, {:ok, _hash}}, 60_000
      # No collection came during the step, so the heap's growth is what it allocated.
      assert elem(later, 1) == elem(before, 1), "collected during the step"
      elem(later, 0) - elem(before, 0)
    end

    defp heap(pid) do
      {:garbage_collection_info, info} = Process.info(pid, :garbage_collection_info)
      {:garbage_collection, gc} = Process.info(pid, :garbage_collection)
      {info[:heap_size], {gc[:minor_gcs], info[:heap_block_size]}}
    end

    # A user block holding an array of user blocks' instances, one instance of it.
    defp edited("rack", n) do
      {:ok, rack} =
        Logex.compile("function_block rack\nvar_output q bool\nvar l seal[#{n}]\nxic q ote q",
          name: "rack",
          types: [seal()]
        )

      head = "var_input go bool\nvar_output q bool\nvar r rack\n"
      running = program(head <> "xic go ote q", [rack])
      candidate = program(head <> "xio go ote q", [rack])
      {running, candidate}
    end

    defp edited(kind, n) do
      head = "var_input go bool\nvar_output q bool\nvar t #{kind}[#{n}]\n"
      running = program(head <> "xic go ote q", [seal()])
      candidate = program(head <> "xio go ote q", [seal()])
      {running, candidate}
    end

    # Decision 340's review: an instance a configuration edit brings back from aside
    # resumes each element of its array of timers, the array built again once. Measured
    # at 500 and 2,000 elements, the untest's words grow 4.1 times; with a put into the
    # tuple an element they grow 14.5 times.
    test "bringing an instance back from aside allocates linearly in its array of timers" do
      words =
        for n <- [500, 2000] do
          prepare = fn ->
            line = fn type ->
              "task oiler interval 10 priority 1\nvar_global run bool at panel.i.1\n" <>
                "program c1 #{type} with oiler\n  c1.run run\n"
            end

            other = program("var_input run bool\nvar x bool\n\nxic run ote x\n", [], "other")
            {:ok, candidate} = Configuration.compile("line", line.("other"), %{"other" => other})
            rungs = Enum.map_join(0..(n - 1), "\n", &"xic run rto lube[#{&1}] 100000")

            conveyor =
              program("var_input run bool\nvar lube rto[#{n}]\n\n" <> rungs, [], "conveyor")

            {:ok, original} =
              Configuration.compile("line", line.("conveyor"), %{"conveyor" => conveyor})

            {runtime, _, _} = Runtime.cycle(Runtime.start(original), 0, %{"run" => 1})
            {runtime, _, _} = Runtime.cycle(runtime, 10, %{"run" => 1})
            {:ok, edit, _} = Configuration.Edit.accept(runtime, candidate)
            {edit, runtime, _} = Configuration.Edit.test(edit, runtime)
            {runtime, _, _} = Runtime.cycle(runtime, 10, %{})
            {edit, runtime}
          end

          allocated(prepare, fn {edit, runtime} ->
            {_edit, _runtime, report} = Configuration.Edit.untest(edit, runtime)
            ^n = length(for {:resumed, _, 10} <- report, do: 1)
          end)
        end

      [small, large] = words
      assert large < 6 * small, "untest: #{large} words at 2000, #{small} at 500"
    end

    # RV-6 (decision 352): a scan that runs each element of an array of instances, rung by
    # rung, put each into the array's tuple, a copy of the whole array a rung, quadratic in
    # wall time, `ton[16000]` scanned in 1.8 s against 54 ms for as many scalar timers
    # (a2-compiler1-6, b4-edit-5). Measured at 1,000 and 4,000 elements, an array of timers,
    # of a user block's instances and of timers in two dimensions, `ton[2,n/2]`: the words
    # grow 4.2 to 4.3 times, as the elements do; with a put into the tuple an element they
    # grew 15.0, 13.3 and 13.5 times. Since RV-6's review also a member of each element
    # written through a tag subscript, `move 7 t[i].pre`, whose put into the tuple the
    # write of a small array's member still makes (Logex.Runtime's write/3, its `@small`
    # guard), and which a guard that let a large array through too made quadratic again.
    test "a scan of every element of a large array of instances allocates linearly in its elements" do
      for {kind, head, rung} <- [
            {"ton", &"var t ton[#{&1}]\n", fn i, _n -> "xic a ton t[#{i}] 10" end},
            {"seal", &"var_output q bool\nvar t seal[#{&1}]\n",
             fn i, _n -> "cal t[#{i}] a q" end},
            {"grid", &"var t ton[2,#{div(&1, 2)}]\n",
             fn i, n -> "xic a ton t[#{div(i, div(n, 2))},#{rem(i, div(n, 2))}] 10" end},
            {"member", &"var i int\nvar t ton[#{&1}]\n",
             fn i, _n -> "xic a move #{i} i\nxic a move 7 t[i].pre" end}
          ] do
        words =
          for n <- [1000, 4000] do
            p =
              program(
                "var_input a bool\n" <> head.(n) <> Enum.map_join(0..(n - 1), "\n", &rung.(&1, n)),
                [seal()]
              )

            prepare = fn -> elem(run(p, [{0, %{"a" => 1}}]), 1) end

            allocated(prepare, fn state ->
              Runtime.call(p, state, %{"a" => 1}, %Scan{now: 10, first: false})
            end)
          end

        [small, large] = words
        assert large < 5 * small, "#{kind}: #{large} words at 4000, #{small} at 1000"
      end
    end

    # Measured, at 500 and 2,000 elements: each step's words grow some 4.1 times, as the
    # elements do, for an array of timers and of a user block's instances; with a put into
    # the tuple an element, accept, test and untest grew 10 to 12 times, and a prune of the
    # blocks' members 11, and of a block holding an array of blocks the same.
    test "accept, test, untest and assemble of an array of instances allocate linearly in its elements" do
      for kind <- ["ton", "seal", "rack"] do
        words =
          for n <- [500, 2000] do
            {running, candidate} = edited(kind, n)

            prepare = fn ->
              state = Runtime.instance(running)
              {:ok, edit, _forecast} = Edit.accept(running, candidate, state)
              {tested, after_test, _report} = Edit.test(edit, state)
              {state, edit, tested, after_test}
            end

            [
              allocated(prepare, fn {state, _, _, _} -> Edit.accept(running, candidate, state) end),
              allocated(prepare, fn {state, edit, _, _} -> Edit.test(edit, state) end),
              allocated(prepare, fn {_, _, tested, state} -> Edit.untest(tested, state) end),
              allocated(prepare, fn {_, _, tested, state} -> Edit.assemble(tested, state) end)
            ]
          end

        for {step, small, large} <- Enum.zip([[:accept, :test, :untest, :assemble] | words]) do
          assert large < 6 * small, "#{kind} #{step}: #{large} words at 2000, #{small} at 500"
        end
      end
    end
  end
end
