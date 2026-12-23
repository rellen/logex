Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest do
  @moduledoc """
  M1-5's contract, over seeded random programs and random host calls. A mistake in the
  source is a returned diagnostic; a mistake by the host is an `ArgumentError` whose
  message is one of the documented kinds; a call without one is accepted; and nothing else
  ever escapes. The seed is fixed, so a failure reproduces.

  A property pins only what its generator reaches, so each test asserts its reach: every
  stage's diagnostics, and every kind of refusal a host can cause.

  M1-6: the programs hold timers, one-shots, members and comparisons. Every accepted scan
  is checked against an oracle for `ton` and `ons`, and every accepted call is made twice
  and must give the same result, since the runtime is a pure function of its arguments.
  A timer's invariants hold right after its `ton` runs, and a member written below the
  `ton` takes effect at the next scan, so the generated `ton` comes last: at the end of the
  scan the oracle sees the timer as its `ton` left it. The reach assertions cover every
  M1-6 diagnostic and warning, and what a timer and a one-shot do.

  The contract walks are these files, one a family of walks, each a module of its own so
  that they run beside one another, and `api_contract_helper.exs` holds what more than
  one of them uses: this one, the compile and runtime walks; `api_contract_edit_test.exs`,
  the online edits; `api_contract_resource_test.exs`, the resources;
  `api_contract_config_edit_test.exs`, a configuration's edits;
  `api_contract_counter_timer_test.exs`, the counters and timers;
  `api_contract_number_test.exs`, the arithmetic and the reals;
  `api_contract_pulse_jump_test.exs`, the pulse coils and forward jumps;
  `api_contract_array_test.exs`, the arrays; `api_contract_retain_test.exs`, the retained
  values; `api_contract_runner_test.exs`, the runner and the store's life;
  `api_contract_type_test.exs`, the cross-type reach; and `api_contract_hold_test.exs`, a
  configuration edit's holds. M3-5's words and mistakes, `jmp` and `lbl` with every
  diagnostic and the warning they bring, are in this module's compile walk.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    operation source
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Diagnostic, Instance, Program, Runtime, Scan, Tag}
  import Logex.ApiContract.Helper

  @bit_widths Logex.ApiContract.Helper.bit_widths()
  @edges Logex.ApiContract.Helper.edges()
  @figure_11 Logex.ApiContract.Helper.figure_11()
  @junk Logex.ApiContract.Helper.junk()
  @refusals Logex.ApiContract.Helper.refusals()
  @width_types Logex.ApiContract.Helper.width_types()
  @widths Logex.ApiContract.Helper.widths()

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  @words ~w(var var_input var_output var_external bool dint xic xio ote otl otu move a b c) ++
           ~w(start stop Motor) ++
           ~w(ton ons eq ne lt gt le ge t1 t1.dn t1.acc t1.pre t1.zz t1.et a.b s1 n d.3) ++
           ~w(jmp lbl jmp lbl done top) ++
           ["(", "|", ")", "0", "1", "7", "1200", "3000000000", "retain", "\n", "\n"]

  # Words that are lex errors: in a soup they end the compile at the lexer.
  @lex_errors ["@", "1bst"]

  # Declaration mistakes a soup of words almost never assembles.
  @declaration_mistakes [
    "var ( xic a ) bool",
    "var d ( xic a )",
    "var e bool ( xic a )",
    "var a bool",
    # M6-1: `var retain r bool` is a valid line since `retain` landed (decision 267), so
    # the line in its place is one the qualifiers still refuse, keeping the draws.
    "var retain non_retain r bool",
    "var bool dint",
    "var f bool 7",
    "var g dint 3000000000",
    "var h bool 1 2",
    "var_input i bool 0",
    "var t2 ton 5",
    "var_output t3 ton",
    "var ton",
    "var t4.x bool"
  ]

  # Rung mistakes, one or more for each diagnostic in @m16_diagnostics, which a soup of
  # words rarely assembles: most need a declared timer, which a soup declares half the time.
  @rung_mistakes [
    "xic a ton t1 5 ton t1 6",
    "ote t1.dn",
    "xic t1.zz ote a",
    "xic a.b ote a",
    "xic d.3 ote a",
    "xic d.32 ote a",
    "move t1.acc.x n",
    "move t1 n",
    "xic a ton t1 n",
    "ton t1 3000000000",
    "ton a 5",
    "eq a n ote a",
    "gt n 18446744073709551616 ote a",
    "xic t9.dn ote a",
    "xic a ton t1 5 ote a",
    "xic a ons s1 ote b\nxio a ons s1",
    "xic panel.i.0 ote a",
    "xic a jmp nowhere",
    "lbl top xic a ote b\nxic b jmp top",
    "lbl here xic a jmp here",
    "xic a lbl inside",
    "xic a jmp done jmp done\nlbl done",
    "xic a jmp done\nlbl done\nlbl Done",
    "lbl done\nlbl done",
    "lbl bool"
  ]

  # M1-6's diagnostics, and since M2-2 a location in a rung, by a fragment of each, that
  # the compile test must reach.
  @m16_diagnostics [
    "is already run by the `ton`",
    "a declaration takes `retain` or `non_retain`, not both",
    "but logic may write only",
    "is not a member of",
    "only an instance of a function block has members",
    "which has bits 0 to",
    "goes too deep",
    "name one of its members",
    "takes its preset as a number",
    "takes a preset of 0 to",
    "`ton` runs a ton or ton_ltime, but",
    "`eq` reads a number or a bit string, but",
    "`gt` reads a number or a bit string: `18446744073709551616`",
    "`t9` is not declared",
    "follows `ton t1` on its path",
    "is already the storage bit of the `ons`",
    "not an initial value on its declaration",
    "an instance is the program's own",
    "needs a tag name before the type `ton`",
    "is a location, written only after `at`",
    "names no label",
    "jumps back, to the rung on line",
    "jumps to its own rung",
    "is not first on its rung",
    "already labels",
    "differ only in case: labels are",
    "is a second `jmp` in this rung",
    "takes a label",
    # Decision 351: a rung that writes nothing, a soup's commonest. One of empty groups
    # alone, which no soup assembles, is `compile_total_test.exs`'s.
    "this rung writes nothing and jumps nowhere"
  ]

  # And its warnings, which only a program that compiles gets.
  @m16_warnings [
    "compares two literals",
    "the storage bit of the `ons`",
    "no `ton` runs it",
    "but no `jmp` names it"
  ]

  # M5-8: IEC's four bit strings, each its N (Ed 3 Table 10 features 18 to 21), in the
  # table's order, restated here: 0 to 2^N - 1, the unsigned integer IEC compares one as.
  @bit_types [:byte, :word, :dword, :lword]

  # What the M1-6 oracle must see a timer and a one-shot do, at least once each.
  @behaviours [:idle, :timing, :done, :clamped, :negative_preset, :fired, :held_first]

  # A third of the time a well-formed program, so the success path and its warnings are
  # reached. Otherwise a soup of words after the declarations, one of them malformed: a soup
  # that lexes and parses reaches validation, and one with a lex-error word ends at the
  # lexer. The compile test asserts that every stage is reached.
  defp source, do: source(:rand.uniform(3))

  defp source(1) do
    inputs = Enum.filter(~w(start stop), fn _ -> :rand.uniform(2) == 1 end)
    bools = inputs ++ ~w(a b c)
    # Half the programs time and one-shot on `go`, a third of those also moving into the
    # timer's members; and a third carry one of the M1-6 warnings' cases. A timed program
    # has the dint input, which it moves into its timer's .pre.
    timed? = :rand.uniform(2) == 1
    dint_input = Enum.filter(["var_input sp dint"], fn _ -> timed? or :rand.uniform(2) == 1 end)
    members? = timed? and :rand.uniform(3) == 1
    warned = if :rand.uniform(3) == 1, do: [pick(warned())], else: []

    # M5-3: half the programs take an input of a random width, moved into a width Figure 11
    # widens it into and converted into another, wrapping where it does not fit.
    widths = Enum.take([width_draw()], min(:rand.uniform(3) - 1, 1))
    # M5-8: and a third take a value of a bit string or an integer type, its bits and a
    # bitwise instruction, a shift by an sint tag and one by a literal; since decision 206
    # of a bool too.
    bits = Enum.take([bits_draw()], min(:rand.uniform(3) - 1, 1) * (:rand.uniform(2) - 1))

    declarations =
      Enum.map(inputs, &"var_input #{&1} bool") ++
        Enum.flat_map(widths, &elem(&1, 0)) ++
        Enum.flat_map(bits, &elem(&1, 0)) ++
        dint_input ++
        Enum.map(~w(a b c), &"#{pick(~w(var var_output))} #{&1} bool") ++
        ["var_output n dint 7"] ++
        if(timed?,
          do: [
            "var_input go bool",
            "var t1 ton",
            "var s1 bool",
            "var_output p bool"
          ],
          else: []
        ) ++
        Enum.flat_map(warned, &elem(&1, 0))

    outputs =
      ["ote #{pick(~w(a b c))}", "otl #{pick(~w(a b c))}", "otu a", "move 5 n", "move 1 b"] ++
        ["( xic a | ) ote c", "eq n 7 ote b", "lt n #{pick([5, 7, 9])} ote c"] ++
        if(timed?, do: ["ge t1.acc #{pick([0, 5, 20])} ote c", "xic t1.dn ote b"], else: [])

    rungs =
      for _ <- 1..:rand.uniform(5) do
        contacts =
          Enum.map_join(1..:rand.uniform(3), " ", fn _ ->
            "#{pick(~w(xic xio))} #{pick(bools)}"
          end)

        "#{contacts} #{pick(outputs)}"
      end

    moves = Enum.map(dint_input, fn _ -> "xic a move sp n" end)

    # A dint input moved into .pre while `go` is off, so while the timer is reset, keeps the
    # exact oracle below true; it may be negative, which times as 0.
    member_moves =
      if(members?, do: ["xic a move #{pick([3, 50])} t1.pre", "xic b move 0 t1.acc"], else: []) ++
        if timed?, do: ["xio go move sp t1.pre"], else: []

    # The one-shot and the timer come last, so the oracle sees them as they left them: a
    # timer's invariants hold right after its `ton` runs. Nothing follows the `ton`.
    timing =
      if timed?,
        do: ["xic go ons s1 ote p", "xic go ton t1 #{pick([0, 10, 25, 5000])}"],
        else: []

    Enum.join(
      declarations ++
        rungs ++
        moves ++
        Enum.flat_map(widths, &elem(&1, 1)) ++
        Enum.flat_map(bits, &elem(&1, 1)) ++
        Enum.flat_map(warned, &elem(&1, 1)) ++ member_moves ++ timing,
      "\n"
    )
  end

  defp source(2), do: soup(@words)
  defp source(3), do: soup(@words ++ @lex_errors)

  defp width_draw, do: width_draw(pick(@width_types))

  defp width_draw(from) do
    wide = pick([from | Map.fetch!(@figure_11, from)])
    to = pick(@width_types -- [from])

    {[
       "var_input w #{from}",
       "var_output wide #{wide}",
       "var_output narrow #{to}",
       "var_output wok bool"
     ], ["move w wide", "#{from}_to_#{to} w narrow ote wok"]}
  end

  # M5-8: a value of a bit string or an integer type, its bits read by a contact and
  # cleared by a coil, a bitwise instruction with a literal mask, and a shift or rotate by
  # an sint tag and by a literal, each restated below in the oracle (bitwised/3). Since
  # decision 206 a bool's too, a one-bit pattern read and cleared whole, its literal shift
  # 0 or 1; and for a bool or a bit string the bit read inverted by `not` into the type, a
  # bool widening into a bit string.
  defp bits_draw,
    do: bits_draw(pick([:bool | @bit_types] ++ @width_types), pick(~w(shl shr rol ror)))

  defp bits_draw(type, shift) do
    n = bits_n(type)
    {low, high} = bits_range(type)
    {read, cleared} = bits_named(type, n)

    {[
       "var_input bw #{type}",
       "var_input bn sint",
       "var_output bm #{type}",
       "var_output bs #{type}",
       "var_output bl #{type}",
       "var_output bok bool",
       "var_output bb bool",
       "var_output bset #{type}"
     ] ++ inverted_declared(type) ++ widened_declared(type),
     [
       "#{pick(~w(and or xor))} bw #{pick(Enum.uniq([0, 1, high, max(low, -1), div(high, 3)]))} bm",
       "#{shift} bw bn bs ote bok",
       "#{pick(~w(shl shr rol ror))} bw #{literal_count(n)} bl",
       "xic #{read} ote bb",
       "move bw bset",
       "xic bb otu #{cleared}"
     ] ++ inverted_rung(type) ++ widened_rungs(type)}
  end

  # Decision 214: `not` and a shift of the drawn type into a type Ed 3 Figure 11 widens it
  # into, restated here, computed in the source's bits and widened by value.
  @wider %{
    bool: [:byte, :word, :dword, :lword],
    byte: [:word, :dword, :lword],
    word: [:dword, :lword],
    dword: [:lword],
    sint: [:int, :dint, :lint],
    int: [:dint, :lint],
    dint: [:lint],
    usint: [:uint, :udint, :ulint, :int, :dint, :lint],
    uint: [:udint, :ulint, :dint, :lint],
    udint: [:ulint, :lint]
  }

  defp widened_declared(type) when is_map_key(@wider, type),
    do: [
      "var_output bnw #{pick(@wider[type])}",
      "var_output bsw #{pick(@wider[type])}",
      "var_output bokw bool"
    ]

  defp widened_declared(_widest), do: []

  defp widened_rungs(type) when is_map_key(@wider, type),
    do: ["not bw bnw", "#{pick(~w(shl shr rol ror))} bw bn bsw ote bokw"]

  defp widened_rungs(_widest), do: []

  # A bool has no bits: it is read and cleared whole, its one bit bit 0.
  defp bits_named(:bool, _n), do: {"bw", "bset"}
  defp bits_named(_type, n), do: {"bw.#{:rand.uniform(n) - 1}", "bset.#{pick([0, n - 1])}"}

  defp literal_count(1), do: pick([0, 1])
  defp literal_count(n), do: :rand.uniform(n - 1)

  defp inverted_declared(type) when type in [:bool | @bit_types],
    do: ["var_output bv #{type}"]

  defp inverted_declared(_integer), do: []

  defp inverted_rung(type) when type in [:bool | @bit_types], do: ["not bb bv"]
  defp inverted_rung(_integer), do: []

  defp bits_n(:bool), do: 1
  defp bits_n(type) when is_map_key(@bit_widths, type), do: Map.fetch!(@bit_widths, type)
  defp bits_n(type), do: elem(Map.fetch!(@widths, type), 1)

  defp bits_kind(:bool), do: :unsigned
  defp bits_kind(type) when is_map_key(@bit_widths, type), do: :unsigned
  defp bits_kind(type), do: elem(Map.fetch!(@widths, type), 0)

  defp bits_range(type) do
    %{first: first, last: last} = width_range_of({bits_kind(type), bits_n(type)})
    {first, last}
  end

  # Programs that compile with an M1-6 warning: declarations, then rungs.
  defp warned,
    do: [
      {[], ["eq 1 #{pick([1, 2])} ote c"]},
      {["var s2 bool"], ["xic a ons s2 ote b", "xio a ote s2"]},
      {["var t2 ton"], ["xic t2.dn ote c"]},
      {[], ["lbl spare xic a ote c"]}
    ]

  defp soup(words) do
    lines =
      for _ <- 1..:rand.uniform(6) do
        Enum.map_join(1..:rand.uniform(7), " ", fn _ -> pick(words) end)
      end

    declarations =
      for name <- ~w(a b c start stop), :rand.uniform(3) > 1 do
        "#{pick(~w(var var_input var_output))} #{name} #{pick(~w(bool bool dint))}"
      end ++
        Enum.filter(["var t1 ton", "var s1 bool", "var n dint", "var d dint"], fn _ ->
          :rand.uniform(2) == 1
        end)

    mistakes = [pick(@declaration_mistakes)] ++ lines ++ [pick(@rung_mistakes)]
    Enum.join(declarations ++ mistakes, "\n")
  end

  # Its draws are sized from the rate of its rarest diagnostics, "goes too deep", "is
  # already run by the `ton`" and "is already the storage bit of the `ons`", each given for
  # about one source in 120 over the seeds {n, 77, 7}, n from 1 to 60. At 600 sources a
  # run, 4 of the 260 seeds {n, 77, 7}, n to 60, and {n, 1, 1} and {7, n, 2026}, n to 100,
  # missed one. At 2,000 each is expected more than 15 times a run, and the reach holds at
  # this seed and, in its place, at each of {n, 77, 7}, {n, 1, 1} and {7, n, 2026}, n from
  # 1 to 100, every fragment given for 7 sources a run or more.
  test "compile/2 never raises for any source, and its diagnostics are in line order" do
    results = for _ <- 1..2000, do: Logex.compile(source(), name: "p")

    reached =
      for result <- results, into: MapSet.new(), do: compiled_in_order(result)

    assert reached == MapSet.new([:ok, :lex, :parse, :validate])

    errors = for {:error, diagnostics} <- results, d <- diagnostics, do: d.message
    warnings = for {:ok, program} <- results, w <- program.warnings, do: w.message

    for {fragment, messages} <-
          Enum.map(@m16_diagnostics, &{&1, errors}) ++ Enum.map(@m16_warnings, &{&1, warnings}) do
      assert Enum.any?(messages, &String.contains?(&1, fragment)),
             "no source reached the message containing #{inspect(fragment)}"
    end
  end

  defp compiled_in_order({:ok, %Program{name: "p", warnings: warnings}}) do
    assert warnings == Enum.sort_by(warnings, & &1.line)
    :ok
  end

  defp compiled_in_order({:error, [%Diagnostic{stage: stage} | _] = diagnostics}) do
    assert Enum.all?(
             diagnostics,
             &match?(%Diagnostic{line: line} when is_integer(line) and line > 0, &1)
           )

    assert diagnostics == Enum.sort_by(diagnostics, & &1.line)
    stage
  end

  # Its draws are sized from the rate of its rarest behaviour, a clamped timer, seen in
  # about one program in nine over the seeds {n, 77, 7}, n from 1 to 60. At 40 programs a
  # run, 4 of the 260 seeds {n, 77, 7}, n to 60, and {n, 1, 1} and {7, n, 2026}, n to 100,
  # missed one atom: a clamped timer, a negative preset or the "scan.ons_blocked" refusal.
  # At 150 a clamped timer is expected more than 15 times a run, and the reach holds at
  # this seed and, in its place, at each of {n, 77, 7}, {n, 1, 1} and {7, n, 2026}, n from
  # 1 to 100, every atom reached by 5 programs a run or more.
  test "the runtime refuses every host mistake with a documented ArgumentError, accepts " <>
         "every call without one, and nothing else escapes" do
    programs =
      Stream.repeatedly(fn -> Logex.compile(source(), name: "p") end)
      |> Stream.flat_map(fn
        {:ok, program} -> [program]
        {:error, _} -> []
      end)
      |> Enum.take(150)

    assert length(programs) == 150
    assert Enum.any?(programs, &match?(%{tags: %{"sp" => %Tag{section: :var_input}}}, &1))
    assert Enum.any?(programs, &match?(%{tags: %{"t1" => %Tag{type: %Logex.FbType{}}}}, &1))
    assert Enum.any?(programs, &String.contains?(&1.source, "move 0 t1.acc"))

    for program <- programs do
      # Another program's instance, for the owner check.
      {:ok, other} = Logex.compile(program.source, name: "q")
      walk(program, Runtime.instance(other), Runtime.instance(program), steps(program))
    end

    # M5-3: and a program of each width, a call at each of its edges, so every width's two
    # limits are drawn whatever the seed, each judged by the contract's own words; since
    # M5-8 each bit string's and each width's bits and bitwise instructions so too.
    # Each of the twelve types a bits draw, the tagged shift's four kinds in turn.
    draws =
      Enum.map(@width_types, &width_draw/1) ++
        Enum.zip_with(
          [:bool | @bit_types] ++ @width_types,
          Stream.cycle(~w(shl shr rol ror)),
          &bits_draw/2
        )

    for {inputs, rungs} <- draws do
      from = draw_type(inputs)
      {:ok, program} = Logex.compile(Enum.join(inputs ++ rungs, "\n"), name: "p")
      state = Runtime.instance(program)

      for inputs <- edge_calls(inputs, from) do
        scan = %Scan{now: state.now, first: state.first}

        call = fn ->
          scanned(program, state, inputs, Runtime.call(program, state, inputs, scan))
        end

        assert attempt(call) == :refused == bad_inputs?(program, inputs)
      end

      {:ok, other} = Logex.compile(program.source, name: "q")
      walk(program, Runtime.instance(other), state, steps(program))
    end

    # "state." is left out: only an instance edited by hand, outside the contract, gets it.
    assert Process.get(:refused, MapSet.new()) == MapSet.new(@refusals -- ["state."])
    assert Process.get(:behaviours, MapSet.new()) == MapSet.new(@behaviours)

    # M5-3: every width's two limits accepted and scanned, and a conversion that wraps
    # and one that fits.
    limits = for type <- @width_types, limit <- [:low, :high, :inside], do: {type, limit}

    assert Process.get(:widths, MapSet.new()) ==
             MapSet.new(limits ++ [{:wrapped, true}, {:wrapped, false}])

    # M5-8: every bit string's two limits, each bitwise instruction, each shift or rotate
    # by a negative count, one past the width and one inside it, and a bit set and clear;
    # since decision 206 a bool's two values, and a bool's bit inverted into a bool and
    # into each bit string; and since decision 214 each type Figure 11 widens into a wider
    # one inverted and shifted there in its own width.
    bits =
      for(type <- @bit_types, limit <- [:low, :high, :inside], do: {type, limit}) ++
        [{:bool, :low}, {:bool, :high}] ++
        for(type <- [:bool | @bit_types], do: {:inverted, type}) ++
        for(type <- Map.keys(@wider), do: {:widened, type}) ++
        for(op <- ~w(and or xor)a, do: {:bitwise, op}) ++
        for(op <- ~w(shl shr rol ror)a, count <- [:negative, :past, :inside], do: {op, count}) ++
        [{:bit, 0}, {:bit, 1}]

    assert Process.get(:bits, MapSet.new()) == MapSet.new(bits)
  end

  # A call at each of a draw's input's edges, and for a bits draw at each of its count's,
  # a negative one, one past every width and 0 among them.
  defp edge_calls(inputs, from) do
    own = for value <- @edges[from], do: %{draw_input(inputs) => value}
    own ++ count_calls(draw_input(inputs))
  end

  defp count_calls("bw"), do: for(value <- @edges[:sint], do: %{"bw" => 1, "bn" => value})
  defp count_calls(_w), do: []

  # The input and its type a draw's program reads: the width draw's `w` or the bits draw's
  # `bw`.
  defp draw_type(["var_input " <> declaration | _]),
    do: declaration |> String.split(" ") |> List.last() |> String.to_existing_atom()

  defp draw_input(["var_input " <> declaration | _]), do: hd(String.split(declaration, " "))

  # A timed program walks longer, so a timer is seen through its edges: a preset set while
  # it is reset and then timed, a gap long enough to clamp.
  defp steps(%Program{tags: %{"go" => _}}), do: 90
  defp steps(%Program{tags: %{"w" => _}}), do: 60
  defp steps(%Program{tags: %{"bw" => _}}), do: 60
  defp steps(_program), do: 30

  # Random operations on one instance. Each says whether it is a host mistake, and the
  # runtime must agree: refuse it if so, accept it if not.
  defp walk(_program, _other, _state, 0), do: :ok

  defp walk(program, other, state, n) do
    {mistake?, call} = operation(program, other, state)

    walked(attempt(call), mistake?, {program, other, state, n})
  end

  defp walked({:ok, %Instance{} = next}, mistake?, {program, other, state, n}) do
    refute mistake?, "a host mistake was accepted"
    assert next.now >= state.now
    walk(program, other, next, n - 1)
  end

  defp walked(:refused, mistake?, {program, other, state, n}) do
    assert mistake?, "a call without a host mistake was refused"
    walk(program, other, state, n - 1)
  end

  defp operation(program, other, state), do: operation(:rand.uniform(7), program, other, state)

  defp operation(1, program, _other, state) do
    inputs = inputs(program)
    {bad_inputs?(program, inputs), fn -> Runtime.put_inputs(program, state, inputs) end}
  end

  defp operation(2, program, _other, state) do
    elapsed = pick([0, 0, 5, 10, 25, 5000, 10_000_000_000, -1, 1.5, nil])

    {not (is_integer(elapsed) and elapsed >= 0),
     fn -> scanned(program, state, %{}, Runtime.scan(program, state, elapsed)) end}
  end

  defp operation(3, program, _other, state) do
    inputs = inputs(program)

    scan = %Scan{
      now: state.now + pick([0, 3, 10, 4990, 10_000_000_000, -1]),
      first: pick([state.first, state.first, not state.first])
    }

    {bad_inputs?(program, inputs) or scan.now < state.now or scan.first != state.first,
     fn -> scanned(program, state, inputs, Runtime.call(program, state, inputs, scan)) end}
  end

  defp operation(4, program, _other, state) do
    mode = pick([:cold, :warm, :hot])
    {mode == :hot, fn -> Runtime.restart(program, state, mode) end}
  end

  defp operation(5, program, other, state) do
    args = [
      pick([program, :x, %{}]),
      pick([state, other, %{}, nil]),
      pick([%{}, [], nil]),
      pick([
        %Scan{now: state.now, first: state.first},
        %Scan{now: state.now, first: state.first, ons_blocked: ["s1"]},
        0,
        nil
      ])
    ]

    {args != [program, state, %{}, %Scan{now: state.now, first: state.first}],
     fn -> scanned(program, state, %{}, apply(Runtime, :call, args)) end}
  end

  # The other entry points, given a bad program, state or inputs map.
  defp operation(6, program, other, state) do
    p = pick([program, program, :x, nil])
    s = pick([state, state, other, nil, %{}])
    inputs = pick([%{}, %{}, [], nil])

    case :rand.uniform(4) do
      1 ->
        {p != program, fn -> kept(Runtime.instance(p), state) end}

      2 ->
        {[p, s, inputs] != [program, state, %{}], fn -> Runtime.put_inputs(p, s, inputs) end}

      3 ->
        {[p, s] != [program, state], fn -> scanned(program, state, %{}, Runtime.scan(p, s)) end}

      4 ->
        {[p, s] != [program, state], fn -> Runtime.restart(p, s, :cold) end}
    end
  end

  # M1-6: a timed program's `go` held or dropped, so its timer and one-shot run often.
  # Dropping `go` often sets a new preset for `xio go move sp t1.pre`, sometimes negative.
  defp operation(7, %Program{tags: %{"go" => _} = tags} = program, _other, state) do
    inputs = go(pick([1, 1, 0]), Map.has_key?(tags, "sp"))
    {false, fn -> Runtime.put_inputs(program, state, inputs) end}
  end

  defp operation(7, program, other, state), do: operation(1, program, other, state)

  defp go(0, true), do: %{"go" => 0, "sp" => pick([-5, -5, 40])}
  defp go(go, _sp?), do: %{"go" => go}

  # A new instance is checked and set aside: the walk goes on with its own.
  defp kept(%Instance{now: 0, first: true}, state), do: state

  # The contract's own words: only a declared var_input, a bool 0 or 1, a dint in 32 bits,
  # and since M5-3 each integer width in its own range.
  defp bad_inputs?(program, inputs), do: Enum.any?(inputs, &bad_input?(program.tags, &1))

  defp bad_input?(tags, {key, value}), do: not fits?(Map.get(tags, key), value)

  defp fits?(%Tag{section: :var_input, type: :bool}, value), do: value in [0, 1]

  defp fits?(%Tag{section: :var_input, type: type}, value) when is_map_key(@widths, type),
    do: is_integer(value) and value in width_range(type)

  defp fits?(%Tag{section: :var_input, type: type}, value) when is_map_key(@bit_widths, type),
    do: is_integer(value) and value in 0..(Integer.pow(2, @bit_widths[type]) - 1)

  defp fits?(_tag, _value), do: false

  defp scanned(program, {outputs, %Instance{} = state}) do
    var_outputs = for {name, %{section: :var_output}} <- program.tags, do: name
    assert Enum.sort(Map.keys(outputs)) == Enum.sort(var_outputs)
    assert Enum.all?(Map.values(outputs), &is_integer/1)
    state
  end

  # A scan whose state before it is known: the M1-6 oracle, M5-3's, then the checks above.
  defp scanned(program, before, inputs, {outputs, %Instance{} = later} = result) do
    timed(program, before, Map.merge(before.env, inputs), outputs, later)
    widened(program, Map.merge(before.env, inputs), outputs)
    bitwised(program, Map.merge(before.env, inputs), outputs)
    scanned(program, result)
  end

  # M5-3's oracle: `move w wide` writes the input as it is, every width it is moved into
  # holding it (Figure 11), and `<from>_to_<to> w narrow` its low N bits, two's complement
  # where signed, with power where it fits, restated as a remainder by 2^N taken back into
  # the range. Each width's two limits are seen accepted, and a conversion that wraps and
  # one that fits.
  defp widened(
         %Program{tags: %{"w" => %Tag{type: from}, "narrow" => %Tag{type: to}}},
         env,
         outputs
       ) do
    w = env["w"]
    assert outputs["wide"] == w
    assert outputs["narrow"] == wrapped_into(to, w)
    fits = w in width_range(to)
    assert outputs["wok"] == Map.fetch!(%{true => 1, false => 0}, fits)
    width_reached({:wrapped, not fits})
    first..last//1 = width_range(from)
    width_reached({from, limit_of(w, first, last)})
  end

  defp widened(_program, _env, _outputs), do: :ok

  # M5-8's oracle, restated with arithmetic and never Bitwise: a value's pattern in its
  # type's N bits, the bitwise function bit by bit, a shift or rotate by decision 165's
  # rules, and a bit read and cleared in two's complement where signed.
  defp bitwised(%Program{tags: %{"bw" => %Tag{type: type}}, source: source}, env, outputs) do
    w = env["bw"]
    n = bits_n(type)
    [_, op, mask] = Regex.run(~r/^(and|or|xor) bw (-?\d+) bm$/m, source)
    [_, tagged] = Regex.run(~r/^(shl|shr|rol|ror) bw bn bs ote bok$/m, source)
    [_, literal, count] = Regex.run(~r/^(shl|shr|rol|ror) bw (\d+) bl$/m, source)
    bit = bit_drawn(Regex.run(~r/^xic bw(?:\.(\d+))? ote bb$/m, source))
    cleared = bit_drawn(Regex.run(~r/^xic bb otu bset(?:\.(\d+))?$/m, source))

    assert outputs["bm"] == bitwise_of(op, type, w, String.to_integer(mask))
    {shifted, power} = shift_of(tagged, type, w, env["bn"])
    assert {outputs["bs"], outputs["bok"]} == {shifted, power}
    assert outputs["bl"] == elem(shift_of(literal, type, w, String.to_integer(count)), 0)
    b = bit_at(type, w, bit)
    assert outputs["bb"] == b
    assert outputs["bset"] == cleared_of(b, type, w, cleared)
    inverted_of(type, b, outputs)
    widened_of(Regex.run(~r/^(shl|shr|rol|ror) bw bn bsw ote bokw$/m, source), type, env, outputs)

    first..last//1 = width_range_of({bits_kind(type), n})
    bits_reached({:bitwise, String.to_atom(op)})
    bits_reached({String.to_atom(tagged), count_kind(env["bn"], n)})
    bits_reached({String.to_atom(literal), count_kind(String.to_integer(count), n)})
    bits_reached({:bit, b})
    bits_kind_reached(type, limit_of(w, first, last))
  end

  defp bitwised(_program, _env, _outputs), do: :ok

  defp bit_drawn([_, bit]), do: String.to_integer(bit)
  defp bit_drawn([_]), do: 0

  # `not bb bv`: since decision 214 the bool's one bit inverted in the bool, IEC's typing of
  # NOT, and then widened into bv's type by Figure 11, by value, so 1 - bb in a bool and in
  # each bit string alike.
  defp inverted_of(type, b, %{"bv" => bv}) do
    assert bv == from_bits(Enum.map(bits_list(b, 1), &(1 - &1)))
    bits_reached({:inverted, type})
  end

  defp inverted_of(_integer, _b, _outputs), do: :ok

  # Decision 214: the source's every bit inverted, and shifted or rotated, within its own
  # N bits, each read as the source's type, a value the wider destination holds unchanged.
  defp widened_of([_, op], type, %{"bw" => w, "bn" => n}, outputs) do
    n_bits = bits_n(type)
    inverted = from_bits(Enum.map(bits_list(pattern_of(type, w), n_bits), &(1 - &1)))
    assert outputs["bnw"] == valued_of(type, inverted)
    assert {outputs["bsw"], outputs["bokw"]} == shift_of(op, type, w, n)
    bits_reached({:widened, type})
  end

  defp widened_of(nil, _type, _env, _outputs), do: :ok

  defp bits_kind_reached(type, limit) when is_map_key(@bit_widths, type) or type == :bool,
    do: bits_reached({type, limit})

  defp bits_kind_reached(_integer, _limit), do: :ok

  defp count_kind(count, _n) when count < 0, do: :negative
  defp count_kind(count, n) when count >= n, do: :past
  defp count_kind(_count, _n), do: :inside

  defp bits_reached(atom),
    do: Process.put(:bits, MapSet.put(Process.get(:bits, MapSet.new()), atom))

  defp pattern_of(type, value), do: Integer.mod(value, Integer.pow(2, bits_n(type)))

  defp valued_of(type, p) do
    half = Integer.pow(2, bits_n(type) - 1)
    signed_of(bits_kind(type), p, half)
  end

  defp signed_of(:signed, p, half) when p >= half, do: p - 2 * half
  defp signed_of(_kind, p, _half), do: p

  defp bits_list(p, n), do: for(i <- 0..(n - 1), do: rem(div(p, Integer.pow(2, i)), 2))

  defp from_bits(bits),
    do:
      bits |> Enum.with_index() |> Enum.map(fn {b, i} -> b * Integer.pow(2, i) end) |> Enum.sum()

  defp bitwise_of(op, type, a, b) do
    n = bits_n(type)
    pairs = Enum.zip(bits_list(pattern_of(type, a), n), bits_list(pattern_of(type, b), n))
    valued_of(type, from_bits(Enum.map(pairs, &one_bit(op, &1))))
  end

  defp one_bit("and", {a, b}), do: a * b
  defp one_bit("or", {a, b}), do: max(a, b)
  defp one_bit("xor", {a, b}), do: rem(a + b, 2)

  defp shift_of(_op, _type, a, count) when count < 0, do: {a, 0}

  defp shift_of(op, type, a, count) do
    n = bits_n(type)
    {valued_of(type, moved_of(op, pattern_of(type, a), count, n)), 1}
  end

  defp moved_of(op, _p, count, n) when op in ["shl", "shr"] and count >= n, do: 0
  defp moved_of("shl", p, count, n), do: Integer.mod(p * Integer.pow(2, count), Integer.pow(2, n))
  defp moved_of("shr", p, count, _n), do: div(p, Integer.pow(2, count))

  defp moved_of("rol", p, count, n) do
    r = Integer.mod(count, n)
    Integer.mod(p * Integer.pow(2, r) + div(p, Integer.pow(2, n - r)), Integer.pow(2, n))
  end

  defp moved_of("ror", p, count, n) do
    r = Integer.mod(count, n)
    div(p, Integer.pow(2, r)) + Integer.mod(p, Integer.pow(2, r)) * Integer.pow(2, n - r)
  end

  defp bit_at(type, value, i), do: rem(div(pattern_of(type, value), Integer.pow(2, i)), 2)

  # `bset` is the value with bit i cleared where `bb`, the drawn bit, is set.
  defp cleared_of(0, _type, value, _i), do: value

  defp cleared_of(1, type, value, i) do
    p = pattern_of(type, value)
    valued_of(type, p - bit_at(type, value, i) * Integer.pow(2, i))
  end

  defp limit_of(w, w, _last), do: :low
  defp limit_of(w, _first, w), do: :high
  defp limit_of(_w, _first, _last), do: :inside

  defp wrapped_into(type, value) do
    first..last//1 = width_range(type)
    span = last - first + 1
    first + Integer.mod(value - first, span)
  end

  defp width_reached(atom),
    do: Process.put(:widths, MapSet.put(Process.get(:widths, MapSet.new()), atom))

  defp timed(%Program{tags: %{"go" => _}} = program, before, env, outputs, later) do
    go = env["go"]

    # ons: power once a rise is seen, never on the first scan; the bit follows `go`.
    fires = go == 1 and before.env["s1"] == 0 and not before.first
    assert outputs["p"] == bit(fires)
    assert later.env["s1"] == go
    behaviour(:fired, fires)
    behaviour(:held_first, before.first and go == 1)

    # ton, whose rung is last: the timer as its ton left it, `last` stamped on every run.
    t1 = later.env["t1"]
    assert Enum.sort(Map.keys(t1)) == ~w(acc dn en last pre tt)
    assert t1["en"] == go
    assert t1["last"] == later.now
    timer(go, program, before.env["t1"], t1)
  end

  defp timed(_program, _before, _env, _outputs, _later), do: :ok

  defp timer(1, program, was, t1) do
    limit = max(t1["pre"], 0)
    assert t1["acc"] in 0..limit//1
    assert t1["dn"] == bit(t1["acc"] == limit)
    assert t1["tt"] == 1 - t1["dn"]
    behaviour(done_or_timing(t1["dn"]), true)
    behaviour(:negative_preset, t1["pre"] < 0)
    exact(String.contains?(program.source, "move 0 t1.acc"), was, t1, limit)
  end

  defp timer(0, _program, _was, t1) do
    assert %{"acc" => 0, "dn" => 0, "tt" => 0} = t1
    behaviour(:idle, true)
  end

  defp done_or_timing(1), do: :done
  defp done_or_timing(_dn), do: :timing

  # Where no rung writes a member, .acc is exactly the delta formula's: nothing on the scan
  # that first sees the rung true, then the time since the ton last ran, added to .acc
  # floored at 0, and capped.
  defp exact(true, _was, _t1, _limit), do: :ok

  defp exact(false, was, t1, limit) do
    delta = since_enabled(was["en"], t1["last"], was["last"])
    assert t1["acc"] == min(max(was["acc"], 0) + delta, limit)
    behaviour(:clamped, was["acc"] + delta > limit and delta > 1_000_000)
  end

  defp behaviour(_name, false), do: :ok

  defp behaviour(name, true),
    do: Process.put(:behaviours, MapSet.put(Process.get(:behaviours, MapSet.new()), name))

  defp inputs(program) do
    var_inputs = for {name, %Tag{section: :var_input}} <- program.tags, do: name
    names = Map.keys(program.tags) ++ ["zz", "Start", "t1.dn", <<255>>, :start, 7]
    Map.new(1..:rand.uniform(3), fn _ -> pair(:rand.uniform(2), var_inputs, names, program) end)
  end

  # Half the pairs set a var_input near its type's edges, so a good input map is common.
  defp pair(1, [_ | _] = var_inputs, _names, program) do
    name = pick(var_inputs)
    {name, pick(@edges[program.tags[name].type])}
  end

  defp pair(_, _var_inputs, names, _program),
    do: {pick(names), pick([0, 1, 1, 0, 2_147_483_647] ++ @junk)}
end
