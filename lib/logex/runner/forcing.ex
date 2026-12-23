defmodule Logex.Runner.Forcing do
  @moduledoc false

  # Decision 515 (d), RV-25: a force and an unforce. Internal.
  # The name a host forces read as an input point, a mistake in it or in its value raised in
  # the caller, and the change to the set of forces given to be written (decisions 117 and
  # 127).

  alias Logex.{Configuration, Declarations}
  alias Logex.IO.Point

  def forcing({:ok, type}, name, value, state) do
    fits!(Declarations.fits?(type, value), name, type, value)
    kept(state, {:put, %{name => forced(type, value)}})
  end

  # Decision 241: a located array of input points forced whole, a list of its shape in
  # the elements' order, as a host sets one whole (decision 222), is each element forced,
  # every misfit told, ten and then a count, and nothing forced where one is.
  def forcing({:array, {_type, _dims, names} = array}, name, value, state) do
    values = elements!(array, name, value)
    kept(state, {:put, Map.new(Enum.zip(names, values))})
  end

  def forcing({:error, message}, _name, _value, _state), do: raise(ArgumentError, message)

  def unforcing({:ok, _type}, name, state), do: kept(state, {:drop, [name]})

  # Decision 241: the array named whole unforces every element, forced or not, each
  # reading its device's last value again.
  def unforcing({:array, {_type, _dims, names}}, _name, state),
    do: kept(state, {:drop, names})

  def unforcing({:error, message}, _name, _state), do: raise(ArgumentError, message)

  # A whole array's list: of its shape, each element a value of its type, held at its
  # nearest; the misfits, ten and then a count, one message.
  defp elements!({_type, dims, _names} = array, name, value),
    do: shaped!(Logex.Array.listed?(value, dims, &(not is_list(&1))), array, name, value)

  defp shaped!(false, {type, dims, _names}, name, value),
    do:
      raise(
        ArgumentError,
        "#{quoted(name)} is #{Declarations.a_type({:array, type, dims})}, forced to a list of " <>
          "#{Logex.Array.shape(dims, "list")} in the elements' order, got: " <>
          Logex.Lexer.inspected(value, charlists: :as_lists)
      )

  defp shaped!(true, {type, dims, names}, name, value) do
    values = List.flatten(value)

    names
    |> Enum.zip(values)
    |> Enum.reject(fn {_element, v} -> Declarations.fits?(type, v) end)
    |> Enum.map(fn {element, v} -> misfit(element, type, v) end)
    |> Logex.Array.capped(&more_misfits(name, {:array, type, dims}, &1))
    |> all_fit!()

    Enum.map(values, &forced(type, &1))
  end

  def more_misfits(name, array, count),
    do:
      "#{quoted(name)} is #{Declarations.a_type(array)}, with #{count} more " <>
        "#{plural(count, "element")} outside its type, not listed"

  defp plural(1, word), do: word
  defp plural(_count, word), do: word <> "s"

  defp all_fit!([]), do: :ok
  defp all_fit!(lines), do: raise(ArgumentError, Enum.join(lines, "\n"))

  def filed!(%{file: nil}),
    do:
      raise(
        ArgumentError,
        "the runner keeps no forces file, so a force would not survive a crash: start it " <>
          "with forces: a path"
      )

  def filed!(_state), do: :ok

  # Decision 384 (the maintainer, 2026-11-01): an element of a located array of input points
  # named by numbers otherwise than as its subscripts' values, `temps[03]`, is the point of
  # their values, `temps[3]` (`Logex.Name.by_value/1`), forced, unforced, kept and shown in
  # `status/1` under that name, where until RV-10 it was no input point; a name that is
  # none either way is told as the host wrote it.
  def by_value(name, %{types: types}) when is_binary(name) and not is_map_key(types, name),
    do: known_point(Logex.Name.by_value(name), name, types)

  def by_value(name, _state), do: name

  defp known_point(point, _name, types) when is_map_key(types, point), do: point
  defp known_point(_point, name, _types), do: name

  # An input point, by its name: `{:ok, type}`, or what the name is instead, told, the name
  # as `force/3` gives it; since RV-5's review a forces file's line's name told as the
  # file's text is (`Logex.Refusal.shown/1`, at most 60 bytes), `shown`.
  def input(name, state), do: input(name, name, state)

  def input(name, shown, %{types: types} = state) when is_binary(name),
    do: input_of(Map.fetch(types, name), {name, shown}, state)

  def input(other, _shown, _state),
    do:
      {:error,
       "a force names an input point by its name, a string, as in \"eye_1\", got: " <>
         Logex.Lexer.inspected(other)}

  defp input_of({:ok, type}, _name, _state), do: {:ok, type}

  defp input_of(:error, {name, _shown} = named, state),
    do: whole_input(Map.fetch(state.arrays, name), named, state)

  # Decision 241: a located array of input points, named whole, `{type, dims, names}`, its
  # elements' type and sizes and each element's name in the elements' order.
  defp whole_input({:ok, array}, _name, _state), do: {:array, array}

  # Since the review of RV-10 a name that is no input point is looked up by its
  # subscripts' values (decision 384), `lamps[02]` told it is the output point `lamps[2]`
  # and `Temps[03]` offered `temps[3]`, each by the name as written.
  defp whole_input(:error, {name, _shown} = named, state),
    do: {:error, not_input(Map.fetch(state.located, Logex.Name.by_value(name)), named, state)}

  defp not_input({:ok, {:point, at}}, {_name, shown}, _state),
    do: "#{quoted(shown)} is an output point, at #{quoted(at)}: only an input point is forced"

  defp not_input({:ok, {:array, :output, {_first, from}, {_last, to}}}, {_name, shown}, _state),
    do:
      "#{quoted(shown)} is an array of output points, #{quoted(from)} to #{quoted(to)}: only an input point " <>
        "is forced"

  defp not_input(:error, {name, _shown} = named, %{configuration: configuration} = state),
    do:
      unheld(
        element_of(Logex.Name.element(name), state.located),
        named,
        {state.types, configuration}
      )

  defp element_of({array, _subscripts}, located), do: Map.get(located, array)
  defp element_of(nil, _located), do: nil

  # M5-13: an element a located array of input points does not hold, as written.
  defp unheld({:array, :input, {first, _from}, {last, _to}}, {_name, shown}, {_, configuration}),
    do:
      "#{quoted(shown)} is no input point of #{quoted(configuration.name)}: its array is one of input " <>
        "points, each element forced by its name as its subscripts' values, #{quoted(first)} to " <>
        "#{quoted(last)}"

  defp unheld(_other, name, {types, configuration}),
    do: no_input(Map.keys(types), name, configuration)

  defp no_input([], {_name, shown}, configuration),
    do:
      "#{quoted(shown)} is no input point of #{quoted(configuration.name)}, which has none: only an " <>
        "input point is forced"

  defp no_input(names, {name, shown}, configuration),
    do:
      "#{quoted(shown)} is no input point of #{quoted(configuration.name)}" <>
        Declarations.suggest(Logex.Name.by_value(name), Enum.sort(names), & &1, "names")

  # Every located global's point by its name, an element of a located array by its own,
  # `temps[3]`, at its own location, and a located array whole by its name with the range
  # its elements occupy: what a force naming no input point is told.
  def located(configuration, devices) do
    points =
      for {device, _module, _opts, points} <- devices,
          %Point{name: name, direction: direction, address: address} <- points,
          do: {name, {direction, spelled(device, direction, address)}}

    arrays =
      for %Configuration.Global{name: name, type: {:array, _type, dims}, at: at} <-
            configuration.globals,
          at != nil,
          do: {name, ranged(name, dims, Configuration.location(at))}

    Map.new(for({name, {_direction, at}} <- points, do: {name, {:point, at}}) ++ arrays)
  end

  # Decision 241: each located array of input points, by name, with its elements' type,
  # its sizes and its elements' names in the elements' order, which a force names whole.
  def input_arrays(configuration),
    do:
      Map.new(
        for %Configuration.Global{name: name, type: {:array, type, dims}, at: at} <-
              configuration.globals,
            {:ok, {_device, "i", fields}} <- [Configuration.location(at)],
            do:
              {name,
               {type, dims,
                for({_, element, _} <- Logex.Array.points(name, dims, fields), do: element)}}
      )

  defp ranged(name, dims, {:ok, {device, io, fields}}) do
    direction = direction(io)
    points = Logex.Array.points(name, dims, fields)
    {_index, first, from} = hd(points)
    {_index, last, to} = List.last(points)

    {:array, direction, {first, spelled(device, direction, from)},
     {last, spelled(device, direction, to)}}
  end

  defp direction("i"), do: :input
  defp direction("q"), do: :output

  def spelled(device, :input, address), do: Enum.join([device, "i" | address], ".")
  def spelled(device, :output, address), do: Enum.join([device, "q" | address], ".")

  # M5-10 (decision 166): a real point is forced to the nearest value of its type, as a
  # device's reading is stored, `fan_speed` forced to 16777217 held at 16777216.0.
  def forced(type, value) when type in [:real, :lreal],
    do: elem(Logex.Real.stored(type, value), 1)

  def forced(_type, value), do: value

  defp fits!(true, _name, _type, _value), do: :ok
  defp fits!(false, name, type, value), do: raise(ArgumentError, misfit(name, type, value))

  defp misfit(name, type, value), do: misfit_written(name, type, Logex.Lexer.inspected(value))

  def misfit_written(name, type, spelling),
    do:
      "#{quoted(name)} is #{Declarations.a_type(type)}, forced to #{Declarations.values(type)}, " <>
        "got: " <> spelling

  # The change a request makes to the set of forces, written whole to the file before it
  # is taken (decision 127): a write that fails changes nothing, `{:error, {:forces,
  # reason}}`. Each input point unforced reads its device's last value again; each trigger
  # whose reading changed makes its own round (decision 120), in kicked/1. Since decision
  # 437 (RV-16) the write is begun once the request is served and the request answered
  # once it is (replied/3, forces_landed/2); since decision 465 (RV-18) the request names
  # its change alone, `{:put, forces}`, `{:drop, names}` or `:clear`, applied to the set
  # its write begins from (changed/2), so that the changes behind a write are joined into
  # one write in the order asked, each on the set the one before it left.
  def kept(state, change), do: {{Logex.Runner, :forcing, change}, state}

  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
