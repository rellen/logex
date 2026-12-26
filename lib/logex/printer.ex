defmodule Logex.Printer do
  # Published text: decisions 202 (a literal keeps its spelling), 514 (the host contract),
  # 527 and 532 (the store's program digests, RV-26 and RV-27), and M1-2 (mnemonic case).
  # Why logex prints at all: without print/1 the pipeline goes one way, from text to an
  # environment, so logex can read a rung and never write one, and a per-rung editing box
  # must show the rung that is there, not only take a new one.
  @moduledoc """
  The printer of logex: it turns a parse AST back into source text.

  The lexer, the parser and `Logex.Compiler.instructionize/3` go from text to a compiled
  program. The printer goes the other way. With it, logex can show the text of a rung that
  it has, for example in a box where a person edits one rung.

  The printer prints the **parse** AST, not the instruction IR, for these reasons:

  - The parse AST is 1 step from the source and loses nothing. `instructionize/3` resolves
    mnemonics, so a printer of the IR must reverse that map.
  - A text area must show text that a person is in the middle of editing. Such text is not
    always a correct stream of instructions, and the IR cannot hold it.

  The output is canonical, not a copy of the source: see `print/1`.

  ## The digests of the runner's store

  The store of a runner names each program type that it runs by the MD5 of a print of the
  text of the type. Before this print, logex changes the parse tree:

  - Each literal is printed as its value.
  - Each number in a name is printed as its value: `arr[2]` for `arr[16#2]`, `w.3` for
    `w.03` and `int[4]` for `int[004]`.
  - Each word that logex reads in any case is in lowercase: `xic` for `XIC`, `dint` for
    `DINT` and `ton[4]` for `TON[4]`.
  - A literal bit number in brackets is the plain bit: `w.4` for `w.[4]`.

  Because of this, these things in a `.ld` file are not part of the program:

  - A comment or an empty line.
  - The end of a line and spacing.
  - The spelling of a literal and the case of a keyword.

  The case of a tag is part of the program. `Logex.Runner` gives the rules of the store. The print of this
  module does not change a name.

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  @doc """
  Returns a parse AST as source text.

  ## The layout

  The layout of the result is canonical, not a copy of the source:

  - 1 rung is on 1 line.
  - 1 space separates the elements. For example, `"  xic   aa  "` prints as `"xic aa"`.

  This is a decision. `test/logex/printer_test.exs` has a test for each loss, so that no
  loss changes without a failure.

  | In the source | In the print |
  |---|---|
  | A literal that is not the plain decimal of its value, `16#00ff`, `1_000`, `007` or `-0` | The same text, because the AST keeps its spelling |
  | A real literal, `37.50` or `1.0e-400` | The same text. The plain text of a real is the text of `Float.to_string/1` |
  | The case of a mnemonic, `XIC` | The same text. The case has no meaning, but the parse AST does not know which names are mnemonics |
  | A `//` comment | Lost, because `Logex.Lexer` skips it |

  Only data that the AST holds as structure survives a print and a new parse with no
  change.

  ## Trees that it refuses

  It raises `ArgumentError` for 2 shapes of AST that `parse/1` cannot return. The text of
  such a tree does not read back as the same tree.

  | Shape | Reason |
  |---|---|
  | `{:rung, []}`, an empty rung | `parse/1` drops an empty rung. Its print is a blank line, which reads back as no rung |
  | `{:branches, []}`, a group with no legs | It is not `{:branches, [[]]}`, a group with 1 empty leg. The first is false, and the second passes power |

  A person can build each of them only by hand, as the test generator does. Neither of
  them compiles: `Logex.Compiler.instructionize/3` refuses both at its start, as it refuses
  each tree that `Logex.Parser.well_formed!/1` does not accept.

  A node with any other shape that the printer cannot print also raises `ArgumentError`,
  and the message names it. The printer checks only shapes. It does not check names,
  spellings or lines. The cost of a print is linear in the depth of nesting of a rung.
  """
  def print({:routine, {:rungs, rungs}}) when is_list(rungs),
    do: rungs |> lines([]) |> Enum.reverse() |> Enum.join("\n")

  def print({:rung, []}) do
    raise ArgumentError,
          "cannot print an empty rung: Logex.Parser drops these, " <>
            "so one here was built by hand"
  end

  def print({:rung, elements}) when is_list(elements),
    do: elements |> series([]) |> Enum.reverse() |> Enum.join(" ")

  def print(tree), do: unprintable!(tree)

  # Each rung's line newest first, a list that is no proper one refused as any node is.
  defp lines([rung | rest], acc), do: lines(rest, [print(rung) | acc])
  defp lines([], acc), do: acc
  defp lines(tail, _acc), do: unprintable!(tail)

  # The tokens newest first, each group's opened, its legs split and closed on the way.
  defp series([element | rest], acc), do: series(rest, token(element, acc))
  defp series([], acc), do: acc
  defp series(tail, _acc), do: unprintable!(tail)

  defp token({:name, _, name}, acc) when is_binary(name), do: [name | acc]

  defp token({:int_lit, _, value}, acc) when is_integer(value),
    do: [Integer.to_string(value) | acc]

  defp token({:int_lit, _, _value, spelling}, acc) when is_binary(spelling), do: [spelling | acc]

  # M5-10: a real literal as written too, a plain one as its float's plain text.
  defp token({:real_lit, _, value}, acc) when is_float(value), do: [Float.to_string(value) | acc]
  defp token({:real_lit, _, _value, spelling}, acc) when is_binary(spelling), do: [spelling | acc]

  defp token({:branches, []}, _acc) do
    raise ArgumentError,
          "cannot print a branch group with no legs: it would print as `( )`, " <>
            "which parses back as one empty leg and passes power"
  end

  defp token({:branches, [leg | legs]}, acc), do: legs(legs, series(leg, ["(" | acc]))
  defp token(element, _acc), do: unprintable!(element)

  defp legs([leg | legs], acc), do: legs(legs, series(leg, ["|" | acc]))
  defp legs([], acc), do: [")" | acc]
  defp legs(tail, _acc), do: unprintable!(tail)

  defp unprintable!(node),
    do:
      raise(
        ArgumentError,
        "cannot print #{Logex.Lexer.inspected(node)}: not a tree Logex.Parser.parse/1 can produce"
      )
end
