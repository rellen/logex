defmodule Logex.Parser do
  # Published text: decisions 28 (a tree built as data, OE-1), 97 (negative literals,
  # M3-3), 149 and 150 (reals, based numbers, no -0.0; M5-7 and M5-10), 202 (spellings),
  # 228 and 231 (doubles near 0.0) and 514 (the host contract). This parser replaced the
  # one yecc generated; test/fixtures/frontend_golden.txt was first written by that one.
  @moduledoc """
  The parser of logex: it reads tokens and returns the parse AST.

  It is a recursive descent parser of this grammar:

  ```text
  routine  -> rungs                       (empty rungs filtered out)
  rungs    -> rung | rung rnd rungs
  rung     -> branch
  branch   -> elems | '$empty'            (an empty leg is a jumper)
  elems    -> elem | elem elems
  elem     -> int_lit | real_lit | name | bst branches bnd
  branches -> branch | branch nxb branches
  ```

  | Functions | Rules that they parse |
  |---|---|
  | `rungs/2` and `line_end/3` | `routine`, `rungs` and `rung` |
  | `branch/2` | `branch`, `elems` and `elem`. It gives the legs of a group to `legs/3`. |
  | `legs/3` | `branches` and the `bnd` that closes the group |

  The grammar as this page shows it is not left-factored. The parser uses its
  left-factored form, which is LL(1): each decision uses the next token only. `branch` is
  the only rule with an empty alternative. It ends at a token that cannot start an `elem`.

  No tool checks the grammar for a conflict. These 3 checks do that job:

  - `test/fixtures/frontend_golden.txt`, which this parser matches exactly.
  - The round-trip properties of `printer_test.exs`, over each rule.
  - The jumper and unbalanced-delimiter tests in `end_to_end_test.exs`.

  Put a new rule into the generator of the printer test and into its `@required_shapes`
  before you add it to the parser.

  ## A well-formed tree

  `well_formed!/1` defines a well-formed parse tree: the trees that `parse/1` can return,
  and no other tree. It states them 1 time, as data and not as tokens.
  `Logex.Compiler.instructionize/3` checks its routine with it at the start. A tree that
  no text can give is a wrong argument of the host. It raises `ArgumentError` before a
  stage reads the tree.

  ```text
  routine  = {:routine, {:rungs, [rung, ...]}}     the list may be empty
  rung     = {:rung, [element, ...]}               one element or more
  element  = {:name, line, word}                   word lexes as one name token
           | {:int_lit, line, n}                   n an integer, negative too,
                                                   written as its plain decimal
           | {:int_lit, line, n, spelling}         spelling lexes as one literal
                                                   token of n, and is not n's
                                                   plain decimal
           | {:real_lit, line, x}                  x a float, written as its plain
                                                   text, Float.to_string(x)
           | {:real_lit, line, x, spelling}        spelling lexes as one real
                                                   token of x, and is not x's
                                                   plain text
           | {:branches, [leg, ...]}               one leg or more
  leg      = [element, ...]                        possibly empty: a jumper
  ```

  The rules of lines:

  - Each line is a positive integer.
  - All names and literals of a rung are on 1 line, the line of the rung. That includes
    the names and literals in its groups.
  - Each rung is on a line after the line of the rung before it.
  - A rung of empty groups only, `( )`, holds no line. It still counts as 1 line. The line
    of the next rung is after that line.

  No source text puts an element on a line other than the line of its rung, because logex
  has no line continuation. The compiler cites each element at its own line.

  ### The leaf of a literal

  A leaf holds a spelling only if the source text is not the text that the value prints as.

  | Source | Leaf |
  |---|---|
  | An integer written as its plain decimal, `255` or `-5` | 3 elements |
  | An integer written in a different way, `16#ff`, `1_000`, `007` or `-0` | 4 elements, the spelling last |
  | A real written as the plain text of its float, `37.5` or `1.5e3` | `{:real_lit, line, x}` |
  | A real written in a different way, `37.50`, `1.5E3` or `-0.0` | `{:real_lit, line, x, spelling}` |

  The plain text of a float is the text that `Float.to_string/1` gives: the shortest text
  that reads back to the float. The value of `-0.0` is 0.0, so no leaf holds −0.0.

  A leaf can hold a subnormal double, `{:real_lit, line, 1.0e-310}` or
  `{:real_lit, line, 5.0e-324, "4.9e-324"}`. A literal that no double holds other than 0.0
  is 0.0 with its spelling, `{:real_lit, line, 0.0, "1.0e-400"}`. The parser accepts each
  of them. An operand that takes a real refuses them in the compiler.

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  @doc """
  Reads tokens into a parse tree.

  It returns `{:ok, {:routine, {:rungs, rungs}}}` or
  `{:error, {loc, Logex.Parser, reason}}`, where `loc` is `{line, column}`. An argument
  that is not a list raises `ArgumentError`. A token that the parser reads and that is not
  a tuple of a kind and a location raises it also.

  A leaf of the AST holds only the line, `{:name, line, value}`, because the test suite
  compares this shape. The column is for diagnostics only.
  """
  def parse(tokens) when is_list(tokens), do: rungs(tokens, [])

  # RV-2 (the review after Milestone 6, a1-frontend-9): a host's mistake is a pinned
  # `ArgumentError`, as instructionize/2's is, where it was a FunctionClauseError or the
  # BIF's own error: a value that is no list of tokens, a list that is improper, and a
  # token that is no tuple of a kind and its location.
  def parse(tokens), do: not_tokens!(tokens)

  defp not_tokens!(tokens),
    do:
      raise(
        ArgumentError,
        "parse/1 takes the list of tokens Logex.Lexer.tokenize/1 gives, got: #{Logex.Lexer.inspected(tokens)}"
      )

  @doc """
  Returns the tree if `parse/1` can return it. If not, it raises `ArgumentError`. The
  message names the first node, in reading order, that `parse/1` cannot return.

  The documentation of the module gives the shape of a tree. The function walks the tree
  1 time and lexes each name 1 time. Its cost is linear in the size of the tree and in its
  depth of nesting.
  """
  def well_formed!({:routine, {:rungs, rungs}} = tree) when is_list(rungs) do
    rungs!(rungs, 0)
    tree
  end

  def well_formed!(tree), do: refuse!("a tree is {:routine, {:rungs, rungs}}", tree)

  @doc """
  A guard: the term is an integer literal. It accepts a lexer token, a leaf of a parse
  tree or an IR operand, plain, `{:int_lit, _, value}`, or with a spelling,
  `{:int_lit, _, value, spelling}`.
  """
  defguard is_int_lit(term)
           when is_tuple(term) and tuple_size(term) in 3..4 and elem(term, 0) == :int_lit

  @doc """
  A guard: the term is a real literal. It accepts a lexer token, a leaf of a parse tree
  or an IR operand, plain, `{:real_lit, _, value}`, or with a spelling,
  `{:real_lit, _, value, spelling}`.
  """
  defguard is_real_lit(term)
           when is_tuple(term) and tuple_size(term) in 3..4 and elem(term, 0) == :real_lit

  @doc """
  A guard: the term is a literal, an integer literal or a real literal.
  """
  defguard is_literal(term) when is_int_lit(term) or is_real_lit(term)

  @doc """
  A guard: the term is a real literal of 0.0 with a spelling,
  `{:real_lit, _, 0.0, spelling}`. `underflowed?/1` then reads the spelling. Because it is
  a guard, a clause that uses it adds no cost to a literal of a different shape.
  """
  defguard is_zero_real(term)
           when is_tuple(term) and tuple_size(term) == 4 and elem(term, 0) == :real_lit and
                  elem(term, 2) == 0.0

  @doc """
  Returns `true` for a real literal that underflowed: its value is 0.0, and the digits
  before the exponent of its spelling are not all 0.

  `1.0e-400` is such a literal. It is nearer to 0.0 than each double other than 0.0. An
  operand that takes a real refuses it as too near 0.0 for its type. Its leaf is the
  usual leaf of 0.0 with a spelling, `{:real_lit, line, 0.0, "1.0e-400"}`, so
  `well_formed!/1` states it with the other literals. The spelling is the flag. A spelling
  of the number 0 has only the digit 0 before its exponent, such as `0.0e-400`, `-0.0` or
  `0_0.0`.

      iex> Logex.Parser.underflowed?({:real_lit, 1, 0.0, "1.0e-400"})
      true
      iex> Logex.Parser.underflowed?({:real_lit, 1, 0.0, "0.0e-400"})
      false
  """
  def underflowed?({:real_lit, _at, value, spelling}) when value == 0.0,
    do: not zero_spelled?(spelling)

  def underflowed?(_literal), do: false

  # Whether a real's digits before its exponent are all 0, `-0.0e-400` and `0_0.0`.
  defp zero_spelled?(<<ch, rest::binary>>) when ch in [?0, ?., ?_, ?-], do: zero_spelled?(rest)
  defp zero_spelled?(<<e, _::binary>>) when e in [?e, ?E], do: true
  defp zero_spelled?(<<>>), do: true
  defp zero_spelled?(_nonzero), do: false

  @doc """
  Returns the value of a literal of each shape: `255` for `16#ff`, and the float `1500.0`
  for `1.5e3`.
  """
  def value({:int_lit, _at, value}), do: value
  def value({:int_lit, _at, value, _spelling}), do: value
  def value({:real_lit, _at, value}), do: value
  def value({:real_lit, _at, value, _spelling}), do: value

  @doc """
  Returns the text of a literal as the source has it.

  It is the spelling of the literal, such as `16#ff`, `1_000` or `007`. For a plain literal
  it is the decimal form of the value. Each message that quotes a literal uses this
  function.

      iex> Logex.Parser.spelling({:int_lit, 3, 255, "16#ff"})
      "16#ff"
      iex> Logex.Parser.spelling({:int_lit, 3, -5})
      "-5"
  """
  def spelling({:int_lit, _at, value}), do: Integer.to_string(value)
  def spelling({:int_lit, _at, _value, spelling}), do: spelling
  def spelling({:real_lit, _at, value}), do: Float.to_string(value)
  def spelling({:real_lit, _at, _value, spelling}), do: spelling

  @doc """
  Returns `true` if a literal of the value `n` keeps `spelling`. The lexer must read the
  text as 1 literal token of `n` that holds it. Such a text is not the plain decimal of
  `n`.

  This is the only rule for a leaf with a spelling, for a parse tree (`well_formed!/1`)
  and for a compiled body (`Logex.Compiler.lowered?/1`).
  """
  def spelled?(n, spelling) when is_integer(n) and is_binary(spelling),
    do:
      match?(
        {:ok, [{:int_lit, _location, ^n, ^spelling}], _end_line},
        Logex.Lexer.tokenize(spelling)
      )

  # M5-10: a real's spelling so, one real token of its float that holds it, `1.5E3` of
  # 1500.0 or `-0.0` of 0.0, matched exactly, so −0.0 is no value any spelling holds.
  def spelled?(x, spelling) when is_float(x) and is_binary(spelling),
    do:
      match?(
        {:ok, [{:real_lit, _location, ^x, ^spelling}], _end_line},
        Logex.Lexer.tokenize(spelling)
      )

  def spelled?(_n, _spelling), do: false

  @doc """
  Returns `true` if a float is a real literal in its plain text. That is, the text that
  `Float.to_string/1` gives lexes as the plain token of the same float.

  −0.0 is never such a float, because its text `-0.0` is a spelling of 0.0. This is the
  only rule for a plain real leaf, for a parse tree and for a compiled body.
  """
  def plain_real?(x) when is_float(x),
    do:
      match?(
        {:ok, [{:real_lit, _location, ^x}], _end_line},
        Logex.Lexer.tokenize(Float.to_string(x))
      )

  def plain_real?(_x), do: false

  def format_error({:unexpected, text, expected}),
    do: "expected #{Enum.join(expected, " or ")}, found #{text}"

  # Located at the innermost `(` still open when the input ends — the one to close.
  def format_error(:unclosed), do: "this `(` is never closed: the input ends before its `)`"

  # The three `case`s of lib/, the one module CLAUDE.md's rule of clauses lets hold one
  # (`clauses_test.exs`, decision 264): `rungs/2`, the `(` clause of `branch/2` and
  # `legs/3` each take apart what a descent below gives, `{:ok, elements, rest}` or the
  # error to pass up as it came, and go on by the token that follows, where clauses would
  # need a function of their own for each answer, each called once and named by no rule
  # of the grammar. Kept as built since M0 (decision 656).
  defp rungs(tokens, acc) do
    case branch(tokens, []) do
      {:ok, elems, rest} -> line_end(rest, elems, acc)
      error -> error
    end
  end

  defp line_end([{:rnd, _} | rest], elems, acc), do: rungs(rest, keep(elems, acc))
  defp line_end([], elems, acc), do: {:ok, {:routine, {:rungs, Enum.reverse(keep(elems, acc))}}}
  defp line_end([token | _], _elems, _acc), do: unexpected(token, ["a newline", "end of input"])
  defp line_end(tail, _elems, _acc), do: not_tokens!(tail)

  # `branch -> '$empty'` makes an empty rung derivable, so leading, trailing and repeated
  # newlines would otherwise become phantom `{:rung, []}` — drop them here. Empty branch
  # *legs* are kept: they are jumpers and pass power.
  defp keep([], acc), do: acc
  defp keep(elems, acc), do: [{:rung, elems} | acc]

  defp branch([{:name, {line, _}, value} | rest], acc),
    do: branch(rest, [{:name, line, value} | acc])

  defp branch([{:int_lit, {line, _}, value} | rest], acc),
    do: branch(rest, [{:int_lit, line, value} | acc])

  defp branch([{:int_lit, {line, _}, value, spelling} | rest], acc),
    do: branch(rest, [{:int_lit, line, value, spelling} | acc])

  # M5-10 (decision 149): a real literal, plain or spelled, as an integer is.
  defp branch([{:real_lit, {line, _}, value} | rest], acc),
    do: branch(rest, [{:real_lit, line, value} | acc])

  defp branch([{:real_lit, {line, _}, value, spelling} | rest], acc),
    do: branch(rest, [{:real_lit, line, value, spelling} | acc])

  defp branch([{:bst, open} | rest], acc) do
    case legs(rest, open, []) do
      {:ok, legs, rest} -> branch(rest, [{:branches, legs} | acc])
      error -> error
    end
  end

  defp branch(rest, acc), do: {:ok, Enum.reverse(acc), rest}

  defp legs(tokens, open, acc) do
    case branch(tokens, []) do
      {:ok, leg, [{:nxb, _} | rest]} -> legs(rest, open, [leg | acc])
      {:ok, leg, [{:bnd, _} | rest]} -> {:ok, Enum.reverse([leg | acc]), rest}
      {:ok, _, []} -> {:error, {open, __MODULE__, :unclosed}}
      {:ok, _, [token | _]} -> unexpected(token, ["`|`", "`)`"])
      error -> error
    end
  end

  # `last` is the last line a rung stood on, 0 before the first. A rung of nothing but
  # empty groups has no line of its own to give, and still takes one.
  defp rungs!([{:rung, [_ | _] = elements} | rest], last),
    do: rungs!(rest, stood(series!(elements, {:before, last})))

  defp rungs!([], _last), do: :ok

  defp rungs!([rung | _rest], _last),
    do: refuse!("a rung is {:rung, elements}, with one element or more", rung)

  defp rungs!(tail, _last), do: improper!(tail)

  defp stood({:on, line}), do: line
  defp stood({:before, last}), do: last + 1

  # A series, a rung or a leg. `at` is `{:before, last}` until the rung's first name or
  # literal, and `{:on, line}` after it.
  defp series!([element | rest], at), do: series!(rest, element!(element, at))
  defp series!([], at), do: at
  defp series!(tail, _at), do: improper!(tail)

  defp element!({:name, line, word} = name, at) do
    one_name!(word, name)
    line!(line, name, at)
  end

  defp element!({:int_lit, line, n} = literal, at) when is_integer(n),
    do: line!(line, literal, at)

  defp element!({:int_lit, _line, _n} = literal, _at),
    do: refuse!("a literal is an integer", literal)

  # Decision 202: a spelled literal, its spelling the one text that lexes as it, so a tree
  # holds a spelling only where `parse/1` would: never the plain decimal of its value,
  # which the three-element leaf says, and never one of another value.
  defp element!({:int_lit, line, n, spelling} = literal, at) when is_integer(n) do
    one_literal!(spelling, n, literal)
    line!(line, literal, at)
  end

  defp element!({:int_lit, _line, _n, _spelling} = literal, _at),
    do: refuse!("a literal is an integer", literal)

  # M5-10: a real leaf, its float written as its plain text, or spelled, its spelling the
  # one text that lexes as it, so a tree holds what `parse/1` would, never −0.0.
  defp element!({:real_lit, line, x} = literal, at) when is_float(x) do
    plain_real!(plain_real?(x), literal)
    line!(line, literal, at)
  end

  defp element!({:real_lit, _line, _x} = literal, _at),
    do: refuse!("a real literal is a float", literal)

  defp element!({:real_lit, line, x, spelling} = literal, at) when is_float(x) do
    one_real!(spelled?(x, spelling), literal)
    line!(line, literal, at)
  end

  defp element!({:real_lit, _line, _x, _spelling} = literal, _at),
    do: refuse!("a real literal is a float", literal)

  defp element!({:branches, [_ | _] = legs}, at), do: legs!(legs, at)

  defp element!({:branches, _legs} = group, _at),
    do:
      refuse!(
        "a branch group is {:branches, legs}, with one leg or more: `( )` is one empty leg",
        group
      )

  defp element!(element, _at),
    do:
      refuse!(
        "an element is {:name, line, word}, {:int_lit, line, n}, " <>
          "{:int_lit, line, n, spelling}, {:real_lit, line, x}, " <>
          "{:real_lit, line, x, spelling} or {:branches, legs}",
        element
      )

  defp legs!([leg | rest], at) when is_list(leg), do: legs!(rest, series!(leg, at))
  defp legs!([], at), do: at
  defp legs!([leg | _rest], _at), do: refuse!("a leg is a list of elements", leg)
  defp legs!(tail, _at), do: improper!(tail)

  # The lexer is the one rule for a name, so what it reads as one name token is a name:
  # `t1.dn` is one, and `a b`, `7`, `t1.` and `a//b` are not.
  @one_name "a name's word lexes as one name token"

  defp one_name!(word, name) when is_binary(word),
    do: one_name!(Logex.Lexer.tokenize(word), word, name)

  defp one_name!(_word, name), do: refuse!(@one_name, name)

  defp one_name!({:ok, [{:name, _location, word}], _end_line}, word, _name), do: :ok
  defp one_name!(_lexed, _word, name), do: refuse!(@one_name, name)

  @one_literal "a literal's spelling lexes as one literal token of its value, " <>
                 "other than the value's plain decimal"

  defp one_literal!(spelling, n, literal), do: one_literal!(spelled?(n, spelling), literal)

  defp one_literal!(true, _literal), do: :ok
  defp one_literal!(false, literal), do: refuse!(@one_literal, literal)

  defp plain_real!(true, _literal), do: :ok

  defp plain_real!(false, literal),
    do:
      refuse!(
        "a plain real literal's float is written as its plain text, which lexes as it",
        literal
      )

  defp one_real!(true, _literal), do: :ok

  defp one_real!(false, literal),
    do:
      refuse!(
        "a real literal's spelling lexes as one real token of its float, other than the " <>
          "float's plain text",
        literal
      )

  defp line!(line, node, _at) when not is_integer(line) or line < 1,
    do: refuse!("a line is a positive integer", node)

  defp line!(line, _node, {:on, line}), do: {:on, line}

  defp line!(_line, node, {:on, rung}),
    do: refuse!("a rung is one line, and this one began on line #{rung}", node)

  defp line!(line, _node, {:before, last}) when line > last, do: {:on, line}

  defp line!(_line, node, {:before, last}),
    do: refuse!("each rung starts on a line of its own, after line #{last}", node)

  defp improper!(tail),
    do: raise(ArgumentError, refusal("every list in it ends in []", tail, "got a list ending in"))

  defp refuse!(rule, node), do: raise(ArgumentError, refusal(rule, node, "got"))

  # Decision 515 (c), RV-24: the refusal's text apart from its raise, so that each refusal
  # raises itself, where Dialyzer read improper!/1, and refuse!/2's default argument,
  # which only called refuse!/3 to raise, as functions with no local return.
  defp refusal(rule, node, got),
    do:
      "not a tree Logex.Parser.parse/1 can produce: #{rule}, #{got}: #{Logex.Lexer.inspected(node)}"

  defp unexpected(token, expected) when is_tuple(token) and tuple_size(token) >= 2,
    do: {:error, {elem(token, 1), __MODULE__, {:unexpected, describe(token), expected}}}

  defp unexpected(token, _expected),
    do:
      raise(
        ArgumentError,
        "parse/1 takes tokens, each a tuple of its kind and its location, got: " <>
          Logex.Lexer.inspected(token)
      )

  defp describe({:rnd, _}), do: "a newline"
  defp describe({:nxb, _}), do: "`|`"
  defp describe({:bnd, _}), do: "`)`"

  # Logex.Lexer never makes any other token here, but parse/1 is public and yecc answered
  # a token it did not know with an error, not a crash.
  defp describe(token), do: Logex.Lexer.inspected(token)
end
