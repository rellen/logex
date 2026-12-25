defmodule Logex.IntegerLawsTest do
  @moduledoc """
  The wrap of integer arithmetic (decision 703): `Logex.Wrap.wrapped/2`, which each result of
  integer arithmetic and of a number conversion passes through, for all eight integer types and every integer.
  """
  use ExUnit.Case
  use Lynx.Case
  alias Logex.Wrap

  # IEC 61131-3's ranges, written here and not read from logex: the least value, the
  # greatest and 2 to the type's width.
  def limits(:sint), do: {-0x80, 0x7F, 0x100}
  def limits(:int), do: {-0x8000, 0x7FFF, 0x10000}
  def limits(:dint), do: {-0x80000000, 0x7FFFFFFF, 0x100000000}
  def limits(:lint), do: {-0x8000000000000000, 0x7FFFFFFFFFFFFFFF, 0x10000000000000000}
  def limits(:usint), do: {0, 0xFF, 0x100}
  def limits(:uint), do: {0, 0xFFFF, 0x10000}
  def limits(:udint), do: {0, 0xFFFFFFFF, 0x100000000}
  def limits(:ulint), do: {0, 0xFFFFFFFFFFFFFFFF, 0x10000000000000000}
  def limits(_type), do: nil

  # In range, the same number modulo 2 to the width, and power exactly where nothing was
  # lost.
  def wraps?({power, stored}, {low, high, modulus}, value),
    do:
      stored >= low and stored <= high and rem(stored - value, modulus) === 0 and
        power === (stored === value)

  laws "integers" do
    # A real's clauses of wrapped/2 are not reached by an integer type, which the proof
    # shows, so Lynx does not translate the reals.
    cutoff Logex.Real
    postlude "integer"

    law wrap(type, value),
      requires: is_integer(value) and limits(type) !== nil,
      ensures: wraps?(Wrap.wrapped(type, value), limits(type), value),
      proof: ~LEAN"exact T type value requires"
  end
end
