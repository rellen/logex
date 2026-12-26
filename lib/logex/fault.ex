defmodule Logex.Fault do
  # Published text: decisions 78, 99, 113, 150, 153, 160, 164, 233 and 514.

  @moduledoc """
  A fault that a scan met: a problem that logex finds only while the program runs.

  IEC calls it an error. logex reports it to the host and never raises it. The scan
  continues in each case.

  | Field | Value |
  |---|---|
  | `severity` | `:minor` or `:major` |
  | `kind` | What happened |
  | `instruction` | The mnemonic that met it |
  | `path` | The instance of a block that holds the instruction, or `nil` |
  | `file` | The file of the routine, or `nil` |
  | `line` | The line of the instruction in that file |
  | `read` | The value that was out of range, or `nil` |

  ## Severity

  | `severity` | What it does to the plant |
  |---|---|
  | `:minor` | The plant runs on |
  | `:major` | `Logex.Runner` trips at the end of the step in which the round met its first one |

  ## Kinds

  Your code must accept a kind that it does not know.

  | `kind` | Severity | Cause | What the instruction does |
  |---|---|---|---|
  | `:divide_by_zero` | `:minor` | A `div` or a `mod` with the divisor 0 | It gives 0, or 0.0 to a real, and passes no power in that scan |
  | `:negative_sqrt` | `:minor` | A `sqrt` with a negative source | It gives 0.0 and passes no power in that scan |
  | `:bit_out_of_range` | `:major` | A bit number in a tag, `status.[n]`, outside the bits of its word | Nothing, and passes no power |
  | `:index_out_of_range` | `:major` | A subscript in a tag, `weights[slot]`, outside its dimension | Nothing, and passes no power |

  The last 2 happen when the instruction reads or writes the bit or the element. In Logix,
  the second of them is major fault 4/20 (1756-RM018A p.884).

  ## `instruction`

  - `:div` or `:mod` for a divisor of 0.
  - `:sqrt` for a negative root.
  - For a bit or an index out of range, the instruction of the operand: `:xic`, `:ote`,
    `:move`, `:and`, `:cal` and the others.

  ## `path`, `file` and `line`

  - `path` is `nil` for the rungs of the program. For a body of a user block, it is the
    path of the instance, such as `"s1"`. 1 level down it is `"s1.inner"`, as an access
    path names it.
  - `file` is the file of the routine that holds the instruction, the program's or the
    block's, as `Logex.compile_file/1` read it. It is `nil` for one compiled from text.
  - `line` is the line of the instruction in that file.

  ## `read`

  | Kind | `read` | Example |
  |---|---|---|
  | `:bit_out_of_range` | The bit number | `16` for `drive_faults.[sel]` with `sel` 16, in a `word` |
  | `:index_out_of_range` | A tuple of every subscript of the element, 1 for each dimension | `{8}` for `weights[slot]` with `slot` 8 in an `int[8]`, and `{1, 9}` for `grid[1,c]` with `c` 9 |
  | `:negative_sqrt` | The source | `-0.25` for `sqrt fan_var fan_dev` with `fan_var` -0.25 |
  | `:divide_by_zero` | `nil` | |

  `inspect/1` shows a tuple as numbers. It shows a list such as `[9]` as text, `~c"\\t"`.

  ## Where a host sees a fault

  - A lone instance: in `state.faults`, after `Logex.Runtime.call/4`, `scan/2` and
    `scan/3`, in the order that the faults happened, or `[]`.
  - A resource: as an event of the cycle, `{:fault, task, instance, fault}`, after the
    event `{:ran, task, instance, now}` of its scan (`Logex.Runtime`). `instance` is the
    name of the program instance. A block's fault is at `"\#{instance}.\#{fault.path}"`.

  ## See also

  - [Faults](faults.md)
  - [Find why a plant tripped](find-why-a-plant-tripped.md)

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  @enforce_keys [:severity, :kind, :instruction, :path, :file, :line]
  defstruct [:severity, :kind, :instruction, :path, :file, :line, read: nil]

  @typedoc "A fault, with the fields that the documentation of the module gives."
  @type t :: %__MODULE__{
          severity: :minor | :major,
          kind: :divide_by_zero | :bit_out_of_range | :negative_sqrt | :index_out_of_range,
          instruction: atom,
          path: String.t() | nil,
          file: String.t() | nil,
          line: pos_integer,
          read: number | tuple | nil
        }
end
