defmodule Logex.Scan do
  # Published text: decisions 53, 80, 87, 106, 150, 197 and 514.

  @moduledoc """
  What 1 scan knows, read-only: the time of the scan and if it is the first scan.

  A host builds a scan for `Logex.Runtime.call/4` with `now` and `first` only:

  | Field | Value | Set by |
  |---|---|---|
  | `now` | The time of this scan in ms | The host |
  | `first` | `true` for the first scan of the instance since a start or a restart | The host |
  | `ons_blocked` | The edge memories that this scan blocks | The runtime |
  | `tags` | The tag table of the routine that runs | The runtime |
  | `blocks` | The block types of the program, by name | The runtime |
  | `units` | The unit of each timer whose unit is not 1 ms | The runtime |
  | `reals` | The type of each tag that is a real | The runtime |

  ## The checks of `call/4`

  - Time never goes backwards for an instance.
  - `first` must agree with the instance.
  - A host must leave out the 5 fields of the runtime. `call/4` refuses a scan that fills
    one in.

  The evaluator passes the scan, unchanged, to every instruction of every rung. A timer
  reads `now`. An `ons`, a counter, `osr` and `osf` read `first` and `ons_blocked`.

  ## The fields of the runtime

  ### `ons_blocked`

  `ons_blocked` holds the storage bits whose `ons` this scan blocks, as a first scan blocks
  each `ons`. `call/4` takes the names from the `ons_blocked` of the instance. It gives the
  evaluator a tree of them, so each `ons` finds its bit without a search of a list:

  - A bit of the routine that runs maps to `true`.
  - An instance that holds a blocked memory maps to a separate tree. A counter's `cu` or
    `cd` and a `tp`'s `en` are in the tree of their instance: `%{"boxes" => %{"cu" => true}}`.
  - The storage bit of a pulse coil is under its own name, as that of an `ons` is.

  After the scan, the instance keeps the bits of each instance whose body did not run. It
  also keeps the bits on rungs that a jump skipped (`Logex.Instance`).

  ### `tags`, `blocks`, `units` and `reals`

  | Field | Use |
  |---|---|
  | `tags` | `cal` finds the type of the instance that it runs, and the body of that type |
  | `blocks` | A `cal` finds the type that an instance names, `{:block, name}`, at any depth (`Logex.Program`) |
  | `units` | The `units` of the routine: each timer with a unit other than 1 ms. A plain timer has none |
  | `reals` | The `reals` of the routine: a `move` or a `cal`'s copy out writes the nearest value of the real. `nil` for no real |

  ## A `cal` narrows the scan

  A `cal` runs the body of its block with this scan narrowed to its instance:

  - `tags`, `units` and `reals` are the body's own.
  - `ons_blocked` is the tree of the instance.
  - `now`, `first` and `blocks` stay the same.

  So every instruction of 1 routine sees 1 scan. A routine is the rungs of a program, or 1
  run of a body.

  ## See also

  - [The execution model](execution-model.md)
  - [The host contract](host-contract.md)

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  @enforce_keys [:now, :first]
  defstruct [:now, :first, ons_blocked: [], tags: nil, blocks: nil, units: nil, reals: nil]

  @typedoc "The tree of blocked edge memories, by name, that the runtime gives the evaluator."
  @type blocked :: %{optional(String.t()) => true | blocked}

  @typedoc "A scan, with the fields that the documentation of the module gives."
  @type t :: %__MODULE__{
          now: non_neg_integer,
          first: boolean,
          ons_blocked: [] | blocked,
          tags: nil | %{optional(String.t()) => Logex.Tag.t()},
          blocks: nil | %{optional(String.t()) => Logex.FbType.t()},
          units: nil | %{String.t() => pos_integer},
          reals: nil | %{String.t() => :real | :lreal}
        }
end
