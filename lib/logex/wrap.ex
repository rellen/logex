defmodule Logex.Wrap do
  @moduledoc false
  # How a number is brought into its type, the one place the runtime does it. It is a
  # module of its own so that a law can be proved about it for every input
  # (`laws/test/integer_laws_test.exs`; decision 703): a law calls only public functions,
  # and the runtime's public functions are its host contract. A change here that changes
  # the compiled code can break the law's proof (docs/implementation/testing-laws.md).
  # Internal: its callers have checked their arguments.
  #
  # `wrapped/2` gives `{power, stored}` for a type of `Logex.Declarations.table/0` but
  # `bool` and the bit strings:
  #
  # - M5-2: a result is brought into an integer type by keeping its low bits, the type's
  #   width of them, read in two's complement, and passes no power on the scan where that
  #   stored value is not the exact one (decision 146, superseding decision 77's
  #   saturation); no fault is recorded for it. A result inside the type is itself and
  #   passes power. M5-3: so too into every integer type, a conversion's, its width and
  #   kind the one table's, read unsigned for an unsigned type; and since M5-4 an
  #   arithmetic result, into its destination's type.
  # - M5-10 (decision 150): a real result is the real's nearest value, with power, or past
  #   its range saturated at its largest finite value, the sign kept, with no power.
  #
  # `low/3` is the low `width` bits of an integer, read in two's complement for `:signed`
  # and as they are for `:unsigned`.

  alias Logex.Declarations

  @reals Declarations.reals()

  @doc false
  for %{type: type, kind: kind, width: width, range: range} <- Declarations.table(),
      kind in [:signed, :unsigned] do
    def wrapped(unquote(type), value) when value in unquote(Macro.escape(range)),
      do: {true, value}

    def wrapped(unquote(type), value), do: {false, low(unquote(kind), unquote(width), value)}
  end

  def wrapped(type, {:overflow, sign}) when type in @reals,
    do: {false, sign * Logex.Real.max(type)}

  def wrapped(type, value) when type in @reals, do: Logex.Real.stored(type, value)

  @doc false
  def low(:signed, width, value) do
    <<low::signed-size(^width)>> = <<value::size(width)>>
    low
  end

  def low(:unsigned, width, value) do
    <<low::size(^width)>> = <<value::size(width)>>
    low
  end
end
