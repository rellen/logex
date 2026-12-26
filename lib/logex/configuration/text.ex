defmodule Logex.Configuration.Text do
  # Published text: M2-2, M2-3, M2-6, M4-2, M5-3, M5-11 and M6-3, and fix B8;
  # docs/organisation.md §4.4, §4.8, §4.9, §4.10 and §4.13, and Ed 2 Annex B.1.7; decisions 5,
  # 10, 13, 35, 109 to 111, 237, 267, 268, 294, 298, 301, 514, 713 and 717.
  @moduledoc """
  The text of a configuration file, a `.logex` file: its reader and its printer.

  The reader makes the elements of a `%Logex.Configuration{}` from the text, and the printer
  writes them back. The reader is hand-written, as `Logex.Parser` is. It reads the
  tokens of `Logex.Lexer`, 1 line at a time, by recursive descent.

  ## The grammar

  ```text
  file        -> line*                     the lexer drops blank lines and comments
  line        -> task | global | program | connection
  task        -> 'task' NAME ['continuous'] ['single' NAME] ['interval' INT]
                 ['priority' INT] ['watchdog' INT]
  global      -> 'var_global' [QUALIFIER] NAME TYPE [LITERAL] ['at' NAME]
               | 'var_global' [QUALIFIER] NAME ARRAY LITERAL* ['at' NAME]
  program     -> 'program' NAME NAME ['with' NAME]
  connection  -> PATH (NAME | LITERAL)
  PATH           a name with `.` parts, as `m1.start`, or an element's, `m1.temps[3]`
  TYPE        -> a word of Logex.Declarations.type_words/0
  ARRAY       -> a TYPE with its sizes, 1 NAME token, `int[8]` or `real[4,8]`
  QUALIFIER   -> 'retain' | 'non_retain'
  LITERAL        a number, integer or real
  ```

  ## How the reader works

  `line/1` reads a line by its first token. These functions of the module read the rest:

  - `task/3` reads `task`. `inputs/2` reads its words, `order/4` checks their order, and
    `value/5` reads the number of each. For `single` it reads a name, and for `continuous`
    nothing.
  - `global/3` reads `var_global`. `typed/3` reads its type, `initial/2` its initial value and
    `located/2` its location.
  - `program/3`, `typed_program/3`, `program_type/4`, `scheduled/2` and `with_task/4` read
    `program`.
  - `connection/4` and `wire/3` read a connection.

  The reader decides on the next token alone, with these exceptions:

  - It looks at the whole line for `(`, `|` and `)` first.
  - After `at`, it looks at 2 words. A qualifier word with a name after it is not the
    location.
  - A `program` line can have a qualifier before the name of the instance. The reader looks at
    the 2 words after it.

  ## What the lexer settles

  The reader uses all that the lexer settles:

  - positions
  - `//` comments
  - a run of newlines as 1 line end
  - a line that ends with LF, CRLF or a CR alone
  - the `.` rule that makes `m1.start` and `panel.q.0` 1 name token

  It does not use the grammar of `Logex.Parser`. A configuration has no rungs and no branch
  groups, so the reader refuses `(`, `|` and `)`.

  ## What the reader makes

  `read/1` gives the elements that a `%Logex.Configuration{}` holds, in line order. Each has
  the line that declares it.

  ### Tasks

  `task <name> [continuous] [single <global>] [interval <ms>] [priority <p>] [watchdog <ms>]`
  gives a `%Logex.Configuration.Task{}`.

  - The inputs come in the order of IEC: `single`, then `interval`, then `priority`.
  - `continuous` comes before them all. It is a word with no value, and it makes the task the
    continuous task.
  - `watchdog` comes after them all. IEC has no `continuous` and no `watchdog`.
  - Each word comes 1 time at most.
  - A single is a name, whatever it names, also a name with `.` parts.
    `Logex.Configuration.check/1` reads it.
  - An interval, a priority and a watchdog are whole numbers. The interval and the watchdog
    are in ms, as the preset of a timer is.
  - `10ms` and `t#10ms` do not lex. `1.5` lexes, and the line refuses it.
  - An input that you leave out is nil, and `continuous` is false.

  `Logex.Configuration.check/1` refuses a timed task with no single and no interval, or with no
  priority. It also refuses a continuous task with a single, interval or priority. It does the
  same for a task from Elixir.

  ### Globals

  `var_global <name> <type> [<initial>] [at <location>]` gives a
  `%Logex.Configuration.Global{}`. An array type can have a list of initial values.

  `var_global retain <name> …` and `var_global non_retain <name> …` set `retain` to `:retain`
  or `:non_retain`. The qualifier comes straight after `var_global`, as on a declaration line
  of a `.ld` file.

  A qualifier that is given 2 times, or both qualifiers, make a broken line. So does a
  qualifier at another place: after the name, the type, the initial value or the location. The
  message says where it goes. A line that starts with a qualifier gets a message that names the
  line it goes on. 1 case is not broken: `at retain` or `at non_retain` at the end of a line
  reads the word as the location, which `check/1` judges.

  ### Program instances

  `program <instance> <type> [with <task>]` gives a `%Logex.Configuration.Instance{}`. With no
  `with`, the task is nil. This is the line `PROGRAM inst WITH task : type` of IEC. The type is
  always the third word.

  ### Connections

  `<instance>.<member> <global or constant>` gives a `%Logex.Configuration.Connection{}`.

  - logex splits the path at its first `.`. So `m1.t1.pre` is the instance `m1` and the member
    `t1.pre`.
  - The member connects `to` the name of a global, or to a constant.
  - The section of the member gives the direction, so the line has no arrow.
  - The instance is named whole. A path whose first part has brackets, such as `k1[1].a`, is a
    broken line, and the message says this.

  ## What the reader does not check

  The reader checks the grammar only. An error in the grammar is a `:configure` diagnostic at
  its token, with a column. The reader does not check what the words mean:

  - that a name is declared 1 time
  - that a location is a location
  - that the interval and the priority of a task are in range
  - that a member connects
  - that an initial value fits

  `Logex.Configuration.check/1`, the only validator, checks these. A configuration from Elixir
  gets the same check.

  ## Broken lines

  A broken line gives 1 diagnostic, and the reader skips the rest of the line. A lex error
  stops the read, and it is the only diagnostic.

  A broken line still declares what its words name. For each name that the reader can read,
  `read/1` gives a placeholder:

  - `{:declared, line, %{kind: :task | :global | :instance, name: name}}`
  - `{:declared, line, %{kind: :connection, instance: instance, member: member}}` for a
    connection

  So the checks after it do not report that name as undeclared, or that `var_input` as
  unconnected. 1 error gives 1 message. For a line that `(`, `|` or `)` breaks, the reader
  reads the words before the delimiter.

  A `program` line that is broken before the name of its instance, delimiters aside, gives
  `{:declared, line, %{kind: :instance, name: nil}}`. It names nothing. So logex does not also
  report that the configuration declares no `program`.

  2 kinds of broken line give the element itself, not a placeholder, when the reader can read
  the rest of the line:

  - A `var_global` line whose only error is its qualifiers: 2 times, both, or at another place.
    The entries hold the global with no qualifier. So logex checks its declaration and its
    uses, as for a `.ld` line.
  - A `program` line with a qualifier before the name of the instance. The entries hold the
    instance.

  A line with another error too gives the placeholder.

  ## Keywords

  `keywords/0` gives the keywords. logex matches them in any case. It does not fold the case of
  names.

  - `task`, `var_global` and `program` start a line.
  - `continuous`, `single`, `interval`, `priority` and `watchdog` go on a `task` line. So no
    line starts with one of them, and no task has one of them as its name.
  - `with` goes on a `program` line after the type. So no line starts with it, and no program
    type has it as its name.
  - `at` and the type words (`Logex.Declarations.type_words/0`) go on a `var_global` line. So
    no line starts with one of them, and no global has one of them as its name.
  - `retain` and `non_retain` go on a `var_global` line, straight after `var_global`. So no line
    starts with one of them.

  No keyword names a global, an instance, a task, a program type or a device in a
  configuration, in any case. `Logex.Configuration.check/1` refuses it.

  A `.ld` file also reserves the type words, `retain` and `non_retain`. It does not reserve the
  other keywords of a configuration file. So a `.ld` program can name a tag `program`, `task`,
  `single` or `watchdog`.

  A message names a keyword only if a line reads it. So no message shows a line that this
  reader refuses.

  ## What a line can say

  `entries!/1` is the definition of the data of the text, as `Logex.Parser.well_formed!/1` is
  for a program. It takes the entries that a line can say, with these exceptions:

  - A real literal that the type of its global does not hold, as in `var_global g dint 1.5`.
    `read/1` gives an entry for such a line. `entries!/1`, `print/1` and
    `Logex.Configuration.check/1` refuse it.
  - A connection whose instance names an element, as `k1[1]`, and an integer of more than
    10,000 characters, its `-` among them. `read/1` refuses a line with one of these in
    decimal, so `entries!/1` and `print/1` refuse the entry too. A hex or binary literal of
    at most 10,000 characters can give such an integer. `read/1` gives its entry,
    `entries!/1` and `print/1` refuse it, and `Logex.Configuration.compile/3` refuses it as
    out of range.
  - A real `-0.0`. `print/1` writes `0.0`.

  `read/1` reads back the other entries that `print/1` prints.

  logex does not check data from Elixir against these rules until you print it.
  `Logex.Configuration.check/1` refuses a global named `at`, which no line can declare. It also
  refuses one named `program`, which a line can declare, because a keyword names nothing.

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  alias Logex.{Declarations, Diagnostic, FbType, Parser}
  alias Logex.Configuration.{Connection, Global, Instance}
  import Logex.Declarations, only: [is_elementary: 1]
  import Logex.Parser, only: [is_int_lit: 1, is_literal: 1, is_real_lit: 1]

  # Each word of a configuration file's lines, and the place a line reads it: `:line`
  # starts one, `:task` goes on a `task` line, `:program` on a `program` line, and
  # `:global` and `:type` on a `var_global` line, each type word one of the elementary
  # types' (`Logex.Declarations.table/0`, M5-1).
  @keywords Map.merge(Map.new(Declarations.type_words(), &{&1, :type}), %{
              "task" => :line,
              "var_global" => :line,
              "program" => :line,
              "continuous" => :task,
              "single" => :task,
              "interval" => :task,
              "priority" => :task,
              "watchdog" => :task,
              "with" => :program,
              "at" => :global,
              "retain" => :qualifier,
              "non_retain" => :qualifier
            })

  # M6-3 (decisions 267 and 298): a qualifier straight after `var_global`, each to the
  # global's `retain`.
  @qualifiers %{"retain" => :retain, "non_retain" => :non_retain}

  # A word that may be a qualifier, told in a guard by its length and its first letter in
  # either case, as `Logex.Declarations` tells one, so that since the review of M6-4 a
  # location such as `drive.q.10`, ten bytes, is not lowercased to be looked up.
  defguardp may_qualify(word)
            when (byte_size(word) == 6 and binary_part(word, 0, 1) in ["r", "R"]) or
                   (byte_size(word) == 10 and binary_part(word, 0, 1) in ["n", "N"])

  @types Map.new(Declarations.elementary(), &{Declarations.word(&1), &1})
  # M5-10: the reals, whose globals take a real initial value.
  @reals Declarations.reals()

  # A task's inputs, in IEC's order (Ed 2 Annex B.1.7, `task_initialization`), each with
  # its rank in that order and the field it fills; since M4-2, `continuous` before them,
  # what kind of task the line declares, and `watchdog` after them, neither IEC's.
  @inputs %{
    "continuous" => {0, :continuous},
    "single" => {1, :single},
    "interval" => {2, :interval},
    "priority" => {3, :priority},
    "watchdog" => {4, :watchdog}
  }
  @order Enum.sort_by(Map.keys(@inputs), &elem(Map.fetch!(@inputs, &1), 0))

  # The words a line reads where a task's name goes, so no task is named by one.
  @input_words Map.keys(@inputs)

  # The words a `program` line reads after its type, so no program type is named by one.
  @after_type for {word, :program} <- @keywords, do: word

  # The words that start a line, among which an unknown first word gets a did-you-mean.
  @starts for {word, :line} <- @keywords, do: word

  # The words a `var_global` line reads where its name goes, so no global is named by one:
  # since M6-3 a qualifier there is read as one.
  @unnamed Enum.sort(
             for {word, place} <- @keywords, place in [:global, :type, :qualifier], do: word
           )

  @doc "The words of a configuration file's lines, lowercase."
  def keywords, do: Map.keys(@keywords)

  # Published text: decisions 301 and 713.
  @doc """
  Reads the source of a configuration file.

  It returns `{:ok, entries}`, the elements of the lines in line order. Or it returns
  `{:error, diagnostics, entries}`:

  - `diagnostics` has 1 diagnostic for each line that the reader cannot read, at its token and
    column, in line order.
  - `entries` has the entries of the lines that it can read, and a placeholder for the name of
    each broken line. `Logex.Configuration.Text` gives the exceptions.

  A lex error stops the read. It is the only diagnostic, at stage `:lex`, and `entries` is
  empty. A real literal that is too near 0.0 for a real is such an error.

  A source that is not a binary raises `ArgumentError`.
  """
  def read(source) when is_binary(source), do: lexed(underflowed(Logex.Lexer.tokenize(source)))

  def read(source),
    do:
      raise(
        ArgumentError,
        "Logex.Configuration.Text.read/1 takes source text as a binary, got: #{Logex.Lexer.inspected(source)}"
      )

  defp lexed({:ok, tokens, _end_line}), do: lines(split(tokens, [], []), [], [])

  defp lexed({:error, {location, module, reason}, _line}),
    do: {:error, [problem(:lex, location, module.format_error(reason))], []}

  @doc false
  # Decision 227: `read/1`'s result and, from the same tokens, each real initial value a
  # `var_global` line writes with more digits than its global's real keeps, `var_global sp
  # real 16777217.0`, as `{line, spelling, type, held}`, `held` the shortest text of the
  # value it is held as (`Logex.Real.held_as/3`), an array's initial list element by element:
  # the line's text keeps a value's spelling, which a global, a value, does not.
  #
  # Since decision 237 its third element is each real literal no double holds but 0.0,
  # `1.0e-400`, which the line holds as a stand-in, `{line, shown, spelling}`: a subnormal
  # double no other literal of the text holds, which every rule of `check/1` refuses as it
  # refuses a subnormal one, `1.0e-310`, in the global's or the member's words, and whose
  # text, `shown`, `Logex.Configuration.compile/3` puts back as written in each message. No configuration holding a stand-in compiles, so none is ever handed out.
  #
  # Since RV-2's review a real literal written other than as its value's plain text, an
  # initial value of a `var_global` line whose global holds no real, `var_global g dint
  # 1.5e1` or `var_global g int[2] 1 2.5e0`, is stood in for too, which every rule refuses
  # as it refuses any real there, so that it is quoted as written, as a `.ld` line's is
  # (a3-compiler2-9's twin); and a line's qualifier is passed over, so that decision 227's
  # warning is given on `var_global retain sp real 16777217.0` too.
  #
  # Since RV-8's review its fourth element is the text's literal tokens as lexed, before
  # any stand-in, which `Logex.Configuration.compile/3` reads to quote a refused line's
  # literal as the line writes it (b6-configuration-8), so that the compile does not hold
  # the source text to lex it again: a text of more than some 370 KB held through the
  # compile, with the messages of its refused lines, outgrew the process's allowance of
  # binaries off its heap, past which its garbage collections turn full ones, 13,583 of
  # some 51,000 in 95 s against 17 in 22 s for 2,000 refused connections
  # (b6-configuration-9).
  def read_rounded(source) when is_binary(source) do
    tokenized = Logex.Lexer.tokenize(source)
    {lexed, spelled} = stood_in(tokenized)
    {read, rounded} = lexed_rounded(lexed)
    {read, rounded, spelled, literals(tokenized)}
  end

  defp literals({:ok, tokens, _end_line}), do: Enum.filter(tokens, &is_literal/1)
  defp literals(_error), do: []

  # Decision 237: each underflowed literal, in source order, stood in for by a subnormal
  # double, the next `k * 5.0e-324`, k from 7919, that no real literal of the text holds, so
  # that its shortest text, which a message quotes, is no other literal's; and since RV-2's
  # review each spelled real literal a `var_global` line gives a global that holds no real
  # (`misfits/1`). A text with no spelled real literal, nearly every one, is passed over at
  # a reduction a token.
  defp stood_in({:ok, tokens, _end_line} = lexed), do: stood_in(spelled_real?(tokens), lexed)
  defp stood_in(error), do: {error, []}

  defp stood_in(false, lexed), do: {lexed, []}

  defp stood_in(true, {:ok, tokens, end_line}) do
    misfits = misfits(split(tokens, [], []))

    {tokens, {_count, _held, spelled}} =
      Enum.map_reduce(tokens, {7919, held(tokens), []}, &stand_in(&1, &2, misfits))

    {{:ok, tokens, end_line}, Enum.reverse(spelled)}
  end

  defp spelled_real?([{:real_lit, _, _value, _spelling} | _rest]), do: true
  defp spelled_real?([_token | rest]), do: spelled_real?(rest)
  defp spelled_real?([]), do: false

  defp stand_in({:real_lit, {line, _} = location, _value, spelling} = token, acc, misfits),
    do:
      stand_in(
        Parser.underflowed?(token) or MapSet.member?(misfits, location),
        token,
        {location, line, spelling},
        acc
      )

  defp stand_in(token, acc, _misfits), do: {token, acc}

  # The location of each spelled real literal among a `var_global` line's initial values
  # whose global's type is known and holds no real, an integer, a bit string or a bool, or
  # an array of one: a real there is always refused, so its configuration never compiles.
  defp misfits(lines),
    do:
      MapSet.new(
        for tokens <- lines,
            {_line, type, values} <- [global_line(tokens)],
            type != nil and type not in @reals,
            {:real_lit, location, _value, _spelling} <- Enum.take_while(values, &is_literal/1),
            do: location
      )

  defp stand_in(true, token, {location, line, spelling} = at, {k, held, spelled}),
    do:
      free(
        MapSet.member?(held, k * 5.0e-324),
        token,
        at,
        {k, held, spelled},
        {location, line, spelling}
      )

  defp stand_in(false, token, _at, acc), do: {token, acc}

  # A stand-in no real literal of the text holds, so that no message quotes another
  # literal's value as written for it.
  defp free(true, token, at, {k, held, spelled}, _where),
    do: stand_in(true, token, at, {k + 1, held, spelled})

  defp free(false, _token, _at, {k, held, spelled}, {location, line, spelling}) do
    value = k * 5.0e-324

    {{:real_lit, location, value},
     {k + 1, held, [{line, Float.to_string(value), spelling} | spelled]}}
  end

  defp held(tokens),
    do: MapSet.new(for token <- tokens, elem(token, 0) == :real_lit, do: elem(token, 2))

  # Decision 231: a real literal no double holds but 0.0, `1.0e-400`, lexes as 0.0 with its
  # spelling, which a program's slot refuses naming the instruction and the tag; `read/1`
  # gives entries, which hold values, and refuses it as the lexer did until then, a lex
  # error at its column, the only diagnostic (decision 713), where `compile/3` refuses it
  # in its global's or member's words since decision 237.
  defp underflowed({:ok, tokens, end_line} = lexed),
    do: underflow(Enum.find(tokens, &Parser.underflowed?/1), lexed, end_line)

  defp underflowed(error), do: error

  defp underflow(nil, lexed, _end_line), do: lexed

  defp underflow({:real_lit, {line, _} = location, _zero, spelling}, _lexed, _end_line),
    do: {:error, {location, Logex.Lexer, {:real_small, spelling}}, line}

  defp lexed_rounded({:ok, tokens, _end_line}) do
    split = split(tokens, [], [])
    {lines(split, [], []), Enum.flat_map(split, &rounded_line/1)}
  end

  defp lexed_rounded(error), do: {lexed(error), []}

  # The review after Milestone 6 (b6-configuration-10): a connection's real constant,
  # `m1.sp 16777217.0`, with its spelling, which `Logex.Configuration.compile/3` judges in
  # the type of the member it fills, as a `var_global` line's is judged in its global's.
  defp rounded_line([{:name, {line, _}, path}, value]) when is_real_lit(value),
    do: rounded_constant(String.split(path, ".", parts: 2), line, value)

  defp rounded_line(tokens), do: rounded_global(global_line(tokens))

  defp rounded_constant([instance, member], line, value),
    do: [{:constant, line, {instance, member}, Parser.value(value), Parser.spelling(value)}]

  defp rounded_constant(_unparted, _line, _value), do: []

  # A `var_global` line as `{line, type, values}`, its type word read as `real_word/1` reads
  # it and the tokens after it, a qualifier straight after `var_global` passed over (M6-3),
  # or nil for any other line.
  defp global_line([{:name, {line, _}, word} | rest]),
    do: global_words(String.downcase(word), line, rest)

  defp global_line(_tokens), do: nil

  defp global_words("var_global", line, [{:name, _, first} | rest] = words),
    do: unqualified(is_map_key(@qualifiers, String.downcase(first)), line, rest, words)

  defp global_words(_word, _line, _rest), do: nil

  defp unqualified(true, line, words, _whole), do: typed_line(line, words)
  defp unqualified(false, line, _rest, words), do: typed_line(line, words)

  defp typed_line(line, [{:name, _, _name}, {:name, _, type} | values]),
    do: {line, real_word(String.downcase(type)), values}

  defp typed_line(_line, _words), do: nil

  defp real_word(word) when is_map_key(@types, word), do: Map.fetch!(@types, word)

  defp real_word(word) when binary_part(word, byte_size(word) - 1, 1) == "]",
    do: array_real(Declarations.array_word(word))

  defp real_word(_word), do: nil

  defp array_real({:ok, {:array, type, _dims}}), do: type
  defp array_real(:error), do: nil

  defp rounded_global({line, type, values}) when type in @reals,
    do:
      for(
        value <- Enum.take_while(values, &is_literal/1),
        elem(value, 0) == :real_lit,
        {:rounded, held} <- [
          Logex.Real.held_as(type, Parser.value(value), Parser.spelling(value))
        ],
        do: {line, Parser.spelling(value), type, held}
      )

  defp rounded_global(_other), do: []

  defp lines([], entries, []), do: {:ok, Enum.reverse(entries)}
  defp lines([], entries, problems), do: {:error, Enum.reverse(problems), Enum.reverse(entries)}

  defp lines([tokens | rest], entries, problems),
    do:
      lines(
        rest,
        entries,
        problems,
        counted(grouped(Enum.find(tokens, &delimiter?/1), tokens), tokens)
      )

  defp lines(rest, entries, problems, {:ok, entry}), do: lines(rest, [entry | entries], problems)

  defp lines(rest, entries, problems, {:error, problem, declared}),
    do: lines(rest, Enum.reverse(declared, entries), [problem | problems])

  # `(`, `|` and `)` delimit a program's branch groups, and a configuration has none.
  defp delimiter?({kind, _location}) when kind in [:bst, :nxb, :bnd], do: true
  defp delimiter?(_token), do: false

  defp grouped(nil, tokens), do: line(tokens)

  # The delimiter is the line's one mistake, but the words before it are read first, so a
  # line that names something still declares it, as any other broken line does.
  defp grouped(delimiter, tokens),
    do:
      {:error, fail(delimiter, "a configuration line cannot hold `#{symbol(delimiter)}`"),
       before_delimiter(Enum.take_while(tokens, &(not delimiter?(&1))))}

  defp before_delimiter([]), do: []
  defp before_delimiter(words), do: placeholders(line(words))

  defp placeholders({:ok, entry}), do: declared(entry)

  defp placeholders({:error, _problem, declared}),
    do: Enum.flat_map(declared, &placeholder/1)

  # Decision 301: a line refused for its qualifier alone declares its global, an element,
  # but one broken by a delimiter as well only names it.
  defp placeholder({:declared, _line, _named} = placeholder), do: [placeholder]
  defp placeholder(element), do: declared(element)

  # A `program` line broken before its instance's name, delimiters aside, still declares
  # a program, one it cannot name: a configuration it is in is not told it declares none.
  defp counted({:error, problem, []}, tokens),
    do: {:error, problem, unnamed(Enum.find(tokens, &(not delimiter?(&1))))}

  defp counted(read, _tokens), do: read

  defp unnamed({:name, _, word} = first), do: program_line(String.downcase(word), first)
  defp unnamed(_number_or_nothing), do: []

  defp program_line("program", first),
    do: [{:declared, line_of(first), %{kind: :instance, name: nil}}]

  defp program_line(_word, _first), do: []

  # A line is read by its first word, and is never empty: the lexer coalesces newlines.
  defp line([{:name, _, word} = first | rest]),
    do: keyed(Map.get(@keywords, String.downcase(word)), String.downcase(word), first, rest)

  defp line([first | _rest]) when is_literal(first),
    do: {:error, fail(first, unknown(plain(first))), []}

  defp keyed(:line, "task", first, rest), do: task(rest, first, line_of(first))
  defp keyed(:line, "var_global", first, rest), do: global(rest, first, line_of(first))
  defp keyed(:line, "program", first, rest), do: program(rest, first, line_of(first))
  defp keyed(nil, _key, {:name, _, word} = first, rest), do: unkeyed(word, first, rest)

  # A word that belongs on a line is told which.
  defp keyed(place, _key, {:name, _, word} = first, _rest),
    do: {:error, fail(first, "a line cannot start with `#{word}`: " <> belongs(place)), []}

  defp belongs(:task),
    do: "it goes on a `task` line, as in `task fast interval 10 priority 1`"

  defp belongs(:program),
    do: "it goes on a `program` line, as in `program m1 motor with fast`"

  defp belongs(:qualifier),
    do:
      "it goes on a `var_global` line, straight after `var_global`, as in " <>
        "`var_global retain total_boxes dint 0`"

  defp belongs(_global_or_type),
    do: "it goes on a `var_global` line, as in `var_global k1 bool at panel.q.0`"

  defp unkeyed(word, first, rest), do: dotted(String.contains?(word, "."), word, first, rest)

  defp dotted(true, path, first, rest), do: connection(rest, path, first, line_of(first))
  defp dotted(false, word, first, _rest), do: {:error, fail(first, unknown(word)), []}

  defp unknown(word), do: suggested(Declarations.suggest(word, @starts), word)

  defp suggested("", word),
    do:
      "unknown configuration line `#{word}`: a line starts with `task`, `var_global` or " <>
        "`program`, or is a connection, as in `m1.start pb_start_1`"

  defp suggested(suggestion, word), do: "unknown configuration line `#{word}`" <> suggestion

  # task -> 'task' NAME ['continuous'] ['single' NAME] ['interval' INT] ['priority' INT]
  #         ['watchdog' INT]
  defp task([], first, _line),
    do: {:error, fail(first, "`task` needs a name, as in `task fast interval 10 priority 1`"), []}

  defp task([token | _rest], _first, _line) when is_literal(token),
    do: {:error, fail(token, "expected a task's name after `task`, found #{describe(token)}"), []}

  defp task([{:name, _, word} = token | rest], _first, line),
    do: named_task(String.downcase(word), word, token, {rest, line})

  # An input's word where the name goes is read as itself: the name is missing.
  defp named_task(key, word, token, _rest) when key in @input_words,
    do:
      {:error,
       fail(
         token,
         "`task` needs a name before `#{word}`, as in `task fast interval 10 priority 1`"
       ), []}

  defp named_task(_key, name, _token, {rest, line}) do
    task = %Logex.Configuration.Task{name: name, priority: nil, line: line}
    inputs(rest, task)
  end

  defp inputs([], task), do: {:ok, task}

  defp inputs([{:name, _, word} = token | rest], task),
    do: input(Map.fetch(@inputs, String.downcase(word)), token, rest, task)

  defp inputs([token | _rest], task),
    do: {:error, fail(token, unexpected_on_task(token, task)), declared(task)}

  defp input(:error, token, _rest, task),
    do: {:error, fail(token, unexpected_on_task(token, task)), declared(task)}

  defp input({:ok, {rank, field}}, {:name, _, word} = token, rest, task) do
    key = String.downcase(word)
    ordered(order(Map.fetch!(task, field), key, rank, task), {key, field}, token, {rest, task})
  end

  defp ordered(:ok, {key, field}, token, {rest, task}), do: value(rest, key, field, token, task)

  defp ordered(message, _input, token, {_rest, task}),
    do: {:error, fail(token, message), declared(task)}

  # A task's inputs come once each, in IEC's order: an input given after a later one is
  # told it goes before. One not given is nil, or false for `continuous` (M4-2), which
  # comes first and so is never a later one.
  defp order(given, key, rank, task) when given in [nil, false],
    do: before(Enum.find(@order, &later?(&1, rank, task)), key)

  defp order(_given, key, _rank, task),
    do: "`#{key}` is given twice on the line of task `#{task.name}`"

  defp later?(other, rank, task) do
    {later, field} = Map.fetch!(@inputs, other)
    later > rank and Map.fetch!(task, field) != nil
  end

  defp before(nil, _key), do: :ok

  defp before(later, key), do: "`#{key}` goes before `#{later}`, as in " <> in_order(key, later)

  defp in_order("continuous", _later), do: "`task main continuous watchdog 200`"
  defp in_order("single", _later), do: "`task parts single part_in interval 1000 priority 2`"
  defp in_order(_key, "watchdog"), do: "`task fast interval 10 priority 1 watchdog 50`"
  defp in_order(_interval, _priority), do: "`task fast interval 10 priority 1`"

  # `continuous` takes no value: it says what kind of task the line declares (M4-2). A
  # single takes a name, which check/1 reads (M2-6), but not an input's word, which is
  # the next input: the name is missing. The others take a number, which the lexer reads
  # whole, so an interval and a watchdog are whole numbers of milliseconds (decision 13).
  defp value(rest, "continuous", field, _token, task),
    do: inputs(rest, Map.put(task, field, true))

  defp value([{:name, _, name} | rest] = tokens, "single", field, token, task),
    do:
      single_value(
        String.downcase(name) in @input_words,
        {name, rest, tokens},
        token,
        {field, task}
      )

  defp value([number | rest], key, field, _token, task)
       when key != "single" and is_int_lit(number),
       do: inputs(rest, Map.put(task, field, Parser.value(number)))

  defp value(rest, key, _field, token, task), do: refused_value(rest, key, token, task)

  defp single_value(false, {name, rest, _tokens}, _token, {field, task}),
    do: inputs(rest, Map.put(task, field, name))

  defp single_value(true, {_name, _rest, tokens}, token, {_field, task}),
    do: refused_value(tokens, "single", token, task)

  defp refused_value(rest, key, token, task),
    do: {:error, fail(at_found(rest, token), takes(key) <> found(rest)), declared(task)}

  defp takes("single"), do: "`single` takes a bool global's name, as in `single estop`"
  defp takes("interval"), do: "`interval` takes a number of milliseconds, as in `interval 10`"
  defp takes("priority"), do: "`priority` takes a number, 0 the highest, as in `priority 1`"
  defp takes("watchdog"), do: "`watchdog` takes a number of milliseconds, as in `watchdog 50`"

  defp unexpected_on_task(token, task),
    do:
      "unexpected #{describe(token)} on the line of task `#{task.name}`: a task takes " <>
        "`continuous`, `single`, `interval`, `priority` and `watchdog`"

  # global -> 'var_global' [QUALIFIER] NAME TYPE [INT] ['at' NAME]
  #         | 'var_global' [QUALIFIER] NAME ARRAY INT* ['at' NAME]   (M5-11, M6-3)
  #
  # M6-3: a qualifier straight after `var_global`, then the line as before, the global
  # holding it; one after it, given twice or both, is the line's one mistake.
  defp global([{:name, _, word} = token | rest], first, line)
       when may_qualify(word),
       do: qualifier(Map.get(@qualifiers, String.downcase(word)), token, {rest, first, line})

  defp global(rest, first, line), do: unqualified(rest, first, line)

  defp qualifier(nil, token, {rest, first, line}), do: unqualified([token | rest], first, line)

  defp qualifier(retain, {:name, _, word} = token, {rest, _first, line}),
    do: after_qualifier(rest, {retain, word, token}, line)

  defp after_qualifier([], {_retain, word, token}, _line),
    do:
      {:error,
       fail(
         token,
         "`var_global #{word}` needs a name and a type, as in " <>
           "`var_global #{word} total_boxes dint 0`"
       ), []}

  defp after_qualifier([{:name, _, second} = token | rest], {retain, word, first}, line)
       when may_qualify(second),
       do:
         second_word(
           Map.get(@qualifiers, String.downcase(second)),
           token,
           {rest, {retain, word, first}, line}
         )

  defp after_qualifier(rest, {retain, _word, token}, line),
    do: qualified(unqualified(rest, token, line), retain)

  defp second_word(nil, token, {rest, {retain, _word, first}, line}),
    do: qualified(unqualified([token | rest], first, line), retain)

  # Decision 301 (the maintainer, 2026-10-29), decision 294's rule in a configuration
  # file: a line refused for its qualifiers alone, given twice or both, is read on without
  # them and declares its global with none, so its uses are checked; one broken another way
  # too only names it, as every broken line does (decision 42).
  defp second_word(_second, {:name, _, second} = token, {rest, {_retain, word, first}, line}),
    do:
      {:error, fail(token, both(String.downcase(second) == String.downcase(word), word, second)),
       still_declared(unqualified(rest, first, line))}

  # The global read on holds no qualifier: only a line read whole is given one (qualified/2).
  defp still_declared({:ok, global}), do: [global]
  defp still_declared({:error, _diagnostic, declared}), do: declared

  defp both(true, word, second),
    do:
      "`#{second}` is given twice: a global takes `#{word}` once, as in " <>
        "`var_global #{word} total_boxes dint 0`"

  defp both(false, word, second),
    do: "a global takes `retain` or `non_retain`, not both: found `#{word}` and `#{second}`"

  defp qualified({:ok, global}, retain), do: {:ok, %{global | retain: retain}}
  defp qualified(broken, _retain), do: broken

  # A qualifier anywhere else on a `var_global` line is told where it goes, and since
  # decision 301 the line is read on past it, `rest` read as it would have been, so that a
  # line refused for its qualifier alone declares its global with none.
  defp misplaced(token, word, global, read_on),
    do:
      {:error,
       fail(
         token,
         "`#{word}` comes straight after `var_global`, as in " <>
           "`var_global #{String.downcase(word)} #{global.name} #{example_type(global.type)}`"
       ), still_declared(read_on.())}

  defp example_type(nil), do: "dint"
  defp example_type(type), do: type_text(type)

  defp unqualified([], first, _line),
    do:
      {:error, fail(first, "`var_global` needs a name and a type, as in `var_global estop bool`"),
       []}

  defp unqualified([token | _rest], _first, _line) when is_literal(token),
    do:
      {:error,
       fail(token, "expected a global's name after `var_global`, found #{describe(token)}"), []}

  defp unqualified([{:name, _, word} = token | rest], first, line),
    do: named_global(String.downcase(word), word, token, {rest, first, line})

  # A type word or `at` where the name goes is read as itself: the name is missing.
  defp named_global(key, word, token, _rest) when key in @unnamed,
    do:
      {:error,
       fail(token, "`var_global` needs a name before `#{word}`, as in `var_global estop bool`"),
       []}

  defp named_global(_key, name, _token, {rest, first, line}),
    do: typed(rest, %Global{name: name, type: nil, line: line}, first)

  defp typed([], global, first),
    do:
      {:error,
       fail(
         first,
         "`#{global.name}` needs a type, as in `var_global #{global.name} bool` or " <>
           "`var_global #{global.name} dint`"
       ), declared(global)}

  defp typed([token | _rest], global, _first) when is_literal(token),
    do:
      {:error,
       fail(token, "`#{global.name}` needs a type before its initial value #{describe(token)}"),
       declared(global)}

  defp typed([{:name, _, word} = token | rest], global, _first),
    do: type_word(String.downcase(word), word, token, {rest, global})

  defp type_word("at", _word, token, {_rest, global}),
    do:
      {:error,
       fail(
         token,
         "`#{global.name}` needs a type before `at`, as in " <>
           "`var_global #{global.name} bool at panel.q.0`"
       ), declared(global)}

  defp type_word(key, _word, _token, {rest, global}) when is_map_key(@types, key),
    do: initial(rest, %{global | type: Map.fetch!(@types, key)})

  defp type_word(key, word, token, {rest, global}) when is_map_key(@qualifiers, key),
    do: misplaced(token, word, global, fn -> typed(rest, global, token) end)

  # M5-11 (decision 151): an array's type word, `int[8]` or `real[4,8]`, its sizes literal
  # numbers, then an initial list of one literal an element, as a declaration line's, which
  # check/1 judges, its length and each value.
  defp type_word(key, word, token, {rest, global})
       when binary_part(key, byte_size(key) - 1, 1) == "]",
       do: array_word(Declarations.array_word(word), word, token, {rest, global})

  defp type_word(_key, word, token, {_rest, global}),
    do:
      {:error, fail(token, unknown_type(FbType.builtin(word), word, global.name)),
       declared(global)}

  defp array_word({:ok, {:array, type, _dims} = array}, _word, _token, {rest, global}),
    do: listed(rest, %{global | type: array}, type, [])

  defp array_word(:error, word, token, {_rest, global}),
    do:
      {:error, fail(token, unknown_array(FbType.builtin(base_word(word)), word, global.name)),
       declared(global)}

  defp base_word(word), do: Logex.Name.base(word)

  # M5-14 (decision 154): an array of instances is a program's own, as an instance is.
  defp unknown_array(%FbType{name: type}, word, name),
    do:
      "`#{name}` cannot be an array of #{type}s, `#{word}`: a global array's type is " <>
        "#{a_global()} with its sizes, and an array of #{type}s is declared inside a " <>
        "program, as in `var #{name} #{word}`"

  defp unknown_array(nil, word, name),
    do:
      "unknown type `#{word}`: a global array's type is #{a_global()} with its sizes, " <>
        "literal numbers, as in `var_global #{name} int[8]`"

  defp listed([value | rest], global, type, values) when is_literal(value),
    do: listed(rest, global, type, [held(type, Parser.value(value)) | values])

  # Decision 301: a qualifier among an array's initial values, or before them, is told
  # where it goes and the list read on past it, as the line without it reads.
  defp listed([{:name, _, word} = token | rest], global, type, values)
       when may_qualify(word),
       do:
         listed_word(
           is_map_key(@qualifiers, String.downcase(word)),
           token,
           {rest, global},
           {type, values}
         )

  defp listed(rest, global, _type, values), do: list_done(rest, global, values)

  defp listed_word(true, {:name, _, word} = token, {rest, global}, {type, values}),
    do: misplaced(token, word, global, fn -> listed(rest, global, type, values) end)

  defp listed_word(false, token, {rest, global}, {_type, values}),
    do: list_done([token | rest], global, values)

  defp list_done(rest, global, []), do: located(rest, global)

  defp list_done(rest, global, values),
    do: located(rest, %{global | initial: Enum.reverse(values)})

  defp unknown_type(%FbType{name: type}, _word, name),
    do:
      "`#{name}` cannot be #{Declarations.a_or_an(type, "`#{type}`")}: a global's type is " <>
        "#{a_global()}, and " <>
        "#{Declarations.a_or_an(type)} is declared inside a program, as in `var #{name} #{type}`"

  defp unknown_type(nil, word, _name),
    do:
      "unknown type `#{word}`: a global's type is #{a_global()}" <>
        Declarations.suggest(word, Declarations.type_words(), & &1, "types")

  # The elementary types a global may have, each by its word, from the one table: `bool`,
  # `sint`, … or `ulint` (M5-3).
  defp a_global, do: Declarations.either(&"`#{Declarations.word(&1)}`")

  defp initial([value | rest], global) when is_literal(value),
    do: located(rest, %{global | initial: held(global.type, Parser.value(value))})

  # Decision 301: a qualifier where the initial value goes, `var_global total dint retain
  # 0`, is told where it goes and the value read on past it, as the line without it reads.
  defp initial([{:name, _, word} = token | rest], global) when may_qualify(word),
    do: initial_word(is_map_key(@qualifiers, String.downcase(word)), token, {rest, global})

  defp initial(rest, global), do: located(rest, global)

  defp initial_word(true, {:name, _, word} = token, {rest, global}),
    do: misplaced(token, word, global, fn -> initial(rest, global) end)

  defp initial_word(false, token, {rest, global}), do: located([token | rest], global)

  # M5-10 (decision 156): a real global's real initial value is read as the real's nearest
  # value, so that `print/1` spells it as the shortest text that reads back to it, and the
  # round trip is exact; any other value is read as it is written, which `check/1` judges,
  # one past the range or, since decision 216, one a write would flush to 0.0 among them.
  defp held(type, value) when type in @reals and is_float(value),
    do: real_held(Declarations.holds?(type, value), type, value)

  defp held(_type, value), do: value

  defp real_held(true, type, value), do: Logex.Real.nearest(type, value)
  defp real_held(false, _type, value), do: value

  defp located([], global), do: {:ok, global}

  defp located([{:name, _, word} = token | rest], %Global{at: nil} = global),
    do: at(String.downcase(word), token, rest, global)

  # M6-3: a qualifier after the location is told where it goes.
  defp located([{:name, _, word} = token | rest], global) when may_qualify(word),
    do: late(is_map_key(@qualifiers, String.downcase(word)), token, word, {rest, global})

  # A number after the initial value, or anything after the location.
  defp located([extra | _rest], global),
    do: {:error, fail(extra, after_global(extra, global)), declared(global)}

  # Decision 301: a qualifier where the location goes, before the location, `at retain
  # panel.i.0`, is told where it goes and the location read on past it. One the line ends
  # on is read as the location, as before, so that a global printed with any location
  # reads back to it, which check/1 judges.
  defp at("at", token, [{:name, _, location} = word, {:name, _, _} = next | rest], global)
       when may_qualify(location),
       do:
         at_word(
           is_map_key(@qualifiers, String.downcase(location)),
           token,
           [word, next | rest],
           global
         )

  defp at("at", _token, [{:name, _, location} | rest], global),
    do: located(rest, %{global | at: location})

  defp at("at", token, rest, global),
    do:
      {:error,
       fail(at_found(rest, token), "`at` needs a location, as in `at panel.i.0`" <> found(rest)),
       declared(global)}

  defp at(key, {:name, _, word} = token, rest, global) when is_map_key(@qualifiers, key),
    do: misplaced(token, word, global, fn -> located(rest, global) end)

  defp at(_word, token, _rest, global),
    do: {:error, fail(token, after_global(token, global)), declared(global)}

  defp at_word(true, token, [{:name, _, word} = qualifier | rest], global),
    do: misplaced(qualifier, word, global, fn -> at("at", token, rest, global) end)

  defp at_word(false, _token, [{:name, _, location} | rest], global),
    do: located(rest, %{global | at: location})

  defp late(true, token, word, {rest, global}),
    do: misplaced(token, word, global, fn -> located(rest, global) end)

  defp late(false, token, _word, {_rest, global}),
    do: {:error, fail(token, after_global(token, global)), declared(global)}

  defp after_global(token, global),
    do: "unexpected #{describe(token)} after the declaration of `#{global.name}`"

  # program -> 'program' NAME NAME ['with' NAME]
  defp program([], first, _line),
    do:
      {:error,
       fail(
         first,
         "`program` needs an instance name and a program type, as in `program m1 motor`"
       ), []}

  defp program([token | _rest], _first, _line) when is_literal(token),
    do:
      {:error, fail(token, "expected an instance name after `program`, found #{describe(token)}"),
       []}

  # The review after Milestone 6 (a7-docs-13): a qualifier before an instance's name and
  # its type, `program retain m1 motor`, IEC's `PROGRAM RETAIN`, which logex leaves for
  # later (decision 283), is told so at its word, the line read on without it and declaring
  # its instance, whose uses are checked, as a `var_global` line refused for its qualifier
  # alone declares its global (decision 301), where until then it gave three diagnostics
  # that named none of it. Two words after it, `program retain motor`, or a type and
  # `with`, still name an instance by a keyword, refused as decision 298 has it.
  defp program(
         [{:name, _, word} = token | [{:name, _, _}, {:name, _, type} | _] = rest],
         first,
         line
       )
       when may_qualify(word),
       do:
         program_qualified(
           {Map.get(@qualifiers, String.downcase(word)), String.downcase(type)},
           token,
           rest,
           {first, line}
         )

  defp program([{:name, _, name} | rest], first, line),
    do: typed_program(rest, %Instance{name: name, type: nil, line: line}, first)

  defp program_qualified({nil, _type}, {:name, _, name}, rest, {first, line}),
    do: typed_program(rest, %Instance{name: name, type: nil, line: line}, first)

  defp program_qualified({_qualifier, "with"}, {:name, _, name}, rest, {first, line}),
    do: typed_program(rest, %Instance{name: name, type: nil, line: line}, first)

  defp program_qualified(_qualified, {:name, _, word} = token, rest, {first, line}),
    do:
      {:error,
       fail(
         token,
         "`#{word}` before an instance's name is IEC's `PROGRAM #{String.upcase(word)}`, " <>
           "which logex does not have: mark in its program what it keeps, as in " <>
           "`var retain count dint`"
       ), still_declared(program(rest, first, line))}

  defp typed_program([], instance, first),
    do:
      {:error,
       fail(
         first,
         "`program #{instance.name}` needs a program type, as in " <>
           "`program #{instance.name} motor`"
       ), declared(instance)}

  defp typed_program([token | _rest], instance, _first) when is_literal(token),
    do:
      {:error,
       fail(
         token,
         "expected a program type after `program #{instance.name}`, found #{describe(token)}"
       ), declared(instance)}

  defp typed_program([{:name, _, type} = token | rest], instance, _first),
    do: program_type(String.downcase(type), type, token, {rest, instance})

  # `with` where the type goes is read as itself: the type is missing.
  defp program_type(key, word, token, {_rest, instance}) when key in @after_type,
    do:
      {:error,
       fail(
         token,
         "`program #{instance.name}` needs a program type before `#{word}`, as in " <>
           "`program #{instance.name} motor with fast`"
       ), declared(instance)}

  defp program_type(_key, type, _token, {rest, instance}),
    do: scheduled(rest, %{instance | type: type})

  # The type is read: then `with` and a task, or nothing.
  defp scheduled([], instance), do: {:ok, instance}

  defp scheduled([{:name, _, word} = token | rest], %Instance{task: nil} = instance),
    do: with_task(String.downcase(word), token, rest, instance)

  defp scheduled([extra | _rest], instance),
    do: {:error, fail(extra, after_program(extra, instance)), declared(instance)}

  defp with_task("with", _token, [{:name, _, task} | rest], instance),
    do: scheduled(rest, %{instance | task: task})

  defp with_task("with", token, rest, instance),
    do:
      {:error,
       fail(
         at_found(rest, token),
         "`with` needs a task, as in `program #{instance.name} #{instance.type} with fast`" <>
           found(rest)
       ), declared(instance)}

  defp with_task(_word, token, _rest, instance),
    do: {:error, fail(token, after_program(token, instance)), declared(instance)}

  defp after_program(token, %Instance{task: nil} = instance),
    do: "unexpected #{describe(token)} after `program #{instance.name} #{instance.type}`"

  defp after_program(token, instance),
    do:
      "unexpected #{describe(token)} after " <>
        "`program #{instance.name} #{instance.type} with #{instance.task}`"

  # connection -> PATH (NAME | INT)
  defp connection(rest, path, first, line) do
    [instance, member] = String.split(path, ".", parts: 2)
    connection = %Connection{instance: instance, member: member, to: nil, line: line}
    whole_instance(Logex.Name.word(instance), connection, rest, first)
  end

  # RV-2's review: the path's first part names a program instance whole, so `k1[1].a`,
  # which the lexer reads as one name, is a broken line told so, where it reached
  # `Logex.Configuration.check/1` as the host's mistake. It still connects `k1`'s `a`, for
  # what checks the rest.
  defp whole_instance(nil, connection, rest, first), do: wire(rest, connection, first)

  defp whole_instance(word, connection, _rest, first),
    do:
      {:error,
       fail(
         first,
         "`#{path(connection)}` names an element of `#{word}`: a connection's instance is " <>
           "named whole, never by one of its elements, as in `#{word}.#{connection.member}`"
       ), declared(%{connection | instance: word})}

  defp wire([{:name, _, global}], connection, _first), do: {:ok, %{connection | to: global}}

  defp wire([value], connection, _first) when is_literal(value),
    do: {:ok, %{connection | to: Parser.value(value)}}

  defp wire([], connection, first),
    do:
      {:error,
       fail(
         first,
         "`#{path(connection)}` needs a global or a constant to connect, as in " <>
           "`#{path(connection)} pb_start_1`"
       ), declared(connection)}

  defp wire([to, extra | _rest], connection, _first),
    do:
      {:error,
       fail(extra, "unexpected #{describe(extra)} after `#{path(connection)} #{plain(to)}`"),
       declared(connection)}

  defp path(%Connection{instance: instance, member: member}), do: "#{instance}.#{member}"

  # What a broken line declares, so nothing that names it is reported again.
  defp declared(%Logex.Configuration.Task{name: name, line: line}),
    do: [{:declared, line, %{kind: :task, name: name}}]

  defp declared(%Global{name: name, line: line}),
    do: [{:declared, line, %{kind: :global, name: name}}]

  defp declared(%Instance{name: name, line: line}),
    do: [{:declared, line, %{kind: :instance, name: name}}]

  defp declared(%Connection{instance: instance, member: member, line: line}),
    do: [{:declared, line, %{kind: :connection, instance: instance, member: member}}]

  # A word of the wrong kind is located at itself; a missing one at the word that wants it.
  defp at_found([], token), do: token
  defp at_found([found | _rest], _token), do: found

  defp found([]), do: ""
  defp found([token | _rest]), do: ", found #{describe(token)}"

  defp describe({:name, _, word}), do: "`#{word}`"
  defp describe(literal) when is_literal(literal), do: "`#{Parser.spelling(literal)}`"

  defp plain({:name, _, word}), do: word
  defp plain(literal) when is_literal(literal), do: Parser.spelling(literal)

  defp symbol({:bst, _}), do: "("
  defp symbol({:nxb, _}), do: "|"
  defp symbol({:bnd, _}), do: ")"

  defp line_of({:name, {line, _column}, _word}), do: line

  defp fail({_kind, location, _value}, message), do: problem(:configure, location, message)

  defp fail({kind, location, _value, _spelling}, message) when kind in [:int_lit, :real_lit],
    do: problem(:configure, location, message)

  defp fail({_kind, location}, message), do: problem(:configure, location, message)

  defp problem(stage, {line, column}, message),
    do: %Diagnostic{stage: stage, line: line, column: column, message: message}

  # Tokens to lines: a line is the tokens between two `rnd`s, and is never empty.
  defp split([{:rnd, _} | rest], line, lines), do: split(rest, [], add(line, lines))
  defp split([token | rest], line, lines), do: split(rest, [token | line], lines)
  defp split([], line, lines), do: Enum.reverse(add(line, lines))

  defp add([], lines), do: lines
  defp add(line, lines), do: [Enum.reverse(line) | lines]

  # Published text: docs/organisation.md §4.9 and §4.10; decisions 227 and 601; RV-34.
  @doc """
  Gives the canonical text of a configuration, or of a list of entries.

  - Each entry is 1 line, in the sequence of the entries.
  - Keywords are lowercase, with 1 space between words, no indentation and no comments.
  - An entry with a line is printed on that line, and the lines between are empty.
  - Entries with no line, from Elixir, are printed on lines 1, 2, 3 and so on.

  `read/1` reads the text back to the same entries, with the exceptions of
  [What a line can say](#module-what-a-line-can-say). Each is on the line on which it was
  printed. This is how logex makes sure that data is what the text can say. The section about
  the round trip gives the real values that come back changed.

  logex prints a `%Logex.Configuration{}` as its elements, merged in line order, as the file
  that declared them has them. A configuration from Elixir has no lines. logex prints its
  tasks, then its globals, its program instances and its connections.

  ## The round trip

  The round trip is exact. For what `Logex.Configuration.compile/3` gives,
  `compile(config.name, print(config), config.programs)` gives it back, each element on its
  line, with its warnings. There are 2 exceptions.

  A real initial value of a `var_global` line with more digits than its real keeps gets a
  warning. The global holds the value that its real keeps. `print/1` writes the shortest text
  that reads back to that value. That text gets no warning. So the configuration comes back
  without this warning, and is otherwise the same.

  A connection holds the real constant as the double that its text writes. `print/1` writes the
  shortest text of that double. The warning comes back, and quotes the printed text, only if
  that text has more digits than the real of the member keeps.

  A configuration from `Logex.Configuration.new!/1` comes back with its elements numbered from
  line 1.

  Every configuration that `new!/1` accepts prints. A real global can have an initial value
  that is no value of its type, such as `initial: 0.1` on a `real`. `print/1` writes the
  shortest text that reads back to the value that the global holds, `0.1`, the nearest real.
  It comes back with that value as its `initial`: `0.10000000149011612`.

  The name and the programs of a configuration are arguments of
  `Logex.Configuration.compile/3`, which no line says. Its warnings are what `compile/3` gives.
  `print/1` prints none of these.

  ## Errors

  `print/1` raises `ArgumentError` in these cases:

  - Entries that no configuration line can say, as `entries!/1` does.
  - A configuration whose parts are not each a proper list of its elements.
  - A configuration whose lines are not all nil and do not rise.
  - A configuration with a line that 2 of its lists share.
  - An argument that is not a `%Logex.Configuration{}` or a list.
  """
  def print(%Logex.Configuration{
        tasks: tasks,
        globals: globals,
        instances: instances,
        connections: connections
      }) do
    parts = [tasks: tasks, globals: globals, instances: instances, connections: connections]
    Enum.each(parts, &part!/1)

    # Each list rises, so the one order of its elements is by line, which entries!/1 then
    # checks across the lists, a line two of them share refused; with no lines the sort
    # keeps them as listed.
    parts |> Keyword.values() |> Enum.concat() |> Enum.sort_by(& &1.line) |> print()
  end

  def print(entries) when is_list(entries) do
    _ = entries!(entries)
    text(entries)
  end

  def print(other),
    do:
      raise(
        ArgumentError,
        "Logex.Configuration.Text.print/1 takes a %Logex.Configuration{} or a list of " <>
          "entries, got: #{Logex.Lexer.inspected(other)}"
      )

  # One part of a configuration, a proper list of what its lines can say, in rising lines
  # or none, before the parts are merged: a merge would hide a list out of order.
  defp part!({part, entries}), do: part_listed!(proper?(entries), part, entries)

  defp part_listed!(true, _part, entries), do: entries!(entries)

  defp part_listed!(false, part, entries),
    do:
      raise(
        ArgumentError,
        "a configuration's #{part} must be a list of its elements, got: #{Logex.Lexer.inspected(entries)}"
      )

  defp proper?([]), do: true
  defp proper?([_entry | rest]), do: proper?(rest)
  defp proper?(_tail), do: false

  defp text(entries),
    do: entries |> Enum.reduce({1, []}, &placed/2) |> elem(1) |> Enum.reverse() |> Enum.join()

  defp placed(%{line: nil} = entry, {next, text}), do: {next + 1, [printed(entry) | text]}

  defp placed(%{line: line} = entry, {next, text}),
    do: {line + 1, [String.duplicate("\n", line - next) <> printed(entry) | text]}

  defp printed(%Logex.Configuration.Task{name: name, interval: interval, priority: priority} = t) do
    words =
      ["task", name] ++
        flagged(t.continuous) ++
        given("single", t.single) ++
        given("interval", interval) ++
        given("priority", priority) ++ given("watchdog", t.watchdog)

    Enum.join(words, " ") <> "\n"
  end

  defp printed(%Global{retain: nil} = global),
    do:
      Enum.join(
        ["var_global", global.name, type_text(global.type)] ++
          initial_text(global.type, global.initial) ++ given("at", global.at),
        " "
      ) <> "\n"

  # M6-3: the qualifier straight after `var_global`.
  defp printed(%Global{retain: retain} = global),
    do:
      "var_global #{qualifier_text(retain)} " <>
        String.replace_prefix(printed(%{global | retain: nil}), "var_global ", "")

  defp printed(%Instance{name: name, type: type, task: task}),
    do: Enum.join(["program", name, type] ++ given("with", task), " ") <> "\n"

  defp printed(%Connection{to: to} = connection),
    do: "#{path(connection)} #{spelled(nil, to)}\n"

  # M5-11: an array's type word, its elements' type and its sizes, `int[4,8]`, and its
  # initial list, a literal an element.
  defp type_text({:array, type, dims}), do: "#{Declarations.word(type)}[#{Enum.join(dims, ",")}]"
  defp type_text(type), do: Declarations.word(type)

  defp initial_text({:array, type, _dims}, values) when is_list(values),
    do: Enum.map(values, &"#{spelled(type, &1)}")

  defp initial_text(type, value), do: given(nil, spelled(type, value))

  defp qualifier_text(:retain), do: "retain"
  defp qualifier_text(:non_retain), do: "non_retain"

  defp flagged(true), do: ["continuous"]
  defp flagged(false), do: []

  # M5-10 (decision 156): a real global's float initial value in the shortest text that reads
  # back to the value it holds, its nearest, since decision 601 (RV-34) one that is no value
  # of its type, a `real`'s `0.1`, among them: a `real`'s the shortest whose nearest single
  # it is; and any other float, a constant's, whose type the line does not say,
  # `Float.to_string/1`'s, the shortest that reads back to the double.
  defp spelled(type, value) when type in @reals and is_float(value),
    do: Logex.Real.spelled(type, Logex.Real.nearest(type, value))

  defp spelled(_type, value) when is_float(value), do: Float.to_string(value)
  defp spelled(_type, value), do: value

  defp given(_word, nil), do: []
  defp given(nil, value), do: ["#{value}"]
  defp given(word, value), do: [word, value]

  # Published text: M2-6, M3-3, M4-2, M5-3, M5-11 and M6-3; decisions 97, 369, 601 and 717.
  @doc """
  Returns `entries` if the lines of a configuration file can say them. If not, it raises
  `ArgumentError`.

  It is the definition of the data of the text, as `Logex.Parser.well_formed!/1` is for a
  program. `print/1` checks its entries with it. It checks that the argument is a proper list,
  then each entry in order, then the lines. The message names the first entry that fails.

  A line can say a proper list of these entries.

  ### A `%Logex.Configuration.Task{}`

  - Its name is 1 name token to the lexer. It is not `continuous`, `single`, `interval`,
    `priority` or `watchdog` in any case, which a line reads as that keyword.
  - Its single is nil or 1 name token, and none of those 5 words in any case.
  - Its interval, priority and watchdog are each nil or an integer.
  - Its `continuous` is true or false.

  ### A `%Logex.Configuration.Global{}`

  - Its name is 1 name token to the lexer. It is not `at`, a type word or a qualifier in any
    case, which a line reads as that keyword.
  - Its `retain` is nil, `:retain` or `:non_retain`.
  - Its type is an elementary type, or an array of one, such as `{:array, :int, [4, 8]}`. The
    sizes are a non-empty list of integers.
  - Its initial value is nil or an integer. A real global also takes a float that its type
    holds (`Logex.Declarations.holds?/2`), as `Logex.Configuration.new!/1` does.
  - The initial value of an array is nil, or a non-empty list of the values of its elements.
    No value in the list is nil. Each value obeys the rules of an initial value of 1 global.
  - Its location is nil or 1 name token.

  ### A `%Logex.Configuration.Instance{}`

  - Its name, its type and its task, if it has one, are each 1 name token.
  - Its type is not `with` in any case, which a line reads as that keyword.

  ### A `%Logex.Configuration.Connection{}`

  - Its instance is a name with no `.`, because the first `.` begins the member. It does
    not name an element, as `k1[1]` does.
  - The instance and the member together are 1 name token, as in `m1.start`.
  - It is connected to the name of a global, which is 1 name token, or to a constant.

  ## The rules for all entries

  Each entry has the keys of its struct and no others. The lines are all nil, as from Elixir, or
  positive and rise from entry to entry, with 1 entry a line, as `read/1` gives them. A number
  can be negative, because a negative literal such as `-5` lexes, and it prints as it reads.

  An integer is written in at most 10,000 characters, its `-` among them. This applies to
  each integer in an entry, also to a size of an array and an element of an initial list.
  """
  def entries!(entries) do
    proper!(entries, entries)
    Enum.each(entries, &entry!/1)
    lines!(Enum.uniq(Enum.map(entries, & &1.line)), entries, nil)
    entries
  end

  # A proper list, walked to its end before anything walks it with `Enum`.
  defp proper!([], _entries), do: :ok
  defp proper!([_entry | rest], entries), do: proper!(rest, entries)

  defp proper!(_tail, entries),
    do: raise(ArgumentError, "entries must be a list, got: #{Logex.Lexer.inspected(entries)}")

  @keys Map.new(
          [Logex.Configuration.Task, Global, Instance, Connection],
          &{&1, Enum.sort(Map.keys(&1.__struct__()))}
        )

  # An entry's struct, with its keys and no others: a map that lacks one, or carries
  # another, would not read back as it is.
  defp entry!(%module{} = entry) when is_map_key(@keys, module),
    do: whole!(Enum.sort(Map.keys(entry)) == Map.fetch!(@keys, module), entry)

  defp entry!(entry), do: kind!(entry)

  defp whole!(true, %{line: line} = entry) when is_nil(line) or (is_integer(line) and line > 0),
    do: fields!(entry)

  defp whole!(true, entry),
    do: unsaid!("a line is a positive integer, or nil for an entry built in Elixir", entry)

  defp whole!(false, entry), do: kind!(entry)

  defp kind!(entry),
    do:
      raise(
        ArgumentError,
        unsaid(
          "an entry is a %Logex.Configuration.Task{}, %Logex.Configuration.Global{}, " <>
            "%Logex.Configuration.Instance{} or %Logex.Configuration.Connection{}, with its " <>
            "struct's keys",
          entry
        )
      )

  defp fields!(
         %Logex.Configuration.Task{name: name, interval: interval, priority: priority} = entry
       ) do
    name!(name, entry)
    keyword!(name, @input_words, "a task's name", entry)
    optional_name!(entry.single, entry)
    optional_keyword!(entry.single, @input_words, "a task's single", entry)
    count!(interval, entry)
    count!(priority, entry)
    count!(entry.watchdog, entry)
    continuous!(entry.continuous, entry)
  end

  defp fields!(%Global{name: name, type: type, initial: initial, at: at} = entry) do
    name!(name, entry)
    keyword!(name, @unnamed, "a global's name", entry)
    type!(type, entry)
    initial!(type, initial, entry)
    optional_name!(at, entry)
    retain!(entry.retain, entry)
  end

  defp fields!(%Instance{name: name, type: type, task: task} = entry) do
    name!(name, entry)
    name!(type, entry)
    keyword!(type, @after_type, "a program's type", entry)
    optional_name!(task, entry)
  end

  defp fields!(%Connection{instance: instance, member: member, to: to} = entry) do
    path!(instance, member, entry)
    to!(to, entry)
  end

  # M6-3: a line says a global's qualifier by its word straight after `var_global`, and by
  # none that it has none.
  defp retain!(retain, _entry) when retain in [nil, :retain, :non_retain], do: :ok

  defp retain!(_retain, entry),
    do: unsaid!("a global's retain is :retain, :non_retain or nil", entry)

  # M4-2: a line says a task is continuous by a word, and by its absence that it is not.
  defp continuous!(continuous, _entry) when is_boolean(continuous), do: :ok

  defp continuous!(_continuous, entry),
    do: unsaid!("a task's continuous is true or false", entry)

  defp type!(type, _entry) when is_elementary(type), do: :ok

  # M5-11: an array of an elementary type, its sizes one integer a dimension, which a type
  # word holds as written, so that it reads back as it is.
  defp type!({:array, type, [_ | _] = dims}, entry) when is_elementary(type),
    do: sizes!(proper?(dims) and Enum.all?(dims, &is_integer/1), dims, entry)

  defp type!(_type, entry),
    do:
      unsaid!(
        "a global's type is " <>
          Declarations.either(&Logex.Lexer.inspected/1) <>
          ", or an array of one, as in `{:array, :int, [8]}`",
        entry
      )

  # Decision 717: each size is a number, which a line writes as one (count!/2).
  defp sizes!(true, dims, entry), do: Enum.each(dims, &count!(&1, entry))

  defp sizes!(false, _dims, entry),
    do: unsaid!("an array's sizes are a list of integers", entry)

  # A connection's first word is one name token, split at its first `.`: what `read/1`
  # reads as instance and member is exactly what joins back into that token.
  defp path!(instance, member, entry) when is_binary(instance) and is_binary(member) do
    name!(instance, entry)
    undotted!(String.contains?(instance, "."), entry)
    name!(instance <> "." <> member, entry)
    named_whole!(Logex.Name.word(instance), entry)
  end

  defp path!(_instance, _member, entry), do: unsaid!("a name lexes as one name token", entry)

  defp undotted!(false, _entry), do: :ok

  defp undotted!(true, entry),
    do: unsaid!("a connection's instance has no `.`: its first `.` begins the member", entry)

  # Decision 717: `read/1` refuses a connection to an element's instance, `k1[1].a`
  # (whole_instance/4), so no line says one.
  defp named_whole!(nil, _entry), do: :ok

  defp named_whole!(_word, entry),
    do:
      unsaid!(
        "a connection's instance is named whole, never by one of its elements",
        entry
      )

  defp to!(to, entry) when is_binary(to), do: name!(to, entry)
  defp to!(to, entry) when is_integer(to), do: count!(to, entry)
  defp to!(to, _entry) when is_float(to), do: :ok

  defp to!(_to, entry),
    do: unsaid!("a connection is to a global, by its name, or to a constant", entry)

  # A keyword a line reads in this place, in any case: `var_global at bool` reads `at` as
  # the keyword, so no line names a global `at`.
  defp keyword!(word, keywords, place, entry),
    do: read_as!(String.downcase(word) in keywords, keywords, place, entry)

  defp read_as!(false, _keywords, _place, _entry), do: :ok

  defp read_as!(true, keywords, place, entry),
    do:
      unsaid!(
        "#{place} is not #{either(keywords)}, in any case: a line reads that word as its " <>
          "keyword",
        entry
      )

  defp either([word]), do: "`#{word}`"

  defp either(words) do
    {init, [last]} = Enum.split(Enum.map(words, &"`#{&1}`"), -1)
    Enum.join(init, ", ") <> " or " <> last
  end

  defp optional_keyword!(nil, _keywords, _place, _entry), do: :ok
  defp optional_keyword!(word, keywords, place, entry), do: keyword!(word, keywords, place, entry)

  defp optional_name!(nil, _entry), do: :ok
  defp optional_name!(name, entry), do: name!(name, entry)

  # The lexer is the one rule for a name, as it is for a program's tree.
  defp name!(word, entry) when is_binary(word),
    do: one_name!(Logex.Lexer.tokenize(word), word, entry)

  defp name!(_word, entry), do: unsaid!("a name lexes as one name token", entry)

  defp one_name!({:ok, [{:name, _, word}], _end_line}, word, _entry), do: :ok
  defp one_name!(_lexed, _word, entry), do: unsaid!("a name lexes as one name token", entry)

  # M5-10: a real global's initial value may be a float, as a line reads one: since
  # decision 601 (RV-34) any its type holds, as `Logex.Configuration.new!/1` judges it, a
  # `real`'s `0.1` among them, which a line reads as its nearest value, so `print/1` spells
  # that value, and the text reads back to the value the global holds.
  defp initial!(type, initial, entry) when type in @reals and is_float(initial),
    do: real_value!(Declarations.holds?(type, initial), entry)

  # M5-11: an array's initial list, a literal an element, each as a global's own value is,
  # and never empty, since a line with no initial value says nil.
  defp initial!({:array, type, _dims}, [_ | _] = initial, entry),
    do: listed!(proper?(initial), type, initial, entry)

  defp initial!({:array, _type, _dims}, nil, _entry), do: :ok

  defp initial!({:array, _type, _dims}, _initial, entry), do: unlisted!(entry)

  defp initial!(_type, initial, entry), do: count!(initial, entry)

  defp listed!(true, type, initial, entry), do: Enum.each(initial, &element!(type, &1, entry))

  defp listed!(false, _type, _initial, entry), do: unlisted!(entry)

  # A line has no word for an element with no value: print/1 wrote nothing for a nil, so
  # that `[1, nil, 2]` read back as `[1, 2]`.
  defp element!(_type, nil, entry), do: unlisted!(entry)
  defp element!(type, value, entry), do: initial!(type, value, entry)

  defp unlisted!(entry),
    do: unsaid!("an array global's initial value is nil or a list of its elements' values", entry)

  defp real_value!(true, _entry), do: :ok

  defp real_value!(false, entry),
    do:
      unsaid!(
        "a real global's real initial value is one its type holds, within its range and " <>
          "not written as 0.0",
        entry
      )

  defp count!(nil, _entry), do: :ok

  defp count!(n, entry) when is_integer(n), do: written!(Logex.Lexer.long_number?(n), entry)

  defp count!(_n, entry), do: unsaid!("a number is an integer", entry)

  # Decision 717: the lexer refuses a longer number (decision 369), so no line says one.
  defp written!(false, _entry), do: :ok

  defp written!(true, entry),
    do:
      unsaid!(
        "a number is written in at most #{Logex.Lexer.longest_number()} characters, its " <>
          "`-` among them",
        entry
      )

  # Lines are where a file declares each entry: none from Elixir, or rising, one a line.
  defp lines!([nil], _entries, _last), do: :ok
  defp lines!(_lines, [], _last), do: :ok

  defp lines!(lines, [%{line: line} | rest], last)
       when is_integer(line) and (last == nil or line > last),
       do: lines!(lines, rest, line)

  defp lines!(_lines, [entry | _rest], last),
    do:
      unsaid!(
        "lines are nil for entries built in Elixir, or rise from entry to entry, one entry " <>
          "a line#{after_line(last)}",
        entry
      )

  defp after_line(nil), do: ", and no line is nil beside one that is not"
  defp after_line(last), do: ", and this one comes after line #{last}"

  defp unsaid!(rule, entry), do: raise(ArgumentError, unsaid(rule, entry))

  # Decision 515 (c), RV-24: the refusal's text apart from its raise, so that a function
  # whose one clause refuses raises itself (kind!/1), where Dialyzer read one that only
  # called another to raise as a function with no local return.
  defp unsaid(rule, entry),
    do: "not an entry a configuration file can say: #{rule}, got: #{Logex.Lexer.inspected(entry)}"
end
