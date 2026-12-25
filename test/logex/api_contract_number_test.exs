Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.NumberWalk do
  @moduledoc """
  Arithmetic at every width, and real arithmetic and conversions, over random programs,
  inputs and scans, against rules restated from IEC and IEEE 754, under
  `api_contract_test.exs`'s contract.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    ar_block ar_declarations ar_divisor ar_initial ar_program ar_source ar_text
    re_source re_text
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Edit, Instance, Runtime, Scan}
  import Logex.ApiContract.Helper

  @figure_11 Logex.ApiContract.Helper.figure_11()
  @width_types Logex.ApiContract.Helper.width_types()
  @widths Logex.ApiContract.Helper.widths()

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # A coil's tag written with the power it receives, where the rung has one.
  defp coil_written(nil, env, _powered), do: env
  defp coil_written(coil, env, powered), do: Map.put(env, coil, bit(powered))

  # A resource's cycles 10 ms apart, the first at 0 with no time passed.
  defp cycle_elapsed(0), do: 0
  defp cycle_elapsed(_now), do: 10

  defp cycle_now(0), do: 10
  defp cycle_now(now), do: now + 10

  # ---- M3-3: arithmetic, against IEC's rules restated as Elixir --------------------------

  # What the arithmetic walk must be seen to do, at least once each.
  @ar_reach [
              :above,
              :below,
              :far_past,
              :div_by_zero,
              :mod_by_zero,
              :min_by_minus_one,
              :neg_min,
              :abs_min,
              :mod_negative,
              :cut,
              :de_energised,
              :block_fault,
              :block_frozen,
              :event_fault,
              :edit_kept,
              :restarted,
              :negative_literal,
              :widened
            ] ++ for(type <- @width_types, do: {:wrapped, type})

  # Since M5-4 every tag of a program is of a width drawn from `@widths`, each width's
  # range from IEC's footnotes, restated above and never read from Logex.Declarations, and
  # an instruction's sources only of a width Figure 11 widens into its destination's, the
  # type it computes in (decision 147): the oracle wraps there (decision 146).

  # Values near a width's limits and near 0, which a source, a literal or an input takes:
  # the limits, one inside each, small values of each sign, and 2^(N/2), whose square passes
  # the top.
  defp ar_pool(type) do
    first..last//1 = width_range(type)
    {_kind, n} = Map.fetch!(@widths, type)
    root = Integer.pow(2, div(n, 2))

    Enum.filter(
      [0, 0, 1, -1, 2, -2, 3, -3, 7, -7, root, -root, last, first, last - 1, first + 1],
      &(&1 in first..last//1)
    )
  end

  @ar_ops [:add, :sub, :mul, :div, :mod, :neg, :abs]

  # Since M5-4 every tag is of a width drawn from the eight, and the reach adds a source
  # widened and a wrap in each width: at 150 specs it holds at this seed and, in its
  # place, at each of {n, 10, 333}, n from 1 to 30, the rarest atom a width's minimum
  # divided by -1, which a dividend and a divisor drawn for it make likely.
  test "arithmetic runs as IEC's rules restated at every width: every scan's results, " <>
         "power out and faults agree with an oracle that knows nothing of logex, alone, in a " <>
         "block, in a resource and across an edit" do
    :rand.seed(:exsss, {2026, 10, 333})

    for _ <- 1..150 do
      spec = ar_spec()
      program = ar_program(spec)
      ar_lone(spec, program, 24)
      ar_resource(spec, program, 8)
    end

    assert Process.get(:ar_reach, MapSet.new()) == MapSet.new(@ar_reach)
  end

  defp ar_reached(name), do: reached(:ar_reach, name)

  # The types a spec's tags take: the block's one width, if it has a block, and each
  # program tag's; `x0` and `x1`, which its `cal` gives the block's var_inputs, of a width
  # that widens into the block's (decision 159), and `yb`, which it fills, the block's.
  defp ar_types do
    block = pick(@width_types)
    into = Enum.filter(@width_types, &(&1 == block or block in Map.fetch!(@figure_11, &1)))

    Map.new(~w(x2 x3 v0 v1 v2 y0 y1), &{&1, pick(@width_types)})
    |> Map.merge(%{"x0" => pick(into), "x1" => pick(into), "yb" => block, "block" => block})
  end

  # A program's rungs over four inputs, three vars and two outputs, each rung an optional
  # contact on `g`, one to three arithmetic instructions and an optional coil, and now and
  # then a block `c1` of the same kind, run by a `cal` on `gb`. Each var starts at a value
  # drawn near a limit of its type.
  defp ar_spec(types \\ ar_types(), inits \\ nil, block \\ :draw) do
    inits = inits || for(i <- 0..2, do: pick(ar_pool(types["v#{i}"])))
    block_types = Map.new(~w(a b w r), &{&1, types["block"]})

    %{
      types: types,
      inits: inits,
      rungs:
        for(
          _ <- 1..Enum.random(2..6),
          do:
            ar_rung(
              types,
              ~w(x0 x1 x2 x3 v0 v1 v2 y0 y1),
              ~w(v0 v1 v2 y0 y1),
              ~w(ok0 ok1 ok2),
              "g"
            )
        ),
      block: ar_block(block, block_types)
    }
  end

  defp ar_block(:draw, types) do
    if(:rand.uniform(3) == 1,
      do: nil,
      else: %{
        init: pick(ar_pool(types["w"])),
        rungs:
          for(_ <- 1..Enum.random(1..3), do: ar_rung(types, ~w(a b w r), ~w(w r), ~w(ok), "go"))
      }
    )
  end

  defp ar_block(block, _types), do: block

  defp ar_rung(types, sources, destinations, coils, contact) do
    {pick([nil, nil, {:xic, contact}, {:xio, contact}]),
     for(
       _ <- 1..Enum.random(1..3),
       do: ar_instruction(pick(@ar_ops), types, sources, pick(destinations))
     ), pick([nil | coils])}
  end

  # The sources an instruction into `destination` may read: the tags of a width Figure 11
  # widens into its type, its own among them; and a `neg` into an unsigned destination,
  # which is refused (decision 145), is an `abs` instead.
  defp ar_instruction(op, types, sources, destination) do
    into = types[destination]
    widening = Enum.filter(sources, &(types[&1] == into or into in @figure_11[types[&1]]))
    ar_instruction_of(ar_op(op, Map.fetch!(@widths, into)), {into, widening}, destination)
  end

  defp ar_op(:neg, {:unsigned, _}), do: :abs
  defp ar_op(op, _width), do: op

  defp ar_instruction_of(op, sources, destination) when op in [:neg, :abs],
    do: {op, [ar_source(sources)], destination}

  defp ar_instruction_of(op, sources, destination) when op in [:div, :mod],
    do: {op, [ar_dividend(op, sources), ar_divisor(sources)], destination}

  defp ar_instruction_of(op, sources, destination),
    do: {op, [ar_source(sources), ar_source(sources)], destination}

  defp ar_source({into, tags}),
    do: if(:rand.uniform(3) == 1, do: {:lit, pick(ar_pool(into))}, else: {:tag, pick(tags)})

  # Since M5-4 one dividend of a `div` in four is its type's least value, and one divisor
  # in four into a signed type is -1, so that the minimum of each width is divided by -1
  # often enough for the reach, eight widths sharing what one dint had.
  defp ar_dividend(:div, {into, _tags} = sources),
    do: ar_dividend(pick([:drawn, :drawn, :drawn, :least]), width_range(into), sources)

  defp ar_dividend(_mod, sources), do: ar_source(sources)

  defp ar_dividend(:least, first.._last//1, _sources), do: {:lit, first}
  defp ar_dividend(_drawn, _range, sources), do: ar_source(sources)

  # A literal zero divisor is refused when the program compiles (decision 78): a divisor is
  # a tag, which may be 0, or a literal that is not.
  defp ar_divisor({into, _tags} = sources),
    do: ar_divisor(pick([:drawn, :drawn, :drawn, :minus_one]), Map.fetch!(@widths, into), sources)

  defp ar_divisor(:minus_one, {:signed, _n}, _sources), do: {:lit, -1}

  defp ar_divisor(_drawn, _width, {into, _tags} = sources) do
    case ar_source(sources) do
      {:lit, 0} -> {:lit, pick(Enum.reject(ar_pool(into), &(&1 == 0)))}
      source -> source
    end
  end

  defp ar_block_source(spec),
    do:
      Enum.join(
        [
          "function_block calc",
          "var_input a #{spec.types["block"]}",
          "var_input b #{spec.types["block"]}",
          "var_input go bool",
          "var_output r #{spec.types["block"]}",
          "var_output ok bool",
          "var w #{spec.types["block"]} #{spec.block.init}"
        ] ++ Enum.map(spec.block.rungs, &ar_text/1),
        "\n"
      )

  defp ar_declarations(spec),
    do:
      ["var_input g bool", "var_input gb bool"] ++
        for(x <- ~w(x0 x1 x2 x3), do: "var_input #{x} #{spec.types[x]}") ++
        for(
          {init, i} <- Enum.with_index(spec.inits),
          do: "var v#{i} #{spec.types["v#{i}"]} #{init}"
        ) ++
        for(y <- ~w(y0 y1 yb), do: "var_output #{y} #{spec.types[y]}") ++
        for(ok <- ~w(ok0 ok1 ok2 okb), do: "var_output #{ok} bool") ++
        if(spec.block, do: ["var c1 calc"], else: [])

  defp ar_source_text(spec),
    do:
      Enum.join(
        ar_declarations(spec) ++ Enum.map(spec.rungs, &ar_text/1) ++ ar_cal_text(spec.block),
        "\n"
      )

  defp ar_cal_text(nil), do: []
  defp ar_cal_text(_block), do: ["xic gb cal c1 x0 x1 g yb okb"]

  defp ar_text({contact, instructions, coil}) do
    Enum.join(
      ar_contact_text(contact) ++
        Enum.map(instructions, fn {op, sources, destination} ->
          Enum.join(["#{op}" | Enum.map(sources, &ar_operand_text/1)] ++ [destination], " ")
        end) ++ if(coil, do: ["ote #{coil}"], else: []),
      " "
    )
  end

  defp ar_contact_text(nil), do: []
  defp ar_contact_text({c, tag}), do: ["#{c} #{tag}"]

  defp ar_operand_text({:lit, n}), do: "#{n}"
  defp ar_operand_text({:tag, tag}), do: tag

  defp ar_program(spec) do
    types =
      case spec.block do
        nil ->
          []

        _block ->
          {:ok, calc} = Logex.compile(ar_block_source(spec), name: "calc")
          [calc]
      end

    {:ok, program} = Logex.compile(ar_source_text(spec), name: "ar", types: types)
    program
  end

  # ---- the oracle: IEC's rules, restated, over plain maps ------------------------------

  # The program's first rung's line, after its declarations, and the block's.
  defp ar_first_line(spec), do: length(ar_declarations(spec)) + 1
  defp ar_block_first_line, do: 8

  defp ar_initial(spec) do
    base =
      Map.new(~w(g gb x0 x1 x2 x3 y0 y1 yb ok0 ok1 ok2 okb), &{&1, 0})
      |> Map.merge(Map.new(Enum.with_index(spec.inits), fn {v, i} -> {"v#{i}", v} end))

    case spec.block do
      nil ->
        base

      block ->
        Map.put(base, "c1", %{
          "a" => 0,
          "b" => 0,
          "go" => 0,
          "r" => 0,
          "ok" => 0,
          "w" => block.init
        })
    end
  end

  # One scan: the program's rungs, then the `cal`, each fault `{op, line, path}`, in order.
  defp ar_scan(spec, env) do
    {env, faults} = ar_routine(spec, spec.rungs, env, {ar_first_line(spec), nil})
    {env, more} = ar_cal(spec, env)
    {env, faults ++ more}
  end

  # A routine's tags' types: the program's, or in the block, its one width for each of
  # `a b w r`.
  defp ar_types_in(spec, nil), do: spec.types
  defp ar_types_in(spec, "c1"), do: Map.new(~w(a b w r), &{&1, spec.types["block"]})

  defp ar_routine(spec, rungs, env, {first, path}) do
    types = ar_types_in(spec, path)

    {env, faults, _line} =
      Enum.reduce(rungs, {env, [], first}, fn rung, {env, faults, line} ->
        {env, more} = ar_rung_run(rung, env, {line, path, types})
        {env, faults ++ more, line + 1}
      end)

    {env, faults}
  end

  defp ar_rung_run({contact, instructions, coil}, env, at) do
    power = ar_contact(contact, env)
    reached_when(not power, :ar_reach, :de_energised)

    {powered, env, faults} =
      Enum.reduce(instructions, {power, env, []}, fn instruction, {now, env, faults} ->
        # A rung's power that an earlier instruction on it took away.
        reached_when(power and not now, :ar_reach, :cut)
        ar_instruction_run(instruction, now, env, at, faults)
      end)

    env = coil_written(coil, env, powered)
    {env, Enum.reverse(faults)}
  end

  defp ar_contact(nil, _env), do: true
  defp ar_contact({:xic, tag}, env), do: env[tag] == 1
  defp ar_contact({:xio, tag}, env), do: env[tag] != 1

  # De-energised, nothing; after an instruction that passed no power, so too.
  defp ar_instruction_run(_instruction, false, env, _at, faults) do
    {false, env, faults}
  end

  defp ar_instruction_run({op, sources, destination}, true, env, {line, path, types}, faults) do
    values = Enum.map(sources, &ar_value(&1, env))
    into = types[destination]
    first..last//1 = width_range(into)

    reached_when(
      Enum.any?(sources, &match?({:lit, n} when n < 0, &1)),
      :ar_reach,
      :negative_literal
    )

    reached_when(
      Enum.any?(sources, &match?({:tag, tag} when :erlang.map_get(tag, types) != into, &1)),
      :ar_reach,
      :widened
    )

    ar_notes(op, values, first)

    ar_computed(
      ar_exact(op, values),
      {op, destination, into, first..last//1},
      env,
      {line, path, faults}
    )
  end

  defp ar_computed(:zero_divisor, {op, destination, _into, _range}, env, {line, path, faults}) do
    ar_reached(ar_by_zero(op))
    reached_when(path != nil, :ar_reach, :block_fault)
    {false, Map.put(env, destination, 0), [{op, line, path} | faults]}
  end

  defp ar_computed(
         {:ok, exact},
         {_op, destination, into, _first..last//1},
         env,
         {_line, _path, faults}
       )
       when exact > last do
    ar_reached(:above)
    ar_reached({:wrapped, into})
    {false, Map.put(env, destination, ar_wrapped(into, exact)), faults}
  end

  defp ar_computed(
         {:ok, exact},
         {_op, destination, into, first.._last//1},
         env,
         {_line, _path, faults}
       )
       when exact < first do
    ar_reached(:below)
    ar_reached({:wrapped, into})
    {false, Map.put(env, destination, ar_wrapped(into, exact)), faults}
  end

  defp ar_computed({:ok, exact}, {_op, destination, _into, _range}, env, {_line, _path, faults}),
    do: {true, Map.put(env, destination, exact), faults}

  defp ar_by_zero(:div), do: :div_by_zero
  defp ar_by_zero(_mod), do: :mod_by_zero

  # Decision 146, restated: a result outside its destination's width keeps its remainder by
  # 2^N, taken back into the width's range, so that the stored value is the one of the
  # width's 2^N that the exact one is congruent to; one far past a limit, more than 2^N
  # out, is noted as well.
  defp ar_wrapped(type, exact) do
    {_kind, n} = Map.fetch!(@widths, type)
    span = Integer.pow(2, n)
    reached_when(abs(exact) >= span, :ar_reach, :far_past)
    ar_into(rem(exact, span), width_range(type), span)
  end

  defp ar_into(r, _first..last//1, span) when r > last, do: r - span
  defp ar_into(r, first.._last//1, span) when r < first, do: r + span
  defp ar_into(r, _range, _span), do: r

  defp ar_value({:lit, n}, _env), do: n
  defp ar_value({:tag, tag}, env), do: Map.fetch!(env, tag)

  # The signed destination's minimum, divided by -1, negated or made absolute: the one
  # value of each that leaves its width.
  defp ar_notes(:div, [min, -1], min), do: ar_reached(:min_by_minus_one)
  defp ar_notes(:neg, [min], min) when min < 0, do: ar_reached(:neg_min)
  defp ar_notes(:abs, [min], min) when min < 0, do: ar_reached(:abs_min)

  defp ar_notes(:mod, [a, b], _first) when a < 0 and b != 0 and rem(a, b) != 0,
    do: ar_reached(:mod_negative)

  defp ar_notes(_op, _values, _first), do: :ok

  # The exact result, on Elixir's integers: IEC's DIV truncates toward zero, restated from
  # the magnitudes alone, and MOD is IN1 - (IN1/IN2)*IN2 from it (Ed 3 Table 29 notes d, e).
  defp ar_exact(:add, [a, b]), do: {:ok, a + b}
  defp ar_exact(:sub, [a, b]), do: {:ok, a - b}
  defp ar_exact(:mul, [a, b]), do: {:ok, a * b}
  defp ar_exact(op, [_a, 0]) when op in [:div, :mod], do: :zero_divisor
  defp ar_exact(:div, [a, b]), do: {:ok, ar_truncated(a, b)}
  defp ar_exact(:mod, [a, b]), do: {:ok, a - ar_truncated(a, b) * b}
  defp ar_exact(:neg, [a]), do: {:ok, 0 - a}
  defp ar_exact(:abs, [a]) when a < 0, do: {:ok, 0 - a}
  defp ar_exact(:abs, [a]), do: {:ok, a}

  defp ar_truncated(a, b) do
    magnitude = Integer.floor_div(abs(a), abs(b))
    ar_signed(a < 0 != b < 0, magnitude)
  end

  defp ar_signed(true, magnitude), do: -magnitude
  defp ar_signed(false, magnitude), do: magnitude

  # The `cal` on `gb`: the block's inputs copied in, its body over its own map, its outputs
  # copied out; on a false `gb`, nothing at all (decision 12).
  defp ar_cal(%{block: nil}, env), do: {env, []}

  defp ar_cal(spec, env), do: ar_called(env["gb"] == 1, spec, env)

  defp ar_called(true, spec, env) do
    c1 = Map.merge(env["c1"], %{"a" => env["x0"], "b" => env["x1"], "go" => env["g"]})
    {c1, faults} = ar_routine(spec, spec.block.rungs, c1, {ar_block_first_line(), "c1"})
    {Map.merge(env, %{"c1" => c1, "yb" => c1["r"], "okb" => c1["ok"]}), faults}
  end

  defp ar_called(false, _spec, env) do
    ar_reached(:block_frozen)
    {env, []}
  end

  defp ar_inputs(spec) do
    Map.merge(
      %{"g" => pick([1, 1, 1, 0]), "gb" => pick([1, 1, 0])},
      Map.new(~w(x0 x1 x2 x3), &{&1, pick(ar_pool(spec.types[&1]))})
    )
  end

  defp ar_fault({op, line, path}, file),
    do: %Logex.Fault{
      severity: :minor,
      kind: :divide_by_zero,
      instruction: op,
      path: path,
      file: file,
      line: line
    }

  defp ar_outputs(env), do: Map.take(env, ~w(y0 y1 yb ok0 ok1 ok2 okb))

  # Every value a state holds is its tag's type's, or a bool's, at any depth.
  defp ar_fitting?(spec, env),
    do: Enum.all?(env, fn {k, v} -> ar_fits?(ar_types_in(spec, nil)[k], v, spec) end)

  defp ar_fits?(nil, %{} = c1, spec),
    do: Enum.all?(c1, fn {k, v} -> ar_fits?(ar_types_in(spec, "c1")[k], v, spec) end)

  defp ar_fits?(nil, v, _spec), do: v in [0, 1]
  defp ar_fits?(type, v, _spec), do: is_integer(v) and v in width_range(type)

  # ---- the walks ------------------------------------------------------------------------

  # A lone instance: every scan's outputs, state and faults the oracle's; halfway, an online
  # edit to another program of the same tags, whose every kept value stays as it was.
  defp ar_lone(spec, program, scans) do
    assert %Instance{faults: []} = Runtime.instance(program)

    {spec, program, state, model} =
      Enum.reduce(1..scans, {spec, program, Runtime.instance(program), ar_initial(spec)}, fn
        n, {spec, program, state, model} ->
          {state, model} = ar_maybe_restart(n == div(scans, 3), spec, program, state, model)

          {spec, program, state, model} =
            ar_maybe_edit(n == div(scans, 2), spec, program, state, model)

          inputs = ar_inputs(spec)
          {model, faults} = ar_scan(spec, Map.merge(model, inputs))

          {outputs, state} =
            Runtime.call(program, state, inputs, %Scan{now: state.now + 10, first: state.first})

          assert outputs == ar_outputs(model), ar_source_text(spec)
          assert state.env == model, ar_source_text(spec)
          assert state.faults == Enum.map(faults, &ar_fault(&1, nil)), ar_source_text(spec)
          assert ar_fitting?(spec, state.env)
          {spec, program, state, model}
      end)

    {spec, program, state, model}
  end

  # A restart, cold or warm, is no scan: it keeps the last scan's faults, and starts every
  # tag again but the var_inputs, which keep the host's values.
  defp ar_maybe_restart(false, _spec, _program, state, model), do: {state, model}

  defp ar_maybe_restart(true, spec, program, state, model) do
    restarted = Runtime.restart(program, state, pick([:cold, :warm]))
    model = Map.merge(ar_initial(spec), Map.take(model, ~w(g gb x0 x1 x2 x3)))
    assert restarted.faults == state.faults
    assert restarted.env == model
    ar_reached(:restarted)
    {restarted, model}
  end

  defp ar_maybe_edit(false, spec, program, state, model), do: {spec, program, state, model}

  defp ar_maybe_edit(true, spec, program, state, model) do
    candidate_spec = ar_spec(spec.types, spec.inits, spec.block)
    candidate = ar_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, switched, _report} = Edit.test(edit, state)
    {_program, switched, _report} = Edit.assemble(edit, switched)

    # Arithmetic keeps no state of its own: what it wrote is each tag's, kept by name, and
    # the last scan's faults stay until the next scan.
    assert switched.env == state.env
    assert switched.faults == state.faults
    ar_reached(:edit_kept)
    {candidate_spec, candidate, switched, model}
  end

  # A resource of two instances of the program, one on a task and one with none, their
  # inputs connected to input points: each cycle's events, `{:ran, ...}` and then each
  # fault's `{:fault, ...}`, the oracle's, and each instance's state too.
  defp ar_resource(spec, program, cycles) do
    inputs = ~w(g gb x0 x1 x2 x3)

    config =
      Logex.Configuration.new!(
        name: "plant",
        programs: [program],
        tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
        globals:
          for(
            {name, i} <- Enum.with_index(inputs),
            do: %Logex.Configuration.Global{
              name: name,
              type: Map.get(spec.types, name, :bool),
              at: "panel.i.#{i}"
            }
          ),
        instances: [
          %Logex.Configuration.Instance{name: "m1", type: "ar", task: "fast"},
          %Logex.Configuration.Instance{name: "m2", type: "ar"}
        ],
        connections:
          for(
            instance <- ~w(m1 m2),
            input <- inputs,
            do: %Logex.Configuration.Connection{instance: instance, member: input, to: input}
          )
      )

    Enum.reduce(1..cycles, {Runtime.start(config), ar_initial(spec), ar_initial(spec), 0}, fn
      _, {rt, m1, m2, now} ->
        sample = ar_inputs(spec)
        {m1, f1} = ar_scan(spec, Map.merge(m1, sample))
        {m2, f2} = ar_scan(spec, Map.merge(m2, sample))
        {rt, _outputs, events} = Runtime.cycle(rt, cycle_elapsed(now), sample)
        now = cycle_now(now)
        at = now - 10

        assert events ==
                 [{:ran, "fast", "m1", at}] ++
                   Enum.map(f1, &{:fault, "fast", "m1", ar_fault(&1, nil)}) ++
                   [{:ran, :none, "m2", at}] ++
                   Enum.map(f2, &{:fault, :none, "m2", ar_fault(&1, nil)})

        reached_when(f1 != [], :ar_reach, :event_fault)
        %Runtime{instances: %{"m1" => s1, "m2" => s2}} = rt
        assert {s1.env, s1.faults, s2.env, s2.faults} == {m1, [], m2, []}
        assert ar_fitting?(spec, s1.env) and ar_fitting?(spec, s2.env)
        {rt, m1, m2, now}
    end)
  end

  # ---- M5-10: the reals, against IEEE 754 and IEC's rules restated ---------------------

  # What the real walk must be seen to do, at least once each.
  @re_reach [
    :single_rounded,
    :saturated_real,
    :saturated_lreal,
    :flushed_real,
    :flushed_lreal,
    :negative_zero,
    :div_by_zero,
    :negative_sqrt,
    :widened_int,
    :rounded_tie,
    :conversion_wrapped,
    :truncation_wrapped,
    :narrowed,
    :de_energised,
    :restarted,
    :edit_kept,
    :event_fault
  ]

  # A single's largest finite value and its smallest normal one, a double's, and the least
  # magnitude a single rounds to infinity from, 2^128 - 2^103, half a step past its
  # largest: IEEE 754's binary32 and binary64, restated, never read from Logex.Real.
  @re_single_max 3.4028234663852886e38
  @re_single_min 1.1754943508222875e-38
  @re_single_past 3.4028235677973366e38
  @re_double_max 1.7976931348623157e308
  @re_double_min 2.2250738585072014e-308

  # The tags: two real inputs and two integer ones, two vars, two real outputs, two integer
  # outputs and two coils. A real is held to a single, an lreal to a double.
  @re_types %{
    "x0" => :real,
    "x1" => :lreal,
    "i0" => :int,
    "d0" => :dint,
    "v0" => :real,
    "v1" => :lreal,
    "y0" => :real,
    "y1" => :lreal,
    "k0" => :int,
    "k1" => :dint
  }

  @re_inputs ~w(g x0 x1 i0 d0)

  # Values near each type's limits, at 0, at ties, at subnormals and past an integer's
  # range, which an input and a var take.
  @re_pool %{
    real: [
      0.0,
      1.0,
      -1.0,
      0.1,
      2.5,
      -2.5,
      0.5,
      -1.5,
      32767.5,
      40000.7,
      -32768.4,
      1.0e20,
      -1.0e20,
      1.0e-20,
      3.0e38,
      -3.0e38,
      @re_single_max,
      1.2e-38,
      16_777_217.0
    ],
    lreal: [
      0.0,
      1.0,
      -0.5,
      0.1,
      2.5,
      3.5,
      2_147_483_648.5,
      -2_147_483_649.5,
      1.0e300,
      -1.0e300,
      @re_double_max,
      2.3e-308,
      1.0e-160,
      3.5e38,
      -3.5e38,
      1.0e-40
    ],
    int: [0, 1, -1, 7, -4, 32_767, -32_768],
    dint: [0, -7, 9, 2_147_483_647, -2_147_483_648, 16_777_217]
  }

  # Literals by the real type they are written for: each of its type's range, a real one
  # spelled by Float.to_string/1, which the lexer reads back as written.
  @re_literals %{
    real: [0.0, 1.5, -2.5, 0.1, 3.0e38, 1.0e-30, 16_777_216, 7, -3, 0.5, 1.2e-38],
    lreal: [0.0, 0.1, 1.0e308, -1.0e308, 1.0e-300, 2.5, 7, -3, 9_007_199_254_740_992]
  }

  @re_ops [:add, :sub, :mul, :div, :neg, :abs, :sqrt, :conv, :conv]

  # Each conversion and truncation the walk draws, its source tag and its destination.
  @re_conversions [
    {:real_to_int, "v0", "k0"},
    {:real_to_dint, "x0", "k1"},
    {:lreal_to_int, "x1", "k0"},
    {:lreal_to_dint, "v1", "k1"},
    {:real_trunc_int, "x0", "k0"},
    {:lreal_trunc_dint, "x1", "k1"},
    {:real_to_lreal, "x0", "y1"},
    {:lreal_to_real, "x1", "y0"},
    {:lreal_to_real, "v1", "v0"}
  ]

  test "real arithmetic and conversions run as IEEE 754 and IEC's rules restated: every " <>
         "scan's results, power out and faults agree with an oracle that knows nothing of " <>
         "logex, alone, across a restart and an edit, and in a resource" do
    :rand.seed(:exsss, {2026, 10, 510})

    for _ <- 1..120 do
      spec = re_spec()
      program = re_program(spec)
      re_lone(spec, program, 16)
      re_resource(spec, program, 6)
    end

    assert Process.get(:re_reach, MapSet.new()) == MapSet.new(@re_reach)
  end

  defp re_reached(name), do: reached(:re_reach, name)

  defp re_spec do
    %{
      inits: %{"v0" => pick(@re_literals.real), "v1" => pick(@re_literals.lreal)},
      rungs: for(_ <- 1..Enum.random(2..6), do: re_rung())
    }
  end

  defp re_rung do
    {pick([nil, nil, {:xic, "g"}, {:xio, "g"}]),
     for(_ <- 1..Enum.random(1..3), do: re_instruction(pick(@re_ops))), pick([nil, "ok0", "ok1"])}
  end

  # The sources an instruction into a real destination may read: the tags of a type
  # Figure 11 widens into it, an int into either real and a dint into an lreal alone, and
  # literals of its range; a literal zero divisor and a literal negative root are refused
  # (decisions 150 and 167), so neither is drawn.
  defp re_sources(:real), do: ~w(x0 v0 y0 i0)
  defp re_sources(:lreal), do: ~w(x0 x1 v0 v1 y0 y1 i0 d0)

  defp re_instruction(:conv), do: pick(@re_conversions)

  defp re_instruction(op) do
    destination = pick(~w(v0 v1 y0 y1))
    into = @re_types[destination]
    {op, re_operands(op, into), destination}
  end

  defp re_operands(op, into) when op in [:neg, :abs], do: [re_source(into)]
  defp re_operands(:sqrt, into), do: [re_nonnegative(re_source(into))]
  defp re_operands(:div, into), do: [re_source(into), re_nonzero(re_source(into))]
  defp re_operands(_op, into), do: [re_source(into), re_source(into)]

  defp re_source(into) do
    if :rand.uniform(3) == 1,
      do: {:lit, pick(@re_literals[into])},
      else: {:tag, pick(re_sources(into))}
  end

  defp re_nonzero({:lit, n}) when n == 0, do: {:lit, 0.5}
  defp re_nonzero(source), do: source
  defp re_nonnegative({:lit, n}) when n < 0, do: {:lit, -n}
  defp re_nonnegative(source), do: source

  defp re_text({contact, instructions, coil}) do
    Enum.join(
      re_contact(contact) ++
        Enum.map(instructions, &re_instruction_text/1) ++ if(coil, do: ["ote #{coil}"], else: []),
      " "
    )
  end

  defp re_contact(nil), do: []
  defp re_contact({c, tag}), do: ["#{c} #{tag}"]

  defp re_instruction_text({op, sources, destination}) when is_list(sources),
    do: Enum.join(["#{op}" | Enum.map(sources, &re_operand_text/1)] ++ [destination], " ")

  defp re_instruction_text({op, source, destination}), do: "#{op} #{source} #{destination}"

  defp re_operand_text({:lit, n}) when is_float(n), do: Float.to_string(n)
  defp re_operand_text({:lit, n}), do: Integer.to_string(n)
  defp re_operand_text({:tag, tag}), do: tag

  defp re_declarations(spec),
    do: [
      "var_input g bool",
      "var_input x0 real",
      "var_input x1 lreal",
      "var_input i0 int",
      "var_input d0 dint",
      "var v0 real #{re_operand_text({:lit, spec.inits["v0"]})}",
      "var v1 lreal #{re_operand_text({:lit, spec.inits["v1"]})}",
      "var_output y0 real",
      "var_output y1 lreal",
      "var_output k0 int",
      "var_output k1 dint",
      "var_output ok0 bool",
      "var_output ok1 bool"
    ]

  defp re_source_text(spec),
    do: Enum.join(re_declarations(spec) ++ Enum.map(spec.rungs, &re_text/1), "\n")

  defp re_program(spec) do
    {:ok, program} = Logex.compile(re_source_text(spec), name: "re")
    program
  end

  # ---- the oracle: IEEE 754's rounding and IEC's rules, restated -----------------------

  # A single: the nearest binary32 value to a double, by the BEAM's own 32-bit encoding,
  # which rounds to even, below the least magnitude that rounds to infinity.
  defp re_single(x) do
    <<y::float-32>> = <<x::float-32>>
    y
  end

  # A value stored into a real type, with its power: past the type's largest finite value
  # saturated there, the sign kept, with no power; −0.0 and a magnitude below the smallest
  # normal value 0.0, with power (decision 150); a `real` rounded to its single.
  defp re_store(:real, x) when abs(x) >= @re_single_past do
    re_reached(:saturated_real)
    {false, re_saturated(x)}
  end

  defp re_store(:real, x) do
    y = re_single(x * 1.0)
    reached_when(y != x, :re_reach, :single_rounded)
    {true, re_flushed(y, @re_single_min, :flushed_real)}
  end

  defp re_store(:lreal, {:overflow, sign}) do
    re_reached(:saturated_lreal)
    {false, sign * @re_double_max}
  end

  defp re_store(:lreal, x), do: {true, re_flushed(x * 1.0, @re_double_min, :flushed_lreal)}

  defp re_flushed(y, _min, _flush) when y === -0.0 do
    re_reached(:negative_zero)
    0.0
  end

  defp re_flushed(y, min, flush) when y != 0 and abs(y) < min do
    re_reached(flush)
    0.0
  end

  defp re_flushed(y, _min, _flush), do: y

  # An lreal's result past a double's range, which the BEAM raises on, by its sign.
  defp re_computed(fun, sign) do
    fun.()
  rescue
    ArithmeticError -> {:overflow, sign}
  end

  defp re_sign(x) when x < 0, do: -1
  defp re_sign(_x), do: 1

  defp re_initial(spec) do
    Map.merge(
      %{
        "g" => 0,
        "x0" => 0.0,
        "x1" => 0.0,
        "i0" => 0,
        "d0" => 0,
        "y0" => 0.0,
        "y1" => 0.0,
        "k0" => 0,
        "k1" => 0,
        "ok0" => 0,
        "ok1" => 0
      },
      %{
        "v0" => elem(re_store(:real, spec.inits["v0"]), 1),
        "v1" => elem(re_store(:lreal, spec.inits["v1"]), 1)
      }
    )
  end

  defp re_scan(spec, env) do
    {env, faults, _line} =
      Enum.reduce(spec.rungs, {env, [], length(re_declarations(spec)) + 1}, fn rung,
                                                                               {env, faults, line} ->
        {env, more} = re_rung_run(rung, env, line)
        {env, faults ++ more, line + 1}
      end)

    {env, faults}
  end

  defp re_rung_run({contact, instructions, coil}, env, line) do
    power = re_powered(contact, env)
    reached_when(not power, :re_reach, :de_energised)

    {powered, env, faults} =
      Enum.reduce(instructions, {power, env, []}, fn instruction, {now, env, faults} ->
        re_run(instruction, now, env, line, faults)
      end)

    env = coil_written(coil, env, powered)
    {env, Enum.reverse(faults)}
  end

  defp re_powered(nil, _env), do: true
  defp re_powered({:xic, tag}, env), do: env[tag] == 1
  defp re_powered({:xio, tag}, env), do: env[tag] != 1

  defp re_run(_instruction, false, env, _line, faults), do: {false, env, faults}

  defp re_run({op, source, destination}, true, env, _line, faults) when is_binary(source) do
    {power, value} = re_converted(op, env[source])
    {power, Map.put(env, destination, value), faults}
  end

  defp re_run({op, sources, destination}, true, env, line, faults) do
    into = @re_types[destination]
    values = Enum.map(sources, &re_value(&1, env, into))

    reached_when(
      Enum.any?(sources, &match?({:tag, tag} when tag in ["i0", "d0"], &1)),
      :re_reach,
      :widened_int
    )

    re_arithmetic(op, values, {into, destination, line}, env, faults)
  end

  # A real literal is a value of the real its instruction computes in, its destination's
  # (M5-10's review, decision 219): a `real`'s 0.1 the single nearest it, and an integer
  # literal the integer it spells; one a write would flush to 0.0 is refused (decision
  # 216), so none is drawn, and 1.2e-38, just above a single's smallest normal, is drawn.
  defp re_value({:lit, n}, _env, into) when is_float(n), do: re_literal(into, n)
  defp re_value({:lit, n}, _env, _into), do: n
  defp re_value({:tag, tag}, env, _into), do: Map.fetch!(env, tag)

  defp re_literal(:real, x), do: re_normal(re_single(x), @re_single_min)
  defp re_literal(:lreal, x), do: re_normal(x, @re_double_min)

  defp re_normal(x, min) when abs(x) < min, do: 0.0
  defp re_normal(x, _min), do: x

  # A zero divisor writes 0.0 with no power and the minor fault (decision 150); a negative
  # root 0.0 with no power and `:negative_sqrt`, reading the source (decision 164).
  defp re_arithmetic(:div, [_a, b], {_into, destination, line}, env, faults) when b == 0 do
    re_reached(:div_by_zero)
    {false, Map.put(env, destination, 0.0), [{:divide_by_zero, :div, line, nil} | faults]}
  end

  defp re_arithmetic(:sqrt, [a], {_into, destination, line}, env, faults) when a < 0 do
    re_reached(:negative_sqrt)
    {false, Map.put(env, destination, 0.0), [{:negative_sqrt, :sqrt, line, a} | faults]}
  end

  defp re_arithmetic(op, values, {into, destination, _line}, env, faults) do
    {power, value} = re_store(into, re_exact(op, values, into))
    {power, Map.put(env, destination, value), faults}
  end

  # Each operation on the doubles the sources widen to, an integer's exactly where it is
  # one, computed once and rounded once into its destination's type; an lreal's past the
  # double's range an overflow of its sign.
  # An overflow of a sum or a difference comes only of two values of one sign, the first's.
  defp re_exact(:add, [a, b], into), do: re_in(into, fn -> a + b end, re_sign(a))
  defp re_exact(:sub, [a, b], into), do: re_in(into, fn -> a - b end, re_sign(a))
  defp re_exact(:mul, [a, b], into), do: re_in(into, fn -> a * b end, re_sign(a) * re_sign(b))
  defp re_exact(:div, [a, b], into), do: re_in(into, fn -> a / b end, re_sign(a) * re_sign(b))
  defp re_exact(:neg, [a], _into), do: -a
  defp re_exact(:abs, [a], _into), do: abs(a)
  defp re_exact(:sqrt, [a], _into), do: :math.sqrt(a)

  # A `real`'s sources are singles and small integers, whose results a double holds.
  defp re_in(:lreal, fun, sign), do: re_computed(fun, sign)
  defp re_in(:real, fun, _sign), do: fun.()

  # IEC's conversions, restated: into an integer, the nearest, a tie to the even
  # neighbour, wrapped into the target by its remainder 2^N, with no power where it did not
  # fit (decisions 148 and 161); a truncation toward zero, wrapped so too (decision 162);
  # and between the reals, the nearest value of the target (decision 150).
  defp re_converted(op, value),
    do: re_converted_as(Atom.to_string(op) |> String.split(["_to_", "_trunc_"]), op, value)

  defp re_converted_as([_from, "lreal"], _op, value), do: re_store(:lreal, value)
  defp re_converted_as([_from, "real"], _op, value), do: re_narrowed(value)

  defp re_converted_as([from, to], op, value),
    do: re_integer(op, from, value, String.to_atom(to))

  defp re_narrowed(value) do
    re_reached(:narrowed)
    re_store(:real, value)
  end

  defp re_integer(op, _from, value, to) do
    truncating = String.contains?(Atom.to_string(op), "_trunc_")
    whole = re_whole(truncating, value)
    {bits, low, high} = re_range(to)
    re_fitted(whole in low..high//1, whole, {truncating, bits, low})
  end

  defp re_whole(true, value), do: trunc(value)
  defp re_whole(false, value), do: re_even(value)

  defp re_fitted(true, whole, _range), do: {true, whole}

  defp re_fitted(false, whole, {truncating, bits, low}) do
    re_reached(re_wrap_reach(truncating))
    span = Integer.pow(2, bits)
    r = Integer.mod(whole - low, span) + low
    {false, r}
  end

  defp re_wrap_reach(true), do: :truncation_wrapped
  defp re_wrap_reach(false), do: :conversion_wrapped

  defp re_range(:int), do: {16, -32_768, 32_767}
  defp re_range(:dint), do: {32, -2_147_483_648, 2_147_483_647}

  # The nearest integer, a tie to the even one, from the floor and the fraction left.
  defp re_even(value) do
    floor = floor(value)
    re_rounded(value - floor, floor)
  end

  defp re_rounded(fraction, floor) when fraction > 0.5, do: floor + 1
  defp re_rounded(fraction, floor) when fraction < 0.5, do: floor

  defp re_rounded(_tie, floor) do
    re_reached(:rounded_tie)
    re_tie(rem(floor, 2), floor)
  end

  defp re_tie(0, floor), do: floor
  defp re_tie(_odd, floor), do: floor + 1

  defp re_saturated(x) when x > 0, do: @re_single_max
  defp re_saturated(_x), do: -@re_single_max

  defp re_fault({kind, instruction, line, read}),
    do: %Logex.Fault{
      severity: :minor,
      kind: kind,
      instruction: instruction,
      path: nil,
      file: nil,
      line: line,
      read: read
    }

  defp re_outputs(env), do: Map.take(env, ~w(y0 y1 k0 k1 ok0 ok1))

  # A host's input: a real's drawn from its pool, an integer's from its type's, each stored
  # by the scan as its type's nearest value.
  defp re_inputs do
    %{
      "g" => pick([1, 1, 1, 0]),
      "x0" => pick(@re_pool.real),
      "x1" => pick(@re_pool.lreal),
      "i0" => pick(@re_pool.int),
      "d0" => pick(@re_pool.dint)
    }
  end

  defp re_taken(inputs),
    do: %{
      inputs
      | "x0" => elem(re_store(:real, inputs["x0"]), 1),
        "x1" => elem(re_store(:lreal, inputs["x1"]), 1)
    }

  # Every real a state holds is one of its type's values: a float, never −0.0, an
  # infinity or a subnormal, a `real`'s a single.
  defp re_held?(env),
    do:
      Enum.all?(@re_types, fn
        {name, :real} ->
          re_value?(env[name], @re_single_min) and re_single(env[name]) === env[name]

        {name, :lreal} ->
          re_value?(env[name], @re_double_min)

        {name, _integer} ->
          is_integer(env[name])
      end)

  defp re_value?(x, min), do: is_float(x) and x !== -0.0 and (x === 0.0 or abs(x) >= min)

  # ---- the walks ------------------------------------------------------------------------

  defp re_lone(spec, program, scans) do
    Enum.reduce(1..scans, {spec, program, Runtime.instance(program), re_initial(spec)}, fn
      n, {spec, program, state, model} ->
        {state, model} = re_maybe_restart(n == div(scans, 3), spec, program, state, model)
        {spec, program, state} = re_maybe_edit(n == div(scans, 2), spec, program, state)
        inputs = re_inputs()
        {model, faults} = re_scan(spec, Map.merge(model, re_taken(inputs)))

        {outputs, state} =
          Runtime.call(program, state, inputs, %Scan{now: state.now + 10, first: state.first})

        assert outputs === re_outputs(model), re_source_text(spec) <> "\n" <> inspect(inputs)
        assert state.env === model, re_source_text(spec) <> "\n" <> inspect(inputs)
        assert state.faults == Enum.map(faults, &re_fault/1), re_source_text(spec)
        assert re_held?(state.env)
        {spec, program, state, model}
    end)
  end

  defp re_maybe_restart(false, _spec, _program, state, model), do: {state, model}

  defp re_maybe_restart(true, spec, program, state, model) do
    restarted = Runtime.restart(program, state, pick([:cold, :warm]))
    model = Map.merge(re_initial(spec), Map.take(model, @re_inputs))
    assert restarted.env === model
    re_reached(:restarted)
    {restarted, model}
  end

  defp re_maybe_edit(false, spec, program, state), do: {spec, program, state}

  # An edit to another program of the same tags and initial values keeps every value as it
  # was, each compared exactly.
  defp re_maybe_edit(true, spec, program, state) do
    candidate_spec = %{re_spec() | inits: spec.inits}
    candidate = re_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, switched, report} = Edit.test(edit, state)
    {_program, switched, _report} = Edit.assemble(edit, switched)
    refute Enum.any?(report, &match?({:initial_changed, _, _}, &1))
    assert switched.env === state.env
    re_reached(:edit_kept)
    {candidate_spec, candidate, switched}
  end

  # A resource whose instance's real inputs come from real and lreal input points, each
  # stored as its nearest value, and whose faults are events.
  defp re_resource(spec, program, cycles) do
    config =
      Logex.Configuration.new!(
        name: "plant",
        programs: [program],
        tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
        globals:
          for(
            {name, i} <- Enum.with_index(@re_inputs),
            do: %Logex.Configuration.Global{
              name: name,
              type: Map.get(@re_types, name, :bool),
              at: "panel.i.#{i}"
            }
          ),
        instances: [%Logex.Configuration.Instance{name: "m1", type: "re", task: "fast"}],
        connections:
          for(
            input <- @re_inputs,
            do: %Logex.Configuration.Connection{instance: "m1", member: input, to: input}
          )
      )

    Enum.reduce(1..cycles, {Runtime.start(config), re_initial(spec), 0}, fn
      _, {rt, m1, now} ->
        sample = re_inputs()
        {m1, faults} = re_scan(spec, Map.merge(m1, re_taken(sample)))
        {rt, _outputs, events} = Runtime.cycle(rt, cycle_elapsed(now), sample)
        at = now
        now = cycle_now(now)

        assert events ==
                 [{:ran, "fast", "m1", at}] ++
                   Enum.map(faults, &{:fault, "fast", "m1", re_fault(&1)})

        reached_when(faults != [], :re_reach, :event_fault)
        %Runtime{instances: %{"m1" => s1}} = rt
        assert s1.env === m1
        for input <- ~w(x0 x1), do: assert(Runtime.get!(rt, input) === m1[input])
        {rt, m1, now}
    end)
  end
end
