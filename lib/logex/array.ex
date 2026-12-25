defmodule Logex.Array do
  @moduledoc false
  # M5-11 (decision 151; docs/organisation.md §4.12, "Arrays"): an array of an elementary
  # type, of one to three dimensions, each a count of elements from 0, Logix's form
  # (1756-PM004L pp.34-36), the one place its shape and its values are read and made.
  # Internal: its callers have checked their arguments.
  #
  # Its type is `{:array, type, dims}`, `type` an elementary type of
  # `Logex.Declarations.table/0` and `dims` a list of one to three counts, each 1 or more,
  # `[8]`, `[4, 8]` or `[2, 3, 4]`, with no more than `max_elements/0` elements in all, a
  # bound that since RV-9 (decision 370) holds a declaration at every depth, and since
  # RV-12 (decision 403) counts every tag, element and instance it holds (`deep_size/1`).
  # Its elements have one order, the rightmost subscript varying fastest (PM004L p.35), which an
  # initial list follows. Its value in a state is a tuple, and for more dimensions a tuple
  # of tuples, `{{0, 0}, {0, 0}}` for an `int[2,2]` (§4.12's routine choice, the spike's
  # measure): read in constant time and copied on a write, a write copying the tuple of
  # each dimension it passes through. A host gives and is given lists, a list of lists for
  # more dimensions, in the same shape.

  alias Logex.Declarations

  # §4.12: "a proposal: 1 to 65,536 elements in all", measured by M5-11's spike: a read is
  # one `elem/2` a dimension whatever the size, and a write copies the tuple of each
  # dimension it passes through, about 1 ns an element on the machine measured, so a write
  # into an `int[65536]` costs some 0.2 ms and into an `int[256,256]` some 3 µs
  # (decision 220).
  @max_elements 65_536
  @max_dimensions 3

  # RV-6 (decision 352): the most elements put_all/2 puts one by one into an array, each
  # put a copy of the tuples its index passes through.
  @few 8

  @doc false
  @shown_lines 10

  def max_elements, do: @max_elements

  @doc false
  def max_dimensions, do: @max_dimensions

  @doc false
  defguard is_array(type)
           when is_tuple(type) and tuple_size(type) == 3 and elem(type, 0) == :array

  @doc false
  # M5-14 (decision 154): an array of instances, of a function block type, built-in or a
  # user block's, as a compile's table holds it, `{:block, name}`, or as it reads with
  # each type itself (`Logex.Program.typed_tags/1`): a guard.
  defguard is_instances(type)
           when is_array(type) and
                  (is_struct(elem(type, 1), Logex.FbType) or
                     (is_tuple(elem(type, 1)) and tuple_size(elem(type, 1)) == 2 and
                        elem(elem(type, 1), 0) == :block))

  @doc false
  # The number of elements of an array of `dims`.
  def size(dims), do: Enum.reduce(dims, 1, &(&1 * &2))

  @doc false
  # Decisions 370 and 403 (RV-9, RV-12): the elements a declaration of `type` holds at
  # every depth, every tag, element and instance its first state holds, summed, which
  # `max_elements/0` bounds as it bounds a single array (`Logex.Declarations.check/1`). An
  # elementary tag is one; an elementary array is its elements, one each, and no more, so
  # `int[65536]` holds 65,536 still; a timer or a counter is one, its members not counted;
  # an instance of a user block is one and every tag, element and instance its type holds,
  # its `elements`, kept in its schema (`held_by/2`); and an array of instances is its
  # elements, each such an instance, so `cell[256]` of a type holding `ton[256]` holds
  # 256 x 257, 65,792, and `ton[65536]` 65,536. Read in constant time: no type is walked
  # and no element built.
  def deep_size({:array, %Logex.FbType{elements: elements}, dims}),
    do: size(dims) * (1 + elements)

  def deep_size({:array, _elementary, dims}), do: size(dims)
  def deep_size(%Logex.FbType{elements: elements}), do: 1 + elements
  def deep_size(_scalar), do: 1

  @doc false
  # Decisions 370 and 403 (RV-9, RV-12): what an instance of a block type whose members
  # are `members` holds at every depth, each member counted as `deep_size/1` counts a
  # declaration of its type, summed: a member holding a user block's instance, `{:block,
  # name}`, read as its type in `blocks`, the table it is read inside (decision 53), whose
  # `elements` were counted when it was built: once a type, each count linear in the
  # type's own members. A built-in's members are not counted, so its `elements` are 0.
  def held_by(members, blocks),
    do: Enum.reduce(members, 0, fn %{type: type}, sum -> sum + member_size(type, blocks) end)

  defp member_size({:array, {:block, name}, dims}, blocks),
    do: size(dims) * (1 + named_size(name, blocks))

  defp member_size({:block, name}, blocks), do: 1 + named_size(name, blocks)
  defp member_size(type, _blocks), do: deep_size(type)

  # A type the table does not hold counts as one that holds nothing, its instance one: a
  # held type's body read by `Logex.FbType.of/1` with no table, which no compile does.
  defp named_size(name, blocks) when is_map_key(blocks, name),
    do: Map.fetch!(blocks, name).elements

  defp named_size(_name, _blocks), do: 0

  @doc false
  # An array's type as a message names it: `an array of 8 ints`, `an array of 4 by 8 reals`.
  # M5-14 (decision 154): an array of instances by its sizes and its type's word, `an array
  # of 4 tons`, a user block's `an array of 4 instances of `seal``, as `instance_of/1`
  # names one, a compiled table's `{:block, name}` among them.
  def a_type({:array, %Logex.FbType{name: name, body: nil}, dims}),
    do: "an array of #{Enum.join(dims, " by ")} #{name}#{plural(size(dims))}"

  def a_type({:array, %Logex.FbType{name: name}, dims}), do: of_blocks(name, dims)
  def a_type({:array, {:block, name}, dims}), do: of_blocks(name, dims)

  def a_type({:array, type, dims}),
    do: "an array of #{Enum.join(dims, " by ")} #{Declarations.word(type)}#{plural(size(dims))}"

  defp of_blocks(name, dims),
    do: "an array of #{Enum.join(dims, " by ")} instance#{plural(size(dims))} of `#{name}`"

  # An array of one element holds one, `an array of 1 int` (M5-11's review).
  defp plural(1), do: ""
  defp plural(_size), do: "s"

  @doc false
  # An array's first value, the one rule for it (`Logex.Program.initial_env/1`'s, a block's
  # member's and an edit's): each element at its type's zero, or at its initial list's
  # value in the elements' order, a real's held at its nearest (decision 150).
  def started({:array, type, dims}, nil), do: filled(Declarations.zero(type), dims)

  def started({:array, type, dims}, values) when is_list(values),
    do: from_flat(Enum.map(values, &element(type, &1)), dims)

  # Read when called, not when this module compiles, since `Logex.Declarations` imports
  # `is_array/1` from here.
  defp element(type, value), do: element(type in Declarations.reals(), type, value)

  defp element(true, type, value), do: Logex.Real.nearest(type, value)
  defp element(false, _type, value), do: value

  @doc false
  # An array's declared values in the elements' order, its type's zero for each where it
  # declares none, as an edit compares two (decision 157).
  def declared({:array, type, dims}, nil), do: List.duplicate(Declarations.zero(type), size(dims))
  def declared({:array, _type, _dims}, values), do: values

  @doc false
  # The value of an array whose every element is `value`.
  def filled(value, [count]), do: :erlang.make_tuple(count, value)
  def filled(value, [count | dims]), do: :erlang.make_tuple(count, filled(value, dims))

  @doc false
  # An array's value from its elements in the elements' order, a flat list of `size(dims)`.
  def from_flat(values, dims) do
    {value, []} = flat(values, dims)
    value
  end

  defp flat(values, [count]) do
    {row, rest} = Enum.split(values, count)
    {List.to_tuple(row), rest}
  end

  defp flat(values, [count | dims]) do
    {rows, rest} =
      Enum.map_reduce(1..count//1, values, fn _row, values -> flat(values, dims) end)

    {List.to_tuple(rows), rest}
  end

  @doc false
  # An array's elements in the elements' order, a flat list.
  def to_flat(value, [_count]), do: Tuple.to_list(value)

  def to_flat(value, [_count | dims]),
    do: Enum.flat_map(Tuple.to_list(value), &to_flat(&1, dims))

  @doc false
  # An array's value as a host is given it, a list, a list of lists for more dimensions.
  def to_list(value, [_count]), do: Tuple.to_list(value)
  def to_list(value, [_count | dims]), do: Enum.map(Tuple.to_list(value), &to_list(&1, dims))

  @doc false
  # An array's value from a host's list of `dims`, each element taken by `each`.
  def from_list(list, [_count], each), do: List.to_tuple(Enum.map(list, each))

  def from_list(list, [_count | dims], each),
    do: List.to_tuple(Enum.map(list, &from_list(&1, dims, each)))

  @doc false
  # The element at `index`, a list of subscripts, one a dimension.
  def fetch(value, [i]), do: elem(value, i)
  def fetch(value, [i | index]), do: fetch(elem(value, i), index)

  @doc false
  # The array with the element at `index` replaced by `element`.
  def put(value, [i], element), do: put_elem(value, i, element)

  def put(value, [i | index], element),
    do: put_elem(value, i, put(elem(value, i), index, element))

  @doc false
  # RV-6 (decision 352): the array with each element `written` holds, a map of index to
  # element, replaced, every other kept: a few put one by one, and more in one pass over
  # each tuple a write reaches, up to its last written element, the rest of it taken
  # whole, so that writing each of n elements copies each tuple once, where a put a write
  # copied the array each time.
  def put_all(value, written) when map_size(written) <= @few,
    do: Enum.reduce(written, value, fn {index, element}, value -> put(value, index, element) end)

  def put_all(value, written),
    do: List.to_tuple(replaced(Tuple.to_list(value), 0, Enum.sort(Map.to_list(written))))

  # The elements in order, each written one replaced, the run of an element of more
  # dimensions put into it whole; sorted, an index's writes come together and in order.
  defp replaced(elements, _i, []), do: elements

  defp replaced([_element | elements], i, [{[i], element} | rest]),
    do: [element | replaced(elements, i + 1, rest)]

  defp replaced([element | elements], i, [{[i | _], _} | _] = written) do
    {under, rest} = Enum.split_while(written, &under?(&1, i))
    [put_all(element, Map.new(under, &inner/1)) | replaced(elements, i + 1, rest)]
  end

  defp replaced([element | elements], i, written),
    do: [element | replaced(elements, i + 1, written)]

  defp under?({[i | _], _element}, i), do: true
  defp under?(_write, _i), do: false

  defp inner({[_ | index], element}), do: {index, element}

  @doc false
  # Every index of an array of `dims`, in the elements' order.
  def indexes([count]), do: for(i <- 0..(count - 1)//1, do: [i])

  def indexes([count | dims]),
    do: for(i <- 0..(count - 1)//1, rest <- indexes(dims), do: [i | rest])

  @doc false
  # M5-13 (decision 156): the points a located array occupies, one an element at
  # consecutive addresses in the elements' order from the address it is at, its last field
  # counting up, `temps real[8] at card.i.0` occupying `card.i.0` to `card.i.7` and one at
  # `rack.i.2.4` `rack.i.2.4` onwards (decision 242): `{index, name, fields}` each.
  def points(array, dims, fields) do
    {first, [last]} = Enum.split(fields, -1)

    dims
    |> indexes()
    |> Enum.with_index()
    |> Enum.map(fn {index, offset} -> {index, name(array, index), first ++ [last + offset]} end)
  end

  @doc false
  # The lines a message gives for an array's elements, at most the first 10, then one line
  # that counts the rest, `more.(count)` (decision 225): an array of 65,536 elements every
  # one outside its type would otherwise give a message of megabytes.
  def capped(lines, more), do: capped_at(Enum.split(lines, @shown_lines), more)

  defp capped_at({shown, []}, _more), do: shown
  defp capped_at({shown, rest}, more), do: shown ++ [more.(length(rest))]

  @doc false
  # How a message says an array's shape, as a list or a tuple of its dimensions, "8
  # elements" or "2 lists of 3 elements": the host's form a runtime and a runner take.
  def shape([count], _kind), do: "#{count} #{elements(count)}"
  def shape([count | dims], kind), do: "#{count} #{kind}s of " <> shape(dims, kind)

  defp elements(1), do: "element"
  defp elements(_count), do: "elements"

  @doc false
  # An element's name, by its subscripts' values, `grid[1,7]`: how the walks, the warnings,
  # an edit and a block list name it (decision 213's rule for a bit, by value).
  def name(array, index), do: "#{array}[#{Enum.join(index, ",")}]"

  @doc false
  # Whether `value` is an array of `dims` as a state holds one, a tuple of tuples of the
  # right sizes, its every element passing `each`.
  def held?(value, [count], each) when is_tuple(value) and tuple_size(value) == count,
    do: all?(value, count, each)

  def held?(value, [count | dims], each) when is_tuple(value) and tuple_size(value) == count,
    do: all?(value, count, &held?(&1, dims, each))

  def held?(_value, _dims, _each), do: false

  defp all?(_value, 0, _each), do: true
  defp all?(value, i, each), do: each.(elem(value, i - 1)) and all?(value, i - 1, each)

  @doc false
  # Whether `list` is a host's list of `dims`, its every element passing `each`.
  def listed?(list, [count], each) when is_list(list),
    do: proper_length(list, 0) == count and Enum.all?(list, each)

  def listed?(list, [count | dims], each) when is_list(list),
    do: proper_length(list, 0) == count and Enum.all?(list, &listed?(&1, dims, each))

  def listed?(_list, _dims, _each), do: false

  defp proper_length([], n), do: n
  defp proper_length([_ | rest], n), do: proper_length(rest, n + 1)
  defp proper_length(_improper, _n), do: -1
end
