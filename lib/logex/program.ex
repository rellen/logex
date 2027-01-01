defmodule Logex.Program do
  # Published text: decisions 34, 53, 54, 150, 151, 197, 269, 270, 514, 598 and fix F15.

  @moduledoc """
  A compiled program: a program type in IEC's words, named and with no state.

  Each instance of it keeps its own state (`Logex.Runtime`), so 1 program can run as many
  instances as necessary.

  ## Fields

  | Field | Value |
  |---|---|
  | `name` | The name of the program |
  | `source` | The text that it was compiled from |
  | `file` | The file that `Logex.compile_file/1` read, or `nil` |
  | `rungs` | The lowered rungs |
  | `tags` | The tag table, by name |
  | `blocks` | The types of the user blocks that the program holds |
  | `units` | The unit of each timer that does not count in ms |
  | `reals` | The type of each tag that is a real |
  | `arrays` | The type of each tag that is an array |
  | `retained` | The paths that a warm restart keeps |
  | `warnings` | The warnings, in line order |

  ### `name`, `source` and `file`

  - `Logex.compile/2` and `Logex.compile_file/1` set `name`. It is `nil` only for a program
    that you build with `Logex.Compiler.instructionize/3` directly, or by hand.
  - `source` is the text of a compile from `Logex.compile*`. The body of a block must be
    the one that its text compiles to, wherever you give the block's type
    (`Logex.FbType.user?/1`). So logex compiles it again from this text.
  - `file` is the path that `Logex.compile_file/1` read, and `nil` for a program from
    text. A diagnostic about the program that names a line, such as one of an online edit
    (`Logex.Edit`), also names that file.
  - A block's body from a file keeps the path, a file named after the block. Each of its
    warnings has it.

  ### `rungs` and `tags`

  `rungs` are the lowered rungs. A declaration line is a rung of the parse tree, but never
  a rung here. `tags` is the tag table, by the name of each tag.

  ### `blocks`

  `blocks` is the only table of the user block types that the program holds:

  - It has every type that an instance is of, at any depth, 1 time each, by name.
  - The table holds each type without a table inside it (`Logex.FbType.held/1`).
  - The tag of an instance, at any depth, names its type, `{:block, name}`.
  - The compiled body of a block, the outermost type, holds the table of that type in the
    same way.

  So a copy of a program or of a type grows with the number of different types in it.
  The shape of its nesting does not matter. `typed_tags/1` gives the tag table with each
  type itself. A built-in type, such as `ton`, is in no table: each tag holds it.

  ### `units`, `reals` and `arrays`

  The compiler sets each of these 1 time from the tag table. A scan reads them with the
  routine that it runs. A block's body has its own. Each is `nil` if the routine has
  nothing for it, and then a scan spends no look-up on it.

  | Field | Content | Rule |
  |---|---|---|
  | `units` | What 1 ms of the clock adds to the `acc` of each timer that does not count in ms. A long timer such as `ton_ltime` counts in ns, so it gets 1,000,000 | `units/1` |
  | `reals` | `:real` or `:lreal` for each tag that is a real, also an array of reals | `reals/1` |
  | `arrays` | `{:array, type, dims}` for each tag that is an array | `arrays/1` |

  A `move` or a `cal`'s copy out into a real writes the nearest value of the real. The
  runtime holds an array as a tuple, and a host's value as a list. So it takes a host's
  inputs and gives its outputs through `arrays`. A write of 1 element of an array of reals
  writes the nearest value.

  ### `retained`

  `retained` is each path that a warm restart keeps, sorted, or `nil` if there is none:

  - a tag whole, such as `count` or `weights`
  - an instance whole, such as `boxes`, when every member of it is retained
  - if not, the path of each retained member, such as `s1.count`
  - in an array of a user block's instances, `gates[*].count` for the member of every element

  The nearest qualifier on the path of a member wins. logex reads the member's first,
  then that of each instance that holds it, out to the program's tag. A member with none
  is not retained. A built-in's members follow their instance. See `retained/2`.

  ### `warnings`

  `warnings` are `%Logex.Diagnostic{severity: :warning}` structs, in line order. After them
  come the warnings of the block types that the program holds:

  - With `Logex.compile_file/1`, those of each block that it loaded, with the block's file.
  - With `Logex.compile/2` and `types:`, those of each type in `blocks`.

  A block's body has only its own warnings.

  ## See also

  - [Declarations and types](declarations-and-types.md)
  - [Warnings](warnings.md)

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  import Logex.Declarations, only: [is_elementary: 1]
  import Logex.Parser, only: [is_literal: 1]
  import Logex.Array, only: [is_array: 1]

  @reals Logex.Declarations.reals()

  @enforce_keys [:rungs, :tags]
  defstruct [
    :rungs,
    :tags,
    name: nil,
    source: nil,
    file: nil,
    warnings: [],
    blocks: %{},
    units: nil,
    reals: nil,
    arrays: nil,
    retained: nil
  ]

  # RV-24's review (F3): `tags` and `blocks` may be empty, a program of no line holding
  # none, so each key is optional; `units`, `reals` and `arrays` are nil where they would
  # be empty, so a map of them holds one key or more.
  @typedoc "A compiled program, with the fields that the documentation of the module gives."
  @type t :: %__MODULE__{
          rungs: [{:rung, list}],
          tags: %{optional(String.t()) => Logex.Tag.t()},
          blocks: %{optional(String.t()) => Logex.FbType.t()},
          units: nil | %{String.t() => pos_integer},
          reals: nil | %{String.t() => :real | :lreal},
          arrays: nil | %{String.t() => {:array, atom, [pos_integer]}},
          retained: nil | [String.t()],
          name: String.t() | nil,
          source: String.t() | nil,
          file: String.t() | nil,
          warnings: [Logex.Diagnostic.t()]
        }

  # Published text: decisions 87, 150, 151, 154, 157, 188, 266, 270, 271, 273, 277, 278,
  # 282, 308, 311, 329 and 378.

  @doc """
  Returns the first `env` of `program`: every declared tag at its initial value.

  | Tag | Starts at |
  |---|---|
  | With an initial value | That value. A real holds the nearest value of its type |
  | A bool, integer or bit string with none | 0 |
  | A real with none | 0.0 |
  | An array | A tuple, each element so, or from its initial list |
  | An instance of a function block | A map of its members, each at its start value |
  | An array of instances | A tuple of such maps |

  A compiled timer starts with the preset of the `ton` that runs it. An instance of a user
  block starts as its type says (`Logex.FbType`). Each member starts at its initial value,
  and each instance inside it also does, at any depth. The function reads the tags through
  `typed_tags/1`, also for a block's body, which runs as a program.

  For example, `var x real 0.1` starts at 0.10000000149011612, and `var x real 0` at 0.0.

  ## The 1 rule for new state

  A new piece of state starts by this function:

  - `Logex.Runtime.instance/1` and `Logex.Runtime.restart/3` start every tag by it.
  - The switch of an online edit (`Logex.Edit`) starts each tag that it adds by it.
  - `Logex.Runtime.start/1` and `Logex.Runtime.restart/2` start every program instance of a
    configuration by it, through `instance/1` and `restart/3`.

  ## Exceptions in an online edit

  An instance that the edit changes already holds state. These rules apply:

  - `first` stays `false`.
  - An `ons` that the edit adds or changes is blocked for 1 scan by the instance's
    `ons_blocked`. A new instance relies on `first` for this.
  - A counter's edge memory, `cu` or `cd`, is blocked by its path if the edit adds its
    instruction or changes its rung. Its next run counts no edge.
  - A `tp`'s `en` is blocked in the same way. Its next run starts no pulse.
  - The storage bit of an `osr` or an `osf` is blocked in the same way as an `ons`'s. Its
    next run sets no pulse.
  - A `var_input` that a switch starts or makes live is reported, because its value is the
    host's.
  - At the first test, a tag that the candidate adds starts by this rule. So does a tag
    whose value does not fit its type. This replaces what a plain swap left.
  - A kept tag or array element of an elementary type whose initial value changed keeps its
    value until a restart. The report entry is `:initial_changed`.
  - A tag that the switch starts at its new initial value gets no such entry.
  - A `var_input` of the program that starts gets no such entry, because a restart keeps
    its value.

  An event task's trigger and its last sample are state of a resource, not of a tag. Their
  rules are in `Logex.Runtime`.

  ## A retained path

  At a warm restart, `Logex.Runtime.restart/3` or `restart/2` with `:warm`:

  - A path that the program retains (`retained`) keeps its value, if the state holds it and
    it fits.
  - A retained timer's `last` is set to the instance's `now`, the time of its last scan.
  - Every other path starts by this rule, as at a cold restart. The `var_input` values stay.

  A path that nothing marks is not retained. So a program that marks nothing restarts warm
  exactly as it restarts cold.

  A start from a retained image, `Logex.Runtime.instance/2` or `start/2`, uses the same
  rule:

  - A retained path keeps the value of the image where it fits: it has exactly its type,
    under instances of the stored kinds. An integer for a real becomes the nearest real.
  - If not, the path starts by this rule. A retained timer's `last` is the `now` of the
    start.
  - A preset of a timer or a counter starts by this rule, whatever the image holds. It is
    the number on the instruction that runs it, as the switch of an edit moves it. A preset that no instruction gives keeps
    the value of the image, as any member does.

  The switch of an online edit writes no value for a change of qualifier.
  """
  def initial_env(%__MODULE__{} = program),
    do: Map.new(typed_tags(program), fn {name, tag} -> {name, start(tag)} end)

  defp start(%Logex.Tag{type: %Logex.FbType{} = type, initial: nil}),
    do: Logex.FbType.initial(type)

  # A timer's preset, from the `ton` that runs it (Logex.Compiler), is its `pre` to start.
  defp start(%Logex.Tag{type: %Logex.FbType{} = type, initial: inputs}),
    do: Logex.FbType.initial(type, inputs)

  defp start(%Logex.Tag{type: type, initial: nil}) when is_elementary(type),
    do: Logex.Declarations.zero(type)

  # M5-11 (decision 151): an array is a tuple, a tuple of tuples for more dimensions, each
  # element at its type's zero or at its initial list's value, in the elements' order, a
  # real's held at its nearest.
  # M5-14 (decision 154): an array of instances, each element an instance at its type's
  # start, its preset the one the compiler gave it by its index (`Logex.FbType.started/2`).
  defp start(%Logex.Tag{type: {:array, %Logex.FbType{}, _} = type, initial: initial}),
    do: Logex.FbType.started(type, initial)

  defp start(%Logex.Tag{type: {:array, _, _} = type, initial: initial}),
    do: Logex.Array.started(type, initial)

  defp start(%Logex.Tag{initial: nil}), do: 0

  # M5-10 (decision 150): a real's initial value is held as its nearest value, a `real`'s
  # rounded to a single, `var x real 0.1` starting at 0.10000000149011612, and an integer
  # one as the real it is, `var x real 0` at 0.0.
  defp start(%Logex.Tag{type: type, initial: initial}) when type in @reals,
    do: Logex.Real.nearest(type, initial)

  defp start(%Logex.Tag{initial: initial}), do: initial

  # Published text: decision 53.

  @doc """
  Returns the tag table of `program` with the type of each instance itself.

  Each tag that names a type of `blocks`, `{:block, name}` or an array of them, gets that
  type as it reads inside the program (`Logex.FbType.within/2`). Each other tag stays as it
  is.

  A compile works over this table. So do the walks that read the slots of an instruction
  (`Logex.Compiler.signature/2`, `Logex.Warnings.of/2`), the runtime and an edit.

  The tags share each type and the 1 table. So the cost is 1 entry for each tag, with no
  copy of a type.

  A tag whose name `blocks` does not have stays as it is. So does each tag when `blocks`
  is not a map. Only a program that you build by hand can have either one.
  """
  def typed_tags(%__MODULE__{tags: tags, blocks: blocks}),
    do: Map.new(tags, fn {name, tag} -> {name, typed(tag, blocks)} end)

  defp typed(%Logex.Tag{type: {:block, name}} = tag, blocks) when is_map(blocks),
    do: held(Map.fetch(blocks, name), tag, blocks)

  # M5-14 (decision 154): an array of instances of a user block names its type so too,
  # `{:array, {:block, name}, dims}`, given its elements' type itself.
  defp typed(%Logex.Tag{type: {:array, {:block, name}, dims}} = tag, blocks) when is_map(blocks),
    do: held_array(Map.fetch(blocks, name), tag, {blocks, dims})

  defp typed(tag, _blocks), do: tag

  defp held({:ok, %Logex.FbType{body: %__MODULE__{}} = type}, tag, blocks),
    do: %{tag | type: Logex.FbType.within(type, blocks)}

  defp held(_not_held, tag, _blocks), do: tag

  defp held_array({:ok, %Logex.FbType{body: %__MODULE__{}} = type}, tag, {blocks, dims}),
    do: %{tag | type: {:array, Logex.FbType.within(type, blocks), dims}}

  defp held_array(_not_held, tag, _at), do: tag

  # Decision 182: the instructions that compute in their destination's type (M5-4,
  # decision 147), each writing its last operand.
  @doc false
  # The name of the user block type a compiled table's tag holds instances of, `{:block,
  # name}` or since M5-14 an array of them, `{:array, {:block, name}, dims}`, or nil for any
  # other type (decision 53).
  def held_name({:block, name}), do: name
  def held_name({:array, {:block, name}, _dims}), do: name
  def held_name(_type), do: nil

  @computing [:add, :sub, :mul, :div, :mod, :neg, :abs]
  # M5-10: `sqrt`, which computes in its destination's type, always a real.
  @rooting [:sqrt]

  # The conversions into a real, `int_to_real` and `real_to_lreal`, which write one.
  @to_reals for from <- Logex.Declarations.integers() ++ @reals,
                to <- @reals,
                word = Logex.Declarations.conversion(from, to),
                do: String.to_atom(word)

  # The instructions that write bools, each into every operand they have: the coils and the
  # one-shots.
  @coils [:ote, :otl, :otu, :ons, :osr, :osf]

  # M5-8 (decisions 147 and 155): the bitwise instructions, which compute in their
  # destination's type too, an integer's or a bit string's, each writing its last operand.
  @bitwise [:and, :or, :xor, :not, :shl, :shr, :rol, :ror]

  # Published text: decisions 147, 150, 155, 182 and 206.

  @doc """
  Returns the type that an arithmetic instruction computes in: that of its destination, in
  the tag table of the routine that holds it.

  `destination` is an operand of the IR: a tag, a member of a built-in instance, a bit or
  an element. A member of a built-in instance is the only kind of member that logic outside
  a block writes. `tags` is a typed tag table (`typed_tags/1`).

  It returns `{:ok, type}` where the type is an integer or a real, as each compile gives.
  If not, it returns `{:error, what}`, where `what` says what the destination is. Only a
  program that was edited by hand after it compiled gives this. `edited_by_hand/1` refuses
  such a program where you first hand it in. The scan of the runtime and that check both
  read this function. It is `destination/3` with the kind `:arithmetic`.
  """
  def destination(destination, tags), do: destination(destination, tags, :arithmetic)

  @doc """
  Returns the type that an instruction of `kind` computes in: that of its destination, by
  the rule of `destination/2`.

  | `kind` | Instructions | `{:ok, type}` for |
  |---|---|---|
  | `:arithmetic` | The arithmetic instructions | An integer or a real |
  | `:bitwise` | The bitwise instructions | An integer, a bit string or a bool, a bit such as `status.3` among them |
  | `:real` | `sqrt` | A real |

  For `:bitwise`, a type that is none of these gives `{:error, {:bits, type}}`. For `:real`,
  a type that is no real, an integer's among them, gives `{:error, {:real, type}}`.
  """
  def destination({:name, _, name}, tags, kind),
    do: tag_destination(Map.fetch(tags, name), kind)

  def destination({:member, _, [instance, member]}, tags, kind),
    do: instance_destination(Map.fetch(tags, instance), {instance, member}, kind)

  # Decision 206: a bit of a tag or member, `status.3`, is a bool, which a bitwise
  # instruction computes in and an arithmetic one never does.
  # M5-14 (decision 154): a member of an element of an array of built-in instances, the
  # member's type, `lane_c[1].pv` an int's for a `ctu_int`.
  def destination({:member, _, element, [member]}, tags, kind),
    do:
      instance_destination(
        element_instance(Map.fetch(tags, elem(element, 2))),
        {elem(element, tuple_size(element) - 1), member},
        kind
      )

  def destination({:bit, _, _path, _n, _mask, _name}, _tags, kind), do: computing(:bool, kind)

  # M5-9: so is a bit whose number a tag holds, `status.[n]` (decision 160).
  def destination({:bit_at, _, _path, _index, _width, _name}, _tags, kind),
    do: computing(:bool, kind)

  # M5-11 (decision 151): an element computes in its array's elements' type.
  def destination({:element, _, array, _index, _name}, tags, kind),
    do: element_destination(Map.fetch(tags, array), kind)

  # M5-12: so does an element a tag subscripts.
  def destination({:element_at, _, array, _index, _dims, _name}, tags, kind),
    do: element_destination(Map.fetch(tags, array), kind)

  def destination(_no_tag, _tags, _kind), do: {:error, :no_tag}

  defp element_instance({:ok, %Logex.Tag{type: {:array, type, _dims}} = tag}),
    do: {:ok, %{tag | type: type}}

  defp element_instance(_no_array), do: :error

  defp element_destination({:ok, %Logex.Tag{type: {:array, type, _dims}}}, kind),
    do: computing(type, kind)

  defp element_destination({:ok, %Logex.Tag{type: type}}, _kind),
    do: {:error, {:not_an_array, type}}

  defp element_destination(:error, _kind), do: {:error, :undeclared}

  defp tag_destination({:ok, %Logex.Tag{type: type}}, kind), do: computing(type, kind)
  defp tag_destination(:error, _kind), do: {:error, :undeclared}

  defp instance_destination(
         {:ok, %Logex.Tag{type: %Logex.FbType{body: nil} = type}},
         {_instance, member},
         kind
       ),
       do: member_destination(Logex.FbType.member(type, member), type, kind)

  defp instance_destination({:ok, %Logex.Tag{type: type}}, {instance, _member}, _kind),
    do: {:error, {:instance, instance, type}}

  defp instance_destination(:error, {instance, _member}, _kind),
    do: {:error, {:no_instance, instance}}

  defp member_destination({:ok, %Logex.FbType.Member{type: type}}, _owner, kind),
    do: computing(type, kind)

  defp member_destination(:error, owner, _kind), do: {:error, {:no_member, owner}}

  # The integer types, the one table's (Logex.Declarations.integers/0), read once here,
  # and since M5-8 the bit strings, which a bitwise instruction computes in too.
  @integers Logex.Declarations.integers()
  @bit_strings Logex.Declarations.bit_strings()
  @whole @integers ++ @bit_strings

  # The conversions and truncations into an integer or a bit string, each to the kind of
  # value it writes, whatever its destination is.
  @to_whole for(
              from <- Logex.Declarations.convertible() ++ @reals,
              to <- @whole,
              word = Logex.Declarations.conversion(from, to),
              do: {word, to}
            )
            |> Enum.concat(for from <- @reals, to <- @integers, do: {"#{from}_trunc_#{to}", to})
            |> Map.new(fn {word, to} ->
              {String.to_atom(word), Map.get(%{true: :bit_string}, to in @bit_strings, :integer)}
            end)

  defp computing(type, kind) when type in @integers and kind != :real, do: {:ok, type}
  # M5-10: a real, which the arithmetic computes in, and `sqrt`'s destination always.
  defp computing(type, kind) when type in @reals and kind in [:arithmetic, :real], do: {:ok, type}
  defp computing(type, :real), do: {:error, {:real, type}}
  defp computing(type, :bitwise) when type in @bit_strings, do: {:ok, type}
  defp computing(:bool, :bitwise), do: {:ok, :bool}
  defp computing(type, :arithmetic), do: {:error, {:type, type}}
  defp computing(type, :bitwise), do: {:error, {:bits, type}}

  # Published text: decisions 151, 197, 269 and 270.

  @doc """
  Returns the unit of each timer of `tags` whose unit is not the millisecond, by name, or
  `nil` if there is none.

  The unit is the `per_ms` of the timer's type (`Logex.FbType.rules/1`), 1,000,000 for a
  long timer. Plain timers, which count in ms, and other tags are not in the map.

  This is the 1 rule for the `units` of a program. The compiler gives it to every program
  and body that it builds. `edited_by_hand/1` checks a program against it.
  """
  def units(tags) when is_map(tags), do: elem(settled(tags), 0)

  @doc """
  Returns the type of each tag of `tags` that is an array, by name, or `nil` if there is
  none.

  This is the 1 rule for the `arrays` of a program. The compiler gives it to every program
  and body that it builds. `edited_by_hand/1` checks a program against it.
  """
  def arrays(tags) when is_map(tags), do: elem(settled(tags), 2)

  @doc """
  Returns `{units, reals, arrays}` of a routine from 1 walk of its `tags`.

  It is the 1 rule for all 3 (`units/1`, `reals/1` and `arrays/1`), and the compiler gives
  them to every program and body that it builds. An elementary tag is a real or nothing.
  An array is an array, and also a real if it holds reals. An instance is a timer of a
  different unit, or nothing.
  """
  def settled(tags) when is_map(tags) do
    {units, reals, arrays, _retained} = settled(tags, %{})
    {units, reals, arrays}
  end

  @doc """
  Returns `settled/1` with the `retained` paths too: `{units, reals, arrays, retained}`,
  from the same walk of the tags.

  `blocks` is the table that reads `{:block, name}` of a compiled tag (`retained/2`).
  """
  def settled(tags, blocks) when is_map(tags) do
    {units, reals, arrays, retained, _untagged} = settled_in(tags, held_in(blocks))
    {units, reals, arrays, retained}
  end

  # `at` is the table with its quiet names (quiet/1), made once a check (edited_by_hand/1).
  # Decision 630 (RV-34): a value of the table that is no %Logex.Tag{} is kept among the
  # units, which few tags give, as `{:untagged, name, value}`, and given apart, so that the
  # walk that settles the tags finds it and a program of tags alone pays nothing for it.
  defp settled_in(tags, at) do
    {units, reals, arrays, retained, _at} = Enum.reduce(tags, {[], [], [], [], at}, &keyed/2)
    {refused, units} = Enum.split_with(units, &refused?/1)
    {some(units), some(reals), some(arrays), listed(retained), refused}
  end

  defp refused?({:untagged, _name, _value}), do: true
  defp refused?({:unnamed, _name}), do: true
  defp refused?(_unit), do: false

  # Decision 648 (RV-35): a key of a routine's table that is no name, `:total` or `"a b"`,
  # which `instance/1` would take into the env beside the runtime's own keys, is kept
  # among the units as a value that is no tag is, whatever it holds. What a name is, is
  # decision 693's.
  defp keyed({name, _value} = entry, acc),
    do: named(Logex.Declarations.name?(name), entry, acc)

  defp named(true, entry, acc), do: settle(entry, acc)

  defp named(false, {name, _value}, {units, reals, arrays, kept, blocks}),
    do: {[{:unnamed, name} | units], reals, arrays, kept, blocks}

  defp held_in(blocks), do: {blocks, quiet(blocks)}

  # A %Logex.Tag{} with every key of its struct and no other.
  defguardp is_whole_tag(tag)
            when is_struct(tag, Logex.Tag) and map_size(tag) == 7 and is_map_key(tag, :name) and
                   is_map_key(tag, :type) and is_map_key(tag, :section) and
                   is_map_key(tag, :initial) and is_map_key(tag, :line) and
                   is_map_key(tag, :retain)

  # Decision 630 (RV-34), as RV-34's review found it short: a value of the table that is no
  # whole %Logex.Tag{}, one that names the struct but lacks one of its keys, as `Map.delete/2`
  # makes one, or holds one more, `%{__struct__: Logex.Tag}` among them, is no tag either, as
  # the state check refuses such a state (a5-data-model-7), where it passed the struct's
  # pattern and raised FunctionClauseError out of `tag_destination/2`.
  defp settle({name, value}, {units, reals, arrays, kept, blocks}) when not is_whole_tag(value),
    do: {[{:untagged, name, value} | units], reals, arrays, kept, blocks}

  # The common tag, elementary and unqualified, first, and passed over as before M6-1.
  defp settle({_name, %Logex.Tag{type: type, retain: nil}}, acc)
       when is_atom(type) and type not in @reals,
       do: acc

  defp settle({name, %Logex.Tag{type: type} = tag}, {units, reals, arrays, kept, blocks})
       when type in @reals,
       do: {units, [{name, type} | reals], arrays, own(tag.retain, name, kept), blocks}

  defp settle(
         {name, %Logex.Tag{type: {:array, element, _dims} = type} = tag},
         {units, reals, arrays, kept, blocks}
       )
       when element in @reals,
       do:
         {units, [{name, element} | reals], [{name, type} | arrays], own(tag.retain, name, kept),
          blocks}

  # M6-1: an instance nothing marks, of a built-in or of a block whose body keeps nothing,
  # keeps nothing, and is settled as before M6-1.
  defp settle({name, %Logex.Tag{type: %Logex.FbType{body: nil} = type, retain: nil}}, acc),
    do: unit(per_ms(Logex.FbType.rules(type)), name, acc)

  defp settle(
         {_name, %Logex.Tag{type: %Logex.FbType{body: %__MODULE__{retained: nil}}, retain: nil}},
         acc
       ),
       do: acc

  # M5-14 (decision 154): an array of instances is no host's value, so no array of
  # `arrays`, and its timers' unit, a long timer's, is its own under its name, each
  # element timing in it.
  # M6-2's review: one nothing marks, of a built-in or of a block whose body keeps
  # nothing, keeps nothing, and is settled as before M6-1.
  defp settle(
         {name, %Logex.Tag{type: {:array, %Logex.FbType{body: nil} = type, _}, retain: nil}},
         acc
       ),
       do: unit(per_ms(Logex.FbType.rules(type)), name, acc)

  defp settle(
         {name,
          %Logex.Tag{
            type: {:array, %Logex.FbType{body: %__MODULE__{retained: nil}} = type, _},
            retain: nil
          }},
         acc
       ),
       do: unit(per_ms(Logex.FbType.rules(type)), name, acc)

  defp settle({name, %Logex.Tag{type: {:array, %Logex.FbType{} = type, _dims}} = tag}, acc),
    do: instances_kept(tag, unit(per_ms(Logex.FbType.rules(type)), name, acc))

  # M6-2's review: so is a compiled program's instance of a block, `{:block, name}`, which
  # the check of a program handed in walks, passed over by a guard where its body retains
  # nothing, the held blocks that do not named once a routine (quiet/1), and walked
  # further only where it or the tag keeps anything, so that a program of unmarked blocks
  # is checked in no more than it was before M6-1.
  defp settle(
         {_name, %Logex.Tag{type: {:array, {:block, name}, _dims}, retain: nil}},
         {_, _, _, _, {_blocks, quiet}} = acc
       )
       when is_map_key(quiet, name),
       do: acc

  defp settle({_name, %Logex.Tag{type: {:array, {:block, _}, _dims}} = tag}, acc),
    do: instances_kept(tag, acc)

  defp settle({name, %Logex.Tag{type: type} = tag}, {units, reals, arrays, kept, blocks})
       when is_array(type),
       do: {units, reals, [{name, type} | arrays], own(tag.retain, name, kept), blocks}

  defp settle({name, %Logex.Tag{type: type} = tag}, {units, reals, arrays, kept, blocks})
       when is_atom(type),
       do: {units, reals, arrays, own(tag.retain, name, kept), blocks}

  defp settle(
         {_name, %Logex.Tag{type: {:block, name}, retain: nil}},
         {_, _, _, _, {_blocks, quiet}} = acc
       )
       when is_map_key(quiet, name),
       do: acc

  defp settle({_name, %Logex.Tag{type: {:block, _}} = tag}, acc), do: instances_kept(tag, acc)

  defp settle({name, %Logex.Tag{type: type} = tag}, acc),
    do: instances_kept(tag, unit(per_ms(Logex.FbType.rules(type)), name, acc))

  # The held blocks whose bodies retain nothing, by name, once a routine's settling.
  defp quiet(blocks) when map_size(blocks) == 0, do: blocks

  defp quiet(blocks),
    do:
      for(
        {name, %Logex.FbType{body: %__MODULE__{retained: nil}}} <- blocks,
        into: %{},
        do: {name, true}
      )

  defp unit(nil, _name, acc), do: acc

  defp unit(per_ms, name, {units, reals, arrays, kept, blocks}),
    do: {[{name, per_ms} | units], reals, arrays, kept, blocks}

  # M6-1: a tag of no instance is retained whole by its own qualifier alone.
  defp own(:retain, name, kept), do: [name | kept]
  defp own(_none, _name, kept), do: kept

  defp instances_kept(
         %Logex.Tag{name: name, type: type, retain: retain},
         {u, r, a, kept, {blocks, _quiet} = at}
       ),
       do: {u, r, a, kept(name, held_type(type, blocks), marked(retain, false)) ++ kept, at}

  defp some([]), do: nil
  defp some(units), do: Map.new(units)

  defp per_ms(%{per_ms: per_ms}) when is_integer(per_ms) and per_ms != 1, do: per_ms
  defp per_ms(_plain_or_no_timer), do: nil

  # Published text: decisions 269, 270, 331 and 379.

  @doc """
  Returns each path of `tags` that a warm restart keeps, sorted, or `nil` if there is none.

  This is the 1 rule for the `retained` of a routine. The compiler gives it to every
  program and body that it builds, and `edited_by_hand/1` checks a program against it.

  `tags` is a tag table. Each instance's type is itself (`typed_tags/1`), or `blocks` reads
  a compiled `{:block, name}`. Then the members of a user block and the types that they
  hold are read in that table (`Logex.FbType.type_of/2`).

  ## The nearest qualifier

  The qualifier nearest to a path wins. logex reads the tag's own `retain` first, then
  that of each instance that holds it, out to the tag of the program. No qualifier means
  not retained.

  ## Whole paths and members

  A path is listed whole where everything under it is retained. This applies to a tag, an
  array and a built-in instance. It also applies to a user block's instance, or an array of
  them, when no member at any depth is left out.

  If not, logex lists each retained member. It writes an element of an array of user block
  instances with `[*]`, as in `gates[*].count`.

  A whole path needs a mark on its line or outside it. An instance that no line
  outside marks lists what the `retained` of its body lists, with a prefix. So:

  | The block | The line of the instance | The list |
  |---|---|---|
  | Marks each member `retain` | No mark | `s1.count` and `s1.t` |
  | Marks each member `retain` | `retain` | `s1` |

  The 2 lists name the same leaves. Every reader of `retained` takes both: a warm restart,
  the retained image and the report of an edit compare the leaves under them. The list
  follows where you write `retain`.
  """
  def retained(tags, blocks \\ %{}) when is_map(tags), do: elem(settled(tags, blocks), 3)

  # `blocks` reads a compiled table's `{:block, name}` inside the table that holds it, as
  # typed_tags/1 does, for the check below, which walks a program's tags as they are.
  defp held_type({:block, name} = type, blocks),
    do: in_table(Map.fetch(blocks, name), type, blocks)

  defp held_type({:array, {:block, name}, dims} = type, blocks),
    do: in_array(in_table(Map.fetch(blocks, name), type, blocks), dims)

  defp held_type(type, _blocks), do: type

  defp in_table({:ok, %Logex.FbType{body: %__MODULE__{}} = type}, _named, blocks),
    do: Logex.FbType.within(type, blocks)

  defp in_table(_not_held, named, _blocks), do: named

  defp in_array(%Logex.FbType{} = type, dims), do: {:array, type, dims}
  defp in_array(named, _dims), do: named

  defp listed([]), do: nil
  defp listed(paths), do: Enum.sort(paths)

  defp marked(:retain, _held), do: true
  defp marked(:non_retain, _held), do: false
  defp marked(_none, held), do: held

  # An instance nothing outside marks keeps what its own body marks, the body's
  # `retained`, which its compile settled once and the check of the body holds it to, so
  # that a program of unmarked instances pays nothing for their depth; one an outer
  # qualifier retains is walked member by member, its own marks deciding.
  defp kept(path, %Logex.FbType{body: %__MODULE__{retained: retained}}, false),
    do: prefixed(retained, path <> ".")

  defp kept(path, {:array, %Logex.FbType{body: %__MODULE__{retained: retained}}, _dims}, false),
    do: prefixed(retained, path <> "[*].")

  defp kept(path, %Logex.FbType{body: %__MODULE__{}} = type, true),
    do: whole(members_kept(path <> ".", type, true), path)

  defp kept(path, {:array, %Logex.FbType{body: %__MODULE__{}} = type, _dims}, true),
    do: whole(members_kept(path <> "[*].", type, true), path)

  defp kept(path, _whole, true), do: [path]
  defp kept(_path, _whole, false), do: []

  # RV-33's review (F1): a held body's retained paths are read here before its own check
  # tells what is no path, so a path that is no text is passed over, where joining it
  # raised ArgumentError with Elixir's message, 100 KB with a long number.
  defp prefixed(paths, prefix) when is_list(paths) and length(paths) >= 0,
    do: for(path <- paths, is_binary(path), do: prefix <> path)

  defp prefixed(_none, _prefix), do: []

  defp members_kept(prefix, type, held),
    do:
      Enum.map(type.members, fn member ->
        path = prefix <> member.name
        {path, kept(path, Logex.FbType.type_of(type, member), marked(member.retain, held))}
      end)

  # Everything under it retained, it is one path; otherwise each member's own.
  defp whole(members, path) do
    every = Enum.all?(members, fn {member, kept} -> kept == [member] end)
    whole_or(every, path, members)
  end

  defp whole_or(true, path, _members), do: [path]
  defp whole_or(false, _path, members), do: Enum.flat_map(members, &elem(&1, 1))

  # Published text: decision 150.

  @doc """
  Returns the type, `:real` or `:lreal`, of each tag of `tags` that is a real, by name, or
  `nil` if there is none.

  This is the 1 rule for the `reals` of a program. The compiler gives it to every program
  and body that it builds. `edited_by_hand/1` checks a program against it.
  """
  def reals(tags) when is_map(tags), do: elem(settled(tags), 1)

  # Published text: decisions 53, 182, 190, 197, 616, 630 and 648.

  @doc """
  Returns 1 line for each problem that only a hand edit after the compile can cause.

  It returns `[]` for every program that a compile gives.

  Every entry point that takes a program checks it with this function, where you first hand
  it in.

  ## What a line reports

  | Problem | Line |
  |---|---|
  | A struct where a map must be, such as a `Date` as the tags or blocks of a routine. This also covers its units, reals and arrays | 1 line |
  | A routine's tags that are not a map, its rungs that are not a list, or a type's members that are not a list | 1 line |
  | A tag of a routine's table that is not a `%Logex.Tag{}` | 1 line for each tag, by name. The rest of the routine is not checked |
  | A key of the table that is not a name (`Logex.Declarations.name?/1`), such as `:total` or `"a b"` | 1 line for each key |
  | `units`, `reals`, `arrays` or `retained` that do not match the tags (`units/1`, `reals/1`, `arrays/1`, `retained/2`) | For example, a long timer left out of `units`, or a plain timer given one |
  | An arithmetic instruction whose destination has no integer or real type (`destination/2`), for example one retyped or taken out of the table | 1 line |
  | A bitwise instruction whose destination has no type that it can compute in (`destination/3`) | 1 line |
  | A real written where no real is: by a `move` or arithmetic that reads a real, a conversion to a real or a `cal` | 1 line |
  | An integer, a bit string or a bool written into a real: by a conversion, a truncation, a coil, `ons`, `osr` or `osf`. A `move` or a `cal` changes the value to a real in a tag or an element, but not in a member | 1 line for each destination |
  | An integer or a bit string written into a bool, for example by a `move`. The literals 0 and 1 are values of a bool | 1 line |
  | A value written into a whole instance or array, or a whole instance or array that a `move` or a `cal` copies | 1 line |
  | A write of a bit of a tag, an element or a member that is not an integer or a bit string, such as `ote w.3` with `w` a real | 1 line |
  | A write of an element of a tag that is not an array | 1 line |
  | A write of a member, or of a bit of a member, of a tag or an element that is not an instance, such as `move 5 c.pv` with `c` an int | 1 line |
  | A `cal` that copies a value into a `var_input` of another kind | 1 line |
  | A `mod` whose destination is a real | 1 line |
  | A literal where an instruction writes, such as `ote 1` | 1 line |
  | An entry of the rungs that is not a rung | 1 line |

  The function does not compare the ranges of 2 integer or bit-string types. So it accepts
  an `int_to_dint` whose destination was made an `sint`. It also accepts an instruction that
  writes a tag that the program does not declare.

  ## Order and cost

  The lines of a routine about its `units`, `reals`, `arrays` and `retained` come first,
  then those about its rungs. The routine of the program comes first, then that of each
  body, by the name of the block.

  The function walks the rungs of the program 1 time, and of each body 1 time. It walks
  a body from the table of block types. It also walks a body that a tag holds as its type,
  which only a program built by hand has.
  """
  def edited_by_hand(%__MODULE__{name: name, blocks: blocks} = program)
      when (is_map(blocks) and not is_struct(blocks)) or blocks == nil do
    {lines, _seen} =
      routine(program, {name, nil}, {[], MapSet.new()}, held_in(table(program.blocks)))

    Enum.reverse(lines)
  end

  # The review after Milestone 6 (b6-configuration-11): a program whose table of block
  # types is no map is one line, where its walk raised Protocol.UndefinedError; since
  # decision 616 (RV-33) a struct there is none, a `Date` among them, which the walk took
  # for a map and raised Protocol.UndefinedError on, Elixir's message, 100 KB with a long
  # year.
  def edited_by_hand(%__MODULE__{name: name, blocks: blocks}),
    do: [
      "#{owner({name, nil})} block types are no map of the types it holds by name, got: " <>
        "#{Logex.Lexer.inspected(blocks)}: #{named(name)} was edited by hand after it compiled"
    ]

  # Decision 616 (RV-33): a routine whose tag table is a struct, a `Date` or a `Time`, is
  # one line, where the walk took it for a map of tags and raised
  # Protocol.UndefinedError.
  defp routine(%__MODULE__{tags: tags}, {program, _block} = where, {lines, seen}, _table)
       when is_struct(tags),
       do:
         {[
            "#{owner(where)} tags are no map of its tags by name, got: " <>
              "#{Logex.Lexer.inspected(tags)}: #{named(program)} was edited by hand after it compiled"
            | lines
          ], seen}

  # Decision 630 (RV-34), at every check of decision 616 (instance/1 and instance/2,
  # Logex.Configuration.check/1 and new!/1, Logex.Runtime.start/1 and both edits): a
  # routine whose table holds a tag that is no %Logex.Tag{}, a `Date` as `total`'s, is a
  # line a tag, by name, and its walk goes no further, where the walk took the value for a
  # tag and raised FunctionClauseError out of `tag_destination/2`. A held body's table is
  # checked so too, where a scan of its `cal` raised.
  defp routine(%__MODULE__{rungs: rungs, tags: tags} = routine, where, acc, table)
       when is_list(rungs) and is_map(tags),
       do: tagged(settled_in(tags, table), routine, where, acc, table)

  # RV-33's review (F1): a body whose tags are no map, `:x` or a list, or whose rungs are
  # no list, is one line, where it was taken as a routine of nothing and its `cal` raised
  # at a scan; a program's own are refused before the walk (`instance/1`'s shape check,
  # `Logex.Configuration.check/1`'s).
  defp routine(%__MODULE__{tags: tags}, {program, _block} = where, {lines, seen}, _table)
       when not is_map(tags),
       do:
         {[
            "#{owner(where)} tags are no map of its tags by name, got: " <>
              "#{Logex.Lexer.inspected(tags)}: #{named(program)} was edited by hand after it compiled"
            | lines
          ], seen}

  defp routine(%__MODULE__{rungs: rungs}, {program, _block} = where, {lines, seen}, _table)
       when not is_list(rungs),
       do:
         {[
            "#{owner(where)} rungs are no list of its rungs, got: " <>
              "#{Logex.Lexer.inspected(rungs)}: #{named(program)} was edited by hand after it compiled"
            | lines
          ], seen}

  defp tagged({units, reals, arrays, retained, []}, routine, where, acc, table),
    do: walked(routine, {units, reals, arrays, retained}, where, acc, table)

  defp tagged({_units, _reals, _arrays, _retained, refused}, _routine, where, acc, _table) do
    {program, _block} = where
    {lines, seen} = acc
    edited = ": #{named(program)} was edited by hand after it compiled"

    keys =
      for {:unnamed, name} <- Enum.sort(refused),
          do: "#{owner(where)} tag key #{Logex.Lexer.inspected(name)} is no name" <> edited

    values =
      for {:untagged, name, value} <- Enum.sort(refused) do
        "#{owner(where)} tag #{Logex.Lexer.quoted_text(name)} is no %Logex.Tag{}, got: " <>
          "#{Logex.Lexer.inspected(value)}" <> edited
      end

    {Enum.reverse(keys ++ values, lines), seen}
  end

  defp walked(
         %__MODULE__{
           rungs: rungs,
           tags: tags,
           blocks: blocks,
           units: units,
           reals: reals,
           arrays: arrays,
           retained: retained
         },
         wanted,
         where,
         {lines, seen},
         table
       ) do
    {program, _block} = where
    # The tags settled once for all three (M5-11's review), and nothing compared where a
    # routine holds none and gives none, the common case.
    {wanted_units, wanted_reals, wanted_arrays, wanted_retained} = wanted
    lines = Enum.reverse(unit_lines(units, {tags, wanted_units}, where), lines)
    lines = Enum.reverse(real_lines(reals, {tags, wanted_reals}, where), lines)
    lines = Enum.reverse(array_lines(arrays, {tags, wanted_arrays}, where), lines)
    lines = Enum.reverse(retained_lines(retained, wanted_retained, where), lines)
    {types, _quiet} = table
    {lines, called} = rungs(rungs, {tags, where, types}, {lines, []})
    acc = Enum.reduce(Enum.reverse(called), {lines, seen}, &once(&1, {program, table}, &2))
    held_bodies(blocks, {program, table}, acc)
  end

  # Only a program's own table is walked: a held body's table is the program's (decision
  # 53), so a body names no table of its own to walk. Since M6-1 a body's instances are read
  # inside that table, `table`, for its `retained`.
  defp held_bodies(%{} = blocks, at, acc),
    do: Enum.reduce(Enum.sort(blocks), acc, fn {_name, type}, acc -> once(type, at, acc) end)

  defp held_bodies(_no_table, _at, acc), do: acc

  # RV-33's review (F1): a body whose own table of block types is a struct, a `Date`, or
  # no map, `:x`, and a block type whose members are no list of members, are a line each,
  # where the walk merged the table and raised Protocol.UndefinedError, 100 KB with a long
  # year, or BadMapError, and the instance's start raised on the members.
  defp once(%Logex.FbType{name: name, members: members}, {program, _table}, {lines, seen})
       when not is_list(members),
       do: {[members_line(name, members, program) | lines], seen}

  defp once(
         %Logex.FbType{name: name, body: %__MODULE__{blocks: blocks}},
         {program, _table},
         {lines, seen}
       )
       when blocks != nil and (is_struct(blocks) or not is_map(blocks)),
       do:
         {[
            "#{owner({program, name})} block types are no map of the types it holds by " <>
              "name, got: #{Logex.Lexer.inspected(blocks)}: #{named(program)} was edited by " <>
              "hand after it compiled"
            | lines
          ], seen}

  defp once(%Logex.FbType{members: members, body: %__MODULE__{}} = type, at, acc),
    do: held(Enum.all?(members, &is_struct(&1, Logex.FbType.Member)), type, at, acc)

  defp once(_no_body, _at, acc), do: acc

  defp held(true, %Logex.FbType{name: name, body: body}, {program, table}, {lines, seen} = acc),
    do:
      unseen(
        MapSet.member?(seen, body),
        body,
        {program, name},
        acc,
        {{lines, MapSet.put(seen, body)}, merged(table, body.blocks)}
      )

  defp held(false, %Logex.FbType{name: name, members: members}, {program, _table}, {lines, seen}),
    do: {[members_line(name, members, program) | lines], seen}

  defp members_line(name, members, program),
    do:
      "#{Logex.Lexer.quoted_text(name)}'s members are no list of its members, got: " <>
        "#{Logex.Lexer.inspected(members)}: #{named(program)} was edited by hand after it compiled"

  # A body's own table, where it has one, read with the one it is held in; the quiet names
  # made again only then (M6-2's review), so a check of held bodies makes them once.
  defp merged(at, nil), do: at
  defp merged(at, blocks) when map_size(blocks) == 0, do: at
  defp merged({table, _quiet}, blocks), do: held_in(Map.merge(table, blocks))

  defp unseen(true, _body, _where, acc, _put), do: acc

  defp unseen(false, body, where, _acc, {put, table}),
    do: routine(%{body | blocks: nil}, where, put, table)

  # The walk itself, a clause an element, with no closure: a few reductions an
  # instruction, paid once a program since decision 190, where it is first handed in.
  defp rungs([{:rung, elements} | rest], at, lines) when is_list(elements),
    do: rungs(rest, at, elements(elements, at, lines))

  # RV-33's review (F1): an entry of the rungs that is no rung, `10` or `{:rung, :y}`, is a
  # line, where the check passed over it and a scan, or a configuration's walk of the
  # writes, raised FunctionClauseError.
  defp rungs([not_a_rung | rest], {_tags, {program, _block} = where, _} = at, {lines, called}),
    do:
      rungs(
        rest,
        at,
        {[
           "#{owner(where)} rungs hold #{Logex.Lexer.inspected(not_a_rung)}, which is no " <>
             "rung: #{named(program)} was edited by hand after it compiled"
           | lines
         ], called}
      )

  defp rungs(_end, _at, lines), do: lines

  defp elements([{:branches, legs} | rest], at, lines),
    do: elements(rest, at, legs(legs, at, lines))

  defp elements([{_, _, [_ | _]} = instruction | rest], at, lines),
    do: elements(rest, at, stepped(instruction, at, lines))

  defp elements([_other | rest], at, lines), do: elements(rest, at, lines)
  defp elements(_end, _at, lines), do: lines

  # No compile gives a literal where an instruction writes, and a scan of `ote 1` raised
  # Erlang's error: told where nothing else told the instruction. Its slots are looked up
  # only where an operand is a literal.
  defp stepped({_, _, operands} = instruction, at, {lines, _called} = acc),
    do:
      unwritable(
        literal?(operands),
        crossed(instruction, at, judged(instruction, at, acc)),
        lines,
        instruction,
        at
      )

  defp literal?([operand | _]) when is_literal(operand), do: true
  defp literal?([_ | operands]), do: literal?(operands)
  defp literal?(_end), do: false

  defp unwritable(true, {lines, called}, lines, {_, _, operands} = instruction, at),
    do:
      {literal_written(
         written_to(slots(instruction, at), operands),
         instruction,
         at,
         lines
       ), called}

  defp unwritable(_literal, acc, _before, _instruction, _at), do: acc

  # An instruction's slots; a `cal`'s are its block's, found as ports/5 finds it.
  defp slots({:cal, _, [instance | _]}, {tags, _, types}),
    do: formals(block_of(instance, tags, types))

  defp slots(instruction, {tags, _, _}), do: Logex.Compiler.signature(instruction, tags)

  defp formals(%Logex.FbType{body: %__MODULE__{}} = type),
    do: for({slot, _formal} <- Logex.FbType.signature(type), do: slot)

  defp formals(_no_block), do: []

  defp written_to([{:write, _} | _], [operand | _]) when is_literal(operand), do: operand
  defp written_to([_ | slots], [_ | operands]), do: written_to(slots, operands)
  defp written_to(_slots, _operands), do: nil

  defp literal_written(nil, _instruction, _at, lines), do: lines

  defp literal_written(literal, {symbol, line, _}, {_, {program, _block} = where, _}, lines),
    do: [
      "#{located(where)}#{quoted(symbol)} on line #{Logex.Lexer.inspected(line)}" <>
        "#{within(where)} writes into #{Logex.Parser.spelling(literal)}, which is no tag: " <>
        "#{named(program)} was edited by hand after it compiled"
      | lines
    ]

  defp judged({symbol, line, operands}, {tags, where, _types}, {lines, called})
       when symbol in @computing,
       do:
         {computes(
            destination(List.last(operands), tags, :arithmetic),
            symbol,
            line,
            operands,
            where,
            lines
          ), called}

  defp judged({symbol, line, operands}, {tags, where, _types}, {lines, called})
       when symbol in @bitwise,
       do:
         {computes(
            destination(List.last(operands), tags, :bitwise),
            symbol,
            line,
            operands,
            where,
            lines
          ), called}

  defp judged({symbol, line, operands}, {tags, where, _types}, {lines, called})
       when symbol in @rooting,
       do:
         {computes(
            destination(List.last(operands), tags, :real),
            symbol,
            line,
            operands,
            where,
            lines
          ), called}

  # A `cal` runs the body of the type its instance's tag holds: one named in the program's
  # table is walked with the table, and one a tag holds as itself, which only a program
  # built by hand gives, is walked where a `cal` runs it.
  defp judged({:cal, _, [{:name, _, instance} | _]}, {tags, _where, _types}, acc),
    do: called(Map.get(tags, instance), acc)

  # M5-14: an element of an array of instances, of its array's elements' type.
  defp judged({:cal, _, [{:element, _, array, _, _} | _]}, {tags, _where, _types}, acc),
    do: called(of_elements(Map.get(tags, array)), acc)

  defp judged(_other, _at, acc), do: acc

  # A value goes only where its kind is, which the compiler holds every write to. A real
  # goes only into a real: a scan of a program edited by hand that writes one elsewhere
  # computes a float in an integer, or holds one there, and raised Erlang's error. So each
  # instruction that writes a real, one that reads a real among them, is held to a real
  # destination, `mod`, which computes in integers alone, to an integer one, and a `cal` to
  # its block's formals. An integer, a bit string or a bool goes into no real, but where a
  # `move` or a `cal` makes it one, an integer or a bit string into no bool, and none of
  # them into a whole instance or array, nor either of those into a value's place: a scan
  # held it there, and the next refused the state as outside its type.
  defp crossed({:move, line, [source, destination]}, at, acc),
    do: moved(held(source, at), source, {:move, line}, destination, at, acc)

  defp crossed({:mod, line, [_, _, destination] = operands}, {tags, where, _} = at, acc),
    do: remainder(destination(destination, tags, :arithmetic), line, operands, where, at, acc)

  defp crossed({symbol, line, [_ | _] = operands}, {tags, _, _} = at, acc)
       when symbol in @computing,
       do:
         arithmetic_reals(symbol, line, operands, destination(List.last(operands), tags), at, acc)

  defp crossed({symbol, line, [_, destination]}, at, acc) when symbol in @to_reals,
    do: into_real(true, symbol, line, destination, at, acc)

  defp crossed({symbol, line, [_, destination]}, at, acc) when is_map_key(@to_whole, symbol),
    do: into(:maps.get(symbol, @to_whole), {symbol, line}, destination, at, acc)

  defp crossed({symbol, line, [written]}, at, acc) when symbol in @coils,
    do: into(:bool, {symbol, line}, written, at, acc)

  defp crossed({symbol, line, [storage, pulse]}, at, acc) when symbol in @coils,
    do: into(:bool, {symbol, line}, pulse, at, into(:bool, {symbol, line}, storage, at, acc))

  # A bitwise instruction computes in its destination's type, which judged/3 holds, so that
  # a bit is all it can write into a value of another kind.
  defp crossed({symbol, line, [_ | _] = operands}, at, acc) when symbol in @bitwise,
    do: into_bit(List.last(operands), {symbol, line}, at, acc)

  defp crossed({:cal, line, [instance | operands]}, {tags, _, types} = at, acc),
    do: ports(block_of(instance, tags, types), line, operands, at, acc)

  defp crossed(_other, _at, acc), do: acc

  defp into_bit({:bit, _, _, _, _, _} = bit, op, at, acc), do: into(:bool, op, bit, at, acc)
  defp into_bit({:bit_at, _, _, _, _, _} = bit, op, at, acc), do: into(:bool, op, bit, at, acc)
  defp into_bit(_no_bit, _op, _at, acc), do: acc

  # A `move`, and a `cal`'s copy out, by the kind of value it takes.
  defp moved(:real, _source, {symbol, line}, destination, at, acc),
    do: into_real(true, symbol, line, destination, at, acc)

  defp moved({:many, type}, source, op, _destination, at, acc),
    do: told(op, "copies #{shown(source)}, #{a(type)}, which is no elementary type", at, acc)

  defp moved(kind, _source, op, destination, at, acc),
    do: into(made_real(destination, kind), op, destination, at, acc)

  # A `move` and a `cal` write the nearest value of a real into a tag or an element that is
  # one (`reals`); no other instruction does, nor do they into a member.
  defp made_real({:name, _, _}, kind), do: {:or_real, kind}
  defp made_real({:element, _, _, _, _}, kind), do: {:or_real, kind}
  defp made_real({:element_at, _, _, _, _, _}, kind), do: {:or_real, kind}
  defp made_real(_member_or_bit, kind), do: kind

  # A value of `kind`, never a real, into a destination, told where it is of another. One
  # the routine does not declare is not told: a scan holds the value there, of no type.
  defp into(kind, op, destination, at, acc),
    do: misfit(misfit_of(kind, placed(destination, at)), {kind, destination}, op, at, acc)

  defp misfit(nil, _written, _op, _at, acc), do: acc

  defp misfit(what, {kind, destination}, op, {_, where, _} = at, acc),
    do: told(op, "writes #{a_kind(kind)} into #{written(destination, what, where)}", at, acc)

  defp misfit_of(_kind, nil), do: nil
  defp misfit_of(_kind, {:bit_of, _type} = what), do: what
  defp misfit_of(_kind, {:not_an_array, _type} = what), do: what
  defp misfit_of(_kind, {:no_members, _type} = what), do: what
  defp misfit_of({:or_real, _kind}, type) when type in @reals, do: nil
  defp misfit_of({:or_real, kind}, type), do: misfit_of(kind, type)
  defp misfit_of(_kind, type) when type in @whole, do: nil
  defp misfit_of(:bool, :bool), do: nil
  defp misfit_of(:bool, type), do: {:bits, type}
  defp misfit_of(_number, type), do: {:number, type}

  defp a_kind({:or_real, kind}), do: a_kind(kind)
  defp a_kind(:bool), do: "a bool"
  defp a_kind(:integer), do: "an integer"
  defp a_kind(:bit_string), do: "a bit string"

  defp told({symbol, line}, problem, {_, {program, _block} = where, _}, {lines, called}),
    do:
      {[
         "#{located(where)}#{quoted(symbol)} on line #{Logex.Lexer.inspected(line)}" <>
           "#{within(where)} #{problem}: #{named(program)} was edited by hand after it compiled"
         | lines
       ], called}

  # A `mod` that computes in a real is told it is no integer's; any other is held as the
  # arithmetic is.
  defp remainder({:ok, type}, line, operands, where, _at, {lines, called}) when type in @reals,
    do: {computes({:error, {:type, type}}, :mod, line, operands, where, lines), called}

  defp remainder(found, line, operands, _where, at, acc),
    do: arithmetic_reals(:mod, line, operands, found, at, acc)

  # An arithmetic instruction into an integer that reads a real; a destination of no
  # number is told by judged/3.
  defp arithmetic_reals(symbol, line, operands, {:ok, type}, at, acc) when type in @integers do
    {sources, [destination]} = Enum.split(operands, -1)
    into_real(Enum.any?(sources, &(held(&1, at) == :real)), symbol, line, destination, at, acc)
  end

  defp arithmetic_reals(_symbol, _line, _operands, _found, _at, acc), do: acc

  defp into_real(false, _symbol, _line, _destination, _at, acc), do: acc

  defp into_real(true, symbol, line, destination, {tags, where, _types}, {lines, called}),
    do:
      {written_real(
         destination(destination, tags, :real),
         symbol,
         line,
         destination,
         where,
         lines
       ), called}

  defp written_real({:ok, _real}, _symbol, _line, _destination, _where, lines), do: lines

  defp written_real({:error, what}, symbol, line, destination, {program, _block} = where, lines),
    do: [
      "#{located(where)}#{quoted(symbol)} on line #{Logex.Lexer.inspected(line)}#{within(where)} writes a real into " <>
        "#{written(destination, what, where)}: #{named(program)} was edited by hand after it compiled"
      | lines
    ]

  # A `cal`'s operands against its block's formals: a var_input takes a real only where it
  # is one, and a real var_output is copied only into one.
  defp ports(%Logex.FbType{members: members} = type, line, operands, at, acc)
       when is_list(members),
       do:
         Enum.reduce(
           ported(Enum.all?(members, &is_struct(&1, Logex.FbType.Member)), type, operands),
           acc,
           &port(&1, {type, line}, at, &2)
         )

  defp ports(_no_block, _line, _operands, _at, acc), do: acc

  defp ported(true, type, operands),
    do: Enum.zip(tl(Logex.FbType.signature(type)), operands)

  defp ported(false, _type, _operands), do: []

  defp port({{{:write, from}, formal}, destination}, {_type, line}, at, acc),
    do: moved(kind_of(from), {:name, line, formal.name}, {:cal, line}, destination, at, acc)

  defp port({{{:value, to}, formal}, source}, cal, at, acc),
    do: into_port(held(source, at), to, {source, formal}, cal, at, acc)

  # A var_input that is a real takes the nearest value of any number (`as_real/2` of the
  # runtime), and one of another kind what a destination of its type would.
  defp into_port({:many, type}, _to, {source, _formal}, {_type, line}, at, acc),
    do:
      told(
        {:cal, line},
        "copies #{shown(source)}, #{a(type)}, which is no elementary type",
        at,
        acc
      )

  defp into_port(_number, to, _port, _cal, _at, acc) when to in @reals, do: acc

  defp into_port(:real, to, {_source, formal}, cal, at, acc),
    do: ill_ported("a real", formal, {:real, to}, cal, at, acc)

  defp into_port(kind, to, {_source, formal}, cal, at, acc),
    do: ill_ported(a_kind(kind), formal, misfit_of(kind, to), cal, at, acc)

  defp ill_ported(_value, _formal, nil, _cal, _at, acc), do: acc

  defp ill_ported(value, formal, what, {type, line}, {_, where, _} = at, acc),
    do:
      told(
        {:cal, line},
        "copies #{value} into #{quoted(type.name)}'s var_input " <>
          written({:name, line, formal.name}, what, where),
        at,
        acc
      )

  # The user block an instance operand names, its own type or one of the table's.
  defp block_of({:name, _, name}, tags, types), do: block_in(Map.get(tags, name), types)

  defp block_of({:element, _, array, _, _}, tags, types),
    do: block_in(of_elements(Map.get(tags, array)), types)

  # Read alone: a `cal` runs no element a tag subscripts.
  defp block_of({:element_at, _, array, _, _, _}, tags, types),
    do: block_in(of_elements(Map.get(tags, array)), types)

  defp block_of(_other, _tags, _types), do: nil

  defp block_in(%Logex.Tag{type: {:block, name}}, %{} = types), do: Map.get(types, name)
  defp block_in(%Logex.Tag{type: %Logex.FbType{} = type}, _types), do: type
  defp block_in(_no_block, _types), do: nil

  # The kind of value an operand a slot reads holds: a literal's own, or that of the type
  # of a tag, an element, a bit or a member. 0 and 1 are a bool's values and any number's,
  # and what the routine does not declare reads as 0. A whole instance or array is
  # none, `{:many, type}`.
  defp held({:real_lit, _, _}, _at), do: :real
  defp held({:real_lit, _, _, _}, _at), do: :real
  defp held({:int_lit, _, value}, _at), do: whole_kind(value)
  defp held({:int_lit, _, value, _}, _at), do: whole_kind(value)
  defp held(operand, at), do: kind_of(type_of(operand, at))

  defp whole_kind(value) when value in [0, 1], do: :bool
  defp whole_kind(_value), do: :integer

  defp kind_of(nil), do: :bool
  defp kind_of({:not_an_array, _type}), do: :bool
  defp kind_of({:no_members, _type}), do: :bool
  defp kind_of(:bool), do: :bool
  defp kind_of(type) when type in @integers, do: :integer
  defp kind_of(type) when type in @bit_strings, do: :bit_string
  defp kind_of(type) when type in @reals, do: :real
  defp kind_of(type), do: {:many, type}

  # The type a destination holds its value in: a bit's is a bool where the value that
  # holds it has bits, and `{:bit_of, type}` where it has none.
  defp placed({:bit, _, holder, _, _, _}, at), do: bit_in(type_of(holding(holder), at))
  defp placed({:bit_at, _, holder, _, _, _}, at), do: bit_in(type_of(holding(holder), at))
  defp placed(destination, at), do: type_of(destination, at)

  defp holding(path) when is_list(path), do: {:member, nil, path}
  defp holding(operand), do: operand

  defp bit_in(type) when type == nil or type in @whole, do: :bool
  defp bit_in({:not_an_array, _type} = what), do: what
  defp bit_in({:no_members, _type} = what), do: what
  defp bit_in(type), do: {:bit_of, type}

  # An operand's type, `nil` where nothing declares it, a user block's as its table names
  # it, `{:not_an_array, type}` for an element of a tag that is none, or `{:no_members,
  # type}` for a member of a value or of a whole array.
  defp type_of({:name, _, name}, {tags, _, _}), do: tag_type(Map.get(tags, name))

  defp type_of({:element, _, array, _, _}, {tags, _, _}), do: element_type(Map.get(tags, array))

  defp type_of({:element_at, _, array, _, _, _}, {tags, _, _}),
    do: element_type(Map.get(tags, array))

  defp type_of({:bit, _, _, _, _, _}, _at), do: :bool
  defp type_of({:bit_at, _, _, _, _, _}, _at), do: :bool

  defp type_of({:member, _, [instance | path]}, {tags, _, types}),
    do: member_type(tag_type(Map.get(tags, instance)), path, types)

  defp type_of({:member, _, element, path}, {_, _, types} = at),
    do: member_type(type_of(element, at), path, types)

  defp type_of(_no_tag, _at), do: nil

  defp tag_type(%Logex.Tag{type: type}), do: type
  defp tag_type(_no_tag), do: nil

  defp element_type(%Logex.Tag{type: {:array, type, _dims}}), do: type
  defp element_type(%Logex.Tag{type: type}), do: {:not_an_array, type}
  defp element_type(_no_tag), do: nil

  defp member_type(type, [], _types), do: type

  defp member_type({:block, name}, path, %{} = types) when is_map_key(types, name),
    do: member_type(:maps.get(name, types), path, types)

  defp member_type(%Logex.FbType{members: members}, [member | path], types)
       when is_list(members),
       do: member_type(typed_member(members, member), path, types)

  defp member_type({:not_an_array, _type} = what, _path, _types), do: what

  defp member_type(type, _path, _types) when is_elementary(type) or is_array(type),
    do: {:no_members, type}

  defp member_type(_no_instance, _path, _types), do: nil

  defp typed_member(members, name),
    do:
      Enum.find_value(
        members,
        &(is_struct(&1, Logex.FbType.Member) and &1.name == name and &1.type)
      )

  defp legs([leg | rest], at, lines), do: legs(rest, at, elements(leg, at, lines))
  defp legs(_end, _at, lines), do: lines

  defp called(%Logex.Tag{type: %Logex.FbType{body: %__MODULE__{}} = type}, {lines, called}),
    do: {lines, [type | called]}

  defp called(_named_or_none, acc), do: acc

  defp of_elements(%Logex.Tag{type: {:array, type, _dims}} = tag), do: %{tag | type: type}
  defp of_elements(_no_array), do: nil

  defp computes({:ok, _type}, _symbol, _line, _operands, _where, lines), do: lines

  defp computes({:error, what}, symbol, line, operands, {program, _block} = where, lines),
    do: [
      "#{located(where)}#{quoted(symbol)} on line #{Logex.Lexer.inspected(line)}#{within(where)} computes in the type of " <>
        "#{written(List.last(operands), what, where)}: #{named(program)} was edited by " <>
        "hand after it compiled"
      | lines
    ]

  # Decision 197: a routine's units against the ones its tags give, by name in order.
  defp unit_lines(nil, {_tags, nil}, _where), do: []

  defp unit_lines(units, {tags, wanted}, where)
       when (is_map(units) and not is_struct(units)) or units == nil do
    given = table(units)
    wanted = table(wanted)

    for name <- Enum.sort(Enum.uniq(Map.keys(wanted) ++ Map.keys(given))),
        Map.fetch(given, name) != Map.fetch(wanted, name),
        do:
          "#{owner(where)} units give #{shown_name(name)} #{unit_given(Map.fetch(given, name))}, " <>
            "where #{unit_wanted(Map.fetch(tags, name), where)}: " <>
            "#{named(elem(where, 0))} was edited by hand after it compiled"
  end

  defp unit_lines(units, _tags, where),
    do: [
      "#{owner(where)} units are neither nil nor a map of timer names to units, got: #{Logex.Lexer.inspected(units)}: " <>
        "#{named(elem(where, 0))} was edited by hand after it compiled"
    ]

  # M6-1: a routine's retained paths against the ones its tags give, each that differs a
  # line, in order, as its units.
  defp retained_lines(nil, nil, _where), do: []

  defp retained_lines(retained, wanted, where)
       when (is_list(retained) and length(retained) >= 0) or retained == nil do
    given = MapSet.new(retained || [])
    wanted = MapSet.new(wanted || [])

    for path <- Enum.sort(MapSet.to_list(MapSet.union(given, wanted))),
        MapSet.member?(given, path) != MapSet.member?(wanted, path),
        do:
          "#{owner(where)} retained paths #{retained_given(MapSet.member?(given, path))} " <>
            "#{Logex.Lexer.quoted_text(path)}, where its tags " <>
            "#{retained_given(MapSet.member?(wanted, path))} it: " <>
            "#{named(elem(where, 0))} was edited by hand after it compiled"
  end

  defp retained_lines(retained, _wanted, where),
    do: [
      "#{owner(where)} retained paths are neither nil nor a list of paths, got: " <>
        "#{Logex.Lexer.inspected(retained)}: #{named(elem(where, 0))} was edited by hand after it compiled"
    ]

  defp retained_given(true), do: "hold"
  defp retained_given(false), do: "do not hold"

  # M5-10: a routine's reals against the ones its tags give, by name in order, as its units.
  defp real_lines(nil, {_tags, nil}, _where), do: []

  defp real_lines(reals, {tags, wanted}, where)
       when (is_map(reals) and not is_struct(reals)) or reals == nil do
    given = table(reals)
    wanted = table(wanted)

    for name <- Enum.sort(Enum.uniq(Map.keys(wanted) ++ Map.keys(given))),
        Map.fetch(given, name) != Map.fetch(wanted, name),
        do:
          "#{owner(where)} reals give #{shown_name(name)} #{real_given(Map.fetch(given, name))}, " <>
            "where #{real_wanted(Map.fetch(tags, name), where)}: " <>
            "#{named(elem(where, 0))} was edited by hand after it compiled"
  end

  defp real_lines(reals, _tags, where),
    do: [
      "#{owner(where)} reals are neither nil nor a map of tag names to real types, got: " <>
        "#{Logex.Lexer.inspected(reals)}: #{named(elem(where, 0))} was edited by hand after it compiled"
    ]

  # M5-11: a routine's arrays against the ones its tags give, by name in order, as its reals.
  defp array_lines(nil, {_tags, nil}, _where), do: []

  defp array_lines(arrays, {tags, wanted}, where)
       when (is_map(arrays) and not is_struct(arrays)) or arrays == nil do
    given = table(arrays)
    wanted = table(wanted)

    for name <- Enum.sort(Enum.uniq(Map.keys(wanted) ++ Map.keys(given))),
        Map.fetch(given, name) != Map.fetch(wanted, name),
        do:
          "#{owner(where)} arrays give #{shown_name(name)} #{array_given(Map.fetch(given, name))}, " <>
            "where #{real_wanted(Map.fetch(tags, name), where)}: " <>
            "#{named(elem(where, 0))} was edited by hand after it compiled"
  end

  defp array_lines(arrays, _tags, where),
    do: [
      "#{owner(where)} arrays are neither nil nor a map of tag names to array types, got: " <>
        "#{Logex.Lexer.inspected(arrays)}: #{named(elem(where, 0))} was edited by hand after it compiled"
    ]

  defp array_given(:error), do: "no array type"

  defp array_given({:ok, {:array, type, [_ | _]} = array}) when is_elementary(type),
    do: shown_array(Enum.all?(elem(array, 2), &(is_integer(&1) and &1 > 0)), array)

  defp array_given({:ok, type}),
    do: "the type #{Logex.Lexer.inspected(type, charlists: :as_lists)}"

  defp shown_array(true, array), do: a(array)

  defp shown_array(false, array),
    do: "the type #{Logex.Lexer.inspected(array, charlists: :as_lists)}"

  defp real_given(:error), do: "no real type"
  defp real_given({:ok, type}), do: "the type #{Logex.Lexer.inspected(type)}"

  defp real_wanted({:ok, %Logex.Tag{type: type}}, _where), do: "it is #{a(type)}"
  defp real_wanted(_undeclared, where), do: "#{declarer(where)} declares no such tag"

  # No units, nil, are an empty table: a routine of plain timers.
  defp table(nil), do: %{}
  defp table(units), do: units

  defp owner({nil, nil}), do: "an unnamed program's"
  defp owner({program, nil}), do: "#{Logex.Lexer.quoted_text(program)}'s"
  defp owner({_program, block}), do: "#{Logex.Lexer.quoted_text(block)}'s body's"

  defp shown_name(name), do: Logex.Lexer.quoted_text(name)

  defp unit_given(:error), do: "no unit"
  defp unit_given({:ok, per_ms}), do: "#{Logex.Lexer.inspected(per_ms)} a millisecond"

  # M5-14: an array of timers times in its elements' unit, each element its own timer.
  defp unit_wanted({:ok, %Logex.Tag{type: {:array, %Logex.FbType{} = type, _} = array}}, _where),
    do: "each element of " <> of_unit(per_ms_of(Logex.FbType.rules(type)), array)

  defp unit_wanted({:ok, %Logex.Tag{type: type}}, _where),
    do: of_unit(per_ms_of(Logex.FbType.rules(type)), type)

  defp unit_wanted(_undeclared, where), do: "#{declarer(where)} declares no such tag"

  defp per_ms_of(%{per_ms: per_ms}) when is_integer(per_ms), do: per_ms
  defp per_ms_of(_no_timer), do: nil

  defp of_unit(nil, type), do: "#{a(type)} keeps no time"

  defp of_unit(1, type),
    do: "#{a(type)} adds 1 to its `acc` each millisecond, which takes no unit"

  defp of_unit(per_ms, type), do: "#{a(type)} adds #{per_ms} to its `acc` each millisecond"

  defp located({nil, nil}), do: "an unnamed program's "
  defp located({program, nil}), do: "#{Logex.Lexer.quoted_text(program)}'s "
  defp located({_program, _block}), do: ""

  defp within({_program, nil}), do: ""
  defp within({_program, block}), do: " of #{Logex.Lexer.quoted_text(block)}'s body"

  defp named(nil), do: "the program"
  defp named(program), do: Logex.Lexer.quoted_text(program)

  defp written(destination, :undeclared, where),
    do: "#{shown(destination)}, which #{declarer(where)} does not declare"

  defp written(destination, :no_tag, _where), do: "#{shown(destination)}, which is no tag"

  defp written(destination, {:type, type}, _where),
    do: "#{shown(destination)}, #{a(type)}, which is no integer type"

  defp written(destination, {:real, type}, _where),
    do: "#{shown(destination)}, #{a(type)}, which is no real type"

  defp written(destination, {:bits, type}, _where),
    do: "#{shown(destination)}, #{a(type)}, which is no bool, integer or bit-string type"

  defp written(destination, {:number, type}, _where),
    do: "#{shown(destination)}, #{a(type)}, which is no integer or bit-string type"

  defp written(destination, {:bit_of, type}, _where),
    do: "#{shown(destination)}, a bit of #{a(type)}, which is no integer or bit-string type"

  defp written(destination, {:no_members, type}, _where),
    do: "#{shown(destination)}, #{part(destination)} of #{a(type)}, which has no members"

  defp written(destination, {:not_an_array, type}, _where),
    do: "#{shown(destination)}, whose array is #{a(type)}, no array"

  defp written(destination, {:no_instance, instance}, where),
    do: "#{shown(destination)}, and #{declarer(where)} declares no #{quoted(instance)}"

  defp written(destination, {:instance, instance, type}, _where),
    do: "#{shown(destination)}, and #{quoted(instance)} is #{a(type)}, not a built-in's instance"

  defp written({:member, _, [_, member]} = destination, {:no_member, type}, _where),
    do: "#{shown(destination)}, and #{a(type)} has no #{quoted(member)}"

  # M5-14: a member of an element of an array of instances so.
  defp written({:member, _, _element, [member]} = destination, {:no_member, type}, _where),
    do: "#{shown(destination)}, and #{a(type)} has no #{quoted(member)}"

  defp part({:bit, _, _, _, _, _}), do: "a bit of a member"
  defp part({:bit_at, _, _, _, _, _}), do: "a bit of a member"
  defp part(_member), do: "a member"

  # Decision 190: what a scan of a program edited by hand after its check is told of a
  # destination it reaches, in the words above.
  @doc false
  def met(destination, what), do: written(destination, what, {nil, nil})

  defp declarer({program, nil}), do: named(program)
  defp declarer({_program, _block}), do: "the body"

  defp shown({:name, _, name}), do: Logex.Lexer.quoted_text(name)
  defp shown({:member, _, path}), do: "#{quoted(Enum.join(path, "."))}"

  defp shown({:member, _, element, members}),
    do: "#{quoted(Enum.join([elem(element, tuple_size(element) - 1) | members], "."))}"

  defp shown({:bit, _, _path, _n, _mask, name}), do: Logex.Lexer.quoted_text(name)
  defp shown({:bit_at, _, _path, _index, _width, name}), do: Logex.Lexer.quoted_text(name)
  defp shown({:element, _, _array, _index, name}), do: Logex.Lexer.quoted_text(name)
  defp shown({:element_at, _, _array, _index, _dims, name}), do: Logex.Lexer.quoted_text(name)
  defp shown(other), do: "#{quoted(Logex.Lexer.inspected(other))}"

  defp a(%Logex.FbType{} = type), do: Logex.Declarations.instance_of(type)

  defp a({:block, name}) when is_binary(name),
    do: "an instance of #{Logex.Lexer.quoted_text(name)}"

  defp a(type) when is_atom(type), do: Logex.Declarations.a_type(type)
  defp a(type) when is_array(type), do: Logex.Declarations.a_type(type)
  defp a(other), do: Logex.Lexer.inspected(other)
  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
