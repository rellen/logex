defmodule Logex.Compiler do
  # Published text: decisions 53 and 54 (a type handed in), 81, 104 and 105 (jumps, M3-5),
  # 151 to 154 (arrays and subscripts, M5-11 and M5-12), 221 (a bit of an element), 227
  # (initial values of reals), 351, 367, 368 and 373 (a rung that writes nothing, RV-2),
  # 371, 430 and 432 (the loader's compile is private), 514 (the host contract). Items:
  # M1-2, M1-3, M1-6, M2-5 and OE-1.
  @moduledoc """
  The compiler of logex: the stages that take the text of a routine to a program type.

  `tokenize/1` and `parse/1` are those of `Logex.Lexer` and `Logex.Parser`.

  ## The stages

  `instructionize/3` takes the parse tree and does these steps:

  1. It checks the tree with `Logex.Parser.well_formed!/1`. A tree that no text can give
     raises `ArgumentError`.
  2. It takes the declaration lines into a tag table, with each tag declared from Elixir
     (`Logex.Tag.new!/4`).
  3. It checks each instruction against its operand signature, `instructions/0`, and each
     operand against the table, members included.

  | Result | When |
  |---|---|
  | `{:ok, %Logex.Program{}}`, with its warnings | The routine is correct |
  | `{:ok, %Logex.FbType{}}` | The routine is correct and starts with `function_block <name>` |
  | `{:error, [%Logex.Diagnostic{}]}` | The routine has errors: every error, in line order |

  The third argument of `instructionize/3` gives the function block types that the routine
  can hold. The compiler checks each of them at full depth.

  Only the loader compiles a file over types that it does not check again: the blocks that
  it compiled in the same load. That compile is private to this module. No token, no mark
  and no function that a host can call reaches it. So the compiler checks each type that a
  host gives to `instructionize/3`, to the `types` option of `Logex.compile/2` or to the
  internal `loaded/2`. It refuses a function given as a type, and never calls it.

  ## Labels and jumps

  The compiler also checks the labels and jumps of a routine:

  - A `lbl` is first on its rung.
  - A rung has 1 label or none.
  - A `jmp` names a label on a later rung of the same routine.
  - A rung has 1 `jmp` or none.

  ## A rung that writes nothing

  The compiler refuses a rung that writes nothing and jumps nowhere. In such a rung:

  - No instruction writes a tag, a member, a bit or the storage bit of a one-shot.
  - No instruction runs an instance.
  - No `jmp` is on the rung.

  The message is at the line of the rung. It states that a newline ends a rung.

  This rule finds a divided rung. For example, `xic start xio stop` on 1 line and
  `ote motor` on the next line are not accepted. They are a rung that does nothing and a
  rung that runs the motor in all states of `stop`.

  | Rung | Result |
  |---|---|
  | A label only, `lbl done`, that a `jmp` of its routine names | Accepted. A jump stops on it. That is the same as a stop on the next rung, or at the end of the routine |
  | A label only that no `jmp` names | Refused: it writes nothing |
  | A label and a contact, `lbl done xic a`, named or not | Refused: it writes nothing |

  The compiler looks at the last instruction of a rung first, so most rungs cost 1 clause.
  A rung that the compiler refuses as it lowers it does not get this second message. A rung
  that the jump checks refuse does get it. A rung of empty groups only, `( )`, holds no
  line. Its message is at the first line that it can be on, after the rung before it.

  ## Elements of arrays

  An operand can be an element of an array, such as `temps[3]`. The compiler reads and
  writes it as a tag of the type of the elements. A full array is not an operand.

  | Subscript | Rule | Lowered to |
  |---|---|---|
  | A literal | It must be within its dimension. If not, the compiler refuses it at its line | `{:element, line, array, index, name}`, with the values of the subscripts and the name of the source |
  | A tag, `weights[slot]` or `grid[1,c]` | The tag must be declared, of an integer type of any width. A literal beside it is judged as a literal | `{:element_at, line, array, index, dims, name}`. Each subscript is the value of a literal or the `{:name, line, tag}` of the tag |

  A scan checks the subscript of a tag against `dims`. An element with such a subscript
  cannot be the storage bit of a one-shot or the pulse bit of a pulse coil. A bit whose
  number a tag holds cannot be them either.

  A bit of an element, `faults[2].3` or `faults[2].[n]`, is a bit as the bit of a tag is. It
  follows each rule of the bit of a tag, and its container is the operand of the element,
  `{:bit, line, {:element, ...}, n, mask, name}`.

  ## Warnings on initial values

  The compiler gives a warning for each initial value of a `real` or `lreal` tag that has
  more digits than its type keeps. It reads them from the parse tree, which keeps each
  spelling (`Logex.Warnings.initials/2`).

  ## Who calls the compiler

  A host compiles through `Logex.compile/2`, `Logex.compile_file/1` and
  `Logex.compile_files/1`. They delegate to the internal `compile/2`, `compile_file/1` and
  `compile_files/1` of this module. The loader is in this module so that its own compile of
  a file, over the blocks that it compiled, is private. Only `compile_file/1` and
  `compile_files/1` reach it. They take paths, and they reach it through private functions
  and no function value.

  These stage functions stay public:

  - The stages: for the golden record of the front end, the declarer of tags from Elixir
    and the naming test.
  - `signature/2`: for the walks (`Logex.Walk`), which look up the slots of an instruction
    here.
  - `recompiled/4`: for the check of a type that is given (`Logex.FbType.user?/1`).
  - `lowered?/1`: the definition of a compiled body.

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  alias Logex.{Declarations, Diagnostic, FbType, Parser, Program, SourceFile, Tag, Walk}
  alias Logex.FbType.Member
  import Logex.Declarations, only: [is_elementary: 1, is_class: 1]
  import Logex.Array, only: [is_array: 1]
  import Logex.Parser, only: [is_int_lit: 1, is_literal: 1, is_real_lit: 1, is_zero_real: 1]

  # M5-10: a real literal whose value is 0.0, `0.0` or `-0.0`, which lexes as 0.0.
  defguardp is_real_zero(term)
            when is_tuple(term) and tuple_size(term) in 3..4 and elem(term, 0) == :real_lit and
                   elem(term, 2) == 0

  defdelegate tokenize(source), to: Logex.Lexer
  defdelegate parse(tokens), to: Logex.Parser

  # Each mnemonic's operand signature, in order, one `{access, type}` per operand. Access:
  # `:read` and `:write` must be a tag, and `:value` may be a tag or an integer literal.
  # M1-6 adds two: `{:instance, type}` is an instance of that function block type, which
  # the instruction runs, the only slot where an instance is named whole; `:preset` is a
  # literal number, 0 to 2147483647, of milliseconds for a timer and a count for a counter;
  # since M3-1 an instance slot names a list where it runs instances of several types, and
  # since M5-5 and M5-6 each a kind, every type of that `family`; a preset is judged in its
  # instance's type and unit (judged/3), a `ton_ltime`'s 0 to 2^63-1 ns. M3-5
  # adds `{:label, nil}`, a label of the routine's own, a namespace that holds no tag, which
  # the IR keeps as `{:label, line, name}`.
  # Type: an elementary type of `Logex.Declarations.table/0`, `:bool`, `:dint` or since M5-3
  # any integer type, or `:any`, which IEC's MOVE takes (`IN : ANY` -> `OUT : ANY`,
  # docs/naming.md), its source widening into its destination's type (decision 147), or
  # since M5-4 one of IEC's generic types, `:any_int` or `:any_num`
  # (`Logex.Declarations.is_class/1`), whose operands classed/3 holds together: the
  # instruction computes in its destination's type, each source widening into it. A tag
  # here may be a member of an instance, `t1.acc`, which has the type its schema gives it
  # (M1-6).
  # Mnemonics are matched case-insensitively and are reserved: no tag may be named after
  # one, in any case.
  @instructions %{
    "xic" => {:xic, [{:read, :bool}]},
    "xio" => {:xio, [{:read, :bool}]},
    "ote" => {:ote, [{:write, :bool}]},
    "otl" => {:otl, [{:write, :bool}]},
    "otu" => {:otu, [{:write, :bool}]},
    "move" => {:move, [{:value, :any}, {:write, :any}]},
    "ons" => {:ons, [{:write, :bool}]},
    # M3-4: IEC's transition-sensing coils in the conventional set's form (decision 80):
    # the storage bit, which an `ons` would keep, then the pulse bit, two bools each run
    # writes, `osr` pulsing on the rising edge of the power it receives and `osf` on the
    # falling, and passing that power on (decision 100).
    "osr" => {:osr, [{:write, :bool}, {:write, :bool}]},
    "osf" => {:osf, [{:write, :bool}, {:write, :bool}]},
    # Since M5-8 a comparison's slots take IEC's ANY_ELEMENTARY less its BOOL (Ed 3 Table
    # 33), the numbers and the bit strings, a bit string compared with a bit string as the
    # unsigned integer IEC reads it as (§6.6.2.5.10) and with an integer only through a
    # conversion (decision 147's note).
    "eq" => {:eq, [{:value, :any_elementary}, {:value, :any_elementary}]},
    "ne" => {:ne, [{:value, :any_elementary}, {:value, :any_elementary}]},
    "lt" => {:lt, [{:value, :any_elementary}, {:value, :any_elementary}]},
    "gt" => {:gt, [{:value, :any_elementary}, {:value, :any_elementary}]},
    "le" => {:le, [{:value, :any_elementary}, {:value, :any_elementary}]},
    "ge" => {:ge, [{:value, :any_elementary}, {:value, :any_elementary}]},
    # M5-6 (decision 158): each timer's slot names its kind, so the one `ton` runs a `ton`
    # and a `ton_ltime`, its preset in its instance's unit, ms or ns.
    "ton" => {:ton, [{:instance, ["ton"]}, {:preset, :dint}]},
    # M3-2: the off-delay timer, rung power its IN, the preset its starting `.pre`.
    "tof" => {:tof, [{:instance, ["tof"]}, {:preset, :dint}]},
    # M3-2: the pulse timer, rung power its IN, the preset its starting `.pre`.
    "tp" => {:tp, [{:instance, ["tp"]}, {:preset, :dint}]},
    # M3-2: the retentive timer, rung power its IN, the preset its starting `.pre`.
    "rto" => {:rto, [{:instance, ["rto"]}, {:preset, :dint}]},
    # M3-1: IEC's counters (decision 67). Rung power is the count input of the counter's
    # side the mnemonic names, `cu` or `cd`, and the preset is its starting `pv`, a count.
    # An instance slot may take several types, a list: a `ctud` is run by one of each
    # (decision 85). Since M5-5 a slot names kinds, each type's `family`
    # (Logex.FbType.family/1), so a `ctu` runs every up counter, `ctu_int` among them, its
    # preset judged in its instance's type (decision 158).
    "ctu" => {:ctu, [{:instance, ["ctu", "ctud"]}, {:preset, :dint}]},
    "ctd" => {:ctd, [{:instance, ["ctd", "ctud"]}, {:preset, :dint}]},
    # M3-3: IEC's arithmetic (decision 79), two sources, each a tag, a member or a literal,
    # then the destination it writes: `add total flow total`, `sub a b d` being a - b. Rung
    # power is IEC's EN and the power out its ENO (decision 98): false where the result
    # leaves its type, which wraps, its low bits kept (decision 146, M5-2). Since M5-4
    # every integer width, IEC's ANY_NUM, computed in the destination's type, each source
    # widening into it by Ed 3 Figure 11 (decision 147).
    "add" => {:add, [{:value, :any_num}, {:value, :any_num}, {:write, :any_num}]},
    "sub" => {:sub, [{:value, :any_num}, {:value, :any_num}, {:write, :any_num}]},
    "mul" => {:mul, [{:value, :any_num}, {:value, :any_num}, {:write, :any_num}]},
    # M3-3: `div a b d` is a / b truncated toward zero, and `mod a b d` its remainder, the
    # dividend's sign. A zero divisor gives 0 and no power (decision 78); a literal one is
    # refused. IEC's MOD is ANY_INT (Ed 3 Table 29), so `mod` stays an integer's when the
    # reals land (M5-10).
    "div" => {:div, [{:value, :any_num}, {:value, :any_num}, {:write, :any_num}]},
    "mod" => {:mod, [{:value, :any_int}, {:value, :any_int}, {:write, :any_int}]},
    # M3-3: `neg a d` is 0 - a, the vendors' NEG, and `abs a d` IEC's ABS: one source, then
    # the destination. A signed type's most negative value has no positive twin, so it alone
    # overflows; `neg` into an unsigned type is refused (decision 145).
    "neg" => {:neg, [{:value, :any_num}, {:write, :any_num}]},
    "abs" => {:abs, [{:value, :any_num}, {:write, :any_num}]},
    # M5-10: IEC's SQRT (Ed 3 Table 28 feature 2; decisions 79 and 164), computed in its
    # destination's type as `add`'s is, its source a number of a type Figure 11 widens into
    # it, an `int` into a `real`, which classed/3 holds together; its destination a real,
    # IEC's ANY_REAL, a class of its own. A negative source writes 0.0
    # and passes no power, so what it passes on is settled; a literal negative one is
    # refused (decision 167).
    "sqrt" => {:sqrt, [{:value, :any_num}, {:write, :any_real}]},
    # M5-8: IEC's bitwise Boolean functions (Ed 3 Table 31; decision 155), on the bit strings
    # and the integers alike, each computing in its destination's type as `add` does, its
    # sources all of the destination's kind, widening into it by Figure 11 (decision 147):
    # `and a b dst`, `or`, `xor` and `not src dst`. A bitwise instruction cannot fail, so its
    # power out is its power in, settled (§4.12's routine choice). Since decision 206 a bool
    # too, IEC's ANY_BIT holding BOOL: `and a b c` of three bools is IEC's AND of bools, and a
    # bool widens into a bit string by Figure 11, never into an integer.
    "and" => {:and, [{:value, :any_bitwise}, {:value, :any_bitwise}, {:write, :any_bitwise}]},
    "or" => {:or, [{:value, :any_bitwise}, {:value, :any_bitwise}, {:write, :any_bitwise}]},
    "xor" => {:xor, [{:value, :any_bitwise}, {:value, :any_bitwise}, {:write, :any_bitwise}]},
    "not" => {:not, [{:value, :any_bitwise}, {:write, :any_bitwise}]},
    # M5-8: IEC's bit shift functions (Table 30): `shl src n dst`, `shr`, `rol` and `ror`, the
    # source and destination as `and`'s, and `n`, the count, IEC's ANY_INT, an integer of any
    # width held to no other operand, a negative literal refused. A count negative at run
    # time passes no power (decision 165), so the power out is settled too. Since decision
    # 206 the source and destination may be bools, one bit wide, as IEC's ANY_BIT IN is.
    "shl" => {:shl, [{:value, :any_bitwise}, {:value, :any_int}, {:write, :any_bitwise}]},
    "shr" => {:shr, [{:value, :any_bitwise}, {:value, :any_int}, {:write, :any_bitwise}]},
    "rol" => {:rol, [{:value, :any_bitwise}, {:value, :any_int}, {:write, :any_bitwise}]},
    "ror" => {:ror, [{:value, :any_bitwise}, {:value, :any_int}, {:write, :any_bitwise}]},
    # M3-5: the forward jump (decisions 81 and 104): `jmp done` names the label that a later
    # rung of its routine begins with, `lbl done`, and passes on the power it receives. A
    # label is a name of the routine's own, never a tag (decision 105).
    "jmp" => {:jmp, [{:label, nil}]},
    "lbl" => {:lbl, [{:label, nil}]},
    # M2-5: `cal` runs an instance of a user function block. Its entry is a marker, not a
    # signature: the signature is the block's, built per compile from the instance's type
    # (Logex.FbType.signature/1), the instance, then the block's var_inputs and var_outputs
    # in declaration order. The entry still reserves the word and names its stanza.
    "cal" => {:cal, :block}
  }

  # M5-3 (decision 148): IEC's typed conversions between two integer types, `<from>_to_<to>`
  # lowercased (Ed 3 Table 22 feature 1a), every ordered pair of the integer types of
  # `Logex.Declarations.table/0`, 56: a source of the `from` type, a tag, a member or a
  # literal, then the destination of the `to` type it writes, `dint_to_int day_total
  # small_count`. Rung power is IEC's EN and the power out its ENO, false on the scan its
  # value did not fit and wrapped (decision 146), so what it passes on is settled.
  # M5-8 (decisions 148 and 155): so the 76 bit-string conversions, `byte_to_word` and
  # `word_to_int`, each a binary transfer whose power out is its power in, settled too.
  @conversions for from <- Declarations.convertible(),
                   to <- Declarations.convertible(),
                   word = Declarations.conversion(from, to),
                   into: %{},
                   do: {word, {String.to_atom(word), [{:value, from}, {:write, to}]}}

  # M5-10 (decisions 148 and 162): the 34 real conversions, between a real and an integer
  # type either way and between the two reals, `real_to_int fan_pct drive_sp` (Ed 3 Table
  # 23), and the 16 truncations, `real_trunc_int` (Table 22 feature 2b), each its source of
  # the `from` type and its destination of the `to` type. A real into an integer rounds, a
  # tie to the even neighbour, and passes no power where the rounded value wraps (decision
  # 161); a truncation truncates; and an integer into a real always fits.
  @reals Declarations.reals()

  @real_conversions for from <- Declarations.integers() ++ @reals,
                        to <- Declarations.integers() ++ @reals,
                        from in @reals or to in @reals,
                        word = Declarations.conversion(from, to),
                        into: %{},
                        do: {word, {String.to_atom(word), [{:value, from}, {:write, to}]}}

  @truncations for from <- @reals,
                   to <- Declarations.integers(),
                   word = "#{from}_trunc_#{to}",
                   into: %{},
                   do: {word, {String.to_atom(word), [{:value, from}, {:write, to}]}}

  @conversions @conversions |> Map.merge(@real_conversions) |> Map.merge(@truncations)

  # M5-15: the truncations by their symbols, and the integer types they truncate into, for
  # the conversion a misfit is told (converting/4).
  @truncating Map.new(@truncations, fn {_word, {symbol, _slots}} -> {symbol, true} end)
  @truncated_into Map.new(Declarations.integers(), &{&1, true})

  @instructions Map.merge(@instructions, @conversions)

  # RV-2 (decision 351): the symbols of the instructions that do something a rung is for,
  # each one that writes a tag, a member, a bit or a one-shot's storage bit, or runs an
  # instance, as its slots say (`Logex.Walk`'s writes read the same slots), with `cal`,
  # which runs its block's, and `jmp`, which jumps.
  @doing for(
           {_word, {symbol, signature}} when is_list(signature) <- @instructions,
           Enum.any?(signature, fn {access, _type} -> access in [:write, :instance] end),
           into: %{cal: true, jmp: true},
           do: {symbol, true}
         )

  # Published text: M2-5 (`cal`'s signature is its block's).
  @doc """
  Returns the table of mnemonics. Each mnemonic in lowercase maps to its IR symbol and its
  operand signature. `cal` maps to the marker `:block`, because its signature is the
  signature of the block (`signature/2`).

  Each key must have a `### \\`mnemonic\\`` stanza in `docs/naming.md`.
  `Logex.NamingTest` makes sure of this.
  """
  def instructions, do: @instructions

  # Each IR symbol to its mnemonic's operand signature, where the mnemonic has one: `cal`'s
  # is its block's, per instruction.
  @signatures for {_word, {symbol, signature}} when is_list(signature) <- @instructions,
                  into: %{},
                  do: {symbol, signature}

  # Published text: decision 53 (instances name their types), M2-4 and M2-5.
  @doc """
  Returns the slots of an instruction of the IR, `{symbol, line, operands}`.

  A slot is `{access, type}`. There is 1 slot for each operand, in order: the signature of
  the mnemonic in `instructions/0`. `Logex.Walk` reads the IR of a program for what each
  operand does, and `Logex.Warnings` and `Logex.Edit` use it. It looks up the slots of
  each instruction here. It has no separate table.

  The slots depend on the instruction and on `tags`, the tag table of the program that holds
  it. So the slots of an instruction can depend on what its operands name. The slots of a
  `cal` are those of the type of its instance (`Logex.FbType.signature/1`): the instance
  first, then 1 slot for each formal. So a `var_output` that the block fills is written. In
  a compiled program or body, the instances name their types. There, the table is that of
  `Logex.Program.typed_tags/1`, with the type of each instance.

  The function is total. These have no slots, and only a program built by hand can hold
  them:

  - An instruction that no mnemonic gives.
  - A `cal` of a thing that is not an instance of a user block in `tags`.
  - Any other value that is not an instruction.
  """
  def signature({:cal, _line, [{:name, _, instance} | _]}, tags) when is_map(tags),
    do: block_slots(Map.get(tags, instance))

  # M5-14 (decision 154): a `cal` of an element of an array of user blocks, its elements'.
  def signature({:cal, _line, [{:element, _, array, _index, _name} | _]}, tags) when is_map(tags),
    do: element_slots(Map.get(tags, array))

  def signature({symbol, _line, _operands}, _tags), do: Map.get(@signatures, symbol, [])
  def signature(_not_an_instruction, _tags), do: []

  defp block_slots(%Tag{type: %FbType{body: %Program{}} = type}),
    do: for({slot, _formal} <- FbType.signature(type), do: slot)

  defp block_slots(_not_a_block), do: []

  defp element_slots(%Tag{type: {:array, %FbType{} = type, _dims}} = tag),
    do: block_slots(%{tag | type: type})

  defp element_slots(_no_array), do: []

  # Published text: decisions 28 (OE-1) and M2-5.
  @doc """
  Lowers a parse AST to a program type.

  The leading declaration lines become the tag table (`Logex.Declarations`). The compiler
  lowers each other rung to the IR, and checks each instruction against its operand
  signature.

  It returns one of these:

  - `{:ok, %Logex.Program{}}`, where an instruction in `rungs` is
    `{symbol, line, operands}`.
  - `{:ok, %Logex.FbType{}}`, for a routine that starts with `function_block <name>`.
  - `{:error, diagnostics}`: each `%Logex.Diagnostic{}` of the routine, in line order.

  `declared` is a list of `%Logex.Tag{}` that you build in Elixir with `Logex.Tag.new!/4`.
  Their entries go into the table before those of the source. `types` gives the function
  block types that the routine can hold.

  ## One message for 1 error

  | Error | What the compiler does |
  |---|---|
  | A word that cannot start an instruction: an unknown word, an old branch keyword or a number | It skips the words up to the next instruction or branch group. So the operands of the word do not get messages as unknown instructions |
  | The operands of an instruction stop early, at an instruction or a branch group | It lowers that instruction or group as usual |
  | A declaration line with a type word that no compile knows, or a block that holds the block that is compiled | The line declares nothing. The uses of its name do not get messages as not declared. So a block name with a wrong spelling gives 1 message |

  ## A routine that is not a tree

  The compiler first checks the routine with `Logex.Parser.well_formed!/1`. A tree that
  `Logex.Parser.parse/1` cannot return raises `ArgumentError`. Examples are a group with no
  legs, an integer literal that holds no integer and a rung on 2 lines. It is a wrong
  argument of the host: no source text gives it, and no diagnostic can point to it. The
  compiler checks `declared` after the routine.
  """
  def instructionize(routine, declared \\ [], types \\ []),
    do: instructionized(Logex.Parser.well_formed!(routine), declared, library!(types))

  @doc false
  # Decisions 371, 404, 430 and 432: until decision 432 the loader's internal entry, now
  # `instructionize/3` with no tags declared from Elixir, which the loader no longer calls:
  # its own compile is private (own_compiled/2). Each type a list hands it is checked as
  # decision 54 has it, a type edited by hand refused in `types:`'s words, and anything
  # else, a closure among it, of a host's or of logex's own module, however it was made,
  # is refused as junk in those words too and never called (decision 430).
  def loaded(routine, types), do: instructionize(routine, [], types)

  defp instructionized({:routine, {:rungs, rungs}} = routine, declared, library) do
    {library, held, checked} = library
    {kind, rungs, heading} = file_kind(rungs)
    marks = marked(kind, library, held)

    {tags, _logic, _declaring, _untyped} =
      split = Declarations.split(rungs, declared, marks, checked, kind)

    holds_itself!(kind, declared)
    {held, _walked, :tags} = Enum.reduce(blocks(tags), {held, %{}, :tags}, &one_version!/2)
    {rungs, tags, diagnostics} = lowering(routine, {kind, heading}, split)
    lowered(kind, rungs, {tags, held}, diagnostics, routine)
  end

  # The rungs lowered over the tag table, each timer given its preset, and every
  # diagnostic, a compile's and a recompile's alike (recompiled/4).
  defp lowering(routine, {kind, heading}, {tags, logic, declaring, untyped}) do
    known = {scope(tags), folded(tags)}
    {rungs, lowering} = Enum.map_reduce(logic, [], &lower_rung(&1, &2, known))
    note? = map_size(tags) == 0 and declares_nothing?(routine, logic)
    instructions = Walk.instructions(rungs)
    shared = shared_bits(instructions, tags)
    {tags, timing} = presets(instructions, tags)
    calls = calls(instructions)
    paths = Enum.flat_map(rungs, fn {:rung, elements} -> path(elements, known) end)
    found = landings(placed(lowering, routine), instructions)
    found = Enum.reject(Enum.reverse(found), &excused?(&1, untyped))
    errors = declaring ++ undeclared(found, tags, note?) ++ shared ++ timing

    {rungs, tags,
     heading ++
       header_tags(kind, tags) ++
       externals(kind, tags) ++ errors ++ calls ++ paths ++ jumps(rungs, kind)}
  end

  # Published text: decisions 54 (a type's body is its source's), 432 and 436.
  @doc """
  Returns the body that the source text of a function block compiles to.

  The result is `{:ok, body}`. The body is the `%Logex.Program{}` that `Logex.compile/2`
  gives as the `body` of the type for `source` under the name `name`. It has the form that
  the table of an outermost type holds (`Logex.FbType.held/1`). The result is `:error` if
  the text is not such a block,
  does not lex or parse, or gives a diagnostic.

  `held` gives the user block types that the declaration lines can name, by name, each as it
  reads inside the table that holds it (`Logex.FbType.within/2`).

  The function trusts these types as checked:

  - It does not check them, mark them for recursion or compare them with a different
    version.
  - It builds no table. So the tag of each instance names its type, and `blocks` is empty.

  So the result holds no type that the function trusted, and none of its rungs. A compile
  that gets the body as a type checks it.

  A text can name a type that `held` does not have, its own name among them. It gives the
  diagnostic that a compile gives for an unknown type.

  `declared` are the members of the block that are declared from Elixir. A block that
  `instructionize/3` built keeps no text for them. A tag among them that no host can give
  makes the result `:error`.

  `source` and `file` of the body are `nil`, as is the file of each warning. The caller
  gives them.

  `Logex.FbType.check/2` uses this function. It makes sure that each type that a compile
  gets is the one that its source gives, 1 time for each type. The time is linear in the
  source and in the members of the types that the source names.
  """
  def recompiled(source, name, held, declared \\ [])

  def recompiled(source, name, held, declared)
      when is_binary(source) and is_map(held) and is_list(declared),
      do: retokenized(tokenize(source), name, {held, declared})

  def recompiled(_source, _name, _held, _declared), do: :error

  defp retokenized({:ok, tokens, _end_line}, name, given),
    do: reparsed(parse(tokens), name, given)

  defp retokenized(_error, _name, _given), do: :error

  defp reparsed({:ok, {:routine, {:rungs, rungs}} = routine}, name, {held, declared}) do
    {kind, rungs, heading} = file_kind(rungs)

    {rungs, tags, diagnostics} =
      lowering(routine, {kind, heading}, Declarations.split(rungs, declared, held, %{}, kind))

    rebuilt(kind, name, {rungs, tags, routine}, diagnostics)
  rescue
    # A tag declared from Elixir that no host could have given: no such body.
    ArgumentError -> :error
  end

  defp reparsed(_error, _name, _given), do: :error

  defp rebuilt({:block, name}, name, {rungs, tags, routine}, []) do
    {named, _reached} = Enum.map_reduce(tags, [], &naming/2)
    {units, reals, arrays, retained} = Program.settled(tags, %{})

    {:ok,
     %Program{
       name: name,
       rungs: rungs,
       tags: Map.new(named),
       units: units,
       reals: reals,
       arrays: arrays,
       retained: retained,
       warnings: warned(rungs, tags, reals, routine)
     }}
  end

  defp rebuilt(_kind, _name, _lowered, _diagnostics), do: :error

  # Published text: decisions 54 and 197, M2-5 and M6-1.
  @doc """
  Returns `true` if the rungs, tags and warnings of `body` are what `instructionize/3`
  gives for some text over that tag table. The answer is `true` only if all these are true:

  - Each rung lowers again, through the checks of a compile, to itself, with no diagnostic.
  - There is 1 one-shot for each storage bit, 1 instruction for each timer and 1 `cal` for
    each instance.
  - The rule for the path after a `ton` holds.
  - The preset of each timer is the number on the `ton` that runs it.
  - The line numbers of the rungs rise. Each rung is on 1 line. The rungs are after the
    declarations.
  - The warnings are those that its rungs give. The file is not compared.
  - Its `units`, `reals`, `arrays` and `retained` are those that its tags give
    (`Logex.Program.units/1`, `Logex.Program.retained/1`).

  Its tag table is its tags with the type of each instance
  (`Logex.Program.typed_tags/1`). A tag that names a type that `blocks` does not hold, or
  an entry that is not a `%Logex.Tag{}`, makes it not a compiled body.

  This function is the definition of a compiled body, as `Logex.Parser.well_formed!/1` is
  of a parse tree. Each type that a compile or `Logex.Tag.new!/4` gets has such a body. The
  check of `Logex.FbType.user?/1` asks more: the body must be the one that its source text
  compiles to (`recompiled/4`), which includes this. So logex does not call this function
  on a type that comes in.

  ## The tag table that it expects

  The function expects a tag table that is checked already:

  - Each tag is under its own name.
  - After each held type is given, each instance has a built-in type, or a type from the
    table of a type that `Logex.FbType.user?/1` accepts.
  - The members of each such type are those that `Logex.FbType.of/1` gives.

  Over such a table the function is total: it returns `true` or `false` and raises no
  exception. It is also total for these values:

  - A value that is not a `%Logex.Program{}`.
  - A program whose rungs, tags, blocks or warnings are not a list, a map, a map and a
    list.
  - A program whose tags are a struct.

  A direct call with a different table can raise. 2 examples of such a table:

  - A tag is under a key that is not a string.
  - The members of an instance type are not a list of members.
  """
  def lowered?(
        %Program{
          rungs: rungs,
          tags: tags,
          blocks: blocks,
          warnings: warnings,
          units: units,
          reals: reals,
          arrays: arrays,
          retained: retained
        } = body
      )
      when is_list(rungs) and is_map(tags) and not is_struct(tags) and is_map(blocks) and
             is_list(warnings) do
    typed = Program.typed_tags(body)

    relowered(
      proper?(rungs, &ir_rung?/1) and proper?(warnings, &any?/1) and
        Enum.all?(typed, &typed?/1) and
        {units, reals, arrays, retained} == Program.settled(typed, %{}),
      rungs,
      typed,
      {warnings, reals, body.source}
    )
  end

  def lowered?(_body), do: false

  defp relowered(false, _rungs, _tags, _warnings), do: false

  defp relowered(true, rungs, tags, {warnings, reals, source}) do
    known = {scope(tags), folded(tags)}
    instructions = Walk.instructions(rungs)
    {timed, timing} = presets(instructions, unpreset(tags))

    named = jumped_to(instructions)

    map_size(elem(known, 1)) == map_size(tags) and
      Enum.all?(rungs, &lowers_to_itself?(&1, known, named)) and
      shared_bits(instructions, tags) == [] and calls(instructions) == [] and timing == [] and
      jumps(rungs, {:block, nil}) == [] and timed == tags and
      Enum.flat_map(rungs, fn {:rung, elements} -> path(elements, known) end) == [] and
      lines?(rungs, tags) and
      Enum.map(warnings, &fileless/1) == rewarned(rungs, tags, {reals, source})
  end

  # A body's warnings, its declarations' among them since decision 227, read again from its
  # source, the text it was compiled from, which alone keeps an initial value's spelling; a
  # body of no real tag, or none whose source is held, has none of those.
  defp rewarned(rungs, tags, {reals, source}),
    do: warned(rungs, tags, reals, reparsed_source(reals, source))

  defp reparsed_source(nil, _source), do: nil
  defp reparsed_source(_reals, source) when is_binary(source), do: parsed_source(tokenize(source))
  defp reparsed_source(_reals, _source), do: {:routine, {:rungs, []}}

  defp parsed_source({:ok, tokens, _end_line}), do: parsed_routine(parse(tokens))
  defp parsed_source(_error), do: {:routine, {:rungs, []}}

  defp parsed_routine({:ok, routine}), do: routine
  defp parsed_routine(_error), do: {:routine, {:rungs, []}}

  # Each IR symbol back to its mnemonic.
  @mnemonics Map.new(@instructions, fn {word, {symbol, _signature}} -> {symbol, word} end)
  # The mnemonics in their order, the names an unknown instruction is offered (decision 599).
  @words @instructions |> Map.keys() |> Enum.sort()

  # Decision 644: IEC's coils, and its pulse coils, offered before any other mnemonic.
  @coils ~w(ote otl otu osr osf)
  @coils_first @coils ++ (@words -- @coils)

  # Decision 643: each type's word to the conversions from it, in the table's order, `[]`
  # for a bool's.
  # Decision 686 (RV-36): the words that name a type a conversion may end in, logex's
  # elementary types and the others IEC 61131-3 Ed 3 names in Table 10 and its BCD
  # conversions, which logex lacks.
  @type_names Declarations.type_words() ++
                ~w(time ltime date ldate time_of_day tod ltime_of_day ltod date_and_time dt
                   ldate_and_time ldt char wchar string wstring bcd_byte bcd_word bcd_dword
                   bcd_lword bcd)

  @conversions_from (for %{word: from_word, type: from} <- Declarations.table(), into: %{} do
                       to_each =
                         for %{type: to} <- Declarations.table(),
                             word = Declarations.conversion(from, to),
                             do: word

                       truncated =
                         for to <- Declarations.integers(),
                             from in @reals,
                             do: "#{from}_trunc_#{to}"

                       {from_word, {from_word, to_each ++ truncated}}
                     end)

  # A proper list, each element passing `test`: Enum.all?/2 raises on an improper one.
  defp proper?([], _test), do: true
  defp proper?([element | rest], test), do: test.(element) and proper?(rest, test)
  defp proper?(_not_a_list, _test), do: false

  defp any?(_element), do: true

  # A tag of a type the lowering knows, once each held type is given (M2-5).
  defp typed?({_name, %Tag{type: type}}) when is_elementary(type), do: true
  defp typed?({_name, %Tag{type: {:array, type, _dims}}}) when is_elementary(type), do: true
  defp typed?({_name, %Tag{type: %FbType{}}}), do: true
  # M5-14: an array of instances, its elements' type itself.
  defp typed?({_name, %Tag{type: {:array, %FbType{}, _dims}}}), do: true
  defp typed?(_entry), do: false

  defp ir_rung?({:rung, [_ | _] = elements}), do: proper?(elements, &ir_element?/1)
  defp ir_rung?(_rung), do: false

  defp ir_element?({:branches, [_ | _] = legs}), do: proper?(legs, &ir_leg?/1)

  defp ir_element?({symbol, line, operands}) when is_integer(line) and line > 0,
    do: is_map_key(@mnemonics, symbol) and proper?(operands, &ir_operand?/1)

  defp ir_element?(_element), do: false

  defp ir_leg?([_ | _] = elements), do: proper?(elements, &ir_element?/1)
  defp ir_leg?(_leg), do: false

  defp ir_operand?({:name, line, name}) when is_integer(line) and line > 0, do: is_binary(name)

  defp ir_operand?({:int_lit, line, value}) when is_integer(line) and line > 0,
    do: is_integer(value)

  # Decision 202: a literal keeps its spelling in the IR, by the parse tree's rule.
  defp ir_operand?({:int_lit, line, value, spelling}) when is_integer(line) and line > 0,
    do: is_integer(value) and Parser.spelled?(value, spelling)

  # M5-10: a real literal so, plain or spelled, by the parse tree's rules.
  defp ir_operand?({:real_lit, line, value}) when is_integer(line) and line > 0,
    do: Parser.plain_real?(value)

  defp ir_operand?({:real_lit, line, value, spelling}) when is_integer(line) and line > 0,
    do: is_float(value) and is_binary(spelling) and real_spelling(spelling) != nil

  defp ir_operand?({:member, line, path}) when is_integer(line) and line > 0,
    do: proper?(path, &is_binary/1)

  # M5-14: a member of an element of an array of instances, held in the element.
  defp ir_operand?({:member, line, element, [_ | _] = members})
       when is_integer(line) and line > 0,
       do: element?(element) and proper?(members, &is_binary/1)

  defp ir_operand?({:label, line, name}) when is_integer(line) and line > 0, do: is_binary(name)

  # M5-8: a bit, its container's path, its number, its mask and its name as written, which the rung's lowering
  # again must give exactly (lowers_to_itself?/3).
  defp ir_operand?({:bit, line, path, n, mask, name}) when is_integer(line) and line > 0,
    do: container?(path) and is_integer(n) and n >= 0 and is_integer(mask) and is_binary(name)

  # M5-9: a bit whose number a tag holds, its container's path, the tag, the width and top
  # bit, and its name as written.
  defp ir_operand?({:bit_at, line, path, {:name, at, index}, {width, top}, name})
       when is_integer(line) and line > 0 and is_integer(at) and at > 0,
       do:
         container?(path) and is_binary(index) and is_integer(width) and width > 0 and
           is_integer(top) and is_binary(name)

  # M5-11: an element, its array's name, its subscripts' values and its name as written.
  defp ir_operand?({:element, line, array, index, name}) when is_integer(line) and line > 0,
    do:
      is_binary(array) and index != [] and proper?(index, &(is_integer(&1) and &1 >= 0)) and
        is_binary(name)

  # M5-12: an element some of whose subscripts tags hold, each subscript a literal's value
  # or a tag's operand, its array's dimensions and its name as written, which the rung's
  # lowering again must give exactly (lowers_to_itself?/3).
  defp ir_operand?({:element_at, line, array, index, dims, name})
       when is_integer(line) and line > 0 and is_list(index) and is_list(dims),
       do:
         is_binary(array) and is_binary(name) and proper?(dims, &(is_integer(&1) and &1 > 0)) and
           length(index) == length(dims) and proper?(index, &subscript?/1)

  defp ir_operand?(_operand), do: false

  defp subscript?({:name, line, name}) when is_integer(line) and line > 0, do: is_binary(name)
  defp subscript?(n), do: is_integer(n) and n >= 0

  # A bit's container: a tag's or a member's path, or since decision 221 an element, and
  # since M5-12 one a tag subscripts.
  defp container?({:element, _, _, _, _} = element), do: ir_operand?(element)
  defp container?({:element_at, _, _, _, _, _} = element), do: ir_operand?(element)
  # M5-14: and a member of an element of an array of instances.
  defp container?({:member, _, _, _} = member), do: ir_operand?(member)
  defp container?(path), do: proper?(path, &is_binary/1) and path != []

  defp element?({:element, _, _, _, _} = element), do: ir_operand?(element)
  defp element?({:element_at, _, _, _, _, _} = element), do: ir_operand?(element)
  defp element?(_other), do: false

  # A rung back to the elements its text parses to, lowered again: the same IR, and no
  # diagnostic.
  # A rung that is a label alone lowers to itself and a mark (decision 367): a body holds
  # one only where a `jmp` of its rungs names its label, as a compile takes it (landings/2).
  defp lowers_to_itself?({:rung, elements} = rung, known, named),
    do:
      itself?(lower_rung({:rung, Enum.flat_map(elements, &unlowered/1)}, [], known), rung, named)

  defp itself?({rung, []}, rung, _named), do: true

  defp itself?({rung, [{:lone_label, _line, name}]}, rung, named) when is_map_key(named, name),
    do: true

  defp itself?(_lowered, _rung, _named), do: false

  defp unlowered({:branches, legs}),
    do: [{:branches, Enum.map(legs, &Enum.flat_map(&1, fn e -> unlowered(e) end))}]

  defp unlowered({symbol, line, operands}),
    do: [{:name, line, Map.fetch!(@mnemonics, symbol)} | Enum.map(operands, &unlowered_operand/1)]

  defp unlowered_operand({:member, line, path}), do: {:name, line, Enum.join(path, ".")}

  defp unlowered_operand({:member, line, element, members}),
    do: {:name, line, Enum.join([elem(element, tuple_size(element) - 1) | members], ".")}

  defp unlowered_operand({:label, line, name}), do: {:name, line, name}

  defp unlowered_operand({:bit, line, _path, _n, _mask, name}), do: {:name, line, name}
  defp unlowered_operand({:bit_at, line, _path, _index, _width, name}), do: {:name, line, name}
  defp unlowered_operand({:element, line, _array, _index, name}), do: {:name, line, name}

  defp unlowered_operand({:element_at, line, _array, _index, _dims, name}),
    do: {:name, line, name}

  # M5-10's review: a real literal back to the leaf its spelling lexes to, its slot's
  # rounding undone, so that lowering it again must give the very value its slot computes
  # in and no other.
  defp unlowered_operand({:real_lit, line, _value, spelling}),
    do: real_leaf(real_spelling(spelling), line)

  defp unlowered_operand(operand), do: operand

  defp real_spelling(spelling), do: real_token(Logex.Lexer.tokenize(spelling))

  defp real_token({:ok, [{:real_lit, _at, _value} = token], _end}), do: token
  defp real_token({:ok, [{:real_lit, _at, _value, _spelling} = token], _end}), do: token
  defp real_token(_other), do: nil

  defp real_leaf({:real_lit, _at, value}, line), do: {:real_lit, line, value}
  defp real_leaf({:real_lit, _at, value, spelling}, line), do: {:real_lit, line, value, spelling}

  # A timer's preset is the compiler's to give, from the `ton` that runs it.
  defp unpreset(tags),
    do:
      Map.new(tags, fn
        {name, %Tag{type: %FbType{}} = tag} -> {name, %{tag | initial: nil}}
        {name, %Tag{type: {:array, %FbType{}, _}} = tag} -> {name, %{tag | initial: nil}}
        entry -> entry
      end)

  # Each rung on one line, every operand on its instruction's, after the last; and every
  # declaration on a line of its own, before the first. The sorted declaration lines rising
  # refuses two on one line.
  defp lines?(rungs, tags) do
    lines = Enum.map(rungs, &rung_lines/1)
    declared = for {_, %Tag{line: line}} <- tags, line != nil, do: line

    Enum.all?(lines, &match?([_], &1)) and rising?(Enum.sort(declared) ++ Enum.map(lines, &hd/1))
  end

  defp rung_lines({:rung, _elements} = rung),
    do: [rung] |> Walk.instructions() |> Enum.flat_map(&lines_of/1) |> Enum.uniq()

  defp lines_of({_symbol, line, operands}), do: [line | Enum.map(operands, &elem(&1, 1))]

  defp rising?([one, two | rest]), do: one < two and rising?([two | rest])
  defp rising?(_short), do: true

  defp fileless(%Diagnostic{} = warning), do: %{warning | file: nil}
  defp fileless(other), do: other

  # ---- M2-5: a function block's file, and the blocks a compile is given ------------------

  # A file is a function block when its first rung is `function_block <name>`, and a
  # program otherwise (decision 4). The line comes off before the declarations, as they do
  # before the rungs. `{kind, rungs, diagnostics}`, the kind `:program` or `{:block, name}`.
  defp file_kind([{:rung, [{:name, line, word} | rest]} | rungs] = all),
    do: heads(String.downcase(word) == "function_block", rest, line, rungs, all)

  defp file_kind(rungs), do: {:program, rungs, []}

  defp heads(false, _rest, _line, _rungs, all), do: {:program, all, []}
  defp heads(true, [{:name, _, name}], line, rungs, _all), do: block_named(name, line, rungs)

  defp heads(true, _rest, line, rungs, _all),
    do:
      {{:block, nil}, rungs,
       [diagnostic(line, "`function_block` takes the block's name, as in `function_block seal`")]}

  # A block's name is spelled in the files that use it, `var s1 seal`, so it is a name, and
  # no word that is reserved: `var s1 move` would read as a mnemonic.
  defp block_named(name, line, rungs),
    do: {{:block, name}, rungs, block_name(Declarations.name?(name), name, line)}

  defp block_name(false, name, line),
    do: [
      diagnostic(
        line,
        "`#{name}` cannot name a function block: a name is a letter or `_`, " <>
          "then letters, digits or `_`"
      )
    ]

  defp block_name(true, name, line), do: reserved_block(Declarations.reserved(name), name, line)

  # docs/organisation.md §4.8: the word that heads a block's file is reserved in one, so it
  # names no block, which would be spelled as a type word in a block's file.
  defp reserved_block(nil, name, line),
    do: header_word(String.downcase(name) in Declarations.kinds(), name, line)

  defp reserved_block(reserved, name, line),
    do: [
      diagnostic(line, "`#{name}` is #{reserved_as(reserved)} and cannot name a function block")
    ]

  defp header_word(false, _name, _line), do: []

  defp header_word(true, name, line),
    do: [diagnostic(line, "`#{name}` is a keyword and cannot name a function block")]

  # docs/organisation.md §4.8: `function_block` is reserved in a block's file only. A tag
  # declared from Elixir, which no line can cite, is refused as a host mistake.
  defp header_tags({:block, _name}, tags),
    do:
      for(
        {name, %Tag{line: line}} <- tags,
        String.downcase(name) in Declarations.kinds(),
        do: header_tag(line, name)
      )

  defp header_tags(:program, _tags), do: []

  defp header_tag(nil, name),
    do:
      raise(
        ArgumentError,
        "`#{name}` heads a function block's file and cannot name a tag in one"
      )

  defp header_tag(line, name),
    do: diagnostic(line, "`#{name}` heads a function block's file and cannot name a tag in one")

  # M2-4: a block's file refuses `var_external`, though IEC allows it (docs/naming.md,
  # `var_external`), deliberately and reversibly: a block's body runs over its instance's
  # own state, which holds no global, so a block takes a global through a var_input its
  # `cal` fills. Refused before the block's type is built, whose members are its var_inputs,
  # var_outputs and vars (Logex.FbType.of/1). A tag declared from Elixir, which no line can
  # cite, is refused as a host mistake, as header_tags/2's is.
  #
  # M5-11 (decision 706): nor does it take an array var_input or var_output, which is one
  # value its `cal` fills with one operand, so an array is a block's own `var`: a `cal`
  # operand that is an array whole, and its copy, wait with whole-array copy (§4.12,
  # "Deferred"). Read in the same pass over the block's tags, its filter a comparison.
  defp externals({:block, _name}, tags),
    do:
      for(
        {name, %Tag{section: section, type: type, line: line}} <- tags,
        section == :var_external or
          (is_array(type) and (section == :var_input or section == :var_output)),
        do: block_section(section, line, name)
      )

  defp externals(:program, _tags), do: []

  defp block_section(:var_external, line, name), do: external(line, name)
  defp block_section(section, line, name), do: array_formal(line, name, section)

  defp external(nil, name), do: raise(ArgumentError, external_message(name))
  defp external(line, name), do: diagnostic(line, external_message(name))

  defp external_message(name),
    do:
      "`#{name}` cannot be a var_external in a function block's file: a block reaches no " <>
        "global of a configuration, so it takes one through a var_input, which the `cal` " <>
        "that runs it fills"

  # A tag declared from Elixir is refused as a host mistake, as an external's is.
  defp array_formal(nil, name, section),
    do: raise(ArgumentError, array_formal_message(name, section))

  defp array_formal(line, name, section),
    do: diagnostic(line, array_formal_message(name, section))

  defp array_formal_message(name, section),
    do:
      "`#{name}` cannot be an array #{section} of a function block: a `cal` fills each " <>
        "var_input and var_output with one value, so an array is the block's own `var`"

  # Recursion through a tag declared from Elixir, which no line can cite: a host mistake.
  # A type holds every type below it in its one table (decision 53), so whether it holds
  # the block being compiled, at any depth, is one lookup.
  defp holds_itself!({:block, name}, declared) when is_binary(name),
    do: Enum.each(declared, &itself!(&1, name))

  defp holds_itself!(_kind, _declared), do: :ok

  defp itself!(%Tag{name: tag, type: %FbType{} = type}, name),
    do: held_by!(holds?(type, name), tag, name)

  defp itself!(%Tag{name: tag, type: {:array, %FbType{} = type, _dims}}, name),
    do: held_by!(holds?(type, name), tag, name)

  defp itself!(_tag, _name), do: :ok

  defp held_by!(true, tag, name),
    do:
      raise(
        ArgumentError,
        "`#{tag}` holds an instance of `#{name}`, the function block being compiled: " <>
          "a function block never holds an instance of itself, at any depth"
      )

  defp held_by!(false, _tag, _name), do: :ok

  # Whether `type` is, or holds at any depth, a type named `name`.
  defp holds?(%FbType{name: name}, name), do: true
  defp holds?(%FbType{body: %Program{blocks: blocks}}, name), do: is_map_key(blocks, name)
  defp holds?(%FbType{body: nil}, _name), do: false

  # One mistake, one message: a declaration refused for its type word, one no compile knows
  # or one that would hold the block being compiled, declares nothing, and its uses are
  # excused rather than each reported as undeclared (Logex.Declarations.split/3), so a
  # misspelled block name gives one message (M2-5).
  defp excused?({:undeclared, _line, name, _slot}, untyped), do: MapSet.member?(untyped, name)
  defp excused?(_diagnostic, _untyped), do: false

  # The blocks a compile is given: a proper list of user types, each one Logex.compile/2
  # gave, and no two of one name, each type their tables share checked once
  # (Logex.FbType.check/2). A host mistake otherwise. `{library, held, checked}`: the types
  # by name, for the declaration lines; every block they are or hold at any depth by name,
  # in its held form, the one version of each, which the tags declared from Elixir are then
  # checked against, and from which a compiled program or body takes its table; and what
  # the check compiled again, so that the tags declared from Elixir compile again no type
  # it did (Logex.Declarations.split/4).
  defp library!(types) when is_list(types), do: listed!(proper?(types, &any?/1), types)
  defp library!(types), do: raise(ArgumentError, unlisted(types))

  defp listed!(true, types) do
    {library, checked} =
      Enum.reduce(types, {%{}, %{}}, fn type, {library, checked} ->
        given!(FbType.check(type, checked), type, library)
      end)

    seen = Map.new(library, fn {name, type} -> {name, FbType.held(type)} end)

    {held, _walked, :types} =
      Enum.reduce(Map.values(library), {seen, %{}, :types}, &one_version!/2)

    {library, held, checked}
  end

  defp listed!(false, types), do: raise(ArgumentError, unlisted(types))

  # Decision 515 (c), RV-24: the refusal raised where it is meant, each clause its own
  # raise, so that no call reaches a clause only to raise (Dialyzer's "will never
  # return").
  defp unlisted(types),
    do:
      "types must be a list of function block types from Logex.compile/2, got: " <>
        Logex.Lexer.inspected(types)

  defp given!({:ok, checked}, %FbType{name: name} = type, library)
       when not is_map_key(library, name),
       do: {Map.put(library, name, type), checked}

  defp given!({:ok, _checked}, %FbType{name: name}, _library),
    do:
      raise(ArgumentError, "types holds two function blocks named `#{name}`: one name, one type")

  defp given!(:error, type, _library),
    do:
      raise(
        ArgumentError,
        "types must be function block types from Logex.compile/2, got: #{Logex.Lexer.inspected(type)}"
      )

  # Decision 371: the loader's own types, the library and the one version of each name as
  # listed!/1 builds them, with no check of any against its text, and nothing checked:
  # the loader's list is the blocks this load compiled, a proper list of user block types
  # of distinct names, each as Logex.compile/2 gives it, handed here by own_compiled/2
  # alone (decision 432).
  defp loaded_list(types) do
    library = Map.new(types, &{&1.name, &1})
    seen = Map.new(library, fn {name, type} -> {name, FbType.held(type)} end)

    {held, _walked, :types} =
      Enum.reduce(Map.values(library), {seen, %{}, :types}, &one_version!/2)

    {library, held, %{}}
  end

  # Since M5-14 an array of instances' elements' type too.
  defp blocks(tags),
    do:
      for(
        {_, %Tag{type: type}} <- tags,
        block = block_in(type),
        block != nil,
        do: block
      )

  defp block_in(%FbType{body: %Program{}} = type), do: type
  defp block_in({:array, %FbType{body: %Program{}} = block, _dims}), do: block
  defp block_in(_other), do: nil

  # Every block a given type holds, at any depth, is the one given under its name where one
  # is, and one version with every other of its name: a program holds one type of each
  # name, in its one table (decision 53), which the edit's rules (Logex.Edit) and the
  # runtime's lookups by name rely on. A type and each type its table holds are compared in
  # their held forms, one name at a time, and a type walked once is not walked again,
  # however many tags hold it. `from` says where the types walked came from, `:types` or
  # `:tags`, for the message.
  defp one_version!(%FbType{name: name} = type, {_seen, walked, _from} = acc)
       when is_map_key(walked, name) and :erlang.map_get(name, walked) === type,
       do: acc

  defp one_version!(
         %FbType{name: name, body: %Program{blocks: blocks}} = type,
         {seen, walked, from}
       ),
       do:
         Enum.reduce(
           [FbType.held(type) | Map.values(blocks)],
           {seen, Map.put(walked, name, type), from},
           &held_version!/2
         )

  defp held_version!(%FbType{name: name} = type, {seen, walked, from})
       when is_map_key(seen, name),
       do: {versions!(FbType.same?(Map.fetch!(seen, name), type), name, seen, from), walked, from}

  defp held_version!(%FbType{name: name} = type, {seen, walked, from}),
    do: {Map.put(seen, name, type), walked, from}

  defp versions!(true, _name, seen, _from), do: seen

  # The tags are walked after the types, so a second version found there is in a tag
  # declared from Elixir: a tag a declaration line declares has a type given.
  defp versions!(false, name, _seen, :tags),
    do:
      raise(
        ArgumentError,
        "a tag declared from Elixir holds a function block named `#{name}` other than the " <>
          "one of that name in the types given or in another tag: give every instance of a " <>
          "block the same version, compiled against the same types"
      )

  defp versions!(false, name, _seen, :types),
    do:
      raise(
        ArgumentError,
        "types holds two different function blocks named `#{name}`, one inside another type " <>
          "given: compile each block against the same types"
      )

  # Recursion (Ed 2 §2.5; docs/organisation.md §4.3). In a block's own file, its own name,
  # and every type given that holds an instance of a type of that name at any depth, is
  # marked `{:recursive, chain}`, and a declaration of one is refused at its line. Each type
  # is searched once, however many hold it, so the marking is linear in the types.
  defp marked(:program, library, _held), do: library

  defp marked({:block, name}, library, held) do
    {chains, _seen} =
      Enum.reduce(library, {%{}, %{}}, fn {_, t}, acc -> chain(t, name, held, acc) end)

    marks =
      for {held, [_ | _] = chain} <- chains, into: %{}, do: {held, {:recursive, [name | chain]}}

    library |> Map.merge(marks) |> Map.put(name, {:recursive, [name, name]})
  end

  # The chain from `type` down to a type named `name`, `[type.name, …, name]`, or nil.
  defp chain(%FbType{name: name}, name, _held, {chains, seen}),
    do: {Map.put(chains, name, [name]), Map.put(seen, name, true)}

  defp chain(%FbType{name: own} = type, name, held, {chains, seen})
       when not is_map_key(seen, own) do
    inner = nested(type, held)

    {chains, seen} =
      Enum.reduce(inner, {chains, Map.put(seen, own, true)}, &chain(&1, name, held, &2))

    {Map.put(chains, own, down(own, Enum.find_value(inner, &Map.get(chains, &1.name)))), seen}
  end

  defp chain(_seen, _name, _held, acc), do: acc

  # The user block types a type's instances are of, each once, by name, from the one
  # version of each the compile holds (decision 53).
  defp nested(%FbType{body: %Program{tags: tags}}, held),
    do:
      Map.values(
        for {_, %Tag{type: type}} <- tags,
            name = held_name(type),
            name != nil,
            into: %{},
            do: {name, held[name]}
      )

  defp nested(%FbType{body: nil}, _held), do: []

  # The name of the user block type a tag's instance, or since M5-14 each element of its
  # array of instances, is of, as a compiled body's table names it, or nil for none.
  defp held_name({:block, name}), do: name
  defp held_name({:array, {:block, name}, _dims}), do: name
  defp held_name(_other), do: nil

  defp down(_held, nil), do: nil
  defp down(held, chain), do: [held | chain]

  # M1-6: one `ons` uses a storage bit. A second `ons` on one bit is an error at its own
  # line, citing the first: the false one clears the bit every scan, so the true one fires
  # on every scan its rung is true, and no arrangement of two works. Any other writer of
  # the bit is only a warning (Logex.Warnings), since it may be a deliberate re-arm. An
  # `ons` on anything but a declared bool was reported already and is passed over. One walk
  # in rung order, so it stays linear.
  #
  # M3-4: so for every one-shot, the pulse coils `osr` and `osf` beside `ons`
  # (Logex.Walk.one_shots/0), whose storage bit is under every rule an `ons` bit has
  # (decision 80): one one-shot of any of the three to a bit. A coil's pulse bit is its
  # second operand, which must be another tag than its storage bit (decision 101).
  @one_shots Walk.one_shots()

  defp shared_bits(instructions, tags) do
    {_first, diagnostics} = Enum.reduce(instructions, {%{}, []}, &shared_bit(&1, &2, tags))

    Enum.reverse(diagnostics)
  end

  defp shared_bit({symbol, line, [{:name, _, bit} | pulse]}, {first, _} = acc, tags)
       when symbol in @one_shots do
    tag = Map.get(tags, bit)
    coil = {bit, line, symbol, bit}
    {first, diagnostics} = storage_bit(Map.fetch(first, bit), tag, coil, acc)
    {first, own_pulse(Enum.map(pulse, &Walk.bit_name/1), tag, coil, diagnostics)}
  end

  # M5-8 (decision 155): a one-shot's storage bit may be a bit of a tag, `status.3`, named
  # by its path, under every rule a bool storage bit has; a bit of a member, as a member,
  # is the instance's, and is refused. A bit is keyed by its number's value and quoted as
  # written, `status.03`.
  defp shared_bit(
         {symbol, line, [{:bit, _, [_], _, _, written} = bit | pulse]},
         acc,
         _tags
       )
       when symbol in @one_shots,
       do: bit_storage(bit, {line, symbol, written}, pulse, acc)

  # Decision 221: so may a bit of an element, `faults[2].3`, its number literal, named by
  # its element's subscripts' values and its number's, `faults[2].3`.
  defp shared_bit(
         {symbol, line, [{:bit, _, {:element, _, _, _, _}, _, _, written} = bit | pulse]},
         acc,
         _tags
       )
       when symbol in @one_shots,
       do: bit_storage(bit, {line, symbol, written}, pulse, acc)

  # M5-11 (decision 154): a storage bit may be an element of a bool array, `edge[2]`, its
  # subscripts literal, named by its subscripts' values, `edge[2]`, under every rule a bool
  # storage bit has, and so may a pulse coil's pulse bit.
  defp shared_bit(
         {symbol, line, [{:element, _, array, _, written} = element | pulse]},
         {first, _} = acc,
         tags
       )
       when symbol in @one_shots do
    name = Walk.bit_name(element)
    tag = %Tag{name: name, type: element_type(Map.get(tags, array)), section: :var}
    coil = {name, line, symbol, written}
    {first, diagnostics} = storage_bit(Map.fetch(first, name), tag, coil, acc)
    {first, own_pulse(Enum.map(pulse, &Walk.bit_name/1), tag, coil, diagnostics)}
  end

  # M5-9 (decisions 154 and 160): a storage bit is named by its path, which a bit whose
  # number a tag holds has none of: the bit it names moves as the tag does, so no rule of
  # one one-shot to a bit could hold, nor an edit's block list name it.
  defp shared_bit(
         {symbol, line, [{:bit_at, _, _, {:name, _, index}, _, written} | _]},
         {first, d},
         _tags
       )
       when symbol in @one_shots,
       do: {first, [diagnostic(line, numbered_storage(symbol, written, index)) | d]}

  # M5-12 (decisions 152 and 154): so is an element a tag subscripts, `edge[slot]`, and a
  # bit of one, `faults[i].3`: the element it names moves as the tag does.
  defp shared_bit(
         {symbol, line, [{:element_at, _, _, index, _, written} | _]},
         {first, d},
         _tags
       )
       when symbol in @one_shots,
       do: {first, [diagnostic(line, subscripted_storage(symbol, written, index)) | d]}

  defp shared_bit(
         {symbol, line, [{:bit, _, {:element_at, _, _, index, _, _}, _, _, written} | _]},
         {first, d},
         _tags
       )
       when symbol in @one_shots,
       do: {first, [diagnostic(line, subscripted_storage(symbol, written, index)) | d]}

  defp shared_bit(
         {symbol, line, [{:bit, _, [instance, member], _, _, bit} | _]},
         {first, d},
         tags
       )
       when symbol in @one_shots,
       do:
         {first, member_bits(Map.get(tags, instance), {line, symbol}, {instance, member, bit}, d)}

  # RV-2 (M1): so for a bit of a member of an element of an array of instances,
  # `cl[1].pv.3` or `cl[i].pv.3`, in its scalar twin's words: the member is its element's
  # instance's, which reads it, and the bit escaped every one-shot rule until then.
  defp shared_bit(
         {symbol, line, [{:bit, _, {:member, _, element, [member]}, _, _, bit} | _]},
         {first, d},
         tags
       )
       when symbol in @one_shots do
    instance = element_name(element)
    of = of_instances(Map.get(tags, elem(element, 2)), instance)
    {first, member_bits(of, {line, symbol}, {instance, member, bit}, d)}
  end

  # M3-1: a counter's `r` and `ld` are the first bool members logic may write, and neither
  # is a storage bit: the counter reads it as its input, and an online edit's block list
  # names a storage bit as a tag of the routine (decision 21).
  # A member logic may not write, or that is no bool, was reported already.
  defp shared_bit({symbol, line, [{:member, _, [instance, member]} | _]}, acc, tags)
       when symbol in @one_shots,
       do:
         member_bit(
           writable?(Map.get(tags, instance), member),
           {line, symbol, instance, member},
           acc
         )

  # M5-14 (decision 154): so for a member of an element of an array of counters,
  # `lane_c[1].r`, as for a member of a counter.
  defp shared_bit({symbol, line, [{:member, _, element, [member]} | _]}, acc, tags)
       when symbol in @one_shots,
       do:
         member_bit(
           writable?(
             of_instances(Map.get(tags, elem(element, 2)), element_name(element)),
             member
           ),
           {line, symbol, element_name(element), member},
           acc
         )

  defp shared_bit(_instruction, acc, _tags), do: acc

  defp element_name(element), do: elem(element, tuple_size(element) - 1)

  defp bit_storage(bit, {line, symbol, written}, pulse, {first, _} = acc) do
    name = Walk.bit_name(bit)
    tag = %Tag{name: name, type: :bool, section: :var}
    coil = {name, line, symbol, written}
    {first, diagnostics} = storage_bit(Map.fetch(first, name), tag, coil, acc)
    {first, own_pulse(Enum.map(pulse, &Walk.bit_name/1), tag, coil, diagnostics)}
  end

  # M3-4 (decision 101): a coil's pulse bit is not its storage bit. Each run writes both, the
  # pulse and then the power received, so one tag would hold only the power and never pulse.
  # A storage bit that is no declared bool was reported already.
  defp own_pulse([bit], %Tag{type: :bool}, {bit, line, symbol, written}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{written}` is both the storage bit and the pulse bit of this `#{symbol}`: its pulse " <>
          "bit is another tag, which it sets for one scan on an edge"
      )
      | diagnostics
    ]

  # M5-9 (decisions 154 and 160): so for a pulse coil's pulse bit.
  defp own_pulse(
         [{:bit_at, _, _, {:name, _, index}, _, written}],
         _tag,
         {_bit, line, symbol, _storage},
         diagnostics
       ),
       do: [diagnostic(line, numbered_pulse(symbol, written, index)) | diagnostics]

  # M5-12 (decision 154): so for a pulse bit an element a tag subscripts holds.
  defp own_pulse(
         [{:element_at, _, _, index, _, written}],
         _tag,
         {_bit, line, symbol, _storage},
         diagnostics
       ),
       do: [diagnostic(line, subscripted_pulse(symbol, written, index)) | diagnostics]

  defp own_pulse(
         [{:bit, _, {:element_at, _, _, index, _, _}, _, _, written}],
         _tag,
         {_bit, line, symbol, _storage},
         diagnostics
       ),
       do: [diagnostic(line, subscripted_pulse(symbol, written, index)) | diagnostics]

  # RV-2 (M2): so for a pulse bit in a member of an element a tag subscripts, `ta[i].r`,
  # and in a bit of one, `ta[i].pv.3`: the member moves as the tag does, and a pulse left
  # in the element it moved from stays there.
  defp own_pulse(
         [{:member, _, {:element_at, _, _, index, _, element}, members}],
         _tag,
         {_bit, line, symbol, _storage},
         diagnostics
       ),
       do: [
         diagnostic(line, subscripted_pulse(symbol, Enum.join([element | members], "."), index))
         | diagnostics
       ]

  defp own_pulse(
         [{:bit, _, {:member, _, {:element_at, _, _, index, _, _}, _}, _, _, written}],
         _tag,
         {_bit, line, symbol, _storage},
         diagnostics
       ),
       do: [diagnostic(line, subscripted_pulse(symbol, written, index)) | diagnostics]

  defp own_pulse(_pulse, _tag, _coil, diagnostics), do: diagnostics

  # M5-14 (decision 154): the instruction that runs an element of an array of instances
  # takes it by literal subscripts.
  defp subscripted_instance(word, written) do
    {_array, subscripts} = Logex.Name.element(written)

    index =
      for text <- subscripts, {:tag, _} <- [Logex.Name.subscript(text)], do: {:name, 0, text}

    "`#{word}` runs `#{written}`, whose #{held_subscripts(index)}: an instruction that runs " <>
      "an instance takes an element of an array of instances by literal subscripts, as in " <>
      "`#{word} #{subscripted_example(written)}`, so that each element is one instance, " <>
      "run by one instruction whatever the program does"
  end

  defp subscripted_storage(symbol, written, index),
    do:
      "`#{symbol}` keeps its storage bit in `#{written}`, whose #{held_subscripts(index)}: " <>
        "a one-shot's storage bit is a bool, a bit with a literal number or an element with " <>
        "literal subscripts, as in `#{subscripted_example(written)}`, so that it is one bit " <>
        "whatever the program does"

  defp subscripted_pulse(symbol, written, index),
    do:
      "`#{symbol}` sets its pulse bit in `#{written}`, whose #{held_subscripts(index)}: a " <>
        "pulse coil's pulse bit is a bool, a bit with a literal number or an element with " <>
        "literal subscripts, as in `#{subscripted_example(written)}`, so that it is one bit " <>
        "whatever the program does"

  defp held_subscripts(index), do: held_by_tags(for({:name, _, text} <- index, do: "`#{text}`"))

  defp held_by_tags([one]), do: "subscript #{one} holds"
  defp held_by_tags(many), do: "subscripts #{Enum.join(many, " and ")} hold"

  # `edge[slot]` as `edge[0]`, `grid[r,2].3` as `grid[0,2].3`: each tag's name a 0.
  defp subscripted_example(written) do
    {element, rest} = split_element(:binary.split(written, "]"))
    {array, subscripts} = Logex.Name.element(element <> "]")

    zeroed =
      for text <- subscripts, do: zero_tag(Logex.Name.subscript(text), text)

    "#{array}[#{Enum.join(zeroed, ",")}]#{rest}"
  end

  defp split_element([element, rest]), do: {element, rest}

  defp zero_tag({:tag, _name}, _text), do: "0"
  defp zero_tag({:literal, _n}, text), do: text

  defp numbered_storage(symbol, written, index),
    do:
      "`#{symbol}` keeps its storage bit in `#{written}`, whose number `#{index}` holds: " <>
        "a one-shot's storage bit is a bool or a bit with a literal number, as in " <>
        "`#{numbered_example(written)}`, so that it is one bit whatever the program does"

  defp numbered_pulse(symbol, written, index),
    do:
      "`#{symbol}` sets its pulse bit in `#{written}`, whose number `#{index}` holds: a " <>
        "pulse coil's pulse bit is a bool or a bit with a literal number, as in " <>
        "`#{numbered_example(written)}`, so that it is one bit whatever the program does"

  defp numbered_example(written), do: hd(String.split(written, ".[")) <> ".0"

  defp element_type(%Tag{type: {:array, type, _dims}}), do: type
  defp element_type(_no_array), do: nil

  defp writable?(%Tag{type: %FbType{} = type}, member),
    do: match?({:ok, %Member{write: true, type: :bool}}, FbType.member(type, member))

  defp writable?(_tag, _member), do: false

  defp member_bit(true, {line, symbol, instance, member}, {first, diagnostics}),
    do:
      {first,
       [
         diagnostic(
           line,
           "`#{symbol}` keeps its storage bit in #{Declarations.a_type(:bool)} of its own, not in " <>
             "`#{instance}.#{member}`, a member of `#{instance}`, which its instance reads"
         )
         | diagnostics
       ]}

  defp member_bit(false, _one_shot, acc), do: acc

  # A bit of a member logic may write, a timer's `.pre`, is the instance's to keep; one it
  # may not write, or of a member that has no such bit, was reported already.
  defp member_bits(%Tag{type: %FbType{} = type}, at, {instance, member, n}, diagnostics),
    do: member_bits_of(FbType.member(type, member), at, {instance, member, n}, diagnostics)

  defp member_bits(_not_an_instance, _at, _bit, diagnostics), do: diagnostics

  defp member_bits_of({:ok, %Member{write: true}}, {line, symbol}, {instance, _member, bit}, d),
    do: [
      diagnostic(
        line,
        "`#{symbol}` keeps its storage bit in #{Declarations.a_type(:bool)} or a bit of a tag " <>
          "of its own, not in `#{bit}`, a bit of a member of `#{instance}`, " <>
          "which its instance reads"
      )
      | d
    ]

  defp member_bits_of(_unwritable, _at, _bit, diagnostics), do: diagnostics

  defp storage_bit(
         :error,
         %Tag{type: :bool},
         {bit, line, symbol, _written},
         {first, diagnostics}
       ),
       do: {Map.put(first, bit, {line, symbol}), diagnostics}

  defp storage_bit(
         {:ok, {first_line, other}},
         %Tag{},
         {_bit, line, symbol, written},
         {first, diagnostics}
       ) do
    message =
      "`#{written}` is already the storage bit of the `#{other}` #{where(first_line, line)}: " <>
        "each #{one_shot(other, symbol)} needs a storage bit of its own"

    {first, [diagnostic(line, message) | diagnostics]}
  end

  defp storage_bit(:error, _not_a_bool, _one_shot, acc), do: acc

  # In the words of the two one-shots, one mnemonic where they are one.
  defp one_shot(symbol, symbol), do: "`#{symbol}`"
  defp one_shot(_first, _second), do: "`ons`, `osr` or `osf`"

  # M1-6: one `ton` runs a timer, and the number on it is the timer's preset, its `.pre`
  # when an instance starts or restarts, which logic may then change (decision 4). So the
  # compiled tag carries it, as the initial value of its preset member, the one its type
  # names (Logex.FbType.rules/1, M3-1). A second instruction of one mnemonic on one
  # instance is an error at its own line, citing the first, as a second `ons` on a storage
  # bit is: two would give it two presets, and a false one resets a timer under a true one
  # every scan. One walk in rung order, so it stays linear.
  #
  # M3-1: a `ctud` is run by a `ctu` and a `ctd` (decision 85), so the rule is one
  # instruction of each mnemonic an instance, and the two must give it one preset: the
  # second to run it is an error at its own line where its preset differs from the first's,
  # which starts the instance.
  defp presets(instructions, tags) do
    {_run, first, diagnostics} =
      instructions
      |> Enum.flat_map(&run/1)
      |> Enum.reduce({%{}, %{}, []}, &preset(&1, &2, tags))

    {Enum.reduce(first, tags, fn {instance, {_line, symbol, pre}}, tags ->
       starts(tags, instance, symbol, pre)
     end), Enum.reverse(diagnostics)}
  end

  # The instructions that run a built-in instance, `ton` among them (Logex.FbType.rules/1).
  @runners FbType.runners()

  # Every instruction that names an instance runs it, whatever its preset: `ton t1 sp` and
  # a second `ton t1 5000` are two mistakes. A preset that is not a literal was reported
  # already, and a program with a diagnostic never runs, so its nil is never a `.pre`.
  defp run({symbol, line, [{:name, _, instance} | preset]}) when symbol in @runners,
    do: [{instance, line, symbol, preset_of(preset)}]

  # M5-14 (decision 154): an element of an array of instances is an instance of its own, by
  # its path, `lane_t[2]`, under every rule an instance's: one instruction of each mnemonic,
  # a ctud's two agreeing on its preset, and its preset given it.
  defp run({symbol, line, [{:element, _, _array, _index, instance} | preset]})
       when symbol in @runners,
       do: [{instance, line, symbol, preset_of(preset)}]

  defp run(_instruction), do: []

  defp preset_of([{:int_lit, _, preset}]), do: preset
  defp preset_of([{:int_lit, _, preset, _spelling}]), do: preset
  defp preset_of(_reported), do: nil

  # An element's tag is its array's, as an instance of its elements' type, told by the
  # name's last byte, which the clause's guard reads, so an instance's costs what it did.
  defp preset({instance, _line, symbol, _pre} = runs, {run, first, diagnostics}, tags)
       when binary_part(instance, byte_size(instance) - 1, 1) == "]",
       do:
         run_by(
           Map.fetch(run, {instance, symbol}),
           instance_element(tags, instance),
           runs,
           {run, first, diagnostics}
         )

  defp preset({instance, _line, symbol, _pre} = runs, {run, first, diagnostics}, tags),
    do:
      run_by(
        Map.fetch(run, {instance, symbol}),
        Map.get(tags, instance),
        runs,
        {run, first, diagnostics}
      )

  # M5-14: an element of an array of instances, `lane_t[2]`, as a tag of its elements' type
  # under its own name; nil where its array is none.
  defp instance_element(tags, name) do
    {array, _subscripts} = Logex.Name.element(name)
    of_instances(Map.get(tags, array), name)
  end

  defp of_instances(%Tag{type: {:array, %FbType{} = type, _dims}} = tag, name),
    do: %{tag | name: name, type: type}

  defp of_instances(_no_array, _name), do: nil

  defp run_by(:error, %Tag{type: %FbType{} = type}, {instance, line, symbol, pre}, acc) do
    {run, first, diagnostics} = acc
    run = Map.put(run, {instance, symbol}, line)

    agreed(
      Map.fetch(first, instance),
      {instance, line, symbol, pre},
      type,
      {run, Map.put_new(first, instance, {line, symbol, pre}), diagnostics}
    )
  end

  defp run_by({:ok, first_line}, %Tag{}, {instance, line, symbol, _pre}, acc) do
    {run, first, diagnostics} = acc

    message =
      "`#{instance}` is already run by the `#{symbol}` #{where(first_line, line)}: " <>
        "one `#{symbol}` runs #{a_runs(symbol)}"

    {run, first, [diagnostic(line, message) | diagnostics]}
  end

  defp run_by(:error, _not_an_instance, _run, acc), do: acc

  # The second instruction to run an instance, of the other mnemonic, gives the preset the
  # first gave. A preset that is no literal was reported already.
  defp agreed({:ok, {first_line, other, pre}}, {instance, line, symbol, given}, type, acc)
       when pre != given and is_integer(pre) and is_integer(given) do
    {run, first, diagnostics} = acc

    message =
      "`#{instance}` already has the preset #{pre} from the `#{other}` " <>
        "#{where(first_line, line)}: the `ctu` and the `ctd` of " <>
        "#{Declarations.a_or_an(ctud_of(type))} give it one preset, " <>
        "so this `#{symbol}` takes #{pre} too"

    {run, first, [diagnostic(line, message) | diagnostics]}
  end

  defp agreed(_first, _runs, _type, acc), do: acc

  # The up-down counter a counter's two sides make, by its own word since M5-5's review,
  # a `ctud_int`'s own and a `ctu_int`'s `ctud_int`, as a counter of the other kind is told
  # to declare; any other type, which its own diagnostic refuses, a plain `ctud`.
  defp ctud_of(%FbType{name: name} = type), do: ctud_word(FbType.family(type), name)

  defp ctud_word(kind, name) when kind in ["ctu", "ctd", "ctud"],
    do: String.replace_prefix(name, kind, "ctud")

  defp ctud_word(_kind, _name), do: "ctud"

  # In the words of the kind of type the instruction is named after (Logex.FbType.rules/1,
  # M3-2): every timer's, one; a counter's, its side.
  defp a_runs(symbol), do: a_runs(kind_of(symbol), symbol)

  defp a_runs(:timer, _symbol), do: "a timer"
  defp a_runs(:counter, :ctu), do: "a counter's count up"
  defp a_runs(:counter, :ctd), do: "a counter's count down"

  # The kind of the built-in type an instruction is named after, `:timer` or `:counter`.
  defp kind_of(symbol), do: FbType.rules(own_type(symbol)).kind

  # The preset starts the member the type names, on a type the instruction runs; on any
  # other, which was reported already, there is nothing to start.
  # M5-14: an element's preset starts its member in its array's initial presets, by its
  # index, `%{[2] => %{"pre" => 500}}` (Logex.FbType.started/2).
  defp starts(tags, instance, symbol, pre)
       when binary_part(instance, byte_size(instance) - 1, 1) == "]" do
    {array, subscripts} = Logex.Name.element(instance)
    index = for text <- subscripts, do: elem(Logex.Name.subscript(text), 1)
    Map.update!(tags, array, &started_at(&1, index, symbol, pre))
  end

  defp starts(tags, instance, symbol, pre),
    do: Map.update!(tags, instance, &started(&1, FbType.runs?(&1.type, symbol), pre))

  defp started_at(%Tag{type: {:array, type, _dims}, initial: initial} = tag, index, symbol, pre),
    do: element_started(FbType.runs?(type, symbol), tag, {type, index, initial}, pre)

  defp element_started(true, tag, {type, index, initial}, pre),
    do: %{tag | initial: Map.put(initial || %{}, index, %{FbType.rules(type).preset => pre})}

  defp element_started(false, tag, _at, _pre), do: tag

  defp started(%Tag{type: type} = tag, true, pre),
    do: %{tag | initial: %{FbType.rules(type).preset => pre}}

  defp started(tag, false, _pre), do: tag

  # M1-6: nothing may follow a `ton` on its path, nor, since M3-1, any instruction that
  # runs a built-in instance (decision 73). Whether the power after one is the rung's, as
  # after `ote`, or the instance's done member, IEC's Q, is not settled, and refusing both
  # is the reversible way to leave it open. An element bears such an instruction if it is
  # one, or if it is a group one of whose legs holds one, and in every series, a rung or a
  # leg, each element after one that bears one is an error at its own line, once, citing
  # the first. Legs beside a `ton` are not on its path, and are fine. One walk of
  # a rung, whose diagnostics are gathered newest first and reversed once, so a group
  # nested deep is not copied at every level.
  defp path(elements, known) do
    {diagnostics, _borne} = series(elements, nil, [], known)
    Enum.reverse(diagnostics)
  end

  # A series, a rung or a leg: its diagnostics onto `diagnostics`, and the first `ton` on it.
  defp series([], before, diagnostics, _known), do: {diagnostics, before}

  defp series([element | rest], before, diagnostics, known) do
    {diagnostics, borne} = bears(element, follows(before, element, known) ++ diagnostics, known)
    series(rest, earliest(before, borne), diagnostics, known)
  end

  defp bears({symbol, _, _} = runner, diagnostics, _known) when symbol in @runners,
    do: {diagnostics, runner}

  defp bears({:branches, legs}, diagnostics, known),
    do: Enum.reduce(legs, {diagnostics, nil}, &leg(&1, &2, known))

  defp bears(_instruction, diagnostics, _known), do: {diagnostics, nil}

  defp leg(elements, {diagnostics, before}, known) do
    {diagnostics, borne} = series(elements, nil, diagnostics, known)
    {diagnostics, earliest(before, borne)}
  end

  defp earliest(nil, bears), do: bears
  defp earliest(before, _bears), do: before

  defp follows(nil, _element, _known), do: []

  defp follows({symbol, line, operands}, element, known) do
    message =
      "#{shown(element)} follows #{shown({symbol, line, Enum.take(operands, 1)})} on its " <>
        "path: what passes on after #{quoted(symbol)} is not settled, so #{quoted(symbol)} " <>
        "ends its path; " <> read_instance(symbol, operands, known)

    [diagnostic(line_of(element, line), message)]
  end

  # M3-2: a mnemonic quoted with its article, by how it is said, `an `rto``.
  defp quoted(symbol), do: Declarations.a_or_an(Atom.to_string(symbol), "`#{symbol}`")

  defp shown({:branches, _legs}), do: "a branch group"
  defp shown({symbol, _line, []}), do: "`#{symbol}`"

  defp shown({symbol, _line, operands}),
    do: "`#{symbol} #{Enum.map_join(operands, " ", &text/1)}`"

  defp text({:name, _, name}), do: name
  defp text(literal) when is_literal(literal), do: Parser.spelling(literal)
  defp text({:member, _, path}), do: Enum.join(path, ".")
  # M5-14: a member of an element, by its element's name as written.
  defp text({:member, _, element, members}),
    do: Enum.join([elem(element, tuple_size(element) - 1) | members], ".")

  defp text({:label, _, name}), do: name
  defp text({:bit, _, _path, _n, _mask, name}), do: name
  defp text({:bit_at, _, _path, _index, _width, name}), do: name
  defp text({:element, _, _array, _index, name}), do: name
  defp text({:element_at, _, _array, _index, _dims, name}), do: name

  # The member a rung below reads, the one the instance's type gives the instruction
  # (Logex.FbType.rules/1), or for a name not declared yet, the one the type the
  # instruction is named after gives it.
  defp read_instance(symbol, [{:name, _, instance} | _], known),
    do: read(runnable(symbol, instance, known), symbol, instance)

  # RV-2 (the review after Milestone 6, a2-compiler1-7): an element of an array of
  # instances by its own type, so that a `ctud`'s element is told its `.qu`, where it was
  # told the plain counter's `.q`.
  defp read_instance(symbol, [{:element, _, _array, _index, element} | _], known),
    do: read(runnable(symbol, element, known), symbol, element)

  defp read_instance(symbol, _no_instance, _known), do: read(nil, symbol, nil)

  defp read(nil, symbol, _instance),
    do: "read the #{noun(symbol)}'s `.#{reads(own_type(symbol), symbol)}` on a rung below"

  defp read(type, symbol, instance),
    do: "read the #{noun(symbol)} with `xic #{instance}.#{reads(type, symbol)}` on a rung below"

  defp reads(type, symbol), do: elem(Map.fetch!(FbType.rules(type).runs, symbol), 1)

  defp noun(symbol), do: Atom.to_string(kind_of(symbol))

  # The built-in type an instruction is named after.
  defp own_type(symbol), do: FbType.builtin(Atom.to_string(symbol))

  # Whether a hint may name `name` as an instance the instruction runs: a declared one, or
  # a name not declared yet, which the hint fits once it is declared as one. Anything else,
  # a bool, a member or a reserved word, has a diagnostic of its own, which a hint beside
  # it would contradict. The type it is read as, or nil.
  defp runnable(symbol, name, known),
    do: runnable_as(Declarations.reserved(name), hinted(name, known), symbol)

  defp runnable_as(nil, {:ok, %Tag{type: %FbType{} = type}}, symbol),
    do: if_runs(FbType.runs?(type, symbol), type)

  defp runnable_as(nil, :error, symbol), do: own_type(symbol)
  defp runnable_as(_reserved, _found, _symbol), do: nil

  defp if_runs(true, type), do: type
  defp if_runs(false, _type), do: nil

  # A name not declared yet is one that can be: a name differing from a declared tag only
  # in case never can be (Logex.Declarations), so a hint naming it would never compile.
  defp hinted(name, {scope, folded}),
    do: declarable(lookup(name, scope), Map.fetch(folded, String.downcase(name)))

  defp declarable(:error, {:ok, twin}), do: {:twin, twin}
  defp declarable(found, _twin), do: found

  # Each declared name by its lowercase form, unique since the table refuses a case-only
  # twin, so finding one is a lookup, not a walk of the table.
  defp folded(tags), do: Map.new(tags, fn {name, _tag} -> {String.downcase(name), name} end)

  # What a name is looked up in: the tag table, and the members a program may name of each
  # instance's type, by name, built once per type (a compile holds one version of each
  # name), so that finding a member is a lookup too, however many the type has (M2-5).
  defp scope(tags), do: {tags, Enum.reduce(tags, %{}, &named_members/2)}

  defp named_members({_, %Tag{type: %FbType{name: type} = fb}}, members)
       when not is_map_key(members, type),
       do: Map.put(members, type, Map.new(FbType.public(fb), &{&1.name, &1}))

  # M5-14: an array of instances' elements' type so, by its name.
  defp named_members({name, %Tag{type: {:array, %FbType{} = fb, _dims}} = tag}, members),
    do: named_members({name, %{tag | type: fb}}, members)

  defp named_members(_tag, members), do: members

  # A group carries no line of its own, so it is cited at the `ton`'s: a rung is one line.
  # An element is cited at its own, which is the `ton`'s too until PLAN.md §5's line
  # continuations land: Logex.Parser.well_formed!/1 keeps every rung to one line (OE-1).
  # Kept for them, as the test of a rung over two lines can no longer reach it.
  defp line_of({:branches, _legs}, ton_line), do: ton_line
  defp line_of({_symbol, line, _operands}, _ton_line), do: line

  defp where(line, line), do: "in this rung"
  defp where(first, _line), do: "on line #{first}"

  # No declaration line at all, as opposed to declarations that were all wrong.
  defp declares_nothing?({:routine, {:rungs, rungs}}, logic), do: length(rungs) == length(logic)

  # A compiled program, and a block's file's type, whose body is the program of its rungs,
  # hold the user block types their instances are of in one table, `blocks`, each type
  # once at any depth, and each instance's tag, at any depth, names its type (decision 53;
  # docs/organisation.md §4.10, "Held types"): a type held in every instance's tag would
  # grow, copied flat, as the width to the power of the depth, and one table per body as
  # the paths to a type. The warnings are of the table with each type itself.
  defp lowered(:program, rungs, {tags, held}, [], routine) do
    {named, blocks} = hold(tags, held)
    {units, reals, arrays, retained} = Program.settled(tags, %{})

    {:ok,
     %Program{
       rungs: rungs,
       tags: named,
       blocks: blocks,
       units: units,
       reals: reals,
       arrays: arrays,
       retained: retained,
       warnings: warned(rungs, tags, reals, routine)
     }}
  end

  defp lowered({:block, name}, rungs, {tags, held}, [], routine) do
    {named, blocks} = hold(tags, held)
    {units, reals, arrays, retained} = Program.settled(tags, %{})

    body = %Program{
      name: name,
      source: printed(routine),
      rungs: rungs,
      tags: named,
      blocks: blocks,
      units: units,
      reals: reals,
      arrays: arrays,
      retained: retained,
      warnings: warned(rungs, tags, reals, routine)
    }

    {:ok, FbType.of(body)}
  end

  # A declaration after the first rung is reported where it stands, so the two lists are
  # merged by line. The sort is stable: within a line, the order each list gave is kept.
  # Decision 520 (RV-20): the did-you-means are made here, in line order, the first hundred
  # offered a suggestion (`Logex.Declarations.offered/1`).
  defp lowered(_kind, _rungs, _tags, diagnostics, _routine),
    do: {:error, Declarations.offered(Enum.sort_by(diagnostics, & &1.line))}

  # The warnings of the lowered rungs and, since decision 227, of the declaration lines'
  # real initial values, read from the parse tree, where each keeps its spelling, merged by
  # line as the warnings are.
  defp warned(rungs, tags, nil, _routine), do: Logex.Warnings.of(rungs, tags)

  defp warned(rungs, tags, reals, {:routine, {:rungs, parsed}}),
    do:
      Enum.sort_by(
        Logex.Warnings.initials(parsed, reals) ++ Logex.Warnings.of(rungs, tags),
        & &1.line
      )

  # A block built here from a parse tree, its members perhaps declared from Elixir, keeps a
  # source text that compiles again to its body (decision 54): each rung printed on the
  # line it was parsed from, so every line the body carries is the text's. Logex.compile/2
  # puts the text it was given in its place. The members declared from Elixir are not
  # printed, which would give them lines: a recompile is handed them again (recompiled/4).
  defp printed({:routine, {:rungs, rungs}}) do
    {lines, _line} =
      Enum.map_reduce(rungs, 1, fn rung, at ->
        line = rung_line(rung)
        {String.duplicate("\n", line - at) <> Logex.Printer.print(rung), line}
      end)

    Enum.join(lines)
  end

  # RV-2 (H5's first root): a rung's line is its first element's that has one, an empty
  # leg passed over, `( | xic a ) ote b` on the line of its `xic`, at any depth. A rung of
  # empty groups alone, `( )`, holds no line, nil, and is refused (decision 351), so no
  # block printed holds one.
  defp rung_line({:rung, elements}), do: element_line(elements)

  defp element_line([{:branches, legs} | elements]), do: leg_line(legs, elements)
  defp element_line([{_kind, line, _value} | _elements]), do: line
  defp element_line([{_literal, line, _value, _spelling} | _elements]), do: line
  defp element_line([]), do: nil

  defp leg_line([leg | legs], elements), do: or_later(element_line(leg), legs, elements)
  defp leg_line([], elements), do: element_line(elements)

  defp or_later(nil, legs, elements), do: leg_line(legs, elements)
  defp or_later(line, _legs, _elements), do: line

  # The tags, each instance of a user block naming its type, and the table: every type the
  # instances reach, at any depth, once, by name, the one version of it the compile holds,
  # in its held form. A walk down from the tags, each type entered once, however many paths
  # reach it, so it is linear in the types and their tags.
  defp hold(tags, held) do
    {named, reached} = Enum.map_reduce(tags, [], &naming/2)
    {Map.new(named), table(reached, held, %{})}
  end

  defp naming({name, %Tag{type: %FbType{name: type, body: %Program{}}} = tag}, reached),
    do: {{name, %{tag | type: {:block, type}}}, [type | reached]}

  # M5-14 (decision 154): an array of instances of a user block names its type so too.
  defp naming(
         {name, %Tag{type: {:array, %FbType{name: type, body: %Program{}}, dims}} = tag},
         reached
       ),
       do: {{name, %{tag | type: {:array, {:block, type}, dims}}}, [type | reached]}

  defp naming(entry, reached), do: {entry, reached}

  defp table([], _held, table), do: table

  defp table([name | names], held, table) when is_map_key(table, name),
    do: table(names, held, table)

  defp table([name | names], held, table) do
    %FbType{body: %Program{tags: tags}} = type = Map.fetch!(held, name)

    table(
      for(
        {_, %Tag{type: type}} <- tags,
        inner = held_name(type),
        inner != nil,
        do: inner
      ) ++ names,
      held,
      Map.put(table, name, type)
    )
  end

  # M2-5: one `cal` runs an instance, as one `ton` runs a timer: a second is an error at its
  # own line, citing the first. Two would run the body twice a scan, and the edit's rules
  # for the one-shots and timers inside it (Logex.Edit) name the one rung that runs it.
  defp calls(instructions) do
    {_first, diagnostics} =
      Enum.reduce(instructions, {%{}, []}, fn
        {:cal, line, [{:name, _, instance} | _]}, {first, diagnostics} ->
          called(Map.fetch(first, instance), instance, line, {first, diagnostics})

        # M5-14 (decision 154): one `cal` runs each element of an array of instances.
        {:cal, line, [{:element, _, _, _, instance} | _]}, {first, diagnostics} ->
          called(Map.fetch(first, instance), instance, line, {first, diagnostics})

        _instruction, acc ->
          acc
      end)

    Enum.reverse(diagnostics)
  end

  defp called(:error, instance, line, {first, diagnostics}),
    do: {Map.put(first, instance, line), diagnostics}

  defp called({:ok, first_line}, instance, line, {first, diagnostics}) do
    message =
      "`#{instance}` is already run by the `cal` #{where(first_line, line)}: " <>
        "one `cal` runs an instance"

    {first, [diagnostic(line, message) | diagnostics]}
  end

  # M3-5 (decisions 81, 104 and 105): a routine's labels and jumps, over its lowered rungs in
  # order. Each `lbl` labels its rung, and one that is not its rung's first element is an
  # error at its line; a label used twice, or two that differ only in case, is an error at
  # the second. Then each rung holds one `jmp`, a second an error at its line, and that one
  # names a label of this routine, exactly, on a later rung: a jump back, or to its own rung,
  # could loop for ever. A label or jump whose operand was reported already, a literal or a
  # name no label can be, is passed over, so one mistake gives one message. In a function
  # block's body the word that heads its file names no label, in any case, as it names no
  # tag there (docs/organisation.md §4.8), each `lbl` and `jmp` that names it an error at
  # its line. Two walks of the rungs, with maps that are only looked up, so it stays linear.
  defp jumps(rungs, kind) do
    indexed = Enum.with_index(rungs)
    {labels, _folded, diagnostics} = Enum.reduce(indexed, {%{}, %{}, []}, &labelled(&1, &2, kind))
    Enum.reverse(Enum.reduce(indexed, diagnostics, &jumps_in(&1, &2, {labels, kind})))
  end

  # Each `lbl` in turn, the one that heads its rung, if one does, first, as the walk gives
  # them: a misplaced one is refused, and each labels its rung.
  defp labelled({{:rung, elements} = rung, index}, acc, kind) do
    lbls = for {:lbl, _, _} = lbl <- Walk.instructions([rung]), do: lbl
    {heads, others} = Enum.split(lbls, heads(elements))
    acc = Enum.reduce(heads, acc, &label(&1, {index, kind}, &2))
    Enum.reduce(others, acc, &label(&1, {index, kind}, misplaced(&1, &2)))
  end

  # How many of a rung's `lbl`s head it: its first element's, if that is one.
  defp heads([{:lbl, _, _} | _]), do: 1
  defp heads(_elements), do: 0

  defp label({:lbl, line, [{:label, _, name}]}, {index, kind}, acc),
    do: label_named(label_in(name, kind), {name, line, index}, acc)

  defp label(_reported, _at, acc), do: acc

  defp label_named(:label, {name, line, index}, {labels, folded, diagnostics}) do
    key = String.downcase(name)

    twin(
      Map.fetch(labels, name),
      Map.fetch(folded, key),
      {name, line, index, key},
      {labels, folded, diagnostics}
    )
  end

  defp label_named(:header, {name, line, _index}, {labels, folded, diagnostics}),
    do: {labels, folded, [header_label(name, line) | diagnostics]}

  defp label_named(_reported, _label, acc), do: acc

  defp twin({:ok, {first, _index}}, _folded, {name, line, _, _}, {labels, folded, diagnostics}) do
    message = "`#{name}` already labels #{the_rung(first, line)}: a label names one rung"
    {labels, folded, [diagnostic(line, message) | diagnostics]}
  end

  defp twin(:error, {:ok, other}, {name, line, _, _}, {labels, folded, diagnostics}) do
    {first, _index} = Map.fetch!(labels, other)

    message =
      "the labels `#{name}` and `#{other}` (line #{first}) differ only in case: labels are " <>
        "case-sensitive, so these would be two labels"

    {labels, folded, [diagnostic(line, message) | diagnostics]}
  end

  defp twin(:error, :error, {name, line, index, key}, {labels, folded, diagnostics}),
    do: {Map.put(labels, name, {line, index}), Map.put(folded, key, name), diagnostics}

  defp the_rung(line, line), do: "this rung"
  defp the_rung(first, _line), do: "the rung on line #{first}"

  defp misplaced({:lbl, line, operands}, {labels, folded, diagnostics}) do
    message =
      "#{shown({:lbl, line, operands})} is not first on its rung: a label stands at the " <>
        "head of the rung it names, before any other instruction or branch group"

    {labels, folded, [diagnostic(line, message) | diagnostics]}
  end

  defp jumps_in({rung, index}, diagnostics, context),
    do:
      one_jmp(
        for({:jmp, _, _} = jmp <- Walk.instructions([rung]), do: jmp),
        index,
        diagnostics,
        context
      )

  defp one_jmp([], _index, diagnostics, _context), do: diagnostics

  defp one_jmp([first | seconds], index, diagnostics, context) do
    diagnostics = target(first, index, diagnostics, context)
    Enum.reduce(seconds, diagnostics, &second_jmp(&1, first, &2))
  end

  defp target({:jmp, line, [{:label, _, name}]}, index, diagnostics, {labels, kind}),
    do:
      targeted(
        label_in(name, kind),
        Map.fetch(labels, name),
        {name, line, index},
        {labels, kind},
        diagnostics
      )

  defp target(_reported, _index, diagnostics, _context), do: diagnostics

  # The nearest label is suggested among those on a later rung alone, since one on an
  # earlier rung or this one would be refused as a jump back.
  defp targeted(:label, :error, {name, line, from}, {labels, kind}, diagnostics) do
    later = fn -> for {label, {_at, to}} <- labels, to > from, do: label end
    named = "`jmp #{name}` names no label: no rung of this #{routine(kind)} begins `lbl #{name}`"
    message = Declarations.offer(name, later, & &1, "labels", &(named <> &1))

    [diagnostic(line, message) | diagnostics]
  end

  defp targeted(:label, {:ok, {_at, to}}, {_name, _line, from}, _context, diagnostics)
       when to > from,
       do: diagnostics

  defp targeted(:label, {:ok, {at, to}}, {name, line, from}, _context, diagnostics) do
    message =
      "`jmp #{name}` jumps #{backwards(to == from, at)}: a jump goes forward only, to a " <>
        "label on a later rung, since one back could loop for ever"

    [diagnostic(line, message) | diagnostics]
  end

  defp targeted(:header, _found, {name, line, _from}, _context, diagnostics),
    do: [header_label(name, line) | diagnostics]

  defp targeted(_reported, _found, _jmp, _context, diagnostics), do: diagnostics

  defp header_label(name, line),
    do: diagnostic(line, "`#{name}` heads a function block's file and cannot name a label in one")

  defp backwards(true, _at), do: "to its own rung"
  defp backwards(false, at), do: "back, to the rung on line #{at}"

  # A jump in a block's body goes to a label in that body (decision 105).
  defp routine(:program), do: "program"
  defp routine({:block, _name}), do: "function block's body"

  defp second_jmp({:jmp, line, _operands} = jmp, first, diagnostics) do
    message =
      "#{shown(jmp)} is a second `jmp` in this rung, after #{shown(first)}: a rung holds " <>
        "one, since which of two would win is not settled"

    [diagnostic(line, message) | diagnostics]
  end

  defp lower_rung({:rung, elements} = rung, diagnostics, known) do
    {backward, lowered} = lower(elements, [], diagnostics, known)
    ir = :lists.reverse(backward)
    {{:rung, ir}, ends(backward, ir, {lowered, diagnostics, rung})}
  end

  # RV-2 (decision 351): a rung that writes nothing and jumps nowhere is refused at its
  # line, told that a newline ends a rung: `xic start xio stop` and `ote motor` on two lines
  # are a rung that does nothing and one that runs the motor whatever stop does (Logix's
  # rule, a rung's last instruction an output). Its last instruction is looked at first,
  # which does something (`@doing`) in a rung of Logix's shape, so most rungs cost one
  # clause, however long (RV-2's review); any other rung's instructions are then looked at
  # in order, a group's legs where they stand, until one does something. A rung refused
  # as it is lowered, for an unknown instruction, a `cal` that runs nothing or an operand
  # missing, any of which may be the write it lacks, is not told this too; one the jump
  # checks refuse after it, a label not first or used twice, which no write mends, is told
  # both (decision 373). Its line is its parse tree's, `rung_line/1`'s, the one rule a block's
  # printed text reads too; a rung of empty groups alone, `( )`, holds none, and is cited
  # by `lowering/3` (placed/2). A rung that is a label alone, `lbl done`, is the landing of
  # a jump to the routine's end (decision 367), and which `jmp` names it is known only once
  # every rung is lowered: it is kept as `{:lone_label, line, name}`, which landings/2
  # drops where a `jmp` of the routine names the label and makes this rung's refusal where
  # none does.
  defp ends([{symbol, _line, _operands} | _earlier], _ir, {lowered, _before, _rung})
       when is_map_key(@doing, symbol),
       do: lowered

  defp ends([{:lbl, line, [{:label, _, name}]}], _ir, {before, before, _rung}),
    do: [{:lone_label, line, name} | before]

  defp ends(_backward, ir, at), do: idle(ir, [], at)

  defp idle([{symbol, _line, _operands} | _rest], _later, {lowered, _before, _ir})
       when is_map_key(@doing, symbol),
       do: lowered

  defp idle([{:branches, legs} | rest], later, at), do: idle_legs(legs, [rest | later], at)
  defp idle([_instruction | rest], later, at), do: idle(rest, later, at)
  defp idle([], [next | later], at), do: idle(next, later, at)
  defp idle([], [], {before, before, rung}), do: [idle_rung(rung_line(rung)) | before]
  defp idle([], [], {lowered, _before, _rung}), do: lowered

  defp idle_legs([leg | legs], later, at), do: idle(leg, [legs_of(legs) | later], at)
  defp idle_legs([], later, at), do: idle([], later, at)

  defp legs_of([]), do: []
  defp legs_of(legs), do: [{:branches, legs}]

  defp idle_rung(nil), do: {:idle_rung, nil}
  defp idle_rung(line), do: diagnostic(line, idle_message())

  defp idle_message,
    do:
      "this rung writes nothing and jumps nowhere: none of its instructions writes a tag, " <>
        "a member or a bit, runs an instance or keeps a one-shot's storage bit. A newline " <>
        "ends a rung, so a rung's conditions and its outputs go on one line, as in " <>
        "`xic start xio stop ote motor`"

  # A rung of empty groups alone holds no line in the parse tree, so it is cited at the
  # first line it can stand on, the one after the rung before it, a declaration among them
  # (decision 368). A marker says that a routine holds one, so a routine of none is not
  # walked again; then every rung of the parse tree whose `rung_line/1` is nil is cited,
  # each where it stands, and the markers are dropped, so the citing never depends on how
  # many markers there are (RV-2's review).
  defp placed(lowering, routine),
    do: placed_in(Enum.member?(lowering, {:idle_rung, nil}), lowering, routine)

  # Decision 367: a rung that is a label alone is taken where a `jmp` of its routine names
  # its label, exactly, as a jump's label is matched (jumps/2), whatever else the jump
  # checks say of either, and refused as a rung that writes nothing where none does.
  # Landing on it runs it, which does nothing, so a jump to it lands as on the rung after
  # it, or on the routine's end. A routine of no label alone is not walked: the labels a
  # `jmp` names are gathered once, and only where one is held.
  defp landings(lowering, instructions),
    do: landings_in(List.keymember?(lowering, :lone_label, 0), lowering, instructions)

  defp landings_in(false, lowering, _instructions), do: lowering

  defp landings_in(true, lowering, instructions) do
    named = jumped_to(instructions)
    Enum.flat_map(lowering, &landing(&1, named))
  end

  defp jumped_to(instructions),
    do: for({:jmp, _, [{:label, _, name}]} <- instructions, into: %{}, do: {name, true})

  defp landing({:lone_label, _line, name}, named) when is_map_key(named, name), do: []
  defp landing({:lone_label, line, _name}, _named), do: [diagnostic(line, idle_message())]
  defp landing(found, _named), do: [found]

  defp placed_in(false, lowering, _routine), do: lowering

  defp placed_in(true, lowering, {:routine, {:rungs, rungs}}) do
    {lineless, _at} =
      Enum.flat_map_reduce(rungs, {0, 0}, fn rung, at -> lineless(rung_line(rung), at) end)

    Enum.reverse(lineless, Enum.reject(lowering, &(&1 == {:idle_rung, nil})))
  end

  # The last line a rung holds, and how many rungs of empty groups alone came after it.
  defp lineless(nil, {line, count}),
    do: {[diagnostic(line + count + 1, empty_groups(line))], {line, count + 1}}

  defp lineless(line, _at), do: {[], {line, 0}}

  defp empty_groups(0), do: "a rung of empty groups alone, at the start, " <> empty_groups()
  defp empty_groups(at), do: "a rung of empty groups alone, after line #{at}, " <> empty_groups()

  defp empty_groups,
    do:
      "writes nothing and jumps nowhere: a group holds no instruction until a leg has one. " <>
        "A newline ends a rung, so a rung's conditions and its outputs go on one line, as " <>
        "in `xic start ( xio stop | xic jog ) ote motor`"

  # Diagnostics are accumulated newest first and reversed once, in instructionize/2. An
  # undeclared tag is accumulated as `{:undeclared, line, name, slot}`, with the slot it is
  # used in or `:member`, and reported by undeclared/3, at its first use only.
  # Each leg's instructions, and the rung's, come back last first, as they were gathered:
  # a leg is put in order where its group is built, and the rung by lower_rung/3, which
  # reads its last instruction first (decision 351).
  defp lower([], ir, diagnostics, _known), do: {ir, diagnostics}

  defp lower([{:branches, legs} | rest], ir, diagnostics, known) do
    {legs, diagnostics} =
      Enum.map_reduce(legs, diagnostics, fn leg, diagnostics ->
        {backward, diagnostics} = lower(leg, [], diagnostics, known)
        {:lists.reverse(backward), diagnostics}
      end)

    lower(rest, [{:branches, legs} | ir], diagnostics, known)
  end

  defp lower([{:name, line, word} | rest], ir, diagnostics, known) do
    key = String.downcase(word)
    lower_word(Map.fetch(@instructions, key), key, {line, word}, {rest, ir, diagnostics, known})
  end

  # The grammar allows a literal anywhere an element can go, including where an
  # instruction must start: `123 aa`, or an extra operand as in `xic aa 7 ote bb`.
  defp lower([literal | rest], ir, diagnostics, known) when is_literal(literal),
    do: stray(elem(literal, 1), literal, rest, {ir, diagnostics, known})

  defp stray(line, literal, rest, {ir, diagnostics, known}) do
    found = diagnostic(line, "expected an instruction, found `#{Parser.spelling(literal)}`")
    lower(skip_operands(rest), ir, [found | diagnostics], known)
  end

  # M2-5: `cal`, whose signature is its instance's type's, looked up before its other
  # operands are taken.
  defp lower_word({:ok, {:cal, :block}}, _key, at, {rest, ir, diagnostics, known}) do
    {instance, after_instance} = take_operands(rest, 1, [])
    cal(instance, at, {after_instance, ir, diagnostics, known})
  end

  defp lower_word(
         {:ok, {symbol, signature}},
         _key,
         {line, _} = at,
         {rest, ir, diagnostics, known}
       ) do
    {scope, _folded} = known
    {operands, rest} = take_operands(rest, length(signature), [])
    diagnostics = check_count(signature, operands, rest, at, diagnostics)
    diagnostics = check_kinds(signature, operands, at, diagnostics)
    diagnostics = check_tags(signature, operands, at, scope, diagnostics)
    diagnostics = check_preset(signature, operands, {symbol, at}, known, diagnostics)
    diagnostics = check_literals(symbol, operands, {at, scope}, diagnostics)
    diagnostics = check_shift(symbol, operands, at, diagnostics)
    lowered = {symbol, line, slot_operands(signature, operands, scope, {signature, operands})}
    lower(rest, [lowered | ir], diagnostics, known)
  end

  defp lower_word(:error, key, {line, word}, {rest, ir, diagnostics, known}) do
    unknown = diagnostic(line, unknown(key, word))
    lower(skip_operands(rest), ir, [unknown | diagnostics], known)
  end

  # `cal` with no instance before the next instruction, a group or the end of its leg.
  defp cal([], {line, word}, {rest, ir, diagnostics, known}) do
    message = "`#{word}` expects an instance of a function block, found none" <> stopped_at(rest)
    lower(rest, ir, [diagnostic(line, message) | diagnostics], known)
  end

  defp cal([literal], {line, word}, {rest, ir, diagnostics, known}) when is_literal(literal) do
    message =
      "`#{word}` expects an instance of a function block, found `#{Parser.spelling(literal)}`"

    lower(skip_operands(rest), ir, [diagnostic(line, message) | diagnostics], known)
  end

  # M5-14 (decision 154): an element of an array of instances, `cal lanes[2]`, lowered as
  # an element is, `{:element, line, "lanes", [2], "lanes[2]"}`, told by the name's last
  # byte, which the clause's guard reads, so a `cal` of an instance lowers in what it did.
  # RV-2 (H5's fifth root): the element is lowered only where the name is one, the instance
  # of a user block runs/5 takes, so that a name that goes on past an element, `cal
  # lines[1].gates[0]` or `cal e[0].[n]`, is told what it names, where its lowering raised.
  defp cal([{:name, line, name} = instance], at, {rest, ir, diagnostics, known})
       when binary_part(name, byte_size(name) - 1, 1) == "]" do
    {scope, _folded} = known
    found = lookup(name, scope)

    runs(
      Declarations.reserved(name),
      found,
      {instance, {:element_of, found, line, name}},
      at,
      {rest, ir, diagnostics, known}
    )
  end

  defp cal([{:name, _, name} = instance], at, {rest, ir, diagnostics, known}) do
    {scope, _folded} = known

    runs(
      Declarations.reserved(name),
      lookup(name, scope),
      {instance, instance},
      at,
      {rest, ir, diagnostics, known}
    )
  end

  # The instance of a user block: its operands taken, each checked against the formal it
  # fills, and lowered as any instruction is.
  defp runs(
         nil,
         {:ok, %Tag{type: %FbType{body: %Program{}} = type}},
         {instance, lowered_instance},
         at,
         state
       ) do
    {rest, ir, diagnostics, known} = state
    {line, _word} = at
    {scope, _folded} = known
    [_instance | formals] = FbType.signature(type)
    {operands, rest} = take_operands(rest, length(formals), [])
    diagnostics = cal_count(formals, operands, rest, instance, diagnostics)
    diagnostics = cal_operands(formals, operands, {at, instance}, scope, diagnostics)
    called = called_instance(lowered_instance, scope)
    lowered = {:cal, line, [called | Enum.map(operands, &bit_operand(&1, scope))]}
    lower(rest, [lowered | ir], diagnostics, known)
  end

  # Anything else is not run by `cal`, and its would-be operands are passed over: a timer,
  # which its `ton` runs; a bool or an integer; a member; a reserved word; or a name no
  # declaration gives, reported once as undeclared.
  defp runs(reserved, found, {{:name, line, name}, _}, {_, word}, {rest, ir, diagnostics, known}) do
    lower(
      skip_operands(rest),
      ir,
      not_run(reserved, found, line, name, word) ++ diagnostics,
      known
    )
  end

  defp called_instance({:element_of, found, line, name}, scope),
    do: by_path(element_at(found, line, name, scope))

  defp called_instance(instance, _scope), do: instance

  defp not_run(nil, :error, line, name, _word), do: [{:undeclared, line, name, :block}]

  defp not_run(nil, {:undeclared, head}, line, _name, _word),
    do: [{:undeclared, line, head, :member}]

  # M5-14 (decision 154): `cal` runs an element of an array of user blocks by literal
  # subscripts, and an element of anything else as it runs a tag.
  defp not_run(
         nil,
         {:tag_element, {:ok, %Tag{type: %FbType{body: %Program{}}}}, _},
         line,
         name,
         word
       ),
       do: [diagnostic(line, subscripted_instance(word, name))]

  # RV-2 (the review after Milestone 6, a2-compiler1-9): an element of an array of built-in
  # instances a tag subscripts is shown the instruction that runs it by literal subscripts,
  # `ton tt[0]`, where it was shown `ton tt[i]`, which the compiler refuses.
  defp not_run(
         nil,
         {:tag_element, {:ok, %Tag{type: %FbType{name: type, body: nil} = fb} = tag}, _},
         line,
         name,
         word
       ),
       do: [
         diagnostic(
           line,
           "`#{word}` runs an instance of a user function block, but `#{name}` is " <>
             "#{Declarations.a_or_an(type)}#{declared(tag)}, " <>
             run_by_own(
               Enum.sort(Map.keys(FbType.rules(fb).runs), :desc),
               subscripted_example(name)
             ) <>
             ", each element by literal subscripts"
         )
       ]

  defp not_run(nil, {:tag_element, found, _subscripts}, line, name, word),
    do: not_run(nil, found, line, name, word)

  defp not_run(nil, {:undeclared_array, array}, line, _name, _word),
    do: [{:undeclared, line, array, :element}]

  # An element its array refuses, a subscript outside its dimension, a count of them not
  # its dimensions' or a name that is no array, is told as any instruction's is.
  defp not_run(nil, {refused, _tag, _at} = found, line, name, word)
       when refused in [:subscript_range, :dimensions],
       do: resolve(nil, found, {:instance, nil}, {:name, line, name}, {line, word}, [])

  defp not_run(nil, {:not_an_array, _tag} = found, line, name, word),
    do: resolve(nil, found, {:instance, nil}, {:name, line, name}, {line, word}, [])

  defp not_run(nil, {:ok, %Tag{type: %FbType{name: type} = fb} = tag}, line, name, word),
    do: [
      diagnostic(
        line,
        "`#{word}` runs an instance of a user function block, but `#{name}` is " <>
          "#{Declarations.a_or_an(type)}#{declared(tag)}, " <>
          run_by_own(Enum.sort(Map.keys(FbType.rules(fb).runs), :desc), name)
      )
    ]

  # M5-14: an array of instances of a user block is run an element at a time.
  defp not_run(
         nil,
         {:ok, %Tag{type: {:array, %FbType{body: %Program{}}, dims} = type} = tag},
         line,
         name,
         word
       ),
       do: [
         diagnostic(
           line,
           "`#{word}` runs one instance of a function block, but `#{name}` is " <>
             "#{a_type(type)}#{declared(tag)}: `#{word}` runs one of its elements, as in " <>
             "`#{word} #{Logex.Array.name(name, Enum.map(dims, fn _ -> 0 end))}`"
         )
       ]

  defp not_run(nil, {:ok, %Tag{type: type} = tag}, line, name, word) when is_array(type),
    do: [
      diagnostic(
        line,
        "`#{word}` runs an instance of a function block, but `#{name}` is " <>
          "#{a_type(type)}#{declared(tag)}"
      )
    ]

  defp not_run(nil, {:ok, tag}, line, name, word),
    do: [
      diagnostic(
        line,
        "`#{word}` runs an instance of a function block, but `#{name}` is " <>
          "#{a_type(tag.type)}#{declared(tag)}"
      )
    ]

  defp not_run(nil, _member, line, name, word),
    do: [
      diagnostic(
        line,
        "`#{word}` runs an instance of a function block, named whole: found `#{name}`"
      )
    ]

  defp not_run(reserved, _found, line, name, word),
    do: [
      diagnostic(
        line,
        "`#{word}` expects an instance of a function block, found #{reserved_word(reserved)} " <>
          "`#{name}`"
      )
    ]

  # M3-1: what runs a built-in instance, each instruction with its preset.
  defp run_by_own([symbol], name), do: "which `#{symbol} #{name}` and its preset run"

  defp run_by_own(symbols, name),
    do: "which #{Enum.map_join(symbols, " and ", &"`#{&1} #{name}`")}, each with its preset, run"

  defp reserved_word(:mnemonic), do: "the instruction"
  defp reserved_word(:type), do: "the type"
  defp reserved_word(:section), do: "the keyword"
  defp reserved_word(:qualifier), do: "the keyword"

  # docs/organisation.md §4.3: an arity error names every formal, in order, since decision
  # 636 (RV-34) the first hundred and a count.
  defp cal_count(formals, operands, _rest, _instance, diagnostics)
       when length(operands) == length(formals),
       do: diagnostics

  defp cal_count(formals, operands, rest, {:name, line, instance}, diagnostics) do
    message =
      "`cal #{instance}` expects #{operand_count(length(formals))} after its instance, " <>
        "#{Declarations.named(formals, &formal/1, ", then ", ", then ")}: found " <>
        "#{found(length(operands))}" <>
        stopped_at(rest)

    [diagnostic(line, message) | diagnostics]
  end

  defp formal({_slot, %Member{name: name, role: role, type: type}}),
    do: "`#{name}` (#{section(role)} #{type})"

  defp section(:input), do: "var_input"
  defp section(:output), do: "var_output"

  # Each operand against the formal it fills, which an error names: ``operand 2 of `cal s1`
  # is `stop` (var_input bool)`` (docs/organisation.md §4.3). A tag or member of the wrong
  # type, a literal where the block writes, a var_input or a member logic may not write
  # where it writes, and an instance named whole. A reserved word, an undeclared name and a
  # dotted name that is no member are reported as any instruction's are.
  defp cal_operands(formals, operands, at, scope, diagnostics),
    do:
      formals
      |> Enum.zip(operands)
      |> Enum.with_index(1)
      |> Enum.reduce(diagnostics, fn {{formal, operand}, n}, acc ->
        cal_operand(formal, operand, {n, at}, scope, acc)
      end)

  defp cal_operand(formal, literal, at, _scope, diagnostics) when is_literal(literal),
    do: cal_literal(formal, literal, {elem(literal, 1), at}, diagnostics)

  defp cal_operand({slot, _} = formal, {:name, line, name} = operand, at, scope, diagnostics),
    do:
      by_formal(
        Declarations.reserved(name),
        lookup(name, scope),
        {formal, slot, operand},
        {line, at},
        {scope, diagnostics}
      )

  # Decision 231: a literal that underflowed, `1.0e-400`, read as 0.0, is held by no real
  # slot, told it is too near 0.0, as a subnormal one is (decision 228); every literal rule
  # below has this clause first, which a literal of any other shape passes over in its head.
  defp cal_literal({{:value, type}, _} = formal, literal, at, diagnostics)
       when is_zero_real(literal),
       do:
         fits_formal(
           Declarations.holds?(type, 0.0) and not Parser.underflowed?(literal),
           formal,
           literal,
           at,
           diagnostics
         )

  defp cal_literal({{:value, type}, _} = formal, literal, at, diagnostics),
    do:
      fits_formal(
        Declarations.holds?(type, Parser.value(literal)),
        formal,
        literal,
        at,
        diagnostics
      )

  defp cal_literal({{:write, _}, _} = formal, literal, {line, at}, diagnostics),
    do: [
      diagnostic(
        line,
        of_formal(formal, at) <> ", which it writes: found `#{Parser.spelling(literal)}`"
      )
      | diagnostics
    ]

  defp fits_formal(true, _formal, _literal, _at, diagnostics), do: diagnostics

  defp fits_formal(false, {{_, type}, _} = formal, literal, {line, at}, diagnostics),
    do: [
      diagnostic(
        line,
        of_formal(formal, at) <>
          ": " <>
          Declarations.literal_misfit(
            type,
            Parser.value(literal),
            "`#{Parser.spelling(literal)}`"
          )
      )
      | diagnostics
    ]

  defp by_formal(
         nil,
         {:ok, %Tag{type: %FbType{} = type} = tag},
         {formal, _, _},
         {line, at},
         {_, d}
       ),
       do: [
         diagnostic(
           line,
           of_formal(formal, at) <>
             ", but `#{tag.name}` is #{Declarations.instance_of(type)}#{declared(tag)}: " <>
             "name one of its members"
         )
         | d
       ]

  defp by_formal(
         nil,
         {:ok, %Tag{type: type}} = found,
         {_formal, slot, operand},
         {line, _at},
         {_, d}
       )
       when is_array(type),
       do: resolve(nil, found, slot, operand, {line, "cal"}, d)

  defp by_formal(nil, {:ok, %Tag{} = tag}, {formal, {access, type}, _}, {line, at}, {_, d}),
    do:
      d
      |> typed_formal({access, type}, tag.type, tag.name, {formal, line, at})
      |> input_formal(access, tag, {formal, line, at})

  defp by_formal(
         nil,
         {:member, tag, member},
         {formal, {access, type}, {:name, _, name}},
         {line, at},
         {_, d}
       ),
       do:
         d
         |> typed_formal({access, type}, member.type, name, {formal, line, at})
         |> member_formal(access, tag, member, name, {formal, line, at})

  defp by_formal(nil, {:tag_element, element, found}, formal, {line, at}, {scope, d}) do
    {:name, _, name} = elem(formal, 2)
    by_formal(nil, element, formal, {line, at}, {scope, subscripted_by(found, {line, name}, d)})
  end

  defp by_formal(nil, {:tag_bit, bit, index, found}, formal, {line, at}, {scope, d}) do
    {:name, _, name} = elem(formal, 2)
    by_formal(nil, bit, formal, {line, at}, {scope, numbered(found, index, {line, name}, d)})
  end

  defp by_formal(
         reserved,
         found,
         {_formal, slot, operand},
         {line, {_n, {_at, _instance}}},
         {_scope, d}
       ),
       do: resolve(reserved, found, slot, operand, {line, "cal"}, d)

  # M5-3 (decision 159): a `cal`'s operand meets its formal as an instruction's does: one
  # the block reads, a var_input, takes a tag of a type Ed 3 Figure 11 widens into the
  # formal's, and one it writes, a var_output, a tag of a type the formal's widens into, as
  # a destination takes a value (IEC's rules 4 and 5, p.66). Anything else is told the
  # conversion that would bridge them, where logex has one.
  defp typed_formal(diagnostics, {_access, type}, type, _name, _at), do: diagnostics

  defp typed_formal(diagnostics, {access, type}, found, name, at)
       when is_elementary(type) and is_elementary(found),
       do:
         formal_widens(widened(access, type, found), {access, type}, found, name, at, diagnostics)

  defp typed_formal(diagnostics, _slot, found, name, {formal, line, at}),
    do: [
      diagnostic(line, of_formal(formal, at) <> ", but `#{name}` is #{a_type(found)}")
      | diagnostics
    ]

  defp widened(:write, type, found), do: {Declarations.widens?(type, found), type, found}
  defp widened(_read, type, found), do: {Declarations.widens?(found, type), found, type}

  defp formal_widens({true, _from, _to}, _slot, _found, _name, _at, diagnostics), do: diagnostics

  defp formal_widens({false, from, to}, _slot, found, name, {formal, line, at}, diagnostics),
    do: [
      diagnostic(
        line,
        of_formal(formal, at) <>
          ", but `#{name}` is #{a_type(found)}" <>
          formal_conversion(Declarations.conversion(from, to), from, to)
      )
      | diagnostics
    ]

  # A bool and an integer have no conversion: the message stays M2-5's.
  defp formal_conversion(nil, _from, _to), do: ""

  defp formal_conversion(conversion, from, to),
    do: ": #{a_type(from)} does not widen into #{a_type(to)}, so convert it with `#{conversion}`"

  defp input_formal(diagnostics, :write, %Tag{section: :var_input} = tag, {formal, line, at}),
    do: [
      diagnostic(
        line,
        of_formal(formal, at) <>
          ", which it writes: `#{tag.name}` is a var_input#{declared(tag)}, and logic must not " <>
          "write an input"
      )
      | diagnostics
    ]

  defp input_formal(diagnostics, _access, _tag, _at), do: diagnostics

  defp member_formal(diagnostics, :write, tag, %Member{write: false}, name, {formal, line, at}),
    do: [
      diagnostic(line, of_formal(formal, at) <> ", which it writes: " <> unwritable(tag, name))
      | diagnostics
    ]

  defp member_formal(diagnostics, _access, _tag, _member, _name, _at), do: diagnostics

  defp of_formal({_slot, %Member{} = member}, {n, {_at, {:name, _, instance}}}),
    do: "operand #{n} of `cal #{instance}` is #{formal({nil, member})}"

  # M1-6: a member is lowered to its path, so the runtime reads and writes it without
  # splitting its name again: `t1.acc` becomes `{:member, line, ["t1", "acc"]}`. A dotted
  # name that resolves to nothing has a diagnostic, and a program with one never runs.
  # Since M5-8 bit_operand/2 below lowers every operand.

  # M3-5: in a label slot a name is a label, `{:label, line, name}`, never a tag or a member,
  # whatever it holds; anything else lowers as any operand does.
  defp slot_operand({:label, _}, {:name, line, name}, _scope), do: {:label, line, name}

  # M5-14 (decision 154): an element an instruction runs is an instance of its own, named by
  # its path, its subscripts' values, `lane_t[2]` for `lane_t[16#2]`, as a storage bit is
  # (decision 213's rule), so that the one-run rule, the presets, a scan's block list and
  # its record of a run, and an edit name it once however it is spelled. Told by the name's
  # last byte, which the clause's guard reads, so an instance lowers in what it did.
  defp slot_operand({:instance, _}, {:name, _, name} = operand, scope)
       when binary_part(name, byte_size(name) - 1, 1) == "]",
       do: by_path(bit_operand(operand, scope))

  defp slot_operand(_slot, operand, scope), do: bit_operand(operand, scope)

  defp by_path({:element, line, array, index, _written}),
    do: {:element, line, array, index, Logex.Array.name(array, index)}

  defp by_path(operand), do: operand

  # Each operand lowered in its slot, the instruction whole carried along for a real
  # literal's, which alone needs the others; operands past the slots were reported by
  # check_count/5. A recursion of its own, as M5-9's walk has, so an instruction of no real
  # literal lowers in fewer reductions than a zip did.
  defp slot_operands([slot | slots], [operand | operands], scope, whole)
       when is_real_lit(operand),
       do: [
         real_operand(slot, operand, whole, scope) | slot_operands(slots, operands, scope, whole)
       ]

  defp slot_operands([slot | slots], [operand | operands], scope, whole),
    do: [slot_operand(slot, operand, scope) | slot_operands(slots, operands, scope, whole)]

  defp slot_operands(_slots, _operands, _scope, _whole), do: []

  # Decision 219 (M5-10's review): a real literal is a value of the real its slot computes
  # in, as Logix stores an unsuffixed floating-point immediate as a REAL (1756-RM018A
  # p.870), IEC's rule for an untyped literal's type unverified: a conversion's source its
  # `from` type, `real_to_int 0.1 i` a `real`'s 0.1; `move`, the arithmetic and `sqrt`
  # their destination's, `add a 0.1 r` a `real`'s; a comparison the other operand's, `eq r
  # 0.1` a `real`'s; and anything else, two literals among them, as it lexed, a double.
  # In a `real` it is the nearest single, rounded once, so that `move 0.1 r` then `eq r 0.1`
  # is true; its spelling kept, `{:real_lit, line, 0.10000000149011612, "0.1"}`, so every
  # message quotes it as written. A literal past its slot's range was refused, and is left.
  defp real_operand(slot, literal, {signature, operands}, scope),
    do: in_real(literal_real(slot, signature, operands, &parsed_real(&1, &2, scope)), literal)

  @doc false
  # The real a real literal's slot computes in, nil where none is, the one rule, which the
  # lowering above reads over a rung's operands and `Logex.Warnings` over the IR's
  # (decision 219): a slot of a real type its own, a conversion's source or a `cal`'s real
  # formal; otherwise the first operand a slot writes, `move`'s, the arithmetic's and
  # `sqrt`'s destination; and with none, the first tag among the operands, a comparison's
  # other. `type_of` gives an operand's real, `{:tag, type}` for a tag or member, `type`
  # nil where it is no real, and `:literal` for a literal.
  def literal_real({_access, type}, _slots, _operands, _type_of) when type in @reals, do: type

  def literal_real(_slot, slots, operands, type_of),
    do: written_real(slots, operands, operands, type_of)

  defp written_real([{:write, _} | _], [operand | _], _all, type_of),
    do: tag_real(type_of.(:write, operand))

  defp written_real([_ | slots], [_ | operands], all, type_of),
    do: written_real(slots, operands, all, type_of)

  defp written_real(_slots, _operands, all, type_of), do: compared_with(all, type_of)

  defp compared_with([operand | operands], type_of),
    do: compared(type_of.(:value, operand), operands, type_of)

  defp compared_with([], _type_of), do: nil

  defp compared({:tag, type}, _operands, _type_of), do: type
  defp compared(:literal, operands, type_of), do: compared_with(operands, type_of)

  defp tag_real({:tag, type}), do: type
  defp tag_real(:literal), do: nil

  # An operand of a rung, as the lowering reads it.
  defp parsed_real(_access, literal, _scope) when is_literal(literal), do: :literal

  defp parsed_real(access, {:name, _, _} = operand, scope),
    do: {:tag, real_type(typed(access, operand, scope))}

  defp real_type(%Tag{type: type}) when type in @reals, do: type
  defp real_type(_other), do: nil

  defp in_real(nil, literal), do: literal

  defp in_real(type, literal),
    do: nearer(Logex.Real.in_range?(type, Parser.value(literal)), type, literal)

  defp nearer(false, _type, literal), do: literal

  defp nearer(true, type, literal),
    do: kept(Logex.Real.nearest(type, Parser.value(literal)), literal)

  defp kept(value, literal) when value === elem(literal, 2), do: literal
  defp kept(value, literal), do: {:real_lit, elem(literal, 1), value, Parser.spelling(literal)}

  # M5-8 (decision 155): a bit, `status.3` or `t1.acc.3`, is lowered to its container's path
  # and its number, `{:bit, line, ["status"], 3, mask, "status.3"}`, with the mask a scan reads and
  # writes it through: 2^n, or for a signed type's top bit, its sign, every bit from n up,
  # -(2^n), so that the bit is read and written in two's complement with no type looked
  # up. A dotted name whose container has no bits lowers as a member, and is reported.
  # The name is split once: a name with no `.` is a tag, and one with a last part that is no
  # number a member, each with no table looked up, so that a program of bools and integers
  # lowers its operands in what it did before bits.
  defp bit_operand({:name, line, name}, scope),
    do: parted(String.split(name, "."), {line, name}, scope)

  defp bit_operand(literal, _scope), do: literal

  # M5-11 (decision 151): an element, `temps[3]` or `grid[1,7]`, its subscripts literal, is
  # lowered to its array's name and its subscripts' values, `{:element, line, "grid", [1,
  # 7], "grid[1,7]"}`, with its name as written, which a message quotes, so that a scan
  # reads and writes it with no name split. Told from a tag by its name's last byte, which
  # the clause's guard reads, so a tag lowers in what it did.
  defp parted([one], {line, name}, scope) when binary_part(name, byte_size(name) - 1, 1) == "]",
    do: element_ir(lookup_parts([one], scope), {line, name}, scope)

  defp parted([_one], {line, name}, _scope), do: {:name, line, name}

  defp parted(path, at, scope),
    do: as_bit(Integer.parse(List.last(path)), path, at, scope)

  defp as_bit({n, ""}, path, at, scope) do
    container = Enum.drop(path, -1)
    found = lookup(Enum.join(container, "."), scope)
    type = container_type(found)
    bit_ir_of(bits(type), {n, type, container, found}, path, {at, scope})
  end

  # M5-9 (decision 160): a bit whose number a tag holds, `status.[n]`, its last part
  # bracketed, is lowered to its container's path, the tag, and its container's width and
  # top bit, `{:bit_at, line, ["status"], {:name, line, "n"}, {16, 32768}, "status.[n]"}`, so
  # that a scan computes the mask from the number it reads, the top bit's a signed type's
  # sign, as `status.15` is lowered, with no type looked up. Told from a member by its
  # name's last byte, which the clause's guard reads, so a member costs what it did.
  defp as_bit(:error, path, {_line, name} = at, scope)
       when binary_part(name, byte_size(name) - 1, 1) == "]" do
    {container, [part]} = Enum.split(path, -1)
    bracketed_bit(part, container, path, at, scope)
  end

  # M5-14 (decision 154): a member of an element of an array of instances, `lane_t[2].dn`
  # or `lane_t[slot].dn`, is held in the element, `{:member, line, element, ["dn"]}`, the
  # element lowered as an element is (element_at/4), so that a scan reads and writes the
  # element and then its member. Told from a tag's member by the head's last byte, which
  # the clause's guard reads, so a member lowers in what it did.
  defp as_bit(_no_number, [head | members], {line, _name}, scope)
       when binary_part(head, byte_size(head) - 1, 1) == "]",
       do: {:member, line, element_at(lookup_parts([head], scope), line, head, scope), members}

  defp as_bit(_no_number, path, {line, _name}, _scope), do: {:member, line, path}

  # Decision 213: a literal in the brackets, `status.[4]`, lowers as `status.4` does, its
  # name as written.
  defp bracketed_bit(<<?[, d, _::binary>> = part, _container, path, at, scope)
       when d in ?0..?9 or d == ?-,
       do: as_bit({literal_number(part), ""}, path, at, scope)

  defp bracketed_bit("[" <> bracketed, container, path, at, scope) do
    found = lookup(Enum.join(container, "."), scope)
    type = container_type(found)
    tag_bit_ir(bits(type), {type, container, numbered_by(bracketed)}, path, {at, {found, scope}})
  end

  defp bracketed_bit(_element, _container, path, {line, _name}, _scope),
    do: {:member, line, path}

  defp tag_bit_ir(nil, _bit, path, {{line, _name}, _scope}), do: {:member, line, path}

  defp tag_bit_ir(width, {type, container, index}, _path, {{line, name}, found}),
    do:
      {:bit_at, line, held_in(container, line, found), {:name, line, index},
       {width, mask(Declarations.kind(type), width - 1, width)}, name}

  # Decision 221: a bit of an element, `faults[2].3`, is held in the element, its container
  # the element's own operand, `{:element, line, "faults", [2], "faults[2]"}`, in place of a
  # path, so that a scan reads and writes the element and then its bit; a tag's or a
  # member's container is its path, as before.
  defp held_in([one], line, {found, scope}) when binary_part(one, byte_size(one) - 1, 1) == "]",
    do: element_at(found, line, one, scope)

  # M5-14: a bit of a member of an element, `lane_c[1].cv.[n]`, is held in the member.
  defp held_in([head | [_ | _] = members], line, {_found, scope})
       when binary_part(head, byte_size(head) - 1, 1) == "]",
       do: {:member, line, element_at(lookup_parts([head], scope), line, head, scope), members}

  defp held_in(path, _line, _found), do: path

  defp element_ir({:ok, %Tag{}}, {line, name}, _scope) do
    {array, subscripts} = Logex.Name.element(name)
    index = for text <- subscripts, do: elem(Logex.Name.subscript(text), 1)
    {:element, line, array, index, name}
  end

  # M5-12 (decision 152): an element some of whose subscripts tags hold, `weights[slot]`, is
  # lowered to its array's name, each subscript a literal's value or the tag's operand, its
  # array's dimensions, which a scan checks each subscript it reads against, and its name
  # as written, `{:element_at, line, "weights", [{:name, line, "slot"}], [8],
  # "weights[slot]"}`; an element of literal subscripts lowers as it did.
  defp element_ir({:tag_element, {:ok, %Tag{}}, _found}, {line, name}, {tags, _members}),
    do: tag_element_ir(Logex.Name.element(name), {line, name}, tags)

  # One that is refused lowers as a name, which no scan runs.
  defp element_ir(_refused, {line, name}, _scope), do: {:name, line, name}

  defp tag_element_ir({array, subscripts}, {line, name}, tags) do
    index = for text <- subscripts, do: subscript_operand(Logex.Name.subscript(text), line)
    %Tag{type: {:array, _type, dims}} = Map.fetch!(tags, array)
    {:element_at, line, array, index, dims, name}
  end

  defp subscript_operand({:literal, n}, _line), do: n
  defp subscript_operand({:tag, text}, line), do: {:name, line, text}

  # A bit's element: one a tag subscripts as element_ir/3 lowers it, and one of literal
  # subscripts as it did.
  defp element_at({:tag_element, _element, _found} = found, line, name, scope),
    do: element_ir(found, {line, name}, scope)

  defp element_at(_found, line, name, _scope) do
    {array, subscripts} = Logex.Name.element(name)
    index = for text <- subscripts, do: elem(Logex.Name.subscript(text), 1)
    {:element, line, array, index, name}
  end

  defp container_type({:ok, %Tag{type: type}}), do: type
  defp container_type({:tag_element, found, _subscripts}), do: container_type(found)
  defp container_type({:member, _tag, %Member{type: type}}), do: type
  defp container_type(_nothing), do: nil

  # A bit carries its name as written, `status.03`, which a message quotes (decision 202's
  # rule for a literal, decisions 209 and 213 for a bit's number); its number is its value.
  defp bit_ir_of(nil, _n, path, {{line, _name}, _scope}), do: {:member, line, path}
  # A number outside the bits, `status.[-1]` or `status.16`, which is refused, lowers as
  # nothing a scan runs, and since RV-2 (M13) one past them is judged before its mask is
  # made, so that `w.10000000` is told its bits where 2^10000000 raised.
  defp bit_ir_of(width, {n, _type, _container, _found}, path, {{line, _name}, _scope})
       when n < 0 or n >= width,
       do: {:member, line, path}

  # Decision 221: a bit of an element is held in the element (held_in/2), told by its
  # container's last byte in the clause's head, so a tag's or a member's bit lowers in
  # what it did.
  defp bit_ir_of(width, {n, type, [one], found}, _path, {{line, name}, scope})
       when binary_part(one, byte_size(one) - 1, 1) == "]",
       do:
         {:bit, line, element_at(found, line, one, scope), n,
          mask(Declarations.kind(type), n, width), name}

  # M5-14: a bit of a member of an element, `lane_c[1].cv.3`, is held in the member, as a
  # bit of an element is held in the element.
  defp bit_ir_of(
         width,
         {n, type, [head | [_ | _] = members], _found},
         _path,
         {{line, name}, scope}
       )
       when binary_part(head, byte_size(head) - 1, 1) == "]",
       do:
         {:bit, line,
          {:member, line, element_at(lookup_parts([head], scope), line, head, scope), members}, n,
          mask(Declarations.kind(type), n, width), name}

  defp bit_ir_of(width, {n, type, container, _found}, _path, {{line, name}, _scope}),
    do: {:bit, line, container, n, mask(Declarations.kind(type), n, width), name}

  defp mask(:signed, n, width) when n == width - 1, do: -Integer.pow(2, n)
  defp mask(_kind, n, _width), do: Integer.pow(2, n)

  @migrated ~w(bst nxb bnd)

  # B1 made the branch delimiters punctuation, and the migration is otherwise silent: an
  # old `bst …` program is no longer a syntax error, so it arrives here. Only instruction
  # position is claimed -- `bst` remains a perfectly good tag name.
  defp unknown(key, word) when key in @migrated,
    do: "`#{word}` is no longer a keyword — branches are written `( … | … )`"

  # M2-5: the word that heads a function block's file is a line of its own, its first.
  defp unknown("function_block", word),
    do: "`#{word}` heads a function block's file, as its first line"

  # PLAN.md §5: renamed to its IEC 61131-3 name, with no alias.
  defp unknown("mov", word),
    do: "unknown instruction `#{word}` — did you mean `move`? (renamed to its IEC name)"

  defp unknown(key, word), do: unknown_word(Declarations.reserved(key), word)

  # A declaration is a line of its own, recognised only as a rung's first word.
  defp unknown_word(:section, word),
    do: "`#{word}` starts a declaration, which is a line of its own before the first rung"

  # M6-1: a qualifier starts no line: it follows a declaration's section word.
  defp unknown_word(:qualifier, word),
    do:
      "`#{word}` qualifies a declaration, straight after its section word, as in " <>
        "`var #{word} count dint`"

  # Decision 643 (RV-35): a word shaped as a conversion, `<from>_to_<to>` or
  # `<from>_trunc_<to>` with `<from>` a type, read in any case, is told the conversions from
  # that type, and no other instruction: none where the type has none, a bool's (decision
  # 687). Decision 686 (RV-36): one whose `<to>` names no type, IEC's words among them
  # (@type_names), is a conversion mistyped, and is told the nearest conversion from that
  # type too, `int_to_dnt` told `int_to_dint`; one between two types that logex lacks,
  # `int_to_bool` or `int_to_string`, keeps the list alone. The nearest is the whole
  # word's, as any other did-you-mean finds it (Logex.Declarations.suggest/4;
  # decision 696).
  defp unknown_word(_reserved, word) do
    lowered = String.downcase(word)
    converting_from(String.split(lowered, ["_to_", "_trunc_"], parts: 2), word, lowered)
  end

  defp converting_from([from, to], word, lowered),
    do: source_type(Map.fetch(@conversions_from, from), to in @type_names, word, lowered)

  defp converting_from(_no_conversion, word, lowered), do: nearest_word(word, lowered)

  defp source_type({:ok, {_from, []}}, _typed, word, _lowered),
    do: "unknown instruction `#{word}`"

  defp source_type({:ok, conversions}, typed, word, lowered),
    do: conversions_of(conversions, typed, word, lowered)

  defp source_type(:error, _typed, word, lowered), do: nearest_word(word, lowered)

  # The list is one of the names a refusal of many gives once past the first hundred
  # (decision 520), and the nearest conversion, one of its did-you-means, is looked for
  # only among the hundred, and not for a conversion between two types.
  defp conversions_of({_from, words} = conversions, typed, word, lowered),
    do:
      Declarations.offer(
        lowered,
        mistypable(typed, words),
        & &1,
        "instructions",
        listed_after(conversions, word)
      )

  defp mistypable(true, _words), do: []
  defp mistypable(false, words), do: words

  defp listed_after({from, words}, word),
    do: fn suggestion ->
      Declarations.listing(
        "unknown instruction `#{word}`" <> suggestion,
        {:conversions, from},
        fn ->
          lead(suggestion) <>
            " conversions from `#{from}` are " <> Enum.map_join(words, ", ", &"`#{&1}`")
        end
      )
    end

  defp lead(""), do: " — the"
  defp lead(_suggestion), do: " The"

  # Decision 599 (RV-34): an unknown instruction is offered the nearest mnemonic, read in
  # any case as a mnemonic is, by the bounded search a tag's name has (decision 520), so
  # `otee` is told `ote` as `mov` is told `move`. Decision 644 (RV-35): where that search
  # offers nothing, a word of three letters is offered the mnemonic one edit away, one
  # letter changed, left out or added, the coils first and then the others in alphabetical
  # order, so `otx` is told `ote` and `sqr` still `sqrt`; looked for, as the search is, only
  # among decision 520's hundred. Decision 688 (RV-36): a word of three letters for which
  # neither gives a mnemonic is offered the one with two letters next to each other
  # swapped, in the same order, `oet` told `ote`, so that every suggestion given before it
  # stands; a longer word is the search's alone, which a swap moves little. That the swap
  # is of neighbours, comes after a letter's edit and is of three letters only is decision
  # 698. Another system's word is offered as any
  # other, but `out`, the energize coil in other vendors' ladder, which the swap would
  # tell `otu`, the unlatch: it is told `ote` (decision 695).
  defp nearest_word(word, lowered),
    do:
      Declarations.offer(
        lowered,
        @words,
        & &1,
        "instructions",
        fn -> edited(one_edit(String.to_charlist(lowered))) end,
        &("unknown instruction `#{word}`" <> &1)
      )

  defp one_edit(~c"out"), do: "ote"

  defp one_edit([_, _, _] = typed),
    do:
      Enum.find(@coils_first, &one_edit?(typed, String.to_charlist(&1))) ||
        Enum.find(@coils_first, &swapped?(typed, String.to_charlist(&1)))

  defp one_edit(_not_three), do: nil

  defp swapped?([first, second, third], [second, first, third]), do: true
  defp swapped?([first, second, third], [first, third, second]), do: true
  defp swapped?(_typed, _known), do: false

  defp one_edit?([same | typed], [same | known]), do: one_edit?(typed, known)

  defp one_edit?([_ | typed_rest] = typed, [_ | known_rest] = known),
    do: typed_rest == known_rest or typed_rest == known or typed == known_rest

  defp one_edit?([], [_]), do: true
  defp one_edit?([_], []), do: true
  defp one_edit?(_typed, _known), do: false

  defp edited(nil), do: ""
  defp edited(mnemonic), do: " — did you mean `#{mnemonic}`?"

  # Takes up to `n` operands, stopping early at a branch group, at the end of the leg, or
  # at a mnemonic: that is the next instruction, so `move src ote bb` leaves `ote bb` intact.
  defp take_operands(rest, 0, taken), do: {Enum.reverse(taken), rest}

  defp take_operands([literal | rest], n, taken) when is_literal(literal),
    do: take_operands(rest, n - 1, [literal | taken])

  defp take_operands([{:name, _, word} = name | rest] = elements, n, taken),
    do: take_name(mnemonic?(word), name, rest, elements, n, taken)

  defp take_operands(elements, _n, taken), do: {Enum.reverse(taken), elements}

  defp take_name(true, _name, _rest, elements, _n, taken), do: {Enum.reverse(taken), elements}

  defp take_name(false, name, rest, _elements, n, taken),
    do: take_operands(rest, n - 1, [name | taken])

  defp check_count(signature, operands, _rest, _at, diagnostics)
       when length(operands) == length(signature),
       do: diagnostics

  defp check_count(signature, operands, rest, {line, word}, diagnostics) do
    message =
      "`#{word}` expects #{describe(signature)}, found #{found(length(operands))}" <>
        stopped_at(rest)

    [diagnostic(line, message) | diagnostics]
  end

  defp describe(signature),
    do: "#{operand_count(length(signature))} (#{Enum.map_join(signature, ", then ", &kind/1)})"

  defp operand_count(1), do: "1 operand"
  defp operand_count(count), do: "#{count} operands"

  # A new access needs a clause here and in check_kind/4; without them, the first program
  # that uses it raises FunctionClauseError rather than passing unchecked.
  defp kind({:read, _type}), do: "a tag"
  defp kind({:write, _type}), do: "a tag"
  defp kind({:value, _type}), do: "a value"
  defp kind({:instance, type}), do: a_type(type)
  defp kind({:preset, _type}), do: "a preset"
  defp kind({:label, _type}), do: "a label"

  defp found(0), do: "none"
  defp found(count), do: "#{count}"

  # Operands stop early only at an instruction, a branch group or the end of the leg. Which
  # of the two the writer got wrong -- a forgotten operand, or an instruction's name used as
  # a tag -- cannot be told from here, so the message says where the operands stopped.
  defp stopped_at([{:name, _, word} | _]), do: " before the instruction `#{word}`"
  defp stopped_at([{:branches, _} | _]), do: " before a branch group"
  defp stopped_at([]), do: ""

  defp check_kinds([kind | kinds], [operand | operands], at, diagnostics),
    do: check_kinds(kinds, operands, at, check_kind(kind, operand, at, diagnostics))

  defp check_kinds(_kinds, [], _at, diagnostics), do: diagnostics

  # What each kind accepts, as an allowlist. take_operands/3 only ever takes names and
  # literals, so a literal where a tag must go is the one thing left to report; any other
  # pairing raises here rather than reaching evaluate/3 unchecked.
  defp check_kind({:read, _type}, {:name, _, _}, _at, diagnostics), do: diagnostics
  defp check_kind({:write, _type}, {:name, _, _}, _at, diagnostics), do: diagnostics
  defp check_kind({:value, _type}, {:name, _, _}, _at, diagnostics), do: diagnostics

  defp check_kind({:value, _type}, literal, _at, diagnostics) when is_literal(literal),
    do: diagnostics

  defp check_kind({:instance, _type}, {:name, _, _}, _at, diagnostics), do: diagnostics

  defp check_kind({:preset, _type}, literal, _at, diagnostics) when is_literal(literal),
    do: diagnostics

  defp check_kind({:label, _type}, {:name, _, _}, _at, diagnostics), do: diagnostics

  # A preset from a tag is not a preset: check_preset/4 names the `move` that is meant.
  defp check_kind({:preset, _type}, {:name, _, _}, _at, diagnostics), do: diagnostics

  defp check_kind(kind, literal, {line, word}, diagnostics) when is_literal(literal),
    do: [
      diagnostic(line, "`#{word}` expects #{kind(kind)}, found `#{Parser.spelling(literal)}`")
      | diagnostics
    ]

  # M1-6: `ton t1 sp`. The preset is the instance's starting preset member, a number on
  # the rung; a value from a tag is moved into that member instead, which logic may write
  # (decision 4), `.pre` for a timer.
  defp check_preset(
         [_, {:preset, _}],
         [first, {:name, line, name}],
         {symbol, {_, word}},
         known,
         diagnostics
       ) do
    message =
      "`#{word}` takes its preset as #{unit(symbol, runnable_of(first, symbol, known))}, " <>
        "found `#{name}`" <> moved(first, name, symbol, known)

    [diagnostic(line, message) | diagnostics]
  end

  defp check_preset(_signature, _operands, _at, _known, diagnostics), do: diagnostics

  # M3-3 (decision 78): a zero divisor gives 0 and passes no power, so a literal one could
  # never divide, and is refused where it stands, `-0` among them, which lexes as 0. A tag
  # that is 0 for a while is the run's to report (Logex.Runtime). Since M5-10 so is a
  # literal negative source of `sqrt`, whose destination must be a real (decisions 164 and
  # 167): one call an instruction, as before reals.
  # RV-2 (the review after Milestone 6, a3-compiler2-11): the zero it gives is its
  # destination's, `0` in an integer and `0.0` in a real, whatever the literal's own kind.
  defp check_literals(symbol, [_dividend, {:int_lit, line, 0} = zero | rest], {at, scope}, d)
       when symbol in [:div, :mod],
       do: zero_divisor(line, {zero, written_zero(rest, zero, scope)}, at, d)

  # Decision 202: `16#0`, `0_0`, `00` and `-0` are zero too, each quoted as written.
  defp check_literals(symbol, [_dividend, {:int_lit, line, 0, _} = zero | rest], {at, scope}, d)
       when symbol in [:div, :mod],
       do: zero_divisor(line, {zero, written_zero(rest, zero, scope)}, at, d)

  # M5-10 (decision 150): a real literal zero, `0.0` or `-0.0`, which lexes as 0.0, as an
  # integer's is refused.
  defp check_literals(symbol, [_dividend, zero | rest], {at, scope}, d)
       when symbol in [:div, :mod] and is_real_zero(zero),
       do: zero_divisor(elem(zero, 1), {zero, written_zero(rest, zero, scope)}, at, d)

  # M5-10 (decision 167): a literal negative source of `sqrt`, `sqrt -4.0 root`, would raise
  # `:negative_sqrt` on every scan, so it is refused where it stands, as decision 78
  # refuses a literal zero divisor; `-0.0`, whose value is 0.0, is no negative number.
  defp check_literals(:sqrt, [source, _destination], {at, _scope}, d),
    do: root_source(source, at, d)

  defp check_literals(_symbol, _operands, _at, diagnostics), do: diagnostics

  defp root_source(source, at, diagnostics) when is_literal(source),
    do: negative_root(Parser.value(source) < 0, source, at, diagnostics)

  defp root_source(_source, _at, diagnostics), do: diagnostics

  defp negative_root(false, _source, _at, diagnostics), do: diagnostics

  defp negative_root(true, source, {_line, word}, diagnostics),
    do: [
      diagnostic(
        elem(source, 1),
        "`#{word}` takes the root of the literal `#{Parser.spelling(source)}`: a negative " <>
          "source gives 0.0, passes no power and raises a minor fault on every scan, so a " <>
          "literal one is refused"
      )
      | diagnostics
    ]

  # M5-8 (decision 165): a negative literal count is refused, IEC's "It is an error if the
  # value of the N input is less than zero" (Ed 3 Table 30 footnote a) where a program can
  # show it; a tag count negative at run time shifts nothing and passes no power.
  @shifts [:shl, :shr, :rol, :ror]

  defp check_shift(symbol, [_source, count | _], at, diagnostics)
       when symbol in @shifts and is_int_lit(count),
       do: negative_count(Parser.value(count) < 0, count, at, diagnostics)

  defp check_shift(_symbol, _operands, _at, diagnostics), do: diagnostics

  defp negative_count(false, _count, _at, diagnostics), do: diagnostics

  defp negative_count(true, count, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` shifts by the literal `#{Parser.spelling(count)}`: a count is never " <>
          "negative, so a negative literal one is refused"
      )
      | diagnostics
    ]

  defp zero_divisor(line, {zero, gives}, {_, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` divides by the literal `#{Parser.spelling(zero)}`: a zero divisor gives " <>
          "#{gives} and passes no power on every scan, so a literal one is refused"
      )
      | diagnostics
    ]

  # The zero a zero divisor writes, its destination's, and where its destination has no
  # type found, which was reported already, its literal's.
  defp written_zero([{:name, _, destination} | _], zero, scope),
    do: zero_in(container_type(lookup(destination, scope)), zero)

  defp written_zero(_no_destination, zero, _scope), do: zero_in(nil, zero)

  defp zero_in(type, _zero) when type in [:real, :lreal], do: "0.0"
  defp zero_in(nil, zero) when is_real_lit(zero), do: "0.0"
  defp zero_in(_type, _zero), do: "0"

  # Since M5-6 a timer's unit is its instance's, a long timer's nanoseconds (decision 158).
  defp unit(symbol, type), do: unit_of(kind_of(symbol), per_ms(type), type)

  defp unit_of(:timer, 1, _type), do: "a number of milliseconds"

  defp unit_of(:timer, _per_ms, %FbType{name: name}),
    do: "a number of nanoseconds for #{Declarations.a_or_an(name)}"

  defp unit_of(:counter, _per_ms, _type), do: "a number, a count"

  # The type of the instance the instruction runs, where its first operand names one, or
  # nil.
  defp runnable_of({:name, _, instance}, symbol, known), do: runnable(symbol, instance, known)
  defp runnable_of(_literal, _symbol, _known), do: nil

  # The `move` is named only where it would compile, once a name in it not declared yet is
  # declared: into an instance's preset member, from a dint. One name is never both, nor
  # are two that differ only in case (Logex.Declarations), so `ton b b` and `ton b B` have
  # none.
  defp moved({:name, _, instance}, name, symbol, known),
    do:
      moved_into(
        String.downcase(instance) == String.downcase(name),
        {instance, symbol},
        name,
        known
      )

  defp moved(_literal, _name, _symbol, _known), do: ""

  defp moved_into(true, _instance, _name, _known), do: ""

  defp moved_into(false, {instance, symbol}, name, known),
    do: move(runnable(symbol, instance, known), instance, name, known)

  # Into a type the instruction runs, a name not declared yet read as the instruction's
  # own, and from a source `move` widens into its preset member's type, since M5-5 its
  # instance's, a `ctu_int`'s `pv` an int; into nothing the instruction runs, no hint.
  defp move(%FbType{} = type, instance, name, known),
    do: move_from(widens_into?(name, known, preset_type(type)), type, instance, name)

  defp move(nil, _instance, _name, _known), do: ""

  defp move_from(true, type, instance, name),
    do:
      ": to preset `#{instance}` from a tag, `move #{name} #{instance}." <>
        "#{FbType.rules(type).preset}` on a rung above"

  defp move_from(false, _type, _instance, _name), do: ""

  defp widens_into?(name, known, into),
    do: widens_value?(Declarations.reserved(name), hinted(name, known), into)

  # M5-3: a source `move` widens into the preset's type (decision 147), an `int` into a
  # dint among them; since M5-5 the preset's type is its instance's, a `ctu_int`'s an int.
  defp widens_value?(nil, {:ok, %Tag{type: type}}, into) when is_elementary(type),
    do: Declarations.widens?(type, into)

  defp widens_value?(nil, {:member, _tag, %Member{type: type}}, into) when is_elementary(type),
    do: Declarations.widens?(type, into)

  defp widens_value?(nil, :error, _into), do: true
  defp widens_value?(_reserved, _found, _into), do: false

  # M1-3: each operand against the tag table -- declared, of the type its slot reads or
  # writes, and not a var_input where the slot writes. A literal where a tag must go was
  # reported by check_kind/4 and is not looked at again. Then the `:any` operands must agree.
  defp check_tags(signature, operands, at, scope, diagnostics) do
    slots = judged(Enum.zip(signature, operands), at, scope)
    diagnostics = Enum.reduce(slots, diagnostics, &check_tag(&1, at, scope, &2))

    diagnostics =
      unify(
        for({{access, :any}, operand} <- slots, typed = typed(access, operand, scope), do: typed),
        at,
        diagnostics
      )

    classed(
      for(
        {{access, class}, operand} <- slots,
        is_class(class),
        do: {access, class, typed(access, operand, scope)}
      ),
      at,
      diagnostics
    )
  end

  # M5-5 (decision 158): a preset is judged in its instance's type, the type of the member
  # it starts, a `ctu_int`'s `pv` an int, where the instruction runs the instance; a dint
  # for every other, the timers' and a name that is no such instance, which has its own
  # diagnostic.
  defp judged(
         [{{:instance, _} = slot, {:name, _, name} = operand}, {{:preset, _}, preset}],
         at,
         scope
       ),
       do: [{slot, operand}, {{:preset, counts_in(lookup(name, scope), at)}, preset}]

  defp judged(slots, _at, _scope), do: slots

  # Since M5-6 the slot carries the instance's type too, whose rules give its unit: a
  # `ton_ltime`'s preset is a lint of nanoseconds (decision 158).
  defp counts_in({:ok, %Tag{type: %FbType{} = type}}, {_, word}),
    do: judged_in(FbType.runs?(type, symbol_of(word)), type)

  defp counts_in(_not_an_instance, _at), do: {:dint, nil}

  defp judged_in(true, type), do: {preset_type(type), type}
  defp judged_in(false, _type), do: {:dint, nil}

  defp preset_type(type) do
    {:ok, %Member{type: counts}} = FbType.member(type, FbType.rules(type).preset)
    counts
  end

  # A literal in a slot of an elementary type must fit it, as a declared initial value must
  # (M1-6: the comparisons, whose slots were dints; since M5-4 a conversion's source). An
  # `:any` slot's literal is checked against the tag beside it, by unify/3, and a generic
  # slot's against the type its instruction computes in, by classed/3. Since M3-3 a literal may be negative (decision
  # 97), so each meets one too small too.
  # Since M5-10 by the literal rules, `Logex.Declarations.holds?/2` (decision 147): a real
  # literal is no integer slot's, and an integer literal a real slot's only exactly.
  defp check_tag({{:value, type}, {:int_lit, line, value} = lit}, {_, word}, _scope, d)
       when is_elementary(type),
       do: literal(Declarations.holds?(type, value), {type, lit}, {line, word}, d)

  defp check_tag({{:value, type}, {:int_lit, line, value, _} = lit}, {_, word}, _scope, d)
       when is_elementary(type),
       do: literal(Declarations.holds?(type, value), {type, lit}, {line, word}, d)

  defp check_tag({{:value, type}, {:real_lit, line, value} = lit}, {_, word}, _scope, d)
       when is_elementary(type),
       do: literal(Declarations.holds?(type, value), {type, lit}, {line, word}, d)

  defp check_tag({{:value, type}, {:real_lit, line, value, _} = lit}, {_, word}, _scope, d)
       when is_elementary(type) and is_zero_real(lit),
       do:
         literal(
           Declarations.holds?(type, value) and not Parser.underflowed?(lit),
           {type, lit},
           {line, word},
           d
         )

  defp check_tag({{:value, type}, {:real_lit, line, value, _} = lit}, {_, word}, _scope, d)
       when is_elementary(type),
       do: literal(Declarations.holds?(type, value), {type, lit}, {line, word}, d)

  # A preset is a dint, a number of milliseconds for a timer or a count for a counter, and
  # never negative (docs/naming.md, `ton`): a negative literal lexes since M3-3, and is
  # refused here (decision 97).
  # Since M5-5 it is judged in its instance's type (judged/3), a timer's 0 to 2147483647,
  # where Logex.Declarations.preset?/1 held it until then.
  # Since decision 191 a counter's preset is any value of its `pv`'s type, as IEC's PV is,
  # a signed counter's negatives among them, `ctu offset -10` on a `ctu_int`, an unsigned
  # one's 0 to its top; a timer's is still 0 to 2147483647 ms.
  # Since M5-6 a long timer's is 0 to 2^63-1 ns, the lint's top (decision 158).
  defp check_tag({{:preset, {type, of}}, {:int_lit, line, v} = lit}, at, _scope, diagnostics),
    do: preset_in(type, of, {line, v, lit}, at, diagnostics)

  defp check_tag({{:preset, {type, of}}, {:int_lit, line, v, _} = lit}, at, _scope, diagnostics),
    do: preset_in(type, of, {line, v, lit}, at, diagnostics)

  # M5-10: a real literal is no preset, a number of milliseconds or a count.
  defp check_tag({{:preset, {type, of}}, lit}, at, _scope, diagnostics) when is_real_lit(lit),
    do: preset_in(type, of, {elem(lit, 1), Parser.value(lit), lit}, at, diagnostics)

  # A preset no instance judges, its instance slot a literal or missing, is the
  # mnemonic's own: a dint, in ms for a timer.
  defp check_tag({{:preset, type}, preset}, at, scope, diagnostics)
       when is_atom(type) and is_literal(preset),
       do: check_tag({{:preset, {type, nil}}, preset}, at, scope, diagnostics)

  defp check_tag({_slot, literal}, _at, _scope, diagnostics) when is_literal(literal),
    do: diagnostics

  # Reported by check_preset/4, and never looked up.
  defp check_tag({{:preset, _}, {:name, _, _}}, _at, _scope, diagnostics), do: diagnostics

  # M3-5 (decision 105): a label is a name of its routine's own, never looked up as a tag: a
  # name with no `.`, and no reserved word, of which take_operands/3 leaves a section or type
  # word to reach here.
  defp check_tag({{:label, _}, {:name, line, name}}, {_, word}, _scope, diagnostics),
    do: label_shape(label_word(name), {line, word, name}, diagnostics)

  defp check_tag({slot, {:name, _, name} = operand}, at, scope, diagnostics),
    do: resolve(Declarations.reserved(name), lookup(name, scope), slot, operand, at, diagnostics)

  defp preset_in(type, of, {line, value, literal}, {_, word}, diagnostics) do
    kind = kind_of(symbol_of(word))
    first = preset_first(kind, type)

    preset(
      is_integer(value) and value >= first and Declarations.fits?(type, value),
      {type, literal, first, in_words(kind, type, of)},
      {line, word},
      diagnostics
    )
  end

  defp preset_first(:timer, _type), do: 0
  defp preset_first(:counter, type), do: Declarations.range(type).first

  defp preset(true, _value, _at, diagnostics), do: diagnostics

  defp preset(false, {type, literal, first, words}, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` takes a preset of #{first} to #{Declarations.range(type).last}" <>
          "#{words}, found `#{Parser.spelling(literal)}`"
      )
      | diagnostics
    ]

  # M5-5: a preset of a type other than the dint says the type it is judged in; since M5-6
  # a timer's says its unit, a long timer's its type too, "ns for a ton_ltime".
  defp in_words(:counter, :dint, _of), do: ""
  defp in_words(:counter, type, _of), do: " for a counter of #{Declarations.word(type)}s"
  defp in_words(:timer, _type, of), do: timer_unit(per_ms(of), of)

  defp per_ms(%FbType{} = type), do: FbType.rules(type).per_ms
  defp per_ms(nil), do: 1

  defp timer_unit(1, _of), do: " ms"
  defp timer_unit(_per_ms, %FbType{name: name}), do: " ns for #{Declarations.a_or_an(name)}"

  defp symbol_of(word), do: elem(Map.fetch!(@instructions, String.downcase(word)), 0)

  defp literal(true, _value, _at, diagnostics), do: diagnostics

  defp literal(false, {type, literal}, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` reads #{Declarations.a_type(type)}: " <>
          Declarations.literal_misfit(
            type,
            Parser.value(literal),
            "`#{Parser.spelling(literal)}`"
          )
      )
      | diagnostics
    ]

  defp label_shape(:label, _at, diagnostics), do: diagnostics

  defp label_shape(:dotted, {line, word, name}, diagnostics),
    do: [
      diagnostic(line, "`#{word}` takes a label, a name with no `.`, found `#{name}`")
      | diagnostics
    ]

  defp label_shape(:subscripted, {line, word, name}, diagnostics),
    do: [
      diagnostic(line, "`#{word}` takes a label, a name with no subscript, found `#{name}`")
      | diagnostics
    ]

  defp label_shape(reserved, {line, word, name}, diagnostics),
    do: [
      diagnostic(line, "`#{word}` takes a label, found #{reserved_word(reserved)} `#{name}`")
      | diagnostics
    ]

  # What a name in a label slot is: `:label`, `:dotted`, or the reserved word it is; and in
  # a function block's body, `:header` for a label spelled as the word that heads its file,
  # in any case, which the jumps pass refuses (§4.8).
  defp label_in(name, {:block, _name}),
    do: header_word?(String.downcase(name) in Declarations.kinds(), label_word(name))

  defp label_in(name, :program), do: label_word(name)

  defp header_word?(true, :label), do: :header
  defp header_word?(_heads, word), do: word

  defp label_word(name), do: label_word(String.contains?(name, "."), name)

  defp label_word(true, _name), do: :dotted

  # M5-11: a label is a name, never an element's, `a[0]`, which the lexer reads as one
  # name token.
  defp label_word(false, name), do: label_subscripted(String.contains?(name, "["), name)

  defp label_subscripted(true, _name), do: :subscripted
  defp label_subscripted(false, name), do: label_or(Declarations.reserved(name))

  defp label_or(nil), do: :label
  defp label_or(reserved), do: reserved

  # A name is a tag, or with `.` parts a member of an instance (M1-6), its part looked up
  # among the members its type lets a program name. A dotted name that is not a declared
  # member is a diagnostic, never a reach into another instance (docs/organisation.md
  # §4.7). An internal member, such as a ton's last-scanned time, is not there to find.
  defp lookup(name, scope), do: lookup_parts(String.split(name, "."), scope)

  # M5-11 (decision 151): an element, `temps[3]`, is read and written as a tag of its
  # elements' type and its own name, as written, wherever a tag of that type goes, by its
  # array's section and line: each subscript a literal within its dimension, one for every
  # dimension. Told from a tag by its name's last byte, which the clause's guard reads.
  defp lookup_parts([name], {tags, _members})
       when binary_part(name, byte_size(name) - 1, 1) == "]",
       do: element(Logex.Name.element(name), name, tags)

  defp lookup_parts([name], {tags, _members}), do: Map.fetch(tags, name)

  # Decision 221: a name that goes on past an element, `faults[2].3` or `faults[2].[n]`, is
  # a bit of the element, read and written as a bit of a tag of the element's type is, by
  # every rule a tag's bit has, the element's name as written its container's; an element
  # refused is refused as it is alone.
  defp lookup_parts([head | parts], scope)
       when binary_part(head, byte_size(head) - 1, 1) == "]",
       do: past_element(lookup_parts([head], scope), head, parts, scope)

  defp lookup_parts([head | parts], {tags, _members} = scope),
    do: owned(Map.fetch(tags, head), head, parts, scope)

  defp past_element({:ok, %Tag{}} = element, head, parts, scope),
    do: owned(element, head, parts, scope)

  # M5-12: a bit of an element a tag subscripts, `faults[i].3`, is a bit of the element, its
  # subscripts' tags checked as the element's are.
  defp past_element({:tag_element, element, found}, head, parts, scope),
    do: {:tag_element, owned(element, head, parts, scope), found}

  defp past_element(refused, _head, _parts, _scope), do: refused

  defp element({array, subscripts}, name, tags),
    do:
      element_of(
        Map.fetch(tags, array),
        {array, Enum.map(subscripts, &{&1, Logex.Name.subscript(&1)})},
        {name, tags}
      )

  defp element_of(:error, {array, _subscripts}, _name),
    do: undeclared_array(Declarations.reserved(array), array)

  defp element_of({:ok, %Tag{type: {:array, type, dims}} = tag}, {_array, subscripts}, named),
    do: counted(length(subscripts) == length(dims), {tag, type, dims}, subscripts, named)

  defp element_of({:ok, tag}, _subscripts, _named), do: {:not_an_array, tag}

  defp undeclared_array(nil, array), do: {:undeclared_array, array}
  defp undeclared_array(reserved, array), do: {:reserved, reserved, array}

  defp counted(false, {tag, _type, _dims}, subscripts, _named),
    do: {:dimensions, tag, length(subscripts)}

  # A literal subscript outside its dimension is refused when the program compiles, the
  # first in order; a tag subscript is checked by a scan, where the element is read or
  # written (M5-12), each tag's name gathered in the one pass.
  defp counted(true, {tag, type, dims}, subscripts, named),
    do: in_range(outside(subscripts, dims, 1, []), {tag, type}, named)

  defp outside([], [], _at, texts), do: {:inside, Enum.reverse(texts)}

  defp outside([{_text, {:literal, n}} | rest], [dim | dims], at, texts)
       when n >= 0 and n < dim,
       do: outside(rest, dims, at + 1, texts)

  defp outside([{text, {:literal, _n}} | _rest], [dim | _dims], at, _texts),
    do: {:outside, {text, dim, at}}

  defp outside([{text, {:tag, _name}} | rest], [_dim | dims], at, texts),
    do: outside(rest, dims, at + 1, [text | texts])

  # M5-14: an element of an array of instances is an instance under its own name, its
  # array's sizes kept where its initial value would be, which none has, for the messages
  # that tell its array's declaration (one_way/3).
  defp in_range(
         {:inside, []},
         {%Tag{type: {:array, %FbType{}, dims}} = tag, type},
         {name, _tags}
       ),
       do: {:ok, %Tag{tag | name: name, type: type, initial: {:sized, dims}}}

  defp in_range({:inside, []}, {%Tag{} = tag, type}, {name, _tags}),
    do: {:ok, %Tag{tag | name: name, type: type}}

  # M5-12 (decision 152): an element some of whose subscripts are tags' names, `weights[slot]`
  # or `grid[1,c]`, is read and written as an element is, each such tag a subscript a scan
  # reads, looked up beside it: an integer tag, of any width.
  defp in_range({:inside, texts}, {%Tag{} = tag, type}, {name, tags}),
    do:
      {:tag_element, {:ok, %Tag{tag | name: name, type: type}},
       for(text <- texts, do: {text, Map.fetch(tags, text)})}

  defp in_range({:outside, at}, {tag, _type}, _named), do: {:subscript_range, tag, at}

  defp owned(:error, head, _parts, _scope), do: unowned(Declarations.reserved(head), head)

  # M5-9 (decision 160): `status.[n]` is the bit of `status` whose number `n` holds, read
  # and written as a bool wherever a bool goes, as `status.3` is: its container is an
  # integer or a bit string, and its number is an integer tag, looked up beside it, whose
  # value a scan reads (a number past the width a major fault then). A bit of a bool or of
  # an instance has none.
  # Decision 213: a literal in the brackets, `status.[4]`, is the very bit `status.4`, its
  # number the literal's value and its name as written.
  defp owned({:ok, %Tag{} = tag}, _head, [<<?[, d, _::binary>> = part], _scope)
       when d in ?0..?9 or d == ?-,
       do: literal_bit(bits(tag.type), tag, part)

  defp owned({:ok, %Tag{} = tag}, _head, ["[" <> bracketed], {tags, _members}),
    do: tag_bit(bits(tag.type), tag, numbered_by(bracketed), tags)

  defp owned({:ok, %Tag{type: %FbType{name: type}} = tag}, _head, [part | deeper], scope),
    do: in_type(Map.fetch(Map.fetch!(elem(scope, 1), type), part), tag, part, deeper, scope)

  # M5-8 (decision 155): `status.3` is bit 3 of `status`, an integer or a bit string, read
  # and written as a bool tag of its own name wherever a bool goes, by its container's
  # section and line; a number past the width is refused when the program compiles, and a
  # bit of a bool, which is one bit, has none.
  defp owned({:ok, %Tag{type: type} = tag}, _head, [part], _scope),
    do: bit_of(Integer.parse(part), bits(type), tag, part)

  # Past a bit, as past a member, a path goes too deep: `d.3.x`, as `t1.acc.3.x`.
  defp owned({:ok, tag}, _head, [part | _deeper], _scope),
    do: beyond(Integer.parse(part), tag, part)

  # RV-2 (H5's second root): a literal in brackets on a tag of no bits, an instance's
  # `t.[3]` or a bool's `b.[3]`, is told it has none as `t.[n]` is, where it reached a
  # message that names an elementary type alone.
  defp literal_bit(nil, tag, _part), do: {:no_bits, tag.name, tag.type, tag}
  defp literal_bit(width, tag, part), do: bit_of({literal_number(part), ""}, width, tag, part)

  # The tag a bit number in brackets names, `n` of `status.[n]`.
  defp numbered_by(bracketed), do: binary_part(bracketed, 0, byte_size(bracketed) - 1)

  # A part's bit number, a literal one in brackets among them (decision 213).
  defp bit_number(<<?[, d, _::binary>> = part) when d in ?0..?9 or d == ?-,
    do: {literal_number(part), ""}

  defp bit_number(part), do: Integer.parse(part)

  # Decision 213: the value of a literal in brackets, `16#4` of `status.[16#4]`, read by
  # `Logex.Name.bracketed/1`, as the lexer took the name only where its brackets hold one
  # number.
  defp literal_number(part) do
    {:literal, n} = Logex.Name.bracketed(part)
    n
  end

  defp tag_bit(nil, tag, _index, _tags), do: {:no_bits, tag.name, tag.type, tag}

  defp tag_bit(_width, %Tag{} = tag, index, tags),
    do:
      {:tag_bit, {:ok, %Tag{tag | name: "#{tag.name}.[#{index}]", type: :bool}}, index,
       Map.fetch(tags, index)}

  # A word that can never be declared is not reported as undeclared: `ton.dn`, `bool.3`.
  defp unowned(nil, head), do: {:undeclared, head}
  defp unowned(reserved, head), do: {:reserved, reserved, head}

  # A device, `i` or `q`, then one whole-number field or more: the shape of a location
  # (decision 6), which only a configuration's `var_global ... at` line names, since a
  # location in a program type would tie the type to one plant (docs/organisation.md
  # §4.5). It is read in any spelling, `panel.Q.03` too, as a configuration file reads a
  # location where it names one; only after `at` is a location held to its one spelling.
  defp located([_device, io | [_ | _] = address], name) when io in ["i", "q", "I", "Q"],
    do: location_slot(Enum.all?(address, &String.match?(&1, ~r/\A[0-9]+\z/)), name)

  defp located(_parts, _name), do: :member

  defp location_slot(true, name), do: {:location, name}
  defp location_slot(false, _name), do: :member

  defp in_type({:ok, member}, tag, _part, [], _scope), do: {:member, tag, member}

  # M5-9: `t1.acc.[n]`, a member's bit whose number a tag holds, as `t1.acc.3` is a member's
  # bit, logic writing it where it may write the member.
  defp in_type({:ok, member}, tag, _part, ["[" <> <<d, _::binary>> = bracketed], _scope)
       when d in ?0..?9 or d == ?-,
       do:
         past({literal_number(bracketed), ""}, bits(member.type), {tag, member}, "[" <> bracketed)

  defp in_type({:ok, member}, tag, _part, ["[" <> bracketed], {tags, _members}),
    do: member_tag_bit(bits(member.type), {tag, member}, numbered_by(bracketed), tags)

  defp in_type({:ok, member}, tag, _part, [next], _scope),
    do: past(Integer.parse(next), bits(member.type), {tag, member}, next)

  defp in_type({:ok, member}, tag, _part, _deeper, _scope), do: {:too_deep, tag, member}
  defp in_type(:error, tag, part, _deeper, _scope), do: {:unknown_member, tag, part}

  defp member_tag_bit(nil, {tag, member}, _index, _tags), do: {:member_bit, tag, member}

  defp member_tag_bit(_width, {tag, %Member{} = member}, index, tags),
    do:
      {:tag_bit, {:member, tag, %Member{member | name: "#{member.name}.[#{index}]", type: :bool}},
       index, Map.fetch(tags, index)}

  # `t1.acc.3` is bit access of a member, as `d.3` is of a tag, since M5-8 a bool member of
  # that name, logic writing it where it may write the member; `t1.acc.3.x` goes too deep.
  defp past({n, ""}, width, {tag, member}, part) when is_integer(width),
    do: member_in_width(n >= 0 and n < width, {tag, member}, {n, width}, part)

  defp past({_bit, ""}, nil, {tag, member}, _part), do: {:member_bit, tag, member}
  defp past(_not_a_bit, _width, {tag, member}, _part), do: {:too_deep, tag, member}

  defp member_in_width(true, {tag, %Member{} = member}, _n, part),
    do: {:member, tag, %Member{member | name: "#{member.name}.#{part}", type: :bool}}

  defp member_in_width(false, {tag, member}, {n, width}, _part),
    do: {:past_width, "#{tag.name}.#{member.name}", member.type, {n, width, nil}}

  defp bit_of({n, ""}, width, tag, part) when is_integer(width),
    do: in_width(n >= 0 and n < width, tag, {n, width}, part)

  defp bit_of(_no_bit, _width, tag, part), do: {:no_members, tag, part}

  defp in_width(true, %Tag{} = tag, _n, part),
    do: {:ok, %Tag{tag | name: "#{tag.name}.#{part}", type: :bool}}

  defp in_width(false, tag, {n, width}, _part),
    do: {:past_width, tag.name, tag.type, {n, width, tag}}

  # The width of a type whose bits a program may name, an integer's or a bit string's, or
  # nil: a bool is one bit, and an instance has members.
  defp bits(type) when is_elementary(type), do: of_bits(Declarations.kind(type), type)
  defp bits(_type), do: nil

  defp of_bits(:boolean, _type), do: nil
  # M5-10 (decision 155): a real has no bits a program may name.
  defp of_bits(:real, _type), do: nil
  defp of_bits(_integer_or_bits, type), do: Declarations.width(type)

  defp beyond({_bit, ""}, tag, _part), do: {:past_bit, tag}
  defp beyond(_not_a_bit, tag, part), do: {:no_members, tag, part}

  # take_operands/3 never takes a mnemonic, so a reserved operand is a section or type word.
  defp resolve(:type, _, _slot, {:name, line, name}, {_, word}, diagnostics),
    do: [diagnostic(line, "`#{word}` expects a tag, found the type `#{name}`") | diagnostics]

  defp resolve(:section, _, _slot, {:name, line, name}, {_, word}, diagnostics),
    do: [diagnostic(line, "`#{word}` expects a tag, found the keyword `#{name}`") | diagnostics]

  # M6-1: `retain` and `non_retain` are keywords too (decision 267).
  defp resolve(:qualifier, _, _slot, {:name, line, name}, {_, word}, diagnostics),
    do: [diagnostic(line, "`#{word}` expects a tag, found the keyword `#{name}`") | diagnostics]

  # The slot an undeclared name is first used in says how the note offers to declare it.
  defp resolve(nil, :error, slot, {:name, line, name}, _at, diagnostics),
    do: [{:undeclared, line, name, slot} | diagnostics]

  # A member of an undeclared name reports the name, once, however many members are used.
  # A name shaped like a location, `panel.i.0`, is named as one (docs/organisation.md §4.7:
  # each wrong reading of `.` gets a diagnostic that names it), once a device.
  defp resolve(nil, {:undeclared, head}, _slot, {:name, line, name}, _at, diagnostics),
    do: [{:undeclared, line, head, located(String.split(name, "."), name)} | diagnostics]

  defp resolve(nil, {:reserved, reserved, head}, _slot, {:name, line, name}, _at, diagnostics) do
    message =
      "`#{name}` begins with `#{head}`, #{reserved_as(reserved)}, which cannot name a tag"

    [diagnostic(line, message) | diagnostics]
  end

  # M5-11 (decision 151): an array is read and written by element, never whole: whole-array
  # copy and fill are deferred (§4.12, "Deferred").
  defp resolve(
         nil,
         {:ok, %Tag{type: type} = tag},
         {access, _slot_type},
         {:name, line, _},
         {_, word},
         d
       )
       when is_array(type),
       do: [
         diagnostic(
           line,
           "`#{word}` #{verb(access)} one tag, but `#{tag.name}` is #{a_type(type)}" <>
             "#{declared(tag)}: an instruction takes one of its elements, as in " <>
             "`#{tag.name}[#{Enum.map_join(elem(type, 2), ",", fn _ -> 0 end)}]`"
         )
         | d
       ]

  defp resolve(nil, {:undeclared_array, array}, _slot, {:name, line, _name}, _at, diagnostics),
    do: [{:undeclared, line, array, :element} | diagnostics]

  defp resolve(nil, {:not_an_array, tag}, _slot, {:name, line, name}, _at, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{name}` names an element of `#{tag.name}`, but `#{tag.name}` is " <>
          "#{named_type(tag.type)}#{declared(tag)}, no array"
      )
      | diagnostics
    ]

  defp resolve(nil, {:dimensions, tag, count}, _slot, {:name, line, name}, _at, diagnostics) do
    dims = elem(tag.type, 2)

    [
      diagnostic(
        line,
        "`#{name}` names an element of `#{tag.name}`, #{a_type(tag.type)}#{declared(tag)}, " <>
          "by #{count} #{subscripts(count)}, where it takes #{length(dims)}, one a " <>
          "dimension, as in `#{tag.name}[#{Enum.map_join(dims, ",", fn _ -> 0 end)}]`"
      )
      | diagnostics
    ]
  end

  defp resolve(nil, {:subscript_range, tag, {text, dim, at}}, _slot, {:name, line, name}, _at, d),
    do: [
      diagnostic(
        line,
        "`#{name}`'s subscript `#{text}` is outside #{dimension(length(elem(tag.type, 2)), at)} " <>
          "of `#{tag.name}`, 0 to #{dim - 1}: `#{tag.name}` is #{a_type(tag.type)}#{declared(tag)}"
      )
      | d
    ]

  # M5-14 (decision 154): an instruction that runs an instance runs an element by literal
  # subscripts, so that each element is one instance, run by one instruction, whose preset,
  # one run and edge memory every rule can see; one a tag subscripts would run whichever
  # element the tag names.
  defp resolve(
         nil,
         {:tag_element, {:ok, %Tag{type: %FbType{}}}, _found},
         {:instance, _type},
         {:name, line, name},
         {_, word},
         d
       ),
       do: [diagnostic(line, subscripted_instance(word, name)) | d]

  # M5-12 (decision 152): an element a tag subscripts is checked as the element it reads and
  # writes, and each subscript's tag as an integer that a scan reads.
  defp resolve(nil, {:tag_element, element, found}, slot, {:name, line, name} = operand, at, d),
    do: resolve(nil, element, slot, operand, at, subscripted_by(found, {line, name}, d))

  # An instance is named whole only where an instruction runs it; anywhere else, by one of
  # its members, which the message suggests when one would fit the slot.
  defp resolve(nil, {:ok, %Tag{type: %FbType{name: type}}}, {:instance, type}, _, _, diagnostics),
    do: diagnostics

  # M3-1: a slot of several types, a counter's, each the kind of instance it takes: since
  # M5-5 a typed counter is of its kind's, `ctu_int` a `ctu`'s (Logex.FbType.family/1).
  defp resolve(
         nil,
         {:ok, %Tag{type: %FbType{} = fb} = tag},
         {:instance, [_ | _] = types} = slot,
         operand,
         at,
         diagnostics
       ),
       do: of_kind(FbType.family(fb) in types, {tag, fb}, slot, {operand, at}, diagnostics)

  defp resolve(
         nil,
         {:ok, %Tag{type: %FbType{} = type} = tag},
         {access, slot_type},
         {:name, line, _},
         {_, word},
         diagnostics
       ) do
    message =
      "`#{word}` #{verb(access)} #{a_type(slot_type)}, but `#{tag.name}` is " <>
        "#{Declarations.instance_of(type)}#{declared(tag)}" <>
        example(fitting(access, slot_type, type), tag)

    [diagnostic(line, message) | diagnostics]
  end

  defp resolve(nil, {:ok, tag}, {access, type}, {:name, line, _}, {_, word}, diagnostics),
    do:
      diagnostics
      |> check_type(access, type, tag, {line, word})
      |> check_access(access, tag, {line, word})

  defp resolve(nil, {:member, tag, member}, slot, {:name, line, name}, {_, word}, diagnostics),
    do:
      diagnostics
      |> check_member_type(slot, name, member, {line, word})
      |> check_member_write(slot, tag, name, member, {line, word})

  # Matched on the member's own name: on the whole name, every member of `t1` shares `t1.`,
  # and IEC's `t1.et` would come out nearest to `t1.tt`. Decision 520 (c, RV-20): offered
  # among the first hundred names the text cannot find, its type's members listed by each
  # of those that offers none and after them once a type (`Logex.Declarations.offered/1`),
  # and read only where a message needs them.
  defp resolve(nil, {:unknown_member, tag, part}, _slot, {:name, line, name}, _at, diagnostics) do
    names = fn -> Enum.map(FbType.public(tag.type), & &1.name) end
    member = "`#{name}` is not a member of `#{tag.name}`, #{Declarations.instance_of(tag.type)}"

    message =
      Declarations.offer(
        part,
        names,
        &"#{tag.name}.#{&1}",
        "members",
        &members(&1, member, {tag.type.name, names})
      )

    [diagnostic(line, message) | diagnostics]
  end

  defp resolve(nil, {:no_members, tag, part}, _slot, {:name, line, name}, _at, diagnostics),
    do: [diagnostic(line, no_members(bit_number(part), name, tag)) | diagnostics]

  # M5-9 (decision 160): a bit whose number a tag holds is checked as the bool it reads and
  # writes, and its number's tag as an integer that a scan reads.
  defp resolve(nil, {:tag_bit, bit, index, found}, slot, {:name, line, name} = operand, at, d),
    do: resolve(nil, bit, slot, operand, at, numbered(found, index, {line, name}, d))

  defp resolve(nil, {:no_bits, word, type, tag}, _slot, {:name, line, name}, _at, diagnostics),
    do: [diagnostic(line, no_bits(name, word, type, tag)) | diagnostics]

  defp resolve(
         nil,
         {:past_width, word, type, {n, width, tag}},
         _slot,
         {:name, line, name},
         _at,
         d
       ),
       do: [
         diagnostic(
           line,
           "`#{name}` names bit #{n} of `#{word}`, #{a_type(type)}#{declared_of(tag)}, " <>
             "which has bits 0 to #{width - 1}"
         )
         | d
       ]

  defp resolve(nil, {:past_bit, tag}, _slot, {:name, line, name}, _at, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{name}` goes too deep: `#{tag.name}` is #{a_type(tag.type)}, which has no members"
      )
      | diagnostics
    ]

  defp resolve(nil, {:member_bit, tag, member}, _slot, {:name, line, name}, _at, diagnostics),
    do: [diagnostic(line, bit(name, "#{tag.name}.#{member.name}", member.type)) | diagnostics]

  defp resolve(nil, {:too_deep, tag, member}, _slot, {:name, line, name}, _at, diagnostics) do
    message =
      "`#{name}` goes too deep: `#{tag.name}.#{member.name}` is #{a_type(member.type)}, " <>
        "which has no members"

    [diagnostic(line, message) | diagnostics]
  end

  defp named_type(%FbType{} = type), do: Declarations.instance_of(type)
  defp named_type(type), do: a_type(type)

  defp subscripts(1), do: "subscript"
  defp subscripts(_count), do: "subscripts"

  defp dimension(1, _at), do: "the elements"
  defp dimension(_dims, 1), do: "the first dimension"
  defp dimension(_dims, 2), do: "the second dimension"
  defp dimension(_dims, 3), do: "the third dimension"

  defp of_kind(true, _tag, _slot, _at, diagnostics), do: diagnostics

  defp of_kind(
         false,
         {tag, type},
         {:instance, types},
         {{:name, line, _}, {_, word}},
         diagnostics
       ),
       do: [
         diagnostic(
           line,
           "`#{word}` runs #{a_type(types)}, but `#{tag.name}` is " <>
             "#{Declarations.instance_of(type)}#{declared(tag)}" <>
             both_ways("ctud" in types, type, tag)
         )
         | diagnostics
       ]

  # Decision 192: a slot that runs several kinds, a counter's, names every type word it
  # runs wherever a message names the slot, in a fixed order: the plain words first, then
  # each width in the type table's order, each width's kinds in the slot's order, `ctu`'s
  # "a ctu, ctud, ctu_int, ctud_int, …"; an alias, which names a plain word's very type, is
  # left out. Since M5-6 a timer's slot, of one kind, `["ton"]`, names its kind's two types
  # so, the plain timer's word first and then the long timer's, of a lint: "a ton or
  # ton_ltime".
  defp run_words(kinds) do
    words =
      for {word, type} <- FbType.builtins(),
          type.name == word,
          FbType.family(type) in kinds,
          do: {run_order(FbType.rules(type).counts, FbType.family(type), kinds), word}

    [first | rest] = for {_order, word} <- Enum.sort(words), do: word
    listed_or([Declarations.a_or_an(first) | rest])
  end

  @counts Enum.with_index(Declarations.integers())

  defp run_order(:dint, family, kinds), do: {0, 0, Enum.find_index(kinds, &(&1 == family))}

  defp run_order(counts, family, kinds),
    do: {1, Keyword.fetch!(@counts, counts), Enum.find_index(kinds, &(&1 == family))}

  defp listed_or([one]), do: one

  defp listed_or(words),
    do: Enum.join(Enum.drop(words, -1), ", ") <> " or " <> List.last(words)

  # A counter of the other kind is one declaration from one that counts both ways, of its
  # own type since M5-5: a `ctd_int` from a `ctud_int`. Since M5-6 a timer's slot runs a
  # list too, and a counter given to it is told no such thing.
  defp both_ways(true, %FbType{name: name, body: nil} = type, tag),
    do: one_way(FbType.family(type), name, tag)

  defp both_ways(_counter_slot, _type, _tag), do: ""

  # M5-14: an element of an array of counters is told its array's declaration.
  defp one_way(kind, name, %Tag{initial: {:sized, dims}} = tag) when kind in ["ctu", "ctd"] do
    {array, _subscripts} = Logex.Name.element(tag.name)

    ": #{Declarations.a_or_an(name)} only counts #{way(kind)}; declare its array " <>
      "`var #{array} #{String.replace_prefix(name, kind, "ctud")}[#{Enum.join(dims, ",")}]` " <>
      "to count both ways"
  end

  defp one_way(kind, name, tag) when kind in ["ctu", "ctd"],
    do:
      ": #{Declarations.a_or_an(name)} only counts #{way(kind)}; declare it " <>
        "`var #{tag.name} #{String.replace_prefix(name, kind, "ctud")}` to count both ways"

  defp one_way(_kind, _name, _tag), do: ""

  defp way("ctu"), do: "up"
  defp way("ctd"), do: "down"

  # A user block may show no member outside it (M2-5). Its members are a list
  # `Logex.Declarations.offered/1` gives once after the hundred, a type's.
  defp members("", member, {type, names}),
    do: Declarations.listing(member, {:members, type}, fn -> members(names.()) end)

  defp members(suggestion, member, _names), do: member <> suggestion

  defp members([]), do: ": it has none that logic outside it may name"
  defp members(names), do: ": its members are " <> listed(Enum.map(names, &"`#{&1}`"))

  # Decision 636 (RV-34): a list of names a diagnostic gives, a block's members or those
  # logic may write, tells the first hundred and a count (`Logex.Declarations.named/4`).
  defp listed(names), do: Declarations.named(names, & &1)

  defp reserved_as(:mnemonic), do: "an instruction"
  defp reserved_as(:type), do: "a type"
  defp reserved_as(:section), do: "a keyword"
  defp reserved_as(:qualifier), do: "a keyword"

  # `word.3` is PLAN.md §5's bit access, landed with M5-8: here a bit of a bool.
  defp no_members({_bit, ""}, name, tag), do: bit(name, tag.name, tag.type)

  defp no_members(_not_a_bit, name, tag),
    do:
      "`#{name}` names a member of `#{tag.name}`, but `#{tag.name}` is #{a_type(tag.type)}" <>
        "#{declared(tag)}: only an instance of a function block has members"

  # Bit access reaches a bit of an integer or a bit string (M5-8); a bool is one bit, and
  # has none.
  defp bit(name, word, type),
    do: "`#{name}` names a bit of `#{word}`, #{a_type(type)}, which has no bits"

  defp no_bits(name, word, %FbType{} = type, tag),
    do:
      "`#{name}` names a bit of `#{word}`, but `#{word}` is " <>
        "#{Declarations.instance_of(type)}#{declared(tag)}: only an integer or a bit string " <>
        "has bits"

  defp no_bits(name, word, type, _tag), do: bit(name, word, type)

  # M5-9 (decision 160): the tag a bit number is held in is declared, and of an integer
  # type, any width, which a scan reads as the bit's number; never an expression, which the
  # lexer has no form for.
  defp numbered({:ok, %Tag{type: type} = tag}, _index, at, diagnostics)
       when is_elementary(type),
       do: numbered_class(Declarations.in_class?(type, :any_int), tag, at, diagnostics)

  defp numbered({:ok, %Tag{} = tag}, _index, {line, name}, diagnostics),
    do: [diagnostic(line, not_a_number(name, tag)) | diagnostics]

  defp numbered(:error, index, {line, name}, diagnostics),
    do: unnumbered(Declarations.reserved(index), index, {line, name}, diagnostics)

  defp numbered_class(true, _tag, _at, diagnostics), do: diagnostics

  defp numbered_class(false, tag, {line, name}, diagnostics),
    do: [diagnostic(line, not_a_number(name, tag)) | diagnostics]

  defp unnumbered(nil, index, {line, _name}, diagnostics),
    do: [{:undeclared, line, index, :bit_number} | diagnostics]

  defp unnumbered(reserved, index, {line, name}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{name}` takes its bit number from `#{index}`, #{reserved_as(reserved)}, which " <>
          "cannot name a tag"
      )
      | diagnostics
    ]

  # M5-12 (decision 152): each subscript a tag holds, declared and of an integer type, of
  # any width; a bit string's value is a number once converted, as a bit number's is.
  defp subscripted_by(found, at, diagnostics),
    do: Enum.reduce(found, diagnostics, &subscript_by(&1, at, &2))

  defp subscript_by({_text, {:ok, %Tag{type: type} = tag}}, at, diagnostics)
       when is_elementary(type),
       do: subscript_class(Declarations.in_class?(type, :any_int), tag, at, diagnostics)

  defp subscript_by({_text, {:ok, %Tag{} = tag}}, {line, name}, diagnostics),
    do: [diagnostic(line, not_a_subscript(name, tag)) | diagnostics]

  defp subscript_by({text, :error}, at, diagnostics),
    do: unsubscripted(Declarations.reserved(text), text, at, diagnostics)

  defp subscript_class(true, _tag, _at, diagnostics), do: diagnostics

  defp subscript_class(false, tag, {line, name}, diagnostics),
    do: [diagnostic(line, not_a_subscript(name, tag)) | diagnostics]

  defp unsubscripted(nil, text, {line, _name}, diagnostics),
    do: [{:undeclared, line, text, :subscript} | diagnostics]

  defp unsubscripted(reserved, text, {line, name}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{name}` takes a subscript from `#{text}`, #{reserved_as(reserved)}, which cannot " <>
          "name a tag"
      )
      | diagnostics
    ]

  defp not_a_subscript(name, %Tag{type: %FbType{} = type} = tag),
    do:
      "`#{name}` takes a subscript from `#{tag.name}`, but `#{tag.name}` is " <>
        "#{Declarations.instance_of(type)}#{declared(tag)}: a subscript is a literal or a tag " <>
        "of an integer type"

  defp not_a_subscript(name, %Tag{type: type} = tag) when is_array(type),
    do:
      "`#{name}` takes a subscript from `#{tag.name}`, #{a_type(type)}#{declared(tag)}, " <>
        "which is no integer: a subscript is a literal or a tag of an integer type, never an " <>
        "array or one of its elements"

  defp not_a_subscript(name, %Tag{type: type} = tag),
    do:
      "`#{name}` takes a subscript from `#{tag.name}`, #{a_type(type)}#{declared(tag)}, " <>
        "which is no integer: a subscript is a literal or a tag of an integer type" <>
        number_conversion(Declarations.kind(type), type)

  defp not_a_number(name, %Tag{type: %FbType{} = type} = tag),
    do:
      "`#{name}` takes its bit number from `#{tag.name}`, but `#{tag.name}` is " <>
        "#{Declarations.instance_of(type)}#{declared(tag)}: a bit number is held in a tag " <>
        "of an integer type"

  # RV-2 (H5's fourth root): an array, or an array of instances, holds no one number, told
  # as a subscript held in one is, where it reached an elementary type's conversion.
  defp not_a_number(name, %Tag{type: type} = tag) when is_array(type),
    do:
      "`#{name}` takes its bit number from `#{tag.name}`, #{a_type(type)}#{declared(tag)}, " <>
        "which is no integer: a bit number is held in a tag of an integer type, never an " <>
        "array or one of its elements"

  defp not_a_number(name, %Tag{type: type} = tag),
    do:
      "`#{name}` takes its bit number from `#{tag.name}`, #{a_type(type)}#{declared(tag)}, " <>
        "which is no integer: a bit number is held in a tag of an integer type" <>
        number_conversion(Declarations.kind(type), type)

  # A bit string's value is a number once converted, by its own width's unsigned integer.
  defp number_conversion(:bit_string, type),
    do:
      ", so convert it first, with `#{Declarations.conversion(type, Declarations.unsigned_of(type))}`"

  defp number_conversion(_kind, _type), do: ""

  # The member to suggest for an instance named whole: one of the slot's type that the slot
  # may use, a value the block sets for a read, one logic may write for a write.
  defp fitting(:write, slot_type, type), do: of_type(FbType.writable(type), slot_type)

  defp fitting(_access, slot_type, type),
    do: of_type(Enum.filter(FbType.public(type), &(&1.role == :output)), slot_type)

  defp of_type(members, :any), do: List.first(members)

  defp of_type(members, class) when is_class(class),
    do: Enum.find(members, &(is_elementary(&1.type) and Declarations.in_class?(&1.type, class)))

  defp of_type(members, slot_type), do: Enum.find(members, &(&1.type == slot_type))

  defp example(nil, _tag), do: ""
  defp example(member, tag), do: ": name one of its members, as in `#{tag.name}.#{member.name}`"

  defp a_type(:any), do: "a value"
  defp a_type(class) when is_class(class), do: Declarations.a_class(class)
  defp a_type([_ | _] = kinds), do: run_words(kinds)
  defp a_type(type) when is_array(type), do: Declarations.a_type(type)
  defp a_type(type), do: Declarations.a_or_an(to_string(type))

  defp check_member_type(diagnostics, {_access, :any}, _name, _member, _at), do: diagnostics

  # M5-4: a slot of a generic type takes a member of any of its types, which classed/3 then
  # holds to the instruction's other operands.
  defp check_member_type(diagnostics, {access, class}, name, member, at) when is_class(class),
    do:
      member_widened(
        of_class?(member.type, class),
        diagnostics,
        {access, class},
        {name, member},
        at
      )

  defp check_member_type(diagnostics, {_access, type}, _name, %Member{type: type}, _at),
    do: diagnostics

  defp check_member_type(diagnostics, {access, type}, name, member, {_line, word} = at),
    do:
      member_widened(
        widened?(Map.get(@conversions, String.downcase(word)), access, member.type, type),
        diagnostics,
        {access, type},
        {name, member},
        at
      )

  defp member_widened(true, diagnostics, _slot, _member, _at), do: diagnostics

  defp member_widened(false, diagnostics, {access, type}, {name, member}, {line, word}),
    do: [
      diagnostic(
        line,
        "`#{word}` #{verb(access)} #{a_type(type)}, but `#{name}` is #{a_type(member.type)}" <>
          converted(word, access, member.type, type, name)
      )
      | diagnostics
    ]

  defp of_class?(type, class) when is_elementary(type), do: Declarations.in_class?(type, class)
  defp of_class?(_type, _class), do: false

  # Decision 176: a conversion's source widens as an input of IEC's typed functions does,
  # `ADD_REAL` taking an INT (Ed 3 Table 21, Example 2): `dint_to_int` takes an sint, an
  # int or a usint, any type Figure 11 widens into a dint, as it takes a dint; its
  # destination stays exact, and every other fixed slot takes its own type.
  defp widened?({_symbol, _signature}, :value, found, type) when is_elementary(found),
    do: Declarations.widens?(found, type)

  defp widened?(_not_a_conversion, _access, _found, _type), do: false

  # Decision 4: members are read anywhere, and logic writes only those its type allows.
  defp check_member_write(
         diagnostics,
         {:write, _},
         tag,
         name,
         %Member{write: false},
         {line, word}
       ) do
    [diagnostic(line, "`#{word}` writes `#{name}`, but " <> unwritable(tag, name)) | diagnostics]
  end

  defp check_member_write(diagnostics, _slot, _tag, _name, _member, _at), do: diagnostics

  # Decision 9 for a ton; decision 33 for a user block: logic outside it writes none of its
  # members, which only its body writes.
  defp unwritable(%Tag{type: type} = tag, _name),
    do: unwritable(FbType.writable(type), type, tag)

  defp unwritable([], type, tag),
    do: "`#{tag.name}` is #{Declarations.instance_of(type)}, whose members only its body writes"

  defp unwritable(writable, type, _tag),
    do:
      "logic may write only #{listed(Enum.map(writable, &"`.#{&1.name}`"))} of " <>
        Declarations.a_or_an(type.name)

  defp check_type(diagnostics, _access, :any, _tag, _at), do: diagnostics

  defp check_type(diagnostics, access, class, tag, at) when is_class(class),
    do: tag_widened(of_class?(tag.type, class), diagnostics, {access, class}, tag, at)

  defp check_type(diagnostics, _access, type, %Tag{type: type}, _at), do: diagnostics

  defp check_type(diagnostics, access, type, tag, {_line, word} = at),
    do:
      tag_widened(
        widened?(Map.get(@conversions, String.downcase(word)), access, tag.type, type),
        diagnostics,
        {access, type},
        tag,
        at
      )

  defp tag_widened(true, diagnostics, _slot, _tag, _at), do: diagnostics

  defp tag_widened(false, diagnostics, {access, type}, tag, {line, word}) do
    message =
      "`#{word}` #{verb(access)} #{a_type(type)}, but `#{tag.name}` is " <>
        "#{a_type(tag.type)}#{declared(tag)}" <> converted(word, access, tag.type, type, tag.name)

    [diagnostic(line, message) | diagnostics]
  end

  # M5-3 (decision 148): a conversion's own slot is told the conversion that does the whole
  # job, from the type found or into it, or `move` where the two are one type. Since M5-4
  # every other slot that takes an integer takes a generic type, which classed/3 holds to
  # the instruction's other operands, so a fixed slot given another type, a bool's given an
  # integer, has no conversion to name.
  # M5-8 (decision 155): a bit string where a class that holds none is wanted, `add`'s
  # number, is told the conversion through its own width's unsigned integer, the integer
  # IEC compares it as, `word_to_uint` before a read and `uint_to_word` after a write
  # (decision 713); any other type outside the class, a bool, has none to name.
  defp converted(_word, access, found, class, _name)
       when is_class(class) and is_elementary(found),
       do: classless(Declarations.kind(found), access, found, class)

  defp converted(_word, _access, _found, class, _name) when is_class(class), do: ""

  defp converted(word, access, found, _type, name),
    do: converting(Map.get(@conversions, String.downcase(word)), access, found, name)

  defp classless(_kind, :write, _found, :any_real),
    do: ": a square root is a real's, so declare it a real or an lreal"

  defp classless(:bit_string, :write, found, class),
    do:
      ": #{a_type(found)} is a bit string, not #{a_type(class)}: compute in an integer and " <>
        "convert the result, with `#{Declarations.conversion(Declarations.unsigned_of(found), found)}`"

  defp classless(:bit_string, _read, found, class),
    do:
      ": #{a_type(found)} is a bit string, not #{a_type(class)}: convert it first, with " <>
        "`#{Declarations.conversion(found, Declarations.unsigned_of(found))}`"

  defp classless(_kind, _access, _found, _class), do: ""

  # M5-15: a truncation's slot is told the truncation that does the whole job, never the
  # conversion that rounds: a source of the other real `lreal_trunc_int`, and a destination
  # of another integer type `real_trunc_dint`; a source of an integer or a bit string is
  # told its conversion, which truncates nothing it holds. Since decision 260 a destination
  # of a real type is told that a truncation writes an integer, to declare it the integer
  # type this one writes, or to keep the real with `move`, or where the truncation's real
  # does not widen into it, the conversion that rounds into it, `lreal_to_real`.
  defp converting({symbol, [{:value, from}, {:write, to}]}, :write, found, name)
       when is_map_key(@truncating, symbol) and found in @reals,
       do:
         ": a truncation writes an integer, so declare `#{name}` #{a_type(to)}, or use " <>
           "`#{kept_real(Declarations.widens?(from, found), from, found)}` to keep the real"

  defp converting({symbol, [{:value, from}, {:write, to}]}, access, found, _name)
       when is_map_key(@truncating, symbol),
       do: instead(truncation_of(access, found, {from, to}))

  defp converting({_symbol, [{:value, from}, {:write, to}]}, access, found, _name),
    do: instead(conversion_of(access, found, {from, to}))

  defp converting(nil, _access, _found, _name), do: ""

  defp kept_real(true, _from, _found), do: "move"
  defp kept_real(false, from, found), do: Declarations.conversion(from, found)

  defp truncation_of(:write, found, {from, _to}) when is_map_key(@truncated_into, found),
    do: {"#{from}_trunc_#{found}", found, from}

  defp truncation_of(:value, found, {_from, to}) when found in @reals,
    do: {"#{found}_trunc_#{to}", found, to}

  defp truncation_of(access, found, from_to), do: conversion_of(access, found, from_to)

  defp conversion_of(:write, found, {from, _to}),
    do: {Declarations.conversion(from, found), found, from}

  defp conversion_of(_read, found, {_from, to}),
    do: {Declarations.conversion(found, to), found, to}

  defp instead({nil, same, same}), do: ": use `move`"
  defp instead({nil, _found, _type}), do: ""
  defp instead({conversion, _found, _type}), do: ": use `#{conversion}`"

  defp verb(:write), do: "writes"
  defp verb(:instance), do: "runs"
  defp verb(_access), do: "reads"

  # IEC's rule for VAR_INPUT: "not modifiable within organization unit" (docs/naming.md).
  defp check_access(diagnostics, :write, %Tag{section: :var_input} = tag, {line, word}) do
    message =
      "`#{word}` writes `#{tag.name}`, a var_input#{declared(tag)}: logic must not write an input"

    [diagnostic(line, message) | diagnostics]
  end

  defp check_access(diagnostics, _access, _tag, _at), do: diagnostics

  defp declared(%Tag{line: nil}), do: ""
  defp declared(%Tag{line: line}), do: " (declared on line #{line})"

  defp declared_of(nil), do: ""
  defp declared_of(tag), do: declared(tag)

  # A literal by its value, which every rule judges, and as written, which every message
  # quotes (decision 202).
  defp typed(_access, {:int_lit, _, value} = literal, _scope), do: {:literal, value, literal}
  defp typed(_access, {:int_lit, _, value, _} = literal, _scope), do: {:literal, value, literal}
  # M5-10: a real literal so, by its float.
  defp typed(_access, {:real_lit, _, value} = literal, _scope), do: {:literal, value, literal}
  defp typed(_access, {:real_lit, _, value, _} = literal, _scope), do: {:literal, value, literal}

  defp typed(access, {:name, _, name}, scope), do: typed_ref(access, lookup(name, scope))

  # A member stands in as a tag of its type. An instance named whole, and a member written
  # that logic may not write, were reported by resolve/6 and are not looked at again.
  defp typed_ref(access, {:tag_bit, bit, _index, _found}), do: typed_ref(access, bit)
  defp typed_ref(access, {:tag_element, element, _found}), do: typed_ref(access, element)
  defp typed_ref(_access, {:ok, %Tag{type: %FbType{}}}), do: nil
  # M5-11: an array named whole, reported by resolve/6.
  defp typed_ref(_access, {:ok, %Tag{type: type}}) when is_array(type), do: nil
  defp typed_ref(_access, {:ok, %Tag{} = tag}), do: tag
  defp typed_ref(:write, {:member, _tag, %Member{write: false}}), do: nil

  defp typed_ref(_access, {:member, tag, member}),
    do: %Tag{name: "#{tag.name}.#{member.name}", type: member.type, section: :var}

  defp typed_ref(_access, _unresolved), do: nil

  # The `:any` operands of one instruction, `move`'s source and then its destination: the
  # instruction computes in its destination's type, so the source must be of a type Ed 3
  # Figure 11 widens into it (M5-3, decision 147), and a literal must fit the tag it goes
  # into. Anything else was reported already, or is not a tag.
  defp unify([%Tag{type: from} = source, %Tag{type: to} = destination], at, diagnostics)
       when is_elementary(from) and is_elementary(to),
       do: widens(Declarations.widens?(from, to), source, destination, at, diagnostics)

  defp unify([{:literal, value, literal}, %Tag{type: type} = tag], at, diagnostics)
       when is_zero_real(literal),
       do:
         fits(
           Declarations.holds?(type, value) and not Parser.underflowed?(literal),
           literal,
           tag,
           at,
           diagnostics
         )

  defp unify([{:literal, value, literal}, %Tag{type: type} = tag], at, diagnostics),
    do: fits(Declarations.holds?(type, value), literal, tag, at, diagnostics)

  defp unify(_typed, _at, diagnostics), do: diagnostics

  defp widens(true, _source, _destination, _at, diagnostics), do: diagnostics

  defp widens(false, source, destination, {line, word}, diagnostics) do
    message =
      "`#{word}` writes `#{source.name}`, #{a_type(source.type)}, into `#{destination.name}`, " <>
        "#{a_type(destination.type)}: #{a_type(source.type)} does not widen into " <>
        "#{a_type(destination.type)}" <>
        conversion_of(Declarations.conversion(source.type, destination.type))

    [diagnostic(line, message) | diagnostics]
  end

  defp conversion_of(nil), do: ", and logex has no conversion between them"
  defp conversion_of(conversion), do: ", so convert it with `#{conversion}`"

  # M5-4 (decisions 145, 146 and 147): the operands of an instruction whose slots take a
  # generic type, ANY_NUM or ANY_INT, held together, so that a three-operand `add` is
  # checked whole. Where it writes a destination of the class, it computes in that type,
  # as IEC's typed `ADD_<type>`: each source tag must be of a type Ed 3 Figure 11 widens
  # into it, told the conversion that bridges them where it is not, and a literal must fit
  # it. A comparison writes nothing: two integers compare by value whatever their types, so
  # a tag needs nothing of the other operand; a literal beside a tag must fit the tag's
  # type (decision 183), and one beside a literal some integer type, the class's whole
  # range, as must one whose destination is not of the class or is not resolved, reported
  # already. `neg` into an unsigned destination is refused (decision
  # 145): such a type holds no negative value, so its only results would be 0 and a wrap.
  # Since M5-8 the operands of each class are held together apart from the others', in
  # the order their classes first come, so a shift's count, ANY_INT, is no source of the
  # type its bit string computes in.
  # Every instruction but a shift holds one class, held with no grouping, so that it
  # checks in what it did before M5-8.
  defp classed([], _at, diagnostics), do: diagnostics

  # M5-10: `sqrt` writes a real, IEC's ANY_REAL, its slot told so by check_type/5, and
  # reads any number, which computes in its destination's real as `add`'s sources do; a
  # destination of no real type has been reported, and its source is held to the class
  # alone.
  defp classed(
         [{:value, :any_num, _} = source, {:write, :any_real, %Tag{type: type} = tag}],
         at,
         diagnostics
       )
       when type in @reals,
       do: class_held(:any_num, [source, {:write, :any_num, tag}], at, diagnostics)

  defp classed([{:value, :any_num, _} = source, {:write, :any_real, _}], at, diagnostics),
    do: class_held(:any_num, [source], at, diagnostics)

  defp classed([{_access, class, _typed} | _] = operands, at, diagnostics),
    do: of_classes(one_class?(operands, class), class, operands, {at, diagnostics})

  defp one_class?([{_access, class, _typed} | rest], class), do: one_class?(rest, class)
  defp one_class?([], _class), do: true
  defp one_class?(_other, _class), do: false

  defp of_classes(true, class, operands, {at, diagnostics}),
    do: class_held(class, operands, at, diagnostics)

  defp of_classes(false, _class, operands, {at, diagnostics}) do
    classes = operands |> Enum.map(&elem(&1, 1)) |> Enum.uniq()

    Enum.reduce(classes, diagnostics, fn class, diagnostics ->
      class_held(class, Enum.filter(operands, &(elem(&1, 1) == class)), at, diagnostics)
    end)
  end

  defp class_held(class, operands, at, diagnostics) do
    {writes, reads} = Enum.split_with(operands, &match?({:write, _class, _typed}, &1))
    compared(writes, reads, class, at, diagnostics)
  end

  # Decision 183: a comparison, which writes nothing, holds a literal to the type of the
  # tag it is compared with, as IEC's typed `LT_SINT` types its literal: `lt s 200` with an
  # sint `s` can never be false, and is refused. Two literals, or a literal and a tag not
  # resolved, are held to every integer type's values, as M5-4 has it.
  defp compared(
         [],
         [{:value, _, {:literal, _, _} = lit}, {:value, _, %Tag{} = tag}],
         class,
         at,
         d
       ),
       do: against(lit, tag, class, at, d)

  defp compared(
         [],
         [{:value, _, %Tag{} = tag}, {:value, _, {:literal, _, _} = lit}],
         class,
         at,
         d
       ),
       do: against(lit, tag, class, at, d)

  # M5-8 (decision 147's note, §4.12's ninth question): a bit string compares with a bit
  # string, and with an integer tag only through a conversion, the refusal naming both ways,
  # into the bit string's type and out of it, `int_to_word` and `word_to_int`.
  defp compared(
         [],
         [{:value, _, %Tag{type: a} = one}, {:value, _, %Tag{type: b} = other}],
         _class,
         at,
         d
       )
       when is_elementary(a) and is_elementary(b),
       do:
         kinds_met(compared_kinds(Declarations.kind(a), Declarations.kind(b)), one, other, at, d)

  defp compared(writes, reads, class, {_line, word} = at, diagnostics) do
    {diagnostics, computed} =
      negated(symbol_of(word), computed_in(writes, class), reads, at, diagnostics)

    Enum.reduce(reads, diagnostics, &source(&1, computed, at, &2))
  end

  defp compared_kinds(:bit_string, kind) when kind in [:signed, :unsigned], do: :mixed
  defp compared_kinds(kind, :bit_string) when kind in [:signed, :unsigned], do: :mixed
  # M5-10 (decision 147): an integer compares with a real only where Figure 11 widens it
  # into the real's type, and a real with a bit string never, logex having no conversion
  # between them (§4.12, "Conversions").
  defp compared_kinds(:real, kind) when kind in [:signed, :unsigned], do: :real_first
  defp compared_kinds(kind, :real) when kind in [:signed, :unsigned], do: :real_second
  defp compared_kinds(:real, :bit_string), do: :unconverted
  defp compared_kinds(:bit_string, :real), do: :unconverted
  defp compared_kinds(_one, _other), do: :met

  defp kinds_met(:met, _one, _other, _at, diagnostics), do: diagnostics

  defp kinds_met(:real_first, real, integer, at, diagnostics),
    do: real_met(Declarations.widens?(integer.type, real.type), {real, integer}, at, diagnostics)

  defp kinds_met(:real_second, integer, real, at, diagnostics),
    do: real_met(Declarations.widens?(integer.type, real.type), {real, integer}, at, diagnostics)

  defp kinds_met(:unconverted, one, other, {line, word}, diagnostics) do
    message =
      "`#{word}` compares `#{one.name}`, #{a_type(one.type)}#{declared(one)}, with " <>
        "`#{other.name}`, #{a_type(other.type)}#{declared(other)}: a real compares only with " <>
        "a number, and logex has no conversion between a real and a bit string"

    [diagnostic(line, message) | diagnostics]
  end

  defp kinds_met(:mixed, one, other, {line, word}, diagnostics) do
    {bits, integer} = bits_first(Declarations.kind(one.type), one, other)

    message =
      "`#{word}` compares `#{one.name}`, #{a_type(one.type)}#{declared(one)}, with " <>
        "`#{other.name}`, #{a_type(other.type)}#{declared(other)}: a bit string compares " <>
        "only with a bit string, so convert one of them first, with " <>
        "`#{Declarations.conversion(integer.type, bits.type)}` or " <>
        "`#{Declarations.conversion(bits.type, integer.type)}`"

    [diagnostic(line, message) | diagnostics]
  end

  defp real_met(true, _compared, _at, diagnostics), do: diagnostics

  defp real_met(false, {real, integer}, {line, word}, diagnostics) do
    message =
      "`#{word}` compares `#{real.name}`, #{a_type(real.type)}#{declared(real)}, with " <>
        "`#{integer.name}`, #{a_type(integer.type)}#{declared(integer)}: " <>
        "#{a_type(integer.type)} does not widen into #{a_type(real.type)}, so convert it " <>
        "first, with `#{Declarations.conversion(integer.type, real.type)}`"

    [diagnostic(line, message) | diagnostics]
  end

  defp bits_first(:bit_string, bits, integer), do: {bits, integer}
  defp bits_first(_integer, integer, bits), do: {bits, integer}

  defp against(literal, %Tag{type: type} = tag, class, at, diagnostics)
       when is_elementary(type),
       do: held(Declarations.in_class?(type, class), literal, tag, class, at, diagnostics)

  defp against(literal, _tag, class, at, diagnostics),
    do: source({:value, class, literal}, {:class, class}, at, diagnostics)

  # A tag outside the class, a bool, was reported by its slot; its literal is held to the
  # class alone.
  defp held(true, {:literal, value, leaf} = literal, %Tag{type: type} = tag, _class, at, d)
       when is_zero_real(leaf),
       do:
         holds(
           Declarations.holds?(type, value) and not Parser.underflowed?(leaf),
           literal,
           tag,
           at,
           d
         )

  defp held(true, {:literal, value, _} = literal, %Tag{type: type} = tag, _class, at, d),
    do: holds(Declarations.holds?(type, value), literal, tag, at, d)

  defp held(false, literal, _tag, class, at, diagnostics),
    do: source({:value, class, literal}, {:class, class}, at, diagnostics)

  defp holds(true, _literal, _tag, _at, diagnostics), do: diagnostics

  defp holds(false, {:literal, _, literal}, %Tag{type: type} = tag, {line, word}, diagnostics) do
    shown = Parser.spelling(literal)

    message =
      "`#{word}` compares `#{shown}` with `#{tag.name}`, #{a_type(type)}#{declared(tag)}, " <>
        "which never holds it: " <>
        Declarations.literal_misfit(type, Parser.value(literal), "`#{shown}`", :read)

    [diagnostic(line, message) | diagnostics]
  end

  defp computed_in([{:write, class, %Tag{type: type} = tag}], class) when is_elementary(type),
    do: of_class(Declarations.in_class?(type, class), tag, class)

  defp computed_in(_none_or_unresolved, class), do: {:class, class}

  defp of_class(true, tag, _class), do: tag
  defp of_class(false, _tag, class), do: {:class, class}

  defp source(
         {:value, class, %Tag{type: from} = tag},
         %Tag{type: to} = destination,
         at,
         diagnostics
       )
       when is_elementary(from),
       do:
         computes(
           Declarations.in_class?(from, class) and not Declarations.widens?(from, to),
           tag,
           destination,
           at,
           diagnostics
         )

  defp source(
         {:value, _class, {:literal, value, literal}},
         %Tag{type: type} = destination,
         at,
         diagnostics
       )
       when is_zero_real(literal),
       do:
         literal_in(
           Declarations.holds?(type, value) and not Parser.underflowed?(literal),
           literal,
           destination,
           at,
           diagnostics
         )

  defp source(
         {:value, _class, {:literal, value, literal}},
         %Tag{type: type} = destination,
         at,
         diagnostics
       ),
       do: literal_in(Declarations.holds?(type, value), literal, destination, at, diagnostics)

  defp source({:value, _class, {:literal, value, literal}}, {:class, class}, at, diagnostics)
       when is_integer(value),
       do:
         class_literal(value in Declarations.class_range(class), literal, class, at, diagnostics)

  # Decision 240: a literal no double holds but 0.0, `1.0e-400`, beside another literal,
  # `eq 1.0e-400 0.0`, is refused as every other slot refuses it, in decision 228's words,
  # for the lreal two literals are compared in, where until then it was 0.0 and the
  # comparison true on every scan.
  defp source({:value, _class, {:literal, _zero, literal}}, {:class, class}, at, diagnostics)
       when is_zero_real(literal),
       do: underflowed_beside(Parser.underflowed?(literal), literal, class, at, diagnostics)

  # Decision 250: a subnormal literal beside another literal, `gt 1.0e-310 0.0`, is
  # refused as beside a tag (decision 228) and as `1.0e-400` is (decision 240), in the
  # lreal two literals compare in, where until then it compiled as the double it lexes as.
  defp source({:value, _class, {:literal, value, literal}}, {:class, class}, at, diagnostics)
       when is_float(value),
       do:
         subnormal_beside(
           Declarations.class_holds?(class, value) and Logex.Real.flushed?(:lreal, value),
           literal,
           class,
           at,
           diagnostics
         )

  # M5-10: a real literal where no type is known for it, a comparison's beside a literal,
  # held to the class, which takes it where it holds a real.
  defp source({:value, _class, {:literal, value, literal}}, {:class, class}, at, diagnostics),
    do: class_literal(Declarations.class_holds?(class, value), literal, class, at, diagnostics)

  defp source(_operand, _computed, _at, diagnostics), do: diagnostics

  # The words of decision 214's instructions, which compute in their source's type.
  @source_typed ~w(not shl shr rol ror)

  defp computes(false, _source, _destination, _at, diagnostics), do: diagnostics

  # Decision 597 (RV-34): `not` and the shifts compute in their source's type and widen the
  # result into the destination (decision 214), so a source that does not widen into it is
  # told so in those words, where it was told that they compute in the destination's.
  defp computes(true, source, destination, {line, word}, diagnostics)
       when word in @source_typed do
    message =
      "`#{word}` computes in `#{source.name}`'s type, #{a_type(source.type)}#{declared(source)}, " <>
        "and writes its result into `#{destination.name}`, #{a_type(destination.type)}: " <>
        "#{a_type(source.type)} does not widen into #{a_type(destination.type)}" <>
        first_with(Declarations.conversion(source.type, destination.type))

    [diagnostic(line, message) | diagnostics]
  end

  defp computes(true, source, destination, {line, word}, diagnostics) do
    message =
      "`#{word}` computes in `#{destination.name}`'s type, #{a_type(destination.type)}, " <>
        "but `#{source.name}` is #{a_type(source.type)}#{declared(source)}: " <>
        "#{a_type(source.type)} does not widen into #{a_type(destination.type)}" <>
        first_with(Declarations.conversion(source.type, destination.type))

    [diagnostic(line, message) | diagnostics]
  end

  # Decision 206: a bool and an integer, or a bit string into a bool, have no conversion
  # between them, as `move`'s refusal says.
  defp first_with(nil), do: ", and logex has no conversion between them"
  defp first_with(conversion), do: ", so convert it first, with `#{conversion}`"

  defp literal_in(true, _literal, _destination, _at, diagnostics), do: diagnostics

  defp literal_in(false, literal, destination, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` computes in `#{destination.name}`'s type, " <>
          "#{a_type(destination.type)}: " <>
          Declarations.literal_misfit(
            destination.type,
            Parser.value(literal),
            "`#{Parser.spelling(literal)}`"
          )
      )
      | diagnostics
    ]

  defp underflowed_beside(false, literal, class, at, diagnostics),
    do: class_literal(Declarations.class_holds?(class, 0.0), literal, class, at, diagnostics)

  defp underflowed_beside(true, literal, class, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` reads #{a_type(class)}, and compares two literals as lreals: " <>
          Declarations.literal_misfit(:lreal, 0.0, "`#{Parser.spelling(literal)}`", :read)
      )
      | diagnostics
    ]

  defp subnormal_beside(false, literal, class, at, diagnostics),
    do:
      class_literal(
        Declarations.class_holds?(class, Parser.value(literal)),
        literal,
        class,
        at,
        diagnostics
      )

  defp subnormal_beside(true, literal, class, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` reads #{a_type(class)}, and compares two literals as lreals: " <>
          Declarations.literal_misfit(
            :lreal,
            Parser.value(literal),
            "`#{Parser.spelling(literal)}`",
            :read
          )
      )
      | diagnostics
    ]

  defp class_literal(true, _literal, _class, _at, diagnostics), do: diagnostics

  # M5-10: a real literal where the class holds no real, `mod`'s ANY_INT.
  defp class_literal(false, {:real_lit, _, _} = literal, class, at, diagnostics),
    do: real_literal(literal, class, at, diagnostics)

  defp class_literal(false, {:real_lit, _, _, _} = literal, class, at, diagnostics),
    do: real_literal(literal, class, at, diagnostics)

  defp class_literal(false, literal, class, {line, word}, diagnostics) do
    first..last//1 = Declarations.class_range(class)

    message =
      "`#{word}` reads #{a_type(class)}: `#{Parser.spelling(literal)}` is outside #{first} " <>
        "to #{last}, " <>
        "every integer type's values"

    [diagnostic(line, message) | diagnostics]
  end

  defp real_literal(literal, class, {line, word}, diagnostics),
    do: [
      diagnostic(
        line,
        "`#{word}` reads #{a_type(class)}: `#{Parser.spelling(literal)}` is a real, which " <>
          "#{a_type(class)} never is"
      )
      | diagnostics
    ]

  # A `neg` refused for its unsigned destination is told that, and since decision 181 the
  # narrowest signed type its source widens into, or a literal source fits, to declare the
  # destination; its sources are then held to the class only, since no conversion into
  # that destination would make it compile.
  defp negated(:neg, %Tag{type: type} = destination, reads, at, diagnostics),
    do: unsigned(Declarations.kind(type), destination, reads, at, diagnostics)

  defp negated(_symbol, computed, _reads, _at, diagnostics), do: {diagnostics, computed}

  defp unsigned(:unsigned, destination, reads, {line, word}, diagnostics),
    do: {
      [
        diagnostic(
          line,
          "`#{word}` writes `#{destination.name}`, #{a_type(destination.type)}" <>
            "#{declared(destination)}, which holds no negative value: `#{word}` writes a " <>
            "signed type" <> signed_suggested(reads, destination)
        )
        | diagnostics
      ],
      {:class, :any_num}
    }

  defp unsigned(_kind, destination, _reads, _at, diagnostics), do: {diagnostics, destination}

  # The signed integer types, narrowest first, from the one table.
  @signed Enum.sort_by(
            for(type <- Declarations.integers(), Declarations.kind(type) == :signed, do: type),
            &Declarations.width/1
          )

  defp signed_suggested([{:value, _class, %Tag{type: from} = source}], destination)
       when is_elementary(from),
       do: integer_suggested(Declarations.in_class?(from, :any_int), source, destination)

  # Decision 189: a literal source names the narrowest signed type its negation fits, the
  # value `neg` writes, `neg -128 count` an int; and, since the literal is judged in the
  # destination's type, one the literal fits too (decision 195), `neg 128 count` an int.
  defp signed_suggested([{:value, _class, {:literal, value, literal}}], destination),
    do: literal_into(Enum.find(@signed, &both_fit?(&1, value)), {value, literal}, destination)

  defp signed_suggested(_unresolved, _destination), do: ""

  # A source of no integer type, a bool, adds nothing (decision 181): its own diagnostic,
  # that `neg` reads a number, is given.
  defp integer_suggested(true, %Tag{type: from} = source, destination),
    do: widened_into(Enum.find(@signed, &Declarations.widens?(from, &1)), source, destination)

  defp integer_suggested(false, _source, _destination), do: ""

  defp widened_into(nil, %Tag{type: from} = source, destination) do
    widest = List.last(@signed)

    ", and #{a_type(from)} widens into none, so convert `#{source.name}` first, with " <>
      "`#{Declarations.conversion(from, widest)}`, and #{declare(destination, widest)}"
  end

  defp widened_into(type, _source, destination), do: ", so #{declare(destination, type)}"

  defp both_fit?(type, value),
    do: Declarations.fits?(type, value) and Declarations.fits?(type, -value)

  defp literal_into(nil, {value, _literal} = literal, _destination),
    do: none_holds(Enum.any?(@signed, &Declarations.fits?(&1, value)), literal)

  defp literal_into(type, _literal, destination), do: ", so #{declare(destination, type)}"

  # The literal as written, and its negation, which no one wrote, as a value.
  defp none_holds(false, {_value, literal}), do: ", and none holds `#{Parser.spelling(literal)}`"
  defp none_holds(true, {value, _literal}), do: ", and none holds `#{-value}`, its negation"

  defp declare(destination, type), do: "declare `#{destination.name}` #{a_type(type)}"

  defp fits(true, _literal, _tag, _at, diagnostics), do: diagnostics

  defp fits(false, literal, %Tag{type: type} = tag, {line, word}, diagnostics) do
    message =
      "`#{word}` writes `#{Parser.spelling(literal)}` into `#{tag.name}`, " <>
        "#{Declarations.a_type(type)}: " <>
        Declarations.literal_misfit(type, Parser.value(literal), nil)

    [diagnostic(line, message) | diagnostics]
  end

  # An undeclared tag is reported once, at its first use, with the nearest declared name. A
  # program with no declaration line -- one written before M1-3 -- is told how to declare,
  # in its first report only.
  defp undeclared(found, tags, note?) do
    runs = Map.new(for {:undeclared, _, name, {:instance, _} = slot} <- found, do: {name, slot})
    acc = {MapSet.new(), note?}
    {diagnostics, _} = Enum.flat_map_reduce(found, acc, &report(&1, &2, {tags, runs}))
    diagnostics
  end

  # A name an instruction runs anywhere, as `ton` runs a timer, is shown the declaration
  # that fits it, whatever its first use.
  defp report({:undeclared, line, name, slot}, {seen, _} = acc, {tags, runs}),
    do: first_use(MapSet.member?(seen, name), line, {name, Map.get(runs, name, slot)}, tags, acc)

  defp report(%Diagnostic{} = diagnostic, acc, _context), do: {[diagnostic], acc}

  defp first_use(true, _line, _name, _tags, acc), do: {[], acc}

  # A program never names a point: a configuration connects one to a var_input or a
  # var_output through the global at it (§4.5). Nothing here advises a declaration, so a
  # program that declares nothing is told how at the next undeclared name reported.
  defp first_use(false, line, {name, {:location, location}}, _tags, {seen, note?}) do
    message =
      "`#{location}` is a location, written only after `at` on a configuration's " <>
        "`var_global` line: a program reaches a point through a var_input or var_output " <>
        "that the configuration connects to the global at it"

    {[diagnostic(line, message)], {MapSet.put(seen, name), note?}}
  end

  # A member of an undeclared name reports the name (M1-6), but unless an instruction runs
  # it, is not told how to declare it, since the name is likely an instance's and not a
  # bool's or a dint's: the note waits for the next undeclared name reported.
  # Decision 520 (RV-20): the did-you-mean is offered at the compile's end, to the first
  # hundred names it cannot find (`Logex.Declarations.offered/1`), the tag table's names
  # listed only for those.
  defp first_use(false, line, {name, slot}, tags, {seen, note?}) do
    how = how(note?, slot, name)

    message =
      Declarations.offer(
        name,
        fn -> Map.keys(tags) end,
        & &1,
        "tags",
        &("`#{name}` is not declared" <> &1 <> how)
      )

    {[diagnostic(line, message)], {MapSet.put(seen, name), note? and slot == :member}}
  end

  defp how(false, _slot, _name), do: ""
  defp how(true, :member, _name), do: ""
  defp how(true, {:instance, [type | _]}, name), do: note("`var #{name} #{type}`")
  defp how(true, {:instance, type}, name), do: note("`var #{name} #{type}`")
  defp how(true, :block, _name), do: ""
  defp how(true, :element, name), do: note("`var #{name} dint[8]`")
  defp how(true, _slot, name), do: note("in `var #{name} bool` or `var #{name} dint`")

  defp note(declaration),
    do:
      " (this program declares no tags: each is now declared before the first rung, " <>
        "as #{declaration})"

  # After a word that is not an instruction there is no signature to go by, so everything
  # up to the next instruction or branch group is taken to belong to it.
  defp skip_operands([literal | rest]) when is_literal(literal), do: skip_operands(rest)

  defp skip_operands([{:name, _, word} | rest] = elements),
    do: skip_name(mnemonic?(word), rest, elements)

  defp skip_operands(elements), do: elements

  defp skip_name(true, _rest, elements), do: elements
  defp skip_name(false, rest, _elements), do: skip_operands(rest)

  defp mnemonic?(word), do: Map.has_key?(@instructions, String.downcase(word))

  defp diagnostic(line, message), do: %Diagnostic{stage: :validate, line: line, message: message}

  # Decision 432 (RV-15): `Logex.compile/2`, `Logex.compile_file/1` and
  # `Logex.compile_files/1` are these three, delegated, their docs `Logex`'s. The loader is
  # here, in the module that compiles, so that its own compile of a file over the blocks it
  # compiled itself in the same load is private code (own_compiled/2): it is reached only
  # from compile_file/1 and compile_files/1, which take paths, through private functions
  # and no closure (`function_block_test.exs` reads it from this module's code), so no
  # type, list, closure, memo or other term a host hands in reaches it, and nothing a host
  # builds, byte by byte or otherwise, passes for the loader's own. Every public entry
  # that compiles a routine over types it is handed, compile/2's `types`, instructionize/3
  # and loaded/2, checks each as decision 54 has it; decision 54's own steps,
  # recompiled/4 and `Logex.FbType.check/2`, public for the check, take what they are
  # given as checked and hold none of it (decision 436, RV-15's question 4).
  @doc false
  def compile(source, options)

  def compile(source, _options) when not is_binary(source),
    do:
      raise(
        ArgumentError,
        "Logex.compile/2 takes source text as a binary, got: #{Logex.Lexer.inspected(source)}"
      )

  # Decision 607 (RV-34): the options, in any order, each once: `name:`, which a program
  # needs; `types:`, the blocks it may hold; and `declared:`, tags built in Elixir with
  # `Logex.Tag.new!/5` beside the source's declarations, as instructionize/3 takes them.
  def compile(source, options), do: optioned(options_of(options, %{}), source, options)

  @options [:name, :types, :declared]

  defp options_of([], taken), do: {:ok, taken}

  defp options_of([{key, value} | rest], taken)
       when key in @options and not is_map_key(taken, key),
       do: options_of(rest, Map.put(taken, key, value))

  defp options_of(_other, _taken), do: :error

  defp optioned({:ok, %{name: name} = taken}, source, _options) when is_binary(name),
    do:
      named(
        name_problem(name),
        name,
        source,
        {Map.get(taken, :types, []), Map.get(taken, :declared, [])}
      )

  defp optioned({:ok, %{name: name}}, _source, _options),
    do: raise(ArgumentError, "a program's name is a string, got: #{Logex.Lexer.inspected(name)}")

  defp optioned(_no_name, _source, options),
    do:
      raise(
        ArgumentError,
        "Logex.compile/2 takes a name and, where the source uses function blocks, their " <>
          "types, and tags declared from Elixir, each once in any order, as in " <>
          ~s|Logex.compile(source, name: "motor", types: [seal], declared: [start]), | <>
          "got: #{Logex.Lexer.inspected(options)}"
      )

  defp named(nil, name, source, given), do: held_warned(compiled(source, name, given))
  defp named(problem, _name, _source, _given), do: raise(ArgumentError, problem)

  # Decision 598 (RV-34): a program compiled with `types:` carries, after its own, the
  # warnings of every block type it holds, in its table's order, as the loader's program
  # carries the warnings of the blocks it loads; a block's type, its body's own alone.
  defp held_warned({:ok, %Program{warnings: own, blocks: blocks} = program}),
    do:
      {:ok,
       %{
         program
         | warnings: own ++ Enum.flat_map(Map.values(blocks), fn type -> type.body.warnings end)
       }}

  defp held_warned(type_or_mistakes), do: type_or_mistakes

  @doc false
  def compile_file(path) when is_binary(path) do
    {result, _call} =
      by_extension(Path.extname(path), Path.basename(path), path, %{})

    result
  end

  def compile_file(path),
    do:
      raise(
        ArgumentError,
        "Logex.compile_file/1 takes a path as a binary, got: #{Logex.Lexer.inspected(path)}"
      )

  @doc false
  def compile_files(paths) do
    paths!(paths, paths)
    each_file(paths, {%{}, %{}}, [])
  end

  defp paths!([], _paths), do: :ok
  defp paths!([path | rest], paths) when is_binary(path), do: paths!(rest, paths)

  defp paths!(_not_paths, paths),
    do:
      raise(
        ArgumentError,
        "Logex.compile_files/1 takes a list of paths as binaries, got: #{Logex.Lexer.inspected(paths)}"
      )

  # Each path in turn, by recursion and no closure (decision 432), its result kept.
  defp each_file([], _acc, results), do: Enum.reverse(results)

  defp each_file([path | rest], acc, results) do
    {result, acc} = compiled_once(path, acc)
    each_file(rest, acc, [result | results])
  end

  # `done` is each path's result, as given back; `call` is the call's memo, kept apart.
  defp compiled_once(path, {done, call}), do: once(Map.fetch(done, path), path, {done, call})

  defp once({:ok, result}, _path, acc), do: {result, acc}

  defp once(:error, path, {done, call}) do
    {result, call} = by_extension(Path.extname(path), Path.basename(path), path, call)
    {result, {Map.put(done, path, result), call}}
  end

  # The gate in front of the loader: the extension says what a file is, so only a `.ld`
  # file is read. A file named only `.ld` has no extension to Elixir, and is a `.ld` file
  # whose name names nothing, which the loader says.
  # RV-2 (the review after Milestone 6, a6-compile-scale-12): a path that ends in a `/`
  # names a directory, whatever comes before it, where it was told `x.ld` is no `.ld` file.
  defp by_extension(_extension, _basename, path, call)
       when binary_part(path, byte_size(path) - 1, 1) == "/",
       do:
         {not_ld(
            path,
            "`#{path}` names a directory, not a `.ld` file: Logex.compile_file/1 compiles a " <>
              "program or a function block from its `.ld` file"
          ), call}

  defp by_extension(".ld", _basename, path, call),
    do: located_loaded(SourceFile.unlocated(path), path, call)

  defp by_extension("", ".ld", path, call),
    do: located_loaded(SourceFile.unlocated(path), path, call)

  defp by_extension(".logex", basename, path, call),
    do:
      {not_ld(
         path,
         "`#{basename}` is a configuration file (`.logex`), which " <>
           "Logex.Configuration.compile_file/1 loads"
       ), call}

  defp by_extension(_extension, basename, path, call),
    do:
      {not_ld(
         path,
         "`#{basename}` is not a `.ld` file: Logex.compile_file/1 compiles a program " <>
           "or a function block from its `.ld` file"
       ), call}

  defp not_ld(path, message), do: {:error, [%{file_problem(message) | file: path}]}

  # Decision 478 (RV-18): a relative path where the working directory cannot be read, a
  # deleted one among them, is a `:file` diagnostic, where it raised `File.Error`.
  defp located_loaded(nil, path, call), do: path_loaded(path, call)
  defp located_loaded(message, path, call), do: {not_ld(path, message), call}

  # One path of the call: its result, and the call's memo after it.
  # The memo keeps each file's result with the blocks it reaches, so a program whose blocks
  # an earlier path compiled still finds them; a result a cycle gave is not kept past this
  # path, since what it cites depends on the files loaded above it.
  defp path_loaded(path, memo) do
    {{result, reached, _cyclic}, {memo, cyclic}} = load(path, {%{}, []}, {memo, []})
    {handed_back(result, reached, memo), Map.drop(memo, cyclic)}
  end

  # `held` are the names of the files being loaded, as a set and as a list, innermost
  # first, so a cycle is found in one lookup and named only when there is one. The memo
  # is each file compiled so far, by path, so none is compiled twice, as `{result,
  # reached, cyclic}`: `reached` the paths of the blocks it holds, at any depth, each once,
  # a block after those it holds, and `cyclic` whether a cycle gave it. Beside it, the
  # paths this load gave a cyclic result.
  # RV-2 (the review after Milestone 6, a6-compile-scale-14): the memo is keyed by each
  # path expanded, so a block reached as `./seal.ld` and as `sub/../seal.ld` is one file,
  # compiled once and its warnings held once in each program; a file is still cited as its first
  # path spells it. A directory reached through a link is another path (decision 711).
  defp load(path, held, {memo, _cyclic} = state),
    do: loading(Map.fetch(memo, SourceFile.expanded(path)), path, held, state)

  defp loading({:ok, entry}, _path, _held, state), do: {entry, state}

  defp loading(:error, path, held, state) do
    {{result, reached, cyclic}, {memo, cyclics}} =
      file_read(SourceFile.read(path), path, held, state)

    entry = {in_file(result, path), reached, cyclic}
    key = SourceFile.expanded(path)
    {entry, {Map.put(memo, key, entry), cyclics(cyclic, key, cyclics)}}
  end

  defp cyclics(true, path, cyclics), do: [path | cyclics]
  defp cyclics(false, _path, cyclics), do: cyclics

  # The program's own warnings, then those of every block it reaches, a block's after those
  # of the blocks it holds: since decision 598 (RV-34) every program of the call that holds
  # a block carries its warnings, where only the first did. Every block a program that
  # compiles reaches compiled too. A block's type, or a mistake, hands back nothing.
  defp handed_back({:ok, %Program{warnings: own} = program}, reached, memo) do
    blocks =
      for path <- reached,
          {{:ok, %FbType{body: body}}, _reached, _cyclic} = Map.fetch!(memo, path),
          do: body.warnings

    {:ok, %{program | warnings: own ++ Enum.concat(blocks)}}
  end

  defp handed_back(result, _reached, _memo), do: result

  defp file_read({:error, reason}, _path, _held, state),
    do: {{{:error, [file_problem(SourceFile.unreadable(reason))]}, [], false}, state}

  # Decision 520 (RV-20): the text is held by the program or type it gives, so the
  # loader's process raises its allowance by it (`Logex.Compiler.Worker`).
  defp file_read({:ok, source}, path, held, state) do
    Logex.Compiler.Worker.allowed(source)
    name = Path.rootname(Path.basename(path))
    from_file(name_problem(name), {name, path}, source, {held, state})
  end

  defp from_file(nil, {name, path}, source, context),
    do: parsed_file(source_parsed(source), {name, path, name}, source, context)

  # A refused name still finds the blocks beside the file, so only the source's own
  # mistakes follow the name's: its blocks are no unknown types, nor their uses undeclared.
  # It is compiled under no name, as `compile/2` would not take this one.
  defp from_file(problem, {name, path}, source, context) do
    {{result, reached, cyclic}, state} =
      parsed_file(source_parsed(source), {name, path, nil}, source, context)

    {{{:error, [file_problem(problem <> " (rename the file)") | mistakes_in(result)]}, reached,
      cyclic}, state}
  end

  defp parsed_file({:ok, ast}, {name, path, as}, source, {{set, list}, state}) do
    held = {Map.put(set, name, true), [name | list]}

    needed = needed(ast, name)

    {types, problems, {reached, cyclic}, state} =
      dependencies(needed, {[], [], {[], false}, state}, {path, held})

    {{looked_for(built(problems, ast, {as, source}, types), {path, Map.new(needed)}),
      Enum.uniq(Enum.reverse(reached)), cyclic}, state}
  end

  defp parsed_file(front_end, _file, _source, {_held, state}), do: {{front_end, [], false}, state}

  # Decision 599 (RV-34): a type word the loader looked for a file for and found none is
  # told of the file, `var x nofile` "there is no `nofile.ld` beside `prog.ld`", before what
  # logex has: no such file is present, or it would have been loaded. A word no block can
  # be named is looked for in no file, and told as compile/2 tells it.
  defp looked_for({:error, diagnostics}, {path, needed}),
    do: {:error, Enum.map(diagnostics, &file_looked_for(&1, {Path.basename(path), needed}))}

  defp looked_for(compiled, _looked), do: compiled

  defp file_looked_for(%Diagnostic{message: "unknown type `" <> rest} = diagnostic, looked) do
    [word, told] = :binary.split(rest, "`: ")
    no_file(Map.has_key?(elem(looked, 1), word), {word, told}, diagnostic, elem(looked, 0))
  end

  defp file_looked_for(diagnostic, _looked), do: diagnostic

  defp no_file(true, {word, told}, diagnostic, beside),
    do: %{
      diagnostic
      | message:
          "unknown type `#{word}`: there is no `#{word}.ld` beside `#{beside}`, and " <> told
    }

  defp no_file(false, _told, diagnostic, _beside), do: diagnostic

  # Each block a file names loaded in turn, by recursion and no closure (decision 432).
  defp dependencies([], acc, _file), do: acc

  defp dependencies([named | rest], acc, file),
    do: dependencies(rest, dependency(named, acc, file), file)

  # Decisions 371 and 432 (RV-9, RV-15): the types are the blocks this load compiled
  # itself, handed on along private functions alone, so they are trusted, not compiled
  # again from their texts (own_compiled/2).
  defp built([], ast, {name, source}, types),
    do: named_as(own_compiled(ast, types), header(ast), source, name)

  defp built(problems, _ast, _file, _types), do: {:error, Enum.uniq(Enum.reverse(problems))}

  # Decisions 371 and 432: the loader's own compile, `instructionize/3` over the blocks
  # this load compiled itself from their files, each as compile/2 gives it: trusted, none
  # compiled again from its text, so a chain of files each holding the next compiles once
  # a file, and one version of each name still held (decision 53). Private, and reached
  # only from compile_file/1 and compile_files/1 along private functions and no closure.
  defp own_compiled(routine, types),
    do: instructionized(Logex.Parser.well_formed!(routine), [], loaded_list(types))

  # The type words of the declaration lines that could name a function block, and are not
  # the file's own name, which the compiler refuses as recursion: each once, at its first
  # line, in line order. A word no block can be named, a dotted one among them, is no
  # file's, and the compiler reports it where it is written.
  # Since M5-14 an array of a block's instances names the block by its type word's base,
  # `gate` of `gate[4]` (decision 154).
  # RV-2 (the review after Milestone 6, a6-compile-scale-12): a program's file that names
  # its own name as a type word is looked for too, and so told it is a program, where it
  # was told its own name is an unknown type, with every type word logex has.
  defp needed({:routine, {:rungs, rungs}} = ast, own) do
    program? = source_kind({:ok, ast}) == :program

    words =
      for {:rung, [{:name, _, section}, {:name, _, _tag}, {:name, line, typed} | _]} <-
            Enum.map(rungs, &Declarations.unqualified/1),
          Declarations.reserved(section) == :section,
          word = unsized(typed),
          Declarations.block_name?(word),
          program? or word != own,
          do: {word, line}

    Enum.uniq_by(words, &elem(&1, 0))
  end

  defp unsized(word), do: Logex.Name.base(word)

  defp dependency({word, line}, acc, {path, held}) do
    file = Path.join(Path.dirname(path), word <> ".ld")
    block_file(SourceFile.present?(file), {word, line, file}, acc, held)
  end

  # Nothing of that name: the compiler reports the type as unknown. Something that is no
  # file, a directory, is loaded, to be reported as one that cannot be read, with its path.
  defp block_file(false, _word, acc, _held), do: acc

  # A program's file is no type, whatever names it: said so before any cycle is looked for,
  # since a program may hold the block that names it, and its file is not compiled here.
  defp block_file(true, {_word, _line, file} = named, acc, held),
    do: typed_as(peek(file), named, acc, held)

  defp typed_as(:program, {word, line, file}, {types, problems, reach, state}, _held) do
    message =
      "`#{word}` is a program (#{Path.basename(file)}), not a function block: " <>
        "only a function block's file gives a type for `var`"

    {types, [%Diagnostic{stage: :validate, line: line, message: message} | problems], reach,
     state}
  end

  defp typed_as(_block_or_unread, {word, _line, _file} = named, acc, {set, _list} = held),
    do: cycle(is_map_key(set, word), named, acc, held)

  # A file's kind, from the first word of its first rung, in any case, as the compiler
  # reads a block's header: `:unknown` for a file that cannot be read or parsed, which is
  # loaded to report why.
  defp peek(file), do: peeked(SourceFile.read(file))

  defp peeked({:ok, source}), do: source_kind(source_parsed(source))
  defp peeked({:error, _reason}), do: :unknown

  defp source_kind({:ok, {:routine, {:rungs, [{:rung, [{:name, _, word} | _]} | _]}}}),
    do: headed(String.downcase(word) in Declarations.kinds())

  defp source_kind({:ok, _ast}), do: :program
  defp source_kind({:error, _diagnostics}), do: :unknown

  defp headed(true), do: :block
  defp headed(false), do: :program

  # A cycle's message names the chain of files loaded above it, so the result it gives,
  # and every result above it, is cyclic. Since RV-34's review the chain, a list of names
  # as decision 636 has them, is told by its first hundred and a count, so that a ring of
  # 2,000 block files is told in a line of a few kilobytes, where it was 19,006 bytes.
  defp cycle(true, {word, line, _file}, {types, problems, {reached, _cyclic}, state}, held) do
    {_set, [own | _] = list} = held
    chain = [own | Enum.drop_while(Enum.reverse(list), &(&1 != word))]

    message =
      "`#{own}` cannot hold an instance of `#{word}` (#{Declarations.chained(chain)}): " <>
        "a function block never holds an instance of itself, at any depth"

    {types, [%Diagnostic{stage: :validate, line: line, message: message} | problems],
     {reached, true}, state}
  end

  defp cycle(false, {_word, _line, file} = named, {types, problems, reach, state}, held) do
    {{result, below, cyclic}, state} = load(file, held, state)
    dependent(result, named, {types, problems, reached(reach, below, file, cyclic), state})
  end

  # The blocks a file reaches, newest first: those its block reaches, then the block.
  defp reached({reached, cyclic}, below, file, below_cyclic),
    do: {[SourceFile.expanded(file) | Enum.reverse(below, reached)], cyclic or below_cyclic}

  defp dependent({:ok, %FbType{} = type}, _named, {types, problems, reach, state}),
    do: {[type | types], problems, reach, state}

  # RV-2 (the review after Milestone 6, a6-compile-scale-2): a file peeked as a block and
  # compiled as a program, saved again between the two reads, is told it is a program, as
  # one peeked so is, where it raised.
  defp dependent({:ok, %Program{}}, named, {types, problems, reach, state}),
    do: typed_as(:program, named, {types, problems, reach, state}, nil)

  defp dependent({:error, diagnostics}, _named, {types, problems, reach, state}),
    do: {types, Enum.reverse(diagnostics, problems), reach, state}

  defp mistakes_in({:ok, _program}), do: []
  defp mistakes_in({:error, diagnostics}), do: diagnostics

  defp file_problem(message), do: %Diagnostic{stage: :file, line: nil, message: message}

  defp in_file({:ok, %Program{} = program}, path), do: {:ok, filed(program, path)}

  defp in_file({:ok, %FbType{body: body}}, path), do: {:ok, FbType.of(filed(body, path))}

  # Each diagnostic is stamped with the file it was found in, so one from a block's file
  # that this file names carries that file already.
  defp in_file({:error, diagnostics}, path),
    do: {:error, Enum.map(diagnostics, &%{&1 | file: &1.file || path})}

  # Shape only. Reserved words are scoped by file kind (docs/organisation.md decision 10),
  # and a program type's name is never spelled inside a `.ld` body.
  defp name_problem(name), do: shaped(Declarations.name?(name), name)

  defp shaped(true, _name), do: nil

  defp shaped(false, name),
    do:
      "#{Logex.Lexer.inspected(name)} cannot name a program: a name is a letter or `_`, " <>
        "then letters, digits or `_`"

  defp filed(%Program{warnings: warnings} = program, path),
    do: %{program | file: path, warnings: Enum.map(warnings, &%{&1 | file: path})}

  defp compiled(source, name, given), do: built_from(source_parsed(source), source, name, given)

  defp built_from({:ok, ast}, source, name, given), do: source_lowered(ast, source, name, given)
  defp built_from(front_end, _source, _name, _given), do: front_end

  # `{:ok, ast}`, or a lex or parse error as the one diagnostic, with its column.
  defp source_parsed(source), do: lexed(tokenize(source))

  defp lexed({:ok, tokens, _end_line}), do: parsed(parse(tokens))

  defp lexed({:error, {{line, column}, module, reason}, _line}),
    do: {:error, [front_end(:lex, line, column, module.format_error(reason))]}

  defp parsed({:ok, ast}), do: {:ok, ast}

  defp parsed({:error, {{line, column}, module, reason}}),
    do: {:error, [front_end(:parse, line, column, module.format_error(reason))]}

  defp source_lowered(ast, source, name, {types, declared}),
    do: named_as(instructionize(ast, declared, types), header(ast), source, name)

  defp named_as({:ok, %Program{} = program}, _header, source, name),
    do: {:ok, %{program | name: name, source: source}}

  # M2-5: a block is named by its first rung, which must be the name it is compiled under.
  defp named_as({:ok, %FbType{name: name, body: body}}, _header, source, name),
    do: {:ok, FbType.of(%{body | source: source})}

  # Compiled with no name, after the file's name was refused: only its own mistakes count.
  defp named_as({:ok, %FbType{}} = block, _header, _source, nil), do: block

  defp named_as({:ok, %FbType{name: block}}, {line, _block}, _source, name),
    do: {:error, [misnamed(line, block, name)]}

  defp named_as({:error, diagnostics}, {line, block}, _source, name)
       when is_binary(block) and is_binary(name) and block != name,
       do: {:error, Enum.sort_by([misnamed(line, block, name) | diagnostics], & &1.line)}

  defp named_as({:error, diagnostics}, _header, _source, _name), do: {:error, diagnostics}

  defp misnamed(line, block, name),
    do: %Diagnostic{
      stage: :validate,
      line: line,
      message:
        "this function block is `#{block}`, but it is compiled as `#{name}`: " <>
          "a block is named after its file"
    }

  # The block's line and name, from a first rung `function_block <name>` in any case, or
  # nil for anything else, a program's first rung among them.
  defp header({:routine, {:rungs, [{:rung, [{:name, line, word}, {:name, _, block}]} | _]}}),
    do: heading(String.downcase(word), line, block)

  defp header(_ast), do: nil

  defp heading("function_block", line, block), do: {line, block}
  defp heading(_word, _line, _block), do: nil

  defp front_end(stage, line, column, message),
    do: %Diagnostic{stage: stage, line: line, column: column, message: message}
end
