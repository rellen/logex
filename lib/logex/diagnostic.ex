defmodule Logex.Diagnostic do
  # Published text: decisions 34 (a block's file), 514 (the host contract), fix F15 (file).

  @moduledoc """
  One problem in a program or a configuration: what it is, where it is and which stage
  found it.

  ## Who returns diagnostics

  These functions return a list of diagnostics, and do not raise for an error in the
  source:

  - `Logex.compile/2`, `Logex.compile_file/1` and `Logex.compile_files/1`
  - `Logex.Configuration.check/1`, `Logex.Configuration.compile/3` and
    `Logex.Configuration.compile_file/1`
  - `Logex.Edit.accept/3` and `Logex.Configuration.Edit.accept/3`

  A compiled `%Logex.Program{}` and a `%Logex.Configuration{}` also hold their warnings as
  diagnostics. A rung is never on 2 lines, so the line alone names the rung.

  ## Fields

  | Field | Value |
  |---|---|
  | `stage` | The stage that found the problem |
  | `line` | The line, or `nil` |
  | `message` | The text of the problem |
  | `column` | The column, or `nil` |
  | `file` | The file, or `nil` |
  | `severity` | `:error` or `:warning` |

  ## Stages

  | `stage` | The stage checks |
  |---|---|
  | `:file` | The file or its name |
  | `:lex` | The characters and words of a text |
  | `:parse` | The rungs of a program |
  | `:validate` | The declarations, instructions and tags (`Logex.Compiler.instructionize/3`) |
  | `:configure` | The tasks, globals, instances and connections of a configuration |
  | `:edit` | The candidate of an online edit, beside the running program or configuration |

  Stage `:configure` also covers these problems:

  - A line of a configuration file that logex cannot read
    (`Logex.Configuration.Text.read/1`). `Logex.Configuration.compile/3` returns it.
  - A program type that `Logex.Configuration.compile_file/1` cannot load, at its `program`
    line.

  ## The line, the column and the file

  `line` is `nil` only in these cases:

  - A `:file` problem that no line holds, such as a file that cannot be read.
  - An `:edit` problem with a tag or another part from Elixir, which has no line.
  - An `:edit` problem with a part that only the running configuration has.
  - A `:configure` problem with an element from Elixir, or with the whole configuration.

  `column` is set only for a lex error, a parse error and a line of a configuration file
  that logex cannot read.

  | `file` is set by | To |
  |---|---|
  | `Logex.compile_file/1` | The file with the problem, also a block's file that it loaded |
  | `Logex.Configuration.check/1`, for a `:configure` problem | The `file` of the configuration, `nil` for one from Elixir |
  | `Logex.Configuration.compile_file/1` | The file that it reads, and a program type's file for that type's problems |
  | An `:edit` problem | The `file` of the candidate, `nil` for one compiled from text |

  ## See also

  - [Diagnostics](diagnostics.md): each message and its form.
  - [Warnings](warnings.md)

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  @enforce_keys [:stage, :line, :message]
  defstruct [:stage, :line, :message, file: nil, column: nil, severity: :error]

  @typedoc "The stage of a compile or an edit that found a problem."
  @type stage :: :file | :lex | :parse | :validate | :edit | :configure
  @typedoc "A diagnostic, with the fields that the documentation of the module gives."
  @type t :: %__MODULE__{
          stage: stage,
          line: pos_integer | nil,
          message: String.t(),
          file: String.t() | nil,
          column: pos_integer | nil,
          severity: :error | :warning
        }

  @doc ~S'''
  Returns a diagnostic as text for a person: where, then what.

  The parts are the file, the line, the column, `warning:` for a warning and the message.
  Each part that is not known is left out. An empty `file` counts as none. A `column` with
  no `line` is left out.

  A `severity` other than `:error` or `:warning` raises `ArgumentError`.

      iex> Logex.Diagnostic.format(%Logex.Diagnostic{stage: :validate, line: 3, message: "unknown instruction `zzz`"})
      "line 3: unknown instruction `zzz`"

      iex> Logex.Diagnostic.format(%Logex.Diagnostic{stage: :lex, line: 1, column: 5, file: "motor.ld", message: ~s(illegal character "@")})
      ~s(motor.ld: line 1, column 5: illegal character "@")

      iex> Logex.Diagnostic.format(%Logex.Diagnostic{stage: :file, line: nil, file: "motor.ld", message: "cannot be read: no such file or directory"})
      "motor.ld: cannot be read: no such file or directory"

      iex> Logex.Diagnostic.format(%Logex.Diagnostic{stage: :validate, line: 2, severity: :warning, message: "`spare` is declared but no rung uses it"})
      "line 2: warning: `spare` is declared but no rung uses it"
  '''
  def format(%__MODULE__{} = diagnostic),
    do: where(diagnostic) <> label(diagnostic.severity) <> diagnostic.message

  # RV-2 (the review after Milestone 6, a5-data-model-10): an empty file names no file, as
  # nil does, where it gave a leading `: `. A column with no line names no place, and is
  # not shown.
  defp where(%__MODULE__{file: file, line: nil}) when file in [nil, ""], do: ""
  defp where(%__MODULE__{file: file, line: nil}), do: "#{file}: "

  defp where(%__MODULE__{file: file, line: line, column: column}),
    do: in_file(file) <> "line #{line}" <> at_column(column) <> ": "

  defp in_file(file) when file in [nil, ""], do: ""
  defp in_file(file), do: "#{file}: "

  defp at_column(nil), do: ""
  defp at_column(column), do: ", column #{column}"

  defp label(:error), do: ""
  defp label(:warning), do: "warning: "

  # A severity no stage gives is the host's mistake, a pinned `ArgumentError`, where it
  # was a FunctionClauseError.
  defp label(severity),
    do:
      raise(
        ArgumentError,
        "a diagnostic's severity is :error or :warning, got: #{Logex.Lexer.inspected(severity)}"
      )
end
