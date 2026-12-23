defmodule Logex.Runner.Options do
  @moduledoc false

  # Decision 515 (d), RV-25: what `Logex.Runner.start_link/1` is given. Internal.
  # Every option is checked here, in the caller, before anything starts, a mistake raised as
  # an `ArgumentError` (`options!/1`), which also reads what the start needs of its files;
  # and `child_spec/1`'s shutdown deadline is reckoned from the same options
  # (`shutdown_ms/1`).

  alias Logex.{Declarations, Runtime}
  alias Logex.IO.Point
  alias Logex.Runner.{Clock, Files, Forces, Forcing, Paths, Start, Times}

  # `steps:` is hidden (M4-4): a module of a test's standing in for Logex.Runtime's
  # steps, the one seam through which a test reaches a fault no host can cause, an
  # exception out of the core, `{:internal, message}` (docs/organisation.md §4.11).
  @options [
    :configuration,
    :io,
    :clock,
    :poll,
    :overhead,
    :idle,
    :write_limit,
    :open,
    :forces,
    :retain,
    :retain_period,
    :start,
    :name,
    :steps
  ]
  @steps [cycle_steps: 3, cycle_step: 2, cycle_outputs: 1]

  # A poll period and the idle watchdog are an interval's range, as a watchdog is
  # (decision 109); the share is the conventional table's span (decision 121).
  @interval 1..2_147_483_647
  @share 10..90

  # A store's period, the record's range (decision 275, M6-6, provisional).
  @period 100..3_600_000

  # Decision 398 (RV-11): a device's opening, its own limit's default (opens!/2).
  @open 5000

  # Decision 400 (RV-11): every file write and read decision 353 limits is limited by
  # `write_limit:`, apart from the heartbeat, "a few seconds" unless set: 5000 ms, some
  # twenty times the slowest store write measured on a machine whose every core was busy
  # (231 ms in 1,912, RV-4) and seven times the most a 10 ms sleep overshot there (668 ms,
  # RV-4's review), so that a healthy disk on a loaded machine meets it, and a disk that
  # has not answered in five seconds is a stalled one, told so.
  @write_limit 5000

  @shutdown 5000
  @longest 4_294_967_295

  def shutdown_ms(opts) when is_list(opts), do: shutdown_ms(Keyword.keyword?(opts), opts)
  def shutdown_ms(_opts), do: @shutdown

  # c1-runner-rounds-6 (RV-4): never more than the longest a supervisor waits, 2^32 - 1 ms,
  # which a long idle watchdog and poll period over many devices passed. Decision 400
  # (RV-11): the writer's write and the store's own each given the write limit, decision
  # 353's limit on them, where each was given the idle watchdog and a poll period.
  defp shutdown_ms(true, opts) do
    each = within(Keyword.get(opts, :idle), 500) + within(Keyword.get(opts, :poll), 10)
    limit = within(Keyword.get(opts, :write_limit), @write_limit)
    writes = (2 + forced_writes(Keyword.get(opts, :forces))) * limit
    min(@longest, max(@shutdown, bound(Keyword.get(opts, :io)) * each + writes))
  end

  defp shutdown_ms(false, _opts), do: @shutdown

  # Decision 472 (RV-18): a runner with a forces file may end with a force's write out and
  # a write of its own set to make, each within the write limit.
  defp forced_writes(nil), do: 0
  defp forced_writes(_forces), do: 2

  defp within(ms, _default) when is_integer(ms) and ms in @interval, do: ms
  defp within(_ms, default), do: default

  defp bound(io) when is_map(io), do: map_size(io)
  defp bound(_io), do: 0

  # The options, checked in the caller in order: the list, each key, each once, the two it
  # needs, and then each value, the configuration first, so that its bindings are checked
  # against a configuration that starts.
  def options!(opts) when is_list(opts), do: listed!(Keyword.keyword?(opts), opts)
  def options!(opts), do: raise(ArgumentError, takes(opts))

  defp listed!(false, opts), do: raise(ArgumentError, takes(opts))

  defp listed!(true, opts) do
    keys = Keyword.keys(opts)
    known!(Enum.reject(keys, &(&1 in @options)))
    once!(keys -- Enum.uniq(keys))
    configuration = needed!(Keyword.fetch(opts, :configuration), :configuration)
    io = needed!(Keyword.fetch(opts, :io), :io)
    runtime = Runtime.start(configuration)
    clock = Times.clock!(Keyword.get(opts, :clock, {Clock.Monotonic, nil}))
    poll = ms!(Keyword.get(opts, :poll, 10), :poll)
    overhead = share!(Keyword.get(opts, :overhead, 20))
    idle = ms!(Keyword.get(opts, :idle, 500), :idle)
    limit = ms!(Keyword.get(opts, :write_limit, @write_limit), :write_limit)
    file = file!(Keyword.get(opts, :forces))
    # c2-runner-persist-9: each path resolved once, here, against the directory the start
    # is made in, every read and write after made through it, so that a File.cd moves
    # neither file and two spellings of one path are one file to decision 356's check.
    # Since decision 400 (RV-11) a relative path's expansion, which reads that directory
    # through the VM's file server, is made in a process of its own within the write
    # limit, as every read of the start is, and before decision 325's check, which reads
    # the expanded paths.
    forces_at = Files.expanded!(file, :forces, limit)
    {store, store_at} = retain!(Keyword.get(opts, :retain), {file, forces_at}, clock, limit)
    mode = start!(Keyword.fetch(opts, :start), store)
    period = period!(Keyword.get(opts, :retain_period), store)
    devices = Logex.IO.bind!(configuration, io)
    opens = opens!(Keyword.get(opts, :open, @open), devices)
    steps = steps!(Keyword.get(opts, :steps, Runtime))

    points = %{
      configuration: configuration,
      types:
        Map.new(
          for {_device, _module, _opts, points} <- devices,
              %Point{direction: :input} = point <- points,
              do: {point.name, point.type}
        ),
      located: Forcing.located(configuration, devices),
      arrays: Forcing.input_arrays(configuration)
    }

    named = Files.held_files(store, store_at, file, forces_at)
    files = Enum.map(named, fn {at, role, _option, _given} -> {at, role} end)
    Files.unheld!(registered?(name!(Keyword.get(opts, :name))), Paths.held(files), named, limit)
    looked = Forces.forces_looked(file, forces_at, limit)
    Files.unlinked!(store, store_at, :retain, limit)
    {forces, unread} = Forces.read_forces(looked, file, forces_at, points, limit)

    {runtime, retain, at, copy} =
      Start.store_read!({store, store_at}, mode, configuration, runtime, clock, limit)

    {%{
       forces: forces,
       forces_unread: unread,
       forces_unknown: [],
       retain: retain,
       at: at,
       copy: copy,
       types: points.types,
       located: points.located,
       arrays: points.arrays,
       configuration: configuration,
       steps: steps,
       taker: taker(function_exported?(steps, :retained, 1), steps),
       retain_period: period,
       runtime: runtime,
       devices: devices,
       clock: clock,
       poll: poll,
       overhead: overhead,
       idle: idle,
       write_limit: limit,
       opens: opens,
       file: file,
       forces_at: forces_at,
       files: files,
       named: named
     }, Keyword.take(opts, [:name])}
  end

  defp takes(opts),
    do:
      "Logex.Runner.start_link/1 takes a keyword list of options, configuration:, io:, " <>
        "clock:, poll:, overhead:, idle:, write_limit:, open:, forces:, retain:, " <>
        "retain_period:, start: and name:, got: " <>
        Logex.Lexer.inspected(opts)

  defp known!([]), do: :ok

  defp known!([key | _]),
    do:
      raise(
        ArgumentError,
        "Logex.Runner takes configuration:, io:, clock:, poll:, overhead:, idle:, " <>
          "write_limit:, open:, forces:, retain:, retain_period:, start: and name:, got: " <>
          Logex.Lexer.inspected(key)
      )

  # A key given twice, the first repeated named: which of two values was meant is the
  # host's to say.
  defp once!([]), do: :ok

  defp once!([key | _]),
    do:
      raise(
        ArgumentError,
        "Logex.Runner takes each option once, got #{Logex.Lexer.inspected(key)} more than once"
      )

  defp needed!({:ok, value}, _key), do: value

  defp needed!(:error, :configuration),
    do:
      raise(
        ArgumentError,
        "Logex.Runner needs configuration:, the %Logex.Configuration{} it runs"
      )

  defp needed!(:error, :io),
    do:
      raise(
        ArgumentError,
        "Logex.Runner needs io:, each device its points are at bound by name to its adapter, " <>
          "%{} for a configuration with no point"
      )

  # The hidden seam: a module with the three steps of Logex.Runtime's it stands in for.
  defp steps!(module) when is_atom(module),
    do:
      stands_in!(
        Code.ensure_loaded?(module) and Enum.all?(@steps, &exported?(module, &1)),
        module
      )

  defp steps!(other), do: raise(ArgumentError, no_steps(other))

  defp exported?(module, {function, arity}), do: function_exported?(module, function, arity)

  defp stands_in!(true, module), do: module
  defp stands_in!(false, other), do: raise(ArgumentError, no_steps(other))

  # Decision 515 (c), RV-24: the refusal raised where it is meant, so that no call reaches
  # a clause only to raise (Dialyzer's "will never return").
  defp no_steps(other),
    do:
      "the runner's steps: is a module with cycle_steps/3, cycle_step/2 and " <>
        "cycle_outputs/1, standing in for Logex.Runtime's, got: #{Logex.Lexer.inspected(other)}"

  defp ms!(ms, _key) when ms in @interval, do: ms

  defp ms!(other, key),
    do:
      raise(
        ArgumentError,
        "the runner's #{key}: is a whole number of milliseconds, 1 to 2147483647, got: " <>
          Logex.Lexer.inspected(other)
      )

  # Decision 398 (RV-11): a device's opening, its adapter's init/3 and the first read, at a
  # start and where a restart opens it again, limited by a limit of its own, `open:`, the
  # heartbeat by the idle watchdog and a poll period as ever: a whole number of ms for
  # every device, or a map of device names to one, each device it names given its own and
  # every other the default, 5000 ms, "a module's open its own timeout", as Logix gives one
  # (decision 438: the option and its default as built, a few seconds as the write
  # limit's, where Logix's transition to Run waits 20 s for one attempt to connect,
  # decision 142). A
  # device it names that `io:` binds no adapter to, by a name of no device or a key that
  # is no string, is the host's mistake, as is a time out of an interval's range.
  defp opens!(ms, devices) when ms in @interval,
    do: Map.new(devices, fn {name, _module, _opts, _points} -> {name, ms} end)

  defp opens!(named, devices) when is_map(named) and not is_struct(named) do
    names = for {name, _module, _opts, _points} <- devices, do: name
    Enum.each(named, &open_named!(&1, names, named))
    Map.merge(opens!(@open, devices), named)
  end

  defp opens!(other, _devices), do: raise(ArgumentError, open_told(other))

  defp open_named!({name, ms}, names, named) when is_binary(name) and ms in @interval,
    do: bound_open!(name in names, name, names, named)

  defp open_named!(_entry, _names, named), do: raise(ArgumentError, open_told(named))

  defp bound_open!(true, _name, _names, _named), do: :ok

  defp bound_open!(false, name, names, _named),
    do:
      raise(
        ArgumentError,
        "the runner's open: names the device #{quoted(name)}, which io: binds no adapter to" <>
          Declarations.suggest(name, names, & &1, "devices")
      )

  defp open_told(other),
    do:
      "the runner's open: is how long a device's opening may take, a whole number of " <>
        "milliseconds from 1 to 2147483647, or a map of device names to one, got: " <>
        Logex.Lexer.inspected(other)

  # The forces file (decision 127): a path, or none, a runner that takes no force.
  defp file!(nil), do: nil
  defp file!(path) when is_binary(path) and path != "", do: path

  defp file!(other),
    do:
      raise(
        ArgumentError,
        "the runner's forces: is the path of the file its forces are kept in, a string, " <>
          "got: #{Logex.Lexer.inspected(other)}"
      )

  # M6-5 (decisions 271, 275 and 285): the store, a path, or none, a runner whose
  # retained values survive no crash; never the forces file's, and read through a clock
  # that gives the wall clock its header is written by (decisions 322 and 325).
  defp retain!(nil, _forces, _clock, _ms), do: {nil, nil}

  defp retain!(path, {path, _forces_at}, _clock, _ms),
    do:
      raise(
        ArgumentError,
        "the runner's retain: and forces: name one file, #{Logex.Lexer.inspected(path)}: the store and the " <>
          "forces file are two files"
      )

  defp retain!(path, {forces, forces_at}, {module, _clock} = clock, ms)
       when is_binary(path) and path != "" do
    at = Files.expanded!(path, :retain, ms)
    Files.apart!(Files.met(forces_at, at), path, forces)
    {walled!(function_exported?(module, :wall_ms, 1), clock, path), at}
  end

  defp retain!(other, _forces, _clock, _ms),
    do:
      raise(
        ArgumentError,
        "the runner's retain: is the path of the file its retained values are kept in, a " <>
          "string, got: #{Logex.Lexer.inspected(other)}"
      )

  defp registered?(nil), do: false
  defp registered?(name), do: is_pid(where(name))

  # c4-api-fuzz-9 (RV-4's review): a `{:via, module, term}` name whose module is no
  # registry, which GenServer calls in the caller to look the name up, is the host's
  # mistake told in the runner's words, where it escaped as an UndefinedFunctionError;
  # every other name GenServer checks in its own.
  @registry [register_name: 2, unregister_name: 1, whereis_name: 1, send: 2]

  defp name!({:via, module, _term} = name) when is_atom(module),
    do:
      registry!(
        Code.ensure_loaded?(module) and Enum.all?(@registry, &exported?(module, &1)),
        name
      )

  defp name!(name), do: name

  defp registry!(true, name), do: name

  defp registry!(false, {:via, module, _term} = name),
    do:
      raise(
        ArgumentError,
        "the runner's name: #{Logex.Lexer.inspected(name)} names #{Logex.Lexer.inspected(module)}, which is no " <>
          "registry: a via name's module exports register_name/2, unregister_name/1, " <>
          "whereis_name/1 and send/2"
      )

  # Since RV-4 the wall clock's answer is checked too, as a store's header holds it.
  defp walled!(true, clock, path) do
    _ = Times.wall!(clock)
    path
  end

  defp walled!(false, {module, _clock}, _path),
    do:
      raise(
        ArgumentError,
        "the runner's clock #{quoted(Logex.Lexer.inspected(module))} has no wall_ms/1, which a runner given " <>
          "retain: writes its store's time by"
      )

  # How a fresh start meets its store (decision 271): warm unless `start: :cold`, which a
  # runner with no store has nothing to start from (decision 323).
  defp start!(:error, _store), do: :warm
  defp start!({:ok, mode}, store) when mode in [:warm, :cold] and is_binary(store), do: mode

  defp start!({:ok, mode}, nil) when mode in [:warm, :cold],
    do:
      raise(
        ArgumentError,
        "the runner keeps no store, so start: #{Logex.Lexer.inspected(mode)} has none to start from: start " <>
          "it with retain: a path"
      )

  defp start!({:ok, other}, _store),
    do:
      raise(
        ArgumentError,
        "the runner's start: is :warm, a fresh start from its store, or :cold, from the " <>
          "configuration's initial values, got: #{Logex.Lexer.inspected(other)}"
      )

  # M6-6 (decision 275): how often a runner given a store writes it, 1000 ms unless set or
  # nil, as `forces:` and `retain:` take nil for none, a whole number of milliseconds from
  # 100 to 3,600,000, the record's range (provisional); given to a runner that keeps no
  # store, the host's mistake, as `start:` is (decision 323).
  defp period!(nil, nil), do: nil
  defp period!(nil, _store), do: 1000
  defp period!(ms, store) when ms in @period and is_binary(store), do: ms

  defp period!(ms, nil) when ms in @period,
    do:
      raise(
        ArgumentError,
        "the runner keeps no store, so retain_period: #{ms} has none to write: start it " <>
          "with retain: a path"
      )

  defp period!(other, _store),
    do:
      raise(
        ArgumentError,
        "the runner's retain_period: is how often it writes its store, a whole number of " <>
          "ms from 100 to 3600000, got: #{Logex.Lexer.inspected(other)}"
      )

  # The take-out a period makes: through the hidden seam's `retained/1` where its module
  # has one, so that a test sees when it comes, and otherwise Logex.Runtime's.
  defp taker(true, steps), do: steps
  defp taker(false, _steps), do: Runtime

  defp share!(share) when share in @share, do: share

  defp share!(other),
    do:
      raise(
        ArgumentError,
        "the runner's overhead: is the share of the time kept for its own work, a whole " <>
          "number of percent from 10 to 90, got: #{Logex.Lexer.inspected(other)}"
      )

  def where(name) do
    GenServer.whereis(name)
  rescue
    _not_a_name -> :not_a_name
  catch
    :exit, _not_a_name -> :not_a_name
  end

  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
