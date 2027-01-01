defmodule Logex.TypeTableTest do
  @moduledoc """
  PLAN M5-1: one table of types in `Logex.Declarations` (`docs/organisation.md` §4.12,
  "The types", decisions 144 and 145), with only `bool` and `dint` in it, which every range
  message, article, guard and `fits?/2` in `lib/` reads, and the configuration file's type
  words and did-you-mean. Nothing a program, a configuration, a host or an edit sees
  changes: each message built from the table is pinned here for both types, whole, from
  source or through the entry point a host calls, as it was before the table, but the
  runner's refusal of a force that does not fit, which `force_test.exs` pins for both.
  """
  use ExUnit.Case, async: true

  alias Logex.{Configuration, Declarations, Runtime, Tag}
  alias Logex.Configuration.{Global, Instance, Text}

  @lib Path.expand("../../lib", __DIR__)

  defp messages(source, types \\ []) do
    {:error, diagnostics} = Logex.compile(source, name: "p", types: types)
    Enum.map(diagnostics, & &1.message)
  end

  defp raised(fun) do
    error = assert_raise ArgumentError, fun
    Exception.message(error)
  end

  setup_all do
    {:ok, motor} =
      Logex.compile(
        "var_input run bool\nvar_input sp dint\nvar_output lamp bool\n" <>
          "var_external estop bool\nvar x dint\nxic run xio estop ote lamp\nxic run move sp x",
        name: "motor"
      )

    %{motor: motor}
  end

  defp configured(text, motor) do
    case Configuration.compile("plant", text, %{"motor" => motor}) do
      {:error, diagnostics} -> Enum.map(diagnostics, & &1.message)
      {:ok, configuration} -> {:ok, configuration}
    end
  end

  describe "the table" do
    # M5-3 (decisions 144, 145 and 147): the seven other integer widths, each a row, the
    # ranges restated here from IEC's footnotes c and d, not read from the table, and each
    # row's `widens` Ed 3 Figure 11's "i" cells among the integer types.
    @widths [
      # M5-10 (decision 147): and Figure 11's cells into the reals, `sint int usint uint`
      # into both, `dint udint` into an `lreal` alone.
      {"sint", :signed, 8, "an", ~w(int dint lint real lreal)a},
      {"int", :signed, 16, "an", ~w(dint lint real lreal)a},
      {"dint", :signed, 32, "a", ~w(lint lreal)a},
      {"lint", :signed, 64, "an", []},
      {"usint", :unsigned, 8, "a", ~w(uint udint ulint int dint lint real lreal)a},
      {"uint", :unsigned, 16, "a", ~w(udint ulint dint lint real lreal)a},
      {"udint", :unsigned, 32, "a", ~w(ulint lint lreal)a},
      {"ulint", :unsigned, 64, "a", []},
      # M5-10 (decisions 144 and 150): IEC's two reals, of no integer range, their zero 0.0,
      # a `real` widening into an `lreal`.
      {"real", :real, 32, "a", ~w(lreal)a},
      {"lreal", :real, 64, "an", []},
      # M5-8 (decisions 147 and 155): IEC's four bit strings, each 0..2^N - 1, Figure 11
      # widening each into the wider ones and nothing else into one but a bool.
      {"byte", :bit_string, 8, "a", ~w(word dword lword)a},
      {"word", :bit_string, 16, "a", ~w(dword lword)a},
      {"dword", :bit_string, 32, "a", ~w(lword)a},
      {"lword", :bit_string, 64, "an", []}
    ]

    defp range_of(:real, _n), do: nil
    defp range_of(:signed, n), do: -Integer.pow(2, n - 1)..(Integer.pow(2, n - 1) - 1)
    defp range_of(_unsigned_or_bits, n), do: 0..(Integer.pow(2, n) - 1)

    defp zero_of(:real), do: 0.0
    defp zero_of(_kind), do: 0

    # The review after Milestone 6 (a3-compiler2-12): `kind/1`'s and `is_class/1`'s docs
    # named some of the kinds and classes only.
    test "kind/1's doc names every kind the table holds, and is_class/1's every class" do
      {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(Declarations)

      doc = fn kind, name ->
        for {{^kind, ^name, 1}, _, _, %{"en" => text}, _} <- docs, do: text
      end

      kinds = Enum.uniq(for row <- Declarations.table(), do: row.kind)
      classes = [:any_int, :any_num, :any_real, :any_bitwise, :any_elementary]

      assert kinds == [:boolean, :signed, :unsigned, :real, :bit_string]
      # each a class: `a_class/1` takes a class alone
      assert Enum.all?(classes, &is_binary(Declarations.a_class(&1)))
      [kind_doc] = doc.(:function, :kind)
      [class_doc] = doc.(:macro, :is_class)
      assert Enum.reject(kinds, &(kind_doc =~ "`#{inspect(&1)}`")) == []
      assert Enum.reject(classes, &(class_doc =~ "`#{inspect(&1)}`")) == []
    end

    test "holds bool, the eight integer widths, the two reals and the four bit strings, each a row of the record's columns, in its order" do
      rows =
        for {word, kind, n, article, widens} <- @widths,
            do: %{
              word: word,
              type: String.to_atom(word),
              kind: kind,
              width: n,
              range: range_of(kind, n),
              zero: zero_of(kind),
              article: article,
              widens: widens
            }

      bool = %{
        word: "bool",
        type: :bool,
        kind: :boolean,
        width: 1,
        range: 0..1,
        zero: 0,
        article: "a",
        widens: ~w(byte word dword lword)a
      }

      assert Declarations.table() == [bool | rows]

      types = ~w(bool sint int dint lint usint uint udint ulint real lreal byte word dword lword)a
      assert Declarations.elementary() == types
      assert Declarations.type_words() == Enum.map(types, &Atom.to_string/1)
      assert Declarations.integers() == ~w(sint int dint lint usint uint udint ulint)a
      assert Declarations.reals() == ~w(real lreal)a
      assert Declarations.bit_strings() == ~w(byte word dword lword)a
      assert Declarations.convertible() == Declarations.integers() ++ Declarations.bit_strings()
      assert Enum.map(types, &Declarations.word/1) == Enum.map(types, &Atom.to_string/1)

      assert Enum.map(types, &Declarations.kind/1) ==
               [:boolean | List.duplicate(:signed, 4) ++ List.duplicate(:unsigned, 4)] ++
                 [:real, :real] ++ List.duplicate(:bit_string, 4)

      assert Declarations.range(:dint) == -2_147_483_648..2_147_483_647
      assert Declarations.range(:ulint) == 0..18_446_744_073_709_551_615
      assert Declarations.range(:sint) == -128..127
      assert Declarations.range(:word) == 0..65_535
      assert Declarations.range(:lword) == 0..18_446_744_073_709_551_615

      assert Enum.map(types, &Declarations.zero/1) ==
               List.duplicate(0, 9) ++ [0.0, 0.0] ++ List.duplicate(0, 4)

      assert Enum.map(types, &Declarations.width/1) ==
               [1, 8, 16, 32, 64, 8, 16, 32, 64, 32, 64, 8, 16, 32, 64]
    end

    test "fits?/2 is each row's range, an integer only" do
      for {type, ins, outs} <- [
            {:bool, [0, 1], [-1, 2, 1.0, 0.0, true, false, nil, "1"]},
            {:dint, [-2_147_483_648, 0, 2_147_483_647],
             [-2_147_483_649, 2_147_483_648, 1.0, true, nil, "1"]}
          ] do
        for value <- ins, do: assert(Declarations.fits?(type, value), inspect({type, value}))
        for value <- outs, do: refute(Declarations.fits?(type, value), inspect({type, value}))
      end

      # Every width at its two limits and one past each.
      for {word, kind, n, _article, _widens} <- @widths, kind != :real do
        type = String.to_atom(word)
        first..last//1 = range_of(kind, n)

        for value <- [first, last, div(first + last, 2)],
            do: assert(Declarations.fits?(type, value), inspect({type, value}))

        for value <- [first - 1, last + 1, 1.0, nil],
            do: refute(Declarations.fits?(type, value), inspect({type, value}))
      end
    end

    test "widens?/2 is Figure 11 among the integers, and conversion/2 names each other pair" do
      types = Declarations.elementary()

      for from <- types, to <- types do
        expected = from == to or to in widens_of(from)
        assert Declarations.widens?(from, to) == expected, inspect({from, to})
      end

      # Never signed into unsigned, nor unsigned into a signed type of its own width.
      refute Declarations.widens?(:sint, :usint)
      refute Declarations.widens?(:uint, :int)
      assert Declarations.widens?(:uint, :dint)
      refute Declarations.widens?(:dint, :int)

      assert Declarations.conversion(:dint, :int) == "dint_to_int"
      assert Declarations.conversion(:ulint, :sint) == "ulint_to_sint"
      assert Declarations.conversion(:dint, :dint) == nil
      assert Declarations.conversion(:bool, :dint) == nil
      assert Declarations.conversion(:dint, :bool) == nil

      # M5-8 (decision 148): the 76 bit-string conversions too, and none with a bool.
      assert Declarations.conversion(:word, :int) == "word_to_int"
      assert Declarations.conversion(:int, :word) == "int_to_word"
      assert Declarations.conversion(:byte, :lword) == "byte_to_lword"
      assert Declarations.conversion(:bool, :word) == nil
      assert Declarations.conversion(:word, :bool) == nil
      refute Declarations.widens?(:word, :uint)
      refute Declarations.widens?(:uint, :word)
      assert Declarations.widens?(:bool, :word)
      refute Declarations.widens?(:word, :byte)

      # M5-10 (decision 148): the 34 real conversions too, and none with a bit string.
      assert Declarations.conversion(:real, :int) == "real_to_int"
      assert Declarations.conversion(:udint, :lreal) == "udint_to_lreal"
      assert Declarations.conversion(:real, :lreal) == "real_to_lreal"
      assert Declarations.conversion(:real, :word) == nil
      assert Declarations.conversion(:lword, :lreal) == nil
      assert Declarations.conversion(:real, :bool) == nil

      conversions = for from <- types, to <- types, c = Declarations.conversion(from, to), do: c
      assert length(conversions) == 56 + 76 + 34
      assert Enum.all?(conversions, &Map.has_key?(Logex.Compiler.instructions(), &1))
    end

    defp widens_of(:bool), do: ~w(byte word dword lword)a

    defp widens_of(type) do
      {_word, _kind, _n, _article, widens} =
        Enum.find(@widths, fn {word, _, _, _, _} -> word == Atom.to_string(type) end)

      widens
    end

    test "is_elementary/1 is a guard over the table's types" do
      import Logex.Declarations, only: [is_elementary: 1]

      kept =
        for t <- [
              :bool,
              :dint,
              :int,
              :usint,
              :ulint,
              :real,
              :lreal,
              :clock,
              :float,
              nil,
              "bool",
              %{}
            ],
            is_elementary(t),
            do: t

      assert kept == [:bool, :dint, :int, :usint, :ulint, :real, :lreal]
    end

    test "each message's words come from the row: its article, its values and its width" do
      assert Declarations.a_type(:bool) == "a bool"
      assert Declarations.a_type(:dint) == "a dint"
      assert Declarations.a_type(:clock) == "a clock"
      assert Declarations.a_type(nil) == "a "

      assert Enum.map(Declarations.integers(), &Declarations.a_type/1) ==
               ~w(sint int dint lint usint uint udint ulint)
               |> Enum.zip(~w(an an a an a a a a))
               |> Enum.map(fn {word, article} -> "#{article} #{word}" end)

      assert Declarations.misfit(:bool, "`2`") == "only 0 or 1 fit, found `2`"
      assert Declarations.misfit(:dint, "`2`") == "`2` is outside -2147483648 to 2147483647"
      assert Declarations.misfit(:bool) == "only 0 or 1 fit"
      assert Declarations.misfit(:dint) == "it is outside -2147483648 to 2147483647"
      assert Declarations.misfit(:sint, "`128`") == "`128` is outside -128 to 127"

      assert Declarations.misfit(:lint) ==
               "it is outside -9223372036854775808 to 9223372036854775807"

      assert Declarations.misfit(:usint, "`-1`") == "`-1` is outside 0 to 255"
      assert Declarations.misfit(:uint) == "it is outside 0 to 65535"

      assert Declarations.initial_misfit(:bool, "`2`") ==
               "its initial value must be 0 or 1, found `2`"

      assert Declarations.initial_misfit(:dint, "`2`") ==
               "`2` is outside -2147483648 to 2147483647"

      assert Declarations.initial_misfit(:udint, "`-2`") == "`-2` is outside 0 to 4294967295"
      assert Declarations.values(:bool) == "0 or 1"
      assert Declarations.values(:dint) == "an integer from -2147483648 to 2147483647"
      assert Declarations.values(:ulint) == "an integer from 0 to 18446744073709551615"

      assert Declarations.either(&inspect/1) ==
               ":bool, :sint, :int, :dint, :lint, :usint, :uint, :udint, :ulint, :real, :lreal, :byte, :word, :dword or :lword"
    end

    test "the type words are a declaration's and a configuration file's keywords" do
      words = Declarations.type_words()
      assert length(words) == 15
      assert Enum.all?(words, &(&1 in Declarations.keywords()))
      assert Enum.all?(words, &(&1 in Text.keywords()))

      assert Enum.map(["bool", "Dint", "INT", "uLint"], &Declarations.reserved/1) ==
               List.duplicate(:type, 4)
    end

    test "lib/ holds no [:bool, :dint] guard and no hand-written \"32 bits\" outside the table" do
      files = Path.wildcard(Path.join(@lib, "**/*.ex"))
      assert length(files) > 20

      # Words a message said of a type by hand before the table, each now built from its row.
      by_hand = [
        "32 bits",
        "0 or 1",
        ":bool or :dint",
        "a `bool` or a `dint`",
        "-2147483648 to",
        "is a dint",
        # M5-3: the two "a bool" Logex.Compiler wrote by hand, now `a_type(:bool)`'s.
        ", a bool, which has no bits",
        "in a bool of its own"
      ]

      found =
        for file <- files,
            text = File.read!(file),
            word <-
              Enum.filter(
                ["[:bool, :dint]", "in [:bool", "in [:dint"],
                &String.contains?(text, &1)
              ) ++
                Enum.filter(by_hand, &String.contains?(code(text), &1)),
            do: {Path.basename(file), word}

      assert found == []

      # The dint's limits are the table's: only Logex.Declarations writes the lower one.
      limits =
        for file <- files,
            Path.basename(file) != "declarations.ex",
            String.contains?(File.read!(file), "2_147_483_648"),
            do: Path.basename(file)

      assert limits == []
    end

    # An article before an interpolation, quoted in backticks or not, or joined on with
    # `<>`: none names a type. A section, a kind of configuration element and a one-shot's
    # mnemonic, each said letter by letter, are the articles allowed. A program type's name
    # takes none, as a user block's does not (decision 168): an instance runs `motor`.
    test "lib/ gives a type no article by hand: each `a \#{...}` names a section or a part" do
      allowed = [
        "a \#{tag.section}",
        "a \#{kind(element)}",
        "an `\#{one_shot}",
        "an `\#{word}"
      ]

      found =
        for file <- Path.wildcard(Path.join(@lib, "**/*.ex")),
            [article] <-
              Regex.scan(~r/\ban? `?#\{[^}]*\}/, File.read!(file)) ++
                Regex.scan(~r/"an? " <>/, File.read!(file)),
            article not in allowed,
            do: {Path.basename(file), article}

      assert found == []
    end
  end

  # A file's code, with its docs and comments taken out: they may say what a message gives,
  # as Logex.Declarations' docs say what its builders give.
  defp code(text) do
    text
    |> String.replace(~r/"""\n.*?"""/s, "")
    |> String.split("\n")
    |> Enum.reject(&String.starts_with?(String.trim_leading(&1), "#"))
    |> Enum.join("\n")
  end

  describe "each message built from the table, for both types" do
    test "a declared initial value, from source and from Elixir" do
      # Since M5-13's review `b`, refused for its initial value alone, is declared with
      # none, so its use is no longer told it is undeclared.
      assert messages("var b bool 2\nvar d dint 2147483648\nvar e dint -2147483649\nxic b ote b") ==
               [
                 "`b` is a bool: its initial value must be 0 or 1, found `2`",
                 "`d` is a dint: `2147483648` is outside -2147483648 to 2147483647",
                 "`e` is a dint: `-2147483649` is outside -2147483648 to 2147483647"
               ]

      assert raised(fn -> Tag.new!("b", :bool, :var, 2) end) ==
               "`b` is a bool: its initial value must be 0 or 1, found `2`"

      assert raised(fn -> Tag.new!("d", :dint, :var, 2_147_483_648) end) ==
               "`d` is a dint: `2147483648` is outside -2147483648 to 2147483647"
    end

    # M5-4 (decision 147): an arithmetic instruction computes in its destination's type, so
    # a literal source must fit it.
    test "a literal computed in a dint, a literal moved into each type, and two types met" do
      assert messages("var d dint\nvar b bool\nadd d 2147483648 d\nsub -2147483649 d d") ==
               [
                 "`add` computes in `d`'s type, a dint: `2147483648` is outside -2147483648 " <>
                   "to 2147483647",
                 "`sub` computes in `d`'s type, a dint: `-2147483649` is outside -2147483648 " <>
                   "to 2147483647"
               ]

      assert messages(
               "var b bool\nvar d dint\nvar c bool\nxic c move 2 b\nxic c move 2147483648 d"
             ) ==
               [
                 "`move` writes `2` into `b`, a bool: only 0 or 1 fit",
                 "`move` writes `2147483648` into `d`, a dint: it is outside -2147483648 to 2147483647"
               ]

      # M5-3 (decision 147): `move` writes in its destination's type, and a bool and a dint
      # have no conversion between them.
      assert messages("var d dint\nvar c bool\nxic c move d c\nxic c move c d") == [
               "`move` writes `d`, a dint, into `c`, a bool: a dint does not widen into a " <>
                 "bool, and logex has no conversion between them",
               "`move` writes `c`, a bool, into `d`, a dint: a bool does not widen into a " <>
                 "dint, and logex has no conversion between them"
             ]

      # M5-8 (decision 155): `d.3` is a bit of the dint, a bool, read by a contact.
      assert messages("var d dint\nvar b bool\nxic d.x ote b\nxic d.3 ote b\nxic b ote d") == [
               "`d.x` names a member of `d`, but `d` is a dint (declared on line 1): only an " <>
                 "instance of a function block has members",
               "`ote` writes a bool, but `d` is a dint (declared on line 1)"
             ]
    end

    test "a literal a `cal` gives a formal of each type" do
      {:ok, seal} =
        Logex.compile(
          "function_block seal\nvar_input start bool\nvar_input sp dint\nvar_output run bool\n" <>
            "var x dint\nxic start ote run\nxic start move sp x",
          name: "seal"
        )

      assert messages("var s1 seal\nvar q bool\ncal s1 7 2147483648 q", [seal]) == [
               "operand 1 of `cal s1` is `start` (var_input bool): only 0 or 1 fit, found `7`",
               "operand 2 of `cal s1` is `sp` (var_input dint): `2147483648` is outside -2147483648 to 2147483647"
             ]
    end

    test "a host's input of each type" do
      {:ok, program} =
        Logex.compile(
          "var_input b bool\nvar_input d dint\nvar x dint\nvar_output q bool\nxic b ote q\n" <>
            "xic b move d x",
          name: "p"
        )

      state = Runtime.instance(program)

      assert raised(fn ->
               Runtime.put_inputs(program, state, %{"b" => 2, "d" => 2_147_483_648})
             end) ==
               "input `b` is a bool: only 0 or 1 fit, found 2\n" <>
                 "input `d` is a dint: 2147483648 is outside -2147483648 to 2147483647"

      assert raised(fn -> Runtime.put_inputs(program, state, %{"b" => 1.0, "d" => 1.5}) end) ==
               "input `b` is a bool: only 0 or 1 fit, found 1.0\n" <>
                 "input `d` is a dint: its value must be an integer, found 1.5"

      assert Logex.Program.initial_env(program) == %{"b" => 0, "d" => 0, "q" => 0, "x" => 0}
    end

    test "a global's initial value, a constant connected, a type met and a single", %{
      motor: motor
    } do
      assert configured(
               "var_global estop bool 2\nvar_global x dint 2147483648\nvar_global y dint " <>
                 "-2147483649\nprogram m1 motor\nm1.run estop\nm1.sp y",
               motor
             ) == [
               "`estop` is a bool: its initial value must be 0 or 1, found `2`",
               "`x` is a dint: `2147483648` is outside -2147483648 to 2147483647",
               "`y` is a dint: `-2147483649` is outside -2147483648 to 2147483647"
             ]

      assert configured(
               "var_global estop bool\nprogram m1 motor\nm1.run 2\nm1.sp 2147483648",
               motor
             ) == [
               "`m1.run` is a bool: only 0 or 1 fit, found `2`",
               "`m1.sp` is a dint: `2147483648` is outside -2147483648 to 2147483647"
             ]

      assert configured(
               "var_global estop bool\nvar_global n dint\nvar_global b bool\nprogram m1 motor\n" <>
                 "m1.run n\nm1.sp b",
               motor
             ) == [
               "`m1.run` is a bool, but `n` is a dint (line 2)",
               "`m1.sp` is a dint, but `b` is a bool (line 3)"
             ]

      assert configured("var_global estop dint\nprogram m1 motor\nm1.run 0\nm1.sp 0", motor) == [
               "`motor` declares `var_external estop bool` on its line 4, but `estop` is a dint " <>
                 "(line 1)"
             ]

      assert configured(
               "var_global estop bool\nvar_global n dint\ntask trip single n priority 1\n" <>
                 "program m1 motor with trip\nm1.run 0\nm1.sp 0",
               motor
             ) == ["the single of `trip`, `n`, is a dint (line 2): a single is a bool global"]

      assert Enum.map(
               [%Global{name: "a", type: :bool}, %Global{name: "a", type: :dint}],
               &Configuration.initial/1
             ) == [0, 0]
    end

    # `lamp` is a coil's, which writes its bool into the whole instance, a line more.
    defp coil_on("lamp"),
      do:
        "\n`motor`'s `ote` on line 6 writes a bool into `lamp`, an rto, which is no bool, " <>
          "integer or bit-string type: `motor` was edited by hand after it compiled"

    defp coil_on(_read), do: ""

    # Decision 169: no text declares a var_input or var_output that holds an instance, so a
    # program edited by hand to hold one is the host's mistake, one ArgumentError at the
    # check, never a diagnostic, connected or not, whatever it is connected to.
    test "a var_input or var_output a hand-edited program makes an instance is the host's",
         %{motor: motor} do
      rto = &%{&1 | type: Logex.FbType.rto()}
      seal = &%{&1 | type: {:block, "seal"}}

      for {member, to} <- [{"run", "g"}, {"run", 0}, {"run", "zz"}, {"lamp", "g"}, {"lamp", "zz"}] do
        edited = %{motor | tags: Map.update!(motor.tags, member, rto)}

        assert raised(fn -> Configuration.check(plant(edited, member, to)) end) ==
                 "`motor`'s #{section(member)} `#{member}` holds an rto, which no text " <>
                   "declares: an instance is the program's own, declared with `var`, so " <>
                   "`motor` was edited by hand after it compiled" <> coil_on(member)
      end

      both = %{motor | tags: motor.tags |> Map.update!("run", rto) |> Map.update!("lamp", seal)}

      for check <- [
            &Configuration.check/1,
            &Logex.Runtime.start/1,
            &Configuration.new!(
              Map.to_list(
                Map.take(
                  %{&1 | programs: [both]},
                  ~w(name programs tasks globals instances connections)a
                )
              )
            )
          ] do
        assert raised(fn -> check.(plant(both, "run", "g")) end) =~
                 ~r/\A`motor`'s var_output `lamp` holds an instance of `seal`, which no text declares: .*\n`motor`'s var_input `run` holds an rto, which no text declares: .*hand after it compiled\n`motor`'s `ote` on line 6 writes a bool into `lamp`, an instance of `seal`, which is no bool, integer or bit-string type: .*hand after it compiled\z/
      end

      # From a configuration file's text against the programs given as data too.
      edited = %{motor | tags: Map.update!(motor.tags, "run", rto)}

      assert raised(fn ->
               Configuration.compile(
                 "plant",
                 "var_global estop bool\nvar_global g bool\nprogram m1 motor\nm1.run g\nm1.sp 0\n",
                 %{"motor" => edited}
               )
             end) =~ ~r/\A`motor`'s var_input `run` holds an rto, which no text declares/

      # Unconnected, it is refused all the same.
      edited = %{motor | tags: Map.update!(motor.tags, "lamp", rto)}

      assert raised(fn -> Configuration.check(%{plant(edited, "run", 0) | connections: []}) end) =~
               "`motor`'s var_output `lamp` holds an rto"
    end

    defp section("run"), do: "var_input"
    defp section("lamp"), do: "var_output"

    defp plant(motor, member, to) do
      %Configuration{
        name: "plant",
        programs: %{"motor" => motor},
        globals: [%Global{name: "estop", type: :bool}, %Global{name: "g", type: :bool}],
        instances: [%Instance{name: "m1", type: "motor"}],
        connections:
          Enum.uniq_by(
            [
              %Configuration.Connection{instance: "m1", member: member, to: to},
              %Configuration.Connection{instance: "m1", member: "run", to: 0},
              %Configuration.Connection{instance: "m1", member: "sp", to: 0}
            ],
            & &1.member
          )
      }
    end

    test "a configuration's type words, its did-you-mean, its printing and the host's type", %{
      motor: motor
    } do
      assert configured("var_global estop boo\nvar_global t ton\n", motor) == [
               "unknown type `boo`: a global's type is `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, `lreal`, `byte`, `word`, `dword` or `lword` — did you mean `bool`?",
               "`t` cannot be a `ton`: a global's type is `bool`, `sint`, `int`, `dint`, `lint`, `usint`, `uint`, `udint`, `ulint`, `real`, `lreal`, `byte`, `word`, `dword` or `lword`, and a ton is declared " <>
                 "inside a program, as in `var t ton`",
               "this configuration declares no `program`: it would run nothing"
             ]

      assert Text.print([%Global{name: "e", type: :bool}, %Global{name: "n", type: :dint}]) ==
               "var_global e bool\nvar_global n dint\n"

      assert raised(fn -> Text.entries!([%Global{name: "e", type: :float}]) end) ==
               "not an entry a configuration file can say: a global's type is :bool, :sint, :int, :dint, :lint, :usint, :uint, :udint, :ulint, :real, :lreal, :byte, :word, :dword or :lword, or an array of one, as in `{:array, :int, [8]}`, " <>
                 "got: %Logex.Configuration.Global{name: \"e\", type: :float, initial: nil, at: nil, " <>
                 "line: nil, retain: nil}"

      assert raised(fn ->
               Configuration.new!(
                 name: "plant",
                 programs: [motor],
                 globals: [%Global{name: "estop", type: :float}],
                 instances: [%Instance{name: "m1", type: "motor"}]
               )
             end) =~
               "global `estop` has type :float: a global is :bool, :sint, :int, :dint, :lint, :usint, :uint, :udint, :ulint, :real, :lreal, :byte, :word, :dword or :lword, or an array of one of them, as in `{:array, :int, [8]}`, its sizes a list of one integer a dimension\n"
    end

    test "an edit's type change and a path too deep, each type named with its article", %{
      motor: motor
    } do
      {:ok, was} = Logex.compile("var_input b bool\nvar q bool\nxic b ote q", name: "p")
      {:ok, now} = Logex.compile("var_input b dint\nvar q bool\nxic q ote q", name: "p")

      assert {:error, [%{message: message}]} =
               Logex.Edit.accept(was, now, Runtime.instance(was))

      assert message ==
               "`b` is a bool in the running program and a dint in the candidate: a tag's type " <>
                 "changes only with a restart"

      {:ok, before} =
        Configuration.compile(
          "plant",
          "var_global estop bool\nvar_global n dint\nprogram m1 motor\nm1.run 0\nm1.sp 0",
          %{"motor" => motor}
        )

      {:ok, after_edit} =
        Configuration.compile(
          "plant",
          "var_global estop bool\nvar_global n bool\nprogram m1 motor\nm1.run 0\nm1.sp 0",
          %{"motor" => motor}
        )

      runtime = Runtime.start(before)

      assert {:error, [%{message: message}]} = Configuration.Edit.accept(runtime, after_edit)

      assert message ==
               "`n` is a dint global in the running configuration and a bool in the candidate: " <>
                 "a global's type changes only with a restart"

      assert Runtime.get(runtime, "estop.x") ==
               {:error, "`estop.x` goes too deep: `estop` is a bool global, which has no members"}

      assert Runtime.get(runtime, "n.x") ==
               {:error, "`n.x` goes too deep: `n` is a dint global, which has no members"}

      assert Runtime.get(runtime, "m1.run.x") ==
               {:error, "`m1.run.x` goes too deep: `m1.run` is a bool, which has no members"}

      assert Runtime.get(runtime, "m1.sp.x") ==
               {:error, "`m1.sp.x` goes too deep: `m1.sp` is a dint, which has no members"}
    end
  end
end
