defmodule Logex do
  # Published text: decisions 520 and 524 (a compile's process), 54 (a program keeps its
  # source text), 583 to 586, 610, 613, 628, 633 and 634 (what a refusal quotes).

  @moduledoc """
  Compiles ladder source into a named `%Logex.Program{}`, or reports every error in it.

  | Function | It compiles |
  |---|---|
  | `compile/2` | 1 source text |
  | `compile_file/1` | 1 `.ld` file, and the block files beside it |
  | `compile_files/1` | Several `.ld` files in 1 call |

  Then run the program with `Logex.Runtime`.

  ## Compile 1 time, run many instances

  A program is compiled 1 time. It can run as many instances as necessary.

      iex> source = \"""
      ...> var_input start bool
      ...> var_input stop bool
      ...> var_output motor bool
      ...> ( xic start | xic motor ) xio stop ote motor
      ...> \"""
      iex> {:ok, seal} = Logex.compile(source, name: "seal")
      iex> seal.name
      "seal"
      iex> state = Logex.Runtime.instance(seal)
      iex> state = Logex.Runtime.put_inputs(seal, state, %{"start" => 1})
      iex> {outputs, state} = Logex.Runtime.scan(seal, state)
      iex> outputs
      %{"motor" => 1}
      iex> state = Logex.Runtime.put_inputs(seal, state, %{"start" => 0})
      iex> {outputs, state} = Logex.Runtime.scan(seal, state, 10)
      iex> outputs
      %{"motor" => 1}
      iex> state = Logex.Runtime.put_inputs(seal, state, %{"stop" => 1})
      iex> {outputs, _state} = Logex.Runtime.scan(seal, state, 10)
      iex> outputs
      %{"motor" => 0}

  When `start` goes off, the motor stays on: the rung seals it in. `stop` puts it off.

  ## Errors in the source

  An error in the source is a `%Logex.Diagnostic{}` with its place, not an exception:

      iex> {:error, [diagnostic]} = Logex.compile("var_input a bool\\nxyz a", name: "seal")
      iex> Logex.Diagnostic.format(diagnostic)
      "line 2: unknown instruction `xyz`"

  A wrong argument from the host raises `ArgumentError`.

  ## A separate process for each compile

  Each of the 3 functions runs the compile in a new process and gives you its result.
  You get the same program or type, and the same diagnostics and warnings in the same
  order, as if your process compiled the text itself.

  **Settings of the new process**

  - It gets your priority, `min_heap_size`, `max_heap_size` and `fullsweep_after`. So a
    limit on your heap also limits the compile.
  - If your minimum heap is large, 2 heaps of that size exist while the compile runs.
  - It gets your group leader. It reads and writes no process dictionary, yours or its
    own.
  - Its `min_bin_vheap_size` is yours plus 2 times the words of the text. The loader raises
    it to 2 times what it holds, as it reads each file. A program keeps its source text,
    and this setting prevents many full garbage collections.

  **Errors and ends**

  - An exception from the compile, your `ArgumentError` among them, is raised again in
    your process. The message is the same. The stack trace is that of the compile, then
    yours.
  - If your process exits, the compile process stops too.
  - If another process kills the compile process, your call exits with the same reason.
    A process that does not trap exits ends with it. A process that traps exits can catch
    that exit. Then the `:EXIT` message stays in its mailbox.
  - After a normal result, your process gets no message from the compile process, also if
    it traps exits. Your links stay as they were.

  **Cost**

  - logex charges the reductions of the compile to your process. So
    `Process.info(self(), :reductions)` counts the whole compile.
  - It charges them 1 time slice at a time, and the scheduler gets a turn after each one.
    On a busy machine, this makes you wait longer.

  ## What a refusal quotes

  An `ArgumentError` quotes the value that you gave. These rules apply to every function
  of the host contract, also those of `Logex.Runtime`, `Logex.Runner`, the edits,
  `Logex.IO` and `Logex.Configuration`.

  | The value | How it shows |
  |---|---|
  | Any value | As `inspect/1` shows it, with its limits |
  | A number of 10,000 characters or fewer | Whole |
  | A longer number | Its first 24 characters and its length |
  | A struct that shows itself, such as a `Date`, with a long number in it | Field by field |
  | A name or a location that is text, 4,096 bytes or fewer | Whole, in backquotes |
  | A longer name or location | Its first 4,096 bytes, then its length: `` `aaaa…` (1000000 bytes) `` |
  | A name that is not UTF-8 text, or not text | As `inspect/1` shows it: `<<97, 98, 255, 99>>` |
  | A name with a control character, such as a newline | Escaped, so it cannot add a line to the message |

  For example, `Logex.compile(10 ** 100_000, name: "p")` raises this message:

  <!-- unchecked: the message of an ArgumentError -->
  ```text
  Logex.compile/2 takes source text as a binary, got: 100000000000000000000000… (100001 characters)
  ```

  - So the message of a refusal is always text.
  - logex decides from the first 4,096 bytes if a long name is text.
  - A compile diagnostic quotes a name whole, at any length.
  - A refusal that reports a line for each problem lists the first 100. Then it says how
    many more there are.
  - A wrong value of an array input is 1 problem. It can take up to 11 lines. There is 1 line
    for each of the first 10 elements that do not fit, and 1 that counts the rest.

  ## See also

  - [Your first program](first-program.md)
  - [The host contract](host-contract.md)
  """

  # Decision 515 (c), RV-24: what a compile hands back, the host contract's types.
  # Decision 607 (RV-34): the `declared:` option.

  @typedoc """
  The result of a compile.

  - `{:ok, program}` for a program's source.
  - `{:ok, type}` for a function block's source.
  - `{:error, diagnostics}` with every error in line order.
  """
  @type result ::
          {:ok, Logex.Program.t() | Logex.FbType.t()} | {:error, [Logex.Diagnostic.t(), ...]}

  @typedoc """
  An option of `compile/2`. Give each one at most 1 time, in any order.

  - `name:` is necessary: the name of the program.
  - `types:` are the function block types that the source can declare. The default is none.
  - `declared:` are tags made with `Logex.Tag.new!/5`. The default is none.
  """
  @type option ::
          {:name, String.t()} | {:types, [Logex.FbType.t()]} | {:declared, [Logex.Tag.t()]}

  # Decision 432 (RV-15): the three are Logex.Compiler's, so that the loader and its own
  # compile of a file over the blocks it compiled itself are private code of the module
  # that compiles, which nothing a host hands in reaches. Since decision 520 (RV-20) each
  # runs them in a process of its own, Logex.Compiler.Worker's, which hands the result
  # back.

  # Published text: decisions 34 (types), 53 (one table of block types), 54 (a type is
  # compiled again), 520, 522, 525 and 526 (cost), 598 (warnings) and 607 (declared).

  @doc """
  Compiles `source` into a program named `name`.

  Returns `{:ok, %Logex.Program{}}`, `{:ok, %Logex.FbType{}}` for a function block's
  source, or `{:error, diagnostics}` with every error in line order. A lex error or a
  parse error stops the compile. It is then the only diagnostic, with its column.

  ## Options

  | Option | Value |
  |---|---|
  | `name:` | Necessary. An ASCII letter or `_`, then letters, digits or `_` |
  | `types:` | Function block types from `compile/2` or `compile_file/1`. Default: none |
  | `declared:` | Tags from `Logex.Tag.new!/5`. Default: none |

  Give each option at most 1 time, in any order. A configuration refers to a program type
  by its name, so a name is necessary.

  ## A function block's source

  If the first rung of `source` is `function_block <name>`, the source is a function
  block. Comments and blank lines can come before this rung.

  - The result is `{:ok, %Logex.FbType{}}`. Its `body` is the program of its rungs, with
    its warnings.
  - The name in the source must be the `name:` that you give, as a file's name must be.
    If it is not, the result is a diagnostic.

  ## `types:`

  `types:` are the function blocks that the source can declare instances of, as in
  `var s1 seal`.

  - No 2 types can have 1 name.
  - logex compiles each type again from its source text, at every depth. The type must be
    the one that the text gives. So logex refuses a type that was changed by hand. See
    `Logex.FbType.user?/1`.
  - A type that several types share is compiled again 1 time (`Logex.FbType.check/2`).
  - The result holds every type that its instances use, at any depth, 1 time each, in its
    `blocks`. The tag of each instance names its type.
  - The warnings of the program come first, then the warnings of every block type that it
    holds, in the order of its table.

  ## `declared:`

  `declared:` are tags that you make in Elixir with `Logex.Tag.new!/5`. logex enters them
  into the tag table before the source's tags, as `Logex.Compiler.instructionize/3`
  does. A rung can then read a tag that no line of the source declares:

  <!-- fragment: a call that declares a tag from Elixir -->
  ```elixir
  Logex.compile(source, name: "belt", declared: [Logex.Tag.new!("start", :bool, :var_input)])
  ```

  If the source declares the same tag too, the result is a diagnostic at the source's
  line: `` `start` is declared twice: the caller's table already has it ``.

  ## Errors

  - A wrong option, an option that you give 2 times or a bad name raises `ArgumentError`.
  - A `source` that is not a binary raises `ArgumentError`.
  - A `types:` entry that is not such a type, or 2 types of 1 name, raise `ArgumentError`.
  - A `declared:` value that is not a list of `%Logex.Tag{}`, or a tag that
    `Logex.Declarations.check/1` refuses, raises `ArgumentError`.

  No error in the source raises.

  ## Cost

  A compile grows linearly in the length of its text: its declarations, its rungs, the
  depth of its groups and the types that it holds. The caller waits for it.

  A refusal costs in proportion to the number of its errors:

  - The first 100 names that a text cannot find, in line order, each get the nearest of
    all possible names as a suggestion. A name can be a tag, a label, a member or a type.
  - A name that differs only in case is always the suggestion.
  - After the first 100, a name gets the message for a name with no near name.
  - A message that ends with a list (the members of a type, or the blocks given) gives the
    list in each of the first 100. After them, logex gives each list 1 time, in the first
    message that needs it.
  - Each text has its own 100: the program's text and, with `compile_file/1` and
    `compile_files/1`, each block file and each path.
  """
  @spec compile(String.t(), [option]) :: result
  defdelegate compile(source, options), to: Logex.Compiler.Worker

  # Published text: decisions 34, 154 (array of blocks), 371, 430, 432 (the loader trusts
  # its own types), 464 (raw file calls), 478 (the working directory), 598 (warnings) and
  # fix F15 (the `file` of a diagnostic).

  @doc """
  Reads and compiles the file at `path`, and names the program after the file.

  `motor.ld` gives the program `motor`. Every diagnostic and warning has `file: path`, and
  so does the program, in its `file`. `Logex.Edit`'s diagnostics then have it too.

  A function block's file compiles to its type, as `compile/2` says, and its body has the
  file.

  ## The path

  - `path` must end in `.ld`, in that case, because the extension says what kind of file
    it is. Any other path, such as `seal.txt`, `seal.LD` or `seal`, is a `:file`
    diagnostic, and logex reads nothing.
  - A `.logex` file is a configuration. The diagnostic says that
    `Logex.Configuration.compile_file/1` loads it.
  - A path that ends in `/` names a directory. It is a `:file` diagnostic.
  - A file named only `.ld` has no name to give the program, so logex reports that.

  ## A file that logex cannot use

  A problem with the file is a `:file` diagnostic, not an exception. logex refuses a FIFO,
  a device or another special file before it opens it. It also refuses a link to nothing
  and a link that loops.

  If the file's name cannot name a program, the diagnostic says that you must rename the
  file. logex still compiles the source, with the blocks beside it, and lists its errors
  too.

  ## Function block files

  A type word that names no built-in type can name a function block, as in `var s1 seal`.
  logex then looks for `seal.ld` beside the file that names it, and compiles it first.

  - logex compiles each block file 1 time in a call, even if many files name it.
  - A type word is read by its place on the line: after a qualifier, `var retain s1 seal`,
    and with array sizes, `var gates gate[4]`, which loads `gate.ld`.
  - logex does not compile a type that it made in this call again when the file that
    names it compiles. So a chain of files compiles each file 1 time.
  - Only the loader trusts its own types. A type that you give to `compile/2` is always
    compiled again, also one that this function gave you.

  Errors in block files:

  | Error | Result |
  |---|---|
  | An error in a block's file | It has that file's name |
  | A chain of files that holds itself | An error at the line in the file that closes the chain |
  | A type word that names a program's file | An error at that line |
  | A type word with no file and no built-in type | `` unknown type `seal`: there is no `seal.ld` beside `panel.ld` ``, then what logex has |

  In each of the first 3 cases, logex does not compile the file that names the block.
  logex gives the errors of the blocks of a file in the order that the file names them.

  ## Warnings

  The program's `warnings` are its own, in line order. Then come the warnings of each
  block that logex loaded, 1 time each, with the block's file. A block's warnings follow
  those of the blocks that it holds.

  The warnings also stay in each block's type. A block's file compiles to a type that
  `compile/2` can give, so it returns no other warnings.

  ## Files and the file server

  logex reads every file, and the working directory, directly. It does not use the file
  server of the VM.

  - A compile does not wait for other file calls, such as a logger's or a store's write. It
    finishes even while another process holds the file server.
  - A direct call uses a dirty I/O scheduler of the VM. A compile waits if all of them are
    busy, for example with 10 raw opens of FIFOs that no process writes.

  A leading `~/` in `path` is your home directory. logex reads the working directory only
  for a path that is still relative after that. So an absolute path compiles even if the
  working directory cannot be read. A relative path then, for example in a deleted
  directory, is a `:file` diagnostic:
  `cannot be located: the working directory cannot be read`.

  ## Errors

  A `path` that is not a binary raises `ArgumentError`.
  """
  @spec compile_file(String.t()) :: result
  defdelegate compile_file(path), to: Logex.Compiler.Worker

  # Published text: decisions 34, 598 (warnings).

  @doc """
  Compiles each of `paths` as `compile_file/1` does, in 1 call.

  Returns 1 result for each path, in the order of the paths. A path that you give 2 times
  gives its result 2 times.

  - logex reads and compiles a block that several files hold, at any depth, 1 time.
  - Each program in `paths` that holds that block, and compiles, gets its warnings.
  - The result of a block's own file is its type. Its warnings are in the type's body.
  - A chain of files that holds itself is found again for each path, because its message
    depends on the file that leads to it.

  `Logex.Configuration.compile_file/1` loads the program types of a configuration with
  this function.

  ## Errors

  `paths` that is not a proper list of binaries raises `ArgumentError`, before logex reads
  a file.
  """
  @spec compile_files([String.t()]) :: [result]
  defdelegate compile_files(paths), to: Logex.Compiler.Worker
end
