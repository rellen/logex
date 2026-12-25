defmodule Logex.ArrayLawsTest do
  @moduledoc """
  An array's put and fetch (decision 703): `Logex.Array.put/3` and `fetch/2`, for every
  value, index and element, at any size and depth.
  """
  use ExUnit.Case
  use Lynx.Case
  alias Logex.Array

  # An index inside an array's value, at any depth.
  def within?(value, [i]) when is_tuple(value) and is_integer(i),
    do: i >= 0 and i < tuple_size(value)

  def within?(value, [i | index]) when is_tuple(value) and is_integer(i),
    do: i >= 0 and i < tuple_size(value) and within?(elem(value, i), index)

  def within?(_value, _index), do: false

  # Two indexes that differ at some depth.
  def apart?([i | index], [j | other]), do: i !== j or apart?(index, other)
  def apart?(_index, _other), do: false

  laws "array" do
    postlude "array"

    law fetch_after_put(value, index, element),
      requires: within?(value, index),
      ensures: Array.fetch(Array.put(value, index, element), index) === element,
      proof: ~LEAN"exact T1 value index element requires"

    law put_keeps_others(value, index, other, element),
      requires: within?(value, index) and within?(value, other) and apart?(index, other),
      ensures: Array.fetch(Array.put(value, index, element), other) === Array.fetch(value, other),
      proof: ~LEAN"exact T2 value index other element requires"
  end
end
