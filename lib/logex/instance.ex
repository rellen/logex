defmodule Logex.Instance do
  # Published text: decisions 32, 80, 87, 99, 106, 153, 160 and 514.

  @moduledoc """
  The state of one instance of a program: the value that a host holds between scans.

  It holds no program. So 1 `%Logex.Program{}` can run as many instances as necessary.
  Make one with `Logex.Runtime.instance/1`. A state that you build or edit by hand is
  outside the contract of `Logex.Runtime`.

  | Field | Value |
  |---|---|
  | `type` | The name of the program |
  | `env` | Every declared tag and its current value |
  | `now` | The time of its last scan in ms, 0 before the first |
  | `first` | `true` if the next scan is the first since a start or a restart |
  | `ons_blocked` | The edge memories that the next scan blocks |
  | `switched` | `true` if an online edit switched the program after the last scan |
  | `faults` | The faults of the last scan |

  ## `env`

  `env` has 1 key for each declared tag, its name. The value depends on the type:

  | Type of the tag | Value |
  |---|---|
  | Bool, integer or bit string | An integer |
  | Real | A float |
  | Array | A tuple, a tuple of tuples for 2 or 3 dimensions |
  | Instance of a function block, such as a `ton` | A map from the name of each member to its value |
  | Instance inside a user block | A map in the map of the block |

  During a scan, logex keeps its own records in `env` under the atoms `:faults`, `:jump`,
  `:ran` and `:open`. It removes them before the scan ends, so no state holds one. The
  runtime refuses an `env` that holds one.

  ## `ons_blocked`

  `ons_blocked` lists the storage bits whose `ons` the next scan blocks. A blocked `ons`
  passes no power, as each `ons` does on a first scan, and still writes its bit. It is
  `[]` except after the switch of an online edit, which sets it (`Logex.Edit`), until a
  scan runs each listed instruction.

  The list names every edge memory that an edit blocks:

  | Memory | Name in the list | At the next scan that runs it |
  |---|---|---|
  | The storage bit of an `ons` | The name, or a path such as `s1.edge` in a block | The `ons` passes no power |
  | The edge memory of a counter | A path such as `boxes.cu` or `s1.c.cu` | The `ctu` or `ctd` counts no edge |
  | The edge memory of a `tp` | A path such as `horn.en` | The `tp` starts no pulse |
  | The storage bit of `osr` or `osf` | The name | No pulse, and both bits are still written |

  - That scan empties the list. So does `Logex.Runtime.restart/3`.
  - A scan in which no `cal` runs the body of an instance keeps the memory in the list.
    This is also true if its `cal` is false.
  - A switch after such a scan keeps the memory listed if the new program still has that
    `ons`.
  - A scan also keeps each listed memory on a rung that a jump skipped, until a scan runs
    its instruction. This applies to the program and to each body that ran.
  - A listed memory that no rung of a routine that ran holds is used up. Only a plain
    swap of programs can cause this.

  ## `switched`

  An online edit's switch sets `switched`, and a scan clears it. The edit reads it to know
  if the program that it stops ran a scan after the last switch. Then the state holds what
  that program last gave the host. `Logex.Runtime.restart/3` does not change it, because a
  restart is not a scan.

  ## `faults`

  `faults` holds the `%Logex.Fault{}` structs of the last scan, in the order that they
  happened, or `[]`. `Logex.Fault` gives each kind.

  - `Logex.Runtime.instance/1` gives `[]`.
  - Each scan replaces the list with its own.
  - `put_inputs/3`, `restart/3` and the switch of an edit keep it, because none of them is
    a scan.
  - So read the list after the scan that gave the state.

  A resource reports each fault as an event of its cycle and keeps none. Between cycles,
  the state of an instance in a resource has `[]`.

  ## See also

  - [Faults](faults.md)
  - [The host contract](host-contract.md)

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  @enforce_keys [:type, :env, :now, :first]
  defstruct [:type, :env, :now, :first, ons_blocked: [], switched: false, faults: []]

  # RV-24's review (F3): an instance of a program of no line holds no tag, so `env`'s key is
  # optional.
  @typedoc "The state of an instance, with the fields that the documentation of the module gives."
  @type t :: %__MODULE__{
          type: String.t() | nil,
          env: %{optional(String.t()) => integer | float | tuple | map},
          now: non_neg_integer,
          first: boolean,
          ons_blocked: [String.t()],
          switched: boolean,
          faults: [Logex.Fault.t()]
        }
end
