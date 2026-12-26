defmodule Logex.Walk do
  # Published text: decisions 48 (the writers of a global array), 96 (member writes), 107
  # (a rung a jump may skip), 155 (bits), 221 (a bit of an element) and 514 (the host
  # contract). Items: PLAN.md B5, M2-4 and M2-5, M5-11; docs/organisation.md §4.7, §4.10.
  @moduledoc """
  The walk of the IR of a program: what the rungs of a compiled program do, read from the
  rungs only.

  These are public functions and not a field of `%Logex.Program{}`, because a program built
  by hand can hold a wrong field.

  ## Who reads it

  | Caller | What it reads |
  |---|---|
  | `Logex.Compiler`, `Logex.Warnings` and `Logex.Edit` | Instructions, uses, writes and timers |
  | `Logex.Configuration.check/1` | What each program type writes through its `var_external` tags |

  Each instruction gets its slots from `Logex.Compiler.signature/2`.

  ## The functions

  | Function | Gives |
  |---|---|
  | `instructions/1` | Each instruction of the rungs of a routine, in rung order |
  | `uses/2` | Each tag operand, with what its slot does to it. `uses_of/2` gives those of 1 instruction |
  | `storage_bits/1` | The storage bit of each one-shot: `ons`, `osr` or `osf` |
  | `one_shots/0` | The instructions that keep a storage bit |
  | `one_shots/1` | The one-shots that a program runs, at any depth |
  | `writes/1` | The tags that a program writes, and where |
  | `member_writes/1` | The members of its instances that it writes, and where |
  | `bit_writes/1` | The bits of its tags that it writes, and where |
  | `element_writes/1` | The elements of its arrays that it writes, and where |
  | `presets/1` | The built-in instances that a program runs, and their presets |
  | `timers/1` | Those that are timers |
  | `counters/1` | Those that are counters |

  ## Elements

  An element of an array, such as `temps[3]`, is a use and a write of its array, `temps`.
  A bit is a use and a write of its word in the same way. Where a one-shot or a coil keeps
  an element, its name has the values of its subscripts, `temps[3]` (`bit_name/1`,
  `storage_bits/1`, `bit_writes/1`). So the warnings and an edit read an element as they
  read a bool or a bit.

  A bit of an element, `faults[2].3`, is a use and a write of its array also, and
  `bit_name/1` names it so. `element_writes/1` gives each element that a program writes,
  and a write of a bit of an element is among them.

  ## `cal`

  `writes/1`, `member_writes/1`, `bit_writes/1`, `element_writes/1`, `presets/1`,
  `timers/1`, `counters/1` and `one_shots/1` know `cal`:

  - A `cal` writes the instance that it runs, and each tag that the `var_output` of its
    block fills, as its slots say.
  - These functions go into each block that a `cal` runs, at any depth. They name what the
    body writes or runs by its path, `s1.t1`, as an access path does.
  - The body of each block type is read 1 time in a call, for every number of instances. So
    the cost of the walk is linear in the text of the program and in its instances.
  - A `cal` can name a thing that is not an instance of a user block in its table. It has
    no slots and reaches nothing, as it runs nothing (`Logex.Runtime`). Only a program
    built by hand can hold one.

  A rung that a jump can skip is walked as each other rung: its writes are writes.

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  alias Logex.{Compiler, FbType, Program, Tag}

  @one_shots [:ons, :osr, :osf]

  @doc """
  Returns each instruction of `rungs`, in order. In each rung the order is left to right.
  The legs of a group are in turn, where the group is, at each depth of nesting.

  The function collects the newest instruction first and reverses the list 1 time. So its
  cost is linear in the depth of nesting also.
  """
  def instructions(rungs) do
    rungs
    |> Enum.reduce([], fn {:rung, elements}, gathered -> gather(elements, gathered) end)
    |> Enum.reverse()
  end

  defp gather(elements, gathered), do: Enum.reduce(elements, gathered, &gathered/2)

  defp gathered({:branches, legs}, gathered), do: Enum.reduce(legs, gathered, &gather/2)
  defp gathered(instruction, gathered), do: [instruction | gathered]

  # Published text: M1-6 and M3-5.
  @doc """
  Returns each tag operand of each instruction of `rungs`, in order, as
  `{access, name, line, symbol}`:

  | Part | Value |
  |---|---|
  | `access` | The access of its slot: `:read`, `:write`, `:value` or `:instance` |
  | `name` | The tag that the operand names |
  | `line` | The line of the instruction |
  | `symbol` | The symbol of the instruction |

  A member is a use of its instance, `t1.dn` of `t1`, with the access of its slot. A
  literal is not a use. A label, as in `jmp done`, is not a use, because it names no tag.

  `tags` is the tag table of the routine that holds the rungs, with the type of each
  instance (`Logex.Program.typed_tags/1`). From it, the slots of a `cal` are those of its
  block.
  """
  def uses(rungs, tags), do: Enum.flat_map(instructions(rungs), &uses_of(&1, tags))

  @doc """
  Returns the uses of 1 instruction, as `uses/2` gives them, in the order of its operands.
  The first use of a one-shot is the write of its storage bit (`one_shots/0`).
  """
  def uses_of({symbol, line, operands} = instruction, tags),
    do: used(Compiler.signature(instruction, tags), operands, {line, symbol})

  # Each slot with its operand, in order, as far as both go. Since M5-9 a bit whose number
  # a tag holds is two uses, its word's with its slot's access and its number's tag read
  # (decision 160).
  defp used([{access, _type} | slots], [operand | operands], at),
    do: use(tag_of(operand), access, at, used(slots, operands, at))

  defp used(_slots, _operands, _at), do: []

  defp use(nil, _access, _at, uses), do: uses

  defp use({:numbered, word, index}, access, {line, symbol}, uses),
    do: [{access, word, line, symbol}, {:read, index, line, symbol} | uses]

  # M5-12 (decision 152): an element a tag subscripts is a use of its array with its slot's
  # access, and of each subscript's tag read, in its subscripts' order, and a bit of one
  # whose number a tag holds of that tag after them.
  defp use({:subscripted, word, reads}, access, {line, symbol}, uses),
    do:
      [{access, word, line, symbol} | for(read <- reads, do: {:read, read, line, symbol})] ++ uses

  defp use(name, access, {line, symbol}, uses), do: [{access, name, line, symbol} | uses]

  defp tag_of({:name, _, name}), do: name
  defp tag_of({:member, _, [instance | _]}), do: instance
  # M5-8: a bit is a use of its container, `status.3` of `status`, with its slot's access,
  # so a coil on a bit is a write of the word (decision 155).
  defp tag_of({:bit, _, [container | _], _n, _mask, _name}), do: container
  # Decision 221: a bit of an element is a use of the element's array, as the element is.
  defp tag_of({:bit, _, {:element, _, array, _, _}, _n, _mask, _name}), do: array

  defp tag_of({:bit_at, _, [container | _], {:name, _, index}, _width, _name}),
    do: {:numbered, container, index}

  defp tag_of({:bit_at, _, {:element, _, array, _, _}, {:name, _, index}, _width, _name}),
    do: {:numbered, array, index}

  defp tag_of({:bit_at, _, {:element_at, _, array, at, _, _}, {:name, _, index}, _width, _name}),
    do: {:subscripted, array, subscript_tags(at) ++ [index]}

  # M5-11 (decision 151): an element is a use of its array, `temps[3]` of `temps`, with its
  # slot's access, as a bit is of its word, so a write of an element is a write of its
  # array in `writes/1`; the element itself is named by `bit_name/1`, `temps[3]`, where a
  # one-shot or a coil keeps it, and in `bit_writes/1`.
  defp tag_of({:element, _, array, _index, _name}), do: array

  defp tag_of({:element_at, _, array, index, _dims, _name}),
    do: {:subscripted, array, subscript_tags(index)}

  defp tag_of({:bit, _, {:element_at, _, array, index, _, _}, _n, _mask, _name}),
    do: {:subscripted, array, subscript_tags(index)}

  # M5-14 (decision 154): a member of an element of an array of instances is a use of the
  # array, `lane_t[2].dn` of `lane_t`, with its slot's access, as an element is, and one a
  # tag subscripts of each subscript's tag read too; a bit of one is a use of its member's,
  # and of its number's tag where a tag holds it.
  defp tag_of({:member, _, {:element, _, array, _index, _name}, _members}), do: array

  defp tag_of({:member, _, {:element_at, _, array, index, _dims, _name}, _members}),
    do: {:subscripted, array, subscript_tags(index)}

  defp tag_of({:bit, _, {:member, _, _, _} = member, _n, _mask, _name}), do: tag_of(member)

  defp tag_of({:bit_at, _, {:member, _, _, _} = member, {:name, _, index}, _width, _name}),
    do: numbered_in(tag_of(member), index)

  defp tag_of({:int_lit, _, _}), do: nil
  defp tag_of({:int_lit, _, _, _spelling}), do: nil
  # M5-10: a real literal, plain or spelled, is no tag either.
  defp tag_of({:real_lit, _, _}), do: nil
  defp tag_of({:real_lit, _, _, _spelling}), do: nil
  # M3-5: a label is a name of the routine's own, never a tag (decision 105).
  defp tag_of({:label, _, _}), do: nil

  defp subscript_tags(index), do: for({:name, _, name} <- index, do: name)

  defp numbered_in({:subscripted, array, reads}, index),
    do: {:subscripted, array, reads ++ [index]}

  defp numbered_in(array, index), do: {:numbered, array, index}

  # Published text: M1-6 and M3-4; decisions 21 and 80.
  @doc """
  Returns the instructions that keep an edge in a storage bit: `ons`, `osr` and `osf`.

  A storage bit is a bool of the routine that holds the instruction, and each of these
  instructions names it as its first operand.

  | Instruction | What it is |
  |---|---|
  | `ons` | The one-shot on the rung condition |
  | `osr`, `osf` | The pulse coils. Their second operand is the pulse bit |

  The same rules apply to a storage bit of each of the 3:

  - A bit has 1 one-shot (`Logex.Compiler`).
  - Each other write of it is a warning (`Logex.Warnings`).
  - An online edit lists it by name (`Logex.Edit`).
  """
  def one_shots, do: @one_shots

  # Published text: decision 155.
  @doc """
  Returns the name of the bool that an operand names, as a storage bit, a pulse bit or the
  target of a coil.

  | Operand | Name |
  |---|---|
  | A tag | Its own, `edge` |
  | A bit | Its path, `status.3` or `t1.pre.3` |
  | An element with literal subscripts, or a bit of one | By the values of its subscripts, `temps[3]` or `faults[2].3` |
  | Each other operand | The operand itself, which is equal to no name |
  """
  def bit_name({:name, _, name}), do: name

  # Decision 221: a bit of an element by its element's name and its number, `faults[2].3`.
  def bit_name({:bit, _, {:element, _, _, _, _} = element, n, _mask, _name}),
    do: bit_name(element) <> "." <> Integer.to_string(n)

  # M5-12 (decision 154): a bit of an element a tag subscripts, `w[i].3`, names no one bit,
  # since the element moves as the tag does: it is itself, as the element `w[i]` is.
  def bit_name({:bit, _, {:element_at, _, _, _, _, _}, _n, _mask, _name} = bit), do: bit

  # RV-2 (H5's third root): a bit of a member of an element, `lc[1].pv.0`, by its
  # element's name, its member's path and its number, `lc[1].pv.0`, as a scalar
  # instance's member's bit is named, `c.pv.0`; one of an element a tag subscripts,
  # `lc[i].pv.0`, names no one bit, as the element does not.
  def bit_name({:bit, _, {:member, _, {:element, _, _, _, _} = element, members}, n, _, _}),
    do: Enum.join([bit_name(element) | members], ".") <> "." <> Integer.to_string(n)

  def bit_name({:bit, _, {:member, _, _element_at, _members}, _n, _mask, _name} = bit), do: bit

  def bit_name({:bit, _, path, n, _mask, _name}),
    do: Enum.join(path, ".") <> "." <> Integer.to_string(n)

  # M5-11 (decision 154): an element by its array and its subscripts' values, `edge[2]`, as
  # a bit is named by its number's.
  def bit_name({:element, _, array, index, _name}), do: Logex.Array.name(array, index)

  def bit_name(operand), do: operand

  # Published text: decision 155.
  @doc """
  Returns each one-shot of `rungs` whose storage bit is a tag, in rung order, as
  `{bit, line, symbol}`. The parts are the bit that it names, and the line and symbol of
  its instruction (`one_shots/0`).

  A one-shot on a member, which the compiler refuses, is not in the list. A storage bit can
  be a bit of a tag, named by its path, `status.3`.
  """
  def storage_bits(rungs), do: bits_of(instructions(rungs))

  defp bits_of(instructions),
    do:
      for(
        {symbol, line, [storage | _]} <- instructions,
        symbol in @one_shots,
        bit = own_bit(storage),
        do: {bit, line, symbol}
      )

  defp own_bit({:name, _, bit}), do: bit
  defp own_bit({:bit, _, [_container], _n, _mask, _name} = bit), do: bit_name(bit)
  defp own_bit({:bit, _, {:element, _, _, _, _}, _n, _mask, _name} = bit), do: bit_name(bit)
  defp own_bit({:element, _, _array, _index, _name} = element), do: bit_name(element)
  defp own_bit(_member), do: nil

  @doc """
  Returns the tags that `program` writes. Each tag maps to the lines of its writes, in rung
  order, with 1 line for each write. So a tag that is written 2 times on 1 line has that
  line 2 times.

  A tag is written by these:

  - An operand in a `:write` slot. A one-shot's storage bit, a pulse coil's pulse bit and a
    tag that the `var_output` of a `cal` fills are such operands.
  - A written member, which counts as the write of its instance (`uses/2`).
  - An `:instance` slot, whose instruction runs the instance: `ton t1` writes `t1`, and
    `cal s1` writes `s1`.

  The function goes into each block that a `cal` runs, at any depth. What the body of the
  block writes is written also, by its path from the program:

  - `s1.q` for the `q` of the body.
  - `s1.inner.q` for a path one level down.

  The lines are those of the writes of the body, in the text of the block.
  """
  def writes(%Program{} = program), do: reach(program, &written/2)

  # Published text: decision 96.
  @doc """
  Returns the members of its instances that `program` writes.

  Each member that an operand in a `:write` slot names maps, by its path, such as `lube.r`
  for `ote lube.r`, to the lines of its writes. They are in rung order, with 1 line for
  each write, as `writes/1` gives those of a tag. `writes/1` counts the write as the write
  of its instance.

  The compiler lets logic write a member only where its type does (`Logex.FbType`). So each
  is a member of a built-in:

  - The `r`, `ld` or `pv` of a counter.
  - The `r` of an `rto`.
  - The `.pre` or `.acc` of a timer.

  A `var_output` of a `cal` that fills a member writes it also.

  The function goes into each block that a `cal` runs, at any depth, as `writes/1` does. A
  member that the body writes is written by its path from the program: `s1.c.r` for the
  `c.r` of the body. `Logex.Edit` reads it, for a member input that an edit leaves with no
  writer.
  """
  def member_writes(%Program{} = program), do: reach(program, &members_written/2)

  # Published text: decision 155.
  @doc """
  Returns the bits of its tags that `program` writes.

  Each bit that an operand in a `:write` slot names maps, by its path, to the lines of its
  writes. An example of a path is `status.3`. The lines are in rung order, with 1 line for
  each write. An element that such a slot names with literal subscripts is in the result also,
  such as `g[1]`. `writes/1` counts the write of a bit as the write of its word, `status`.

  The function goes into each block that a `cal` runs, as `writes/1` does: `s1.status.3`
  for the `status.3` of the body. `Logex.Edit` reads it, for a storage bit of a word that
  only its one-shot writes.
  """
  def bit_writes(%Program{} = program), do: reach(program, &bits_written/2)

  # Published text: decisions 48 and 221.
  @doc """
  Returns the elements of its arrays that `program` writes.

  Each element that an operand in a `:write` slot names maps to the lines of its writes.
  They are in rung order, as `bit_writes/1` gives those of a bit.

  | Operand | Key |
  |---|---|
  | An element with literal subscripts | The values of its subscripts, `g[1]` |
  | A bit of one, `g[1].3` or `g[1].[n]` | The same: it is a write of its element |
  | An element with a tag as a subscript | The name of the array, because the write can change each of its elements |

  `Logex.Configuration.check/1` reads it, for the writers of a global array element by
  element.
  """
  def element_writes(%Program{} = program), do: reach(program, &elements_written/2)

  # Published text: M3-2.
  @doc """
  Returns the timers that `program` runs: each timer that a `ton`, `tof`, `tp` or `rto`
  runs, mapped to `{line, preset}`.

  | Part | Value |
  |---|---|
  | `line` | The line of the instruction |
  | `preset` | The preset, in milliseconds, or in nanoseconds for a long timer. `nil` where it is not a literal, which a program that compiles never has |

  1 instruction runs a timer in a program that compiles. Where more than 1 names it, the
  function gives the first in rung order.

  The function goes into each block that a `cal` runs, as `writes/1` does. A timer that
  the body runs is run also, by its path, `s1.t1`. Its line is that of the `ton` in the
  body, in the text of the block, and it keeps its preset.
  """
  def timers(%Program{} = program), do: reach(program, &timed/2)

  # Published text: M3-1 and M2-6.
  @doc """
  Returns the built-in instances that `program` runs: each instance that an instruction of
  a built-in type runs (`Logex.FbType.rules/1`), mapped to `{line, preset}`. A timer that a
  `ton` runs is among them.

  The function gives the first such instruction in rung order, with its line and preset.
  The preset is `nil` where it is not a literal, as with `timers/1`. It goes into each block that
  a `cal` runs, as `timers/1` does. `Logex.Edit` reads it, for the preset rules of each
  built-in. `timers/1` is the part of it that keeps time, which the warning of an event
  task reads.
  """
  def presets(%Program{} = program), do: reach(program, &preset_runs/2)

  # Published text: M3-1; decision 72.
  @doc """
  Returns the counters that `program` runs: the part of `presets/1` whose type is a counter
  (`Logex.FbType.rules/1`). Each maps to `{line, preset}`, of the first `ctu` or `ctd` that
  runs it. A counter in a block is named by its path. The event task warning of
  `Logex.Configuration.check/1` reads it.
  """
  def counters(%Program{} = program), do: reach(program, &counted/2)

  # Published text: M3-4.
  @doc """
  Returns the one-shots that `program` runs. Each storage bit that `storage_bits/1` gives
  maps to `{line, symbol}`: the line of its instruction and its symbol, `:ons`, `:osr` or
  `:osf`.

  A storage bit has 1 one-shot in a program that compiles. Where more than 1 names it, the
  function gives the first in rung order.

  The function goes into each block that a `cal` runs, as `timers/1` does. A one-shot that
  the body runs is run also, by the path of its storage bit, `s1.edge`. Its line is that
  of the instruction in the body, in the text of the block.

  The event task warning of `Logex.Configuration.check/1` reads it, with `timers/1` and
  `counters/1`.
  """
  def one_shots(%Program{} = program), do: reach(program, &oned/2)

  # A routine's own facts, `own.(instructions, tags)`, a map of names to a list of lines
  # (writes) or a first run (timers); then, from the top down, each block its `cal`s run,
  # at any depth, its body's own facts by their paths. Each block type's own facts and
  # `cal`s are read once a call, by its name, and each path holds its body's fact as it is,
  # so the walk is linear in the text and in the paths it gives.
  defp reach(%Program{rungs: rungs} = program, own) do
    {facts, cals} = routine(rungs, Program.typed_tags(program), own)

    {facts, _memo} =
      Enum.reduce(cals, {facts, %{}}, fn {instance, type}, acc ->
        descend(type, instance, own, acc)
      end)

    facts
  end

  defp routine(rungs, tags, own) do
    instructions = instructions(rungs)
    {own.(instructions, tags), Enum.flat_map(instructions, &calling(&1, tags))}
  end

  # The instances a routine's `cal`s run, each with its type: a `cal` of what its table
  # holds as no user block's instance reaches nothing.
  defp calling({:cal, _line, [{:name, _, instance} | _]}, tags),
    do: block(Map.get(tags, instance), instance)

  # M5-14 (decision 154): a `cal` of an element of an array of instances runs that element,
  # by its path, `lanes[2]`.
  defp calling({:cal, _line, [{:element, _, array, _index, name} | _]}, tags),
    do: block(element_tag(Map.get(tags, array)), name)

  defp calling(_instruction, _tags), do: []

  defp block(%Tag{type: %FbType{body: %Program{}} = type}, instance), do: [{instance, type}]
  defp block(_not_a_block, _instance), do: []

  # An element of an array of instances as a tag of its elements' type, or nil.
  defp element_tag(%Tag{type: {:array, %FbType{} = type, _dims}} = tag), do: %{tag | type: type}
  defp element_tag(_no_array), do: nil

  defp descend(%FbType{name: name} = type, path, own, {facts, memo}) do
    {{inner, cals}, memo} = own_facts(Map.fetch(memo, name), type, own, memo)

    facts =
      Enum.reduce(inner, facts, fn {at, fact}, facts ->
        Map.put(facts, path <> "." <> at, fact)
      end)

    Enum.reduce(cals, {facts, memo}, fn {instance, type}, acc ->
      descend(type, path <> "." <> instance, own, acc)
    end)
  end

  defp own_facts({:ok, known}, _type, _own, memo), do: {known, memo}

  defp own_facts(:error, %FbType{name: name, body: body}, own, memo) do
    known = routine(body.rungs, Program.typed_tags(body), own)
    {known, Map.put(memo, name, known)}
  end

  defp written(instructions, tags) do
    instructions
    |> Enum.flat_map(&uses_of(&1, tags))
    |> Enum.reduce(%{}, fn
      {access, name, line, _symbol}, writes when access in [:write, :instance] ->
        Map.update(writes, name, [line], &[line | &1])

      _use, writes ->
        writes
    end)
    |> Map.new(fn {name, lines} -> {name, Enum.reverse(lines)} end)
  end

  defp members_written(instructions, tags) do
    instructions
    |> Enum.flat_map(&member_operands(&1, tags))
    |> Enum.reduce(%{}, fn {path, line}, writes ->
      Map.update(writes, path, [line], &[line | &1])
    end)
    |> Map.new(fn {path, lines} -> {path, Enum.reverse(lines)} end)
  end

  defp bits_written(instructions, tags) do
    instructions
    |> Enum.flat_map(fn {_symbol, line, operands} = instruction ->
      for {{:write, _type}, bit} <- Enum.zip(Compiler.signature(instruction, tags), operands),
          own_bit?(bit),
          do: {bit_name(bit), line}
    end)
    |> Enum.reduce(%{}, fn {path, line}, writes ->
      Map.update(writes, path, [line], &[line | &1])
    end)
    |> Map.new(fn {path, lines} -> {path, Enum.reverse(lines)} end)
  end

  defp elements_written(instructions, tags) do
    instructions
    |> Enum.flat_map(fn {_symbol, line, operands} = instruction ->
      for {{:write, _type}, operand} <- Enum.zip(Compiler.signature(instruction, tags), operands),
          element = element_of(operand),
          do: {element_name(element), line}
    end)
    |> Enum.reduce(%{}, fn {path, line}, writes ->
      Map.update(writes, path, [line], &[line | &1])
    end)
    |> Map.new(fn {path, lines} -> {path, Enum.reverse(lines)} end)
  end

  # M5-14: a write of a member of an element is a write of the element.
  defp element_of({:member, _, element, _members}), do: element
  defp element_of({:bit, _, {:member, _, element, _}, _, _, _}), do: element
  defp element_of({:bit_at, _, {:member, _, element, _}, _, _, _}), do: element
  defp element_of({:element, _, _, _, _} = element), do: element
  defp element_of({:bit, _, {:element, _, _, _, _} = element, _, _, _}), do: element
  defp element_of({:bit_at, _, {:element, _, _, _, _} = element, _, _, _}), do: element
  # M5-12 (§4.12's routine choice): a write through a tag subscript is a write of the whole
  # array, named by the array's name, since it may write any of its elements.
  defp element_of({:element_at, _, _, _, _, _} = element), do: element
  defp element_of({:bit, _, {:element_at, _, _, _, _, _} = element, _, _, _}), do: element
  defp element_of({:bit_at, _, {:element_at, _, _, _, _, _} = element, _, _, _}), do: element
  defp element_of(_other), do: nil

  defp element_name({:element_at, _, array, _index, _dims, _name}), do: array
  defp element_name(element), do: bit_name(element)

  defp own_bit?({:bit, _, [_], _, _, _}), do: true
  defp own_bit?({:bit, _, {:element, _, _, _, _}, _, _, _}), do: true
  defp own_bit?({:element, _, _, _, _}), do: true
  defp own_bit?(_other), do: false

  # Each member an instruction's `:write` slots name, by its path, with the instruction's
  # line.
  defp member_operands({_symbol, line, operands} = instruction, tags),
    do:
      for(
        {{:write, _type}, operand} <- Enum.zip(Compiler.signature(instruction, tags), operands),
        path <- member_paths(operand),
        do: {path, line}
      )

  # M5-14 (decision 154): a member of an element of an array of instances by the element's
  # path, `lane_c[1].pv`, and one a tag subscripts, which may write that member of any
  # element, as that member of each element, `lane_c[0].pv` to `lane_c[3].pv`
  # (decisions 251 and 253); a bit of one is a write of its member.
  defp member_paths({:member, _, {:element, _, array, index, _name}, members}),
    do: [Enum.join([Logex.Array.name(array, index) | members], ".")]

  defp member_paths({:member, _, {:element_at, _, array, _index, dims, _name}, members}),
    do:
      for(
        index <- Logex.Array.indexes(dims),
        do: Enum.join([Logex.Array.name(array, index) | members], ".")
      )

  defp member_paths({:bit, _, {:member, _, _, _} = member, _n, _mask, _name}),
    do: member_paths(member)

  defp member_paths({:bit_at, _, {:member, _, _, _} = member, _index, _width, _name}),
    do: member_paths(member)

  # A member's path, `lube.r`, and since M5-8 a bit of one, a write of its member, `t1.pre`
  # for `t1.pre.3`; a tag or a tag's bit is none.
  defp member_paths({:member, _, path}), do: [Enum.join(path, ".")]
  defp member_paths({:bit, _, [_, _ | _] = path, _n, _mask, _name}), do: [Enum.join(path, ".")]

  defp member_paths({:bit_at, _, [_, _ | _] = path, _index, _width, _name}),
    do: [Enum.join(path, ".")]

  defp member_paths(_tag), do: []

  # A routine's one-shots, each storage bit to its first one-shot's line and symbol.
  defp oned(instructions, _tags),
    do:
      Enum.reduce(bits_of(instructions), %{}, fn {bit, line, symbol}, oned ->
        Map.put_new(oned, bit, {line, symbol})
      end)

  # The timers among the built-in instances a routine runs, those whose type keeps time,
  # and the counters.
  defp timed(instructions, tags), do: of_kind(instructions, tags, :timer)
  defp counted(instructions, tags), do: of_kind(instructions, tags, :counter)

  defp of_kind(instructions, tags, wanted),
    do:
      instructions
      |> preset_runs(tags)
      |> Map.filter(fn {name, _run} -> kind(instance(tags, name)) == wanted end)

  # An instance's tag by the name it is run by, a tag's or since M5-14 an element's,
  # `lane_t[2]`, its array's elements' type.
  defp instance(tags, name) when binary_part(name, byte_size(name) - 1, 1) == "]",
    do: element_tag(Map.get(tags, elem(Logex.Name.element(name), 0)))

  defp instance(tags, name), do: Map.get(tags, name)

  defp kind(%Tag{type: %FbType{} = type}), do: kind_of(FbType.rules(type))
  defp kind(_not_a_builtin), do: nil

  defp kind_of(%{kind: kind}), do: kind
  defp kind_of(nil), do: nil

  @runners FbType.runners()

  defp preset_runs(instructions, _tags), do: Enum.reduce(instructions, %{}, &run/2)

  defp run({symbol, line, [{:name, _, instance} | preset]}, runs) when symbol in @runners,
    do: Map.put_new(runs, instance, {line, preset_of(preset)})

  # M5-14 (decision 154): an element of an array of instances, run by its path, `lane_t[2]`.
  defp run({symbol, line, [{:element, _, _array, _index, instance} | preset]}, runs)
       when symbol in @runners,
       do: Map.put_new(runs, instance, {line, preset_of(preset)})

  defp run(_instruction, runs), do: runs

  defp preset_of([{:int_lit, _, preset}]), do: preset
  defp preset_of([{:int_lit, _, preset, _spelling}]), do: preset
  defp preset_of(_no_literal), do: nil
end
