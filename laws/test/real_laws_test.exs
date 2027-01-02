defmodule Logex.RealLawsTest do
  @moduledoc """
  An integer's nearest real (decision 726): `Logex.Real.rounded_to/2`, which an integer written
  into a `real` or an `lreal` passes through, 24 and 53 bits kept, for every integer and every
  count of bits. The law is of the integer that it gives, which the type holds exactly.
  """
  use ExUnit.Case
  use Lynx.Case
  alias Logex.Real

  # The step between neighbours that `kept` bits hold at a magnitude below 2 to the `bits`:
  # the last bit kept.
  def step(magnitude, limit) when magnitude < limit, do: 1
  def step(magnitude, limit), do: 2 * step(div(magnitude, 2), limit)

  # A whole number of steps, no more than half a step away, and at half a step the even one.
  def nearest?(rounded, value, step),
    do:
      rem(rounded, step) === 0 and 2 * abs(rounded - value) <= step and
        (2 * abs(rounded - value) < step or rem(rounded, 2 * step) === 0)

  laws "reals" do
    # Lean cannot infer that these end for every term; the proof shows it for the integers
    # that reach them.
    termination_suffix &Logex.Real.rounded_to/2, ~LEAN"partial_fixpoint"
    termination_suffix &Logex.Real.bits/2, ~LEAN"partial_fixpoint"
    termination_suffix &__MODULE__.step/2, ~LEAN"partial_fixpoint"
    postlude "real"

    law nearest(kept, value),
      requires: is_integer(kept) and kept > 0 and is_integer(value),
      ensures: nearest?(Real.rounded_to(kept, value), value, step(abs(value), Bitwise.bsl(1, kept))),
      proof: ~LEAN"exact T kept value requires"
  end
end
