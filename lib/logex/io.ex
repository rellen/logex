defmodule Logex.IO do
  # Published text: M4-1, M5-13, M6 and M14; docs/organisation.md §4.5 and §4.11; decisions 112,
  # 114, 115, 120, 130, 156, 610, 613 and 629.

  @moduledoc """
  The behaviour of an adapter, with which the wall-clock runner reads and writes a device.

  A device is the first part of a location, such as `panel` in `panel.i.0`. The host binds
  each device to an adapter, which is a module that implements this behaviour. The runner
  runs each bound device in a separate process, the process of the device. That process
  keeps the state of the adapter and calls its callbacks.

  `Logex.Runtime` never calls an adapter. The core takes an input map and gives an output
  map. An adapter fills the input map from a device and writes the output map to the device.

  ## Points and values

  The points of a device are its globals with `at`. Each point is a `%Logex.IO.Point{}`,
  which has a name, a direction, an address and a type. The direction is `:input` for an `i`
  location and `:output` for a `q` location. The address holds the integer fields of the
  location, the leftmost the highest. For example, the address of `panel.i.1.3` is `[1, 3]`.

  Values go by address, for example `%{[0] => 1, [1] => 0}`. Each value is an integer, or
  for a `real` or `lreal` point a number, for example `%{[2] => 37.5}`. The runner keeps
  such a number as the nearest real value.

  ## The callbacks

  ### `init/3`

  `init/3` opens the device. It gets the name of the device, its points and the options of
  its binding. It runs in the process of the device. An adapter that reports its changes
  arranges there for its device to send messages to that process. A port, a socket or a
  process of the adapter can send them.

  `init/3` returns the state of the adapter, or `{:error, reason}`. `{:error, reason}` is
  for a device that cannot be opened. That is a state of the plant and not a bug.

  ### `read/1`

  `read/1` gives values for some or all of the input points of the device. The runner keeps
  an image of these points, so the adapter can give only the values that changed. The runner
  reads each device 1 time in each poll period.

  The values are a map and not a struct, and the same rule applies to the values of
  `report/2`. A `MapSet`, a `URI` or another struct is not a result of this behaviour. It is
  an I/O fault, at the first read as at each later read.

  ### `write/2`

  `write/2` gets all the output points of the device, by address. The map is a snapshot, so
  the adapter can skip a value that did not change. `write/2` returns the state of the
  adapter, so the adapter can open a connection again inside it.

  While the runner is well, the process of the device also writes the last outputs again at
  each poll.

  ### `report/2`, optional

  logex calls `report/2` with each message that the process of the device receives and that
  does not come from logex. It returns the input values that the message says changed, and
  `%{}` for a message that it does not know. An adapter that implements it reports its
  changes as they come, between reads. An adapter without it is only read.

  ### `close/1`, optional

  logex calls `close/1` 1 time, after the last write of 0. This occurs when the runner stops
  or dies.

  It also occurs when a start fails: logex closes every device that the start opened. If the
  first read after a successful `init/3` fails, logex also closes what `init/3` opened, and
  that device does not open. A restart closes a device that it opened again and then
  refused.

  ### `check/3`, optional

  `check/3` gets the arguments that `init/3` will get. It runs in the process of the host,
  when `bind!/2` checks the bindings. It returns the errors of the host in the options, 1
  line each, or `[]` for none. Thus a typing error in an option is an `ArgumentError` at the
  start, and not an I/O fault in the process of the device.

  `check/3` checks what the host wrote, and it does not reach a device. A device that
  cannot be opened is an `{:error, reason}` of `init/3`. `check/3` runs as code of the host,
  so what it raises is raised there.

  ## The process of a device

  The process of the device calls each callback but `check/3`. It traps exits. Thus when
  its runner dies, from a crash or a kill, the process writes 0 to each output a last time.
  Then it closes the adapter and stops. If the process hangs in a callback then, logex
  kills it after the idle watchdog and a poll period. A callback that hangs before the last
  write of 0 leaves no 0 and no `close/1`. A last write of 0 that hangs leaves no
  `close/1`.

  An adapter can link a process to the process of the device, for example a reader or the
  owner of a port. Such a link works as a link to any process. The `:normal` end of the
  linked process changes nothing. Another end stops the device with that reason. logex then
  writes 0 to each output 1 time and closes the adapter. The runner trips with
  `{:io, device, {:down, reason}}` and opens the device again at a restart.

  If an adapter must continue after the end of a helper process, it monitors the helper. The
  `{:DOWN, ...}` message of the monitor is a message as any other, and goes to `report/2`.

  ## Failures of a callback

  A callback that fails returns an error and does not raise. `read/1`, `write/2` and
  `report/2` return `{:error, reason, state}`, and `init/3` returns `{:error, reason}`. A
  device that does not answer is a state of the plant, not a bug.

  Each of these is also an I/O fault:

  - a raise, a throw or an exit in `init/3`, `read/1`, `write/2` or `report/2`
  - a result of a shape that this behaviour does not give
  - a value that does not fit its point
  - an address that is not an input point of the device, in the values of a read or a report
  - no answer in time

  An I/O fault trips the runner. At the start of the runner, the device does not open, and
  the start fails. logex ignores a raise, a throw or an exit in `close/1`.

  ## The functions of this module

  `points/1` groups the points of a configuration by device, which is what each `init/3`
  gets. `bind!/2` checks the bindings of a host against these points, as `Logex.Runner` does
  at its start. Each device that has a point must be bound, and each bound device must have a
  point.

  `Logex.IO.Sim` is the only adapter that logex includes. It is a device in memory, for tests
  and demos. An adapter for real hardware needs libraries, so it is part of the application
  of the host or of a separate package.
  """

  @typedoc """
  The address of a point: the integer fields of its location, the leftmost the highest. The
  address of `panel.i.1.3` is `[1, 3]`.
  """
  @type address :: [non_neg_integer, ...]

  @typedoc "Values by address."
  @type values :: %{optional(address) => number}

  @typedoc "The state of an adapter. The process of the device keeps it between callbacks."
  @type state :: term

  @doc "Opens the device `device`, which has the points `points`, with the options of its binding."
  @callback init(device :: String.t(), points :: [Logex.IO.Point.t()], opts :: keyword) ::
              {:ok, state} | {:error, reason :: term}

  @doc "Reads some or all of the input points of the device."
  @callback read(state) :: {:ok, values, state} | {:error, reason :: term, state}

  @doc "Writes all the output points of the device."
  @callback write(values, state) :: {:ok, state} | {:error, reason :: term, state}

  @doc """
  Gives the inputs that a message to the process of the device says changed, or `%{}` for a
  message that it does not know.
  """
  @callback report(message :: term, state) ::
              {:ok, values, state} | {:error, reason :: term, state}

  @doc "Closes the device, after the last write of 0."
  @callback close(state) :: :ok

  @doc """
  Gives the errors of the host in the options that `init/3` will get, 1 line each, or `[]`
  for none.
  """
  @callback check(device :: String.t(), points :: [Logex.IO.Point.t()], opts :: keyword) ::
              [String.t()]

  @optional_callbacks report: 2, close: 1, check: 3

  alias Logex.{Configuration, Declarations, Diagnostic}
  alias Logex.Configuration.Global
  alias Logex.IO.Point

  # The callbacks an adapter cannot do without.
  @required [init: 3, read: 1, write: 2]

  @doc """
  Gives the located points of a configuration, grouped by device:
  `%{device => [%Logex.IO.Point{}]}`.

  The points of each device are in the order in which the configuration declares them. logex
  opens each adapter with these points. A global with `at` is a point. Its device is the
  first part of its location, and its address is the integer fields of the location
  (`Logex.Configuration.location/1`). A configuration with no located global has no device.

  A located array is 1 point for each element. The elements are at consecutive addresses, in
  their order, and the last field of the address counts up. Each point has the name of its
  element and the element type of the array. For example, `var_global temps real[8] at
  card.i.0` gives `temps[0]` at `[0]` to `temps[7]` at `[7]`.

  `points/1` checks the configuration as `Logex.Runtime.start/1` does. A configuration that
  it refuses raises `ArgumentError` with the same words.
  """
  @spec points(Configuration.t()) :: %{optional(String.t()) => [Point.t(), ...]}
  def points(configuration) do
    configured!(configuration)

    configuration.globals
    |> Enum.flat_map(&point/1)
    |> Enum.group_by(fn {device, _point} -> device end, fn {_device, point} -> point end)
  end

  defp point(%Global{at: nil}), do: []

  defp point(%Global{name: name, at: at, type: {:array, type, dims}}) do
    {:ok, {device, io, fields}} = Configuration.location(at)

    for {_index, element, address} <- Logex.Array.points(name, dims, fields),
        do:
          {device, %Point{name: element, direction: direction(io), address: address, type: type}}
  end

  defp point(%Global{name: name, at: at, type: type}) do
    {:ok, {device, io, address}} = Configuration.location(at)
    [{device, %Point{name: name, direction: direction(io), address: address, type: type}}]
  end

  defp direction("i"), do: :input
  defp direction("q"), do: :output

  defp configured!(%Configuration{} = configuration),
    do: refused!(Configuration.check(configuration))

  # Anything else is refused in Logex.Runtime.start/1's own words, which io_test.exs holds
  # the two to. RV-24's review (F4): raised here, where it was Logex.Runtime.start/1 called
  # for its refusal alone, whose resource beside `:ok` broke the resource's opacity
  # (Dialyzer's `-Wopaque_union`).
  defp configured!(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Configuration{} from Logex.Configuration.new!/1, got: #{Logex.Lexer.inspected(other)}"
      )

  defp refused!([]), do: :ok

  defp refused!(diagnostics),
    do: raise(ArgumentError, Declarations.told(Enum.map(diagnostics, &Diagnostic.format/1)))

  @doc """
  Checks the bindings of a host against the devices of a configuration, as `Logex.Runner`
  does at its start.

  `io` maps the name of each device to its adapter. An adapter is a module that implements
  this behaviour, or `{module, options}`, where `options` is a keyword list. The result has 1
  tuple `{device, module, options, points}` for each device. The tuples are in the order of
  the device names, so that the devices always open in the same order.

  Each device that a point names must be bound, and each bound device must have a point. An
  error here is an error of the host. `bind!/2` raises them in 1 `ArgumentError`, 1 line
  each. A key that is not a string comes first, and then the devices in the order of their
  names. The message has the first 100 lines and then 1 line that counts the rest. logex cuts
  a name of a device that is longer than 4,096 bytes.

  The errors are these:

  - a device with no adapter. The line names the points at the device, at most the first 100,
    and counts the rest.
  - a bound device that no point is at. The line can suggest the name of a device.
  - a binding that is not an adapter
  - options of an adapter that are not a keyword list
  - an adapter that does not implement this behaviour. The line names the callbacks that it
    lacks.
  - for an adapter that does and has `check/3`: each error that `check/3` finds. A result of
    `check/3` that is not a list of messages is also an error.

  `bind!/2` checks the configuration first, as `points/1` does. An `io` that is not a map, or
  that is a struct, raises an `ArgumentError` with that error alone.

  ## Cost

  The time grows linearly with the number of devices, points and bindings, with 2
  exceptions. logex sorts the names, in n log n time. For a bound device that no point is at,
  logex compares its name with the name of each device, to suggest one.

  Only an error of the host causes that comparison. logex makes only the first 100 lines of
  the message, and only counts the rest. Thus many such bindings among many devices cost
  about as much time as their number.
  """
  @spec bind!(Configuration.t(), %{optional(String.t()) => module | {module, keyword}}) ::
          [{device :: String.t(), module, keyword, [Point.t(), ...]}]
  def bind!(configuration, io) do
    devices = points(configuration)
    io = io!(io)
    sorted = Enum.sort(Map.keys(devices))

    problems =
      Enum.flat_map(unnamed(io), &unnamed_key(&1, devices)) ++
        Enum.flat_map(
          names(devices, io),
          &device(&1, Map.fetch(devices, &1), Map.fetch(io, &1), sorted)
        )

    bound!(problems, sorted, devices, io)
  end

  defp io!(io) when is_map(io) and not is_struct(io), do: io

  defp io!(other),
    do:
      raise(
        ArgumentError,
        "io binds each device by its name to its adapter, a map such as " <>
          "%{\"panel\" => MyApp.PanelIO}, got: #{Logex.Lexer.inspected(other)}"
      )

  defp unnamed(io), do: Enum.sort(for key <- Map.keys(io), not is_binary(key), do: key)

  defp names(devices, io),
    do:
      Enum.sort(Enum.uniq(Map.keys(devices) ++ for(key <- Map.keys(io), is_binary(key), do: key)))

  # Decision 610: a line that quotes the key, or looks for a did-you-mean among the
  # devices, is made only among the first hundred a refusal tells (Declarations.told/3).
  defp unnamed_key(key, devices),
    do: [
      fn ->
        "io names each device by a string, got: #{Logex.Lexer.inspected(key)}" <>
          named(key, devices)
      end
    ]

  # An atom that spells a device's name is told the string.
  defp named(key, devices) when is_atom(key),
    do: spelled(Map.has_key?(devices, Atom.to_string(key)), Atom.to_string(key))

  defp named(_key, _devices), do: ""

  defp spelled(true, name), do: " — did you mean #{Logex.Lexer.inspected(name)}?"
  defp spelled(false, _name), do: ""

  # A device's problems: its points and its binding, each found or not; `sorted` is the
  # devices' names, sorted once a call, among which a did-you-mean is looked for.
  defp device(name, {:ok, points}, :error, _sorted),
    do: [
      "no adapter is bound to the device #{Logex.Lexer.quoted_text(name)}, which " <>
        at(name, points)
    ]

  defp device(name, :error, {:ok, _binding}, sorted),
    do: [
      fn ->
        "the device #{Logex.Lexer.quoted_text(name)} is bound, but no point is at it" <>
          Declarations.suggest(name, sorted, & &1, "devices")
      end
    ]

  defp device(name, {:ok, points}, {:ok, binding}, _sorted), do: adapter(name, binding, points)

  # Each point named with its location, as the configuration spells it, and since M5-13 a
  # located array's elements as the range they occupy, `temps[0]` to `temps[7]` (card.i.0
  # to card.i.7).
  defp at(device, [%Point{} = point]), do: "#{shown(device, point)} is at"

  # Since decision 629 the first hundred, each quoted only among them, and a count.
  defp at(device, points),
    do:
      points
      |> Enum.chunk_by(&array_of(&1.name))
      |> Enum.flat_map(&ranged/1)
      |> Declarations.named(&shown_at(device, &1))
      |> Kernel.<>(" are at")

  defp ranged([first, _ | _] = points) do
    last = List.last(points)
    ranged(array_of(first.name), first, last, points)
  end

  defp ranged(points), do: points

  defp ranged(nil, _first, _last, points), do: points
  defp ranged(_array, first, last, _points), do: [{first, last}]

  defp shown_at(device, {first, last}),
    do:
      "#{quoted(first.name)} to #{quoted(last.name)} (#{located_at(device, first)} to #{located_at(device, last)})"

  defp shown_at(device, %Point{} = point), do: shown(device, point)

  defp array_of(name), do: array_named(Logex.Name.element(name))
  defp array_named({array, _subscripts}), do: array
  defp array_named(nil), do: nil

  defp shown(device, %Point{name: name} = point),
    do: "#{quoted(name)} (#{located_at(device, point)})"

  defp located_at(device, %Point{direction: direction, address: address}),
    do: Enum.join([device, letter(direction) | Enum.map(address, &Integer.to_string/1)], ".")

  defp letter(:input), do: "i"
  defp letter(:output), do: "q"

  defp adapter(name, {module, opts}, points) when is_atom(module) and is_list(opts),
    do: adapted(name, module, points, opts, Keyword.keyword?(opts))

  defp adapter(name, {module, opts}, _points) when is_atom(module),
    do: unlisted(name, opts) ++ implemented(name, module)

  defp adapter(name, module, points) when is_atom(module),
    do: adapted(name, module, points, [], true)

  defp adapter(name, other, _points),
    do: [
      "the device #{Logex.Lexer.quoted_text(name)} is bound to #{Logex.Lexer.inspected(other)}: an adapter is a module that " <>
        "implements Logex.IO, or {module, options}"
    ]

  # Options that are a keyword list, given to an adapter that implements this behaviour, are
  # its own to check, where it has check/3.
  defp adapted(name, module, points, opts, true),
    do: checked(name, module, points, opts, implemented(name, module))

  defp adapted(name, module, _points, opts, false),
    do: unlisted(name, opts) ++ implemented(name, module)

  defp checked(name, module, points, opts, []),
    do: own(name, module, function_exported?(module, :check, 3), points, opts)

  defp checked(_name, _module, _points, _opts, lacking), do: lacking

  defp own(_name, _module, false, _points, _opts), do: []

  defp own(name, module, true, points, opts),
    do: told(name, module, module.check(name, points, opts))

  defp told(name, module, lines), do: lines(name, module, lines, messages?(lines))

  defp lines(name, _module, lines, true),
    do:
      for(
        line <- lines,
        do: "the device #{Logex.Lexer.quoted_text(name)}'s adapter options: #{line}"
      )

  defp lines(name, module, other, false),
    do: [
      "the device #{Logex.Lexer.quoted_text(name)} is bound to #{quoted(Logex.Lexer.inspected(module))}, whose check/3 gives a list of " <>
        "messages, got: #{Logex.Lexer.inspected(other)}"
    ]

  defp messages?([]), do: true
  defp messages?([line | lines]) when is_binary(line), do: messages?(lines)
  defp messages?(_other), do: false

  defp unlisted(name, opts),
    do: [
      "the device #{Logex.Lexer.quoted_text(name)}'s adapter options are a keyword list, got: #{Logex.Lexer.inspected(opts)}"
    ]

  defp implemented(name, module), do: lacking(name, module, Code.ensure_loaded?(module))

  defp lacking(name, module, false),
    do: [
      "the device #{Logex.Lexer.quoted_text(name)} is bound to #{quoted(Logex.Lexer.inspected(module))}, which is no module"
    ]

  defp lacking(name, module, true),
    do:
      missing(
        name,
        module,
        for({f, a} <- @required, not function_exported?(module, f, a), do: "#{f}/#{a}")
      )

  defp missing(_name, _module, []), do: []

  defp missing(name, module, callbacks),
    do: [
      "the device #{Logex.Lexer.quoted_text(name)} is bound to #{quoted(Logex.Lexer.inspected(module))}, which does not implement " <>
        "Logex.IO: it has no " <> either(callbacks)
    ]

  defp either([one]), do: one
  defp either([one, two]), do: "#{one} or #{two}"
  defp either([one | rest]), do: one <> ", " <> either(rest)

  defp bound!([], sorted, devices, io),
    do: for(name <- sorted, do: entry(name, Map.fetch!(io, name), Map.fetch!(devices, name)))

  defp bound!(problems, _sorted, _devices, _io),
    do: raise(ArgumentError, Declarations.told(problems))

  defp entry(name, {module, opts}, points), do: {name, module, opts, points}
  defp entry(name, module, points), do: {name, module, [], points}
  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
