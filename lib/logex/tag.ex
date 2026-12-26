defmodule Logex.Tag do
  # Published text: decisions 53 (block names), 151 and 154 (arrays), 267 to 270 (retain),
  # and OE-1 (no initial value on an instance from Elixir).

  @moduledoc """
  One declared tag: a named value of a program.

  A compile makes these from the declaration lines. Use `new!/5` to make one in Elixir.

  | Field | Value |
  |---|---|
  | `name` | The name of the tag, a string |
  | `type` | An elementary type, a function block type or an array |
  | `section` | `:var`, `:var_input`, `:var_output` or `:var_external` |
  | `initial` | The initial value as declared, or `nil` |
  | `line` | The line of the declaration in the source, or `nil` for a tag from Elixir |
  | `retain` | `:retain`, `:non_retain` or `nil` |

  ## Types

  An elementary type is a row of `Logex.Declarations.table/0`:

  - `:bool`
  - the integers `:sint` to `:ulint`, 8 types
  - the bit strings `:byte` to `:lword`
  - the reals `:real` and `:lreal`

  An instance of a function block has a `%Logex.FbType{}`, the schema itself, as its type.
  It can be a built-in type such as `Logex.FbType.ton()`. It can also be a user block's
  type that `Logex.compile/2` gives for the block's file.

  In a compiled program, and in the compiled body of a user block, an instance of a user
  block names its type, `{:block, name}`. The `blocks` table of the program or of the
  outermost type holds that type 1 time. `Logex.Program.typed_tags/1` gives the tag table
  with each type itself. A tag from Elixir holds the type itself.

  A type can be an array, `{:array, type, dims}`, with 1 to 3 sizes:

  | Array | Example | Rules |
  |---|---|---|
  | Of an elementary type | `{:array, :int, [4, 8]}` for `int[4,8]` | `initial` is `nil` or a list |
  | Of instances | `{:array, %Logex.FbType{}, dims}` for `ton[4]` or `gate[4]` | Declared in `var` only, with no initial list |

  An initial list has 1 value for each element, in the order of the elements. The
  rightmost subscript changes fastest. In a compiled program, an array of a user block's
  instances names its type, `{:array, {:block, name}, dims}`.

  ## Initial values

  A tag with no initial value (`nil`) starts at 0, or at 0.0 for a real
  (`Logex.Program.initial_env/1`). You give an instance no initial value: its members
  start where its type says.

  A compiled timer is different. It has its preset, the number on the `ton` that runs it,
  as `%{"pre" => 5000}`. Only the compiler makes that map. A tag from Elixir has none.

  ## The qualifier `retain`

  `:retain` is for `var retain count dint`. `:non_retain` is for `var non_retain jog bool`.
  `nil`, the default, is a line with no qualifier. Such a tag is not retained, unless an
  instance that holds it is retained (the `retained` field of `Logex.Program`).

  The `var_input` of a program and a `var_external` take no qualifier.

  ## See also

  - [Declarations and types](declarations-and-types.md)
  - [Keep values across a restart](keep-values-across-a-restart.md)
  """
  @enforce_keys [:name, :type, :section]
  defstruct [:name, :type, :section, initial: nil, line: nil, retain: nil]

  @typedoc """
  The type of a tag.

  - An elementary type.
  - A function block type.
  - An array of 1 of these, with 1 to 3 dimensions.

  A tag in a compiled program names a user block by `{:block, name}`. The `blocks` table
  of the program holds that block.
  """
  @type type ::
          Logex.Declarations.elementary()
          | Logex.FbType.t()
          | {:block, String.t()}
          | {:array, Logex.Declarations.elementary() | Logex.FbType.t() | {:block, String.t()},
             [pos_integer]}

  @typedoc "The section that declares a tag."
  @type section :: :var | :var_input | :var_output | :var_external

  @typedoc """
  The initial value of a tag.

  | Value | Meaning |
  |---|---|
  | A number | The initial value of an elementary tag |
  | A list of numbers | The initial values of an array |
  | `nil` | 0, or 0.0 for a real |
  | `%{"pre" => 5000}`, `%{"pv" => 5}` | The preset of a compiled timer (`pre`) or counter (`pv`), from its instruction |
  | A map of such maps | The presets of an array of instances, by the subscripts of each element |

  The compiler makes the 2 map forms. `new!/5` refuses an initial value on an instance.
  """
  @type initial ::
          integer
          | float
          | [integer | float]
          | %{optional(String.t()) => integer}
          | %{optional(term) => %{optional(String.t()) => integer}}
          | nil

  @typedoc "A declared tag, with the fields that the documentation of the module gives."
  @type t :: %__MODULE__{
          name: String.t(),
          type: type,
          section: section,
          initial: initial,
          line: pos_integer | nil,
          retain: :retain | :non_retain | nil
        }

  # Published text: decisions 24 and 28 (OE-1), 54 (a type edited by hand), 296 (the
  # options), 583 to 586, 610 and 613 (what a refusal quotes).

  @doc """
  Makes a tag in Elixir, with the same rules as a declaration line
  (`Logex.Declarations.check/1`).

  | Argument | Default | Value |
  |---|---|---|
  | `name` | None | The name of the tag |
  | `type` | None | A type, as `t:type/0` |
  | `section` | `:var` | A section, as `t:section/0` |
  | `initial` | `nil` | An initial value, as `t:initial/0` |
  | `options` | `[]` | `retain:` and `non_retain:` |

  It returns the `%Logex.Tag{}`.

  A tag with no initial value starts at the value that its type gives:

  - a bool, an integer or a bit string at 0, and a real at 0.0
  - an array with each element so
  - an instance of a function block where its type says (`Logex.FbType.initial/2`), and an
    array of instances with each element so

  ## The qualifier

  Give the line's own word as the key of an option:

  | Call | Declaration line |
  |---|---|
  | `new!("c", :dint, :var, nil, retain: true)` | `var retain c dint` |
  | `new!("c", :dint, :var, nil, non_retain: true)` | `var non_retain c dint` |
  | `false`, or no option | A line with no qualifier |

  The `retain` field of the struct holds the atom, `:retain`, `:non_retain` or `nil`.
  `Logex.Declarations.check/1` refuses a `%Logex.Tag{}` that you build by hand with a
  different value.

  ## Errors

  It raises `ArgumentError` with the message that a declaration line gets for the same
  problem.

  ### The options

  logex checks the options before it checks the declaration. It lists each of these
  problems as a line of 1 `ArgumentError`:

  - The options are not a keyword list, such as `:retain` alone.
  - An option has a different name.
  - A value is not `true` or `false`.
  - An option appears 2 times.
  - Both options are `true`: a line takes `retain` or `non_retain`, not both.

  ### Rules that no line can express

  logex also refuses these tags, so each tag from Elixir can also be written as text:

  - An initial value on an instance. The message is that of `var t1 ton 5`. The preset of a
    timer is the number on its `ton`, and a `ton` replaces any other value.
  - A user block type that is not the type that its source text compiles to
    (`Logex.FbType.user?/1`), for example one with an edited body.
  - A `retain` or `non_retain` on a `var_external`. Its global carries the qualifier. A
    program's compile refuses one on the program's `var_input`, also with an
    `ArgumentError`.
  - An initial value of -0.0 for a real, also in an array. No real holds -0.0, and a line
    `-0.0` reads as 0.0 (`Logex.Configuration.check/1` has the same rule for a global).

  ### What a message quotes

  A message quotes a value as the section "What a refusal quotes" of `Logex` says:

  - A number of more than 10,000 characters shows as its first 24 characters and its
    length, as in this message:

  <!-- unchecked: the message of an ArgumentError -->
  ```text
  `x` is a dint: `100000000000000000000000…` (100001 characters) is outside -2147483648 to 2147483647
  ```

  - A value that is not a number shows as `inspect/1` shows it, with long numbers cut.
  - A name of more than 4,096 bytes shows as its first 4,096 bytes and its length. This
    also applies to a name with `.` parts or a subscript. A line to copy in that message
    has the cut start of the name.
  - A name that is not UTF-8 text shows as `inspect/1` shows it. A type value shows as
    `inspect/1` cuts it.
  - A declaration line in a source with the same problem gets the whole name, as each
    compile diagnostic does.

  The message lists at most 100 problems. Then it says how many more there are.
  """
  @spec new!(String.t(), type) :: t
  @spec new!(String.t(), type, section) :: t
  @spec new!(String.t(), type, section, initial) :: t
  @spec new!(String.t(), type, section, initial, retain: boolean, non_retain: boolean) :: t
  def new!(name, type, section \\ :var, initial \\ nil, options \\ []),
    do:
      Logex.Declarations.validate!(%__MODULE__{
        name: name,
        type: type,
        section: section,
        initial: initial,
        retain: qualifier!(options, name)
      })

  # Decision 296: the qualifier's options, read in clauses, every problem a line.
  @options [:retain, :non_retain]

  defp qualifier!(options, name) when is_list(options),
    do: options(options, options, name, %{}, [])

  defp qualifier!(options, name), do: raise(ArgumentError, shape(options, name))

  defp options([], _all, name, seen, problems), do: chosen(seen, name, Enum.reverse(problems))

  defp options([{key, _value} | rest], all, name, seen, problems) when is_map_key(seen, key),
    do: options(rest, all, name, seen, ["`#{key}:` is given twice for #{label(name)}" | problems])

  defp options([{key, value} | rest], all, name, seen, problems)
       when key in @options and is_boolean(value),
       do: options(rest, all, name, Map.put(seen, key, value), problems)

  defp options([{key, value} | rest], all, name, seen, problems) when key in @options,
    do:
      options(rest, all, name, Map.put(seen, key, value), [
        "`#{key}:` for #{label(name)} takes true or false, found #{shown(value)}" | problems
      ])

  defp options([{key, value} | rest], all, name, seen, problems) when is_atom(key),
    do:
      options(rest, all, name, Map.put(seen, key, value), [
        "unknown option #{shown(key)} for #{label(name)}: Logex.Tag.new!/5 takes " <>
          "`retain:` and `non_retain:`"
        | problems
      ])

  defp options(_improper, all, name, _seen, _problems), do: raise(ArgumentError, shape(all, name))

  # Every problem a line of the one message, both `true` the last of them.
  defp chosen(%{retain: true, non_retain: true}, name, problems),
    do:
      raise(
        ArgumentError,
        Logex.Declarations.told(
          problems ++
            [
              "#{label(name)} takes `retain: true` or `non_retain: true`, not both, as a " <>
                "declaration takes `retain` or `non_retain`, not both"
            ]
        )
      )

  defp chosen(_seen, _name, [_ | _] = problems),
    do: raise(ArgumentError, Logex.Declarations.told(problems))

  defp chosen(%{retain: true}, _name, []), do: :retain
  defp chosen(%{non_retain: true}, _name, []), do: :non_retain
  defp chosen(_seen, _name, []), do: nil

  defp shape(options, name),
    do:
      "the options of #{label(name)} are a keyword list, `retain: true` or " <>
        "`non_retain: true`, found #{shown(options)}"

  defp label(name), do: Logex.Lexer.quoted_text(name)

  # A value a refusal shows, as `inspect/1` does, each long number in it cut (decision
  # 583, `Logex.Lexer.inspected/2`).
  defp shown(value), do: Logex.Lexer.inspected(value)
end
