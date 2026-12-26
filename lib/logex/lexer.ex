defmodule Logex.Lexer do
  # Published text: decisions 97 (a signed integer, M3-3), 149 and 150 (reals and based
  # numbers, M5-7 and M5-10), 151 (subscripts, M5-11), 160 (a tag's bit number, M5-9),
  # 202 (spellings), 213 (a literal bit in brackets), 228 and 231 (doubles near 0.0), 369
  # (the longest number), 514 (the host contract), 583, 586 and 613 (quoting in a
  # refusal) and 633 (a compile quotes a name whole). This lexer replaced
  # src/ladder_lexer.xrl; test/fixtures/frontend_golden.txt is the record that one first
  # wrote.
  @moduledoc """
  The lexer of logex, which reads a source text and returns tokens.

  It is written by hand with binary pattern matching. No code is generated.

  ## Tokens

  Each token has its position, `{line, column}`. The line and the column start at 1. The
  column counts characters, not bytes.

  ```elixir
  {:bst, loc}  {:nxb, loc}  {:bnd, loc}  {:rnd, loc}
  {:name, loc, binary}  {:int_lit, loc, integer}  {:int_lit, loc, integer, spelling}
  {:real_lit, loc, float}  {:real_lit, loc, float, spelling}
  ```

  `:bst`, `:nxb` and `:bnd` are `(`, `|` and `)`. `:rnd` is 1 or more newlines: `\\n`, `\\r\\n` or a
  `\\r` alone. `Logex.Parser` keeps only the line in the AST, and the test suite compares
  the shape of the AST. The column is for diagnostics. The lexer returns no token for
  whitespace or for a `//` comment.

  A source that is not valid UTF-8 is an error with a position.

  ## Names

  A name can have `.` parts, such as `t1.dn` or `word.3`. It is 1 `name` token, also with
  these parts:

  - A last part that is the name of a tag in brackets, `status.[n]`: the bit that the
    number in the tag gives.
  - A last part that is a literal in brackets, `status.[4]`: the Logix form of `status.4`.
    The token keeps the text of the source.
  - The subscripts of an element after a part of the name, `temps[3]` or `grid[1,7]`.
  - The sizes after the type word of a declaration, `int[8]`.

  Subscripts are in 1 pair of brackets. Each subscript is the name of a tag or 1 number,
  such as `temps[16#3]`. A `,` with no space separates them. After the `]`, the name can
  continue with `.` parts.

  These runs are errors, and the error names the full run:

  | Source | Reason |
  |---|---|
  | Brackets that hold no subscripts, `a[]` or `a[1, 2]` | `{:subscripts, run}` |
  | Text joined to the `]` other than a `.` part, `a[1][2]` or `a[1]x` | `{:after_subscripts, run}` |

  ## Numbers

  An integer can have a sign, `-5`, joined to its digits. It is 1 `int_lit` token, at the
  position of the `-`.

  An integer can have a base, `16#ff`, `16#FF` or `2#1010`, with no sign. The token holds
  the value of the text: `16#ffff` is 65,535. The operand that reads the value judges it,
  as it judges each literal.

  A real is digits, a `.`, digits and an optional exponent: `37.5`, `-0.25` or `1.5e3`.
  Its token holds the nearest double.

  | Real in the source | Value in the token |
  |---|---|
  | `-0.0` | 0.0, with its spelling |
  | A subnormal double, such as `1.0e-310` | The double |
  | A number that no double holds other than 0.0, such as `1.0e-400` | 0.0, with its spelling |

  The lexer does not judge these values. The operand that reads each one judges it.

  A number can have a `_` between any 2 digits, never 2 together, such as `1_000_000` or
  `2#1010_0000`.

  ### The spelling of a literal

  A token also holds the spelling of its literal if that text is not the plain decimal form
  of the value. The spelling is the text in the source. The plain form of an integer is the text that
  `Integer.to_string/1` gives. The plain form of a real is the text that
  `Float.to_string/1` gives.

  | Token | Source |
  |---|---|
  | `{:int_lit, loc, 255, "16#ff"}` | `16#ff` |
  | `{:int_lit, loc, 7, "007"}` | `007` |
  | `{:int_lit, loc, 0, "-0"}` | `-0` |
  | `{:real_lit, loc, 37.5, "37.50"}` | `37.50` |

  `255` and `-5` give the token of 3 elements.

  ### Errors in a number

  Each of these is an error with a position, and the error names the full number:

  - A base other than 16 or 2, octal among them.
  - A based number with a sign.
  - A `_` that is not between 2 digits.
  - A based number with a digit that is not of its base.
  - A based number with a second `#`, such as `16#ff#`.

  A number that runs into a name is 1 lexeme with an error, such as `1bst`. The suffixes
  of Logix, `5U` and `5L`, are such lexemes.

  ## Limits

  A number has 10,000 characters or fewer. The exponent of a real is 9,999 or less. Each
  limit is far more than a value of a type can use. With them, the cost to read a number
  is never more than the cost of its text.

  | Over a limit | Reason |
  |---|---|
  | A longer literal | `{:long_number, run}`. The message quotes its first 24 characters. |
  | A name with a longer subscript or bit number | `{:long_name, run}` |
  | A larger exponent, such as `0.0e10000000` | `{:exponent_range, run}` |

  The readers of the store and of the forces file read a number with this lexer. They
  also refuse these numbers.

  ## Quoting in a refusal

  Each refusal in the host contract that quotes a value from the host uses these rules.
  `Logex.Tag.new!/5`, `Logex.Configuration.Global.new!/3` and
  `Logex.Configuration.check/1` are examples.

  | What a refusal quotes | How |
  |---|---|
  | A number of more than 10,000 characters | Its first 24 characters and how many it has, `` `100000000000000000000000…` (100001 characters) `` |
  | A name or a location of more than 4,096 bytes | It is cut there, at the boundary of a character. The message states that and gives the length, `` `aaaa…` (1000000 bytes) `` |
  | A value that is a text | Cut as `inspect/1` cuts it |
  | A name with a control character | As `inspect/1` shows it |

  A diagnostic of a compile quotes a full name. It does not cut a long name.

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  defguardp is_name_start(ch) when ch in ?a..?z or ch in ?A..?Z or ch == ?_

  # Decision 369: the longest number logex reads, in characters, its sign, `_`s,
  # base, point and exponent among them, and the largest exponent a real may have, each
  # far past any value a type holds: 10,000 characters hold every integer type's values,
  # 20 digits at most, and every double written in full, some 1,100 digits at most, and an
  # exponent of 9,999 every double a mantissa of up to 9,000 digits writes. Past either, a
  # number would only grow the work of reading it and of every message that quotes it,
  # `0.0e10000000` a power of ten of 33 million bits, so it is a located error, in a
  # literal, a subscript or a bit's number alike, and the store's and the forces file's
  # readers, which read a number through this lexer, refuse it too.
  @longest_number 10_000
  @largest_exponent 9_999

  @doc false
  def longest_number, do: @longest_number

  @doc false
  def largest_exponent, do: @largest_exponent

  # Decision 583 (RV-31): the one place a number is cut where a message quotes it. A
  # compile quotes a literal past `longest_number/0` characters by its first 24 and `…`,
  # with how many it has (`{:long_number, run}`, below); a host's refusal quotes a number
  # given from Elixir past that length the same way, its first 24 characters and `…`, and
  # how many it has, `100000000000000000000000… (100001 characters)`, so that the
  # refusals of `Logex.Tag.new!/5`, `Logex.Configuration.Global.new!/3` and
  # `Logex.Configuration.check/1` stay short however long the number, and cheap: a long
  # integer's text is never made whole, `Integer.to_string/1`'s time growing with the
  # square of its digits, 9 s of a million, where its first digits and its length take a
  # power of ten and one division, some 20,000 reductions at 100,000 digits and 33,000 at
  # 400,000. Their time grows faster than the digits: the power and the division are
  # big-integer work, which reductions count little of, some 4 ms of a refusal at 100,000
  # digits, 20 ms at 400,000 and 90 ms at a million, where the whole text took 0.09 s,
  # 1.3 s and 9 s (RV-31's review, F3; the growth test reads reductions). A number of at most
  # `longest_number/0` characters is quoted whole, as a compile quotes a literal it reads
  # (decision 584), and any other value as `inspect/1` shows it, with its limits, each long
  # number in it cut (`inspected/2`, decision 585). Since decision 586 (RV-32) every
  # refusal of the host contract that quotes a value the host gave quotes it through
  # these, and `inspected/2` is the one call of `inspect/1` in lib/, outside the host
  # contract too (`quoted_test.exs`; decision 611).
  @shown_start 24
  @past_positive Integer.pow(10, @longest_number)
  @past_negative -Integer.pow(10, @longest_number - 1)

  defguardp is_long(n)
            when is_integer(n) and (n >= @past_positive or n <= @past_negative)

  @doc false
  # Whether a number is past `longest_number/0` characters, and so quoted cut: a message
  # that gives a line to copy, an example, gives none with a long number in it (RV-31's
  # review, F5).
  def long_number?(n) when is_long(n), do: true
  def long_number?(_n), do: false

  @doc false
  # A number as a message shows it: whole, or a long integer cut, its count after it.
  def shown_number(n) when is_long(n), do: cut_shown(cut_integer(n))
  def shown_number(n) when is_float(n), do: Float.to_string(n)
  def shown_number(n) when is_integer(n), do: Integer.to_string(n)

  @doc false
  # A number as a message quotes it, in backquotes: `` `300` ``, or a long integer's cut
  # start quoted and its count after it, `` `100000000000000000000000…` (100001
  # characters) ``.
  def quoted_number(n) when is_long(n), do: cut_quoted(cut_integer(n))
  def quoted_number(n), do: "`" <> shown_number(n) <> "`"

  @doc false
  # A value as a message shows it, as `inspect/2` does, with every long integer in it cut,
  # however deep.
  def inspected(value, options \\ []),
    do: inspect(value, [inspect_fun: &inspected_part/2] ++ options)

  defp inspected_part(n, _options) when is_long(n), do: Inspect.Algebra.string(shown_number(n))

  defp inspected_part(%_{} = struct, options),
    do: struct_part(Inspect.impl_for(struct), struct, options)

  defp inspected_part(value, options), do: Inspect.inspect(value, options)

  # RV-32's review, F3: a struct that shows itself, a `Date`, a `Time` or a `Version`,
  # writes its integers out whole, never through `inspect_fun`, so one that holds a long
  # integer in its first `@looked` terms, or has more, is shown field by field, as
  # `inspect/1` shows a struct with no `Inspect` of its own, each field through the cut,
  # `%Date{year: 100000000000000000000000… (100001 characters), month: 1, ...}`; a struct
  # with none, as every struct of logex's, is shown so already (decision 615).
  @looked 200

  defp struct_part(Inspect.Any, struct, options), do: Inspect.inspect(struct, options)

  defp struct_part(_own, struct, options),
    do: own_part(long_within?([Map.delete(struct, :__struct__)], @looked), struct, options)

  defp own_part(false, struct, options), do: Inspect.inspect(struct, options)

  defp own_part(true, struct, options), do: Inspect.Any.inspect(struct, options)

  # Whether a long integer is among `terms`, at any depth, or more than `left` terms are
  # there to look at: a list taken an element at a time, and a tuple or a map larger than
  # what is left never taken apart, so the look costs at most `@looked` terms.
  defp long_within?(_terms, 0), do: true
  defp long_within?([], _left), do: false
  defp long_within?([n | _terms], _left) when is_long(n), do: true
  defp long_within?([[] | terms], left), do: long_within?(terms, left - 1)

  defp long_within?([[head | tail] | terms], left),
    do: long_within?([head, tail | terms], left - 1)

  defp long_within?([term | _terms], left) when is_tuple(term) and tuple_size(term) >= left,
    do: true

  defp long_within?([term | terms], left) when is_tuple(term),
    do: long_within?(Tuple.to_list(term) ++ terms, left - 1)

  defp long_within?([term | _terms], left) when is_map(term) and map_size(term) * 2 >= left,
    do: true

  defp long_within?([term | terms], left) when is_map(term),
    do: long_within?(Map.keys(term) ++ Map.values(term) ++ terms, left - 1)

  defp long_within?([_term | terms], left), do: long_within?(terms, left - 1)

  # A name or a location as a message quotes it: text whole, in backquotes, as decision
  # 585 has it, and a binary that is no text, not UTF-8, or any other value, as
  # `inspected/2` shows it, so that a refusal is text however a host's name is made
  # (RV-32's review, F1 and F4). Since decision 613 (RV-33) a text past 4,096 bytes,
  # `inspect/1`'s `printable_limit`, is cut there, at a character's boundary, and told it
  # was cut and how long it was, `` `aaaa…` (1000000 bytes) ``, as a long number is told
  # its count (decision 583): its first 4,096 bytes are all the cut reads, so a megabyte
  # of a name costs what 4,096 bytes do, where it was told whole, a megabyte in some 2 s.
  # A text of 4,096 bytes or fewer is whole. A text past them is judged text by those
  # first 4,096 bytes alone, as `inspect/1` judges one by its `printable_limit`, so one
  # whose bytes past them are no UTF-8 is cut as text (RV-33's review, F6); and one whose
  # first 4,096 bytes are no text, but for the start of a character the cut split, is shown
  # as `inspected/2` shows a binary that is none, a byte that starts no character among
  # them, `0x80` or `0xFF`, never taken for a split one's. Since RV-33's review (F7) a text
  # that holds a control character, a newline among them, is shown as `inspected/2` shows
  # it, `"x\\nand 7 more mistakes, not listed"`, so that no name a host gives writes a line
  # of a refusal of its own, a count's among them. A text shown as a value, through
  # `inspected/2`, is cut as `inspect/1` cuts it, at 4,096 characters (decision 628).
  @longest_text 4_096

  # The bytes of the control characters, C0 and DEL, which `inspect/1` writes escaped.
  @controls Enum.map(Enum.to_list(0..31) ++ [127], &<<&1>>)

  @doc false
  def longest_text, do: @longest_text

  @doc false
  def quoted_text(text) when is_binary(text) and byte_size(text) > @longest_text do
    start = binary_part(text, 0, @longest_text)
    cut_text(text_start(String.valid?(start), start), text)
  end

  def quoted_text(text) when is_binary(text), do: quoted_text(String.valid?(text), text)
  def quoted_text(other), do: inspected(other)

  @doc false
  # RV-33's review (F3): a name as a compile's diagnostic quotes it, whole however long, as
  # before decision 613, which cuts a name in a refusal of the host contract alone
  # (decision 633); a binary that is no text as
  # `inspected/2` shows it.
  def quoted_whole(text) when is_binary(text), do: quoted_text(String.valid?(text), text)
  def quoted_whole(other), do: inspected(other)

  @doc false
  # RV-33's review (F2): a word a refusal writes in backquotes itself, `` `#{word}` ``: a
  # text through the cut above, a number as `quoted_number/1` quotes it, and an atom or any
  # other word as it was, so that every refusal of the host contract quotes a name past
  # 4,096 bytes cut, where some wrote it out whole, a megabyte (decision 613).
  def quoted(text) when is_binary(text), do: quoted_text(text)
  def quoted(n) when is_number(n), do: quoted_number(n)
  def quoted(word), do: "`#{word}`"

  defp quoted_text(true, text),
    do: plain(:binary.match(text, @controls), text, "`" <> text <> "`")

  defp quoted_text(false, bytes), do: inspected(bytes)

  # A text with no control character in it as `shown`, and one with one as `inspected/2`
  # shows it, escaped, whole or cut as `inspect/1` cuts it.
  defp plain(:nomatch, _text, shown), do: shown
  defp plain(_control, text, _shown), do: inspected(text)

  # A cut text's start, its last character whole: the bytes that start a character the cut
  # split dropped, a lead byte and as many of its continuation bytes as fit, at most three,
  # or `:none` where the start is no text so cut, a byte that starts no character in its
  # last three among them (RV-33's review, F6).
  defp text_start(true, start), do: start

  defp text_start(false, start) do
    kept = byte_size(start) - split(binary_part(start, byte_size(start) - 3, 3))
    started_whole(kept < byte_size(start), binary_part(start, 0, kept))
  end

  # How many bytes of a character the cut split end the start: a lead byte of a two-, three-
  # or four-byte character alone, a three- or four-byte one's lead and one continuation, or
  # a four-byte one's lead and two; 0 where the last three bytes end no such start.
  defp split(<<_, _, lead>>) when lead in 0xC2..0xF4, do: 1
  defp split(<<_, lead, c>>) when lead in 0xE0..0xF4 and c in 0x80..0xBF, do: 2

  defp split(<<lead, c, d>>) when lead in 0xF0..0xF4 and c in 0x80..0xBF and d in 0x80..0xBF,
    do: 3

  defp split(_whole), do: 0

  defp started_whole(true, start), do: valid_start(String.valid?(start), start)
  defp started_whole(false, _start), do: :none

  defp valid_start(true, start), do: start
  defp valid_start(false, _start), do: :none

  @doc false
  # RV-33's review (F2): a text past `longest_text/0` bytes as a line to copy writes it,
  # unquoted: its cut start and `…`, or as `inspected/2` shows a binary that is no text.
  def cut_start(text) when is_binary(text) and byte_size(text) > @longest_text do
    start = binary_part(text, 0, @longest_text)
    started(text_start(String.valid?(start), start), text)
  end

  defp started(:none, bytes), do: inspected(bytes)
  defp started(start, _text), do: start <> "…"

  defp cut_text(:none, bytes), do: inspected(bytes)

  defp cut_text(start, text),
    do: plain(:binary.match(start, @controls), text, "`#{start}…` (#{byte_size(text)} bytes)")

  defp cut_shown({start, count}), do: "#{start} (#{count} characters)"
  defp cut_quoted({start, count}), do: "`#{start}` (#{count} characters)"

  # A long integer's first 24 characters with `…`, its sign among them, and how many it
  # has, from its size and its leading digits alone.
  defp cut_integer(n) when n < 0, do: cut_integer(-n, "-")
  defp cut_integer(n), do: cut_integer(n, "")

  defp cut_integer(n, sign) do
    want = @shown_start - byte_size(sign)
    {lead, digits} = leading(n, estimated(n), want)
    {sign <> Integer.to_string(lead) <> "…", digits + byte_size(sign)}
  end

  # The power of ten below `n`, from its bits: log10(2^(bits - 1)), within one of it,
  # which leading/3 settles.
  defp estimated(n), do: trunc((bits(n) - 1) * 0.30102999566398120)

  defp bits(n) do
    <<top, _::binary>> = bytes = :binary.encode_unsigned(n)
    (byte_size(bytes) - 1) * 8 + length(Integer.digits(top, 2))
  end

  # `n`'s first `want` digits and how many digits it has, `power` the estimated exponent
  # of its leading digit: the quotient by 10^(power + 1 - want) has `want` digits, between
  # `low` and `high`, where the estimate holds, one more where it fell short, and fewer
  # where it went over.
  defp leading(n, power, want),
    do: leading(n, power, want, {Integer.pow(10, want - 1), Integer.pow(10, want)})

  defp leading(n, power, want, bounds),
    do: settled(div(n, Integer.pow(10, power + 1 - want)), n, power, {want, bounds})

  defp settled(lead, n, power, {_want, {_low, high}} = wanted) when lead >= high,
    do: settled(div(lead, 10), n, power + 1, wanted)

  defp settled(lead, n, power, {want, {low, _high} = bounds}) when lead < low,
    do: leading(n, power - 1, want, bounds)

  defp settled(lead, _n, power, _wanted), do: {lead, power + 1}
  defguardp is_name_char(ch) when is_name_start(ch) or ch in ?0..?9

  @doc """
  Reads a source text into tokens.

  It returns `{:ok, tokens, end_line}` or `{:error, {loc, Logex.Lexer, reason}, line}`,
  where `loc` is `{line, column}`. A `source` that is not a binary raises
  `ArgumentError`.
  """
  def tokenize(source) when is_binary(source), do: lex(source, 1, 1, [])

  # RV-2 (the review after Milestone 6, a1-frontend-9): a host's mistake, a pinned
  # `ArgumentError`.
  def tokenize(source),
    do:
      raise(ArgumentError, "tokenize/1 takes a source text, a binary, got: #{inspected(source)}")

  def format_error({:illegal, text}), do: "illegal character #{shown(text)}"

  def format_error({:missing_separator, text}),
    do:
      "missing separator after #{after_what(text)}: #{shown(text)} is neither a number nor a tag"

  def format_error({:separator, text}),
    do: "#{shown(text)} is no number: a `_` in a number stands only between two digits"

  def format_error({:base, text}),
    do:
      "#{shown(text)} is no number: a based number is written in base 16, `16#ff`, or " <>
        "base 2, `2#1010`, and logex reads no other base"

  def format_error({:signed_based, text}),
    do: "#{shown(text)} is no number: a based number takes no sign"

  def format_error({:digits, 16, text}),
    do:
      "#{shown(text)} is no number: a number in base 16 is written with the digits 0 to 9 " <>
        "and a to f, in either case, after its `16#`"

  def format_error({:digits, 2, text}),
    do:
      "#{shown(text)} is no number: a number in base 2 is written with the digits 0 and 1 " <>
        "after its `2#`"

  def format_error({:hash, text}),
    do:
      "#{shown(text)} is no number: a based number holds one `#`, between its base and " <>
        "its digits, `16#ff`"

  def format_error({:after_bracket, text}),
    do:
      "#{shown(text)} is no name: a bit number in brackets, `status.[n]`, ends its name, " <>
        "and nothing may follow its `]` but a space"

  def format_error({:bracketed, text}),
    do:
      "#{shown(text)} is no name: a bit number in brackets is a tag's name, `status.[n]`, " <>
        "or one number closed by its `]`, `status.[4]` or `status.[16#4]`"

  def format_error({:bracket, text}),
    do:
      "#{shown(text)} is no name: a bit number in brackets is one tag's name between `[` " <>
        "and `]`, with no space, `status.[n]`"

  def format_error({:detached, text}),
    do:
      "#{shown(text)} is no name: a bit number in brackets is written straight after its " <>
        "name's `.`, with no space, `status.[n]`"

  def format_error({:subscripts, text}),
    do:
      "#{shown(text)} is no name: an element's subscripts are one pair of brackets " <>
        "straight after its array's name, each a number or a tag's name, split by `,` " <>
        "with no space, as in `grid[1,7]`"

  def format_error({:after_subscripts, text}),
    do:
      "#{shown(text)} is no name: an element's subscripts end at their `]`, after which " <>
        "only a `.` part may follow, so every subscript goes inside the one pair of " <>
        "brackets, as in `grid[1,7]`"

  def format_error({:point, text}),
    do:
      "#{shown(text)} is no number: a real has digits on both sides of its `.`, " <>
        "`1.0` or `0.5`"

  def format_error({:no_point, text}),
    do:
      "#{shown(text)} is no number: a real has a `.` with digits on both sides before its " <>
        "exponent, `1.0e5`"

  def format_error({:plus, text}),
    do: "#{shown(text)} is no number: logex takes no `+`, so an exponent is `e3` or `e-3`"

  def format_error({:exponent, text}),
    do: "#{shown(text)} is no number: an exponent is `e` and its digits, `1.5e3` or `1.5e-3`"

  def format_error({:real_range, text}),
    do:
      "#{shown(text)} is no number logex holds: an lreal's largest is " <>
        "1.7976931348623157e308"

  def format_error({:real_small, text}),
    do:
      "#{shown(text)} is no number logex holds: an lreal's smallest above 0.0 is " <>
        "2.2250738585072014e-308"

  # RV-2 (M13): a number past the longest logex reads is quoted by its first characters
  # alone, so that its message stays short however long the number is: the one cut
  # (decision 583), which a host's refusal of a long number makes too (`quoted_number/1`).
  def format_error({:long_number, text}),
    do:
      "#{quoted_start(text)} is no number logex reads: a number is written in at most " <>
        "#{@longest_number} characters, and this one has #{byte_size(text)}"

  def format_error({:long_name, text}),
    do:
      "#{quoted_start(text)} is no name logex reads: a number in a name, a subscript or a " <>
        "bit's number, is written in at most #{@longest_number} characters"

  def format_error({:exponent_range, text}),
    do:
      "#{quoted_start(text)} is no number logex reads: a real's exponent is at most " <>
        "#{@largest_exponent}, `e#{@largest_exponent}` or `e-#{@largest_exponent}`"

  def format_error({:signed_inside, text}),
    do:
      "missing separator before `-`: #{shown(text)} is neither a tag nor a number, " <>
        "and a sign begins a number"

  # The first 24 characters of a long run, then `…`, and a short run whole, each quoted as
  # every other run is (since RV-2's review, where a long one was quoted in backticks).
  defp quoted_start(<<start::binary-size(@shown_start), _::binary>>), do: shown(start <> "…")
  defp quoted_start(text), do: shown(text)

  # RV-2 (the review after Milestone 6, a1-frontend-10): a run quoted as a string even
  # where it holds a control byte, `"a.[n\0]"`, where inspect/1 showed it as a list of
  # bytes.
  defp shown(text), do: inspected(text, binaries: :as_strings)

  # M5-10: B2's lexeme after a real, `1.5L`, is told so, and after an integer as it was.
  defp after_what(text),
    do: if_real(String.match?(text, ~r/\A-?[0-9][0-9_]*\.[0-9]/), "a real", "integer")

  defp if_real(true, real, _integer), do: real
  defp if_real(false, _real, integer), do: integer

  # `(`, `|` and `)` are punctuation, outside the NAME character set, so a missing space
  # cannot fuse a delimiter into a neighbouring tag (PLAN.md §4·B1).
  defp lex(<<?(, rest::binary>>, l, c, acc), do: lex(rest, l, c + 1, [{:bst, {l, c}} | acc])
  defp lex(<<?|, rest::binary>>, l, c, acc), do: lex(rest, l, c + 1, [{:nxb, {l, c}} | acc])
  defp lex(<<?), rest::binary>>, l, c, acc), do: lex(rest, l, c + 1, [{:bnd, {l, c}} | acc])

  # A newline is `\n`, `\r\n` or a lone `\r` (B8: a lone `\r` was whitespace, so a file
  # with classic-Mac line endings was one rung and meant something else than in LF). A
  # CRLF is located at its `\n`, as it was while `\r` was whitespace.
  defp lex(<<?\r, ?\n, rest::binary>>, l, c, acc), do: newline(rest, l, c + 1, acc)
  defp lex(<<nl, rest::binary>>, l, c, acc) when nl in [?\n, ?\r], do: newline(rest, l, c, acc)

  defp lex(<<ws, rest::binary>>, l, c, acc) when ws in [?\s, ?\t],
    do: lex(rest, l, c + 1, acc)

  # `//` to the end of the line is a comment (PLAN.md §5). It stops before the newline, or
  # `ote a // note` and `ote b` on the next line would silently be one rung.
  defp lex(<<?/, ?/, rest::binary>>, l, c, acc), do: comment(rest, l, c + 2, acc)

  # A lexeme is measured first and then cut from the source in one match. Cut, a lexeme of
  # up to 64 bytes is a heap binary, and a longer one a sub-binary of the source. Grown with
  # `<<acc::binary, ch>>`, each was an off-heap, 256-byte writable binary, and allocating
  # and collecting those made token-dense sources lex up to 2.2x slower than leex did.
  # lexer_binaries_test.exs fails if they come back. A number's value is read from the cut
  # text, its `_`s left out, so only a number that holds one builds a binary, a heap one
  # for any up to 64 digits.
  defp lex(<<d, _::binary>> = src, l, c, acc) when d in ?0..?9,
    do: number(src, numeral(src, 0), l, c, acc)

  # PLAN.md §5, M3-3 (decision 97): a `-` glued to digits is a negative literal's sign, and
  # the two are one token, located at the `-`: `-5`, and `-0`, which is 0. logex has no
  # infix operator, so a `-` can only be a sign; when infix arithmetic arrives, this moves
  # to the grammar. A `-` with no digit straight after it stays illegal, `- 5` and `--5`
  # among them, and there is no leading `+`. B2's rule holds for the signed run too: `-5a`
  # is one mistyped lexeme.
  defp lex(<<?-, d, _::binary>> = src, l, c, acc) when d in ?0..?9 do
    <<?-, unsigned::binary>> = src
    number(src, numeral(unsigned, 1), l, c, acc)
  end

  defp lex(<<h, _::binary>> = src, l, c, acc) when is_name_start(h),
    do: name(src, name_part(src, 0), l, c, acc)

  # M5-10 (decision 149): a `.` that begins a lexeme before a digit, `.5`, is a real with no
  # digit before its point, named whole.
  defp lex(<<?., d, _::binary>> = src, l, c, _acc) when d in ?0..?9 do
    <<?., rest::binary>> = src
    n = 1 + word(rest, 0)
    <<run::binary-size(^n), _::binary>> = src
    {:error, {{l, c}, __MODULE__, {:point, run}}, l}
  end

  # M5-9's review: a `.[` that begins a lexeme, `w .[n]` or `xic .[n]`, is a bit number
  # held apart from its name, named whole through its `]`.
  defp lex(<<?., ?[, _::binary>> = src, l, c, _acc) do
    n = closing(src, 0)
    <<run::binary-size(^n), _::binary>> = src
    {:error, {{l, c}, __MODULE__, {:detached, run}}, l}
  end

  defp lex(<<>>, l, _c, acc), do: {:ok, Enum.reverse(acc), l}

  defp lex(<<ch::utf8, _::binary>>, l, c, _acc),
    do: {:error, {{l, c}, __MODULE__, {:illegal, <<ch::utf8>>}}, l}

  defp lex(<<byte, _::binary>>, l, c, _acc),
    do: {:error, {{l, c}, __MODULE__, {:illegal, <<byte>>}}, l}

  # Any character may be in a comment, counted as one column, but a source that is not
  # valid UTF-8 is still a located error there.
  defp comment(<<nl, _::binary>> = rest, l, c, acc) when nl in [?\n, ?\r],
    do: lex(rest, l, c, acc)

  defp comment(<<_::utf8, rest::binary>>, l, c, acc), do: comment(rest, l, c + 1, acc)
  defp comment(<<>>, l, c, acc), do: lex(<<>>, l, c, acc)

  defp comment(<<byte, _::binary>>, l, c, _acc),
    do: {:error, {{l, c}, __MODULE__, {:illegal, <<byte>>}}, l}

  # A run of newlines and the whitespace between them is one rung delimiter, so blank
  # lines and indentation never reach the parser. Whitespace is never emitted, so an
  # `rnd` on top of the accumulator means only blanks lie between.
  defp newline(rest, l, _c, [{:rnd, _} | _] = acc), do: lex(rest, l + 1, 1, acc)
  defp newline(rest, l, c, acc), do: lex(rest, l + 1, 1, [{:rnd, {l, c}} | acc])

  # A number's lexeme, measured: its sign and decimal digits, and any `_` among them; then
  # either a `#` and the rest of a based numeral, which may hold a sign so that `16#-1` is
  # named whole and refused, and a later `#`, so that Ada's `16#ff#` is too (M5-7's
  # review), or B2's mistyped run, or nothing more. B2: digits running
  # straight on into a letter are one mistyped lexeme, not a number and then a tag — `mov
  # 1bst aa` used to lex as `1` and `bst` and fail much later, unlocated. The error names
  # the whole run (`1bst`, not `1b`). `mov 123 hh`, a bare `1`, a tag ending in digits and
  # `1(` are unaffected. Logix's suffixes, `5U` and `5L` (RM018A p.870), are B2's lexeme
  # too, being no IEC form (decision 149).
  #
  # Plain digits, the commonest number by far, are read by `String.to_integer/1`, as before
  # decision 149; a number with a `_` in it, `separated/2`'s, or a `#` is checked digit by
  # digit first.
  defp numeral(<<d, rest::binary>>, n) when d in ?0..?9, do: numeral(rest, n + 1)
  defp numeral(<<?_, rest::binary>>, n), do: separated(rest, n + 1)
  defp numeral(<<?#, _::binary>> = rest, n), do: based(rest, n)
  defp numeral(<<?., _::binary>> = rest, n), do: point(rest, n)
  defp numeral(<<e, _::binary>> = rest, n) when e in [?e, ?E], do: exponent_only(rest, n)
  defp numeral(<<h, _::binary>> = rest, n) when is_name_start(h), do: {:mistyped, word(rest, n)}
  defp numeral(_rest, n), do: {:decimal, n}

  defp separated(<<ch, rest::binary>>, n) when ch in ?0..?9 or ch == ?_,
    do: separated(rest, n + 1)

  defp separated(<<?#, _::binary>> = rest, n), do: based(rest, n)
  defp separated(<<?., _::binary>> = rest, n), do: point(rest, n)
  defp separated(<<e, _::binary>> = rest, n) when e in [?e, ?E], do: exponent_only(rest, n)

  defp separated(<<h, _::binary>> = rest, n) when is_name_start(h),
    do: {:mistyped, word(rest, n)}

  defp separated(_rest, n), do: {:separated, n}

  # M5-10 (decision 149): a real is digits, a `.`, digits and an optional exponent, an `e`
  # or `E`, a `-` if negative, and digits, `37.5`, `1.5e3` or `1.5E-3`, as IEC's grammar
  # has it (Ed 3 Annex A p.222, Table 5 features 2 and 3), a single `_` between two digits
  # as in an integer. Its forms decision 149 refuses are each named whole: digits and a `.`
  # with no digit after it, `1.`, `{:point, run}`; an exponent with no `.` before it, `1e5`,
  # `{:no_point, run}`; a `+`, which logex keeps out (decision 97), `1.5e+3`, `{:plus, run}`;
  # an `e` with no digits, `1.5e`, `{:exponent, run}`; and, as B2's mistyped lexeme, a run
  # glued on after it, Logix's `1.5L` among them (RM018A p.870). A `.` that begins a lexeme
  # before a digit, `.5`, is `{:point, run}` too (lex/4).
  defp point(<<?., d, rest::binary>>, n) when d in ?0..?9, do: fraction(rest, n + 2)
  defp point(<<?., rest::binary>>, n), do: {:point, n + 1 + word(rest, 0)}

  defp fraction(<<ch, rest::binary>>, n) when ch in ?0..?9 or ch == ?_, do: fraction(rest, n + 1)
  defp fraction(<<e, ?+, rest::binary>>, n) when e in [?e, ?E], do: {:plus, n + 2 + word(rest, 0)}

  defp fraction(<<e, ?-, d, rest::binary>>, n) when e in [?e, ?E] and d in ?0..?9,
    do: exponent(rest, n + 3)

  defp fraction(<<e, d, rest::binary>>, n) when e in [?e, ?E] and d in ?0..?9,
    do: exponent(rest, n + 2)

  defp fraction(<<e, rest::binary>>, n) when e in [?e, ?E],
    do: {:exponent, n + 1 + dangling(rest)}

  defp fraction(rest, n), do: real_end(rest, n)

  defp exponent(<<ch, rest::binary>>, n) when ch in ?0..?9 or ch == ?_, do: exponent(rest, n + 1)
  defp exponent(rest, n), do: real_end(rest, n)

  # B2's rule after a real: a letter or a `.` part glued on makes the run one mistyped
  # lexeme, `1.5L`, `1.5x` or `1.5.2`.
  defp real_end(<<ch, _::binary>> = rest, n) when is_name_char(ch),
    do: {:mistyped, word(rest, n)}

  defp real_end(<<?., ch, _::binary>> = rest, n) when is_name_char(ch),
    do: {:mistyped, word(rest, n)}

  defp real_end(_rest, n), do: {:real, n}

  defp exponent_only(<<_e, sign, d, _::binary>> = rest, n)
       when sign in [?-, ?+] and d in ?0..?9,
       do: {:no_point, n + 2 + word(binary_part(rest, 2, byte_size(rest) - 2), 0)}

  defp exponent_only(<<_e, d, _::binary>> = rest, n) when d in ?0..?9,
    do: {:no_point, word(rest, n)}

  defp exponent_only(rest, n), do: {:mistyped, word(rest, n)}

  defp dangling(<<?-, rest::binary>>), do: 1 + word(rest, 0)
  defp dangling(rest), do: word(rest, 0)

  defp based(<<?#, ?-, rest::binary>>, n), do: {:based, based_run(rest, n + 2)}
  defp based(<<?#, rest::binary>>, n), do: {:based, based_run(rest, n + 1)}

  defp based_run(<<ch, rest::binary>>, n) when is_name_char(ch) or ch == ?#,
    do: based_run(rest, n + 1)

  # M5-10: a based number has no fraction, so `16#ff.3` is named whole, a digit outside its
  # base, where a `.` would end it and leave `.3` for the next lexeme.
  defp based_run(<<?., ch, rest::binary>>, n) when is_name_char(ch), do: based_run(rest, n + 2)

  defp based_run(_rest, n), do: n

  # Decision 202: a token keeps a literal's spelling wherever it is not the plain decimal of
  # its value, `Integer.to_string/1`'s, as a fourth element: a decimal with a leading zero,
  # `007`, or `-0`, which is 0, and every number with a `_` or a base. A plain decimal, the
  # commonest by far, keeps the three-element token, told apart by its first two bytes in
  # the clause head, so it costs what it did.
  defp number(src, {_kind, n}, l, c, _acc) when n > @longest_number do
    <<text::binary-size(^n), _::binary>> = src
    {:error, {{l, c}, __MODULE__, {:long_number, text}}, l}
  end

  defp number(<<?0, d, _::binary>> = src, {:decimal, n}, l, c, acc) when d in ?0..?9,
    do: spelled(src, n, l, c, acc)

  defp number(<<?-, ?0, _::binary>> = src, {:decimal, n}, l, c, acc),
    do: spelled(src, n, l, c, acc)

  defp number(src, {:decimal, n}, l, c, acc) do
    <<text::binary-size(^n), rest::binary>> = src
    lexeme(rest, text, {:int_lit, {l, c}, String.to_integer(text)}, {l, c}, acc)
  end

  defp number(src, {:real, n}, l, c, acc) do
    <<text::binary-size(^n), rest::binary>> = src
    real(real_value(text), text, rest, {l, c}, acc)
  end

  defp number(src, {kind, n}, l, c, acc) do
    <<text::binary-size(^n), rest::binary>> = src
    literal(value(kind, text), text, rest, l, c, acc)
  end

  defp spelled(src, n, l, c, acc) do
    <<text::binary-size(^n), rest::binary>> = src
    literal({:ok, String.to_integer(text)}, text, rest, l, c, acc)
  end

  defp literal({:ok, value}, text, rest, l, c, acc),
    do: lexeme(rest, text, {:int_lit, {l, c}, value, text}, {l, c}, acc)

  defp literal({:error, reason}, _text, _rest, l, c, _acc),
    do: {:error, {{l, c}, __MODULE__, reason}, l}

  # M5-10: a real's token, `{:real_lit, loc, 37.5}`, keeps its spelling as decision 202
  # keeps an integer's, wherever it is not the plain text of its value, the shortest that
  # reads back to it, `Float.to_string/1`'s: `1.5e3`, which is 1500.0, `37.50` and `-0.0`,
  # whose value is 0.0, since no value logex holds is −0.0 (decision 150).
  defp real({:ok, value}, text, rest, at, acc),
    do: lexeme(rest, text, real_token(Float.to_string(value) == text, at, value, text), at, acc)

  defp real({:error, reason}, _text, _rest, {l, _c} = at, _acc),
    do: {:error, {at, __MODULE__, reason}, l}

  defp real_token(true, at, value, _text), do: {:real_lit, at, value}
  defp real_token(false, at, value, text), do: {:real_lit, at, value, text}

  # A real's value: each of its digit runs held to the `_` rule an integer's is, then read
  # with its `_`s left out, and −0.0 kept as 0.0. One past an lreal's largest value,
  # `1.0e400`, which no float holds, is named whole. Since decision 228 a subnormal double,
  # `1.0e-310`, is read as itself, which its slot refuses when the program compiles, told
  # it is too near 0.0 for its real (decision 216's rule, through
  # `Logex.Real.flushed?/2`); and since decision 231 one no double holds but 0.0,
  # `1.0e-400`, its digits not all 0, is read as 0.0 with its spelling kept, the token
  # `{:real_lit, loc, 0.0, "1.0e-400"}`, which `Logex.Parser.underflowed?/1` tells from a
  # zero, `0.0e-400`, and its slot refuses in the same words, where until then the lexer
  # refused it as `{:real_small, run}`, which `Logex.Configuration.Text.read/1` alone
  # still gives it (decision 713): since decision 237 a configuration's compile tells it
  # in its global's words, and a forces file holds it as 0.0.
  defp held(value) when value == 0.0, do: {:ok, 0.0}
  defp held(value), do: {:ok, value}

  defp real_value(text) do
    {unsigned, _negative} = unsigned(text)
    [whole, rest] = :binary.split(unsigned, ".")
    {fraction, power} = exponent_split(rest)
    runs = [whole, fraction | power]
    real_read(Enum.all?(runs, &(digits(&1, 10) == :ok)), power, text)
  end

  defp unsigned(<<?-, unsigned::binary>>), do: {unsigned, true}
  defp unsigned(text), do: {text, false}

  defp exponent_split(rest), do: split_exponent(:binary.split(rest, ["e", "E"]))

  defp split_exponent([fraction, <<?-, power::binary>>]), do: {fraction, [power]}
  defp split_exponent([fraction, power]), do: {fraction, [power]}
  defp split_exponent([fraction]), do: {fraction, []}

  defp real_read(false, _power, text), do: {:error, {:separator, text}}
  defp real_read(true, [], text), do: real_read(text)

  # RV-2 (M13): an exponent past the largest is named whole, before the BEAM reads it.
  defp real_read(true, [power], text),
    do: exponent_read(String.to_integer(unseparated(power)) <= @largest_exponent, text)

  defp exponent_read(true, text), do: real_read(text)
  defp exponent_read(false, text), do: {:error, {:exponent_range, text}}

  defp unseparated(digits), do: IO.iodata_to_binary(:binary.split(digits, "_", [:global]))

  defp real_read(text) do
    float = unseparated(text)
    held(:erlang.binary_to_float(float))
  rescue
    ArgumentError -> {:error, {:real_range, text}}
  end

  # Decision 149: a number is decimal, or based in 16 or 2 (IEC Ed 3 Table 5 features 4 and
  # 6), with no sign, which IEC gives a based number none of; octal, `8#`, which Ed 3
  # deprecates (NOTE 2), is deferred, and refused as any other base. A single `_` may stand
  # between two digits, `1_000_000` (Ed 3 p.26), and not after a `#`, `16#_ff`, which IEC's
  # grammar allows and its prose does not. A based literal is the number it spells,
  # `16#ffff` 65,535, judged by its slot as any literal is: a bit-string literal, read as
  # IEC reads one (p.26), and as Logix reads it (RM018A p.869).
  defp value(:mistyped, text), do: {:error, {:missing_separator, text}}

  defp value(kind, text) when kind in [:point, :no_point, :plus, :exponent],
    do: {:error, {kind, text}}

  defp value(:separated, <<?-, numeral::binary>> = text), do: negated(read(numeral, 10, text))
  defp value(:separated, text), do: read(text, 10, text)
  # A based number's base is judged before its sign, so `-8#17` is told that logex reads no
  # octal, and `-16#1` that a based number takes no sign (M5-7's review).
  defp value(:based, <<"-16#", _::binary>> = text), do: {:error, {:signed_based, text}}
  defp value(:based, <<"-2#", _::binary>> = text), do: {:error, {:signed_based, text}}
  defp value(:based, <<"16#", numeral::binary>> = text), do: read(numeral, 16, text)
  defp value(:based, <<"2#", numeral::binary>> = text), do: read(numeral, 2, text)
  defp value(:based, text), do: {:error, {:base, text}}

  defp negated({:ok, value}), do: {:ok, -value}
  defp negated(refused), do: refused

  # A numeral is checked digit by digit and then read whole, its `_`s left out, by
  # `String.to_integer/2`, so its cost is linear in its length, as a decimal's is.
  defp read(numeral, base, text), do: checked(digits(numeral, base), numeral, base, text)

  defp checked(:ok, numeral, base, _text) do
    parts = :binary.split(numeral, "_", [:global])
    {:ok, String.to_integer(IO.iodata_to_binary(parts), base)}
  end

  defp checked(:separator, _numeral, _base, text), do: {:error, {:separator, text}}
  defp checked(:signed, _numeral, _base, text), do: {:error, {:signed_based, text}}
  defp checked(:digits, _numeral, base, text), do: {:error, {:digits, base, text}}
  defp checked(:hash, _numeral, _base, text), do: {:error, {:hash, text}}

  defguardp is_digit(ch, base)
            when (ch in ?0..?9 and (base != 2 or ch in ?0..?1)) or
                   (base == 16 and (ch in ?a..?f or ch in ?A..?F))

  # A numeral's digits, a `_` only between two of them: `:ok`, or what is wrong with it, in
  # the order a reader meets it. `digits/2` takes the first digit, straight after a `#` or
  # at the start, and `digit_run/2` the rest.
  defp digits(<<ch, rest::binary>>, base) when is_digit(ch, base), do: digit_run(rest, base)
  defp digits(<<?_, _::binary>>, _base), do: :separator
  defp digits(<<?-, _::binary>>, _base), do: :signed
  defp digits(<<?#, _::binary>>, _base), do: :hash
  defp digits(_numeral, _base), do: :digits

  defp digit_run(<<ch, rest::binary>>, base) when is_digit(ch, base), do: digit_run(rest, base)

  defp digit_run(<<?_, ch, rest::binary>>, base) when is_digit(ch, base),
    do: digit_run(rest, base)

  defp digit_run(<<?_, _::binary>>, _base), do: :separator
  defp digit_run(<<?#, _::binary>>, _base), do: :hash
  defp digit_run(<<>>, _base), do: :ok
  defp digit_run(_rest, _base), do: :digits

  defp name(src, {:ok, n}, l, c, acc) do
    <<name::binary-size(^n), rest::binary>> = src
    lexeme(rest, name, {:name, {l, c}, name}, {l, c}, acc)
  end

  defp name(src, {:mistyped, n}, l, c, _acc) do
    <<run::binary-size(^n), _::binary>> = src
    {:error, {{l, c}, __MODULE__, {:missing_separator, run}}, l}
  end

  defp name(src, {kind, n}, l, c, _acc)
       when kind in [
              :after_bracket,
              :bracketed,
              :bracket,
              :detached,
              :after_subscripts,
              :long_name
            ] do
    <<run::binary-size(^n), _::binary>> = src
    {:error, {{l, c}, __MODULE__, {kind, run}}, l}
  end

  # M5-11: brackets that hold no subscripts a name may take are named whole, from the
  # name's start through the first `]` on the line.
  defp name(src, {:subscripts, _n}, l, c, _acc) do
    n = closing(src, 0)
    <<run::binary-size(^n), _::binary>> = src
    {:error, {{l, c}, __MODULE__, {:subscripts, run}}, l}
  end

  # M3-3 (decision 97): a sign begins a number, so it needs a separator before it, as B2's
  # number needs one after it. A name or a number running straight on into a signed number,
  # `a-5`, `t1.dn-5` or `5-3`, is one mistyped lexeme, named whole from its start through
  # the word after the `-`, never a name and then a literal: the writer meant a tag, or a
  # subtraction, which is `sub`. A `-` with no digit after it is the next lexeme's, illegal.
  defp lexeme(<<?-, d, _::binary>> = rest, text, _token, {l, c}, _acc) when d in ?0..?9 do
    <<?-, signed::binary>> = rest
    n = word(signed, 0)
    <<tail::binary-size(^n), _::binary>> = signed
    {:error, {{l, c}, __MODULE__, {:signed_inside, text <> "-" <> tail}}, l}
  end

  defp lexeme(rest, text, token, {l, c}, acc),
    do: lex(rest, l, c + byte_size(text), [token | acc])

  # PLAN.md §5: a name goes on in `.` parts, each a name or an integer, and stays one
  # token: `t1.dn`, `word.3`, `m1.t1.acc`. Each returns `{:ok, n}` for a name `n` long, or
  # `{:mistyped, n}` when an integer part runs straight into a letter or `_`, which is B2's
  # mistyped lexeme: `a.1b` is an error naming `a.1b`, not the name `a.1` and a tag `b`. A
  # `.` not followed by a name or an integer ends the name and is itself illegal.
  defp name_part(<<ch, rest::binary>>, n) when is_name_char(ch), do: name_part(rest, n + 1)
  defp name_part(<<?[, rest::binary>>, n), do: subscript(rest, n + 1)
  defp name_part(rest, n), do: dot(rest, n)

  # M5-11 (decision 151, §4.12's routine choice): a name part may be followed by an
  # element's subscripts, `temps[3]` or `grid[1,7]`, Logix's form (1756-PM004L pp.34-35),
  # and a declaration's type word by its sizes, `int[8]`, the name still one token: one to
  # any number of subscripts in one pair of brackets, split by `,` with no space, each a
  # tag's name or one number the lexer reads, `temps[16#3]`, `temps[-1]`, which the
  # compiler judges, so that `int[2,2,2,2]` lexes and is refused at its line. After the
  # `]` the name may go on in `.` parts, `t[2].dn`, and ends at anything else but a letter,
  # a digit or a bracket glued on, which makes the run one mistyped lexeme, `a[1][2]` or
  # `a[1]x`. Brackets that hold no subscript, a space or anything that is no name or
  # number, `a[]`, `a[1, 2]` or `a[1.5]`, are named whole through their `]`.
  defp subscript(<<h, rest::binary>>, n) when is_name_start(h), do: subscript_name(rest, n + 1)

  defp subscript(<<?-, d, _::binary>> = rest, n) when d in ?0..?9 do
    <<?-, digits::binary>> = rest
    subscript_number(rest, numeral(digits, 1), n)
  end

  defp subscript(<<d, _::binary>> = rest, n) when d in ?0..?9,
    do: subscript_number(rest, numeral(rest, 0), n)

  defp subscript(_rest, n), do: subscripts_refused(n)

  defp subscript_name(<<ch, rest::binary>>, n) when is_name_char(ch),
    do: subscript_name(rest, n + 1)

  defp subscript_name(rest, n), do: subscript_end(rest, n)

  # RV-2 (M13): a subscript past the longest number is the name's, named through it.
  defp subscript_number(_rest, {_kind, m}, n) when m > @longest_number, do: {:long_name, n + m}

  defp subscript_number(rest, {kind, m}, n) when kind in [:decimal, :separated, :based] do
    <<text::binary-size(^m), tail::binary>> = rest
    one_number(number?(kind, text), tail, n + m)
  end

  defp subscript_number(_rest, _not_a_number, n), do: subscripts_refused(n)

  defp one_number(true, tail, n), do: subscript_end(tail, n)
  defp one_number(false, _tail, n), do: subscripts_refused(n)

  defp subscript_end(<<?,, rest::binary>>, n), do: subscript(rest, n + 1)
  defp subscript_end(<<?], rest::binary>>, n), do: subscripted(rest, n + 1)
  defp subscript_end(_rest, n), do: subscripts_refused(n)

  defp subscripted(<<?., _::binary>> = rest, n), do: dot(rest, n)

  defp subscripted(<<ch, _::binary>> = rest, n) when is_name_char(ch) or ch in [?[, ?]],
    do: {:after_subscripts, n + glued(rest, 0)}

  defp subscripted(_rest, n), do: {:ok, n}

  # A refusal is measured from the name's start, `n` bytes back from where it stopped: the
  # caller cuts the run, which closing/2 takes through the first `]` on its line.
  defp subscripts_refused(n), do: {:subscripts, n}

  # A bit's number, `3` of `w.3`, its digits counted, `k`, so that one past the longest
  # number is the name's (RV-2, M13).
  defp integer_part(<<d, rest::binary>>, n, k) when d in ?0..?9,
    do: integer_part(rest, n + 1, k + 1)

  defp integer_part(<<h, _::binary>> = rest, n, _k) when is_name_start(h),
    do: {:mistyped, n + word(rest, 0)}

  defp integer_part(_rest, n, k) when k > @longest_number, do: {:long_name, n}
  defp integer_part(rest, n, _k), do: dot(rest, n)

  defp dot(<<?., h, rest::binary>>, n) when is_name_start(h), do: name_part(rest, n + 2)
  defp dot(<<?., d, rest::binary>>, n) when d in ?0..?9, do: integer_part(rest, n + 2, 1)

  # M5-9 (decision 160, §4.12's routine choice): a name's last part may be a tag's name in
  # brackets, `status.[n]` or `t1.acc.[n]`, a bit whose number the tag holds, Logix's form
  # (RM018A p.885, `variable3.[4]`); the name is still one token, and ends at its `]`.
  # Anything glued after the `]`, a letter, a digit, a `.` or a `[`, makes the run one
  # mistyped lexeme, `s.[n]x`, named whole.
  defp dot(<<?., ?[, h, rest::binary>>, n) when is_name_start(h), do: bracket(rest, n + 3)

  # Decision 213: a literal in the brackets, `s.[4]`, Logix's spelling of a literal bit
  # (RM018A p.885, `variable3.[4]`), is the name's last part too, one token kept as written,
  # which the compiler reads as the bit the literal's value numbers, `s.4`: any literal the
  # lexer reads as one number, `s.[16#4]`, `s.[1_0]` or `s.[-1]`, the last refused there as
  # outside the word's bits. Brackets that begin as a number and hold no one number closed
  # by its `]`, `s.[3x]`, `s.[8#3]` or `s.[3`, are named whole through their `]`.
  defp dot(<<?., ?[, ?-, d, _::binary>> = rest, n) when d in ?0..?9 do
    <<_::binary-size(3), unsigned::binary>> = rest
    in_brackets(rest, numeral(unsigned, 1), n)
  end

  defp dot(<<?., ?[, d, _::binary>> = rest, n) when d in ?0..?9 do
    <<_::binary-size(2), digits::binary>> = rest
    in_brackets(rest, numeral(digits, 0), n)
  end

  defp dot(<<?., ?[, ?-, _::binary>> = rest, n), do: {:bracketed, closing(rest, n)}

  # Since M5-9's review, brackets that no one name fills and closes, `s.[]`, `s.[n`,
  # `s.[n.m]` or `s.[ n ]`, are named whole through their `]`, and so is a bracket held
  # apart from its name's `.`, `s. [n]`, where until then each ended the name before its
  # `.`, an illegal character (decision 713).
  defp dot(<<?., ?[, _::binary>> = rest, n), do: {:bracket, closing(rest, n)}

  defp dot(<<?., ws, _::binary>> = rest, n) when ws in [?\s, ?\t], do: spaced(rest, n)
  defp dot(_rest, n), do: {:ok, n}

  # A number in brackets: its lexeme `m` long after the `.[`, read as a number is, and
  # then its `]`, after which the name ends as one whose bracket holds a tag's name does.
  defp in_brackets(_rest, {_kind, m}, n) when m > @longest_number, do: {:long_name, n + 2 + m}

  defp in_brackets(rest, {kind, m}, n) when kind in [:decimal, :separated, :based] do
    <<_::binary-size(2), text::binary-size(^m), tail::binary>> = rest
    numbered_bit(number?(kind, text), tail, {rest, n}, n + 2 + m)
  end

  defp in_brackets(rest, _mistyped, n), do: {:bracketed, closing(rest, n)}

  defp number?(:decimal, _text), do: true
  defp number?(kind, text), do: match?({:ok, _}, value(kind, text))

  defp numbered_bit(true, <<?], tail::binary>>, _at, m), do: closed(tail, m + 1)
  defp numbered_bit(_not_one, _tail, {rest, n}, _m), do: {:bracketed, closing(rest, n)}

  defp bracket(<<ch, rest::binary>>, n) when is_name_char(ch), do: bracket(rest, n + 1)

  defp bracket(<<?], rest::binary>>, n), do: closed(rest, n + 1)
  defp bracket(rest, n), do: {:bracket, closing(rest, n)}

  # A `.` and then spaces: a bracket after them is held apart from its name, and anything
  # else ends the name before the `.`, as it did.
  defp spaced(<<?., rest::binary>> = dotted, n), do: spaced(rest, dotted, n, 1)

  defp spaced(<<ws, rest::binary>>, dotted, n, gap) when ws in [?\s, ?\t],
    do: spaced(rest, dotted, n, gap + 1)

  defp spaced(<<?[, _::binary>> = rest, _dotted, n, gap), do: {:detached, closing(rest, n + gap)}
  defp spaced(_rest, _dotted, n, _gap), do: {:ok, n}

  # `n` plus the length of the run up to and through the first `]` on its line, and
  # anything glued after it, or, with none before a newline, a delimiter or the end, up to
  # the first space.
  defp closing(rest, n), do: closing(rest, n, through(rest, 0))

  defp closing(rest, n, {:closed, m}) do
    <<_::binary-size(^m), after_bracket::binary>> = rest
    n + m + glued(after_bracket, 0)
  end

  defp closing(rest, n, :open), do: n + unspaced(rest, 0)

  defp through(<<?], _::binary>>, m), do: {:closed, m + 1}

  # RV-2 (the review after Milestone 6, a1-frontend-10): a comment is no part of the run,
  # `a.[n // see .[3]` named `a.[n`, where the run went on into the comment to its `]`.
  defp through(<<?/, ?/, _::binary>>, _m), do: :open

  defp through(<<ch, _::binary>>, _m) when ch in [?\n, ?\r, ?(, ?|, ?)] or ch > 127,
    do: :open

  defp through(<<_ch, rest::binary>>, m), do: through(rest, m + 1)
  defp through(<<>>, _m), do: :open

  defp unspaced(<<ch, rest::binary>>, m)
       when ch not in [?\s, ?\t, ?\n, ?\r, ?(, ?|, ?)] and ch < 128,
       do: unspaced(rest, m + 1)

  defp unspaced(_rest, m), do: m

  defp closed(<<ch, _::binary>> = rest, n) when is_name_char(ch) or ch in [?., ?[, ?]],
    do: {:after_bracket, n + glued(rest, 0)}

  defp closed(_rest, n), do: {:ok, n}

  defp glued(<<ch, rest::binary>>, n) when is_name_char(ch) or ch in [?., ?[, ?]],
    do: glued(rest, n + 1)

  defp glued(_rest, n), do: n

  # Each returns `n` plus the length of the run it starts on. Every lexeme is ASCII, so
  # its byte size is its width in characters. A mistyped run goes on through `.` parts, so
  # `1b.c` and `a.1b.c` are named whole, since `b.c` alone would be one name.
  defp word(<<ch, rest::binary>>, n) when is_name_char(ch), do: word(rest, n + 1)
  defp word(<<?., ch, rest::binary>>, n) when is_name_char(ch), do: word(rest, n + 2)
  defp word(_, n), do: n
end
