defmodule Logex.IO.Sim do
  # Published text: M4-1, M4-4, M5-13, RV-4, RV-17 and RV-21; docs/organisation.md §4.11;
  # decisions 112, 142, 399, 443, 462, 476, 477, 479, 496, 517, 529 and 710.

  @moduledoc """
  A simulated device: an adapter whose device is a small process that a test owns.

  The tests of the runner and the examples use it. A test starts a sim and binds it to a
  device by name: `io: %{"panel" => {Logex.IO.Sim, sim: panel}}`. Then it sets the inputs of
  the sim and reads what the runner wrote to its outputs:

      {:ok, panel} = Logex.IO.Sim.start_link(reports: true)
      Logex.IO.Sim.set(panel, [0], 1)              # before a runner opens it: an address is a list
      # ... a runner started with io: %{"panel" => {Logex.IO.Sim, sim: panel}} ...
      Logex.IO.Sim.set(panel, "panel.i.0", 1)      # after that: as the configuration writes it
      Logex.IO.Sim.outputs(panel)                  # the last value written to each output

  ## Addresses

  Before a runner opens the sim, an address is the list of the adapter, such as `[1, 3]` for
  `panel.i.1.3` (`Logex.IO`). After that, it is the text of the configuration, such as
  `"panel.i.0"`. This text is the location in its only spelling. A bit is `"panel.i.1.3"`. An
  element of a located array has a separate address: with `temps real[8] at card.i.0`,
  `temps[3]` is at `"card.i.3"`. So a test sets the button at `panel.i.0` as `"panel.i.0"`,
  and reads the motor at `drive.q.0` as `%{"drive.q.0" => 1}`.

  A runner opens a sim when its process for a device calls `init/3`
  (`lib/logex/runner/device.ex`). The sim keeps the name of that device after the device
  closes it, between runners and after a stop. If another device holds the sim, logex refuses
  the open. The refused open names nothing. The sim keeps the name of its holder, and thus
  its addresses and the spelling of its writes. A test that calls the callbacks itself does not
  open the sim as a runner does, and its sim keeps the list form.

  These functions use the addresses:

  - `set/3` and `set/2` take a list before a runner opens the sim, and the text after that.
    The other form is an error of the test, and the message names the form that the sim
    takes. A text of an output, of another device or of no location in its only spelling is
    also an error, for example `"panel.I.0"` or `"panel.i.00"`. A text of an input that no
    point reads, not past `inputs:`, is set as a list is. No point reads it.
  - `outputs/1` and `writes/1` give lists before a runner opens the sim, and the text after
    that. Each write has the spelling of the device that a runner last opened the sim for,
    also a write from before that open. This is possible because a sim is the sim of 1
    device. `writes/1` makes the text in the process of the caller, so the sim does only the
    work of the list.
  - `fail/3` with `{:value, address, value}` takes the address of the adapter: a list of
    whole numbers, as before a runner opens the sim. A different form is an error of the
    test. The runner names this address as the configuration writes it. So the address stays a
    list, also for an address that no point reads.
  - The refusal of an address past `inputs:` names the address in the form that the test
    gave. After a runner opens the sim, it is for example:
    `the sim has 8 inputs, at the addresses "card.i.0" to "card.i.7", got: "card.i.9"`

  ## The functions of the test

  `start_link/1` starts a sim linked to the caller. Its options are these:

  - `reports: true` makes the sim report each change of an input to the device that opened
    it, as a device that can report does. Without it, the device is only read.
  - `clock:` is a manual clock (`Logex.Runner.Clock.Manual`), on which a delay passes. With
    no `clock:`, a delay sleeps in real time.
  - `wait:` is the time that `set/2` and `set/3` wait for the device that opened the sim to
    handle a report. It is 5000 ms unless set, from 1 ms to 4294967295, the longest that the
    VM waits for an answer.
  - `inputs:` and `outputs:` give the number of points that the sim has in each direction,
    `[0]` to `[n - 1]`. `nil` means as many as it gets. With a number, logex refuses at bind
    a located array that goes past it, such as `temps real[10] at card.i.0` on a sim of 8
    inputs.
  - `writes:` is the number of writes that the sim keeps, its newest. It is 100,000 unless
    set.

  The sim takes each option 1 time, and it refuses a key that is given 2 times.

  `set/3` sets 1 input, at its address. `set/2` sets several, from a map of addresses to
  values. Each value is a number, an integer or a float. The runner checks it against the
  type of its point, and a real point takes both. An input that is not set reads 0.

  The sim refuses an address past `inputs:`. The message names the first such address in
  order, and the sim sets nothing.

  If the sim reports, it sends the inputs that changed to the device that opened it, as 1
  report. The caller sends the report and waits until the device handles it. So when a test
  sets an input and then moves the clock, the device already handled the change. logex passes
  over a device that is down. It also passes over a device that goes down while it handles
  the report, with any reason, `:timeout` among them. A device that is alive and does not
  answer within `wait:` is an error of the test.

  These functions read the sim:

  - `outputs/1` gives the last value written to each output, by address.
  - `writes/1` gives the writes in order, so a test can assert that an output got its 0
    only 1 time.
    It gives the newest 100,000, or as many as `writes:` says. So a sim that gets a write at
    each poll for hours keeps a record of a limited size.
  - `reads/1` gives the number of reads, the failed reads among them.
  - `closed?/1` says if the device was closed after it was last opened.

  ## Failures that a test asks for

  `fail/3` makes the sim act 1 failure on the next call of the callback that it names:
  `:init`, `:read`, `:write`, `:report` or `:close`. The failures for the same callback occur
  in the order in which `fail/3` got them, each 1 time. For `:report`, only the call for a report
  that the sim sent counts. The failures are these:

  - `{:error, reason}`: the callback returns it as its error.
  - `:raise`, `:throw` and `:exit`: they occur in the process of the device.
  - `:hang`: the call never returns.
  - `{:delay, ms}`: the time passes on the clock of the sim, or the call sleeps. Then the
    call continues as usual.
  - `{:value, address, value}`, for `:read` or `:report`: the call gives this value beside the
    values of the device. The value need not fit its point, and the address need not be a
    point.

  `:close` takes no `{:error, reason}` and no value.

  ## Hold a reread

  `hold/1` holds the next reread of the device until `let_go/1`. A reread is the read that a
  restart does of a device that stayed up. `holding?/1` says if a reread waits in the hold.
  So a test on the real clock can let a released device poll, while the runner waits for the
  reread of the device before it.

  The process of a device sends itself a fence message immediately before a reread. That message
  waits in its mailbox while the adapter reads. The sim looks at the newest fence in the
  mailbox of the process that reads. If no read of this sim found that fence before, the read
  is the read of a restart.

  So the read of a poll goes past the hold, also for a tripped or a released device. It
  goes past with any other message in the mailbox, also the fence of a reread that the poll
  waited behind. A poll that goes past the hold continues as usual, and a failure that
  `fail/3` gave for `:read` occurs in it.

  When `let_go/1` releases the held read, that read continues as usual. A failure that
  `fail/3` gave for `:read` in the meantime occurs in it, and `reads/1` counts the read only
  then.

  If the process of a held read goes down, the hold is spent, and `holding?/1` is `false`.
  For example, this occurs when the runner stops the wait for a reread and kills the
  process (`{:io_init, device, :timeout}`). Then `let_go/1` raises, as for a sim that holds
  nothing.

  These 3 calls are errors of the test:

  - `hold/1` on a sim that holds already
  - `let_go/1` on a sim that holds nothing
  - `let_go/1` of a hold that no reread came to

  Each raises an `ArgumentError` with a fixed message and leaves the sim as it was. So a test
  whose hold never worked fails. After that third call, the hold stays ready for the next
  reread.

  ## The callbacks of the adapter

  The sim implements `Logex.IO`:

  - `check/3` gives the errors in the options of the binding. The only option is `sim:`,
    given 1 time. The sim must run, and no other device can hold it open. With `inputs:` or
    `outputs:`, each point past the sim is also an error. `check/3` gives the first 10 such
    points and then counts the rest. So `Logex.IO.bind!/2` raises these errors in the process
    of the host.
  - `init/3` refuses the same errors, and raises the first of them. It opens the sim for the process
    of the device that calls it, and the sim reports to that process.
  - `read/1` gives all the input points of the device, by address.
  - `write/2` records what it gets.
  - `report/2` gives the input points of a report that the sim sent, and `%{}` for any other
    message.
  - `close/1` marks the device as closed.

  A sim is the sim of 1 device. After the process of a device opens it, another process can
  open it only when the first closed it or went down. So 2 devices that are bound to 1 sim
  never share its inputs and outputs. The process that opened it can open it again.

  ## Errors of the test

  A wrong option, sim, address, value or failure is an error of the test. It raises
  `ArgumentError` with a fixed message.
  """

  use GenServer

  @behaviour Logex.IO

  alias Logex.IO.Point
  alias Logex.Runner.Clock.Manual

  @options [:reports, :clock, :wait, :inputs, :outputs, :writes]
  @callbacks [:init, :read, :write, :report, :close]

  # The longest a process waits for an answer, 2^32 - 1 ms: a call refuses a longer one.
  @longest 4_294_967_295

  # The writes a sim keeps unless `writes:` says otherwise (c6-pmi-7).
  @kept 100_000

  # Decision 515 (c), RV-24: the host contract's types (decision 523).

  @typedoc "A simulated device, by its pid."
  @type sim :: pid

  @typedoc """
  The address of a point, as a test sets or reads it. It is a list, such as `[0]`, before a
  runner opens the sim. After that, it is the text of the configuration, such as
  `"panel.i.0"`.
  """
  @type address :: Logex.IO.address() | String.t()

  @typedoc "A callback in which `fail/3` acts a failure."
  @type callback :: :init | :read | :write | :report | :close

  @typedoc "A failure that `fail/3` acts, as the documentation of this module gives them."
  @type failure ::
          {:error, reason :: term}
          | :raise
          | :throw
          | :exit
          | :hang
          | {:delay, non_neg_integer}
          | {:value, Logex.IO.address(), value :: term}

  @spec child_spec(keyword) :: Supervisor.child_spec()

  @doc """
  Starts a simulated device linked to the caller. Its options are these:

  - `reports:` true or false, false unless set
  - `clock:` a manual clock for its delays, or nil
  - `wait:` in ms, 5000 unless set, from 1 to 4294967295
  - `inputs:` and `outputs:` the number of points that it has in each direction, 1 or more.
    nil, the value unless set, means as many as it gets.
  - `writes:` the number of writes that it keeps, its newest, 1 or more, 100,000 unless set
  """
  @spec start_link() :: {:ok, sim}
  @spec start_link(keyword) :: {:ok, sim}
  def start_link(opts \\ []), do: started(GenServer.start_link(__MODULE__, options!(opts)))

  # RV-24's review (F2): init/1 never fails nor ignores, so a start is `{:ok, sim}` alone,
  # which GenServer.start_link/3's spec, naming `:ignore` and `{:error, reason}`, does not
  # say (Dialyzer's `-Wmissing_return`).
  defp started({:ok, _sim} = started), do: started

  @doc """
  Sets the input at `address` to `value`. If the sim reports and the value changed, it
  reports the change.

  The address is a list, such as `[0]`, before a runner opens the sim. After that, it is the
  text of the configuration, such as `"panel.i.0"`.
  """
  @spec set(sim, address, number) :: :ok
  def set(sim, address, value) do
    sim = sim!(sim)
    setting(sim, &%{addressed!(&1, address, sim) => value!(value)})
  end

  @doc """
  Sets several inputs, from a map of addresses to values. A sim that reports sends them as 1
  report. Each address has the form that `set/3` takes.
  """
  @spec set(sim, %{optional(address) => number}) :: :ok
  def set(sim, values) do
    sim = sim!(sim)
    setting(sim, &inputs!(values, &1, sim))
  end

  @doc """
  Gives the last value written to each output, by address. The address is a list, such as
  `[0]`, before a runner opens the sim. After that, it is the text of the configuration, such
  as `"drive.q.0"`.
  """
  @spec outputs(sim) :: %{optional(address) => number}
  def outputs(sim), do: GenServer.call(sim!(sim), :outputs)

  @doc """
  Gives the writes that the sim keeps, in order. Each is the values that `write/2` got, by
  address as `outputs/1` gives them.
  """
  @spec writes(sim) :: [%{optional(address) => number}]
  def writes(sim) do
    {writes, named} = GenServer.call(sim!(sim), :writes)
    each_spelled(writes, named)
  end

  @doc "Gives the number of reads, the failed reads among them."
  @spec reads(sim) :: non_neg_integer
  def reads(sim), do: GenServer.call(sim!(sim), :reads)

  @doc "Says if the device was closed after it was last opened."
  @spec closed?(sim) :: boolean
  def closed?(sim), do: GenServer.call(sim!(sim), :closed)

  @doc """
  Makes the sim act the failure `how` on the next call of `callback`, after the failures that
  `fail/3` got for it before.
  """
  @spec fail(sim, callback, failure) :: :ok
  def fail(sim, callback, how) do
    sim = sim!(sim)
    GenServer.call(sim, {:fail, callback!(callback), failure!(callback, how)})
  end

  @doc "Holds the next reread of the device, the read of a restart, until `let_go/1`."
  @spec hold(sim) :: :ok
  def hold(sim) do
    sim = sim!(sim)
    held!(GenServer.call(sim, :hold), sim)
  end

  @doc """
  Lets the held reread continue. A call with no hold, or with a hold that no reread came to,
  is an error of the test.
  """
  @spec let_go(sim) :: :ok
  def let_go(sim) do
    sim = sim!(sim)
    let!(GenServer.call(sim, :let_go), sim)
  end

  @doc "Says if a reread waits in the hold."
  @spec holding?(sim) :: boolean
  def holding?(sim), do: GenServer.call(sim!(sim), :holding)

  defp held!(:ok, _sim), do: :ok

  defp held!(:held, sim),
    do:
      raise(
        ArgumentError,
        "the simulated device #{Logex.Lexer.inspected(sim)} holds its next reread already: let_go/1 " <>
          "lets it go"
      )

  defp let!(:ok, _sim), do: :ok

  defp let!(:unheld, sim),
    do:
      raise(
        ArgumentError,
        "the simulated device #{Logex.Lexer.inspected(sim)} holds no reread: hold/1 holds its next"
      )

  # Decision 477 (RV-18): a hold armed that no reread has come to, let go, is the test's
  # mistake, where it was taken back: a test whose hold never engaged fails.
  defp let!(:unreached, sim),
    do:
      raise(
        ArgumentError,
        "the simulated device #{Logex.Lexer.inspected(sim)} holds no reread yet: hold/1 armed the hold, " <>
          "and no restart has read the device since"
      )

  # The inputs set, and, where they changed and the sim reports to a device, reported to
  # it from the caller, which then waits through `:sys` until the device has handled it.
  # Decision 517 (e) (RV-21): the addresses are taken by the device the sim is named for
  # as the set reaches it, so that where a runner opened it between the look and the set
  # they are taken again, by the name it has now, and never set by the one it had.
  defp setting(sim, taken), do: setting(sim, taken, GenServer.call(sim, :named))

  defp setting(sim, taken, named),
    do: set!(GenServer.call(sim, {:set, taken.(named), named}), sim, taken)

  # M5-13's review: an address past the sim's inputs, where it was started with `inputs:`,
  # is the test's mistake, as a point bound past them is the host's, and nothing is set.
  # Decision 517 (e) (RV-21): once a runner has opened the sim, in the configuration's
  # text, as the test wrote it.
  defp set!(:renamed, sim, taken), do: setting(sim, taken)

  # RV-32's review, F2: the sim's own count, which `inputs:` gave and may be long, is
  # quoted through the cut as the address is. Where a runner has opened the sim an
  # address is the configuration's text, which names no number past the cut, so a count
  # past it is never reached there.
  defp set!({:past, address, size, nil}, _sim, _taken),
    do:
      raise(
        ArgumentError,
        "the sim has #{Logex.Lexer.shown_number(size)} #{noun(:input, size)}, at the " <>
          "addresses [0] to [#{Logex.Lexer.shown_number(size - 1)}], got: " <>
          Logex.Lexer.inspected(address, charlists: :as_lists)
      )

  defp set!({:past, address, size, named}, _sim, _taken),
    do:
      raise(
        ArgumentError,
        "the sim has #{size} #{noun(:input, size)}, at the addresses " <>
          "#{Logex.Lexer.inspected(at(named, :input, [0]))} to #{Logex.Lexer.inspected(at(named, :input, [size - 1]))}, " <>
          "got: #{Logex.Lexer.inspected(at(named, :input, address))}"
      )

  defp set!({reporter, changed, wait}, sim, _taken),
    do: reported(reporter, {__MODULE__, sim, changed}, wait)

  defp reported(nil, _report, _wait), do: :ok

  # A device that stops with the reason :timeout exits the call as a wait does, so only a
  # device still alive has not answered.
  defp reported(pid, report, wait) do
    send(pid, report)
    :sys.get_state(pid, wait)
    :ok
  catch
    :exit, {:timeout, _} -> unanswered!(Process.alive?(pid), pid, wait)
    :exit, _down -> :ok
  end

  defp unanswered!(true, pid, wait), do: raise(ArgumentError, unanswered(pid, wait))
  defp unanswered!(false, _pid, _wait), do: :ok

  defp unanswered(pid, wait),
    do:
      "Logex.IO.Sim waited #{wait} ms for #{Logex.Lexer.inspected(pid)}, the device that opened it, to " <>
        "handle its report: a device is an OTP process, as the runner's are, which answers " <>
        ":sys once it has handled what it was sent"

  @impl Logex.IO
  def check(device, points, opts), do: misbound(opts, {device, points})

  @impl Logex.IO
  def init(device, points, opts) do
    sim = bound!(opts, {device, []})
    points = points!(points)
    first!(past(GenServer.call(sim, :sizes), {device, points}), sim)
    act(take(sim, :init), :init, %{device: device}, fn _given -> opened(sim, device, points) end)
  end

  # Decision 462: each read's take names the newest fence in its process's mailbox, the
  # device's, so that the sim tells a restart's read from a poll's.
  @impl Logex.IO
  def read(%{sim: sim} = state),
    do:
      reading(GenServer.call(sim, {:take, :read, fence(Process.info(self(), :messages))}), state)

  # Decision 462: a sim holding its next reread answers `:armed` to its take, taking
  # nothing, and the read, a restart's, waits in the hold until the test lets it go; then
  # it takes its failure past the hold and goes on as usual, as a poll's does at once.
  defp reading(:armed, %{sim: sim} = state) do
    GenServer.call(sim, :held, :infinity)
    reading(GenServer.call(sim, {:take, :read, :past_hold}), state)
  end

  defp reading(taken, %{sim: sim, inputs: inputs} = state) do
    act(taken, :read, state, fn given ->
      {:ok, Map.merge(GenServer.call(sim, {:inputs, inputs}), given), state}
    end)
  end

  # The newest fence in the device's mailbox, this process's, nil where none waits: the
  # one `Logex.Runner.Device` sends itself just before it reads again (decision 142's
  # reread), which waits there while the adapter reads, and stays until the device
  # handles it, so that a poll queued before the fence reads with it there still.
  defp fence({:messages, messages}),
    do: List.last(for {Logex.Runner.Device, :fence, fence} <- messages, do: fence)

  @impl Logex.IO
  def write(values, %{sim: sim} = state) do
    values = values!(values)

    act(take(sim, :write), :write, state, fn _given ->
      GenServer.call(sim, {:written, values})
      {:ok, state}
    end)
  end

  @impl Logex.IO
  def report({__MODULE__, sim, changed}, %{sim: sim, inputs: inputs} = state) do
    act(take(sim, :report), :report, state, fn given ->
      {:ok, Map.merge(Map.take(changed, inputs), given), state}
    end)
  end

  def report(_message, state), do: {:ok, %{}, state}

  @impl Logex.IO
  def close(%{sim: sim} = state) do
    act(take(sim, :close), :close, state, fn _given ->
      GenServer.call(sim, :close)
      :ok
    end)
  end

  defp opened(sim, device, points) do
    open!(GenServer.call(sim, {:opened, self(), device, runner?()}), sim)

    {:ok,
     %{
       sim: sim,
       device: device,
       inputs: for(%Point{direction: :input, address: address} <- points, do: address),
       outputs: for(%Point{direction: :output, address: address} <- points, do: address)
     }}
  end

  # Decision 517 (e) (RV-21): whether the process that opens the sim is a runner's device,
  # `Logex.Runner.Device`'s, which a runner starts for each device it binds, rather than a
  # test that calls the adapter's callbacks itself, which keeps the list form.
  defp runner?, do: Process.get(:"$initial_call") == {Logex.Runner.Device, :init, 1}

  # A sim another device opened meanwhile, though no device held it when its options were
  # checked, is refused as the check refuses it.
  defp open!(:ok, _sim), do: :ok
  defp open!({:held, pid, device}, sim), do: raise(ArgumentError, holding(sim, pid, device))

  defp holding(sim, pid, device),
    do:
      "the simulated device #{Logex.Lexer.inspected(sim)} is the device #{quoted(device)}'s, opened by " <>
        "#{Logex.Lexer.inspected(pid)}, which has not closed it: a sim is one device's"

  # The next failure told to a callback, taken, with the clock a delay passes on.
  defp take(sim, callback), do: GenServer.call(sim, {:take, callback})

  # A failure acted out in the calling process, the device's; `go` is the call as usual,
  # given the values a `{:value, ...}` adds.
  defp act({:none, _clock}, _callback, _state, go), do: go.(%{})
  defp act({{:error, reason}, _clock}, :init, _state, _go), do: {:error, reason}
  defp act({{:error, reason}, _clock}, _callback, state, _go), do: {:error, reason, state}

  defp act({:raise, _clock}, callback, %{device: device}, _go),
    do:
      raise(
        "the simulated device #{Logex.Lexer.inspected(device)} raised in #{callback}, as fail/3 told it"
      )

  defp act({:throw, _clock}, callback, _state, _go), do: throw({__MODULE__, callback})
  defp act({:exit, _clock}, callback, _state, _go), do: exit({__MODULE__, callback})
  defp act({:hang, _clock}, _callback, _state, _go), do: Process.sleep(:infinity)

  defp act({{:delay, ms}, clock}, _callback, _state, go) do
    delayed(clock, ms)
    go.(%{})
  end

  defp act({{:value, address, value}, _clock}, _callback, _state, go),
    do: go.(%{address => value})

  defp delayed(nil, ms), do: Process.sleep(ms)
  defp delayed(clock, ms), do: Manual.pass(clock, ms)

  @impl GenServer
  def init(options) do
    {:ok,
     Map.merge(options, %{
       inputs: %{},
       outputs: %{},
       writes: [],
       count: 0,
       reads: 0,
       closed: false,
       reporter: nil,
       device: nil,
       failures: %{},
       hold: nil,
       found: nil,
       named: nil
     })}
  end

  @impl GenServer
  def handle_call({:set, values, named}, _from, %{named: named} = state),
    do:
      set_in(
        values |> Map.keys() |> Enum.reject(&within?(&1, state.sizes.input)) |> Enum.sort(),
        values,
        state
      )

  def handle_call({:set, _values, _named}, _from, state), do: {:reply, :renamed, state}

  def handle_call(:outputs, _from, state),
    do: {:reply, spelled(state.named, :output, state.outputs), state}

  # RV-21's review: the writes as they are kept and the name they are spelled by, the
  # spelling the caller's (writes/1), so that a sim keeping 100,000 writes spends no more
  # of its own time on writes/1 once a runner has opened it than before, a runner's device
  # waiting on it meanwhile.
  def handle_call(:writes, _from, state),
    do: {:reply, {Enum.reverse(Enum.take(state.writes, state.kept)), state.named}, state}

  def handle_call(:named, _from, state), do: {:reply, state.named, state}

  def handle_call(:reads, _from, state), do: {:reply, state.reads, state}
  def handle_call(:closed, _from, state), do: {:reply, state.closed, state}

  def handle_call({:fail, callback, how}, _from, state),
    do:
      {:reply, :ok,
       %{state | failures: Map.update(state.failures, callback, [how], &(&1 ++ [how]))}}

  def handle_call({:take, :read, :past_hold}, _from, state), do: taken(:read, state)

  # Decision 462: a read whose newest fence no read found before is a restart's, the fence
  # noted as found, held where a hold is armed; any other is a poll's, which passes the
  # hold by.
  def handle_call({:take, :read, fence}, _from, %{found: found} = state)
      when is_reference(fence) and fence != found,
      do: reread(%{state | found: fence})

  def handle_call({:take, :read, _polled}, _from, state), do: taken(:read, state)
  def handle_call({:take, callback}, _from, state), do: taken(callback, state)

  # Decision 462: the hold armed by hold/1, a reread waiting in it its caller, `{:holding,
  # from, monitor}`, answered by let_go/1; a reread whose process goes down meanwhile
  # spends it (handle_info/2). Since decision 477 (RV-18) a let-go of the hold armed, no
  # reread in it, is the test's mistake, the hold left armed, where it was taken back.
  def handle_call(:hold, _from, %{hold: nil} = state), do: {:reply, :ok, %{state | hold: :armed}}
  def handle_call(:hold, _from, state), do: {:reply, :held, state}

  def handle_call(:held, {pid, _tag} = from, %{hold: :armed} = state),
    do: {:noreply, %{state | hold: {:holding, from, Process.monitor(pid)}}}

  def handle_call(:held, _from, state), do: {:reply, :ok, state}

  def handle_call(:let_go, _from, %{hold: {:holding, from, monitor}} = state) do
    Process.demonitor(monitor, [:flush])
    GenServer.reply(from, :ok)
    {:reply, :ok, %{state | hold: nil}}
  end

  def handle_call(:let_go, _from, %{hold: :armed} = state), do: {:reply, :unreached, state}

  def handle_call(:let_go, _from, state), do: {:reply, :unheld, state}

  def handle_call(:holding, _from, state),
    do: {:reply, match?({:holding, _from, _monitor}, state.hold), state}

  def handle_call({:opened, pid, device, runner}, _from, state),
    do: opening(holder(state), pid, {device, runner}, state)

  def handle_call(:holder, _from, state), do: {:reply, holder(state), state}
  def handle_call(:sizes, _from, state), do: {:reply, state.sizes, state}

  def handle_call({:inputs, addresses}, _from, state),
    do: {:reply, Map.new(addresses, &{&1, Map.get(state.inputs, &1, 0)}), state}

  def handle_call({:written, values}, _from, state),
    do:
      {:reply, :ok,
       recorded(%{
         state
         | outputs: Map.merge(state.outputs, values),
           writes: [values | state.writes],
           count: state.count + 1
       })}

  def handle_call(:close, _from, state), do: {:reply, :ok, %{state | closed: true}}

  # Decision 462: a held reread whose process went down, killed by a runner that gave it up
  # (decision 479), spends the hold, which holds nothing then; `let_go/1` takes the monitor
  # out, its message with it, so no other comes. Any other message, which nothing the sim
  # is called by sends, is passed over, where GenServer's default logged it.
  @impl GenServer
  def handle_info(
        {:DOWN, monitor, :process, _pid, _reason},
        %{hold: {:holding, _, monitor}} = state
      ),
      do: {:noreply, %{state | hold: nil}}

  def handle_info(_message, state), do: {:noreply, state}

  # The newest `kept` of the writes made, newest first, `count` of them held; the list cut
  # back to them only once it holds twice as many, so that a write costs a constant on the
  # whole.
  defp recorded(%{count: count, kept: kept} = state) when count > 2 * kept,
    do: %{state | writes: Enum.take(state.writes, kept), count: kept}

  defp recorded(state), do: state

  # A restart's read, held where a hold is armed, taken at once where none is.
  defp reread(%{hold: :armed} = state), do: {:reply, :armed, state}
  defp reread(state), do: taken(:read, state)

  # The next failure told to a callback, taken, a read counted.
  defp taken(callback, state) do
    {how, rest} = next(Map.get(state.failures, callback, []))

    {:reply, {how, state.clock},
     counted(callback, %{state | failures: Map.put(state.failures, callback, rest)})}
  end

  defp next([]), do: {:none, []}
  defp next([how | rest]), do: {how, rest}

  defp counted(:read, state), do: %{state | reads: state.reads + 1}
  defp counted(_callback, state), do: state

  # Who holds the sim open: the process that opened it, while it is alive and has not
  # closed it, with the device it opened it for; nil for none.
  defp holder(%{reporter: pid, closed: false, device: device}) when is_pid(pid),
    do: alive(Process.alive?(pid), pid, device)

  defp holder(_state), do: nil

  defp alive(true, pid, device), do: {pid, device}
  defp alive(false, _pid, _device), do: nil

  # Decision 517 (e) (RV-21): the device a runner opened the sim for last, by whose name
  # its addresses are taken and given from then on, kept once the device closes it, and
  # by an open of a test's own; and the values by address, each spelled as the
  # configuration writes it once a runner has opened the sim, `panel.i.0` an input's and
  # `drive.q.0` an output's, a list until then.
  defp named(true, device, state), do: %{state | named: device}
  defp named(false, _device, state), do: state

  defp spelled(nil, _direction, values), do: values

  defp spelled(named, direction, values),
    do: Map.new(values, fn {address, value} -> {at(named, direction, address), value} end)

  # Every write, each address spelled once for them all, so that a sim that keeps 100,000
  # writes of a few outputs spells a few, not 100,000 of each; in the caller's process,
  # writes/1's, since RV-21's review.
  defp each_spelled(writes, nil), do: writes

  defp each_spelled(writes, named) do
    names = Map.new(Enum.uniq(Enum.flat_map(writes, &Map.keys/1)), &{&1, at(named, :output, &1)})
    Enum.map(writes, &Map.new(&1, fn {address, value} -> {Map.fetch!(names, address), value} end))
  end

  # Opened by the process that holds it, or by any once none does; named for the device
  # only where it is opened, since RV-21's review, so that an open refused, another
  # device holding the sim, leaves the name its holder's, where it renamed the sim for the
  # device it refused.
  defp opening({holder, held}, pid, _opener, state) when holder != pid,
    do: {:reply, {:held, holder, held}, state}

  defp opening(_holder, pid, {device, runner}, state),
    do:
      {:reply, :ok,
       named(runner, device, %{state | reporter: pid, device: device, closed: false})}

  # The device a sim reports to: the one that opened it, where it reports and an input
  # changed.
  defp set_in([address | _past], _values, state),
    do: {:reply, {:past, address, state.sizes.input, state.named}, state}

  defp set_in([], values, state) do
    changed =
      for {address, value} <- values,
          Map.get(state.inputs, address, 0) != value,
          into: %{},
          do: {address, value}

    {:reply, {reporter(state.reports, state.reporter, changed), changed, state.wait},
     %{state | inputs: Map.merge(state.inputs, values)}}
  end

  defp reporter(true, pid, changed) when is_pid(pid) and map_size(changed) > 0, do: pid
  defp reporter(_reports, _pid, _changed), do: nil

  # The options, checked in order: the list, each key, each key once, then each value.
  defp options!(opts) when is_list(opts), do: listed!(Keyword.keyword?(opts), opts)
  defp options!(opts), do: raise(ArgumentError, takes(opts))

  defp listed!(false, opts), do: raise(ArgumentError, takes(opts))

  defp listed!(true, opts) do
    keys = Keyword.keys(opts)
    known!(Enum.reject(keys, &(&1 in @options)))
    once!(keys -- Enum.uniq(keys))

    %{
      reports: reports!(Keyword.get(opts, :reports, false)),
      clock: clock!(Keyword.get(opts, :clock)),
      wait: wait!(Keyword.get(opts, :wait, 5000)),
      sizes: %{
        input: size!(Keyword.get(opts, :inputs), :inputs),
        output: size!(Keyword.get(opts, :outputs), :outputs)
      },
      kept: kept!(Keyword.get(opts, :writes, @kept))
    }
  end

  # c6-pmi-7 (RV-4): the writes a sim keeps, its newest, 100,000 unless set, so that one
  # written again every poll period for hours holds a bounded record (decision 710).
  defp kept!(n) when is_integer(n) and n >= 1, do: n

  defp kept!(other),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim's writes: is how many writes it keeps, its newest, 1 or more, got: " <>
          Logex.Lexer.inspected(other)
      )

  # M5-13: how many points of a direction the sim has, nil for as many as it is given.
  defp size!(nil, _key), do: nil
  defp size!(n, _key) when is_integer(n) and n >= 1, do: n

  defp size!(other, key),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim's #{key}: is how many points it has, 1 or more, or nil for as many " <>
          "as it is given, got: " <> Logex.Lexer.inspected(other)
      )

  defp takes(opts),
    do:
      "Logex.IO.Sim takes a keyword list of options, reports:, clock:, wait:, inputs:, " <>
        "outputs: and writes:, got: " <> Logex.Lexer.inspected(opts)

  defp known!([]), do: :ok

  defp known!([key | _]),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim takes reports:, clock:, wait:, inputs:, outputs: and writes:, got: " <>
          Logex.Lexer.inspected(key)
      )

  # A key given twice, as `Logex.Runner.start_link/1` tells one (M5-13's review): which of
  # two values was meant is the caller's to say.
  defp once!([]), do: :ok

  defp once!([key | _]),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim takes each option once, got #{Logex.Lexer.inspected(key)} more than once"
      )

  defp reports!(reports) when is_boolean(reports), do: reports

  defp reports!(other),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim's reports: is true or false, got: #{Logex.Lexer.inspected(other)}"
      )

  # A manual clock, which Logex.Runner.Clock.Manual checks in its own words.
  defp clock!(nil), do: nil

  defp clock!(clock) do
    Manual.now_ms(clock)
    clock
  end

  defp wait!(wait) when wait in 1..@longest, do: wait

  defp wait!(other),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim's wait: is a whole number of milliseconds, 1 to #{@longest}, the " <>
          "longest the VM waits, got: " <> Logex.Lexer.inspected(other)
      )

  # A sim is a process this module started, by its pid: what is wrong with one, `[]` for
  # none, and the sim itself where nothing is.
  defp sim!(sim), do: first!(unsimulated(sim), sim)

  defp unsimulated(sim) when is_pid(sim), do: started(Process.info(sim, :dictionary), sim)
  defp unsimulated(other), do: [expected(other)]

  defp started({:dictionary, dictionary}, sim),
    do: ours(List.keyfind(dictionary, :"$initial_call", 0), sim)

  defp started(nil, sim),
    do: ["the simulated device #{Logex.Lexer.inspected(sim)} is not running"]

  defp ours({_key, {__MODULE__, :init, 1}}, _sim), do: []
  defp ours(_other, sim), do: [expected(sim) <> ", another process"]

  defp expected(other),
    do:
      "expected a simulated device from Logex.IO.Sim.start_link/1, got: #{Logex.Lexer.inspected(other)}"

  defp first!([], value), do: value
  defp first!([mistake | _rest], _value), do: raise(ArgumentError, mistake)

  # The options it is bound with, `sim:` alone, a sim that is running and that no other
  # device holds open: each mistake in them, the sim's first, and then each other key; and
  # since M5-13 each point past the sim's own, where it was started with `inputs:` or
  # `outputs:`.
  defp misbound(opts, device) when is_list(opts),
    do: bound(Keyword.keyword?(opts) and Keyword.has_key?(opts, :sim), opts, device)

  defp misbound(opts, device), do: bound(false, opts, device)

  defp bound(true, opts, device) do
    sim = Keyword.fetch!(opts, :sim)

    simulated(unsimulated(sim), sim, device) ++
      twice(length(Keyword.get_values(opts, :sim))) ++
      for key <- Enum.uniq(Keyword.keys(opts)) -- [:sim],
          do: "Logex.IO.Sim is bound with sim: alone, got: #{Logex.Lexer.inspected(key)}"
  end

  defp bound(false, opts, _device),
    do: [
      "Logex.IO.Sim is bound with its sim, {Logex.IO.Sim, sim: sim}, got the options " <>
        Logex.Lexer.inspected(opts)
    ]

  # c3-io-contract-8 (RV-4): `sim:` once, as each option of start_link/1 is, the first of
  # two no longer taken silently.
  defp twice(1), do: []
  defp twice(n), do: ["Logex.IO.Sim is bound with sim: once, got it #{n} times"]

  defp simulated([], sim, device),
    do: free(GenServer.call(sim, :holder), sim) ++ past(GenServer.call(sim, :sizes), device)

  defp simulated(mistakes, _sim, _device), do: mistakes

  # M5-13: a point the sim has no point for, an address past its last of that direction or
  # of more than one field, each told with the sim's own range, the first ten and then a
  # count of the rest (`Logex.Array.capped/2`), so that a located array past the sim's
  # points, `temps real[10] at card.i.0` on a sim of 8 inputs, is told at each element past.
  defp past(sizes, {device, points}),
    do:
      Logex.Array.capped(
        for(
          %Point{direction: direction, address: address} = point <- points,
          size = Map.fetch!(sizes, direction),
          not within?(address, size),
          do: beyond(point, device, size)
        ),
        &"and #{&1} more point#{plural(&1)} past the sim's"
      )

  defp within?(_address, nil), do: true
  defp within?([n], size), do: n < size
  defp within?(_fields, _size), do: false

  defp beyond(%Point{name: name, direction: direction, address: address}, device, size),
    do:
      "#{quoted(name)} is at #{quoted(at(device, direction, address))}, past the sim's #{size} " <>
        "#{noun(direction, size)}, #{quoted(at(device, direction, [0]))} to " <>
        "#{quoted(at(device, direction, [size - 1]))}"

  defp at(device, :input, address), do: Enum.join([device, "i" | address], ".")
  defp at(device, :output, address), do: Enum.join([device, "q" | address], ".")

  defp noun(:input, 1), do: "input"
  defp noun(:input, _size), do: "inputs"
  defp noun(:output, 1), do: "output"
  defp noun(:output, _size), do: "outputs"

  defp plural(1), do: ""
  defp plural(_n), do: "s"

  # Held by none, or by the very process that asks, which may open it again.
  defp free(nil, _sim), do: []
  defp free({pid, _device}, _sim) when pid == self(), do: []
  defp free({pid, device}, sim), do: [holding(sim, pid, device)]

  # The sim init/3 opens, its options' first mistake raised.
  defp bound!(opts, device), do: Keyword.fetch!(first!(misbound(opts, device), opts), :sim)

  defp points!(points), do: each_point!(points?(points), points)

  defp points?([]), do: true
  defp points?([%Point{} | points]), do: points?(points)
  defp points?(_other), do: false

  defp each_point!(true, points), do: points

  defp each_point!(false, points),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim opens a device given its points, a list of %Logex.IO.Point{}, got: " <>
          Logex.Lexer.inspected(points)
      )

  # The values the runner's device writes, by the adapter's own address, a list.
  defp values!(values) when is_map(values) and not is_struct(values) do
    Enum.each(values, fn {address, value} -> {address!(address), value!(value)} end)
    values
  end

  defp values!(other), do: raise(ArgumentError, by_address(other))

  # The inputs a test sets, by the address set/3 takes.
  defp inputs!(values, named, sim) when is_map(values) and not is_struct(values),
    do:
      Map.new(values, fn {address, value} -> {addressed!(named, address, sim), value!(value)} end)

  defp inputs!(other, _named, _sim), do: raise(ArgumentError, by_address(other))

  defp by_address(other),
    do:
      "values go by address, a map of addresses to numbers, got: #{Logex.Lexer.inspected(other)}"

  # Decision 517 (e) (RV-21): an input's address as a test gives one, a list until a runner
  # has opened the sim and from then on the configuration's text, the device's own input,
  # `panel.i.0`, read as the configuration reads a location (`Logex.Configuration.
  # location/1`), its one spelling, and taken as its list, `[0]`; the other form, and a
  # text that is no input of the device's, the test's mistake, its message naming the
  # form the sim takes (decision 529).
  defp addressed!(nil, address, _sim) when is_list(address), do: address!(address)

  defp addressed!(nil, address, sim) when is_binary(address),
    do:
      raise(
        ArgumentError,
        "no runner has opened the simulated device #{Logex.Lexer.inspected(sim)}, so it knows no device's " <>
          "name: until one has, an input's address is a list of whole numbers, [0], got: " <>
          Logex.Lexer.inspected(address)
      )

  defp addressed!(nil, address, _sim), do: address!(address)

  defp addressed!(named, address, sim) when is_binary(address),
    do: located!(Logex.Configuration.location(address), named, address, sim)

  defp addressed!(named, address, sim),
    do:
      raise(
        ArgumentError,
        "a runner has opened the simulated device #{Logex.Lexer.inspected(sim)} for the device #{quoted(named)}: " <>
          "an input's address is the configuration's text from then on, " <>
          "#{Logex.Lexer.inspected(at(named, :input, [0]))}, got: " <>
          Logex.Lexer.inspected(address, charlists: :as_lists)
      )

  defp located!({:ok, {named, "i", fields}}, named, _address, _sim), do: fields

  defp located!({:ok, {named, "q", _fields}}, named, address, sim),
    do:
      raise(
        ArgumentError,
        "#{Logex.Lexer.inspected(address)} is an output of the device #{quoted(named)}, and set/2 and set/3 " <>
          "set the simulated device #{Logex.Lexer.inspected(sim)}'s inputs"
      )

  defp located!({:ok, {device, _io, _fields}}, named, address, sim),
    do:
      raise(
        ArgumentError,
        "#{Logex.Lexer.inspected(address)} is the device #{quoted(device)}'s, and the simulated device " <>
          "#{Logex.Lexer.inspected(sim)} is the device #{quoted(named)}'s, its inputs " <>
          "#{Logex.Lexer.inspected(at(named, :input, [0]))} and on"
      )

  defp located!(:error, named, address, _sim),
    do:
      raise(
        ArgumentError,
        "#{Logex.Lexer.inspected(address)} is no address as the configuration writes one, an input of " <>
          "the device #{quoted(named)} as #{Logex.Lexer.inspected(at(named, :input, [0]))}"
      )

  defp address!([_ | _] = address), do: whole!(fields?(address), address)
  defp address!(other), do: raise(ArgumentError, unaddressed(other))

  defp fields?([]), do: true
  defp fields?([field | fields]) when is_integer(field) and field >= 0, do: fields?(fields)
  defp fields?(_other), do: false

  defp whole!(true, address), do: address
  defp whole!(false, other), do: raise(ArgumentError, unaddressed(other))

  # Decision 515 (c), RV-24: the refusal raised where it is meant, so that no call reaches
  # a clause only to raise (Dialyzer's "will never return").
  defp unaddressed(other),
    do:
      "an address is a list of whole numbers, 0 or more, as `panel.i.1.3`'s is [1, 3], " <>
        "got: #{Logex.Lexer.inspected(other)}"

  # M5-10: a real point's value is a float or an integer, which the runner stores as its
  # nearest real (decision 166); every other point's an integer, which the runner checks.
  defp value!(value) when is_number(value), do: value

  defp value!(other),
    do: raise(ArgumentError, "a point's value is a number, got: #{Logex.Lexer.inspected(other)}")

  defp callback!(callback) when callback in @callbacks, do: callback

  defp callback!(other),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim fails one of its callbacks, :init, :read, :write, :report or :close, " <>
          "got: #{Logex.Lexer.inspected(other)}"
      )

  # What each callback can act out: a close neither gives an error back nor a value, and
  # only a read or a report gives a value.
  defp failure!(:close, {:error, _reason} = how), do: cannot!(how, :close)
  defp failure!(callback, {:error, _reason} = how) when callback in @callbacks, do: how
  defp failure!(_callback, how) when how in [:raise, :throw, :exit, :hang], do: how
  defp failure!(_callback, {:delay, ms} = how) when is_integer(ms) and ms >= 0, do: how

  defp failure!(callback, {:value, address, value}) when callback in [:read, :report],
    do: {:value, address!(address), value}

  defp failure!(callback, {:value, _address, _value} = how), do: cannot!(how, callback)

  defp failure!(_callback, other),
    do:
      raise(
        ArgumentError,
        "a failure is {:error, reason}, :raise, :throw, :exit, :hang, {:delay, ms} with ms " <>
          "0 or more, or, for a read or a report, {:value, address, value}, got: " <>
          Logex.Lexer.inspected(other)
      )

  defp cannot!(how, callback),
    do:
      raise(
        ArgumentError,
        "Logex.IO.Sim cannot act out #{Logex.Lexer.inspected(how)} in #{callback}"
      )

  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
