Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.ArrayWalk do
  @moduledoc """
  Arrays of one, two and three dimensions, elements subscripted by tags and arrays of
  instances, run over random programs, inputs and scans, under
  `api_contract_test.exs`'s contract.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    ay_rung ay_source ay_value ia_rungs ia_spec ts_inputs ts_rung
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Edit, Runtime, Scan}
  import Logex.ApiContract.Helper

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # ---- M5-11: arrays of one, two and three dimensions, literal subscripts ---------------

  # PLAN M5-11: a program of arrays drawn at one, two and three dimensions, of an integer
  # type and of bools, each element read and written by literal subscripts, `move` and
  # `add` between elements, a var_input array the host sets whole as a list, a var_output
  # array given as one, a one-shot on an element, over scans, restarts, host mistakes and
  # online edits of an initial list, and in a resource connected whole and element by
  # element, against an oracle that knows nothing of logex: each array a map of its
  # elements by their subscripts, the rightmost varying fastest (1756-PM004L p.35), and
  # each value wrapped into its type's width.
  @ay_reach [
    :one_dimension,
    :two_dimensions,
    :three_dimensions,
    :element_read,
    :element_written,
    :wrapped,
    :one_shot_fired,
    :host_list,
    :host_refused,
    :restarted,
    :initial_changed,
    :resource_element,
    :resource_whole,
    # The maintainer's answers of 2026-10-23: a bit of an element read and written
    # (decision 221), a host's element key (decision 222) and an element of a global
    # array at a connection's far end (decision 223).
    :element_bit_read,
    :element_bit_written,
    :host_element,
    :resource_far_element
  ]

  @ay_types %{int: {16, :signed}, dint: {32, :signed}, usint: {8, :unsigned}}

  test "arrays of one, two and three dimensions run as their text says, element by element, " <>
         "alone, across a restart, a host mistake and an edit, and in a resource" do
    :rand.seed(:exsss, {2026, 10, 511})

    for _ <- 1..150 do
      spec = ay_spec()
      program = ay_program(spec)
      ay_lone(spec, program, 12)
      ay_resource(spec, program, 4)
    end

    assert Process.get(:ay_reach, MapSet.new()) == MapSet.new(@ay_reach)
  end

  defp ay_reached(name), do: reached(:ay_reach, name)

  defp ay_dims, do: for(_ <- 1..Enum.random(1..3), do: Enum.random(1..3))

  defp ay_spec do
    type = pick(Map.keys(@ay_types) |> Enum.sort())
    dims = %{"a" => ay_dims(), "i" => ay_dims(), "o" => ay_dims(), "b" => [Enum.random(1..3)]}

    for {_name, d} <- dims do
      ay_reached(Enum.at([:one_dimension, :two_dimensions, :three_dimensions], length(d) - 1))
    end

    initial = for _ <- ay_indexes(dims["a"]), do: ay_value(type)

    %{
      type: type,
      dims: dims,
      initial: initial,
      rungs: for(at <- 0..Enum.random(0..4), do: ay_rung(type, dims, at))
    }
  end

  # Every index of an array of `dims`, the rightmost subscript fastest, restated.
  defp ay_indexes([n]), do: for(i <- 0..(n - 1), do: [i])
  defp ay_indexes([n | dims]), do: for(i <- 0..(n - 1), rest <- ay_indexes(dims), do: [i | rest])

  defp ay_value(type) do
    {bits, sign} = @ay_types[type]

    case sign do
      :signed -> Enum.random(-Bitwise.bsl(1, bits - 1)..(Bitwise.bsl(1, bits - 1) - 1))
      :unsigned -> Enum.random(0..(Bitwise.bsl(1, bits) - 1))
    end
  end

  defp ay_wrap(type, value) do
    {bits, sign} = @ay_types[type]
    low = Integer.mod(value, Bitwise.bsl(1, bits))
    ay_signed(sign == :signed and low >= Bitwise.bsl(1, bits - 1), low, bits)
  end

  defp ay_signed(true, low, bits), do: low - Bitwise.bsl(1, bits)
  defp ay_signed(false, low, _bits), do: low

  defp ay_element(dims, array), do: {array, pick(ay_indexes(dims[array]))}

  defp ay_source(type, dims) do
    case :rand.uniform(4) do
      1 -> {:lit, ay_value(type)}
      _ -> {:el, ay_element(dims, pick(["a", "i", "o"]))}
    end
  end

  defp ay_rung(type, dims, at) do
    contact =
      pick([
        nil,
        {:go},
        {:bit, ay_element(dims, "b")},
        {:ebit, ay_element(dims, pick(["a", "i", "o"])), ay_bit(type)}
      ])

    case :rand.uniform(6) do
      1 ->
        {:ons, contact, at, ay_element(dims, "b")}

      2 ->
        {:coil, contact, ay_element(dims, pick(["a", "o"])), ay_bit(type)}

      _ ->
        instructions =
          for _ <- 1..Enum.random(1..2) do
            destination = ay_element(dims, pick(["a", "o"]))

            case :rand.uniform(2) do
              1 -> {:move, [ay_source(type, dims)], destination}
              2 -> {:add, [ay_source(type, dims), ay_source(type, dims)], destination}
            end
          end

        {:run, contact, instructions}
    end
  end

  defp ay_name({array, index}), do: "#{array}[#{Enum.join(index, ",")}]"

  defp ay_bit(type), do: Enum.random(0..(elem(@ay_types[type], 0) - 1))

  # Bit n of a value in its type's width, two's complement where signed, restated.
  defp ay_bit_of(type, value, n),
    do:
      rem(div(Integer.mod(value, Bitwise.bsl(1, elem(@ay_types[type], 0))), Bitwise.bsl(1, n)), 2)

  defp ay_with_bit(type, value, n, b),
    do:
      ay_wrap(type, value - ay_bit_of(type, value, n) * Bitwise.bsl(1, n) + b * Bitwise.bsl(1, n))

  defp ay_operand({:lit, n}), do: Integer.to_string(n)
  defp ay_operand({:el, element}), do: ay_name(element)

  defp ay_contact(nil), do: []
  defp ay_contact({:go}), do: ["xic go"]
  defp ay_contact({:bit, element}), do: ["xic #{ay_name(element)}"]
  defp ay_contact({:ebit, element, n}), do: ["xic #{ay_name(element)}.#{n}"]

  defp ay_text({:ons, contact, at, bit}),
    do: Enum.join(ay_contact(contact) ++ ["ons edges[#{at}]", "ote #{ay_name(bit)}"], " ")

  defp ay_text({:coil, contact, element, n}),
    do: Enum.join(ay_contact(contact) ++ ["ote #{ay_name(element)}.#{n}"], " ")

  defp ay_text({:run, contact, instructions}),
    do:
      Enum.join(
        ay_contact(contact) ++
          Enum.map(instructions, fn {op, sources, destination} ->
            Enum.join(["#{op}" | Enum.map(sources, &ay_operand/1)] ++ [ay_name(destination)], " ")
          end),
        " "
      )

  defp ay_word(type, dims), do: "#{type}[#{Enum.join(dims, ",")}]"

  defp ay_source_text(spec) do
    declarations = [
      "var_input go bool",
      "var_input i #{ay_word(spec.type, spec.dims["i"])}",
      "var a #{ay_word(spec.type, spec.dims["a"])} #{Enum.join(spec.initial, " ")}",
      "var b #{ay_word(:bool, spec.dims["b"])}",
      "var edges bool[5]",
      "var_output o #{ay_word(spec.type, spec.dims["o"])}"
    ]

    Enum.join(declarations ++ Enum.map(spec.rungs, &ay_text/1), "\n")
  end

  defp ay_program(spec) do
    {:ok, program} = Logex.compile(ay_source_text(spec), name: "ay")
    program
  end

  # The oracle's state: each array a map of its elements by index, restated.
  defp ay_start(spec, inputs) do
    zeros = fn dims -> Map.new(ay_indexes(dims), &{&1, 0}) end

    %{
      "a" => Map.new(Enum.zip(ay_indexes(spec.dims["a"]), spec.initial)),
      "i" => inputs,
      "o" => zeros.(spec.dims["o"]),
      "b" => zeros.(spec.dims["b"]),
      "edges" => zeros.([5]),
      "go" => 0,
      type: spec.type
    }
  end

  defp ay_read(_model, {:lit, n}), do: n

  defp ay_read(model, {:el, {array, index}}) do
    ay_reached(:element_read)
    Map.fetch!(model[array], index)
  end

  defp ay_write(model, {array, index}, value) do
    ay_reached(:element_written)
    put_in(model, [array, index], value)
  end

  defp ay_power(_model, nil), do: true
  defp ay_power(model, {:go}), do: model["go"] == 1
  defp ay_power(model, {:bit, {array, index}}), do: Map.fetch!(model[array], index) == 1

  defp ay_power(model, {:ebit, {array, index}, n}) do
    ay_reached(:element_bit_read)
    ay_bit_of(model.type, Map.fetch!(model[array], index), n) == 1
  end

  defp ay_scan(spec, model, first) do
    Enum.reduce(spec.rungs, model, fn
      {:coil, contact, {array, index}, n}, model ->
        ay_reached(:element_bit_written)
        b = bit(ay_power(model, contact))

        put_in(
          model,
          [array, index],
          ay_with_bit(spec.type, Map.fetch!(model[array], index), n, b)
        )

      {:ons, contact, at, bit}, model ->
        power = ay_power(model, contact)
        stored = model["edges"][[at]] == 1
        pulse = power and not stored and not first
        reached_when(pulse, :ay_reach, :one_shot_fired)
        model = put_in(model, ["edges", [at]], bit(power))
        ay_write(model, bit, bit(pulse))

      {:run, contact, instructions}, model ->
        {_power, model} =
          Enum.reduce(instructions, {ay_power(model, contact), model}, fn
            _instruction, {false, model} ->
              {false, model}

            {:move, [source], destination}, {true, model} ->
              {true, ay_write(model, destination, ay_read(model, source))}

            {:add, [x, y], destination}, {true, model} ->
              sum = ay_read(model, x) + ay_read(model, y)
              wrapped = ay_wrap(spec.type, sum)
              reached_when(wrapped != sum, :ay_reach, :wrapped)
              {wrapped == sum, ay_write(model, destination, wrapped)}
          end)

        model
    end)
  end

  # A map of an array's elements as a host is given it, a list of lists, restated.
  defp ay_listed(elements, [_n]), do: elements |> Enum.sort() |> Enum.map(&elem(&1, 1))

  defp ay_listed(elements, [n | dims]),
    do:
      for(
        row <- 0..(n - 1),
        do:
          ay_listed(
            for({[^row | rest], v} <- elements, into: %{}, do: {rest, v}),
            dims
          )
      )

  defp ay_input(spec) do
    Map.new(ay_indexes(spec.dims["i"]), &{&1, ay_value(spec.type)})
  end

  defp ay_lone(spec, program, scans) do
    # The instance's input image starts at its zeros, which a host's element key keeps
    # but for the element it names (decision 222).
    state = Runtime.instance(program)
    model = ay_start(spec, Map.new(ay_indexes(spec.dims["i"]), &{&1, 0}))
    now = 0

    Enum.reduce(1..scans, {state, model, now, true}, fn _scan, acc ->
      ay_lone_step(:rand.uniform(8), acc, {spec, program})
    end)
  end

  # A host's list of the wrong length or shape is refused, the state unchanged.
  defp ay_lone_step(1, {state, model, now, first}, {spec, program}) do
    ay_reached(:host_refused)

    wrong =
      pick([
        [],
        :x,
        ay_listed(model["i"], spec.dims["i"]) ++ [0],
        [ay_listed(model["i"], spec.dims["i"])]
      ])

    assert_raise ArgumentError, ~r/^input `i/, fn ->
      Runtime.call(program, state, %{"i" => wrong}, %Scan{now: now, first: first})
    end

    {state, model, now, first}
  end

  defp ay_lone_step(2, {state, model, now, _first}, {spec, program}) do
    ay_reached(:restarted)
    state = Runtime.restart(program, state, :cold)
    {state, ay_start(spec, model["i"]), now, true}
  end

  # An edit that changes the initial list of `a` reports each element changed.
  defp ay_lone_step(3, {state, model, now, first}, {spec, program}) do
    changed = for v <- spec.initial, do: pick([v, ay_value(spec.type)])
    candidate = ay_program(%{spec | initial: changed})
    {:ok, edit, forecast} = Logex.Edit.accept(program, candidate, state)

    expected =
      for {index, old, new} <- Enum.zip([ay_indexes(spec.dims["a"]), spec.initial, changed]),
          old != new,
          do: {:initial_changed, ay_name({"a", index}), {old, new}}

    reached_when(expected != [], :ay_reach, :initial_changed)
    assert Enum.filter(forecast, &match?({:initial_changed, _, _}, &1)) == expected
    assert Logex.Edit.stage(edit) == :accepted
    {state, model, now, first}
  end

  defp ay_lone_step(_scan, {state, model, now, first}, {spec, program}) do
    go = :rand.uniform(2) - 1
    {inputs, host} = ay_host(:rand.uniform(4), go, model, spec)

    {outputs, state} =
      Runtime.call(program, state, host, %Scan{now: now + 10, first: first})

    model = ay_scan(spec, %{model | "go" => go, "i" => inputs}, first)
    assert outputs == %{"o" => ay_listed(model["o"], spec.dims["o"])}, ay_source_text(spec)

    for array <- ["a", "b", "o"] do
      assert ay_tupled(ay_listed(model[array], spec.dims[array])) == state.env[array]
    end

    {state, model, now + 10, false}
  end

  # Decision 222: one element set by its name, every other kept.
  defp ay_host(1, go, model, spec) do
    ay_reached(:host_element)
    index = pick(ay_indexes(spec.dims["i"]))
    value = ay_value(spec.type)
    {Map.put(model["i"], index, value), %{"go" => go, ay_name({"i", index}) => value}}
  end

  defp ay_host(_list, go, model, spec) do
    ay_reached(:host_list)
    inputs = ay_host_list(:rand.uniform(3), spec, model)
    {inputs, %{"go" => go, "i" => ay_listed(inputs, spec.dims["i"])}}
  end

  defp ay_host_list(1, spec, _model), do: ay_input(spec)
  defp ay_host_list(_kept, _spec, model), do: model["i"]

  defp ay_tupled(list) when is_list(list), do: list |> Enum.map(&ay_tupled/1) |> List.to_tuple()
  defp ay_tupled(value), do: value

  # In a resource: `i` connected whole to a global array, or element by element, half the
  # time each, and `o` whole to another, `get/2` reading each by its path.
  defp ay_connected(1, {_spec, _inputs, word, listed}) do
    ay_reached(:resource_whole)
    {"m1.i gi\n", "var_global gi #{word} #{listed}\n"}
  end

  defp ay_connected(2, {spec, inputs, _word, _listed}) do
    ay_reached(:resource_element)

    {Enum.map_join(ay_indexes(spec.dims["i"]), &"#{ay_name({"m1.i", &1})} #{inputs[&1]}\n"), ""}
  end

  # Decision 223: each element from an element of a global array, the global's elements in
  # reverse order.
  defp ay_connected(3, {spec, inputs, word, _listed}) do
    ay_reached(:resource_far_element)
    indexes = ay_indexes(spec.dims["i"])
    reversed = Enum.join(Enum.map(Enum.reverse(indexes), &inputs[&1]), " ")

    {Enum.map_join(Enum.zip(indexes, Enum.reverse(indexes)), fn {index, far} ->
       "#{ay_name({"m1.i", index})} #{ay_name({"gi", far})}\n"
     end), "var_global gi #{word} #{reversed}\n"}
  end

  defp ay_resource(spec, program, cycles) do
    inputs = ay_input(spec)
    word = ay_word(spec.type, spec.dims["i"])
    listed = Enum.join(Enum.map(ay_indexes(spec.dims["i"]), &inputs[&1]), " ")

    {connection, globals} = ay_connected(:rand.uniform(3), {spec, inputs, word, listed})

    text =
      "var_global go bool\n" <>
        globals <>
        "var_global go_out #{ay_word(spec.type, spec.dims["o"])}\n" <>
        "program m1 ay\nm1.go go\nm1.o go_out\n" <> connection

    {:ok, config} = Logex.Configuration.compile("c", text, %{"ay" => program})
    runtime = Runtime.start(config)

    Enum.reduce(1..cycles, {runtime, ay_start(spec, inputs), true}, fn _,
                                                                       {runtime, model, first} ->
      {runtime, _outputs, _events} = Runtime.cycle(runtime, 10, %{})
      model = ay_scan(spec, model, first)
      assert Runtime.get!(runtime, "go_out") == ay_listed(model["o"], spec.dims["o"])
      assert Runtime.get!(runtime, "m1.a") == ay_listed(model["a"], spec.dims["a"])
      {index, value} = pick(Enum.to_list(model["a"]))
      assert Runtime.get!(runtime, ay_name({"m1.a", index})) == value
      {runtime, model, false}
    end)
  end

  # ---- M5-12: tag subscripts and the index fault -----------------------------------------

  # PLAN M5-12: a program of arrays of one, two and three dimensions whose elements are read
  # and written through subscripts held in tags of a width drawn from four, beside literal
  # ones, each tag's value drawn now and then outside its dimension, below 0 too: `move`
  # and `add` between elements and literals, coils `ote`, `otl` and `otu` on a bool array's
  # element and contacts on one, over scans and restarts, alone and in a resource, against
  # an oracle restated from the text that knows nothing of logex: each array a map of its
  # elements, an element whose subscript is outside its dimension the instruction's major
  # fault, with every subscript read, the instruction doing nothing and passing no power,
  # a de-energised `otl` or `otu` checking nothing and a de-energised `ote` checking as it
  # writes its 0 (decision 153; 1756-RM018A pp.86-87, p.884).
  @ts_reach [
    :one_dimension,
    :two_dimensions,
    :three_dimensions,
    :read,
    :written,
    :mixed,
    :read_fault,
    :write_fault,
    :negative,
    :contact_fault,
    :ote_false_fault,
    :latch_false_unchecked,
    :restarted,
    :resource_fault
  ]

  test "elements subscripted by tags run as their text says, a subscript out of range the " <>
         "instruction's major fault, alone, across a restart and in a resource" do
    :rand.seed(:exsss, {2026, 10, 512})

    for _ <- 1..80 do
      spec = ts_spec()
      program = ts_program(spec)
      ts_lone(spec, program, 10)
      ts_resource(spec, program, 3)
    end

    assert Process.get(:ts_reach, MapSet.new()) == MapSet.new(@ts_reach)
  end

  defp ts_reached(name), do: reached(:ts_reach, name)

  defp ts_spec do
    dims = for _ <- 1..Enum.random(1..3), do: Enum.random(1..3)
    ts_reached(Enum.at([:one_dimension, :two_dimensions, :three_dimensions], length(dims) - 1))
    bools = [Enum.random(1..4)]
    spec = %{index: pick([:sint, :int, :usint, :dint]), dims: %{"a" => dims, "b" => bools}}
    Map.put(spec, :rungs, for(_ <- 1..Enum.random(1..5), do: ts_rung(spec)))
  end

  # A subscript: a literal within its dimension, or one of the three tags.
  defp ts_subscripts(dims),
    do:
      for(
        {count, at} <- Enum.with_index(dims),
        do: pick([{:lit, Enum.random(0..(count - 1))}, {:tag, "s#{at}"}, {:tag, "s#{at}"}])
      )

  # An element with at least one tag subscript, half the time, or literal ones alone.
  defp ts_element(spec, array) do
    subscripts = ts_subscripts(spec.dims[array])
    {array, subscripts}
  end

  defp ts_rung(spec) do
    contact = pick([nil, :go, {:b, ts_element(spec, "b")}])

    case :rand.uniform(4) do
      1 ->
        {:coil, contact, pick([:ote, :otl, :otu]), ts_element(spec, "b")}

      2 ->
        {:add, contact, ts_source(spec), ts_source(spec), ts_element(spec, "a")}

      _ ->
        {:move, contact, ts_source(spec), ts_element(spec, "a")}
    end
  end

  defp ts_source(spec), do: pick([{:lit, Enum.random(-9..9)}, {:el, ts_element(spec, "a")}])

  defp ts_name({array, subscripts}),
    do:
      "#{array}[#{Enum.map_join(subscripts, ",", fn
        {:lit, n} -> Integer.to_string(n)
        {:tag, name} -> name
      end)}]"

  defp ts_operand({:lit, n}), do: Integer.to_string(n)
  defp ts_operand({:el, element}), do: ts_name(element)

  defp ts_contact(nil), do: []
  defp ts_contact(:go), do: ["xic go"]
  defp ts_contact({:b, element}), do: ["xic #{ts_name(element)}"]

  defp ts_text({:coil, contact, coil, element}),
    do: Enum.join(ts_contact(contact) ++ ["#{coil} #{ts_name(element)}"], " ")

  defp ts_text({:add, contact, x, y, element}),
    do:
      Enum.join(
        ts_contact(contact) ++ ["add #{ts_operand(x)} #{ts_operand(y)} #{ts_name(element)}"],
        " "
      )

  defp ts_text({:move, contact, x, element}),
    do: Enum.join(ts_contact(contact) ++ ["move #{ts_operand(x)} #{ts_name(element)}"], " ")

  @ts_head 6

  defp ts_source_text(spec) do
    a = Enum.join(spec.dims["a"], ",")
    b = Enum.join(spec.dims["b"], ",")

    Enum.join(
      [
        "var_input go bool",
        "var_input s0 #{spec.index}",
        "var_input s1 #{spec.index}",
        "var_input s2 #{spec.index}",
        "var a dint[#{a}]",
        "var b bool[#{b}]"
      ] ++ Enum.map(spec.rungs, &ts_text/1),
      "\n"
    )
  end

  defp ts_program(spec) do
    {:ok, program} = Logex.compile(ts_source_text(spec), name: "ts")
    program
  end

  # Restated: every index of an array of `dims`, the rightmost subscript fastest.
  defp ts_indexes([n]), do: for(i <- 0..(n - 1), do: [i])
  defp ts_indexes([n | dims]), do: for(i <- 0..(n - 1), rest <- ts_indexes(dims), do: [i | rest])

  defp ts_zeros(spec),
    do:
      Map.new(["a", "b"], fn array -> {array, Map.new(ts_indexes(spec.dims[array]), &{&1, 0})} end)

  # An element's index as the scan reads it, and whether every subscript is inside its
  # dimension.
  defp ts_index({array, subscripts}, model, spec) do
    read = for subscript <- subscripts, do: ts_subscript(subscript, model)

    reached_when(
      Enum.any?(subscripts, &match?({:lit, _}, &1)) and
        Enum.any?(subscripts, &match?({:tag, _}, &1)),
      :ts_reach,
      :mixed
    )

    inside =
      Enum.zip(read, spec.dims[array]) |> Enum.all?(fn {i, count} -> i >= 0 and i < count end)

    reached_when(Enum.any?(read, &(&1 < 0)), :ts_reach, :negative)
    {read, inside}
  end

  defp ts_subscript({:lit, n}, _model), do: n
  defp ts_subscript({:tag, name}, model), do: model.inputs[name]

  # One instruction's run: `{power, model}` or a throw of its fault's subscripts.
  defp ts_get(_model, {:lit, n}, _spec), do: n

  defp ts_get(model, {:el, element}, spec),
    do: ts_got(ts_index(element, model, spec), model, element)

  defp ts_got({read, true}, model, element) do
    ts_reached(:read)
    model.arrays[elem(element, 0)][read]
  end

  defp ts_got({read, false}, _model, _element) do
    ts_reached(:read_fault)
    throw({:ts_fault, read})
  end

  defp ts_put(model, element, value, spec),
    do: ts_written(ts_index(element, model, spec), model, element, value)

  defp ts_written({read, true}, model, element, value) do
    ts_reached(:written)
    put_in(model, [:arrays, elem(element, 0), read], value)
  end

  defp ts_written({read, false}, _model, _element, _value) do
    ts_reached(:write_fault)
    throw({:ts_fault, read})
  end

  defp ts_fault(symbol, line, read),
    do: %Logex.Fault{
      severity: :major,
      kind: :index_out_of_range,
      instruction: symbol,
      path: nil,
      file: nil,
      line: line,
      read: List.to_tuple(read)
    }

  # A rung: its contact, then its instruction, each a fault recorded where its element's
  # subscript is outside its dimension, the instruction then passing no power.
  defp ts_scan(spec, model) do
    spec.rungs
    |> Enum.with_index(@ts_head + 1)
    |> Enum.reduce(%{model | faults: []}, fn {rung, line}, model ->
      {power, model} = ts_contact_power(elem(rung, 1), model, spec, line)
      ts_instruction(rung, power, model, spec, line)
    end)
    |> then(&%{&1 | faults: Enum.reverse(&1.faults)})
  end

  defp ts_run(model, symbol, line, run) do
    run.()
  catch
    {:ts_fault, read} -> {false, %{model | faults: [ts_fault(symbol, line, read) | model.faults]}}
  end

  defp ts_contact_power(nil, model, _spec, _line), do: {true, model}
  defp ts_contact_power(:go, model, _spec, _line), do: {model.inputs["go"] == 1, model}

  defp ts_contact_power({:b, element}, model, spec, line) do
    {power, model} =
      ts_run(model, :xic, line, fn -> {ts_get(model, {:el, element}, spec) == 1, model} end)

    reached_when(model.faults != [] and hd(model.faults).line == line, :ts_reach, :contact_fault)
    {power, model}
  end

  defp ts_instruction({:coil, _, :ote, element}, power, model, spec, line) do
    value = bit(power)
    before = length(model.faults)

    {_power, model} =
      ts_run(model, :ote, line, fn -> {power, ts_put(model, element, value, spec)} end)

    reached_when(not power and length(model.faults) > before, :ts_reach, :ote_false_fault)
    model
  end

  defp ts_instruction({:coil, _, coil, element}, power, model, spec, line) do
    reached_when(
      not power and elem(ts_index(element, model, spec), 1) == false,
      :ts_reach,
      :latch_false_unchecked
    )

    ts_latched(power, coil, model, {element, spec, line})
  end

  defp ts_instruction({:move, _, x, element}, true, model, spec, line),
    do:
      elem(
        ts_run(model, :move, line, fn ->
          {true, ts_put(model, element, ts_get(model, x, spec), spec)}
        end),
        1
      )

  defp ts_instruction({:add, _, x, y, element}, true, model, spec, line),
    do:
      elem(
        ts_run(model, :add, line, fn ->
          sum = ts_get(model, x, spec) + ts_get(model, y, spec)
          {true, ts_put(model, element, sum, spec)}
        end),
        1
      )

  defp ts_instruction(_instruction, false, model, _spec, _line), do: model

  defp ts_inputs(spec) do
    counts = spec.dims["a"] ++ spec.dims["b"]
    top = Enum.max(counts)
    low = if spec.index == :usint, do: 0, else: -2

    %{
      "go" => Enum.random(0..1),
      "s0" => Enum.random(low..(top + 1)),
      "s1" => Enum.random(low..(top + 1)),
      "s2" => Enum.random(low..(top + 1))
    }
  end

  defp ts_tupled(elements, dims), do: ay_tupled(ay_listed(elements, dims))

  defp ts_lone(spec, program, scans) do
    model = %{arrays: ts_zeros(spec), inputs: %{}, faults: []}

    Enum.reduce(1..scans, {Runtime.instance(program), model, 0}, fn _, acc ->
      ts_lone_step(:rand.uniform(8), acc, {spec, program})
    end)
  end

  defp ts_lone_step(1, {state, model, now}, {spec, program}) do
    ts_reached(:restarted)
    {Runtime.restart(program, state, :cold), %{model | arrays: ts_zeros(spec)}, now}
  end

  defp ts_lone_step(_scan, {state, model, now}, {spec, program}) do
    inputs = ts_inputs(spec)

    {_outputs, state} =
      Runtime.call(program, state, inputs, %Scan{now: now + 10, first: state.first})

    model = ts_scan(spec, %{model | inputs: inputs})
    source = ts_source_text(spec)
    assert state.faults == model.faults, source

    for array <- ["a", "b"],
        do:
          assert(
            state.env[array] == ts_tupled(model.arrays[array], spec.dims[array]),
            source
          )

    {state, model, now + 10}
  end

  defp ts_latched(false, _coil, model, _at), do: model

  defp ts_latched(true, coil, model, {element, spec, line}) do
    value = ts_latch_value(coil)
    elem(ts_run(model, coil, line, fn -> {true, ts_put(model, element, value, spec)} end), 1)
  end

  defp ts_latch_value(:otl), do: 1
  defp ts_latch_value(_otu), do: 0

  # In a resource, the subscripts and `go` connected to constants: each fault an event of
  # its cycle just after its scan's `{:ran, ...}`.
  defp ts_resource(spec, program, cycles) do
    inputs = ts_inputs(spec)

    text =
      "task fast interval 10 priority 1\nprogram m1 ts with fast\n" <>
        Enum.map_join(inputs, "\n", fn {name, value} -> "m1.#{name} #{value}" end)

    {:ok, config} = Logex.Configuration.compile("c", text, %{"ts" => program})
    model = %{arrays: ts_zeros(spec), inputs: inputs, faults: []}

    Enum.reduce(1..cycles, {Runtime.start(config), model, 0}, fn _, {runtime, model, elapsed} ->
      {runtime, _outputs, events} = Runtime.cycle(runtime, elapsed, %{})
      model = ts_scan(spec, model)
      [{:ran, "fast", "m1", _} | faults] = events
      reached_when(faults != [], :ts_reach, :resource_fault)
      assert faults == Enum.map(model.faults, &{:fault, "fast", "m1", &1})
      assert Runtime.get!(runtime, "m1.a") == ay_listed(model.arrays["a"], spec.dims["a"])
      {runtime, model, 10}
    end)
  end

  # ---- M5-14: arrays of instances ----------------------------------------------------------

  # PLAN M5-14: a program of an array of timers, `lt ton[...]`, of one or two dimensions, an
  # array of counters, `lc ctu[n]` or `lc ctud[n]`, and an array of a user block's
  # instances, `lb gate[n]`, each element run by literal subscripts by a rung of its own on
  # a drawn input, a ctud's element by its two sides; members read and written through a
  # tag subscript, `xic tm[k].dn`, `move cn[k].cv v` and `move 2 cn[k].pv`, and a counter's
  # reset by a literal one, `ote cn[1].r`; over scans of drawn times, restarts, host
  # mistakes and online edits that move an element's preset or change a counter's rung, and
  # in a resource read through `get/2`, against an oracle that knows nothing of logex: each
  # element a scalar instance of its type, IEC's TON, CTU and CTUD and the gate's one-shot
  # restated from the text, and a subscript outside its dimension the instruction's major
  # fault, with the subscript read (decisions 153 and 154).
  @ia_reach [
    :blocked_beside,
    :two_dimensions,
    :timed,
    :done,
    :counted,
    :counted_down,
    :reset,
    :pulsed,
    :read_through_tag,
    :written_through_tag,
    :read_fault,
    :write_fault,
    :restarted,
    :state_refused,
    :preset_moved,
    :edge_blocked,
    :resource_read
  ]

  test "arrays of instances run each element as a scalar instance of its type, alone, across a " <>
         "restart, a host mistake and an edit, and in a resource" do
    :rand.seed(:exsss, {2026, 10, 154})

    for _ <- 1..120 do
      spec = ia_spec()
      program = ia_program(spec)
      ia_lone(spec, program, 14)
      ia_resource(spec, program, 4)
    end

    # Since M6-6's review, 80 more drawn toward a counter edit, a ctud's and no timer's, so
    # that an up side blocked in the scan its down side counts comes up (`:blocked_beside`).
    for _ <- 1..80 do
      spec = %{ia_spec() | t_runs: [], c_kind: "ctud"}
      ia_lone(spec, ia_program(spec), 14)
    end

    assert Process.get(:ia_reach, MapSet.new()) == MapSet.new(@ia_reach)
  end

  defp ia_reached(name), do: reached(:ia_reach, name)

  @ia_gate """
  function_block gate
  var_input  s bool
  var_output q bool
  var e bool
  xic s ons e ote q
  """

  defp ia_gate do
    {:ok, gate} = Logex.compile(@ia_gate, name: "gate")
    gate
  end

  defp ia_spec do
    t_dims = pick([[Enum.random(1..3)], [2, 2]])
    if length(t_dims) == 2, do: ia_reached(:two_dimensions)
    n_c = Enum.random(1..3)
    n_b = Enum.random(1..2)

    t_runs =
      for index <- ts_indexes(t_dims),
          :rand.uniform(3) > 1,
          do: {index, pick(~w(e1 e2 e3)), pick([0, 20, 30, 50])}

    c_kind = pick(["ctu", "ctud"])

    c_runs =
      for i <- 0..(n_c - 1),
          :rand.uniform(3) > 1,
          do: {i, pick(~w(e1 e2 e3)), pick(~w(e1 e2 e3)), pick([1, 2, 3])}

    b_runs = for i <- 0..(n_b - 1), :rand.uniform(4) > 1, do: {i, pick(~w(e1 e2 e3))}

    %{
      t_dims: t_dims,
      n_c: n_c,
      n_b: n_b,
      c_kind: c_kind,
      t_runs: t_runs,
      c_runs: c_runs,
      b_runs: b_runs,
      reads: Enum.take_random([:dn, :acc, :cv, :pv, :reset], Enum.random(1..5))
    }
  end

  defp ia_name(array, index), do: "#{array}[#{Enum.join(index, ",")}]"

  defp ia_tagged(%{t_dims: [_]}), do: "tm[k]"
  defp ia_tagged(%{t_dims: [_, _]}), do: "tm[k,k]"

  # The rungs, in order, each with what it does, its line from 1 after the declarations.
  defp ia_rungs(spec) do
    t =
      for {index, input, pre} <- spec.t_runs,
          do: {{:ton, index, input, pre}, "xic #{input} ton #{ia_name("tm", index)} #{pre}"}

    c =
      Enum.flat_map(spec.c_runs, fn {i, up, down, pre} ->
        [{{:ctu, i, up, pre}, "xic #{up} ctu cn[#{i}] #{pre}"}] ++
          if spec.c_kind == "ctud",
            do: [{{:ctd, i, down, pre}, "xic #{down} ctd cn[#{i}] #{pre}"}],
            else: []
      end)

    b = for {i, input} <- spec.b_runs, do: {{:cal, i, input}, "cal gb[#{i}] #{input} q[#{i}]"}

    reads =
      for read <- spec.reads do
        case read do
          :dn -> {{:read_dn}, "xic #{ia_tagged(spec)}.dn ote r"}
          :acc -> {{:read_acc}, "move #{ia_tagged(spec)}.acc v"}
          :cv -> {{:read_cv}, "move cn[k].cv w"}
          :pv -> {{:write_pv}, "xic e2 move 2 cn[k].pv"}
          :reset -> {{:reset, 0}, "xic e3 ote cn[0].r"}
        end
      end

    t ++ c ++ b ++ reads
  end

  @ia_head 13

  defp ia_text(spec) do
    Enum.join(
      [
        "var_input e1 bool",
        "var_input e2 bool",
        "var_input e3 bool",
        "var_input k dint",
        "var_output r bool",
        "var_output v dint",
        "var_output w dint",
        "var_output z bool",
        "var tm ton[#{Enum.join(spec.t_dims, ",")}]",
        "var cn #{spec.c_kind}[#{spec.n_c}]",
        "var gb gate[#{spec.n_b}]",
        "var q bool[#{spec.n_b}]",
        "xic z ote z"
      ] ++ Enum.map(ia_rungs(spec), &elem(&1, 1)),
      "\n"
    )
  end

  defp ia_program(spec) do
    {:ok, program} = Logex.compile(ia_text(spec), name: "ia", types: [ia_gate()])
    program
  end

  # The oracle's state: each element a map of its members as a scalar instance of its type
  # starts, restated, a preset where an instruction runs it.
  defp ia_start(spec) do
    presets = Map.new(spec.t_runs, fn {index, _, pre} -> {index, pre} end)
    counts = Map.new(spec.c_runs, fn {i, _, _, pre} -> {i, pre} end)

    timer = fn pre ->
      %{"pre" => pre, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => 0}
    end

    counter = &ia_counter(spec.c_kind, &1)

    %{
      lt: Map.new(ts_indexes(spec.t_dims), &{&1, timer.(Map.get(presets, &1, 0))}),
      lc: Map.new(0..(spec.n_c - 1), &{[&1], counter.(Map.get(counts, &1, 0))}),
      lb: Map.new(0..(spec.n_b - 1), &{[&1], %{"s" => 0, "q" => 0, "e" => 0}}),
      q: Map.new(0..(spec.n_b - 1), &{[&1], 0}),
      out: %{"r" => 0, "v" => 0, "w" => 0, "z" => 0},
      faults: []
    }
  end

  defp ia_bit(true), do: 1
  defp ia_bit(false), do: 0

  # IEC's TON with logex's members, restated (docs/naming.md, `ton`).
  defp ia_ton(timer, true, now) do
    limit = max(timer["pre"], 0)
    elapsed = since_enabled(timer["en"], now, timer["last"])
    acc = min(max(timer["acc"], 0) + elapsed, limit)
    reached_when(elapsed > 0, :ia_reach, :timed)
    reached_when(acc == limit, :ia_reach, :done)

    %{
      timer
      | "acc" => acc,
        "dn" => ia_bit(acc == limit),
        "tt" => ia_bit(acc != limit),
        "en" => 1,
        "last" => now
    }
  end

  defp ia_ton(timer, false, now),
    do: %{timer | "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => now}

  # IEC's CTU and CTUD, restated: R before LD before a rising edge, never on a first scan.
  defp ia_count(counter, side, power, first) do
    memory = ct_memory(side)
    edge = power and not first and counter[memory] == 0
    cv = ia_counted(counter, edge, side)
    ia_qualified(%{counter | "cv" => cv, memory => ia_bit(power)})
  end

  # IEC's CTU and CTUD: R, then LD, then an edge.
  defp ia_counted(%{"r" => 1}, _edge, _side) do
    ia_reached(:reset)
    0
  end

  defp ia_counted(%{"ld" => 1} = counter, _edge, _side), do: counter["pv"]

  defp ia_counted(counter, true, :up) do
    ia_reached(:counted)
    counter["cv"] + 1
  end

  defp ia_counted(counter, true, :down) do
    ia_reached(:counted_down)
    counter["cv"] - 1
  end

  defp ia_counted(counter, _edge, _side), do: counter["cv"]

  # A counter's outputs from its count: a ctud's `qu` and `qd`, a ctu's `q`.
  defp ia_qualified(%{"qu" => _} = counter),
    do: %{
      counter
      | "qu" => ia_bit(counter["cv"] >= counter["pv"]),
        "qd" => ia_bit(counter["cv"] <= 0)
    }

  defp ia_qualified(counter), do: %{counter | "q" => ia_bit(counter["cv"] >= counter["pv"])}

  defp ia_counter("ctu", pv),
    do: %{"cu" => 0, "r" => 0, "pv" => pv, "q" => 0, "cv" => 0, "ov" => 0}

  defp ia_counter("ctud", pv),
    do: %{
      "cu" => 0,
      "cd" => 0,
      "r" => 0,
      "ld" => 0,
      "pv" => pv,
      "qu" => 0,
      "qd" => 0,
      "cv" => 0,
      "ov" => 0,
      "un" => 0
    }

  defp ia_fault(symbol, line, read),
    do: %Logex.Fault{
      severity: :major,
      kind: :index_out_of_range,
      instruction: symbol,
      path: nil,
      file: nil,
      line: line,
      read: List.to_tuple(read)
    }

  # A tag-subscripted element's index, `k` once a dimension, and whether it is inside.
  defp ia_at(dims, k) do
    read = for _ <- dims, do: k
    {read, Enum.all?(Enum.zip(read, dims), fn {i, n} -> i >= 0 and i < n end)}
  end

  defp ia_scan(spec, model, inputs, now, first) do
    on = fn input -> inputs[input] == 1 end
    model = %{model | faults: []}

    model =
      ia_rungs(spec)
      |> Enum.with_index(@ia_head + 1)
      |> Enum.reduce(model, fn {{what, _text}, line}, model ->
        ia_rung(what, line, model, {spec, on, inputs, now, first})
      end)

    %{model | faults: Enum.reverse(model.faults)}
  end

  defp ia_rung({:ton, index, input, _pre}, _line, model, {_spec, on, _inputs, now, _first}),
    do: update_in(model, [:lt, index], &ia_ton(&1, on.(input), now))

  defp ia_rung({side, i, input, _pre}, _line, model, {_spec, on, _inputs, _now, first})
       when side in [:ctu, :ctd],
       do:
         update_in(
           model,
           [:lc, [i]],
           &ia_count(&1, ia_side(side), on.(input), first)
         )

  defp ia_rung({:cal, i, input}, _line, model, {_spec, on, _inputs, _now, first}) do
    s = ia_bit(on.(input))
    gate = model.lb[[i]]
    pulse = s == 1 and gate["e"] == 0 and not first
    reached_when(pulse, :ia_reach, :pulsed)
    gate = %{gate | "s" => s, "e" => s, "q" => ia_bit(pulse)}
    model |> put_in([:lb, [i]], gate) |> put_in([:q, [i]], gate["q"])
  end

  defp ia_rung({:read_dn}, line, model, {spec, _on, inputs, _now, _first}),
    do: ia_read_dn(ia_at(spec.t_dims, inputs["k"]), line, model)

  defp ia_rung({:read_acc}, line, model, {spec, _on, inputs, _now, _first}),
    do: ia_read_acc(ia_at(spec.t_dims, inputs["k"]), line, model)

  defp ia_rung({:read_cv}, line, model, {spec, _on, inputs, _now, _first}),
    do: ia_read_cv(ia_at([spec.n_c], inputs["k"]), line, model)

  defp ia_rung({:write_pv}, line, model, {spec, on, inputs, _now, _first}),
    do: ia_write_pv({on.("e2"), ia_at([spec.n_c], inputs["k"])}, line, model)

  defp ia_rung({:reset, i}, _line, model, {_spec, on, _inputs, _now, _first}),
    do: put_in(model, [:lc, [i], "r"], ia_bit(on.("e3")))

  defp ia_side(:ctu), do: :up
  defp ia_side(_ctd), do: :down

  defp ia_read_dn({read, true}, _line, model) do
    ia_reached(:read_through_tag)
    put_in(model, [:out, "r"], model.lt[read]["dn"])
  end

  defp ia_read_dn({read, false}, line, model) do
    ia_reached(:read_fault)
    %{put_in(model, [:out, "r"], 0) | faults: [ia_fault(:xic, line, read) | model.faults]}
  end

  defp ia_read_acc({read, true}, _line, model),
    do: put_in(model, [:out, "v"], model.lt[read]["acc"])

  defp ia_read_acc({read, false}, line, model),
    do: %{model | faults: [ia_fault(:move, line, read) | model.faults]}

  defp ia_read_cv({read, true}, _line, model),
    do: put_in(model, [:out, "w"], model.lc[read]["cv"])

  defp ia_read_cv({read, false}, line, model),
    do: %{model | faults: [ia_fault(:move, line, read) | model.faults]}

  defp ia_write_pv({false, _at}, _line, model), do: model

  defp ia_write_pv({true, {read, true}}, _line, model) do
    ia_reached(:written_through_tag)
    put_in(model, [:lc, read, "pv"], 2)
  end

  defp ia_write_pv({true, {read, false}}, line, model) do
    ia_reached(:write_fault)
    %{model | faults: [ia_fault(:move, line, read) | model.faults]}
  end

  defp ia_tupled(elements, dims), do: ay_tupled(ay_listed(elements, dims))

  defp ia_assert(spec, model, state, outputs) do
    text = ia_text(spec)
    assert state.env["tm"] == ia_tupled(model.lt, spec.t_dims), text
    assert state.env["cn"] == ia_tupled(model.lc, [spec.n_c]), text
    assert state.env["gb"] == ia_tupled(model.lb, [spec.n_b]), text
    assert state.faults == model.faults, text
    assert outputs == model.out, text
  end

  defp ia_inputs(spec) do
    top = Enum.max(spec.t_dims ++ [spec.n_c])

    %{
      "e1" => Enum.random(0..1),
      "e2" => Enum.random(0..1),
      "e3" => pick([0, 0, 1]),
      "k" => Enum.random(-1..top)
    }
  end

  defp ia_lone(spec, program, scans) do
    Enum.reduce(1..scans, {program, Runtime.instance(program), ia_start(spec), spec, 0}, fn _,
                                                                                            acc ->
      ia_lone_step(:rand.uniform(9), acc)
    end)
  end

  defp ia_lone_step(1, {program, state, _model, spec, now}) do
    ia_reached(:restarted)
    {program, Runtime.restart(program, state, :cold), ia_start(spec), spec, now}
  end

  # A state holding an element outside its type is refused, and the state unchanged.
  defp ia_lone_step(2, {program, state, model, spec, now}) do
    ia_reached(:state_refused)
    i = Enum.random(0..(spec.n_c - 1))

    bad = %{
      state
      | env:
          Map.put(
            state.env,
            "cn",
            put_elem(state.env["cn"], i, %{elem(state.env["cn"], i) | "cv" => 5_000_000_000})
          )
    }

    assert_raise ArgumentError, ~r/^state.env holds `cn\[#{i}\].cv` outside its type/, fn ->
      Runtime.call(program, bad, %{}, %Scan{now: now, first: state.first})
    end

    {program, state, model, spec, now}
  end

  defp ia_lone_step(3, {program, state, model, spec, now}),
    do: ia_edit(program, state, model, spec, now)

  defp ia_lone_step(_scan, {program, state, model, spec, now}) do
    dt = pick([1, 5, 10, 20])
    inputs = ia_inputs(spec)

    {outputs, state2} =
      Runtime.call(program, state, inputs, %Scan{now: now + dt, first: state.first})

    model = ia_scan(spec, model, inputs, now + dt, state.first)
    ia_assert(spec, model, state2, outputs)
    {program, state2, model, spec, now + dt}
  end

  # An edit of one element's preset, which a test moves by its path, or of a counter's rung,
  # whose edge memory it blocks by its path; then assembled, the oracle's element updated
  # as the report says.
  defp ia_edit(program, state, model, spec, now),
    do: ia_edited({spec.t_runs, spec.c_runs}, {program, state, model, spec, now})

  defp ia_edited({[{index, input, pre} | rest], _}, {program, state, model, spec, now}) do
    moved = ia_other_preset(pre)
    candidate_spec = %{spec | t_runs: [{index, input, moved} | rest]}
    candidate = ia_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, state, report} = Edit.test(edit, state)
    name = ia_name("tm", index)
    {target, model} = ia_moved(report, name, model, index)
    assert target in [pre, moved, model.lt[index]["pre"]]
    {^candidate, state, _} = Edit.assemble(edit, state)
    {candidate, state, model, candidate_spec, now}
  end

  defp ia_edited({[], [{i, up, down, pre} | rest]}, {program, state, model, spec, now}) do
    changed = ia_other_input(up)
    candidate_spec = %{spec | c_runs: [{i, changed, down, pre} | rest]}
    candidate = ia_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, state, report} = Edit.test(edit, state)
    assert {:ons_blocked, "cn[#{i}].cu", model.lc[[i]]["cu"]} in report
    ia_reached(:edge_blocked)
    {^candidate, state, _} = Edit.assemble(edit, state)
    # The blocked memory counts no edge at its next run: restated as a first scan's.
    {candidate, state, model, candidate_spec, now}
    |> ia_blocked_scan(i)
  end

  defp ia_edited({[], []}, at), do: at

  defp ia_other_preset(50), do: 20
  defp ia_other_preset(_pre), do: 50

  defp ia_other_input("e1"), do: "e2"
  defp ia_other_input(_up), do: "e1"

  defp ia_moved(report, name, model, index),
    do: ia_preset_moved(for({:preset, ^name, {from, to}} <- report, do: {from, to}), model, index)

  defp ia_preset_moved([{_from, to}], model, index) do
    ia_reached(:preset_moved)
    {to, put_in(model, [:lt, index, "pre"], to)}
  end

  defp ia_preset_moved([], model, index), do: {model.lt[index]["pre"], model}

  # The scan right after a switch that blocked a counter's memory: the counter counts no
  # edge, and every other rung runs as the oracle says; the block dropped by the scan.
  # The block restated as IEC's edge memory already high: the blocked side sees no rising
  # edge at its next run, whatever the other side of a ctud counts in the same scan.
  # (Until M6-6's review it took the counter's net change and undid it where it rose, which
  # missed an up side blocked while the down side counted: `cv` -2 run, -1 restated.)
  defp ia_blocked_scan({program, state, model, spec, now}, i) do
    inputs = ia_inputs(spec)

    {outputs, state2} =
      Runtime.call(program, state, inputs, %Scan{now: now + 10, first: state.first})

    blocked = ia_scan(spec, put_in(model, [:lc, [i], "cu"], 1), inputs, now + 10, state.first)
    free = ia_unreached(fn -> ia_scan(spec, model, inputs, now + 10, state.first) end)
    ia_beside(Enum.map([model, free, blocked], & &1.lc[[i]]["cv"]))
    ia_assert(spec, blocked, state2, outputs)
    assert state2.ons_blocked == []
    {program, state2, blocked, spec, now + 10}
  end

  # Reached where the blocked up side would have counted while the counter's net change
  # unblocked is none or down, its down side counting in the same scan: the case a reading
  # of the net change misses.
  defp ia_beside([before, free, blocked]) when free > blocked and free <= before,
    do: ia_reached(:blocked_beside)

  defp ia_beside(_counts), do: :ok

  # The scan as it would have run unblocked, which no run made: what it reaches is no reach.
  defp ia_unreached(scan) do
    reach = Process.get(:ia_reach, MapSet.new())
    model = scan.()
    Process.put(:ia_reach, reach)
    model
  end

  # In a resource, the inputs connected to constants and each member read by its path.
  defp ia_resource(spec, program, cycles) do
    inputs = ia_inputs(spec)

    text =
      "task fast interval 10 priority 1\nprogram m1 ia with fast\n" <>
        Enum.map_join(inputs, "\n", fn {name, value} -> "m1.#{name} #{value}" end)

    {:ok, config} = Logex.Configuration.compile("c", text, %{"ia" => program})

    Enum.reduce(0..(cycles - 1), {Runtime.start(config), ia_start(spec), true}, fn n,
                                                                                   {runtime,
                                                                                    model, first} ->
      {runtime, _outputs, events} = Runtime.cycle(runtime, min(n, 1) * 10, %{})
      model = ia_scan(spec, model, inputs, n * 10, first)

      assert [{:ran, "fast", "m1", n * 10} | Enum.map(model.faults, &{:fault, "fast", "m1", &1})] ==
               events

      ia_reached(:resource_read)

      for {index, timer} <- model.lt do
        assert Runtime.get!(runtime, "m1.#{ia_name("tm", index)}.acc") == timer["acc"]
      end

      for {[i], counter} <- model.lc do
        assert Runtime.get!(runtime, "m1.cn[#{i}].cv") == counter["cv"]
      end

      for {[i], gate} <- model.lb do
        assert Runtime.get!(runtime, "m1.gb[#{i}].q") == gate["q"]
      end

      {runtime, model, false}
    end)
  end
end
