defmodule Logex.IO.Point do
  # Published text: decisions 156 and 523.

  @moduledoc """
  A point of a device, as the `init/3` of an adapter gets it (`Logex.IO`).

  A point is a global that is located at the device, or an element of a located array global.
  The struct has these fields:

  - `name`: the name of the global, such as `"eye_1"`, or of the element, such as
    `"zone_t[3]"`.
  - `direction`: `:input` for an `i` location and `:output` for a `q` location.
  - `address`: the integer fields of the location, the leftmost the highest. For
    `panel.i.1.3` it is `[1, 3]`.
  - `type`: any elementary type, a row of `Logex.Declarations.table/0`. For an element, it is
    the element type of the array. Examples are `:bool`, an integer type such as `:dint` or
    `:uint`, a bit string such as `:word`, and a real, `:real` or `:lreal`.

  A point is plain data.

  This struct is inside the host contract. `Logex.IO` gives it to an adapter.
  `Logex.IO.points/1` makes it from a configuration that passes the checks of
  `Logex.Configuration.new!/1`. So an adapter can rely on each field as this page describes
  it. A host makes no point itself.
  """

  @enforce_keys [:name, :direction, :address, :type]
  defstruct [:name, :direction, :address, :type]

  @typedoc "A point of a device. The documentation of this module gives its fields."
  @type t :: %__MODULE__{
          name: String.t(),
          direction: :input | :output,
          address: Logex.IO.address(),
          type: Logex.Declarations.elementary()
        }
end
