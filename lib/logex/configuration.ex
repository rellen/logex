defmodule Logex.Configuration do
  # Published text: M2-1, M2-2, M2-4, M2-6, M3-1, M3-2, M3-4, M4-2, M5-3, M5-11, M5-13, M6-3 and
  # RV-32; docs/organisation.md §4.4, §4.6, §4.7, §4.10, §4.12 and §4.13, and Ed 2 §2.4.3;
  # decisions 7, 36, 37, 42, 47, 48, 72, 97, 103, 109 to 111, 151, 156, 159, 169, 219, 223, 227,
  # 268, 271, 272, 298 to 300, 303, 306, 522, 576, 577, 583 to 586, 610, 613, 632, 636, 638 and
  # 654, and the review after Milestone 6.
  @moduledoc """
  A configuration: the program types, tasks, globals, program instances and connections of 1
  resource.

  It is plain data. Build it in Elixir, or write it in a configuration file, a `.logex` file.
  `Logex.Runtime.start/1` runs it as 1 resource. `Logex.Configuration.Text` reads a
  configuration file, and `Logex.Configuration.Text.print/1` writes one. The round trip is
  exact, with the exceptions that `print/1` gives.

  ## The fields

  - `name` is the name of the configuration. A configuration must have one.
  - `programs` maps the name of each program type to its `%Logex.Program{}`.
  - `tasks`, `globals`, `instances` and `connections` are lists, in the sequence of the
    declarations. Their elements are `Logex.Configuration.Task`,
    `Logex.Configuration.Global`, `Logex.Configuration.Instance` and
    `Logex.Configuration.Connection` structs.
  - In a task, the instances run in the sequence of `instances`.
  - `file` is the file that logex read the configuration from, or nil for a configuration
    from Elixir.
  - The `line` of each element is its line in the file, or nil from Elixir. `new!/1` refuses
    an element that has a line.
  - `warnings` is a list of `%Logex.Diagnostic{severity: :warning}`. A warning reports a
    possible error in a configuration that runs. Warnings stop nothing. `new!/1`, `compile/3`
    and `compile_file/1` give them.

  ## Validation

  `check/1` holds the rules, and it is the only validator. Each way to write a configuration
  uses these rules:

  - `new!/1` builds a configuration from Elixir. It raises 1 `ArgumentError` that lists each
    problem on a line. It lists the first 100 problems, and then the number of the others.
  - `compile/3` reads the text of a configuration file, and returns each problem.
  - `compile_file/1` reads the file from disk, with its program types from the files beside
    it.
  - `Logex.Runtime.start/1` checks the configuration again.

  `Logex.Configuration.Global.new!/3` checks 1 global when it builds it. It uses the rules of
  `check/1` for that global: its name, type, location, qualifier and initial value. It
  refuses the global with the same lines. A rule that needs other elements waits for
  `check/1`.

  A problem that the text of a configuration file can also make is a `%Logex.Diagnostic{}` at
  stage `:configure`. logex puts it at the line of its element, as the reader of a text does.
  The message uses the words of the configuration file, also for an element from Elixir.
  Each rule has 1 message.

  ## Names

  The name of a task, a global or a program instance obeys these rules:

  - It is a name, as the name of a tag is.
  - It has no `.` part, because logex keeps `.` for a path and a location.
  - It has no brackets, because logex keeps them for the subscripts of an element. A name
    with brackets names nothing else in a configuration.
  - It is not a keyword of a configuration file (`Logex.Configuration.Text.keywords/0`), in
    any case.
  - It is not the same as another of these names, and it does not differ from one only in
    case. Tasks, globals and program instances share 1 namespace. The first in line order
    keeps the name.

  No keyword of a configuration file names anything in a configuration, in any case. This is
  also so for a program type and a device. For example: `program` is a keyword and cannot
  name a device.

  logex reports a name 1 time if it refuses it for a `.`, for brackets or as a keyword. Then
  it reports nothing that names it. It also reports nothing that names what a broken line of
  a configuration file declares.

  A name that is declared 2 times, or that differs only in case, is not treated so. A use of
  the name finds the element that kept it. This is as on a declaration line of a `.ld` file.

  A program type is named only where a type goes. So an instance can have the same name as
  its type.

  ## Tasks

  A task has an interval, a single, or both. A timed task also has a priority.

  - The interval is 1 to 2147483647 ms. IEC reads an interval of 0 as no periodic
    scheduling, and logex refuses it.
  - For an instance that runs in every cycle, declare no task. A task with only a `single` has
    no interval.
  - The priority is 0 to 65535. 0 is the highest.
  - The single names a `bool` global, located or not. Its rising edge makes the task due.
  - logex reads the single where a global is wanted, as it reads the global of a connection.
    Its suggestions come from the `bool` globals only.

  logex gives a task with no priority an example line of the same kind. The example shows the
  single of the task, its interval, or both. Each is the value of the task, where a line can
  hold that value. The example also shows the watchdog of the task, if a line can hold it.

  Each example of a task uses the name of the task. It uses `t` if no line can declare that
  name, or if the name is longer than 4,096 bytes. A task with no interval, single or priority also gets an example of the continuous
  task, if the configuration declares none.

  The watchdog of a task is 1 to 2147483647 ms, the range of an interval. A task with none
  has 500 ms. So every task has a watchdog. A watchdog of 0 does not switch it off, and logex
  refuses it.

  A configuration declares 1 continuous task at most: the first in line order. logex refuses
  each later one. The continuous task takes no single, interval or priority. 1 message names
  all of these that it has. It runs each instance that has no timed task, also an instance
  with no task.

  ## Globals

  - The initial value of a global fits its type. A located global takes no initial value.
  - A location is `<device>.i.<address>` for an input point, or `<device>.q.<address>` for an
    output point. The device is a name.
  - The address is 1 or more whole numbers with no leading 0. The leftmost number is the
    highest level.
  - logex refuses a location that is written another way, and gives its only spelling.
  - 1 address holds 1 global. No 2 devices have names that differ only in case.
  - logex checks the location of a global that it refused for its name. That global takes no
    address.

  ## Program instances

  - A program instance names a program type that the configuration has. The name of the type
    is not a keyword.
  - If an instance names a task, the configuration declares that task.
  - A name with `.` parts in the place of a task gets only this reading: the name of a task
    has no `.`.

  ## Connections

  - A connection names a `var_input` or a `var_output` of an instance.
  - A `var_input` is connected 1 time, to a global or to a constant. The global has the type
    of the `var_input`, or a type that widens into it. The constant fits the type.
  - A `var_output` connects to a global that has its type, or a type that its type widens
    into. It never connects to an input point.
  - 1 connection at most drives a global.
  - Each `var_input` is connected. An instance that leaves some unconnected gets them all in
    1 message. The message names the first 100 and counts the others.

  A name with `.` parts where an instance or a global is wanted gets a message with its
  reading:

  - a location, which you write only after `at`
  - a member of an instance, because instances share a value only through a global
  - a member of something that is not an instance

  ## `var_external` tags

  A program type that an instance runs has these rules for its `var_external` tags:

  - Each `var_external` needs a global of the same name and type.
  - The program writes no input point through a `var_external`, because nothing drives an
    input point.

  logex checks each program type 1 time, at the line of its first instance. The message names
  the line of the declaration and the line of the first write, in the file of the type. If a
  connection names a `var_external`, the message says that the tag reaches its global itself.
  `Logex.Walk.writes/1` gives the tags that a program writes.

  A configuration runs at least 1 program instance.

  ## Warnings

  logex gives a warning for each of these:

  - A global that nothing uses. A `var_external` of an instance uses its global, and so does
    the single of a task.
  - An output point that something reads and nothing drives. It stays at 0. A write through a
    `var_external` drives it.
  - A task that runs no instance. For the continuous task, this is when each instance has a
    timed task.
  - 2 instances that write 1 global through a `var_external`.
  - An instance that writes, through a `var_external`, a global that a connection drives.

  Each of the last 2 warnings says what is true of its writers:

  - Each scan reads what the other writer wrote last, and the later write in a cycle stays.
  - For the connection of the instance itself, its copy out after the scan stays.
  - A global can hold the storage bit of an `ons`, `osr` or `osf`. Then the message says
    instead that the one-shot fires on the wrong scans, and names the instruction.

  ### Event tasks

  logex also gives a warning for each timer that a program instance under an event task runs.
  An event task has a single, with or without an interval. A timer in a block that a `cal`
  runs counts too, and the warning names it by its path. The warning is at the line of the
  instance. It cites the line of the instruction in its own text:

  - the line in the file of the program type
  - the line of the program, if logex read the program from no file
  - the line in the file of the block, for a block
  - the block by its name, for a block that logex read from no file, as in
    ``on line 5 of block `inner` ``

  logex reads the timers of each program type 1 time, for all its instances. It warns in the
  same way about each counter, after the timers, and about each one-shot, after the counters.
  The warning for a one-shot names the path of its storage bit, also for a one-shot in a
  block. It cites the instruction.

  What the warnings say:

  - A `ton` times across the runs of the task.
  - An `rto` adds the whole time between 2 runs in which its rung is true, as a `ton` does.
  - The delay of a `tof` ends only at a run of the task.
  - The pulse of a `tp` ends only at a run of the task. A `tp` starts only on an edge between
    2 runs.
  - A counter sees its rung only at the runs of the task.
  - A one-shot sees its rung only at the runs of the task. So it never sees a pulse between
    2 runs.
  - The pulse that an `osr` or `osf` sets stays on until the next run of the task.

  ### The warnings of program types

  A configuration holds its own warnings first, in line order. Then it holds each warning of
  each program type that its instances run. Each type appears 1 time, in the sequence in which the instances
  first name the types. The message names the type, as in ``program type `conveyor`: ...``.
  Its line and its `file` are those of the program.

  ## Arrays

  - A global can be an array of an elementary type, as in
    `var_global temps int[8] 1 2 3 4 5 6 7 8`. logex judges its sizes and its initial list as
    it judges those of a declaration line.
  - An array global can be located, as in `var_global temps real[8] at card.i.0`. Each element
    is a point at the next address, in the sequence of the elements.
  - The last field of the address counts up: `temps[0]` is at `card.i.0`, and `temps[7]` at
    `card.i.7`.
  - logex refuses a located array that overlaps another point, and the message names both.
  - A located array takes no initial list.
  - For an array of output points, logex warns about the elements that nothing drives, which
    stay at 0. The warning names at most 10 of them and counts the others.
  - A message about a location names an element as `temps[3]`.
  - A `var_external` array binds only to a global array of exactly its element type and the
    size of each dimension.
  - A connection names an array `var_input` or `var_output` whole. The other end is a global
    array of its sizes, whose elements widen as a value does.
  - A connection can also name 1 element by literal subscripts, `m1.temps[3]`, as a tag of
    the element type.
  - An array `var_input` is connected whole, or at every element. A constant fills only an
    element.

  The other end of a connection can be an element of a global array, as in
  `m2.speed speeds[1]`. logex reads or drives it as a global of the type of the elements, and
  it widens as a global does. 1 connection at most drives each element. A connection that
  drives the array whole drives all of them. logex judges the warnings about writers element
  by element.

  logex warns about a real initial value that a `var_global` line writes with more digits than
  its real keeps, at the line of the global. A line with a qualifier gets the warning too. It
  also warns about a real constant that a connection gives its member, as in
  `m1.sp 16777217.0`. It judges the constant in the real type of the member, at the line of
  the connection.

  ## Retained globals

  A global can be `retain` or `non_retain`, as in `var_global retain total_boxes dint 0`.
  `Logex.Runtime.restart/2` with `:warm` keeps a `retain` global. A located global takes no
  `retain`, but it can take `non_retain`.

  2 warnings are about retained values. Each is at the line of the connection. Each sees only a
  direct connection. logex does not see logic that reads a retained value and writes an output
  another way, or a write through a `var_external`.

  - A retained `var_output` that a connection wires straight to an output point, or to an
    element of an array of them:
    `` `m1.run` is retained and drives the output `motor_q`: after a warm start it is written in the first round ``.
    logex looks for this only if a program type retains something.
  - A retained global, or an element of one, that a `var_output` drives, where the program
    does not retain the `var_output`:
    `` `total` is retained but driven by `w1.count`, which is not: the first round writes over it ``.
    logex looks for this only if a global is retained.

  ## Numbers and names in a refusal

  A refusal quotes a number whole up to 10,000 characters. For a longer number, it quotes the
  first 24 characters and says how many characters the number has. This is as a compile quotes
  a long literal. It is so for each number that `check/1` quotes, such as these:

  - the initial value of a global
  - the size of an array
  - the interval, priority or watchdog of a task
  - the constant of a connection
  - the line of an element

  A value that is not a number is shown as `inspect/1` shows it, with its limits. Each long
  number in it is cut.

  Every refusal of this module quotes a value of the host in this way. This includes the
  refusals of `new!/1` for an argument that is no keyword list, and for an element with a line.
  It includes those of `compile/3` and `compile_file/1` for an argument that is not text, and
  those of `initial/1` and `watchdog/1`. For example, `new!/1` refuses
  `%Logex.Configuration.Global{line: 10 ** 1_000_000}` in 152 bytes and about 40,000
  reductions.

  A name or a location that is text is quoted whole, in backquotes, up to 4,096 bytes. A
  longer one is cut, and the message says how long it was. This is so in every diagnostic of a
  configuration and in every refusal. A line to copy gives the cut start, or the message gives
  no line.

  A text that is not UTF-8, or that holds a control character, is shown as `inspect/1` shows
  it, as in `<<97, 98, 255, 99>>`. A struct that writes itself out, such as a `Date`, is shown
  field by field if it holds a long number.

  ## Errors of the host

  Some errors cannot occur in the text of a configuration. These are errors of the host.
  `check/1` raises them as 1 `ArgumentError`, with each error on a line: the first 100, and
  then the number of the others. `Logex.Compiler.instructionize/3` also raises `ArgumentError`
  for a tree that no source can say. These are errors of the host:

  - A configuration whose name is not a name.
  - A configuration whose file is not a string or nil.
  - `programs` that is not a map of names to `%Logex.Program{}`, each under its own name. A
    function block type in the map is such an error.
  - A program whose name is not a name.
  - A program that `Logex.Program.edited_by_hand/1` refuses, because it was changed after it
    compiled.
  - A program whose `var_input` or `var_output` holds an instance, which no text declares.
    Each such tag gets a line, connected or not.
  - A field that is not a proper list of its element struct.
  - A configuration or an element that lacks a key of its struct, as `Map.delete/2` can make
    one.
  - A line that is not a positive integer or nil.
  - Lines that are not all nil, as from Elixir, and that do not rise in each list, 1 element a
    line, as in a file.
  - A name, a location, a type or a task that the lexer does not read as 1 name token.
  - A single of a task that is not nil or 1 name token.
  - A `continuous` of a task that is not true or false.
  - An interval, priority or watchdog of a task that is not an integer or nil.
  - A type of a global that is not an elementary type (`Logex.Declarations.table/0`). The only
    other type is an array of an elementary type, with a non-empty list of integers as sizes.
  - A qualifier of a global that is not `:retain`, `:non_retain` or nil.
  - An initial value of a global that is not a number, or is -0.0 for a real global that is no
    array.
  - An initial value of an array global that is not nil and not a list of numbers.
  - A connection whose instance is not a name, or with its member makes no 1 path.
  - A connection whose other end is not the name of a global or a number.

  A negative interval or priority is not an error of the host, because a line can say a
  negative number. It is a diagnostic, in the words of the file, as a number that is too large
  is.

  ## The size of a refusal

  A list of names that a diagnostic ends with appears 1 time, in the first diagnostic in line
  order that needs it. So the size of a refusal grows linearly with the configuration.

  logex looks for a suggestion only for the first 100 names that it cannot find. It looks
  among all the names that each can be.
  See [the cost of `compile/3`](`compile/3`). Only a configuration with errors pays this.
  """

  alias Logex.{Declarations, Diagnostic, FbType, Program, Tag, Walk}
  alias Logex.Configuration.{Connection, Global, Instance, Judge, Text}
  import Logex.Declarations, only: [is_elementary: 1]
  import Logex.Array, only: [is_array: 1]

  defstruct name: nil,
            file: nil,
            programs: %{},
            tasks: [],
            globals: [],
            instances: [],
            connections: [],
            warnings: []

  @typedoc """
  A configuration. `Logex.Configuration` describes each field. The fields are its name, the
  file that logex read it from and its program types by name. They are also its tasks,
  globals, instances, connections and warnings.
  """
  @type t :: %__MODULE__{
          name: String.t(),
          file: String.t() | nil,
          programs: %{String.t() => Program.t()},
          tasks: [Logex.Configuration.Task.t()],
          globals: [Global.t()],
          instances: [Instance.t()],
          connections: [Connection.t()],
          warnings: [Diagnostic.t()]
        }

  defmodule Task do
    # Published text: M2-6 and M4-2; docs/organisation.md §4.11 and Ed 2 §2.7.2; decisions 39
    # and 109 to 111.
    @moduledoc """
    A task: when it runs, its priority and its watchdog.

    - `name` is the name of the task.
    - `priority` is 0, the highest, to 65535.

    2 fields make the task due, in the order of IEC:

    - `single` is the name of a `bool` global. Its rising edge makes the task due. This is an
      event task.
    - `interval` is a time in ms. The task is due every `interval` ms from the start.

    A timed task has 1 of them or both, and a field that it does not have is nil. Its instances run 1 time in each cycle in
    which it is due, in the sequence of the `instances` of the configuration. With both, they run
    at most 1 time a cycle: on an edge, or periodically while the trigger is 0.
    `Logex.Runtime` gives the rules.

    - `watchdog` is the time in ms that a run can take, 1 to 2147483647, or nil for 500
      (`Logex.Configuration.watchdog/1`). `Logex.Runner` reads it, and `Logex.Runtime` does not.
    - `continuous` is true for the 1 continuous task of a configuration. That task takes no
      `single`, `interval` or `priority`. It runs each instance that has no timed task, also
      those with no task, after the due tasks, 1 time a cycle.

    The struct enforces only `name`. A timed task needs an interval or a single, and a
    priority. A continuous task needs none of them. `Logex.Configuration.check/1` checks this.
    """
    @enforce_keys [:name]
    defstruct [:name, :single, :interval, :priority, watchdog: nil, continuous: false, line: nil]

    @typedoc """
    A task. `Logex.Configuration.Task` describes its fields.
    """
    @type t :: %__MODULE__{
            name: String.t(),
            single: String.t() | nil,
            interval: pos_integer | nil,
            priority: 0..65_535 | nil,
            watchdog: pos_integer | nil,
            continuous: boolean,
            line: pos_integer | nil
          }
  end

  defmodule Global do
    # Published text: M5-13, M6-3 and RV-31; docs/organisation.md §4.13; decisions 268, 271,
    # 272, 304, 576 and 577.
    @moduledoc """
    A global of a configuration.

    - `name` is the name of the global.
    - `type` is an elementary type, a row of `Logex.Declarations.table/0`, such as `:bool`,
      `:uint`, `:word` or `:real`. It can also be an array of one, such as `{:array, :int, [8]}`.
    - `initial` is the initial value, or nil for the 0 of the type. For an array, it is a list of
      the values of the elements, in the sequence of the elements.
    - `at` is a location, such as `"panel.i.0"`, or nil.
    - `retain` is the qualifier of the line, as in a `%Logex.Tag{}`.

    A global at an `i` address is an input point, which the host sets. A global at a `q` address
    is an output point, which the host gets back after every cycle. A located array is a point
    for each element, at consecutive addresses from `at`. Each point has the name of its element,
    such as `temps[3]`.

    ## The qualifier

    `retain` is `:retain` for `var_global retain total_boxes dint 0`.
    `Logex.Runtime.restart/2` with `:warm` keeps such a global. It is `:non_retain` for
    `var_global non_retain count dint`, which states the default. It is nil for a line with no
    qualifier, and such a global is not retained. A located global takes no `:retain`.

    From Elixir, `new!/3` takes the qualifier as `Logex.Tag.new!/5` does, as an option with the
    word of the line. A struct that you build by hand holds the atom, as a tag does.

    ## What `new!/3` checks

    `new!/2` and `new!/3` judge the 1 global in full when they build it, as `Logex.Tag.new!/5`
    judges a tag. They judge its name, type, location, qualifier on a location and initial value.
    An initial value on a located global is included. They refuse the global with the lines that
    `Logex.Configuration.check/1` gives for the same struct built by hand. So every struct that
    they give is a valid `t()`.

    `check/1`, which `Logex.Configuration.new!/1` runs, judges what needs the other globals, a
    program or a device. Examples are 2 globals with 1 name, and a point that 2 globals take. It
    also judges a struct that you build by hand, and one that you change after `new!/3` gives it.
    """
    @enforce_keys [:name, :type]
    defstruct [:name, :type, initial: nil, at: nil, line: nil, retain: nil]

    # Published text: RV-30 to RV-33; decisions 296, 304, 555, 576, 577, 583, 588 and 610.
    @doc """
    Builds a global from Elixir, as a `var_global` line says it.

    - `new!("total_boxes", :dint, initial: 0, retain: true)` is
      `var_global retain total_boxes dint 0`.
    - `non_retain: true` is `var_global non_retain ...`.
    - `at: "panel.i.0"` is a location.
    - `false`, or no option, is a line with no qualifier.

    The `retain` field of the struct holds the atom: `:retain`, `:non_retain` or nil.

    ## The options

    `new!/3` reads the options first. The qualifier is an option, as for `Logex.Tag.new!/5`,
    and `new!/3` refuses it in the words of that function. Before it reads anything else, it
    refuses these with 1 `ArgumentError`, with a line for each:

    - options that are not a keyword list
    - an option with another name
    - a `retain:` or `non_retain:` that is not `true` or `false`
    - an option that is given 2 times
    - both `retain: true` and `non_retain: true`, because a line takes `retain` or
      `non_retain`, not both

    ## The global

    Then `new!/3` judges the global in full. It raises an `ArgumentError` with exactly the lines
    that `Logex.Configuration.check/1` gives for the same struct built by hand, joined by
    newlines, in its order. 1 internal function of logex gives the lines to both. The lines are
    of 2 kinds, as for `check/1`.

    ### What no `var_global` line can say

    These are errors of the host. `check/1` raises them, with a line for each, in this order:
    name, type, value, location.

    - A name that is not 1 name token, also an empty name and a name that is not text. For
      example, `new!("conveyor speed", :dint)` raises
      `` `"conveyor speed" cannot name a global: a name is a letter or `_`, then letters, digits or `_` ``.
    - A type that is not an elementary type. The only other type is an array of an elementary
      type, with a non-empty list of integers as sizes. For example,
      `new!("speed", :float, initial: 5)` raises
      ``global `speed` has type :float: a global is :bool, …``.
    - An initial value that is not a number. For example,
      `new!("fan_on", :bool, initial: true)` raises
      ``the initial value of global `fan_on` must be an integer, found true``. For a real, the
      message says `must be a number`.
    - For an array, an initial value that is not a list.
    - For an array, a list that holds something that is not a number, such as a nested list.
    - -0.0 for a real global that is no array. No real holds it, and no line gives it.
    - A location that is not 1 name token. For example, `new!("speed", :dint, at: 5)` raises
      ``global `speed` is at 5, which is not a location: …``.

    ### What a line can say

    With no error of the first kind, `new!/3` gives the lines of the diagnostics of `check/1`:

    - A name with `.` parts or brackets, or a keyword of a configuration file in any case, as in
      `` `task` is a keyword and cannot name a global ``.
    - `retain: true` on a located global.
    - Any initial value on a located global, of its type or not. For example,
      `new!("eye_1", :bool, initial: 1, at: "panel.i.0")` raises
      `` `eye_1` is an input point: its value comes from the input image, so it takes no initial value ``.
      This is so for an initial list of an array too.
    - A number outside the type. For example, `new!("trim", :sint, initial: 300)` raises
      `` `trim` is an sint: `300` is outside -128 to 127 ``. Each integer width and bit string has
      its range. A float in a type that holds integers is refused. A real value obeys the
      literal rules.
    - A bad dimension or size of an array, as in
      `` `g` is declared with a dimension of 0, `[0]`: … ``.
    - An initial list of another length, and each element that the type does not hold, named by
      its element, with a line for each. After 10 elements, a line gives the number of the others.
    - A location that is not in its only spelling, as in
      `` `panel.I.0` is not a location as written: … ``.
    - A location that is none, such as `panel.x.0`, or a device that a keyword names.

    A location that is not in its only spelling is the point that it names, for the value, the
    list and `retain`. So `new!("eye_1", :bool, initial: 1, at: "panel.I.0")` raises the line of
    the point and the line of the spelling. A location that is none names no point. Then logex
    judges a value beside it against the type.

    A name that is not text is shown as Elixir shows it, as in `:g cannot name a global: …`.

    A line quotes a number whole up to 10,000 characters. For a longer one, it quotes the first
    24 characters and says how many there are, as a compile quotes a long literal. For example,
    `new!("total_boxes", :dint, initial: 10 ** 100_000)` raises
    `` `total_boxes` is a dint: `100000000000000000000000…` (100001 characters) is outside -2147483648 to 2147483647 ``.
    `check/1` quotes every number that it gets in this way, also a long number in a value that it
    shows.

    For any arguments, `new!/3` returns a struct or raises an `ArgumentError`, and nothing else.
    `new!/2` judges the same, with no options.
    """
    @spec new!(String.t(), type) :: t
    @spec new!(String.t(), type,
            initial: number | [number] | nil,
            at: String.t() | nil,
            retain: boolean,
            non_retain: boolean
          ) :: t
    def new!(name, type, options \\ []),
      do: built!(options, %__MODULE__{name: name, type: type})

    # Decision 304: the options, read in clauses, every problem a line, as Logex.Tag's are.
    @qualifiers [:retain, :non_retain]
    @others [:initial, :at]

    defp built!(options, global) when is_list(options),
      do: options(options, options, global, %{}, [])

    defp built!(options, global), do: raise(ArgumentError, shape(options, global.name))

    defp options([], _all, global, seen, problems),
      do: chosen(seen, global, Enum.reverse(problems))

    defp options([{key, _value} | rest], all, global, seen, problems)
         when is_map_key(seen, key),
         do:
           options(rest, all, global, seen, [
             "#{quoted("#{key}:")} is given twice for #{label(global.name)}" | problems
           ])

    defp options([{key, value} | rest], all, global, seen, problems)
         when key in @qualifiers and is_boolean(value),
         do: options(rest, all, global, Map.put(seen, key, value), problems)

    defp options([{key, value} | rest], all, global, seen, problems) when key in @qualifiers,
      do:
        options(rest, all, global, Map.put(seen, key, value), [
          "#{quoted("#{key}:")} for #{label(global.name)} takes true or false, found #{Logex.Lexer.inspected(value)}"
          | problems
        ])

    defp options([{key, value} | rest], all, global, seen, problems) when key in @others,
      do: options(rest, all, global, Map.put(seen, key, value), problems)

    defp options([{key, value} | rest], all, global, seen, problems) when is_atom(key),
      do:
        options(rest, all, global, Map.put(seen, key, value), [
          "unknown option #{Logex.Lexer.inspected(key)} for #{label(global.name)}: " <>
            "Logex.Configuration.Global.new!/3 takes `initial:`, `at:`, `retain:` and " <>
            "`non_retain:`"
          | problems
        ])

    defp options(_improper, all, global, _seen, _problems),
      do: raise(ArgumentError, shape(all, global.name))

    # Every problem a line of the one message, both `true` the last of them.
    defp chosen(%{retain: true, non_retain: true}, global, problems),
      do:
        raise(
          ArgumentError,
          Declarations.told(
            problems ++
              [
                "#{label(global.name)} takes `retain: true` or `non_retain: true`, not both, " <>
                  "as a `var_global` line takes `retain` or `non_retain`, not both"
              ]
          )
        )

    defp chosen(_seen, _global, [_ | _] = problems),
      do: raise(ArgumentError, Declarations.told(problems))

    defp chosen(seen, global, []),
      do:
        held!(%{
          global
          | initial: Map.get(seen, :initial),
            at: Map.get(seen, :at),
            retain: qualifier(seen)
        })

    # Decisions 555 (RV-30), 576 and 577 (RV-31): the one global judged whole at once, by
    # the lines check/1 gives of it, from the one judge check/1 reads.
    defp held!(global), do: held!(Logex.Configuration.Judge.refused(global), global)

    defp held!([], global), do: global
    defp held!(lines, _global), do: raise(ArgumentError, Enum.join(lines, "\n"))

    defp qualifier(%{retain: true}), do: :retain
    defp qualifier(%{non_retain: true}), do: :non_retain
    defp qualifier(_seen), do: nil

    defp shape(options, name),
      do:
        "the options of #{label(name)} are a keyword list of `initial:`, `at:`, " <>
          "`retain: true` or `non_retain: true`, found #{Logex.Lexer.inspected(options)}"

    defp label(name), do: Logex.Lexer.quoted_text(name)

    # RV-33's review (F2): a word a message writes in backquotes itself, through the cut
    # (decision 613, `Logex.Lexer.quoted/1`).
    defp quoted(word), do: Logex.Lexer.quoted(word)

    @typedoc "A global's type: an elementary type, or an array of one."
    @type type ::
            Logex.Declarations.elementary()
            | {:array, Logex.Declarations.elementary(), [pos_integer, ...]}

    @typedoc """
    A global. `Logex.Configuration.Global` describes its fields.
    """
    @type t :: %__MODULE__{
            name: String.t(),
            type: type,
            initial: number | [number] | nil,
            at: String.t() | nil,
            line: pos_integer | nil,
            retain: :retain | :non_retain | nil
          }
  end

  defmodule Instance do
    @moduledoc """
    A program instance of a configuration.

    - `name` is the name of the instance.
    - `type` is the name of the program that it is an instance of.
    - `task` is the name of the task that runs it, or nil for none. An instance with no task runs
      1 time in every cycle, after every due task.
    """
    @enforce_keys [:name, :type]
    defstruct [:name, :type, task: nil, line: nil]

    @typedoc """
    A program instance. `Logex.Configuration.Instance` describes its fields.
    """
    @type t :: %__MODULE__{
            name: String.t(),
            type: String.t(),
            task: String.t() | nil,
            line: pos_integer | nil
          }
  end

  defmodule Connection do
    @moduledoc """
    A connection between a tag of a program instance and a global or a constant.

    - `instance` is the name of the program instance.
    - `member` is a `var_input` or `var_output` of that instance, or an element of an array one,
      such as `o[1]`.
    - `to` is the other end. It is the name of a global, or an element of a global array, such as
      `speeds[1]`. For a `var_input`, it can also be a constant, which is a number.

    A connection holds no direction. The section of the member gives it. logex copies a
    `var_input` in from the other end before each scan of the instance. It copies a `var_output`
    out to it after each scan.
    """
    @enforce_keys [:instance, :member, :to]
    defstruct [:instance, :member, :to, line: nil]

    @typedoc """
    A connection. `Logex.Configuration.Connection` describes its fields.
    """
    @type t :: %__MODULE__{
            instance: String.t(),
            member: String.t(),
            to: String.t() | number,
            line: pos_integer | nil
          }
  end

  defmodule Judge do
    @moduledoc false
    # Decisions 576 and 577 (RV-31), growing decision 555's judge of a global's initial
    # value (RV-30): the one judge of a global, internal, which
    # `Logex.Configuration.check/1` and `Logex.Configuration.Global.new!/3` both read, so
    # that one global is refused in the same lines wherever it is met and every struct
    # `new!/3` gives is a `Global.t()`. Every rule of the one global is here, its name, its
    # type, its initial value, its location and its qualifier; what takes the other
    # globals, a program or a device to judge stays check/1's: two globals of one name or
    # of names that differ only in case, a point two globals take, two devices whose names
    # differ only in case, and what a task, an instance or a connection says of a global.
    # Two kinds of line, as check/1 has them:
    #
    # - `said/1`, what no `var_global` line can say, the host's mistake, which check/1
    #   raises: a name or a location that is not one name token to the lexer; a type that
    #   is no elementary type, nor an array of one whose sizes are a non-empty list of
    #   integers; an initial value that is no number, an array's that is no list of
    #   numbers, and -0.0 in a real; and a qualifier no line gives;
    # - `diagnosed/1`, what a line can say and is refused, which check/1 gives as
    #   diagnostics at the global's line: a name with `.` parts or brackets, or a
    #   configuration file's keyword (`unnamed/2`, which names a task's and an instance's
    #   too); `retain` on a located global; an initial value on a located global, or one
    #   its type does not hold, by the literal rules (`Logex.Declarations`); an array's
    #   dimensions, sizes and initial list (`array/1`); and a location not written in its
    #   one spelling, or on a device a keyword names (`placed/1`). In that order, which is
    #   check/1's for a global alone: the names first, then the globals, then the points.
    #
    # `refused/1` is `new!/3`'s: the host's lines, or with none of those the diagnosed
    # ones, as check/1 raises the host's mistakes alone. `said/1` and `refused/1` take a
    # `%Logex.Configuration.Global{}` whose every field may be anything, and are total:
    # whatever the name, the type, the value and the location are, they give their lines
    # and raise nothing (RV-30's review, F1; the walk over names, types, values and
    # locations in `configuration_test.exs` holds it). `diagnosed/1` reads a global
    # `said/1` gives no line of, as check/1 reads only those.
    alias Logex.Configuration.Global
    alias Logex.Declarations
    import Logex.Declarations, only: [is_elementary: 1]
    import Logex.Array, only: [is_array: 1]

    @reals Logex.Declarations.reals()

    # Decision 300 (the maintainer, 2026-10-29), widening decision 298: no word of a
    # configuration file's lines names a device, in any case, so a device's name is looked
    # up among them only where its first two letters, each in either case, and its length
    # are one of theirs, which a guard reads; since the review of M6-4 two letters, where
    # one took `drive` for `dword`'s shape and lowercased it to look it up.
    @device_keywords Map.new(Logex.Configuration.Text.keywords(), &{&1, true})
    @keyword_shapes Map.new(
                      for(
                        word <- Logex.Configuration.Text.keywords(),
                        <<a::binary-size(1), b::binary-size(1), _::binary>> = word,
                        first <- Enum.uniq([a, String.upcase(a)]),
                        second <- Enum.uniq([b, String.upcase(b)]),
                        do: {{first <> second, byte_size(word)}, true}
                      )
                    )

    def refused(%Global{} = global), do: refused(said(global), global)

    defp refused([], global), do: diagnosed(global)
    defp refused(said, _global), do: said

    # What no configuration text can say of the global, each such field left out of every
    # diagnostic check/1 gives.
    def said(%Global{} = global),
      do:
        of_word(word?(global.name), fn -> cannot_name(global) end) ++
          type_said(global) ++
          value_said(global) ++ at_said(global) ++ retain_said(global)

    # What a line can say of the global and is refused, in check/1's order for a global
    # alone: its name, then the global's own rules, then its location.
    def diagnosed(%Global{name: name, at: at} = global),
      do: List.wrap(unnamed(name, :global)) ++ lines(global) ++ place_lines(word?(at), at)

    defp place_lines(false, _at), do: []
    defp place_lines(true, at), do: placed_lines(placed(at))

    defp placed_lines({:refused, message}), do: [message]
    defp placed_lines({:ok, _address}), do: []

    # What the lexer reads as one name token, a name or a name with `.` parts: every name
    # a configuration's line holds is one.
    def word?(word) when is_binary(word), do: one_word(Logex.Lexer.tokenize(word), word)
    def word?(_word), do: false

    defp one_word({:ok, [{:name, _, word}], _}, word), do: true
    defp one_word(_lexed, _word), do: false

    # The message made only where it is told, so that a configuration that says each of
    # them builds none of its text (RV-32's review: a name quoted through the cut is
    # looked at, which a refusal pays and a check that succeeds does not).
    defp of_word(true, _message), do: []
    defp of_word(false, message), do: [message.()]

    # An element of the configuration's whose name no line can say: a task's, a global's
    # or a program instance's.
    def cannot_name(element),
      do: "#{Logex.Lexer.inspected(element.name)} cannot name a #{kind(element)}: " <> rule()

    defp kind(%Logex.Configuration.Task{}), do: "task"
    defp kind(%Global{}), do: "global"
    defp kind(%Logex.Configuration.Instance{}), do: "program instance"

    def rule, do: "a name is a letter or `_`, then letters, digits or `_`"

    # One namespace for tasks, globals and program instances: a name with `.` parts, which
    # a line can hold, or a configuration file's keyword, in any case, names nothing in
    # one, told so where its element is declared (check/1's namespace, §4.8).
    # M5-11: brackets are kept for an element's subscripts, `m1.temps[3]`, as in a program.
    def unnamed(name, kind),
      do: refusal(String.contains?(name, [".", "["]), reserved?(name), name, kind)

    defp refusal(true, _reserved, name, kind)
         when binary_part(name, byte_size(name) - 1, 1) == "]",
         do:
           "#{label(name)} cannot name #{a(kind)}: brackets are kept for an element's subscripts, " <>
             "as in `m1.temps[3]`"

    defp refusal(true, _reserved, name, kind),
      do:
        "#{label(name)} cannot name #{a(kind)}: `.` is kept for a path, as in `m1.start`, and a " <>
          "location, as in `panel.i.0`"

    defp refusal(false, true, name, kind),
      do: "#{label(name)} is a keyword and cannot name #{a(kind)}"

    defp refusal(false, false, _name, _kind), do: nil

    # A configuration file's keyword, in any case, which names nothing in one (§4.8).
    def reserved?(word), do: String.downcase(word) in Logex.Configuration.Text.keywords()

    def a(:task), do: "a task"
    def a(:global), do: "a global"
    def a(:instance), do: "an instance"

    # A global's type: an elementary type, or since M5-11 (decision 151) an array of one,
    # its sizes any integers a line can say, which check/1 judges as a declaration's, a
    # line's diagnostic.
    def type_said(%Global{type: type}) when is_elementary(type), do: []

    def type_said(%Global{type: {:array, type, [_ | _] = dims}} = global)
        when is_elementary(type),
        do: sizes_said(sized?(dims), global)

    def type_said(global), do: sizes_said(false, global)

    defp sizes_said(true, _global), do: []

    defp sizes_said(false, %Global{name: name, type: type}),
      do: [
        "global #{label(name)} has type #{Logex.Lexer.inspected(type)}: a global is " <>
          Declarations.either(&Logex.Lexer.inspected/1) <>
          ", or an array of one of them, as in `{:array, :int, [8]}`, its sizes a list of " <>
          "one integer a dimension"
      ]

    # Sizes a line can say: a list of integers, an improper one not.
    def sized?(dims), do: Enum.all?(proper_or_not(dims), &is_integer/1)

    defp proper_or_not(list), do: proper_elements(list, [])

    defp proper_elements([], acc), do: acc
    defp proper_elements([element | rest], acc), do: proper_elements(rest, [element | acc])
    defp proper_elements(_improper, _acc), do: [:improper]

    def value_said(%Global{initial: nil}), do: []

    # M5-11 (decision 151): an array global's initial value is a list of its elements'
    # values, each an integer, or a real's a number, whose length and each value check/1
    # judges.
    def value_said(%Global{type: {:array, _type, _dims}, initial: initial} = global)
        when is_list(initial),
        do: array_said(numbers?(initial), global)

    def value_said(%Global{name: name, type: {:array, _type, _dims}, initial: initial}),
      do: [
        "the initial value of global #{label(name)}, an array, must be a list of its " <>
          "elements' values, found #{Logex.Lexer.inspected(initial)}"
      ]

    def value_said(%Global{initial: initial}) when is_integer(initial),
      do: []

    # The review after Milestone 6 (a5-data-model-8): -0.0, which no line gives, a line's
    # `-0.0` being read as 0.0, and which no real holds (decision 150), as a tag's is, an
    # array's element told by `Logex.Declarations.array_misfits/3`.
    def value_said(%Global{name: name, type: type, initial: initial})
        when type in @reals and initial === -0.0,
        do: [minus_zero(name)]

    # M5-10: a real global's initial value may be a float, as its line's real literal is;
    # and since decision 237 any global's, which a line can say, `var_global g dint 1.5`,
    # so that a float is judged by the literal rules, "`g` is a dint: `1.5` is a real, and
    # a dint holds only integers", where until then check/1 raised it as the host's.
    def value_said(%Global{initial: initial}) when is_float(initial), do: []

    def value_said(%Global{name: name, type: type, initial: initial}) when type in @reals,
      do: [
        "the initial value of global #{label(name)} must be a number, found #{Logex.Lexer.inspected(initial)}"
      ]

    def value_said(%Global{name: name, initial: initial}),
      do: [
        "the initial value of global #{label(name)} must be an integer, found #{Logex.Lexer.inspected(initial)}"
      ]

    def minus_zero(name),
      do:
        "the initial value of global #{label(name)} is -0.0, which no real holds and no line " <>
          "gives, a line's `-0.0` being 0.0: give 0.0"

    defp array_said(true, _global), do: []

    # Decision 237: an element's value is a number, a float in an integer array judged by
    # the literal rules, as a line can say one.
    defp array_said(false, %Global{name: name, type: {:array, type, _dims}, initial: initial}),
      do: [
        "the initial value of global #{label(name)}, an array#{of(type)}, " <>
          "must be a list of its elements' values, each a number, found " <>
          Logex.Lexer.inspected(initial)
      ]

    # RV-30's review (F1): an array whose elements' type is none, `{:array, :ton, [2]}`,
    # which check/1 refuses for its type, is told as an array, no word being its
    # elements', where the word looked up raised a `FunctionClauseError` out of check/1,
    # new!/1 and new!/3.
    defp of(type) when is_elementary(type), do: " of #{Declarations.word(type)}s"
    defp of(_none), do: ""

    # A proper list of numbers: an improper one, or one that holds anything else, is not.
    defp numbers?([]), do: true
    defp numbers?([element | rest]) when is_number(element), do: numbers?(rest)
    defp numbers?(_other), do: false

    # A location that the lexer does not read as one name token, which no line can say.
    defp at_said(%Global{at: nil}), do: []

    defp at_said(%Global{at: at} = global),
      do: of_word(word?(at), fn -> not_a_location(global) end)

    defp not_a_location(global),
      do:
        "global #{label(global.name)} is at #{label(global.at)}, which is not a location: " <>
          "a location is a device, `i` for an input or `q` for an output, then an " <>
          "address, as in `panel.i.0` or `panel.q.3`"

    # M6-3 (decision 267): a line's qualifier, or none.
    defp retain_said(%Global{retain: retain}) when retain in [nil, :retain, :non_retain],
      do: []

    defp retain_said(%Global{name: name, retain: retain}),
      do: [
        "unknown qualifier #{Logex.Lexer.inspected(retain)} on global #{label(name)}: logex has :retain " <>
          "and :non_retain, or nil for none"
      ]

    # The global's own rules, a line each, which check/1 gives at its line. M6-3 (decision
    # 272): a located global takes no `retain`, so no output comes back on from a kept
    # value, and an input point is read again at every start.
    def lines(%Global{retain: :retain, at: at} = global) when at != nil,
      do: retained_point(point(at), global) ++ lines(%{global | retain: nil})

    def lines(%Global{type: type} = global) when is_elementary(type),
      do: initial(global, point(global.at))

    # M5-11 (decision 151): an array global meets every rule a declared array meets, its
    # dimensions, sizes and initial list. Since M5-13 (decision 156) it may be located,
    # each element a point at consecutive addresses, and then takes no initial list, as a
    # located global takes no initial value.
    def lines(%Global{at: nil, type: type} = global) when is_array(type), do: array(global)

    def lines(%Global{type: type} = global) when is_array(type),
      do: located_array(point(global.at), global)

    def lines(%Global{}), do: []

    defp located_array(_location, %Global{initial: nil} = global), do: array(global)

    # Its sizes judged as an unlocated array's; its list not, since it takes none, and told
    # so only where its sizes give it a range.
    defp located_array(location, %Global{} = global),
      do: listed_located(array(%{global | initial: nil}), location, global)

    defp listed_located([], location, %Global{name: name} = global),
      do: ["#{label(name)} is #{a_point(location, global)}: " <> no_list(location)]

    defp listed_located(misfits, _location, _global), do: misfits

    defp no_list({:ok, {_device, "i", _fields}}),
      do: "their values come from the input image, so it takes no initial list"

    defp no_list({:ok, {_device, "q", _fields}}),
      do: "it takes no initial list, and each element is 0 until its driver writes it"

    defp no_list(:error), do: "a located array takes no initial list"

    # M5-13: how a message names a located global, a point or an array of points with the
    # range its elements occupy, `an array of input points, `card.i.0` to `card.i.7``.
    def a_point({:ok, {_device, "i", _fields}}, %Global{type: type}) when not is_array(type),
      do: "an input point"

    def a_point({:ok, {_device, "q", _fields}}, %Global{type: type}) when not is_array(type),
      do: "an output point"

    # The range from the first element's address and the count, never the points one by
    # one, and none for an array of no element, where its sizes are refused: the review
    # after Milestone 6 (b6-configuration-2) found an array refused for its size of
    # millions listed point by point for this, and a dimension of 0 raising.
    def a_point({:ok, {device, io, fields}}, %Global{type: {:array, _type, dims}}),
      do: ranged_point(Enum.product(dims), {device, io, fields})

    def a_point(:error, _global), do: "located"

    defp ranged_point(count, {device, io, fields}) when count > 0 do
      {first, [last]} = Enum.split(fields, -1)

      "an array of #{direction_word(io)} points, #{quoted(spelling({device, io, fields}))} to " <>
        "#{quoted(spelling({device, io, first ++ [last + count - 1]}))}"
    end

    defp ranged_point(_none, {_device, io, _fields}),
      do: "an array of #{direction_word(io)} points"

    defp retained_point(location, %Global{name: name} = global),
      do: [
        "#{label(name)} is #{a_point(location, global)}, and a located global takes no `retain`: " <>
          "an input point is read again at every start, and an output point starts at 0 " <>
          "until logic writes it"
      ]

    defp direction_word("i"), do: "input"
    defp direction_word("q"), do: "output"

    # A located global takes no initial value: an input point's value is the host's, and
    # an output point starts at 0, the safe value, until the instance that drives it first
    # scans; so any initial value on one is refused, in these words, at its line, from
    # check/1 and since decision 576 from `new!/3` alike.
    defp initial(%Global{initial: nil}, _location), do: []

    # A value the host's check refused already, any but a number (decision 237: a float in
    # a global of an integer type is judged by the literal rules, as a line can say it).
    defp initial(%Global{initial: v}, _location) when not is_number(v), do: []

    defp initial(%Global{name: name}, {:ok, {_device, "i", _address}}),
      do: [
        "#{label(name)} is an input point: its value comes from the input image, so it takes no " <>
          "initial value"
      ]

    defp initial(%Global{name: name}, {:ok, {_device, "q", _address}}),
      do: [
        "#{label(name)} is an output point: it takes no initial value, and is 0 until its " <>
          "driver writes it"
      ]

    # Since M5-10 by the literal rules, as a declaration's initial value (decision 147): a
    # real one is no integer type's, and an integer one a real's only exactly. So is one
    # beside a location that is none, `panel.x.0`, which names no point (decision 588).
    defp initial(global, :error), do: unheld(global)

    # A number a global of an elementary type does not hold: since M5-10 by the literal
    # rules, as a declaration's initial value (decision 147), a real one no integer
    # type's, and an integer one a real's only exactly.
    defp unheld(%Global{type: type, initial: v} = global)
         when is_elementary(type) and is_number(v),
         do: fit(Declarations.holds?(type, v), global)

    defp unheld(%Global{}), do: []

    # Every rule a declared array meets, its dimensions, sizes and initial list, as
    # messages (decision 151).
    def array(%Global{name: name, type: type, initial: initial}),
      do: Declarations.array_misfits(name, type, initial)

    defp fit(true, _global), do: []

    # RV-30's review (F1): the name through label/1, as every other line names it.
    defp fit(false, %Global{name: name, type: type, initial: v}),
      do: ["#{label(name)} is #{Declarations.a_type(type)}: " <> misfit(type, v)]

    # Decision 583 (RV-31): a number quoted through the one cut a compile makes, a long
    # one's first characters and how many it has (`Logex.Lexer.quoted_number/1`).
    defp misfit(type, v) when is_float(v) or type in @reals,
      do: Declarations.literal_misfit(type, v, Logex.Lexer.quoted_number(v))

    defp misfit(type, v), do: Declarations.initial_misfit(type, Logex.Lexer.quoted_number(v))

    # `Logex.Configuration.location/1`'s rule: a location's parts, `{:ok, {device, "i" |
    # "q", address}}`, or `:error`.
    def location(at), do: located_word(word?(at), at)

    # The point a global's own rules read, `:error` for none. RV-31's review (F1), taken
    # by decision 588: a location not in its one spelling,
    # `panel.I.0` or `panel.i.00`, is the point it names, `panel.i.0`, for the global's
    # value, list and `retain`, so that one call is told the point's line beside the
    # spelling's, the one refusal decision 576 asks for, where read as no point it was told
    # the point's line only once the spelling was mended. Where a point is routed, a
    # runner's, an edit's or a connection's, `location/1` reads it, and a location not as
    # written is none, `check/1` refusing it at its line.
    defp point(at), do: pointed(word?(at), at)

    defp pointed(true, at), do: named_point(spelled(at))
    defp pointed(false, _at), do: :error

    defp named_point({:respell, address}), do: {:ok, address}
    defp named_point(named), do: named

    defp located_word(true, at), do: one_spelling(spelled(at))
    defp located_word(false, _at), do: :error

    defp one_spelling({:ok, address}), do: {:ok, address}
    defp one_spelling(_other), do: :error

    # A location as check/1 places it: `{:ok, address}`, or `{:refused, message}` where it
    # is no location, is not written in its one spelling, or is on a device a keyword
    # names (decision 300), a global's own name refused or not. `at` is one name token.
    def placed(at), do: place(spelled(at), at)

    defp place(:error, at),
      do:
        {:refused,
         "#{label(at)} is not a location: a location is a device, `i` or `q`, and an address, " <>
           "as in `panel.i.0`"}

    defp place({:respell, address}, at),
      do:
        {:refused,
         "#{label(at)} is not a location as written: a location's `i` or `q` is lowercase and " <>
           "its address has no leading zero, so it is written #{quoted(spelling(address))}"}

    defp place({:ok, {device, _io, _fields}} = spelled, _at)
         when byte_size(device) > 1 and
                is_map_key(@keyword_shapes, {binary_part(device, 0, 2), byte_size(device)}),
         do: device_word(is_map_key(@device_keywords, String.downcase(device)), spelled)

    defp place(spelled, _at), do: spelled

    defp device_word(true, {:ok, {device, _io, _fields}}),
      do: {:refused, "#{label(device)} is a keyword and cannot name a device"}

    defp device_word(false, spelled), do: spelled

    # A location's parts, read so that one written another way than its one spelling is
    # told that spelling: `{:ok, address}` as written, `{:respell, address}` with `I` or
    # `Q` for `i` or `q`, or a field with a leading zero, and `:error` for no location.
    # `at` is one name token, so its first part is a name and its others names or digits.
    # The `.ld` compiler reads the same shape in a rung, to name a location there, and a
    # test pins the two readings as one shape.
    def spelled(at), do: spelled_parts(String.split(at, "."), at)

    defp spelled_parts([device, io | fields], at)
         when io in ["i", "q", "I", "Q"] and fields != [],
         do: numbered(Enum.all?(fields, &digits?/1), {device, String.downcase(io), fields}, at)

    defp spelled_parts(_parts, _at), do: :error

    defp numbered(false, _parts, _at), do: :error

    defp numbered(true, {device, io, fields}, at) do
      address = {device, io, Enum.map(fields, &String.to_integer/1)}
      as_written(spelling(address) == at, address)
    end

    defp as_written(true, address), do: {:ok, address}
    defp as_written(false, address), do: {:respell, address}

    defp digits?(field), do: String.match?(field, ~r/\A[0-9]+\z/)

    # A location in its one spelling.
    def spelling({device, io, fields}),
      do: Enum.join([device, io | Enum.map(fields, &Integer.to_string/1)], ".")

    defp label(name), do: Logex.Lexer.quoted_text(name)

    # RV-33's review (F2): a word a message writes in backquotes itself, through the cut
    # (decision 613, `Logex.Lexer.quoted/1`).
    defp quoted(word), do: Logex.Lexer.quoted(word)
  end

  @fields [:name, :programs, :tasks, :globals, :instances, :connections]

  # Decision 613: the longest text a refusal quotes whole, `Logex.Lexer.quoted_text/1`'s.
  @longest_text Logex.Lexer.longest_text()
  @interval 1..2_147_483_647
  @priority 0..65_535
  @parts [:tasks, :globals, :instances, :connections]
  # M5-10: the reals, whose globals take a float initial value too.
  @reals Logex.Declarations.reals()
  @elements [Logex.Configuration.Task, Global, Instance, Connection]
  @lines ": a configuration's lines are all nil, as from Elixir, or rise in each list, " <>
           "one element a line"

  # Published text: decisions 36, 583 to 586 and 610.
  @doc """
  Builds a configuration from Elixir.

  The keys of the keyword list are these:

  - `name:`, which is necessary.
  - `programs:`, a list of `%Logex.Program{}`.
  - `tasks:`, `globals:`, `instances:` and `connections:`. The value of each is a list of its
    element struct, with no `line`.

  All keys but `name:` are optional.

  `new!/1` checks the configuration with the rules of `check/1`. It returns the configuration,
  with its warnings in `warnings`, or it raises 1 `ArgumentError` with each problem on a line.
  It lists the first 100 problems, and then the number of the others. The problems come in this
  sequence:

  1. The problems of the call itself.
  2. The errors of the host that `check/1` raises.
  3. The diagnostics of `check/1`, formatted.

  logex gives the diagnostics for the configuration with each wrong field left out. It never
  reads a wrong field as another value. So a diagnostic can follow from an error: a
  `var_input` whose only connection has a bad instance or member is also not connected.
  """
  @spec new!(keyword) :: t
  def new!(fields) when is_list(fields), do: built(keyword?(fields), fields)

  def new!(other), do: raise(ArgumentError, takes(other))

  defp takes(other),
    do:
      "Logex.Configuration.new!/1 takes a keyword list of " <>
        "name:, programs:, tasks:, globals:, instances: and connections:, got: #{Logex.Lexer.inspected(other)}"

  defp keyword?([]), do: true
  defp keyword?([{key, _} | rest]) when is_atom(key), do: keyword?(rest)
  defp keyword?(_not_keyword), do: false

  defp built(false, fields), do: raise(ArgumentError, takes(fields))

  defp built(true, fields) do
    given = Map.new(fields)
    {programs, problems} = programs_from(Map.get(given, :programs, []))

    {[tasks, globals, instances, connections], lined} =
      Enum.map_reduce(@parts, [], fn part, lined -> unlined(Map.get(given, part, []), lined) end)

    config = %__MODULE__{
      name: Map.get(given, :name),
      programs: programs,
      tasks: tasks,
      globals: globals,
      instances: instances,
      connections: connections
    }

    {mistakes, diagnostics, warnings} = problems(config, [], MapSet.new())

    raised(
      fields(fields) ++
        problems ++
        Enum.reverse(lined) ++ mistakes ++ Enum.map(finished(diagnostics), &Diagnostic.format/1),
      %{config | warnings: warnings}
    )
    |> programs_told()
  end

  # Decision 638 (RV-34): a configuration holds, after its own warnings, every warning of
  # each program type its instances run, in the order they first name the types, each as
  # its program holds it, its `file` kept, and its message naming its program type,
  # "program type `conveyor`: `belt` already has an `ote` on line 4: ..."; the program
  # keeps its own as it was. Each door gives it: `new!/1`, `compile/3` and
  # `compile_file/1`.
  defp with_programs({:ok, config}), do: {:ok, programs_told(config)}
  defp with_programs(refused), do: refused

  defp programs_told(%__MODULE__{instances: instances, programs: programs} = config),
    do: %{
      config
      | warnings:
          config.warnings ++
            for(
              type <- Enum.uniq(for(%Instance{type: type} <- instances, do: type)),
              %Program{warnings: warnings} <- [Map.get(programs, type)],
              warning <- warnings,
              do: %{warning | message: "program type #{quoted(type)}: " <> warning.message}
            )
    }

  # An element from Elixir has no line: a line is where a configuration file declares it,
  # and every message that cites one relies on that. One that brings a line is refused,
  # and checked without it, so the one mistake is one message, and the lines check/1 then
  # sees are all nil. A list that is not a proper one is left whole, for check/1 to refuse.
  defp unlined(list, lined),
    do:
      unlined_list(
        proper(list, &unline/2, {[], lined}, fn _tail, {_items, lined} -> {:improper, lined} end),
        list
      )

  defp unlined_list({:improper, lined}, list), do: {list, lined}
  defp unlined_list({items, lined}, _list), do: {Enum.reverse(items), lined}

  defp unline(%module{} = item, acc) when module in @elements,
    do: unline_whole(whole?(item), item, acc)

  defp unline(item, {items, lined}), do: {[item | items], lined}

  defp unline_whole(true, %{line: line} = item, {items, lined}) when line != nil,
    do:
      {[%{item | line: nil} | items],
       ["#{describe(item)} from Elixir has no line, got: #{Logex.Lexer.inspected(line)}" | lined]}

  defp unline_whole(_whole, item, {items, lined}), do: {[item | items], lined}

  defp raised([], config), do: config
  defp raised(problems, _config), do: raise(ArgumentError, Declarations.told(problems))

  # Each field once, and none but the six.
  defp fields(fields) do
    keys = Keyword.keys(fields)

    for(key <- Enum.uniq(keys), key not in @fields, do: unknown_field(key)) ++
      for key <- Enum.uniq(keys -- Enum.uniq(keys)), do: "#{key}: is given twice"
  end

  defp unknown_field(key),
    do:
      "#{Logex.Lexer.inspected(key)} is not a field of a configuration: its fields are " <>
        "name:, programs:, tasks:, globals:, instances: and connections:"

  # The programs, given as a list, keyed by name: a program is named once, and an unnamed
  # one cannot be, since an instance names its type.
  defp programs_from(%Program{name: name} = program) do
    {programs, problems} = programs_from([program])

    {programs,
     [
       "programs: is a list of %Logex.Program{}, as in programs: [motor], " <>
         "got the one program #{label(name)}"
       | problems
     ]}
  end

  defp programs_from(list) do
    {programs, problems} = proper(list, &program_from/2, {%{}, []}, &programs_not_a_list/2)
    {programs, Enum.reverse(problems)}
  end

  defp programs_not_a_list(list, {programs, problems}),
    do:
      {programs,
       [
         "programs: must be a list of %Logex.Program{} from Logex.compile/2, " <>
           "got: #{Logex.Lexer.inspected(list)}"
         | problems
       ]}

  defp program_from(%Program{name: name} = program, {programs, problems}) when is_binary(name),
    do: program_named(Map.has_key?(programs, name), program, {programs, problems})

  # A function block type is kept under its name for check/1 to refuse, so that an
  # instance naming it is not refused again as naming no program: one mistake, one message.
  defp program_from(%FbType{name: name} = type, {programs, problems}) when is_binary(name),
    do: program_named(Map.has_key?(programs, name), type, {programs, problems})

  defp program_from(%Program{name: nil}, {programs, problems}),
    do:
      {programs,
       [
         "a program in a configuration needs a name, as Logex.compile/2 gives it: " <>
           "an instance names its program by it"
         | problems
       ]}

  defp program_from(other, {programs, problems}),
    do:
      {programs,
       [
         "programs: #{Logex.Lexer.inspected(other)} is not a %Logex.Program{} from Logex.compile/2"
         | problems
       ]}

  defp program_named(false, %{name: name} = program, {programs, problems}),
    do: {Map.put(programs, name, program), problems}

  defp program_named(true, %{name: name}, {programs, problems}),
    do:
      {programs,
       ["two programs are named #{quoted(name)}: a configuration has one of each" | problems]}

  # A list walked to its end, a proper one element by element, and anything else, an
  # improper tail included, handed to `other` once: a host's list is never trusted to be
  # proper.
  defp proper([], _each, acc, _other), do: acc
  defp proper([item | rest], each, acc, other), do: proper(rest, each, each.(item, acc), other)
  defp proper(not_a_list, _each, acc, other), do: other.(not_a_list, acc)

  # Published text: docs/organisation.md §4.4; decisions 227, 237, 520 and 522; RV-8's and
  # RV-20's reviews.
  @doc """
  Builds a configuration from the text of a configuration file (`.logex`).

  It returns `{:ok, configuration}`, with its warnings in `warnings`, or
  `{:error, diagnostics}` with every error in line order, a diagnostic with no line last. It
  reads no file.

  - `name` is the name of the configuration. The text never says it.
  - `programs` maps the name of each program type that a `program` line can name to its
    `%Logex.Program{}`, as in `%{"motor" => motor}`.

  `Logex.Configuration.Text` reads the source as its `read/1` does, with 1 difference.
  `read/1` reports a real literal that is too near 0.0 for a real as a lex error. `compile/3`
  refuses it with a message about its global or member.

  A diagnostic for a line that the reader cannot read comes first on its line. Then logex
  checks the configuration by the rules of `check/1`, in the same words as for a
  configuration from Elixir. A broken line declares what it names, so logex reports nothing
  that names it. A lex error stops the read, and it is the only diagnostic.

  A source that is not a binary, a name that is not a name, and programs that `check/1`
  refuses are errors of the host. logex raises 1 `ArgumentError` for them. With a name and
  programs that it takes, any source text gives a result, and `compile/3` does not raise.

  ## The round trip

  `Logex.Configuration.Text.print/1` is the inverse. For a configuration that `compile/3`
  gives, `compile(config.name, Text.print(config), config.programs) == {:ok, config}`, with
  each element on its line. 2 warnings are the exceptions:

  - A real initial value with more digits than its real keeps. The printed text holds the
    value that the global holds, so it gets no warning.
  - A real constant of a connection with more digits than the real of its member keeps. The
    warning quotes the printed text, or does not come back.
    `Logex.Configuration.Text.print/1` gives the rule.

  ## Cost

  A compile grows linearly in the length of its text. It runs in the caller and
  holds no source text over its work. A refusal costs near the number of its errors.

  logex looks for a suggestion for each of the first 100 names that the compile cannot find,
  in line order. Such a name is a global, an instance, a task, a member or a program type. The
  suggestion is the nearest of every name that it can be. A name that differs only in case is
  always the suggestion.

  logex looks for no suggestion for a name after the first 100. This is as for
  `Logex.compile/2`. The program types that `compile_file/1` cannot find beside the file
  count among the 100. logex gives each list of names 1 time.

  Connections that name a renamed button among 2 times as many globals cost this much:

  | Connections | Reductions, about | Time on 1 machine |
  |---|---|---|
  | 1,000 | 52 million | 0.4 s |
  | 2,000 | 112 million | 1 to 4 s |
  | 4,000 | 226 million | 2 to 7 s |

  The time depends on the machine and on the process of the caller.

  `compile_file/1` compiles its program types with `Logex.compile_files/1`, in a separate
  process.
  """
  @spec compile(String.t(), String.t(), %{optional(String.t()) => Program.t()}) ::
          {:ok, t} | {:error, [Diagnostic.t(), ...]}
  def compile(name, source, programs) when is_binary(source) do
    {_programs, mistakes} = programs(programs)
    _ = checked(configuration_name(name) ++ mistakes, [])
    {read, rounded, spelled, literals} = Text.read_rounded(source)

    read
    |> compiled(name, programs, {nil, [], MapSet.new()})
    |> with_rounded(rounded)
    |> respelled(spelled, literals)
    |> with_programs()
  end

  def compile(_name, source, _programs),
    do:
      raise(
        ArgumentError,
        "Logex.Configuration.compile/3 takes source text as a binary, got: #{Logex.Lexer.inspected(source)}"
      )

  # Decision 227: a configuration that compiles is told each real initial value its line
  # writes with more digits than its global's real keeps, in decision 219's words, at the
  # global's line, in its file, among its warnings by line.
  # Since the review after Milestone 6 (b6-configuration-10) so is a connection's real
  # constant its member's real keeps less precisely, `m1.sp 16777217.0`, at the
  # connection's line, where until then it was rounded with no warning.
  defp with_rounded({:ok, config}, [_ | _] = rounded) do
    types = Map.new(config.instances, &{&1.name, &1.type})

    told =
      rounded
      |> Enum.flat_map(&rounded_entry(&1, types, config.programs))
      |> Enum.chunk_by(&elem(&1, 0))
      |> Enum.flat_map(&rounded_told(&1, config.file))

    {:ok, %{config | warnings: Enum.sort_by(told ++ config.warnings, &line_order/1)}}
  end

  defp with_rounded(compiled, _rounded), do: compiled

  # Decision 598 (RV-34): a `var_global` line's initial list is told ten of its rounded
  # literals and then how many more there are, as a declaration line of a program is
  # (`Logex.Array.capped/2`), where each was a warning of its own.
  defp rounded_told([{line, _spelling, type, _held} | _] = entries, file),
    do:
      entries
      |> Enum.map(fn {line, spelling, type, held} ->
        %{
          warning(
            line,
            "#{quoted(spelling)} is more precise than #{Declarations.a_type(type)} keeps: it " <>
              "is held as #{held}"
          )
          | file: file
        }
      end)
      |> Logex.Array.capped(&%{warning(line, more_rounded(&1, type)) | file: file})

  defp more_rounded(1, type),
    do:
      "1 more literal of this initial list is more precise than #{Declarations.a_type(type)} " <>
        "keeps, not listed"

  defp more_rounded(count, type),
    do:
      "#{count} more literals of this initial list are more precise than " <>
        "#{Declarations.a_type(type)} keeps, not listed"

  defp rounded_entry({:constant, line, {instance, member}, value, spelling}, types, programs),
    do:
      held_constant(
        member_type(Map.fetch!(programs, Map.fetch!(types, instance)), member),
        {line, value, spelling}
      )

  defp rounded_entry(global, _types, _programs), do: [global]

  defp held_constant(type, {line, value, spelling}) when type in @reals,
    do: told_held(Logex.Real.held_as(type, value, spelling), line, spelling, type)

  defp held_constant(_type, _constant), do: []

  defp told_held({:rounded, held}, line, spelling, type), do: [{line, spelling, type, held}]
  defp told_held(_exact, _line, _spelling, _type), do: []

  # The type a connection's member is filled in, an element's its array's elements'; a
  # configuration that compiled holds the member.
  defp member_type(program, member), do: member_typed(Logex.Name.element(member), program, member)

  defp member_typed(nil, program, member), do: Map.fetch!(program.tags, member).type

  defp member_typed({array, _subscripts}, program, _member),
    do: elements_type(Map.fetch!(program.tags, array).type)

  defp elements_type({:array, type, _dims}), do: type

  # Decision 237: a real literal no double holds but 0.0, `1.0e-400`, read as a subnormal
  # stand-in (`Logex.Configuration.Text.read_rounded/1`), which check/1 refuses as it
  # refuses `1.0e-310`, "`sp` is an lreal: `1.0e-400` is too near 0.0 for an lreal, …", is
  # quoted as written in each message at its line; a configuration holding one never
  # compiles, so only an error is respelled. Since the review after Milestone 6
  # (b6-configuration-8) so is a value a message quotes whole, `` `65535` ``, that its own
  # line writes one way alone and other than as its plain text, `16#ffff`, as a program's
  # messages quote it (decision 202), but where it is quoted as another line's, "(line 3)".
  # The literals are the text's literal tokens as `Text.read_rounded/1` lexed them, so that
  # no compile holds its source text over its work (RV-8's review, b6-configuration-9).
  defp respelled({:error, diagnostics}, spelled, literals) do
    stand_ins = Map.new(spelled, fn {_line, shown, spelling} -> {shown, spelling} end)
    by_line = spelled_by_line(literals)
    {:error, Enum.map(diagnostics, &respelled_at(&1, stand_ins, by_line))}
  end

  defp respelled(compiled, _spelled, _literals), do: compiled

  # A stand-in's text may be quoted at another line, `m1.a[1]` told it is connected already
  # "by `m1.a` to `1.0e-400` (line 3)", or in a longer quote, "as in `m1.a[0] 1.0e-400`":
  # each subnormal text a message holds is looked up, so that the respelling is linear in
  # the diagnostics and the stand-ins (b6-configuration-9), where each stand-in was looked
  # for in every message.
  defp respelled_at(%Diagnostic{message: message, line: line} = diagnostic, stand_ins, by_line),
    do: %{
      diagnostic
      | message:
          message
          |> stood_in_respelled(stand_ins)
          |> cited_respelled(by_line)
          |> line_respelled(Map.get(by_line, line, %{}))
    }

  defp stood_in_respelled(message, stand_ins) when map_size(stand_ins) == 0, do: message

  defp stood_in_respelled(message, stand_ins),
    do: Regex.replace(~r/\d+(?:\.\d+)?e-3\d\d/, message, &Map.get(stand_ins, &1, &1))

  # Each line's literals written other than as the plain text of their value, `16#ffff` or
  # `1.5e1`, each value's text as a message quotes it, `65535` or `15.0`, to its spelling,
  # where the line writes that value one way alone; a stand-in of decision 237 is left out,
  # `Text.read_rounded/1`'s. Read only for a configuration that does not compile.
  defp spelled_by_line(literals),
    do:
      literals
      |> Enum.reject(&Logex.Parser.underflowed?/1)
      |> Enum.group_by(&elem(elem(&1, 1), 0), &{shown_literal(&1), Logex.Parser.spelling(&1)})
      |> Map.new(fn {line, pairs} -> {line, spelled_once(pairs)} end)

  defp shown_literal(literal), do: shown_number(Logex.Parser.value(literal))

  defp spelled_once(pairs),
    do:
      for(
        {shown, spellings} <- Enum.group_by(pairs, &elem(&1, 0), &elem(&1, 1)),
        [spelling] <- [Enum.uniq(spellings)],
        spelling != shown,
        into: %{},
        do: {shown, spelling}
      )

  # A value quoted as another line's, "to `5` (line 2)", is put back as that line writes it.
  defp cited_respelled(message, by_line) when map_size(by_line) == 0, do: message

  defp cited_respelled(message, by_line),
    do:
      Regex.replace(~r/`([^`]+)` \(line (\d+)\)/, message, fn whole, shown, line ->
        cited(Map.fetch(Map.get(by_line, String.to_integer(line), %{}), shown), line, whole)
      end)

  defp cited({:ok, spelling}, line, _whole), do: "#{quoted(spelling)} (line #{line})"
  defp cited(:error, _line, whole), do: whole

  defp line_respelled(message, spellings),
    do:
      Enum.reduce(spellings, message, fn {shown, spelling}, message ->
        Regex.replace(
          Regex.compile!("`" <> Regex.escape(shown) <> "`(?! \\(line )"),
          message,
          fn _ -> "`" <> spelling <> "`" end
        )
      end)

  # Published text: docs/organisation.md §4.4; decisions 35, 464, 478, 598, 638 and 674; RV-34.
  @doc """
  Builds a configuration from its configuration file (`.logex`) on disk, with its program
  types from the files beside it.

  It returns `{:ok, configuration}` or `{:error, diagnostics}`, as `compile/3` does. The name
  of the configuration is the name of the file: `plant.logex` is `plant`. Its `file` is `path`,
  and every diagnostic from its text carries `path` too.

  ## The program types

  A `program` line names a program type, such as `motor`. That type is the file `motor.ld`
  beside the configuration file. `Logex.compile_files/1` compiles the types, in the sequence
  in which the lines first name them, with 1 memo for the configuration. So logex reads and
  compiles 1 time a function block that several program types hold. The warnings of the block
  are in each program type that holds it and compiles.

  The `warnings` of the configuration hold its own warnings, and then those of every program
  type, as for `compile/3` and `new!/1`. Each has its `file`, which is the `.ld` file of the
  program type, or of the block in which logex found it. Its message names its program type. So
  a block that 2 program types hold is reported for each. Each program also keeps its own
  warnings.

  ## A name that gives no program type

  logex reports such a name 1 time, at the line of its first instance, and reports no instance
  of it again.

  - With no `motor.ld` beside the file, it is an unknown program type, with a suggestion from
    the `.ld` files beside the file.
  - The file of a function block gets the message for a block type where a program goes
    (`Logex.Declarations.not_a_program/1`).
  - A file that does not compile gets a message with its name and the files in which its errors
    are, also the files of blocks. Its diagnostics follow those of the configuration. Each has
    its file and line.

  The diagnostics of the types come in the sequence in which the types are named. Each appears
  1 time, also if several types hold its block.

  ## Errors

  Each of these is a `:file` diagnostic:

  - A path that is not a `.logex` file, or a file whose name is only `.logex`.
  - A file that logex cannot read.
  - A file whose name cannot name a configuration. In this case only, logex still compiles the
    file, so that it lists the errors of the file too.
  - A relative path where logex cannot read the working directory, such as a deleted one. This
    is as `Logex.compile_file/1` reports it.

  A path that is not a binary is an error of the host, and raises `ArgumentError`.

  ## How logex reads the files

  logex reads the file, the files of its program types and the list of the `.ld` files beside
  it raw. It does not use the file server of the VM, as `Logex.compile_file/1` does not. So
  a load waits for no file call that the VM makes through the server. It shares only the dirty
  I/O schedulers with the other raw file calls of the VM, as `Logex.compile_file/1` says.
  """
  @spec compile_file(String.t()) :: {:ok, t} | {:error, [Diagnostic.t(), ...]}
  def compile_file(path) when is_binary(path),
    do: configuration_file(Path.extname(path), Path.basename(path), path)

  def compile_file(path),
    do:
      raise(
        ArgumentError,
        "Logex.Configuration.compile_file/1 takes a path as a binary, got: #{Logex.Lexer.inspected(path)}"
      )

  # The extension says what a file is (decision 35), and a file named only `.logex` reads
  # as logex's own settings, which no configuration is.
  defp configuration_file(".logex", _basename, path),
    do: located_file(Logex.SourceFile.unlocated(path), path)

  defp configuration_file("", ".logex", path),
    do:
      {:error,
       [
         file_problem(
           path,
           "`.logex` names no configuration: a configuration file is named after its " <>
             "configuration, as `plant.logex` is `plant`"
         )
       ]}

  defp configuration_file(_extension, basename, path),
    do:
      {:error,
       [
         file_problem(
           path,
           "#{quoted(basename)} is not a configuration file: Logex.Configuration.compile_file/1 " <>
             "loads a configuration from its `.logex` file"
         )
       ]}

  # Decision 478 (RV-18): a relative path where the working directory cannot be read is a
  # `:file` diagnostic, as `Logex.compile_file/1` tells one.
  defp located_file(nil, path), do: source_file(Logex.SourceFile.read(path), path)
  defp located_file(message, path), do: {:error, [file_problem(path, message)]}

  defp source_file({:error, reason}, path),
    do: {:error, [file_problem(path, Logex.SourceFile.unreadable(reason))]}

  defp source_file({:ok, source}, path) do
    name = Path.rootname(Path.basename(path))
    named_file(configuration_name(name), name, source, path)
  end

  defp named_file([], name, source, path), do: loaded_file(name, source, path)

  # A refused name is the file's, not the host's: the source is still compiled, under a
  # name that is one, so its own mistakes follow the name's.
  defp named_file([problem], _name, source, path),
    do:
      {:error,
       [
         file_problem(path, problem <> " (rename the file)")
         | mistakes_of(loaded_file("configuration", source, path))
       ]}

  defp mistakes_of({:ok, _config}), do: []
  defp mistakes_of({:error, diagnostics}), do: diagnostics

  defp file_problem(path, message),
    do: %Diagnostic{stage: :file, line: nil, message: message, file: path}

  # The program types the `program` lines name, each loaded once from beside the file,
  # through one memo, and what is cited at the line of each one's first instance.
  defp loaded_file(name, source, path) do
    {read, rounded, spelled, literals} = Text.read_rounded(source)
    types = program_types(read)
    file = &Path.join(Path.dirname(path), &1 <> ".ld")

    {found, missing} =
      Enum.split_with(types, fn {type, _line} -> Logex.SourceFile.present?(file.(type)) end)

    results = Logex.compile_files(Enum.map(found, fn {type, _line} -> file.(type) end))

    {programs, cited, theirs} =
      found
      |> Enum.zip(results)
      |> Enum.reduce({%{}, [], []}, &type_loaded/2)

    beside = beside(Logex.SourceFile.listed(Path.dirname(path)))
    absent = Enum.map(missing, &absent(&1, Path.basename(path), beside))

    uncited =
      for {type, _line} <- types, not Map.has_key?(programs, type), into: MapSet.new(), do: type

    loaded = {path, Enum.reverse(cited, absent), uncited}

    read
    |> compiled(name, programs, loaded)
    |> with_rounded(rounded)
    |> respelled(spelled, literals)
    |> with_theirs(Enum.reverse(theirs))
    |> with_programs()
  end

  # Each type a `program` line names that could be a file's, once, at its first line: one
  # that is no name, or a keyword, is check/1's to refuse, and is not looked for.
  defp program_types({:ok, entries}), do: program_types({:error, [], entries})

  defp program_types({:error, _diagnostics, entries}),
    do:
      for(
        %Instance{type: type, line: line} <- entries,
        Declarations.name?(type) and not reserved?(type),
        do: {type, line}
      )
      |> Enum.uniq_by(&elem(&1, 0))

  defp type_loaded({{type, _line}, {:ok, %Program{} = program}}, {programs, cited, theirs}),
    do: {Map.put(programs, type, program), cited, theirs}

  defp type_loaded({{type, line}, {:ok, %FbType{} = block}}, {programs, cited, theirs}),
    do:
      {programs,
       [diagnostic(line, "#{quoted(type)} is " <> Declarations.not_a_program(block)) | cited],
       theirs}

  # The type's mistakes may be in the blocks it holds, so the files named are those they
  # are cited in, in the order they come.
  defp type_loaded({{type, line}, {:error, diagnostics}}, {programs, cited, theirs}) do
    files = for %Diagnostic{file: file} <- diagnostics, is_binary(file), uniq: true, do: file

    message =
      "program type #{quoted(type)} does not compile: its mistakes follow, cited in " <>
        listed(Enum.map(files, &Path.basename/1))

    {programs, [diagnostic(line, message) | cited], Enum.reverse(diagnostics, theirs)}
  end

  # The program types a did-you-mean may offer: the `.ld` files beside the configuration,
  # listed raw (decision 464).
  defp beside({:ok, files}),
    do: for(file <- files, Path.extname(file) == ".ld", do: Path.rootname(file))

  defp beside({:error, _reason}), do: []

  defp absent({type, line}, beside, names) do
    unknown =
      "unknown program type #{quoted(type)}: there is no #{quoted("#{type}.ld")} beside #{quoted(beside)}"

    sorted = fn -> Enum.sort(names) end
    diagnostic(line, Declarations.offer(type, sorted, & &1, "program types", &(unknown <> &1)))
  end

  # A block several program types hold gives each the same mistakes: each is listed once.
  defp with_theirs({:error, diagnostics}, theirs),
    do: {:error, diagnostics ++ Enum.uniq(theirs)}

  defp with_theirs({:ok, _config} = compiled, []), do: compiled

  # `loaded` is what compile_file/1 adds: the file, the diagnostics its loader cites at
  # `program` lines, and the program types they cite, whose instances are not reported
  # again. compile/3 adds nothing.
  defp compiled({:error, [%Diagnostic{stage: :lex}] = lexed, []}, _name, _programs, {file, _, _}),
    do: {:error, Enum.map(lexed, &%{&1 | file: file})}

  defp compiled({:ok, entries}, name, programs, loaded),
    do: read_in(entries, [], name, programs, loaded)

  defp compiled({:error, unread, entries}, name, programs, loaded),
    do: read_in(entries, unread, name, programs, loaded)

  # The elements a text reads, and what its broken lines declare, checked as one.
  defp read_in(entries, unread, name, programs, {file, cited, types}) do
    {declared, elements} = Enum.split_with(entries, &match?({:declared, _line, _named}, &1))
    unread = Enum.map(unread ++ cited, &%{&1 | file: file})

    config = %__MODULE__{
      name: name,
      file: file,
      programs: programs,
      tasks: for(%Logex.Configuration.Task{} = task <- elements, do: task),
      globals: for(%Global{} = global <- elements, do: global),
      instances: for(%Instance{} = instance <- elements, do: instance),
      connections: for(%Connection{} = connection <- elements, do: connection)
    }

    {mistakes, diagnostics, warnings} = problems(config, declared, types)

    read_back(
      checked(mistakes, finished(Enum.sort_by(unread ++ diagnostics, &line_order/1))),
      config,
      warnings
    )
  end

  defp read_back([], config, warnings), do: {:ok, %{config | warnings: warnings}}
  defp read_back(diagnostics, _config, _warnings), do: {:error, diagnostics}

  # Published text: decision 36.
  @doc """
  Checks a configuration, and returns every problem. It is the only validator.

  Each problem is a `%Logex.Diagnostic{}` at stage `:configure`, at the line of its element, in
  the `file` of the configuration. The problems are in line order, with a problem with no line
  last. The result is `[]` for a configuration that runs, also with warnings, because a warning
  is no problem. `new!/1`, `compile/3` and `compile_file/1` give the warnings.

  A configuration that no configuration text can say is an error of the host. Then `check/1`
  raises 1 `ArgumentError`, with a line for each such error. `Logex.Configuration` lists them.
  A value that is not a `%Logex.Configuration{}` raises `ArgumentError` too.
  """
  @spec check(t) :: [Diagnostic.t()]
  def check(config), do: checking(is_struct(config, __MODULE__) and whole?(config), config)

  defp checking(true, config) do
    {mistakes, diagnostics, _warnings} = problems(config, [], MapSet.new())
    checked(mistakes, finished(diagnostics))
  end

  defp checking(false, other),
    do: raise(ArgumentError, "expected a %Logex.Configuration{}, got: #{shown(other)}")

  defp checked([], diagnostics), do: diagnostics
  defp checked(mistakes, _diagnostics), do: raise(ArgumentError, Declarations.told(mistakes))

  # Every problem with a configuration, of two kinds, and its warnings: the host's
  # mistakes, which no configuration text can make, each a line of an ArgumentError's
  # message; the diagnostics, each a mistake a text could make too; and the warnings,
  # which stop nothing. A field that is a host's mistake is left out of every diagnostic,
  # never reported twice, and never read as another value: a bad name is not recovered, as
  # on a `.ld` declaration line. So new!/1, which gives both kinds, may follow a mistake
  # with a diagnostic of what is then missing: a var_input whose one connection names its
  # instance as an atom is not connected, and an instance whose task is named by an atom
  # names no task. check/1 raises the mistakes alone. `declared` are what a configuration
  # file's broken lines name, which only compile/3 gives, and `cited` the program types
  # compile_file/1's loader cited at a `program` line, whose instances are not reported
  # again.
  defp problems(config, declared, cited) do
    {file, m_file} = file(config.file)
    {programs, m_programs} = programs(config.programs)

    {[tasks, globals, instances, connections], {lined, m_parts}} =
      Enum.map_reduce(@parts, {[], []}, fn part, {lined, mistakes} ->
        {items, good, more} = elements(Map.fetch!(config, part), part)
        {items, {[good | lined], [more | mistakes]}}
      end)

    mistakes =
      m_file ++
        configuration_name(config.name) ++
        m_programs ++ Enum.concat(Enum.reverse(m_parts)) ++ lines(Enum.reverse(lined))

    {diagnostics, warnings} =
      diagnostics(
        config,
        {file, programs, cited},
        {tasks, globals, instances, connections},
        declared
      )

    {mistakes, diagnostics, warnings}
  end

  # An element whose name no text can say is the host's mistake, and stays out of every
  # diagnostic. One whose name is refused here, a duplicate, a case twin, a name with `.`
  # parts or a keyword, has every other field checked, as a `.ld` declaration line does:
  # only its name is not kept. What a configuration file's broken line names, a
  # placeholder from Logex.Configuration.Text.read/1, takes its name as an element does,
  # and nothing that names it is reported again; a broken connection connects its
  # var_input.
  defp diagnostics(config, {file, programs, cited}, parts, declared) do
    {tasks, globals, instances, connections} = parts
    {wired, named} = Enum.split_with(declared, &match?({:declared, _, %{kind: :connection}}, &1))
    [tasks, globals, instances] = Enum.map([tasks, globals, instances], &worded/1)
    space = namespace(tasks, globals, instances, Enum.reject(named, &unnamed?/1))
    {points, d_points} = located(globals, space.kept)
    world = world(space, points, programs)
    {wiring, d_wiring} = wiring(Enum.sort_by(connections, &line_key/1), world, wired)
    externals = externals(instances, world)
    {d_tasks, triggers} = tasks(tasks, world)

    diagnostics =
      [
        space.problems,
        d_tasks,
        Enum.flat_map(globals, &global/1),
        d_points,
        runs(instances, {programs, MapSet.union(given(config.programs), cited)}, world),
        d_wiring,
        externals.diagnostics,
        unconnected(instances, space.kept, world, wiring.inputs),
        empty(config.instances, named)
      ]
      |> Enum.concat()
      |> Enum.sort_by(&line_order/1)

    {Enum.map(diagnostics, &%{&1 | file: file}),
     Enum.map(
       warnings({tasks, globals, instances}, wiring, externals, triggers) ++
         timed(world) ++
         retained_outputs(retaining(programs), wiring.driven, {world, globals}) ++
         overwritten(retained_globals(globals), wiring.driven, {world, connections}),
       &%{&1 | file: file}
     )
     |> Enum.sort_by(&line_order/1)}
  end

  # Each message made, in line order: since decision 520 (RV-20) the did-you-means, the
  # first hundred names the configuration cannot find offered a suggestion
  # (`Logex.Declarations.offered/1`), and then the lists, each given once. A configuration
  # compiled from a file's text makes them once its loader's diagnostics are among them,
  # so one count runs over all.
  defp finished(diagnostics),
    do:
      diagnostics
      |> Declarations.offered()
      |> Enum.map_reduce(MapSet.new(), &listed_once/2)
      |> elem(0)

  # Each list of names a diagnostic would end with is given once, by the first diagnostic
  # in line order that needs it, so that n instances of unknown program types among n
  # types make n short diagnostics, not n lists of n names. A diagnostic that needs a list holds
  # `{message, key, list}` until here, `key` naming the list and `list` making it.
  defp listed_once(%Diagnostic{message: {message, key, list}} = d, listed),
    do: once_listed(MapSet.member?(listed, key), d, message, {key, list}, listed)

  defp listed_once(diagnostic, listed), do: {diagnostic, listed}

  defp once_listed(false, d, message, {key, list}, listed),
    do: {%{d | message: message <> list.()}, MapSet.put(listed, key)}

  defp once_listed(true, d, message, _list, listed), do: {%{d | message: message}, listed}

  # The file every diagnostic is cited in: a name, or nil for a configuration built from
  # Elixir.
  defp file(file) when is_binary(file) or file == nil, do: {file, []}

  defp file(other),
    do:
      {nil,
       [
         "a configuration's file is a file name, or nil for one built from Elixir, " <>
           "got: #{shown(other)}"
       ]}

  defp line_order(%Diagnostic{line: nil}), do: {1, 0}
  defp line_order(%Diagnostic{line: line}), do: {0, line}

  defp diagnostic(line, message),
    do: %Diagnostic{stage: :configure, line: line, message: message}

  # A configuration is named, as IEC's CONFIGURATION is: what a later runner reports the
  # resource by. Its text never names it (a reader takes the name from its caller, or a
  # file's name), so a bad one is always the host's.
  defp configuration_name(nil), do: [~s|a configuration needs a name, as in name: "plant"|]
  defp configuration_name(name), do: shaped(Declarations.name?(name), name, "a configuration")

  defp shaped(true, _name, _what), do: []
  defp shaped(false, name, what), do: ["#{shown(name)} cannot name #{what}: " <> rule()]

  defp rule, do: Judge.rule()

  # The names under which programs were given, good or not.
  defp given(programs) when is_map(programs) and not is_struct(programs),
    do: MapSet.new(Map.keys(programs))

  defp given(programs) when is_list(programs),
    do: proper(programs, &given_name/2, MapSet.new(), fn _tail, names -> names end)

  defp given(_programs), do: MapSet.new()

  defp given_name(%Program{name: name}, names), do: MapSet.put(names, name)
  defp given_name(_other, names), do: names

  # The programs a configuration may run, by name, and the host's mistakes in the rest:
  # no text gives a program, which a host compiles and hands over.
  defp programs(programs) when is_map(programs) and not is_struct(programs) do
    {ok, mistakes} =
      Enum.reduce(Enum.sort(programs), {%{}, []}, fn {key, value}, {ok, mistakes} ->
        program(key, value, ok, mistakes)
      end)

    {ok, Enum.reverse(mistakes)}
  end

  defp programs(list) when is_list(list),
    do:
      {%{},
       [
         "programs must be a map of program names to %Logex.Program{}, got a list: " <>
           "Logex.Configuration.new!/1 takes a list and keys it by name"
       ]}

  defp programs(other),
    do:
      {%{}, ["programs must be a map of program names to %Logex.Program{}, got: #{shown(other)}"]}

  defp program(name, %Program{name: name, tags: tags, rungs: rungs} = program, ok, mistakes)
       when is_binary(name) and is_map(tags) and is_list(rungs),
       do: program_shaped(Declarations.name?(name), program, ok, mistakes)

  defp program(key, %Program{name: name, tags: tags, rungs: rungs}, ok, mistakes)
       when is_map(tags) and is_list(rungs),
       do: {ok, ["the program under #{label(key)} is named #{label(name)}" | mistakes]}

  defp program(key, %FbType{name: name} = type, ok, mistakes),
    do: {ok, [block_type(key, name, type) | mistakes]}

  defp program(key, other, ok, mistakes),
    do:
      {ok,
       [
         "the program under #{label(key)} is not a %Logex.Program{} from " <>
           "Logex.compile/2, got: #{shown(other)}"
         | mistakes
       ]}

  # A function block type runs inside a program, never as one: the one message of every
  # entry point (Logex.Declarations.not_a_program/1), with the key where it differs.
  defp block_type(name, name, type), do: "#{label(name)} is " <> Declarations.not_a_program(type)

  defp block_type(key, name, type),
    do: "the program under #{label(key)} is #{label(name)}, " <> Declarations.not_a_program(type)

  defp program_shaped(true, %Program{} = program, ok, mistakes),
    do:
      program_held(ports_held(program) ++ Program.edited_by_hand(program), program, ok, mistakes)

  defp program_shaped(false, %Program{name: name}, ok, mistakes),
    do: {ok, Enum.reverse(shaped(false, name, "a program"), mistakes)}

  # Decision 169: no text declares a var_input or var_output that holds an instance
  # (Logex.Declarations refuses `var_input t ton`, from source and from Elixir), so a
  # compiled program whose own does was edited by hand after it compiled: the host's
  # mistake, a line for each such tag in name order, and the program is left out of every
  # diagnostic, as a misnamed one is. Since decision 182 so is one whose arithmetic
  # computes in a destination with no integer type, and since decision 197 one whose
  # units its tags do not give, a line each after them, in the words every entry point
  # that takes a program gives (`Logex.Program.edited_by_hand/1`).
  defp program_held([], %Program{name: name} = program, ok, mistakes),
    do: {Map.put(ok, name, program), mistakes}

  defp program_held(lines, _program, ok, mistakes), do: {ok, Enum.reverse(lines, mistakes)}

  # RV-33's review (F1): a struct as the tags, a `Date`, holds no port: its line is
  # `Logex.Program.edited_by_hand/1`'s, where sorting it raised Protocol.UndefinedError.
  defp ports_held(%Program{tags: tags}) when is_struct(tags), do: []

  defp ports_held(%Program{name: name, tags: tags}),
    do:
      for(
        {tag, %Tag{section: section, type: type}} <- Enum.sort(tags),
        section in [:var_input, :var_output],
        word = held_word(type),
        do:
          "#{quoted(name)}'s #{section} #{quoted(tag)} holds #{word}, which no text declares: an " <>
            "instance is the program's own, declared with `var`, so #{quoted(name)} was edited by " <>
            "hand after it compiled"
      )

  defp held_word(%FbType{name: name} = type) when is_binary(name),
    do: Declarations.instance_of(type)

  defp held_word({:block, name}) when is_binary(name), do: "an instance of #{quoted(name)}"
  defp held_word(_elementary_or_junk), do: nil

  # A part's elements: every one that is its struct, a bad line cleared; those whose line
  # is good, for the rule over lines; and the host's mistakes, each a line.
  defp elements(list, part) do
    module = module(part)

    {items, good, mistakes} =
      proper(list, &element(&1, &2, module), {[], [], []}, fn _tail, {items, good, mistakes} ->
        {items, good,
         ["#{part} must be a list of %#{shown(module)}{}, got: #{shown(list)}" | mistakes]}
      end)

    {Enum.reverse(items), Enum.reverse(good), Enum.reverse(mistakes)}
  end

  defp module(:tasks), do: Logex.Configuration.Task
  defp module(:globals), do: Global
  defp module(:instances), do: Instance
  defp module(:connections), do: Connection

  defp element(item, acc, module),
    do: element_of(is_struct(item, module) and whole?(item), item, acc, module)

  defp element_of(true, item, acc, _module), do: line(item, acc)

  defp element_of(false, other, {items, good, mistakes}, module),
    do:
      {items, good, ["#{one(module)} is a %#{shown(module)}{}, got: #{shown(other)}" | mistakes]}

  # A struct with every key its module gives it. A map that names the struct but lacks a
  # key, as Map.delete/2 makes one, is not that struct: nothing here reads it, so no
  # KeyError or FunctionClauseError escapes.
  defp whole?(%{__struct__: module} = item),
    do: Map.keys(module.__struct__()) -- Map.keys(item) == []

  defp one(Logex.Configuration.Task), do: "a task"
  defp one(Global), do: "a global"
  defp one(Instance), do: "an instance"
  defp one(Connection), do: "a connection"

  defp line(%{line: line} = item, {items, good, mistakes})
       when line == nil or (is_integer(line) and line > 0),
       do: {[item | items], [item | good], Enum.reverse(said(item), mistakes)}

  defp line(%{line: line} = item, {items, good, mistakes}),
    do:
      {[%{item | line: nil} | items], good,
       Enum.reverse(
         [
           "#{describe(item)} has line #{shown(line)}: a line is a positive integer, " <>
             "or nil for one built from Elixir"
           | said(item)
         ],
         mistakes
       )}

  # What no configuration text can say in an element's fields: a name, a type, a task or
  # a location that is not one name token to the lexer; a number that is not an integer,
  # a negative one among those a line can say since M3-3; a global's type that is neither
  # :bool nor :dint, the type words a line has; and a connection's instance that is not a
  # name, or with its member no one path, as a line writes the two as one token. Each
  # such field is left out of the diagnostics.
  defp said(%Logex.Configuration.Task{name: name} = task),
    do:
      named(task) ++
        trigger_word(task.single, name) ++
        counted(task.interval, fn -> interval_rule(name) end) ++
        counted(task.priority, fn -> priority_rule(name) end) ++
        counted(task.watchdog, fn -> watchdog_rule(name) end) ++ flag(task.continuous, name)

  # A global's, every rule of the one global, the one judge's (decision 577), which
  # `Global.new!/3` reads too.
  defp said(%Global{} = global), do: Judge.said(global)

  defp said(%Instance{type: type, task: task} = instance),
    do:
      named(instance) ++
        of_word(
          word?(type),
          fn ->
            "#{describe(instance)}: its type is a program's name, found #{shown(type)}"
          end
        ) ++
        instance_task(task, instance)

  defp said(%Connection{} = connection),
    do:
      of_word(ends?(connection), fn -> ends_rule(connection) end) ++
        of_word(other_end(connection.to) != :junk, fn -> other_end_rule(connection) end)

  defp named(%{name: name} = element), do: of_word(word?(name), fn -> cannot_name(element) end)

  # The message made only where it is told, as the judge's of_word/2.
  defp of_word(true, _message), do: []
  defp of_word(false, message), do: [message.()]

  defp cannot_name(element), do: Judge.cannot_name(element)

  # A task's `single` (M2-6) names a global, as one name token, or is nil for none.
  defp trigger_word(nil, _name), do: []

  defp trigger_word(single, name),
    do:
      of_word(
        word?(single),
        fn ->
          "task #{label(name)}: a single is a bool global's name, or nil for none, " <>
            "found #{shown(single)}"
        end
      )

  defp counted(value, _rule) when value == nil or is_integer(value), do: []
  defp counted(value, rule), do: [rule.() <> ", found #{shown(value)}"]

  defp interval_rule(name), do: "task #{label(name)}: an interval is 1 to 2147483647 ms"
  defp watchdog_rule(name), do: "task #{label(name)}: a watchdog is 1 to 2147483647 ms"

  # M4-2: a task is the continuous task or not, which a line says by a word or its
  # absence, so anything but a boolean is the host's.
  defp flag(continuous, _name) when is_boolean(continuous), do: []

  defp flag(continuous, name),
    do: ["task #{label(name)}: continuous is true or false, found #{shown(continuous)}"]

  defp priority_rule(name), do: "task #{label(name)}: a priority is 0, the highest, to 65535"

  defp instance_task(nil, _instance), do: []

  defp instance_task(task, instance),
    do:
      of_word(
        word?(task),
        fn ->
          "#{describe(instance)}: its task is a task's name, or nil for none, found #{shown(task)}"
        end
      )

  # A connection's line writes its instance and member as one path, `m1.start`, whose
  # first `.` ends the instance.
  defp ends?(%Connection{instance: instance, member: member}),
    do: Declarations.name?(instance) and is_binary(member) and word?(instance <> "." <> member)

  defp ends_rule(%Connection{instance: instance, member: member}),
    do:
      "a connection's instance is a name, and with its member makes one path, as in " <>
        "`m1.start`, found #{shown(instance)} and #{shown(member)}"

  defp other_end_rule(%Connection{instance: instance, member: member, to: to}),
    do:
      "#{path(instance, member)} is connected to #{shown(to)}: a connection's other end is " <>
        "a global, by name, or a constant"

  # What a connection's other end is: a global's name, a constant, or the host's mistake.
  defp other_end(to) when is_integer(to) or is_float(to), do: :constant
  defp other_end(to), do: global_or_junk(word?(to))

  defp global_or_junk(true), do: :global
  defp global_or_junk(false), do: :junk

  # What the lexer reads as one name token, a name or a name with `.` parts: every name a
  # configuration's line holds is one.
  defp word?(word), do: Judge.word?(word)

  # The rule over lines, for the elements whose own line is good: all nil, as from
  # Elixir, or each list in rising lines and no line holding two elements, as a file's.
  defp lines(parts) do
    {unlined, lined} = Enum.split_with(Enum.concat(parts), &(&1.line == nil))
    mixed(unlined, lined) ++ Enum.flat_map(parts, &rising/1) ++ shared(parts)
  end

  defp mixed([], _lined), do: []
  defp mixed(_unlined, []), do: []

  defp mixed(unlined, [first | _]),
    do:
      for(
        item <- unlined,
        do:
          "#{describe(item)} has no line, beside #{describe(first)} on line #{shown_number(first.line)}" <>
            @lines
      )

  defp rising(part) do
    part
    |> Enum.reject(&(&1.line == nil))
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.flat_map(fn [before, item] -> follows(item.line > before.line, before, item) end)
  end

  defp follows(true, _before, _item), do: []

  defp follows(false, before, item),
    do: [
      "#{describe(item)} is on line #{shown_number(item.line)}, but follows " <>
        "#{describe(before)}, on line #{shown_number(before.line)}" <> @lines
    ]

  # A line two lists share. Two of one list are rising/1's to refuse.
  defp shared(parts) do
    {_held, mistakes} =
      parts
      |> Enum.with_index()
      |> Enum.flat_map(fn {part, index} ->
        for item <- part, item.line != nil, do: {item, index}
      end)
      |> Enum.reduce({%{}, []}, fn {item, index}, {held, mistakes} ->
        held_by(Map.get(held, item.line), {item, index}, {held, mistakes})
      end)

    Enum.reverse(mistakes)
  end

  defp held_by(nil, {item, _index} = holder, {held, mistakes}),
    do: {Map.put(held, item.line, holder), mistakes}

  defp held_by({_first, index}, {_item, index}, acc), do: acc

  defp held_by({first, _index}, {item, _other}, {held, mistakes}),
    do:
      {held,
       [
         "#{describe(item)} is on line #{shown_number(item.line)}, as #{describe(first)} is" <>
           @lines
         | mistakes
       ]}

  defp describe(%Logex.Configuration.Task{name: name}), do: "task #{label(name)}"
  defp describe(%Global{name: name}), do: "global #{label(name)}"
  defp describe(%Instance{name: name}), do: "program instance #{label(name)}"

  defp describe(%Connection{instance: instance, member: member}),
    do: "the connection of #{path(instance, member)}"

  defp label(name), do: Logex.Lexer.quoted_text(name)

  # RV-33's review (F2): a word a message writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)

  defp path(instance, member) when is_binary(instance) and is_binary(member),
    do: "#{quoted("#{instance}.#{member}")}"

  defp path(instance, member), do: "#{shown(instance)}.#{shown(member)}"

  defp where(%{line: nil}), do: ""
  defp where(%{line: line}), do: " (line #{shown_number(line)})"

  # The elements whose name the lexer reads as one token: any other name is the host's
  # mistake, refused already.
  defp worded(elements), do: Enum.filter(elements, &word?(&1.name))

  # One namespace for tasks, globals and program instances (decided here, not in IEC), and
  # for the names a configuration file's broken lines declare: the first to take a name
  # keeps it, in line order, and a case-only twin is refused as tags' are, since a name
  # differing only in case would be read as the same one. A program type is named in type
  # position only, so `program motor motor` is not a clash. A name with `.` parts, which a
  # line can hold, or a configuration file's keyword, in any case, names nothing: it is
  # refused once, and nothing that names it is reported again (decision 42), as nothing
  # that names a broken line's name is. A duplicate or a twin is not recovered so: a use of
  # its name finds the element that kept it, as on a `.ld` declaration line.
  #
  # `names` holds each name kept, `{kind, line, element}`, a placeholder's element
  # `:declared`; `silent` the names whose uses are not reported; `kept` each element that
  # keeps its name, as `{kind, index in its list}`, since two elements may be equal.
  defp namespace(tasks, globals, instances, declared) do
    {names, _folded, silent, kept, problems} =
      [
        Enum.with_index(tasks, &{{:task, &2}, &1}),
        Enum.with_index(globals, &{{:global, &2}, &1}),
        Enum.with_index(instances, &{{:instance, &2}, &1}),
        Enum.map(declared, &{:declared, &1})
      ]
      |> Enum.concat()
      |> Enum.sort_by(fn {_ref, element} -> line_key(element) end)
      |> Enum.reduce({%{}, %{}, MapSet.new(), MapSet.new(), []}, &take_name/2)

    %{names: names, silent: silent, kept: kept, problems: Enum.reverse(problems)}
  end

  # A placeholder for a `program` line broken before its name takes no name.
  defp unnamed?({:declared, _line, %{name: nil}}), do: true
  defp unnamed?(_placeholder), do: false

  defp line_key({:declared, line, _named}), do: {0, line}
  defp line_key(%{line: nil}), do: {1, 0}
  defp line_key(%{line: line}), do: {0, line}

  defp take_name({ref, element}, acc) do
    {kind, name, line} = held(element)
    refusal = Judge.unnamed(name, kind)
    take(refusal, {ref, kind, name, line, stored(ref, element)}, acc)
  end

  defp stored(:declared, _placeholder), do: :declared

  # The review after Milestone 6 (b6-configuration-3, c4-api-fuzz-4): a global whose type
  # is the host's mistake, refused a line of the ArgumentError, takes its name as a broken
  # line's placeholder does, so that nothing that names it is read in that type, and every
  # use of it is silent, where until then a connection or a var_external that named it
  # raised FunctionClauseError or Protocol.UndefinedError inside the check.
  defp stored({:global, _index}, %Global{} = global),
    do: typed_or_declared(Judge.type_said(global), global)

  defp stored(_ref, element), do: element

  defp typed_or_declared([], global), do: global
  defp typed_or_declared(_mistake, _global), do: :declared

  defp held(%Logex.Configuration.Task{name: name, line: line}), do: {:task, name, line}
  defp held(%Global{name: name, line: line}), do: {:global, name, line}
  defp held(%Instance{name: name, line: line}), do: {:instance, name, line}
  defp held({:declared, line, %{kind: kind, name: name}}), do: {kind, name, line}

  defp take(nil, {_ref, _kind, name, _line, _element} = held, {_, folded, _, _, _} = acc),
    do: clash(Map.get(folded, String.downcase(name)), held, acc)

  defp take(
         message,
         {_ref, _kind, name, line, _element},
         {names, folded, silent, kept, problems}
       ),
       do: {names, folded, MapSet.put(silent, name), kept, [diagnostic(line, message) | problems]}

  defp clash(
         nil,
         {ref, kind, name, line, element} = held,
         {names, folded, silent, kept, problems}
       ) do
    {silent, kept} = keeps(kept_as(ref, element), name, silent, kept)
    names = Map.put(names, name, {kind, line, element})
    {names, Map.put(folded, String.downcase(name), held), silent, kept, problems}
  end

  defp clash({_ref, first, name, first_line, _}, {_, _kind, name, line, _}, acc),
    do: refused(acc, line, "#{quoted(name)} is declared twice: " <> first_as(first_line, first))

  defp clash({_ref, first, twin, first_line, _}, {_, _kind, name, line, _}, acc),
    do:
      refused(
        acc,
        line,
        "#{quoted(name)} and #{quoted(twin)}#{at_line(first_line)} differ only in case: names are " <>
          "case-sensitive, so these would be two (#{quoted(twin)} is #{a(first)})"
      )

  defp refused({names, folded, silent, kept, problems}, line, message),
    do: {names, folded, silent, kept, [diagnostic(line, message) | problems]}

  # A placeholder's name is declared by a broken line, reported there: nothing that names
  # it is reported again.
  defp keeps(:declared, name, silent, kept), do: {MapSet.put(silent, name), kept}
  defp keeps(ref, _name, silent, kept), do: {silent, MapSet.put(kept, ref)}

  defp kept_as(_ref, :declared), do: :declared
  defp kept_as(ref, _element), do: ref

  defp first_as(nil, kind), do: "the first is #{a(kind)}"
  defp first_as(line, kind), do: "first on line #{shown_number(line)}, as #{a(kind)}"

  defp at_line(nil), do: ""
  defp at_line(line), do: " (line #{shown_number(line)})"

  defp a(kind), do: Judge.a(kind)

  # A configuration file's keyword, in any case, which names nothing in one (§4.8).
  defp reserved?(word), do: Judge.reserved?(word)

  # Each task's problems, and the globals their triggers use, which M2-2's warning for a
  # global nothing uses counts (M2-6).
  defp tasks(tasks, world) do
    bools = Enum.sort(for {name, {:global, _, %Global{type: :bool}}} <- world.names, do: name)
    indexed = Enum.with_index(tasks)
    first = Enum.find(indexed, &match?({%{continuous: true}, _index}, &1))
    world = Map.merge(world, %{bools: bools, continuous: first})

    {problems, used} =
      Enum.map_reduce(indexed, MapSet.new(), fn task, used -> task_problems(task, used, world) end)

    {Enum.concat(problems), used}
  end

  # M4-2 (decision 111): the continuous task takes none of a timed task's inputs, so none
  # of their rules, and is one at most; every task's watchdog is checked alike. A task
  # whose `continuous` is the host's mistake is read as neither kind.
  defp task_problems({%{continuous: continuous} = task, _index}, used, _world)
       when not is_boolean(continuous),
       do: {watched(task), used}

  defp task_problems({%{continuous: true} = task, index}, used, world),
    do: {second(world.continuous, index, task) ++ untimed(task) ++ watched(task), used}

  defp task_problems({task, _index}, used, world) do
    {problems, triggers} = trigger(task, world)

    {interval(task, world.continuous) ++ priority(task) ++ problems ++ watched(task),
     MapSet.union(used, triggers)}
  end

  # The first continuous task in line order is the configuration's; each after it is told
  # so, as the conventional family's one continuous task is (p.8).
  defp second({_first, index}, index, _task), do: []

  defp second({first, _index}, _other, task),
    do: [
      diagnostic(
        task.line,
        "#{quoted(task.name)} is a second continuous task: a configuration has one at most, and " <>
          "#{quoted(first.name)}#{where(first)} is its continuous task"
      )
    ]

  # A continuous task has no interval, single or priority (decision 111): it runs every
  # instance no timed task runs, at the lowest priority, once each round.
  defp untimed(task) do
    given =
      for {word, value} <- [single: task.single, interval: task.interval, priority: task.priority],
          value != nil,
          do: "#{quoted(word)}"

    untimed_given(given, task)
  end

  defp untimed_given([], _task), do: []

  defp untimed_given(given, task),
    do: [
      diagnostic(
        task.line,
        "#{quoted(task.name)} is the continuous task, which takes no #{or_listed(given)}: it runs " <>
          "every program instance with no timed task, after the due tasks, as in " <>
          "`task #{example(task.name)} continuous watchdog 200`"
      )
    ]

  defp or_listed([one]), do: one
  defp or_listed([one, two]), do: "#{one} or #{two}"
  defp or_listed([one | rest]), do: "#{one}, " <> or_listed(rest)

  # A watchdog a line can hold, an integer or none, is a diagnostic outside 1 to
  # 2147483647 ms, an interval's range (decision 109): every task has one, 500 ms where it
  # sets none, so 0 is no "no watchdog".
  defp watched(%{watchdog: watchdog}) when watchdog == nil or watchdog in @interval, do: []

  defp watched(%{name: name, watchdog: 0, line: line}),
    do: [
      diagnostic(
        line,
        "the watchdog of #{quoted(name)} is 0: a watchdog is at least 1 ms, and a task that sets " <>
          "none has 500"
      )
    ]

  defp watched(%{name: name, watchdog: watchdog, line: line}) when is_integer(watchdog),
    do: [
      diagnostic(
        line,
        "the watchdog of #{quoted(name)} is #{Logex.Lexer.quoted_number(watchdog)} ms: a watchdog " <>
          "is 1 to 2147483647 ms"
      )
    ]

  defp watched(_task), do: []

  # An interval or a priority a line can hold, an integer or none, is a
  # diagnostic outside its range, in the configuration file's words; anything else was the
  # host's mistake. A task needs an interval, a single or both (M2-6).
  defp interval(%{interval: interval}, _continuous)
       when is_integer(interval) and interval in @interval,
       do: []

  # Its examples name the task only where its name is one a line can declare (§4.10,
  # M2-6), and `t` otherwise. A task with no priority either, where the configuration
  # declares no continuous task, may be meant for it, and is shown it too (M4-2).
  defp interval(%{name: name, single: nil, interval: nil, line: line} = task, continuous),
    do: [
      diagnostic(
        line,
        "task #{quoted(name)} needs an interval or a single, as in " <>
          "`task #{example(name)} interval 10 priority 1` or " <>
          "`task #{example(name)} single estop priority 0`" <>
          or_continuous(task.priority, continuous, name)
      )
    ]

  defp interval(task, _continuous), do: interval(task)

  defp or_continuous(nil, nil, name),
    do: ", or is the continuous task, as in `task #{example(name)} continuous`"

  defp or_continuous(_priority, _continuous, _name), do: ""

  # IEC reads an interval of 0 as no periodic scheduling (rule 2), and MatIEC runs such a
  # task every tick: an instance that runs every cycle has no task (§4.4, "Tasks"), and an
  # event task none at all.
  defp interval(%{name: name, single: single, interval: 0, line: line}) when single != nil,
    do: [
      diagnostic(
        line,
        "the interval of #{quoted(name)} is 0: an interval is at least 1 ms, and a task that " <>
          "runs only on the rising edges of its single is declared without one"
      )
    ]

  defp interval(%{name: name, interval: 0, line: line}),
    do: [
      diagnostic(
        line,
        "the interval of #{quoted(name)} is 0: an interval is at least 1 ms, and an instance " <>
          "that runs every cycle is declared without `with`"
      )
    ]

  defp interval(%{name: name, interval: interval, line: line}) when is_integer(interval),
    do: [
      diagnostic(
        line,
        "the interval of #{quoted(name)} is #{Logex.Lexer.quoted_number(interval)} ms: an interval " <>
          "is 1 to 2147483647 ms"
      )
    ]

  defp interval(_task), do: []

  defp priority(%{priority: priority}) when is_integer(priority) and priority in @priority,
    do: []

  # Its example is a task of its own kind, named as the interval's examples are, with the
  # task's own single and interval where a line can say them (§4.10, M2-6).
  defp priority(%{name: name, priority: nil, line: line} = task),
    do: [
      diagnostic(
        line,
        "task #{quoted(name)} needs a priority, as in " <>
          "`task #{example(name)}#{shown_kind(task)} priority 1" <>
          "#{shown_watchdog(task.watchdog)}`: 0 is the highest"
      )
    ]

  defp priority(%{name: name, priority: priority, line: line}) when is_integer(priority),
    do: [
      diagnostic(
        line,
        "the priority of #{quoted(name)} is #{Logex.Lexer.quoted_number(priority)}: a priority is 0 to 65535, and 0 is " <>
          "the highest"
      )
    ]

  defp priority(_task), do: []

  # RV-33's review (F2): a name past 4,096 bytes, which a refusal cuts, is no name to copy
  # into a line, so the line's example is `t`.
  defp example(name),
    do:
      example_named(
        Declarations.name?(name) and not reserved?(name) and
          byte_size(name) <= @longest_text,
        name
      )

  defp example_named(true, name), do: name
  defp example_named(false, _name), do: "t"

  # A task's kind, as its line says it: a single, an interval or both; one with neither,
  # told so already, is shown the periodic kind.
  defp shown_kind(%{single: nil, interval: interval}), do: " interval #{shown_interval(interval)}"
  defp shown_kind(%{single: single, interval: nil}), do: " single #{shown_single(single)}"

  defp shown_kind(%{single: single, interval: interval}),
    do: " single #{shown_single(single)} interval #{shown_interval(interval)}"

  # After the priority, the task's own watchdog where a line can say it (M4-2), and none
  # where it has none or one out of range, which is told so already.
  defp shown_watchdog(watchdog) when is_integer(watchdog) and watchdog in @interval,
    do: " watchdog #{watchdog}"

  defp shown_watchdog(_watchdog), do: ""

  defp shown_interval(interval) when is_integer(interval) and interval in @interval, do: interval
  defp shown_interval(_interval), do: 10

  defp shown_single(single) when is_binary(single),
    do: single_named(Declarations.name?(single) and not reserved?(single), single)

  defp shown_single(_single), do: "estop"

  defp single_named(true, single), do: single
  defp single_named(false, _single), do: "estop"

  # A task's single (M2-6) names a bool global, located or not (§4.4, "Events"): a name
  # where a global is wanted, read as a connection reads one (§4.7), the did-you-mean among
  # the bool globals, since a dint is never the fix. A name refused already is silent
  # (decision 42), and one no line can say was the host's mistake. `{problems, used}`: a
  # bool global the single names is used. A dint it names is a diagnostic, and a
  # configuration with one gives no warnings, so whether that counts as a use cannot be
  # seen: it counts none.
  defp trigger(%{single: single} = task, world) when is_binary(single),
    do: trigger_of(word?(single), task, world)

  defp trigger(_task, _world), do: {[], MapSet.new()}

  defp trigger_of(false, _task, _world), do: {[], MapSet.new()}

  defp trigger_of(true, task, world),
    do:
      triggered(
        single_reading(
          MapSet.member?(world.silent, task.single),
          String.contains?(task.single, "."),
          task.single,
          world
        ),
        task
      )

  defp single_reading(true, _dotted, _name, _world), do: :skip
  defp single_reading(false, true, name, world), do: dotted(spelled(name), name, :bool, world)

  defp single_reading(false, false, name, world),
    do: single_held(Map.get(world.names, name), name, world)

  defp single_held(nil, name, world), do: {:error, no_trigger(reserved?(name), name, world)}
  defp single_held(held, name, world), do: global_held(held, name, :bool, world)

  defp no_trigger(true, name, world), do: unnamed(true, :global, name, world, :bool)

  defp no_trigger(false, name, world),
    do: untriggered(String.split(name, "[", parts: 2), name, world)

  defp untriggered([array, _subscripts], name, world),
    do: element_named(Map.get(world.names, array), array, name)

  defp untriggered([_whole], name, world),
    do: Declarations.offer(name, world.bools, & &1, "names", &declare(&1, :global, name, :bool))

  defp triggered({:ok, %Global{name: name, type: :bool}}, _task), do: {[], MapSet.new([name])}

  # M5-11: an array of bools is no bool, so it is no single either.
  defp triggered({:ok, %Global{name: name, type: type} = global}, task)
       when is_elementary(type) or is_array(type),
       do:
         {[
            diagnostic(
              task.line,
              "the single of #{quoted(task.name)}, #{quoted(name)}, is #{Declarations.a_type(type)}" <>
                "#{where(global)}: a single is a bool global"
            )
          ], MapSet.new()}

  # A global whose type is the host's mistake, refused already.
  defp triggered({:ok, %Global{name: name}}, _task), do: {[], MapSet.new([name])}

  defp triggered({:error, message}, task),
    do:
      {[diagnostic(task.line, prefixed("the single of #{quoted(task.name)}: ", message))],
       MapSet.new()}

  defp triggered(:skip, _task), do: {[], MapSet.new()}

  # Decision 520 (RV-20): a message whose did-you-mean waits for the last pass is prefixed
  # as it will be made.
  defp prefixed(prefix, {:offer, name, names, {shown, kind}, build}),
    do: Declarations.offer(name, names, shown, kind, &(prefix <> build.(&1)))

  defp prefixed(prefix, message), do: prefix <> message

  # A global's own rules, each a diagnostic at its line: the one judge's (decisions 555,
  # 576 and 577), which `Global.new!/3` reads too.
  defp global(%Global{line: line} = global),
    do: Enum.map(Judge.lines(global), &diagnostic(line, &1))

  defp a_point(location, global), do: Judge.a_point(location, global)

  # Decision 583 (RV-31): a number shown through the one cut a compile makes.
  defp shown_number(v), do: Logex.Lexer.shown_number(v)

  # A value a refusal of check/1's shows, as `inspect/1` does, a long number in it cut
  # (decision 583).
  defp shown(value), do: Logex.Lexer.inspected(value)

  # Published text: M5-11, M6-3, M6-4 and OE-2; docs/organisation.md §4.9; decisions 20, 44,
  # 151, 277 and 311.
  @doc """
  Gives the value of a global before anything sets it.

  It is the `initial` of the global, or the 0 of its type with none, which is 0.0 for a real.
  So an input point and an output point start at 0. A real global holds the value of its type
  that is nearest to its `initial`.

  An array global has a tuple as its value, or a tuple of tuples for more dimensions, as a
  state holds an array. Each element is at the 0 of its type, or at the value of the initial
  list in the sequence of the elements.

  This is the only rule for a new global, as `Logex.Program.initial_env/1` is for a tag:

  - `Logex.Runtime.start/1` starts every global by it.
  - `Logex.Runtime.restart/2` starts every global by it, but not an input point, whose value it
    keeps. At `:warm`, it keeps a retained global too.
  - `Logex.Runtime.start/2` starts every global by it, but not a retained global whose value
    its image holds, of exactly its type and fitting it. An integer for a real becomes the
    nearest real.
  - `Logex.Configuration.Edit` starts each global that it adds by it, at the switch that first
    finds the global missing.

  An edit has these exceptions for a global that the resource holds:

  - A kept global keeps its value until a restart, also with a changed `initial`, which the
    switch reports. A warm restart keeps a retained global.
  - A global that the configuration that starts does not declare is kept unused, until
    assemble or cancel prunes it.
  - An edit adds or removes no input point and no output point while the resource runs. logex
    refuses a change of located I/O.
  - A global that an edit leaves with no driver holds its value, as an output that an edit
    leaves undriven does.

  `initial/1` raises `ArgumentError`, with a fixed message, for these globals:

  - an array with bad sizes
  - an initial value or list that the type does not hold
  - a type that a global cannot have

  It does not check the name, the location or the qualifier. The resource holds only checked
  globals, and applies the same rule without these checks.

      iex> Logex.Configuration.initial(%Logex.Configuration.Global{name: "sp", type: :dint, initial: 1200})
      1200
      iex> Logex.Configuration.initial(%Logex.Configuration.Global{name: "x", type: :bool, at: "panel.i.0"})
      0
  """
  @spec initial(Global.t()) :: integer | float | tuple
  def initial(%Global{type: type, initial: nil}) when is_elementary(type),
    do: Declarations.zero(type)

  # M5-11 (decision 151): an array global starts as a declared array does, each element at
  # its type's zero or its initial list's value in the elements' order, a real's at its
  # nearest, held as a state holds an array, a tuple of tuples. Since the review after
  # Milestone 6 (b6-configuration-6, c4-api-fuzz-8) a global `check/1` would refuse, its
  # sizes or a value of its list, is the host's mistake here too, an ArgumentError naming
  # each, where it raised MatchError or FunctionClauseError, or gave a value of no type.
  def initial(%Global{type: {:array, type, dims} = array, initial: initial} = global)
      when is_elementary(type) and is_list(dims) and dims != [] and
             (initial == nil or is_list(initial)),
      do: initial_sized(sizes_said?(dims), {global, array}, initial)

  # RV-3's review: -0.0, which `check/1` refuses (a5-data-model-8), in its words, where
  # initial/1 gave it.
  def initial(%Global{name: name, type: type, initial: initial})
      when type in @reals and initial === -0.0,
      do: raise(ArgumentError, Judge.minus_zero(name))

  # M5-10 (decision 150): a real global's initial value is held as its nearest value, a
  # `real`'s rounded to a single, an integer one as the real it is, one past its range the
  # host's mistake.
  def initial(%Global{type: type, initial: initial} = global)
      when type in @reals and is_number(initial),
      do: real_initial(Declarations.holds?(type, initial), global)

  def initial(%Global{type: type, initial: initial} = global)
      when is_elementary(type) and is_integer(initial),
      do: integer_initial(Declarations.holds?(type, initial), global)

  def initial(other), do: no_global(other)

  defp no_global(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Configuration.Global{} whose initial value is an integer, a real's a " <>
          "number, or nil, " <>
          "got: #{Logex.Lexer.inspected(other)}"
      )

  defp sizes_said?(dims), do: Judge.sized?(dims)

  defp initial_sized(false, {global, _array}, _initial), do: no_global(global)

  defp initial_sized(true, {global, array}, initial),
    do:
      initial_judged(
        Declarations.array_misfits(global.name, array, nil),
        {global, array},
        initial
      )

  # RV-3's review: an improper list, `[1 | 2]`, is no list of the array's size, told so,
  # where `length/1` raised the BEAM's own words.
  defp initial_judged([], {_global, {:array, _type, dims} = array}, initial),
    do: initial_array(sized?(initial, Logex.Array.size(dims)), array, initial)

  defp initial_judged(misfits, _at, _initial),
    do: raise(ArgumentError, Enum.join(misfits, "\n"))

  defp sized?(nil, _size), do: true
  defp sized?(initial, size), do: proper_length(initial, 0) == size

  defp proper_length([], n), do: n
  defp proper_length([_element | rest], n), do: proper_length(rest, n + 1)
  defp proper_length(_improper, _n), do: -1

  defp initial_array(true, array, nil), do: Logex.Array.started(array, nil)

  # A real element's -0.0 is no value a real holds (decision 150), as `check/1` tells it.
  defp initial_array(true, {:array, type, _dims} = array, initial),
    do: listed_initial(Enum.reject(initial, &element_held?(type, &1)), array, initial)

  defp initial_array(false, array, initial),
    do:
      raise(
        ArgumentError,
        "expected an initial list of #{Logex.Array.size(elem(array, 2))} values for " <>
          "#{Declarations.a_type(array)}, got: #{Logex.Lexer.inspected(initial, charlists: :as_lists)}"
      )

  defp element_held?(type, value) when type in @reals and value === -0.0, do: false
  defp element_held?(type, value), do: Declarations.holds?(type, value)

  defp listed_initial([], array, initial), do: Logex.Array.started(array, initial)

  defp listed_initial([_misfit | _], {:array, type, _dims} = array, initial),
    do:
      raise(
        ArgumentError,
        "expected an initial list of values for #{Declarations.a_type(array)}, each a value " <>
          "#{Declarations.a_type(type)} holds, got: #{Logex.Lexer.inspected(initial, charlists: :as_lists)}"
      )

  defp real_initial(true, %Global{type: type, initial: initial}),
    do: Logex.Real.nearest(type, initial)

  defp real_initial(false, global), do: misfit_initial(global)

  defp integer_initial(true, %Global{initial: initial}), do: initial
  defp integer_initial(false, global), do: misfit_initial(global)

  defp misfit_initial(%Global{name: name, type: type, initial: initial}),
    do:
      raise(
        ArgumentError,
        "global #{label(name)} is #{Declarations.a_type(type)}: " <>
          Declarations.literal_misfit(type, initial, Logex.Lexer.quoted_number(initial))
      )

  # Published text: M4-2; decisions 109 to 111 and 129.
  @doc """
  Gives the watchdog of a task, in ms: its `watchdog`, or 500 if it sets none.

  This is the only rule for it, as `initial/1` is for a global. Every task has a watchdog. That
  of the continuous task limits each of its rounds. `Logex.Runner` reads the watchdog at each
  step that it times. `Logex.Runtime` reads no clock, so it reads no watchdog.
  `Logex.Configuration.Edit` reports a change of it.

  A watchdog outside 1 to 2147483647 ms is a diagnostic of `check/1`. A task that no check
  passed, with such a watchdog, is an error of the host, and `watchdog/1` raises
  `ArgumentError`.

      iex> Logex.Configuration.watchdog(%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1})
      500
      iex> Logex.Configuration.watchdog(%Logex.Configuration.Task{name: "main", continuous: true, watchdog: 200})
      200
  """
  @spec watchdog(Logex.Configuration.Task.t()) :: 1..2_147_483_647
  def watchdog(%Logex.Configuration.Task{watchdog: nil}), do: 500

  def watchdog(%Logex.Configuration.Task{watchdog: watchdog}) when watchdog in @interval,
    do: watchdog

  def watchdog(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Configuration.Task{} whose watchdog is 1 to 2147483647 ms or " <>
          "nil, got: " <> Logex.Lexer.inspected(other)
      )

  # Published text: docs/organisation.md §4.5.
  @doc """
  Gives the parts of a location: `{:ok, {device, "i" | "q", address}}`, or `:error` for
  anything else.

  A location is `<device>.i.<address>` or `<device>.q.<address>`, and the lexer reads it as 1
  token, as `panel.q.0` is.

  The device is a name. The `i` or `q` is lowercase. The address is 1 or more whole numbers
  with no leading 0. The leftmost number is the highest level. So an address has 1 spelling.
  A runner routes a point by these parts.

      iex> Logex.Configuration.location("panel.q.0")
      {:ok, {"panel", "q", [0]}}
      iex> Logex.Configuration.location("panel.x.0")
      :error
      iex> Logex.Configuration.location("panel.i.00")
      :error
  """
  @spec location(term) :: {:ok, {String.t(), String.t(), Logex.IO.address()}} | :error
  def location(at), do: Judge.location(at)

  # A location's parts as written (the one judge's): `{:ok, address}`, `{:respell,
  # address}` or `:error`, which a name with `.` parts is told by too.
  defp spelled(at), do: Judge.spelled(at)

  # A location in its one spelling.
  defp spelling(address), do: Judge.spelling(address)

  # Each location a global is at, refused where it is no location or is not written in
  # its one spelling. A global that keeps its name takes its address, where no other
  # global holds it and no other device's name differs from its device's only in case,
  # which would make two devices of what is likely one; a global refused for its name has
  # its location checked, but takes nothing: one mistake, one message. A location the
  # lexer does not read as one token is the host's mistake, refused already.
  defp located(globals, kept) do
    {points, _devices, problems} =
      globals
      |> Enum.with_index()
      |> Enum.sort_by(fn {global, _index} -> line_key(global) end)
      |> Enum.reduce({%{}, %{}, []}, fn {global, index}, acc ->
        at(word?(global.at), global, MapSet.member?(kept, {:global, index}), acc)
      end)

    {points, Enum.reverse(problems)}
  end

  defp at(false, _global, _keeps, acc), do: acc
  defp at(true, global, keeps, acc), do: placed(Judge.placed(global.at), global, keeps, acc)

  # A location refused is told at its global's line, in the one judge's words (decision
  # 577), a global's own name refused or not; one that is a location is taken by a global
  # that keeps its name.
  defp placed({:refused, message}, global, _keeps, acc), do: noted(acc, global.line, message)
  defp placed({:ok, _address}, _global, false, acc), do: acc

  defp placed({:ok, {device, _io, _fields} = address}, global, true, {_, devices, _} = acc),
    do: device(Map.get(devices, String.downcase(device)), address, global, acc)

  defp device(
         nil,
         {device, _io, _fields} = address,
         %Global{type: type} = global,
         {points, devices, problems}
       )
       when not is_array(type),
       do:
         address(
           Map.get(points, address),
           address,
           global,
           {points, Map.put(devices, String.downcase(device), {device, global}), problems}
         )

  defp device(nil, {device, _io, _fields} = address, global, {points, devices, problems}),
    do:
      occupied(
        address,
        global,
        {points, Map.put(devices, String.downcase(device), {device, global}), problems}
      )

  defp device(
         {device, _first},
         {device, _io, _fields} = address,
         %Global{type: type} = global,
         acc
       )
       when not is_array(type),
       do: address(Map.get(elem(acc, 0), address), address, global, acc)

  defp device({device, _first}, {device, _io, _fields} = address, global, acc),
    do: occupied(address, global, acc)

  defp device({other, first}, {device, _io, _fields}, global, acc),
    do:
      noted(
        acc,
        global.line,
        "the device #{quoted(device)} and the device #{quoted(other)} of #{quoted(first.name)}#{where(first)} " <>
          "differ only in case: device names are case-sensitive, so these would be two devices"
      )

  # M5-13 (decision 156): a located array occupies an address an element, each element a
  # point of its own, a global named by the element's name, `temps[3]`, at its own address,
  # so that a location in a connection names the element, and an element that overlaps
  # another point is told both names, once for each point it overlaps: an array laid over
  # another is one message, at the first element they share, naming the range it takes.
  # An array whose sizes are refused takes no address: one mistake, one message.
  defp occupied(address, %Global{type: type} = global, acc),
    do: sized(Declarations.array_misfits(global.name, type, nil), address, global, acc)

  defp sized([], {device, io, fields}, %Global{type: {:array, type, dims}} = global, acc) do
    {acc, _told} =
      Logex.Array.points(global.name, dims, fields)
      |> Enum.reduce({acc, MapSet.new()}, fn {_index, name, at}, {acc, told} ->
        address = {device, io, at}
        element = %Global{global | name: name, type: type, at: spelling(address)}
        overlapping(Map.get(elem(acc, 0), address), address, {element, global}, {acc, told})
      end)

    acc
  end

  defp sized(_misfits, _address, _global, acc), do: acc

  defp overlapping(nil, address, {element, _global}, {{points, devices, problems}, told}),
    do: {{Map.put(points, address, element), devices, problems}, told}

  defp overlapping(first, _address, {element, global}, {acc, told}),
    do: overlapped(MapSet.member?(told, owner(first)), first, {element, global}, {acc, told})

  defp overlapped(true, _first, _element, state), do: state

  defp overlapped(false, first, {element, global}, {acc, told}),
    do:
      {noted(
         acc,
         global.line,
         "#{quoted(element.name)} is at #{quoted(element.at)}, where #{quoted(first.name)} already is" <>
           "#{where(first)}: a location holds one global, and #{quoted(global.name)} is " <>
           "#{a_point(location(global.at), global)}"
       ), MapSet.put(told, owner(first))}

  # The global a point belongs to, an element's its array's.
  defp owner(%Global{name: name}), do: hd(:binary.split(name, "["))

  defp address(nil, address, global, {points, devices, problems}),
    do: {Map.put(points, address, global), devices, problems}

  defp address(first, _address, global, acc),
    do:
      noted(
        acc,
        global.line,
        "#{quoted(global.name)} is at #{quoted(global.at)}, where #{quoted(first.name)} already is" <>
          "#{where(first)}: a location holds one global"
      )

  defp noted({points, devices, problems}, line, message),
    do: {points, devices, [diagnostic(line, message) | problems]}

  # What the connections are checked against: the names, those not to report, the
  # globals at each address, and each instance that can run with its program, by name.
  defp world(space, points, programs),
    do: %{
      names: space.names,
      silent: space.silent,
      points: points,
      runnable: runnable(space.names, programs),
      instances: names_of(space.names, :instance),
      globals: names_of(space.names, :global),
      tasks: names_of(space.names, :task)
    }

  defp names_of(names, kind), do: Enum.sort(for {name, {^kind, _line, _}} <- names, do: name)

  # The instances that keep their names and can run, each with its program: its type a
  # name that is no keyword, of a program given.
  defp runnable(names, programs),
    do:
      for(
        {name, {:instance, _line, %Instance{type: type} = instance}} <- names,
        Declarations.name?(type) and not reserved?(type),
        {:ok, program} <- [Map.fetch(programs, type)],
        into: %{},
        do: {name, {instance, program}}
      )

  # What is wrong with each instance's type, then its task.
  defp runs(instances, programs, world),
    do: Enum.flat_map(instances, &(of_type(word?(&1.type), &1, programs) ++ on_task(&1, world)))

  # A type the lexer does not read as one name is the host's mistake, refused already.
  defp of_type(false, _instance, _programs), do: []

  defp of_type(true, %Instance{type: type} = instance, programs),
    do: type_named(String.contains?(type, "."), reserved?(type), instance, programs)

  defp type_named(true, _reserved, instance, _programs),
    do: [
      diagnostic(
        instance.line,
        "#{quoted(instance.type)} cannot name a program type: a type is named by its file, " <>
          "`motor.ld` for `motor`, and " <> rule()
      )
    ]

  defp type_named(false, true, instance, _programs),
    do: [
      diagnostic(
        instance.line,
        "#{quoted(instance.type)} is a keyword and cannot name a program type"
      )
    ]

  defp type_named(false, false, instance, {programs, given}),
    do: typed(Map.has_key?(programs, instance.type), instance, {programs, given})

  defp typed(true, _instance, _programs), do: []

  # A program given under this name but refused has its own message, and an instance of it
  # cannot run: one mistake, one message.
  defp typed(false, instance, {programs, given}),
    do: unknown_type(MapSet.member?(given, instance.type), instance, programs)

  defp unknown_type(true, _instance, _programs), do: []

  defp unknown_type(false, instance, programs) do
    names = Enum.sort(Map.keys(programs))
    unknown = "unknown program type #{quoted(instance.type)}"

    [
      diagnostic(
        instance.line,
        Declarations.offer(
          instance.type,
          names,
          & &1,
          "program types",
          &types_hint(unknown, &1, names)
        )
      )
    ]
  end

  defp types_hint(message, "", []), do: message <> ": no program types were given"

  defp types_hint(message, "", names),
    do:
      {message, :types,
       fn -> ": the types given are " <> Declarations.named(names, &"#{quoted(&1)}") end}

  defp types_hint(message, suggestion, _names), do: message <> suggestion

  # An instance's task: one the configuration declares, unless its name was refused, which
  # is reported once.
  defp on_task(%Instance{task: nil}, _world), do: []

  defp on_task(%Instance{task: task} = instance, world),
    do: task_word(word?(task), instance, world)

  # A task the lexer does not read as one name is the host's mistake, refused already.
  defp task_word(false, _instance, _world), do: []

  defp task_word(true, %Instance{task: task} = instance, world),
    do: task_held(MapSet.member?(world.silent, task), Map.get(world.names, task), instance, world)

  defp task_held(true, _held, _instance, _world), do: []
  defp task_held(false, {:task, _line, _ref}, _instance, _world), do: []

  defp task_held(false, {kind, line, _ref}, instance, _world),
    do: [
      diagnostic(
        instance.line,
        "#{quoted(instance.task)} is #{a(kind)}#{at_line(line)}, not a task"
      )
    ]

  defp task_held(false, nil, %Instance{task: task} = instance, world),
    do: [diagnostic(instance.line, no_task(String.contains?(task, "."), task, world))]

  # A name with `.` parts after `with` is no task's: a task's name has none, so it is told
  # that, never a global's or a member's reading (§4.7).
  defp no_task(true, task, world) do
    dotted =
      "no task #{quoted(task)}: a task's name has no `.`, which is kept for a path and a location"

    Declarations.offer(task, world.tasks, & &1, "names", &(dotted <> &1))
  end

  defp no_task(false, task, world), do: no_named(:task, task, world, nil)

  # Decision 636 (RV-34): a list of names a diagnostic gives, a program's var_inputs and
  # var_outputs, the var_inputs left unconnected, the types given or the files a type's
  # mistakes are cited in, tells the first hundred and a count, each quoted only among the
  # hundred (`Logex.Declarations.named/4`).
  defp listed(names), do: Declarations.named(names, &"#{quoted(&1)}")

  # The connections, in line order, each checked against its instance's program and the
  # globals. One problem is reported per connection, the first; a var_input with a
  # connection that names it, whatever its other end, counts as connected, and a global as
  # driven only by a good one, so one mistake is one message. A connection whose instance
  # or member is the host's mistake is refused already, and names no var_input: a bad name
  # is not recovered. A broken connection line, `wired`, connects its var_input, so a
  # later connection to it is not a second source, though its own source is checked.
  #
  # The wiring: each var_input connected, `{instance, member}` to its first connection or
  # `:broken`; each global driven, to its driver; and each global a connection names.
  defp wiring(connections, world, wired) do
    inputs =
      Map.new(wired, fn {:declared, _line, %{instance: instance, member: member}} ->
        {{instance, member}, :broken}
      end)

    {wiring, problems} =
      Enum.reduce(
        connections,
        {%{inputs: inputs, driven: %{}, parts: %{}, used: MapSet.new()}, []},
        &connect(&1, &2, world)
      )

    {wiring, Enum.reverse(problems)}
  end

  defp connect(%Connection{} = connection, acc, world),
    do: connect_ends(ends?(connection), connection, acc, world)

  defp connect_ends(false, _connection, acc, _world), do: acc

  defp connect_ends(true, connection, acc, world),
    do: on_instance(instance_of(connection, world), connection, acc, world)

  # The instance a connection begins with: one that can run; one whose line was refused,
  # whose connections are not checked; one whose program did not compile, whose far ends
  # alone are checked (decision 599); or a name that names no instance.
  defp instance_of(%Connection{instance: name} = connection, world),
    do:
      instance_held(
        MapSet.member?(world.silent, name),
        Map.get(world.names, name),
        connection,
        world
      )

  defp instance_held(true, _held, _connection, _world), do: :skip

  defp instance_held(false, {:instance, _line, _ref}, connection, world),
    do: running(Map.fetch(world.runnable, connection.instance))

  defp instance_held(false, {kind, line, _ref}, connection, _world),
    do: {:error, "#{quoted(connection.instance)} is #{a(kind)}#{at_line(line)}, not an instance"}

  # A connection line that begins with a location reads it as an instance's member, so
  # where no instance has that name, the message names the location reading (§4.7).
  defp instance_held(false, nil, connection, world),
    do: no_instance(spelled("#{connection.instance}.#{connection.member}"), connection, world)

  defp running({:ok, {instance, program}}), do: {:ok, instance, program}

  # Decision 599: an instance of a program type that did not compile, or that no program
  # was given for, has no member to check, but its connection's far end is checked still,
  # so that the configuration's own mistakes are told beside the compile's.
  defp running(:error), do: :unbuilt

  defp no_instance(:error, connection, world),
    do: {:error, no_named(:instance, connection.instance, world, nil)}

  defp no_instance(_location, connection, _world),
    do:
      {:error,
       "#{quoted("#{connection.instance}.#{connection.member}")} is a location, written only after `at` " <>
         "on a `var_global` line: a connection begins with an instance's var_input or " <>
         "var_output, as in `m1.start`"}

  # A name declared nowhere: a keyword, which names nothing in a configuration file, so
  # no message advises declaring one; a near name; or how to declare it.
  defp no_named(kind, name, world, type),
    do: unnamed(reserved?(name), kind, name, world, type)

  defp unnamed(true, kind, name, _world, _type),
    do:
      "no #{noun(kind)} #{quoted(name)}: #{quoted(name)} is a keyword of a configuration file, and " <>
        "nothing in one is named so"

  # M5-11: a name with a subscript, `ws[0]`, where a global is wanted whole, a task's
  # single, names no global (decision 223), and no line declares one so; a
  # connection's far end takes an element since decision 223 (element_global/4).
  defp unnamed(false, :global, name, world, type),
    do: subscripted(String.split(name, "[", parts: 2), name, world, type)

  defp unnamed(false, kind, name, world, type),
    do:
      Declarations.offer(name, known(world, kind), & &1, "names", &declare(&1, kind, name, type))

  defp subscripted([array, _subscripts], name, world, _type),
    do: element_named(Map.get(world.names, array), array, name)

  defp subscripted([_whole], name, world, type),
    do:
      Declarations.offer(
        name,
        known(world, :global),
        & &1,
        "names",
        &declare(&1, :global, name, type)
      )

  defp element_named({:global, _line, %Global{type: type} = global}, array, name)
       when is_array(type),
       do:
         "#{quoted(name)} names an element of #{quoted(array)}, #{Declarations.a_global(type)}" <>
           "#{where(global)}: a global is named here whole, never by one of its elements"

  # M6-3's review: an element of a keyword, `retain[0]`, is told the word is a keyword, as
  # the word alone is.
  defp element_named(nil, array, name), do: keyword_element(reserved?(array), array, name)

  defp element_named(_none, _array, name), do: whole_only(name)

  defp keyword_element(true, array, name), do: keyword_named(array, name)
  defp keyword_element(false, _array, name), do: whole_only(name)

  defp keyword_named(array, name),
    do:
      "no global #{quoted(name)}: #{quoted(array)} is a keyword of a configuration file, and nothing in " <>
        "one is named so"

  defp whole_only(name),
    do: "no global #{quoted(name)}: a global is named here whole, never by one of its elements"

  # RV-33's review (F2): a name past 4,096 bytes, which a refusal cuts, is no name to copy
  # into a line, so its message gives no line to declare it, as a long number's gives none.
  # A name in a line to copy: whole to 4,096 bytes, and past them its cut start, `aaaa…`.
  defp copied(text) when byte_size(text) > @longest_text, do: Logex.Lexer.cut_start(text)
  defp copied(text), do: text

  defp declare("", kind, name, _type) when byte_size(name) > @longest_text,
    do: "no #{noun(kind)} #{quoted(name)}"

  # Decision 599: the far end of an instance whose program did not compile, whose member's
  # type is not known, is advised no type.
  defp declare("", :global, name, nil),
    do: "no global #{quoted(name)}: declare it on a `var_global` line"

  defp declare("", :global, name, type),
    do:
      "no global #{quoted(name)}: declare it, as in #{quoted("var_global #{name} #{written_type(type)}")}"

  defp declare("", :instance, name, _type),
    do: "no instance #{quoted(name)}: declare it, as in #{quoted("program #{name} motor")}"

  defp declare("", :task, name, _type),
    do:
      "no task #{quoted(name)}: declare it with a `task` line, as in " <>
        "#{quoted("task #{name} interval 10 priority 1")}"

  defp declare(suggestion, kind, name, _type),
    do: "no #{noun(kind)} #{quoted(name)}" <> suggestion

  defp noun(:global), do: "global"
  defp noun(:instance), do: "instance"
  defp noun(:task), do: "task"

  defp known(world, :global), do: world.globals
  defp known(world, :instance), do: world.instances
  defp known(world, :task), do: world.tasks

  defp on_instance(:skip, _connection, acc, _world), do: acc

  defp on_instance(:unbuilt, connection, acc, world),
    do: far_end(other_end(connection.to), connection, acc, world)

  defp on_instance({:error, message}, connection, acc, _world),
    do: problem(acc, connection, message)

  defp on_instance({:ok, instance, program}, connection, acc, world),
    do:
      of_member(
        member_tag(program, connection),
        instance,
        program,
        connection,
        acc,
        world
      )

  # A far end alone, its member's type unknown: a name where a global is wanted is read as
  # any connection's is; a constant has nothing to check without the type it fills. The
  # configuration is refused already, so nothing here counts as a use or a drive.
  defp far_end(:global, connection, acc, world),
    do: far_global(global_of(connection.to, nil, world), connection, acc)

  defp far_end(_constant_or_junk, _connection, acc, _world), do: acc

  defp far_global({:ok, _global}, _connection, acc), do: acc
  defp far_global({:error, message}, connection, acc), do: problem(acc, connection, message)
  defp far_global(:skip, _connection, acc), do: acc

  # M5-11 (decision 151, §4.12): a connection names an array var_input or var_output whole,
  # `m1.temps`, or an element of one by literal subscripts, `m1.temps[3]`, read as the tag
  # of its element's type under its element's name, `temps[3]` by its subscripts' values.
  # RV-2's review: a member ending in a bracket that is no one word and one pair of
  # brackets closing it, `[0]` of `k1.[0]`, or that has a `.` part, `o[1].[2]` or `a.[0]`,
  # names no element: it is told as any member its program does not declare, too deep where
  # it has a `.` part, as `k1.a.3` is.
  defp member_tag(program, %Connection{member: member} = connection)
       when binary_part(member, byte_size(member) - 1, 1) == "]",
       do: element_tag(undotted(member), program, "#{connection.instance}.#{member}")

  defp member_tag(program, %Connection{member: member}), do: Map.fetch(program.tags, member)

  defp undotted(member), do: undotted(:binary.match(member, "."), member)

  defp undotted(:nomatch, member), do: Logex.Name.element(member)
  defp undotted(_dot, _member), do: nil

  defp element_tag(nil, _program, _member), do: :error

  defp element_tag({array, subscripts}, program, member),
    do: element_of_tag(Map.fetch(program.tags, array), {array, subscripts}, program, member)

  defp element_of_tag(:error, {array, _subscripts}, program, _member),
    do: {:element, "#{quoted(program.name)} declares no #{quoted(array)}"}

  defp element_of_tag({:ok, %Tag{type: {:array, type, dims}} = tag}, {_, subscripts}, _p, member),
    do:
      subscripted(
        Enum.map(subscripts, &Logex.Name.subscript/1),
        {tag, type, dims},
        member
      )

  defp element_of_tag({:ok, %Tag{} = tag}, {array, _subscripts}, program, member),
    do:
      {:element,
       "#{quoted(member)} names an element of #{quoted(array)}, but #{quoted(array)} is " <>
         "#{shown_type(tag.type)}#{in_type(tag.line, program)}, no array"}

  defp subscripted(subscripts, {tag, type, dims}, member) do
    tags = for {:tag, name} <- subscripts, do: name
    literal = for {:literal, n} <- subscripts, do: n
    element_index(tags, {literal, subscripts}, {tag, type, dims}, member)
  end

  defp element_index([name | _], _subscripts, _array, member),
    do:
      {:element,
       "#{quoted(member)}'s subscript #{quoted(name)} is a tag's name: a connection names an element by " <>
         "literal subscripts, as in #{quoted("#{elem(Logex.Name.element(member), 0)}[0]")}"}

  defp element_index([], {index, _}, {tag, _type, dims}, member)
       when length(index) != length(dims),
       do:
         {:element,
          "#{quoted(member)} names an element of #{quoted(tag.name)}, #{Declarations.a_type(tag.type)}, " <>
            "by #{length(index)} subscript#{plural(length(index))}, where it takes " <>
            "#{length(dims)}, one a dimension"}

  defp element_index([], {index, _}, {tag, type, dims}, member),
    do:
      in_bounds(
        Enum.find(Enum.zip(index, dims), fn {i, n} -> i < 0 or i >= n end),
        index,
        {tag, type},
        member
      )

  defp in_bounds(nil, index, {tag, type}, _member),
    do: {:ok, %{tag | name: Logex.Array.name(tag.name, index), type: type}}

  defp in_bounds({i, n}, _index, {tag, _type}, member),
    do:
      {:element,
       "#{quoted(member)}'s subscript #{quoted(i)} is outside 0 to #{n - 1}: #{quoted(tag.name)} is " <>
         "#{Declarations.a_type(tag.type)}"}

  defp plural(1), do: ""
  defp plural(_n), do: "s"

  # A type as a message names it, an instance's by its type.
  defp shown_type(type) when is_elementary(type) or is_array(type), do: Declarations.a_type(type)
  defp shown_type(type), do: Declarations.instance_of(type)

  # A type as a declaration line writes it, `dint` or `int[8]`.
  defp written_type({:array, type, dims}),
    do: "#{Declarations.word(type)}[#{Enum.join(dims, ",")}]"

  defp written_type(type), do: "#{type}"

  defp of_member({:ok, %Tag{section: :var_input} = tag}, _i, _p, connection, acc, world),
    do: input(connection, tag, acc, world)

  defp of_member({:ok, %Tag{section: :var_output} = tag}, _i, _p, connection, acc, world),
    do: output(other_end(connection.to), connection, tag, acc, world)

  # M2-4: a var_external reaches its global itself, so no connection names it.
  defp of_member({:ok, %Tag{section: :var_external}}, _i, program, connection, acc, _world),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is a var_external of #{quoted(program.name)}, " <>
          "which reaches the global #{quoted(connection.member)} itself: only a var_input or " <>
          "var_output connects"
      )

  defp of_member({:ok, %Tag{section: section}}, _instance, program, connection, acc, _world),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is internal to #{quoted(program.name)} " <>
          "(declared #{quoted(section)}): only a var_input or var_output connects"
      )

  defp of_member({:ok, _not_a_tag}, _instance, program, connection, acc, _world),
    do: problem(acc, connection, declares_no(connection, program))

  defp of_member({:element, message}, _instance, _program, connection, acc, _world),
    do: problem(acc, connection, message)

  defp of_member(:error, _instance, program, connection, acc, _world),
    do: unknown_member(String.contains?(connection.member, "."), program, connection, acc)

  defp unknown_member(true, _program, connection, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} goes too deep: a connection names an " <>
          "instance's var_input or var_output, as in #{quoted("#{connection.instance}.start")}"
      )

  defp unknown_member(false, program, connection, acc) do
    names = for {name, %Tag{section: s}} <- program.tags, s in [:var_input, :var_output], do: name
    names = Enum.sort(names)

    declares_no = declares_no(connection, program)

    problem(
      acc,
      connection,
      Declarations.offer(
        connection.member,
        names,
        & &1,
        "members",
        &connects(declares_no, &1, names, program.name)
      )
    )
  end

  defp declares_no(connection, program),
    do:
      "#{quoted(connection.instance)} runs #{quoted(program.name)}, which declares no #{quoted(connection.member)}"

  defp connects(message, "", [], _type), do: message <> ": it has no var_input or var_output"

  defp connects(message, "", names, type),
    do:
      {message, {:members, type},
       fn -> ": its var_inputs and var_outputs are " <> listed(names) end}

  defp connects(message, suggestion, _names, _type), do: message <> suggestion

  defp problem({wiring, problems}, connection, message),
    do: {wiring, [diagnostic(connection.line, message) | problems]}

  # A var_input: connected once, to a global of its type or a constant that fits it.
  defp input(connection, tag, {wiring, problems}, world) do
    key = {connection.instance, tag.name}
    first = first_source(Logex.Name.element(tag.name), wiring.inputs, key)

    sourced(
      first,
      key,
      connection,
      tag,
      {%{wiring | inputs: parted(key, wiring.inputs, connection)}, problems},
      world
    )
  end

  # M5-11: an array var_input has one source whole, or one for each element: an element's
  # is its array's where the array is connected whole, and an array's the first of its
  # elements' where any is connected, kept under `{:elements, instance, array}`.
  defp first_source({array, _subscripts}, inputs, {instance, _element} = key),
    do: Map.get(inputs, key) || Map.get(inputs, {instance, array})

  defp first_source(nil, inputs, {instance, name} = key),
    do: Map.get(inputs, key) || Map.get(inputs, {:elements, instance, name})

  defp parted({instance, name}, inputs, connection),
    do: element_part(Logex.Name.element(name), instance, inputs, connection)

  defp element_part({array, _subscripts}, instance, inputs, connection),
    do: Map.put_new(inputs, {:elements, instance, array}, connection)

  defp element_part(nil, _instance, inputs, _connection), do: inputs

  defp sourced(nil, key, connection, tag, {wiring, problems}, world),
    do:
      source(
        other_end(connection.to),
        connection,
        tag,
        {%{wiring | inputs: Map.put(wiring.inputs, key, connection)}, problems},
        world
      )

  # Its first connection is a broken line, reported there: this one is no second source,
  # but its own source is checked.
  defp sourced(:broken, _key, connection, tag, acc, world),
    do: source(other_end(connection.to), connection, tag, acc, world)

  defp sourced(first, key, connection, tag, acc, world),
    do:
      already(
        parted?(first.member) == parted?(connection.member),
        first,
        {key, connection, tag},
        acc,
        world
      )

  defp parted?(member), do: Logex.Name.element(member) != nil

  defp already(false, %Connection{member: member} = first, {_key, connection, _tag}, acc, _world),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is already connected, by " <>
          "#{quoted("#{connection.instance}.#{member}")} to #{end_label(first.to)}#{where(first)}: a " <>
          "var_input has one source, an array whole or each of its elements"
      )

  defp already(true, first, {_key, connection, _tag}, acc, _world),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is already connected, to " <>
          "#{end_label(first.to)}#{where(first)}: a var_input has one source"
      )

  defp end_label(to) when is_binary(to) or is_integer(to), do: "#{quoted(to)}"
  defp end_label(to) when is_float(to), do: "#{quoted(Float.to_string(to))}"
  defp end_label(to), do: shown(to)

  defp source(:global, connection, tag, acc, world),
    do: read_global(global_of(connection.to, tag.type, world), connection, tag, acc)

  # M5-11: a constant is one value, so it fills an element, never an array whole.
  defp source(:constant, connection, %Tag{type: type} = tag, acc, _world) when is_array(type),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is #{Declarations.a_type(type)}, and " <>
          "the constant #{Logex.Lexer.quoted_number(connection.to)} is one value: connect it to a global " <>
          "array of its sizes, or each element to a constant, " <>
          each_constant(
            Logex.Lexer.long_number?(connection.to),
            "#{connection.instance}.#{Logex.Array.name(tag.name, Enum.map(elem(type, 2), fn _ -> 0 end))}",
            connection.to
          )
      )

  defp source(:constant, %Connection{to: to} = connection, %Tag{type: type} = tag, acc, _world),
    do: constant(Declarations.holds?(type, to), connection, tag, acc)

  defp source(:junk, _connection, _tag, acc, _world), do: acc

  # The line an element's connection is written in, its constant in it; RV-31's review
  # (F5): with a long constant, which a message quotes cut, the element alone, so that no
  # line to copy holds a cut number.
  # A line to copy: the constant whole to 10,000 characters, as decision 584 has it, and
  # the element's name its cut start past 4,096 bytes (RV-33's review, F2).
  defp each_constant(false, element, to),
    do: "as in `#{copied(element)} #{shown_number(to)}`"

  defp each_constant(true, element, _to), do: "the first #{quoted(element)}"

  defp constant(true, _connection, _tag, acc), do: acc

  defp constant(false, connection, %Tag{type: type}, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is #{Declarations.a_type(type)}: " <>
          Declarations.literal_misfit(
            type,
            connection.to,
            Logex.Lexer.quoted_number(connection.to)
          )
      )

  # A global whose type is the host's mistake is refused already: one mistake, one message.
  defp read_global({:ok, %Global{type: type} = global}, _connection, _tag, acc)
       when not is_elementary(type) and not is_array(type),
       do: used(acc, global)

  # M5-3 (decision 159): a connection's copy-in widens as an instruction's source does, so
  # the global's type is the var_input's or one Ed 3 Figure 11 widens into it.
  defp read_global({:ok, global}, connection, tag, acc),
    do:
      same_type(
        widens?(global.type, tag.type),
        {global.type, tag.type},
        {global, connection, tag},
        used(acc, global)
      )

  defp read_global({:error, message}, connection, _tag, acc),
    do: problem(acc, connection, message)

  defp read_global(:skip, _connection, _tag, acc), do: acc

  # M5-11 (decisions 151 and 159): an array connects to an array of its sizes, each element
  # widening as a value does, and to nothing else.
  defp widens?({:array, from, dims}, {:array, to, dims}), do: Declarations.widens?(from, to)
  defp widens?(from, to) when is_array(from) or is_array(to), do: false
  defp widens?(from, to), do: Declarations.widens?(from, to)

  # An element of a global array, `speeds[1]`, is a use of its array (decision 223).
  defp used({wiring, problems}, global),
    do: {%{wiring | used: MapSet.put(wiring.used, array_of(global.name))}, problems}

  defp array_of(name), do: hd(:binary.split(name, "["))

  defp same_type(true, _types, _ends, acc), do: acc

  defp same_type(false, {from, to}, {global, connection, tag}, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is #{type_word(tag.type)}, but " <>
          "#{quoted(global.name)} is #{Declarations.a_type(global.type)}#{where(global)}" <>
          unwidened(Declarations.conversion(from, to), from, to)
      )

  # Two integer types a connection cannot widen between are told the conversion, which a
  # program makes, since a connection converts nothing (M5-3, decision 159).
  defp unwidened(nil, _from, _to), do: ""

  defp unwidened(conversion, from, to),
    do:
      ": #{Declarations.a_type(from)} does not widen into #{Declarations.a_type(to)}, and a " <>
        "connection converts nothing: convert it inside the program, with #{quoted(conversion)}"

  # A var_input or var_output that holds an instance is the host's mistake, refused before
  # any diagnostic (decision 169), so a connected member's type is elementary here.
  defp type_word(type), do: Declarations.a_type(type)

  # What a name where a global is wanted reads as: a global; nothing to report, its name
  # refused already; or a mistake, each reading named (§4.7). `type` is the member's, for
  # the advice to declare one.
  defp global_of(name, type, world),
    do:
      reading(MapSet.member?(world.silent, name), String.contains?(name, "."), name, type, world)

  defp reading(true, _dotted, _name, _type, _world), do: :skip

  defp reading(false, false, name, type, world),
    do: global_held(Map.get(world.names, name), name, type, world)

  defp reading(false, true, name, type, world), do: dotted(spelled(name), name, type, world)

  defp global_held({:global, _line, %Global{} = global}, _name, _type, _world),
    do: {:ok, global}

  defp global_held({kind, line, _ref}, name, _type, _world),
    do: {:error, "#{quoted(name)} is #{a(kind)}#{at_line(line)}, not a global"}

  # Decision 223: a connection's far end may be an element of a global array, by literal
  # subscripts, `speeds[1]`, read and driven as a global of the elements' type under the
  # element's name by its subscripts' values, at the array's line.
  defp global_held(nil, name, type, world)
       when binary_part(name, byte_size(name) - 1, 1) == "]",
       do: element_global(String.split(name, "[", parts: 2), name, type, world)

  defp global_held(nil, name, type, world), do: {:error, no_named(:global, name, world, type)}

  defp element_global([array, _subscripts], name, type, world),
    do: element_silent(MapSet.member?(world.silent, array), array, name, type, world)

  defp element_global([_whole], name, type, world),
    do: {:error, no_named(:global, name, world, type)}

  # M5-13: an element of a global whose line was refused names what that line declares,
  # and is silent, as a use of the global's own name is (decision 42).
  defp element_silent(true, _array, _name, _type, _world), do: :skip

  defp element_silent(false, array, name, type, world),
    do: global_element(Map.get(world.names, array), name, type, world)

  defp global_element(
         {:global, _line, %Global{type: {:array, etype, dims}} = global},
         name,
         _,
         _
       ),
       do:
         global_subscripts(
           Enum.map(elem(Logex.Name.element(name), 1), &Logex.Name.subscript/1),
           {global, etype, dims},
           name
         )

  defp global_element({:global, _line, %Global{} = global}, name, _type, _world),
    do:
      {:error,
       "#{quoted(name)} names an element of #{quoted(global.name)}, but #{quoted(global.name)} is " <>
         "#{Declarations.a_global(global.type)}#{where(global)}, no array"}

  defp global_element(nil, name, _type, world) do
    [array | _] = String.split(name, "[")
    {:error, no_array(reserved?(array), array, name, world)}
  end

  defp global_element({kind, line, _ref}, name, _type, _world) do
    [array | _] = String.split(name, "[")

    {:error,
     "#{quoted(name)} names an element of #{quoted(array)}, but #{quoted(array)} is #{a(kind)}#{at_line(line)}, " <>
       "not a global"}
  end

  # M6-3's review: `retain[0]` at a far end is told `retain` is a keyword, as `retain` is.
  defp no_array(true, array, name, _world), do: keyword_named(array, name)

  defp no_array(false, array, name, world) do
    no_array = "no global #{quoted(name)}: there is no global array #{quoted(array)}"
    Declarations.offer(array, world.globals, & &1, "names", &(no_array <> &1))
  end

  defp global_subscripts(subscripts, {global, etype, dims}, name) do
    tags = for {:tag, tag} <- subscripts, do: tag
    index = for {:literal, n} <- subscripts, do: n
    global_index(tags, index, {global, etype, dims}, name)
  end

  defp global_index([tag | _], _index, {global, _etype, dims}, name),
    do:
      {:error,
       "#{quoted(name)}'s subscript #{quoted(tag)} is a tag's name: a connection names an element of a " <>
         "global by literal subscripts, as in #{quoted("#{global.name}[#{zeros(dims)}]")}"}

  defp global_index([], index, {global, _etype, dims}, name) when length(index) != length(dims),
    do:
      {:error,
       "#{quoted(name)} names an element of #{quoted(global.name)}, " <>
         "#{Declarations.a_global(global.type)}#{where(global)}, by #{length(index)} " <>
         "subscript#{plural(length(index))}, where it takes #{length(dims)}, one a dimension, " <>
         "as in #{quoted("#{global.name}[#{zeros(dims)}]")}"}

  defp global_index([], index, {global, etype, dims}, name),
    do:
      global_in_bounds(
        Enum.find(Enum.zip(index, dims), fn {i, n} -> i < 0 or i >= n end),
        index,
        {global, etype},
        name
      )

  defp global_in_bounds(nil, index, {%Global{} = global, etype}, _name),
    do: {:ok, %Global{global | name: Logex.Array.name(global.name, index), type: etype}}

  defp global_in_bounds({i, n}, _index, {global, _etype}, name),
    do:
      {:error,
       "#{quoted(name)}'s subscript #{quoted(i)} is outside 0 to #{n - 1}: #{quoted(global.name)} is " <>
         "#{Declarations.a_global(global.type)}#{where(global)}"}

  defp zeros(dims), do: Enum.map_join(dims, ",", fn _ -> 0 end)

  # A name with `.` parts: a location a global is at reads as that location first, written
  # another way or not, whatever its device is called, since a device may share an
  # instance's name; then an instance's member; then a location no global is at; then a
  # member of what is no instance.
  defp dotted(:error, name, type, world), do: member_of(name, :error, type, world)

  defp dotted({_written, address} = location, name, type, world),
    do: at_point(Map.get(world.points, address), location, name, type, world)

  defp at_point(nil, location, name, type, world), do: member_of(name, location, type, world)

  defp at_point(global, _location, name, _type, _world),
    do:
      {:error,
       "#{quoted(name)} is a location, written only after `at` on a `var_global` line: name the " <>
         "global at it, #{quoted(global.name)}#{where(global)}"}

  defp member_of(name, location, type, world) do
    [first | _rest] = String.split(name, ".")

    member_held(
      MapSet.member?(world.silent, first),
      Map.get(world.names, first),
      location,
      {name, first, type},
      world
    )
  end

  defp member_held(true, _held, _location, _named, _world), do: :skip

  # No program-to-program connection (§5): instances share a value through a global.
  defp member_held(false, {:instance, _line, _ref}, _location, {name, _first, _type}, _world),
    do:
      {:error,
       "#{quoted(name)} is an instance's member: instances share a value only through a global, " <>
         "which one drives and the other reads"}

  # A raw location in a connection (§4.5: not adopted), its advice in its one spelling, an
  # array member's type with its sizes, `real[8]` (the review after Milestone 6,
  # b6-configuration-1, where it raised Protocol.UndefinedError).
  defp member_held(false, _held, {_written, _address}, {name, _first, nil}, _world),
    do:
      {:error,
       "#{quoted(name)} is a location, written only after `at` on a `var_global` line: declare a " <>
         "global at it, and name that"}

  defp member_held(false, _held, {_written, address}, {name, _first, type}, _world),
    do:
      {:error,
       "#{quoted(name)} is a location, written only after `at` on a `var_global` line: declare a " <>
         "global at it, as in " <>
         "#{quoted("var_global point #{written_type(type)} at #{spelling(address)}")}, and name that"}

  defp member_held(false, {kind, line, _ref}, :error, {name, first, _type}, _world),
    do:
      {:error,
       "#{quoted(name)} names a member of #{quoted(first)}, but #{quoted(first)} is #{a(kind)}#{at_line(line)}, " <>
         "not an instance"}

  # M5-12's review: a member or bit of an element of a global array, `speeds[1].3`, is told
  # the element is a global's, as a member of a global is, or the element's own mistake.
  defp member_held(false, nil, :error, {name, first, type}, world)
       when binary_part(first, byte_size(first) - 1, 1) == "]",
       do: element_member(global_held(nil, first, type, world), name, first)

  defp member_held(false, nil, :error, {name, first, _type}, world) do
    no_instance =
      "#{quoted(name)} names a member of an instance, and there is no instance #{quoted(first)}"

    {:error, Declarations.offer(first, world.instances, & &1, "names", &(no_instance <> &1))}
  end

  defp element_member({:ok, %Global{} = element}, name, first) do
    [array | _] = String.split(first, "[")

    {:error,
     "#{quoted(name)} names a member of #{quoted(first)}, but #{quoted(first)} is an element of the global " <>
       "#{quoted(array)}#{where(element)}, not an instance"}
  end

  defp element_member(error, _name, _first), do: error

  # A var_output: to a global of its type, never an input point, and the only connection
  # that drives that global.
  defp output(:global, connection, tag, acc, world),
    do: sink(global_of(connection.to, tag.type, world), connection, tag, acc)

  defp output(:constant, connection, _tag, acc, _world),
    do:
      problem(
        acc,
        connection,
        "#{quoted("#{connection.instance}.#{connection.member}")} is a var_output, which drives a " <>
          "global: it cannot drive the constant #{quoted(connection.to)}"
      )

  defp output(:junk, _connection, _tag, acc, _world), do: acc

  defp sink({:ok, %Global{type: type} = global}, _connection, _tag, acc)
       when not is_elementary(type) and not is_array(type),
       do: used(acc, global)

  defp sink({:ok, global}, connection, tag, acc),
    do: drives(location(global.at), global, connection, tag, used(acc, global))

  defp sink({:error, message}, connection, _tag, acc), do: problem(acc, connection, message)
  defp sink(:skip, _connection, _tag, acc), do: acc

  defp drives({:ok, {_device, "i", _address}} = location, global, connection, _tag, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted(global.name)} is #{a_point(location, global)}#{where(global)}: " <>
          "#{quoted("#{connection.instance}.#{connection.member}")}, a var_output, cannot drive it"
      )

  # M5-3 (decision 159): a copy-out widens as a destination takes a value, so the global's
  # type is the var_output's or one Ed 3 Figure 11 widens it into.
  defp drives(_location, global, connection, tag, acc),
    do: typed_sink(widens?(tag.type, global.type), global, connection, tag, acc)

  defp typed_sink(false, global, connection, tag, acc),
    do: same_type(false, {tag.type, global.type}, {global, connection, tag}, acc)

  defp typed_sink(true, global, connection, _tag, {wiring, _problems} = acc),
    do: driver(first_driver(wiring, global.name), global, connection, acc)

  # Decision 223: one connection at most drives each element of a global array, and one
  # that drives the array whole drives every element: an element's first driver is its own
  # or its array's, and an array's its own or that of any element of it, kept in `parts`.
  defp first_driver(wiring, name),
    do: driven_by(Map.get(wiring.driven, name), :binary.split(name, "["), wiring)

  defp driven_by(nil, [array, _subscripts], wiring),
    do: whole_driver(Map.get(wiring.driven, array), array)

  defp driven_by(nil, [array], wiring), do: part_driver(Map.get(wiring.parts, array), array)
  defp driven_by(first, _name, _wiring), do: first

  defp whole_driver(nil, _array), do: nil
  defp whole_driver(first, array), do: {:whole, first, array}

  defp part_driver(nil, _array), do: nil
  defp part_driver({element, first}, _array), do: {:part, first, element}

  defp driver(nil, global, connection, {wiring, problems}),
    do:
      {%{
         wiring
         | driven: Map.put(wiring.driven, global.name, connection),
           parts: driven_part(:binary.split(global.name, "["), global.name, connection, wiring)
       }, problems}

  defp driver({:whole, first, array}, global, connection, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted(global.name)} is already driven by #{quoted("#{first.instance}.#{first.member}")}" <>
          "#{where(first)}, which drives #{quoted(array)} whole: one connection drives each element"
      )

  defp driver({:part, first, element}, global, connection, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted(global.name)} is already driven at its element #{quoted(element)}, by " <>
          "#{quoted("#{first.instance}.#{first.member}")}#{where(first)}: one connection drives each element"
      )

  defp driver(first, global, connection, acc),
    do:
      problem(
        acc,
        connection,
        "#{quoted(global.name)} is already driven by #{quoted("#{first.instance}.#{first.member}")}" <>
          "#{where(first)}"
      )

  defp driven_part([array, _subscripts], element, connection, wiring),
    do: Map.put_new(wiring.parts, array, {element, connection})

  defp driven_part([_whole], _name, _connection, wiring), do: wiring.parts

  # Decision 7: every var_input is connected, to a global or a constant; since decision 597
  # (RV-34) the message offers no point, which a connection may not name. An
  # instance that leaves any unconnected is told them all, in the program's declaration
  # order, in one diagnostic at its line.
  defp unconnected(instances, kept, world, inputs) do
    instances
    |> Enum.with_index()
    |> Enum.filter(fn {_instance, index} -> MapSet.member?(kept, {:instance, index}) end)
    |> Enum.flat_map(fn {instance, _index} ->
      left(Map.fetch(world.runnable, instance.name), inputs)
    end)
  end

  defp left(:error, _inputs), do: []

  defp left({:ok, {instance, program}}, inputs),
    do:
      leaves(
        for(
          %Tag{section: :var_input, name: name} = tag <- declared(program),
          not Map.has_key?(inputs, {instance.name, name}),
          left <- unconnected_part(tag, instance.name, inputs),
          do: left
        ),
        instance
      )

  # M5-11: an array var_input none of whose elements is connected is left whole, and one
  # some of whose elements are, at each other element, in the elements' order.
  defp unconnected_part(%Tag{name: name, type: {:array, _type, dims}}, instance, inputs)
       when is_map_key(inputs, {:elements, instance, name}),
       do:
         for(
           index <- Logex.Array.indexes(dims),
           element = Logex.Array.name(name, index),
           not Map.has_key?(inputs, {instance, element}),
           do: element
         )

  defp unconnected_part(%Tag{name: name}, _instance, _inputs), do: [name]

  defp leaves([], _instance), do: []

  defp leaves([one], instance),
    do: [
      diagnostic(
        instance.line,
        "#{quoted(instance.name)} leaves its var_input #{quoted(one)} unconnected: connect it to a " <>
          "global or a constant, as in #{quoted("#{instance.name}.#{one} 0")}"
      )
    ]

  defp leaves([first | _rest] = names, instance),
    do: [
      diagnostic(
        instance.line,
        "#{quoted(instance.name)} leaves " <>
          unconnected(Enum.drop(names, 100), names) <>
          ": connect each to a global or a constant, as in " <>
          quoted("#{instance.name}.#{first} 0")
      )
    ]

  # Decision 636 (RV-34): past a hundred, the count first, so that the list's own count of
  # the rest ends the sentence's list.
  defp unconnected([], names), do: "its var_inputs #{listed(names)} unconnected"

  defp unconnected(_past, names),
    do: "#{length(names)} var_inputs unconnected, #{listed(names)}"

  defp declared(%Program{tags: tags}),
    do:
      tags
      |> Map.values()
      |> Enum.filter(&match?(%Tag{}, &1))
      |> Enum.sort_by(&{line_key(&1), &1.name})

  # M2-4: each instantiated program type's var_externals, in the order it declares them,
  # each bound to the global of its name and type (Ed 2 §2.4.3), and nothing written through
  # one to an input point (docs/organisation.md §4.4). Each type is checked once, at its
  # first instance, its `program` line (instances come in line order, which check/1 holds
  # them to), naming the line of the type's declaration, and of its first write, in the
  # type's own file (§4.10, M2-2's "Citing a program type"). A type given but run by no
  # instance is not checked. What each instance
  # writes through a var_external comes from Logex.Walk.writes/1, read once a type, and a
  # one-shot's storage bit, an `ons`'s or since M3-4 an `osr`'s or an `osf`'s, from
  # Logex.Walk.storage_bits/1, with its instruction: the writers the warnings name, every
  # instance of a type among them.
  defp externals(instances, world) do
    found =
      instances
      |> Enum.flat_map(&instantiated(Map.fetch(world.runnable, &1.name), &1))
      |> Enum.reduce(
        %{types: %{}, diagnostics: [], used: MapSet.new(), driving: MapSet.new(), writers: []},
        &bound(&1, &2, world)
      )

    %{found | diagnostics: Enum.reverse(found.diagnostics), writers: Enum.reverse(found.writers)}
  end

  defp instantiated({:ok, {instance, program}}, instance), do: [{instance, program}]
  defp instantiated(_not_run, _instance), do: []

  defp bound({instance, program}, found, world) do
    {facts, first} = facts(Map.fetch(found.types, instance.type), program)

    writers =
      for %Tag{name: name} = tag <- facts.externals,
          is_map_key(facts.writes, name),
          written <- written_of(tag, facts.elements),
          do: {written, name, instance, Map.get(facts.bits, written)}

    %{
      found
      | types: Map.put(found.types, instance.type, facts),
        diagnostics: checked_once(first, facts, instance, program, world) ++ found.diagnostics,
        used: Enum.reduce(facts.externals, found.used, &MapSet.put(&2, &1.name)),
        driving: Enum.reduce(writers, found.driving, &MapSet.put(&2, elem(&1, 0))),
        writers: Enum.reverse(writers, found.writers)
    }
  end

  # What a write through a var_external writes: its global, or, for an array, each element
  # the program writes, by its subscripts' values, `g[1]`, since a scan copies the array
  # in and out whole and so two instances that write different elements each keep theirs;
  # since decision 221 a write of a bit of an element is its element's, as a bit of a word
  # global is the word's.
  #
  # M5-12 (§4.12's routine choice): a write through a tag subscript, `move x g[i]`, may write
  # any element, so it is a write of the array whole, `g`, which the walk names so.
  defp written_of(%Tag{name: name, type: type}, elements)
       when is_array(type) and is_map_key(elements, name),
       do: [name]

  defp written_of(%Tag{name: name, type: type}, elements) when is_array(type),
    do: for({element, _lines} <- elements, element_of?(element, name), do: element)

  defp written_of(%Tag{name: name}, _elements), do: [name]

  defp element_of?(element, name),
    do: String.starts_with?(element, name) and binary_part(element, byte_size(name), 1) == "["

  defp facts({:ok, facts}, _program), do: {facts, false}

  defp facts(:error, program) do
    {%{
       externals: for(%Tag{section: :var_external} = tag <- declared(program), do: tag),
       writes: Walk.writes(program),
       elements: Walk.element_writes(program),
       bits:
         Map.new(Walk.storage_bits(program.rungs), fn {bit, _line, symbol} -> {bit, symbol} end)
     }, true}
  end

  defp checked_once(false, _facts, _instance, _program, _world), do: []

  defp checked_once(true, facts, instance, program, world),
    do:
      facts.externals
      |> Enum.flat_map(&binding(&1, {facts.writes, program}, world))
      |> Enum.reverse()
      |> Enum.map(&diagnostic(instance.line, &1))

  # A var_external's name is no keyword and has no `.` (Logex.Declarations), so it never
  # names a global refused for its name. It may name what a broken line declares, a
  # placeholder whose element is `:declared`, a `var_global estop boo` among them: that
  # line's diagnostic is the one mistake, and a use of its name is silent (decision 42).
  defp binding(tag, typed, world), do: bound_to(Map.get(world.names, tag.name), tag, typed, world)

  defp bound_to(nil, tag, {_writes, program}, world),
    do: [
      Declarations.offer(tag.name, world.globals, & &1, "names", &no_global(&1, tag, program))
    ]

  defp bound_to({:global, _line, :declared}, _tag, _typed, _world), do: []

  # A global whose type is the host's mistake is refused already: one mistake, one message.
  defp bound_to({:global, _line, %Global{type: type}}, _tag, _typed, _world)
       when not is_elementary(type) and not is_array(type),
       do: []

  defp bound_to(
         {:global, _line, %Global{type: type} = global},
         %Tag{type: type} = tag,
         {writes, program},
         _world
       ),
       do: written_point(location(global.at), Map.fetch(writes, tag.name), global, {tag, program})

  defp bound_to({:global, _line, global}, tag, {_writes, program}, _world),
    do: [
      "#{declares(tag, program)}, but #{quoted(global.name)} is #{Declarations.a_type(global.type)}#{where(global)}" <>
        exactly(conversion_of(global.type, tag.type))
    ]

  defp bound_to({kind, line, _ref}, tag, {_writes, program}, _world),
    do: [
      "#{declares(tag, program)}, but #{quoted(tag.name)} is #{a(kind)}#{at_line(line)}, not a global"
    ]

  # M5-3 (decision 159): a var_external is its global, one copy (decision 49), so it binds
  # only to a global of exactly its type, where a connection would widen.
  defp exactly(nil), do: ""

  # M5-11 (decision 159): an array var_external binds to an array of exactly its element
  # type and every dimension's size.
  defp exactly(:array),
    do:
      ": a var_external is its global, so it is an array of exactly the global's type and " <>
        "sizes, every dimension included"

  defp exactly(_conversion),
    do: ": a var_external is its global, so its type is exactly the global's, never widened"

  defp conversion_of(from, to) when is_array(from) or is_array(to), do: :array
  defp conversion_of(from, to), do: Declarations.conversion(from, to)

  defp no_global("", tag, program),
    do:
      "#{declares(tag, program)}, but there is no global #{quoted(tag.name)}: declare it, as in " <>
        "#{quoted("var_global #{tag.name} #{written_type(tag.type)}")}"

  defp no_global(suggestion, tag, program),
    do: "#{declares(tag, program)}, but there is no global #{quoted(tag.name)}" <> suggestion

  defp written_point(
         {:ok, {_device, "i", _address}} = location,
         {:ok, [line | _]},
         global,
         {tag, program}
       ),
       do: [
         "#{quoted(program.name)} writes its var_external #{quoted(tag.name)}#{in_type(line, program)}, but " <>
           "#{quoted(global.name)} is #{a_point(location, global)}#{where(global)}: nothing writes an " <>
           "input point"
       ]

  defp written_point(_location, _written, _global, _tag), do: []

  defp declares(%Tag{} = tag, program),
    do:
      "#{quoted(program.name)} declares #{quoted("var_external #{tag.name} #{written_type(tag.type)}")}" <>
        in_type(tag.line, program)

  # Where in a program type's own text a line is: in its file, when it was read from one.
  defp in_type(nil, _program), do: ""
  defp in_type(line, %Program{file: nil}), do: " on its line #{line}"

  defp in_type(line, %Program{file: file}),
    do: " on line #{line} of #{quoted(Path.basename(file))}"

  # IEC requires one program at least (Ed 2 Annex B.1.7; Ed 3 Annex A). A broken
  # `program` line counts, as it was reported already, one broken before its name too.
  defp empty([], named),
    do: no_program(Enum.any?(named, &match?({:declared, _line, %{kind: :instance}}, &1)))

  defp empty(_instances, _named), do: []

  defp no_program(true), do: []

  defp no_program(false),
    do: [diagnostic(nil, "this configuration declares no `program`: it would run nothing")]

  # The warnings, which stop nothing: a task that runs no instance; a global nothing uses;
  # and an output point that something reads and nothing drives, which stays at 0. An
  # output point nothing uses is told it is unused only. A configuration that gives them
  # has no mistake, so every task and global keeps its name, and every output point its
  # address. M2-4: a var_external of an instantiated type uses its global, and a write
  # through one drives it; and the two writer warnings (decision 48), which only the IR
  # shows (§4.4).
  defp warnings({tasks, globals, instances}, wiring, externals, triggers) do
    continuous = Enum.find_value(tasks, &continuous_name/1)
    running = MapSet.new(instances, &(&1.task || continuous))
    used = wiring.used |> MapSet.union(externals.used) |> MapSet.union(triggers)

    (Enum.flat_map(tasks, &idle(MapSet.member?(running, &1.name), &1)) ++
       Enum.flat_map(globals, &doubt(MapSet.member?(used, &1.name), &1, {wiring, externals})) ++
       writers(externals.writers, wiring.driven, arrays(globals)))
    |> Enum.sort_by(&line_order/1)
  end

  # M6-3 (decision 272): a retained var_output a connection wires straight to an output
  # point, or to an element of an array of them, is told that a warm start writes it in the
  # first round, the kept value driving the point at once. Only a direct connection is
  # seen: logic that reads a retained value and writes an output another way is not. The
  # program types that retain something are found first, a map of the programs given, so a
  # configuration that retains nothing pays one pass of its types (retaining/1).
  defp retaining(programs) when is_map(programs),
    do: for({_name, %Program{retained: [_ | _]}} <- programs, do: true) != []

  defp retained_outputs(false, _driven, _world), do: []

  defp retained_outputs(true, driven, {world, globals}) do
    # A connection drives no input point, which check/1 refuses, so every located global a
    # good connection drives is an output point, or an array of them.
    outputs = for %Global{name: name, at: at} <- globals, at != nil, into: MapSet.new(), do: name

    for {target, %Connection{instance: instance, member: member} = connection} <- driven,
        MapSet.member?(outputs, root(target)),
        {:ok, {_instance, %Program{retained: [_ | _] = retained}}} <-
          [Map.fetch(world.runnable, instance)],
        root(member) in retained,
        do:
          warning(
            connection.line,
            "#{quoted("#{instance}.#{member}")} is retained and drives the output #{quoted(target)}: after a " <>
              "warm start it is written in the first round"
          )
  end

  defp root(name), do: hd(:binary.split(name, "["))

  # Decision 306 (the maintainer, 2026-10-29): a retained global a connection drives from a
  # var_output its program does not retain is told that the driving instance's first run
  # after a warm start writes over the kept value, at the connection's line, an element of
  # a global array or of a var_output array by its element. A var_output the program
  # retains, by its own line or, by decision 270, the nearest mark, keeps its value too and
  # is told nothing. The retained globals are found first, one pass of the globals, so a
  # configuration that retains none looks at no connection. The warnings come in the order
  # the connections are declared, so that one from Elixir, which has no lines, is in the
  # order its text's lines give.
  defp retained_globals(globals),
    do: for(%Global{retain: :retain, name: name} <- globals, do: name)

  defp overwritten([], _driven, _given), do: []

  defp overwritten(names, driven, {world, connections}) do
    kept = MapSet.new(names)
    order = connections |> Enum.with_index() |> Map.new()

    for {target, %Connection{instance: instance, member: member} = connection} <- driven,
        MapSet.member?(kept, root(target)),
        {:ok, {_instance, %Program{retained: retained}}} <- [Map.fetch(world.runnable, instance)],
        not kept_by(retained, root(member)) do
      {Map.get(order, connection),
       warning(
         connection.line,
         "#{quoted(target)} is retained but driven by #{quoted("#{instance}.#{member}")}, which is not: the " <>
           "first round writes over it"
       )}
    end
    |> Enum.sort()
    |> Enum.map(&elem(&1, 1))
  end

  defp kept_by(nil, _member), do: false
  defp kept_by(retained, member), do: member in retained

  # M2-4 (decision 48): each instance that writes a global through its var_external after
  # an earlier one does, in line order, is told the first; and each that writes one a
  # connection drives is told the connection. One wording is true of every writer, a latch
  # among them: each scan reads what the other last wrote, and the later write in a cycle
  # stands. An instance's own connection's copy-out comes after its scan (decision 47), so
  # it stands; and a global any writer's `ons` keeps its storage bit in is told so, in the
  # words of Logex.Warnings' storage-bit warning, whoever the other writer is, since the
  # bit is then written between that one-shot's scans: of two such instances, the one that
  # runs second never fires on the edge the first saw.
  #
  # M3-4: the bit's one-shot named, `ons`, `osr` or `osf`, that of the first writer in line
  # order whose storage bit it is. M5-11: an array global is written by element, each
  # element its own, so two instances that write different elements of one are told
  # nothing (`written_of/2`).
  defp writers(writers, driven, arrays) do
    bits =
      Enum.reduce(writers, %{}, fn
        {written, _global, _instance, symbol}, bits when symbol != nil ->
          Map.put_new(bits, written, symbol)

        _writer, bits ->
          bits
      end)

    twice =
      for(
        {target, [first | later]} <- shared(writers, arrays),
        {instance, may} <- later,
        do: {target, {instance, may}, first, Map.get(bits, target)}
      )
      |> together()
      |> Enum.map(&twice/1)

    firsts = first_elements(driven)

    connected =
      for {written, global, instance, _bit} <- writers,
          {:ok, connection} <- [driven_at({driven, firsts}, written, global)],
          do: connected(written, instance, connection, Map.get(bits, written))

    twice ++ connected
  end

  defp arrays(globals),
    do:
      for(
        %Global{name: name, type: type} <- globals,
        is_array(type),
        into: MapSet.new(),
        do: name
      )

  # Each thing two instances or more write through their var_externals, with its writers in
  # line order, each with whether it may write it, through a tag subscript, rather than
  # does: a global that is no array, every instance that writes it; and since decision 236
  # an element of an array global, `speeds[1]`, every instance that writes it and every
  # one that writes the array whole, through a tag subscript (M5-12), which may; and the
  # array itself, `speeds`, the instances that write it whole, of which only the later of
  # two writing it whole is told, at the array, and not again at its elements.
  defp shared(writers, arrays) do
    by_global = Enum.group_by(writers, &elem(&1, 1))

    by_global
    |> Enum.sort_by(&elem(&1, 0))
    |> Enum.flat_map(fn {global, of} -> sharing(MapSet.member?(arrays, global), global, of) end)
  end

  defp sharing(false, global, writers),
    do: [{global, for({_written, _global, instance, _bit} <- writers, do: {instance, false})}]

  defp sharing(true, global, writers) do
    wholes = for {^global, _global, instance, _bit} <- writers, do: instance

    elements =
      for {written, _global, _i, _bit} <- writers, written != global, uniq: true, do: written

    by_element =
      for element <- Enum.sort(elements),
          do:
            told(
              element,
              for(
                {written, _global, instance, _bit} <- writers,
                written in [element, global],
                do: {instance, written == global}
              )
            )

    [{global, Enum.map(wholes, &{&1, true})} | by_element]
  end

  # Where the first writer of an element writes its array whole, a later one that does so
  # too was told at the array.
  defp told(element, [{_, true} = first | later]),
    do: {element, [first | Enum.reject(later, &elem(&1, 1))]}

  defp told(element, writers), do: {element, writers}

  # Decision 239: the elements of one array an instance is told of beside one other writer,
  # in the same words, are one warning naming them in the elements' order, ten and then a
  # count, "`t1` writes `speeds[1]`, `speeds[2]` and `speeds[3]` through its var_external,
  # as `f1` may", where until then each was a line; an array told whole, a global that is no
  # array, and an element that is a one-shot's storage bit, told so, stay a line each.
  defp together([]), do: []

  defp together(told) do
    {keys, groups} =
      Enum.reduce(told, {[], %{}}, fn {target, writer, first, bit} = one, {keys, groups} ->
        key = together_key(Logex.Name.element(target), {target, writer, first, bit})
        {[key | keys], Map.update(groups, key, [one], &[one | &1])}
      end)

    for key <- keys |> Enum.reverse() |> Enum.uniq(),
        do: Enum.sort_by(Map.fetch!(groups, key), &element_order/1)
  end

  defp together_key({array, _subscripts}, {_target, {instance, may}, {first, first_may}, nil}),
    do: {:elements, array, instance.name, may, first.name, first_may}

  defp together_key(_whole_or_bit, {target, {instance, _may}, _first, _bit}),
    do: {:one, target, instance.name}

  defp element_order({target, _writer, _first, _bit}),
    do: element_index(Logex.Name.element(target))

  defp element_index({_array, subscripts}), do: Enum.map(subscripts, &String.to_integer/1)
  defp element_index(nil), do: []

  defp twice([{global, {instance, may}, {first, first_may}, bit} | _] = told),
    do:
      warning(
        instance.line,
        "#{quoted(instance.name)} #{writes(may)} #{and_listed(Enum.map(told, &elem(&1, 0)))} " <>
          "through its var_external, as #{quoted(first.name)} #{does(first_may)}#{where(first)}: " <>
          stands(bit, global)
      )

  # Decision 239's ten elements and a count, `and 2 more`, left as it is beside decisions 629
  # and 636's hundred names and `and N more, not listed`, which name lists that were whole
  # and not these (decision 642).
  defp and_listed(names) when length(names) > 10,
    do:
      Enum.map_join(Enum.take(names, 10), ", ", &"#{quoted(&1)}") <>
        " and #{length(names) - 10} more"

  defp and_listed([one]), do: "#{quoted(one)}"

  defp and_listed(names) do
    {rest, [last]} = Enum.split(names, -1)
    Enum.map_join(rest, ", ", &"#{quoted(&1)}") <> " and #{quoted(last)}"
  end

  defp writes(false), do: "writes"
  defp writes(true), do: "may write"

  defp does(false), do: "does"
  defp does(true), do: "may"

  # Decision 223: an element a var_external writes is driven where a connection drives it or
  # its array whole; and since M5-12 an array written whole where a connection drives it or
  # any of its elements, the first in line order.
  defp driven_at({driven, firsts}, global, global),
    do: or_element(Map.fetch(driven, global), firsts, global)

  defp driven_at({driven, _firsts}, written, global),
    do: or_whole(Map.fetch(driven, written), driven, global)

  defp or_whole(:error, driven, global), do: Map.fetch(driven, global)
  defp or_whole(found, _driven, _global), do: found

  defp or_element(:error, firsts, global), do: Map.fetch(firsts, global)
  defp or_element(found, _firsts, _global), do: found

  # The first connection in line order that drives an element of each array, by the
  # array's name, from one pass of what the connections drive, the first met among those
  # of one line kept: where until the review after Milestone 6 (b2-resource-4,
  # b6-configuration-4) each writer through a var_external looked through every driven
  # global for one, so that the writer warnings grew as writers times connections.
  defp first_elements(driven),
    do:
      Enum.reduce(driven, %{}, fn {name, connection}, firsts ->
        element_first(:binary.split(name, "["), connection, firsts)
      end)

  defp element_first([array, _subscripts], connection, firsts),
    do: Map.update(firsts, array, connection, &earlier(&1, connection))

  defp element_first([_whole], _connection, firsts), do: firsts

  defp earlier(%Connection{line: first}, %Connection{line: line} = connection)
       when is_integer(line) and is_integer(first) and line < first,
       do: connection

  defp earlier(kept, _connection), do: kept

  defp connected(global, instance, %Connection{instance: name} = connection, bit),
    do:
      warning(
        instance.line,
        "#{quoted(instance.name)} writes #{quoted(global)} through its var_external, and " <>
          "#{own(name == instance.name)}#{quoted("#{name}.#{connection.member}")} " <>
          "#{drives(connection.to, global)}#{where(connection)}: " <>
          driven_stands(bit, name == instance.name, global)
      )

  # M5-12's review: a connection that drives an element of the array written, or the array
  # an element written is of, is told what it drives, `ins[2]`, as written.
  defp drives(global, global), do: "drives it"
  defp drives(to, _global), do: "drives #{quoted(to)}"

  defp own(true), do: "its own "
  defp own(false), do: ""

  defp driven_stands(nil, true, _global), do: "its own copy-out, after the scan, stands"
  defp driven_stands(bit, _own, global), do: stands(bit, global)

  defp stands(nil, _global),
    do: "each scan reads what the other last wrote, and the later write in a cycle stands"

  # `ons`, `osr` and `osf` are each said letter by letter, "an".
  defp stands(one_shot, global),
    do:
      "#{quoted(global)} is the storage bit of an `#{one_shot}`: the one-shot then fires on the " <>
        "wrong scans"

  # M2-6 (§4.6's caveat; §4.10, M2-6): each timer an instance an event task runs runs,
  # at any depth, a block's by its path, at the instance's line. A ton counts the time
  # between two of the task's runs where its rung was true on both, which only the
  # configuration knows is irregular, whether the task has a single alone or an interval
  # too. Each program type's timers are read once (Logex.Walk.timers/1), and each warning
  # cites its `ton` in the text it is in; since M3-1 its counters so too, and since M3-4
  # its one-shots (Logex.Walk.counters/1 and one_shots/1; decisions 72 and 103).
  defp timed(world) do
    # Decision 598 (RV-34): each event task, by whether its trigger never pulses, which
    # only one with no interval is sure of: one with an interval runs at its due time too,
    # with its trigger 0, so a rung that is its trigger pulses and counts.
    events =
      for {name, {:task, _line, %Logex.Configuration.Task{single: single, interval: interval}}} <-
            world.names,
          is_binary(single),
          into: %{},
          do: {name, interval == nil}

    world.runnable
    |> Map.values()
    |> Enum.filter(fn {instance, _program} -> is_map_key(events, instance.task) end)
    |> Enum.flat_map_reduce(%{}, fn {instance, program}, memo ->
      {timers, memo} = timers_of(Map.fetch(memo, program.name), program, memo)
      never = Map.fetch!(events, instance.task)
      {Enum.map(timers, &timer_warning(&1, instance, program, never)), memo}
    end)
    |> elem(0)
  end

  defp timers_of({:ok, timers}, _program, memo), do: {timers, memo}

  # Each timer, then each counter (M3-1, decision 72), then each one-shot (M3-4, decision
  # 103), with its citation, built once a program type: the routines down each path are
  # read through a table of their typed tags, each routine's built once.
  defp timers_of(:error, %Program{name: name} = program, memo) do
    {timers, tables} = citing(Walk.timers(program), :timer, program, %{})
    {counters, tables} = citing(Walk.counters(program), :counter, program, tables)
    {one_shots, _tables} = citing(Walk.one_shots(program), :one_shot, program, tables)
    runs = timers ++ counters ++ one_shots
    {runs, Map.put(memo, name, runs)}
  end

  # Each with its word, read in the routine whose text holds it (M3-2): a timer's or a
  # counter's type word, and a one-shot's mnemonic.
  defp citing(runs, kind, program, tables),
    do:
      runs
      |> Enum.sort()
      |> Enum.map_reduce(tables, fn {path, {line, run}}, tables ->
        parts = String.split(path, ".")
        {holder, tables} = holder(parts, {:program, program}, tables)
        {word, tables} = word(kind, run, List.last(parts), holder, tables)
        {{kind, path, cited(line, holder), word}, tables}
      end)

  defp word(:one_shot, symbol, _name, _holder, tables), do: {Atom.to_string(symbol), tables}

  defp word(_built_in, _preset, name, holder, tables) do
    {typed, tables} = typed_tags(Map.fetch(tables, key(holder)), holder, tables)
    %Tag{type: %FbType{name: word}} = instance_tag(typed, name)
    {word, tables}
  end

  # An instance's tag by its name in a routine's typed tags, and since M5-14 an element's of
  # an array of instances, `lane_t[2]`, as a tag of its array's elements' type.
  defp instance_tag(typed, name) when binary_part(name, byte_size(name) - 1, 1) == "]" do
    {array, _subscripts} = Logex.Name.element(name)
    %Tag{type: {:array, type, _dims}} = tag = Map.fetch!(typed, array)
    %{tag | type: type}
  end

  defp instance_tag(typed, name), do: Map.fetch!(typed, name)

  # M3-2: in the words of the timer's own type.
  defp timer_warning({:timer, path, cited, word}, instance, program, never),
    do:
      warning(
        instance.line,
        "#{quoted(instance.name)} runs under the event task #{quoted(instance.task)}, and " <>
          "#{quoted(program.name)} runs the timer #{quoted(path)}#{cited}: " <>
          across(FbType.family(FbType.builtin(word)), Declarations.a_or_an(word), never)
      )

  # M3-1 (decision 72): a counter sees its rung only at the task's runs, so an edge that
  # comes and goes between two is never counted, and one whose rung is the task's own
  # trigger is true at every run and never counts at all.
  defp timer_warning({:counter, path, cited, _word}, instance, program, never),
    do:
      warning(
        instance.line,
        "#{quoted(instance.name)} runs under the event task #{quoted(instance.task)}, and " <>
          "#{quoted(program.name)} runs the counter #{quoted(path)}#{cited}" <>
          ": a counter sees its rung only at the task's runs, so a pulse between two runs " <>
          "is never counted" <> pulsing(never, "never counts")
      )

  # M3-4 (decision 103, as the maintainer answered it): a one-shot sees its rung only at
  # the task's runs, so an edge between two runs is never seen, and a rung that is the
  # task's own trigger is true at every run and gives none; a coil's pulse bit stays on
  # until the task's next run. Each is said letter by letter, "an".
  defp timer_warning({:one_shot, path, cited, word}, instance, program, never),
    do:
      warning(
        instance.line,
        "#{quoted(instance.name)} runs under the event task #{quoted(instance.task)}, and " <>
          "#{quoted(program.name)} runs an `#{word}`#{cited}, whose storage bit is #{quoted(path)}: " <>
          sees(word, never)
      )

  defp sees("ons", never),
    do:
      "an ons sees its rung only at the task's runs, so a pulse between two runs never " <>
        "fires it" <> pulsing(never, "never fires it")

  defp sees("osr", never),
    do:
      "an osr sees its rung only at the task's runs, so a pulse between two runs is never " <>
        "seen, the pulse it sets stays on until the task's next run" <>
        pulsing(never, "never pulses")

  defp sees("osf", never),
    do:
      "an osf sees its rung only at the task's runs, so a drop between two runs is never " <>
        "seen, the pulse it sets stays on until the task's next run" <>
        pulsing(never, "never pulses")

  # Decision 598 (RV-34): only a task whose trigger never pulses, one with no interval, is
  # told that a rung that is its trigger is true at every run.
  defp pulsing(true, what),
    do: ", and a rung that is the task's trigger is true at every run and #{what}"

  defp pulsing(false, _what), do: ""

  # Since M5-6 by the timer's kind, its `family`, in its own words: a `ton_ltime`'s as a
  # `ton`'s, "a ton_ltime times across the task's runs" (decision 158).
  defp across("ton", a_word, _never),
    do:
      "#{a_word} times across the task's runs, and one whose rung is true on two runs in a " <>
        "row counts the whole time between them"

  # M3-2: a tof's delay ends only at a run, which may be long after its preset.
  defp across("tof", a_word, _never),
    do:
      "#{a_word}'s delay ends only at one of the task's runs, so what it holds on stays on " <>
        "until the first run after its preset has passed"

  # M3-2: an rto adds the time between two runs whose rung is true, as a ton counts it.
  defp across("rto", a_word, _never),
    do:
      "#{a_word} times across the task's runs, and one whose rung is true on two runs in a " <>
        "row adds the whole time between them"

  # M3-2: a tp's pulse ends only at a run, and it sees an edge only between two runs.
  defp across("tp", a_word, never),
    do:
      "#{a_word}'s pulse ends only at one of the task's runs, so it lasts until the first " <>
        "run after its preset has passed, and it starts only on an edge between two runs" <>
        tp_trigger(never)

  defp tp_trigger(true),
    do: ": a rung that is the task's trigger is true at every run and never starts one"

  defp tp_trigger(false), do: ""

  # The routine whose text holds a timer: the program's, or a block's body down its path,
  # each routine's typed tags read once, by the routine (`:program`, or its block's name,
  # one version a name in a program's table).
  defp holder([_timer], routine, tables), do: {routine, tables}

  defp holder([instance | rest], routine, tables) do
    {typed, tables} = typed_tags(Map.fetch(tables, key(routine)), routine, tables)
    %Tag{type: %FbType{body: body}} = instance_tag(typed, instance)
    holder(rest, {:block, body}, tables)
  end

  defp typed_tags({:ok, typed}, _routine, tables), do: {typed, tables}

  defp typed_tags(:error, {_kind, body} = routine, tables) do
    typed = Program.typed_tags(body)
    {typed, Map.put(tables, key(routine), typed)}
  end

  defp key({:program, _program}), do: :program
  defp key({:block, %Program{name: name}}), do: {:block, name}

  # A block's timer is cited in its block's own text: its file, or, read from no file, the
  # block by name, since "its line" would read as the program's.
  defp cited(line, {:program, program}), do: in_type(line, program)

  defp cited(line, {:block, %Program{file: nil, name: name}}),
    do: " on line #{line} of block #{quoted(name)}"

  defp cited(line, {:block, body}), do: in_type(line, body)

  # M4-2: the continuous task runs every instance no timed task runs, those with no `with`
  # among them, so it runs none only where every instance has a timed task.
  defp continuous_name(%{continuous: true, name: name}), do: name
  defp continuous_name(_timed), do: nil

  defp idle(true, _task), do: []
  defp idle(false, task), do: [warning(task.line, "task #{quoted(task.name)} runs no instance")]

  defp doubt(false, global, _seen),
    do: [warning(global.line, "#{quoted(global.name)} is declared but nothing uses it")]

  # M5-13: an array of output points driven element by element is told the elements
  # nothing drives, each at 0; one a connection drives whole is driven (decision 223).
  # Since
  # M5-13's review a program's write through its var_external drives what it writes, as
  # decision 236 counts a writer: each element it writes, `ote lq[1]` driving `lq[1]` alone,
  # and the array whole where it writes through a tag subscript, `ote lq[slot]`
  # (`written_of/2`, decision 245), where until then any such write drove the array whole.
  #
  # An array whose sizes are refused takes no address, as `occupied/3` has it, so it is
  # warned of nothing: its elements are never listed one by one (the review after
  # Milestone 6, b6-configuration-2).
  defp doubt(true, %Global{type: {:array, type, dims}, at: at} = global, {wiring, externals})
       when at != nil,
       do:
         elements_undriven(
           output_point?(location(at)) and not Map.has_key?(wiring.driven, global.name) and
             not MapSet.member?(externals.driving, global.name) and
             Declarations.array_misfits(global.name, {:array, type, dims}, nil) == [],
           global,
           dims,
           {wiring, externals}
         )

  defp doubt(true, global, {wiring, externals}),
    do:
      undriven(
        output_point?(location(global.at)) and not Map.has_key?(wiring.driven, global.name) and
          not MapSet.member?(externals.driving, global.name),
        global
      )

  defp output_point?({:ok, {_device, "q", _fields}}), do: true
  defp output_point?(_location), do: false

  defp elements_undriven(false, _global, _dims, _wiring), do: []

  defp elements_undriven(true, global, dims, {wiring, externals}),
    do:
      undriven_elements(
        for(
          index <- Logex.Array.indexes(dims),
          name = Logex.Array.name(global.name, index),
          not Map.has_key?(wiring.driven, name) and not MapSet.member?(externals.driving, name),
          do: name
        ),
        Logex.Array.size(dims),
        global
      )

  defp undriven_elements([], _size, _global), do: []

  defp undriven_elements(names, size, global) when length(names) == size,
    do: [
      warning(
        global.line,
        "#{quoted(global.name)} is #{a_point(location(global.at), global)}, but nothing drives " <>
          "it: each element stays at 0"
      )
    ]

  defp undriven_elements(names, _size, global),
    do: [
      warning(
        global.line,
        "#{quoted(global.name)} is #{a_point(location(global.at), global)}, but nothing drives " <>
          "#{elements_listed(names)}: #{it_they(names)} at 0"
      )
    ]

  # Decision 243's ten elements and a count, left as it is beside decisions 629 and 636
  # (decision 642).
  defp elements_listed(names) when length(names) > 10,
    do:
      Enum.map_join(Enum.take(names, 10), ", ", &"#{quoted(&1)}") <>
        " and #{length(names) - 10} more"

  defp elements_listed([one]), do: "#{quoted(one)}"

  defp elements_listed(names) do
    {rest, [last]} = Enum.split(names, -1)
    Enum.map_join(rest, ", ", &"#{quoted(&1)}") <> " or #{quoted(last)}"
  end

  defp it_they([_one]), do: "it stays"
  defp it_they(_names), do: "they stay"

  defp undriven(false, _global), do: []

  defp undriven(true, global),
    do: [
      warning(
        global.line,
        "#{quoted(global.name)} is an output point, but nothing drives it: it stays at 0"
      )
    ]

  defp warning(line, message),
    do: %Diagnostic{stage: :configure, line: line, message: message, severity: :warning}
end
