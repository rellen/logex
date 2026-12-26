defmodule Logex.Runner.Clock.Manual do
  # Published text: M4-1, M4-4 and M6-5; docs/organisation.md §4.11.

  @moduledoc """
  A clock that a test moves.

  It is a process that holds a time and the timers that are set on it. It delivers no timer
  until the test says how much time passes. With it and `Logex.IO.Sim`, a run of the
  wall-clock runner is deterministic, and it repeats exactly from new processes. Its clock
  term, for the callbacks of `Logex.Runner.Clock`, is its pid.

      {:ok, clock} = Logex.Runner.Clock.Manual.start_link()
      Logex.Runner.Clock.Manual.wake_at(clock, pid, :tick, 10)
      :ok = Logex.Runner.Clock.Manual.advance(clock, 10)   # pid has handled :tick

  ## The functions

  `start_link/1` starts the clock at time 0, or at `now:`. `wait:` is the time for which
  `advance/2` waits for a receiver. It is 5000 ms unless set, from 1 ms to 4294967295, the
  longest that the VM waits for an answer.

  `advance/2` moves the time on by a number of milliseconds. It delivers each timer that is
  due on the way, the earliest first. Timers that are due at the same time go in the order in
  which they were set. While a receiver handles a timer, the clock reads the time of that timer. If
  the clock passed that time before, it reads the later time.

  `advance/2` runs in the process of the caller. That process sends each message and then
  calls its receiver through `:sys`. So `advance/2` continues only after the receiver handles
  the message. The order comes from 1 sender and 1 receiver, never from the order in which
  messages from 2 senders arrive.

  If a receiver sets a timer while it handles a timer, the same `advance/2` delivers it when
  its time is inside that advance. A later `advance/2` delivers it in the other case. The
  clock does not wait for other processes. A receiver must finish what it sends to others
  before it returns, as a call finishes.

  `pass/2` is for time that passes inside a step, such as the step of a slow device. The
  clock moves on and delivers nothing. The timers that it passes wait for the next `advance/2`,
  also an `advance(clock, 0)`, which delivers them in their order. The clock never goes back.

  `pending/1` gives the timers that wait, in the order in which `advance/2` delivers them.

  `wall_ms/1` gives the time of the clock as milliseconds since the Unix epoch. logex writes
  the header of a store with it.

  ## Receivers

  A receiver is an OTP process, such as a `GenServer`, as the runner and each device are. It
  answers `:sys` after it handles what it was sent. A receiver that does not answer within
  `wait:` is an error of the host, an `ArgumentError`. It is still busy with its message, or
  it is not an OTP process.

  `advance/2` passes over a receiver that is down. It also passes over one that goes down
  while it handles its message, with any reason, `:timeout` among them. A real timer also
  loses a message to a dead process.

  A receiver that `:sys.suspend/1` suspended answers `:sys` while its messages still wait. So
  `advance/2` continues before the receiver handles its timer. The receiver handles it after
  it resumes.

  The clock can go down in the middle of an `advance/2`, for example because a receiver
  kills it. `advance/2` then raises the `ArgumentError` of a clock that does not run. It does
  not exit. The process that advances can also be a receiver. Its message is then in its own
  mailbox when `advance/2` continues.

  ## Which process advances

  Advance a clock from 1 process at a time. There is 1 exception. While a receiver handles a
  message that an advance delivered, the receiver can advance the clock. This is time that
  passes inside a step, and it delivers the timers on the way, which `pass/2` does not.

  That `advance/2` delivers from the process of the receiver. Each other receiver handles its
  timer as usual, and a timer for this receiver stays in its mailbox. After the receiver
  handles its first message, the first `advance/2` continues from there. An example is a
  runner that is stuck in the run of a task, while its devices get their deadlines.
  """

  use GenServer

  @behaviour Logex.Runner.Clock

  alias Logex.Runner.Clock

  @options [:now, :wait]

  # The longest a process waits for an answer, 2^32 - 1 ms: a call refuses a longer one.
  @longest 4_294_967_295

  @doc """
  Starts a manual clock linked to the caller, at time 0 or `now:`. `advance/2` waits `wait:`
  ms for each receiver to which it delivers. `wait:` is 5000 unless set, from 1 to
  4294967295.
  """
  @spec child_spec(keyword) :: Supervisor.child_spec()

  @spec start_link() :: {:ok, pid}
  @spec start_link(keyword) :: {:ok, pid}
  def start_link(opts \\ []) do
    %{now: now, wait: wait} = options!(opts)
    started(GenServer.start_link(__MODULE__, {now, wait}))
  end

  # RV-24's review (F2): init/1 never fails nor ignores, so a start is `{:ok, clock}`
  # alone, which GenServer.start_link/3's spec does not say (`-Wmissing_return`).
  defp started({:ok, _clock} = started), do: started

  @doc """
  Moves the clock on by `ms`, 0 or more. It delivers each timer that is due on the way, in the
  order of time. Timers with the same time go in the order in which they were set. It returns
  after each receiver handles its message. The documentation of this module says what occurs
  with a receiver that is down or suspended.
  """
  @spec advance(pid, non_neg_integer) :: :ok
  def advance(clock, ms) do
    clock = clock!(clock)
    {target, wait} = called(clock, {:span, span!(ms, "advance/2")})
    delivered(clock, target, wait)
  end

  @doc """
  Moves the clock on by `ms`, 0 or more, and delivers nothing. This is time that passes inside
  a step.
  """
  @spec pass(pid, non_neg_integer) :: :ok
  def pass(clock, ms), do: GenServer.call(clock!(clock), {:pass, span!(ms, "pass/2")})

  @doc """
  Gives the timers that wait, `{at_ms, pid, message}`, in the order in which `advance/2`
  delivers them.
  """
  @spec pending(pid) :: [{at_ms :: integer, pid, message :: term}]
  def pending(clock), do: GenServer.call(clock!(clock), :pending)

  @impl Clock
  def now_ms(clock), do: GenServer.call(clock!(clock), :now)

  @impl Clock
  def wake_at(clock, pid, message, at_ms),
    do:
      GenServer.call(
        clock!(clock),
        {:wake_at, Clock.receiver!(pid), message, Clock.time!(at_ms)}
      )

  # M6-5 (decision 276): its own time, read as milliseconds since the Unix epoch, so that
  # a store's header is written deterministically, 1970-01-01T00:00:00Z at 0.
  @impl Clock
  def wall_ms(clock), do: now_ms(clock)

  @impl Clock
  def cancel(clock, timer), do: GenServer.call(clock!(clock), {:cancel, Clock.timer!(timer)})

  # Each timer due by `target`, taken from the clock one at a time, so that one a receiver
  # sets while it handles its own is taken in its order.
  defp delivered(clock, target, wait),
    do: deliver(called(clock, {:take, target}), clock, target, wait)

  defp deliver({:timer, pid, message}, clock, target, wait) do
    send(pid, message)
    handled(pid, message, wait)
    delivered(clock, target, wait)
  end

  defp deliver(:none, clock, target, _wait), do: called(clock, {:reach, target})

  # c3-io-contract-10 (RV-4): a clock that goes down in the middle of an advance, a
  # receiver killing it, is one that is not running, as one down before it is, its exit
  # never let out to the caller; every other call checks the clock first (clock!/1).
  defp called(clock, request) do
    GenServer.call(clock, request)
  catch
    :exit, reason -> gone!(Process.alive?(clock), clock, reason)
  end

  defp gone!(false, clock, _reason),
    do: raise(ArgumentError, "the manual clock #{Logex.Lexer.inspected(clock)} is not running")

  defp gone!(true, _clock, reason), do: exit(reason)

  # The caller sent the message, so a call from it through `:sys` is answered only once the
  # receiver has handled it. A receiver that is down, or the caller itself, needs no wait.
  # One that stops with the reason :timeout exits the call as a wait does, so only a
  # receiver still alive has not answered.
  defp handled(pid, message, wait) do
    :sys.get_state(pid, wait)
    :ok
  catch
    :exit, {:timeout, _} -> unanswered!(Process.alive?(pid), pid, message, wait)
    :exit, _down -> :ok
  end

  defp unanswered!(true, pid, message, wait),
    do: raise(ArgumentError, unanswered(pid, message, wait))

  defp unanswered!(false, _pid, _message, _wait), do: :ok

  # c3-io-contract-10 (RV-4): one that did not answer within wait: is a receiver still busy
  # with its message, or one that is no OTP process, never only the second.
  defp unanswered(pid, message, wait),
    do:
      "the manual clock waited #{wait} ms for #{Logex.Lexer.inspected(pid)} to handle #{Logex.Lexer.inspected(message)}: " <>
        "a receiver of its timers answers :sys once it has handled what it was sent, as a " <>
        "GenServer does, and this one did not within wait:, still busy with it or no OTP " <>
        "process"

  @impl GenServer
  def init({now, wait}),
    do: {:ok, %{now: now, wait: wait, seq: 0, timers: :gb_trees.empty(), refs: %{}}}

  @impl GenServer
  def handle_call(:now, _from, state), do: {:reply, state.now, state}

  def handle_call({:wake_at, pid, message, at}, _from, %{seq: seq} = state) do
    ref = make_ref()
    key = {at, seq}

    {:reply, ref,
     %{
       state
       | seq: seq + 1,
         timers: :gb_trees.insert(key, {ref, pid, message}, state.timers),
         refs: Map.put(state.refs, ref, key)
     }}
  end

  def handle_call({:cancel, ref}, _from, state),
    do: {:reply, :ok, cancelled(Map.fetch(state.refs, ref), ref, state)}

  def handle_call({:span, ms}, _from, state), do: {:reply, {state.now + ms, state.wait}, state}

  def handle_call({:take, target}, _from, state),
    do: taken(earliest(state.timers), target, state)

  def handle_call({:reach, target}, _from, state),
    do: {:reply, :ok, %{state | now: max(state.now, target)}}

  def handle_call({:pass, ms}, _from, state), do: {:reply, :ok, %{state | now: state.now + ms}}

  def handle_call(:pending, _from, state),
    do:
      {:reply,
       for(
         {{at, _seq}, {_ref, pid, message}} <- :gb_trees.to_list(state.timers),
         do: {at, pid, message}
       ), state}

  defp cancelled({:ok, key}, ref, state),
    do: %{state | timers: :gb_trees.delete(key, state.timers), refs: Map.delete(state.refs, ref)}

  defp cancelled(:error, _ref, state), do: state

  defp earliest(timers), do: earliest(:gb_trees.is_empty(timers), timers)

  defp earliest(true, _timers), do: :none
  defp earliest(false, timers), do: :gb_trees.smallest(timers)

  # The earliest timer, where its time is within the span, taken: the clock reads its time,
  # never going back.
  defp taken({{at, _seq} = key, {ref, pid, message}}, target, state) when at <= target,
    do:
      {:reply, {:timer, pid, message},
       %{
         state
         | now: max(state.now, at),
           timers: :gb_trees.delete(key, state.timers),
           refs: Map.delete(state.refs, ref)
       }}

  defp taken(_not_due, _target, state), do: {:reply, :none, state}

  # The options, checked in order: the list, each key, each key once, then each value.
  defp options!(opts) when is_list(opts), do: listed!(Keyword.keyword?(opts), opts)
  defp options!(opts), do: raise(ArgumentError, takes(opts))

  defp listed!(false, opts), do: raise(ArgumentError, takes(opts))

  defp listed!(true, opts) do
    keys = Keyword.keys(opts)
    known!(Enum.reject(keys, &(&1 in @options)))
    once!(keys -- Enum.uniq(keys))
    %{now: now!(Keyword.get(opts, :now, 0)), wait: wait!(Keyword.get(opts, :wait, 5000))}
  end

  defp takes(opts),
    do:
      "the manual clock takes a keyword list of options, now: and wait:, got: #{Logex.Lexer.inspected(opts)}"

  defp known!([]), do: :ok

  defp known!([key | _]),
    do:
      raise(
        ArgumentError,
        "the manual clock takes now: and wait:, got: #{Logex.Lexer.inspected(key)}"
      )

  # A key given twice, as `Logex.Runner.start_link/1` tells one (M5-13's review): which of
  # two values was meant is the caller's to say.
  defp once!([]), do: :ok

  defp once!([key | _]),
    do:
      raise(
        ArgumentError,
        "the manual clock takes each option once, got #{Logex.Lexer.inspected(key)} more than once"
      )

  defp now!(now) when is_integer(now), do: now

  defp now!(other),
    do:
      raise(
        ArgumentError,
        "the manual clock's now: is a whole number of milliseconds, got: #{Logex.Lexer.inspected(other)}"
      )

  defp wait!(wait) when wait in 1..@longest, do: wait

  defp wait!(other),
    do:
      raise(
        ArgumentError,
        "the manual clock's wait: is a whole number of milliseconds, 1 to #{@longest}, the " <>
          "longest the VM waits, got: " <> Logex.Lexer.inspected(other)
      )

  defp span!(ms, _function) when is_integer(ms) and ms >= 0, do: ms

  defp span!(other, function),
    do:
      raise(
        ArgumentError,
        "#{function} moves the clock on by a whole number of milliseconds, 0 or more, got: " <>
          Logex.Lexer.inspected(other)
      )

  # A manual clock is a process this module started, by its pid: one that is down, or is
  # another kind of process, is the host's mistake.
  defp clock!(clock) when is_pid(clock), do: started!(Process.info(clock, :dictionary), clock)
  defp clock!(other), do: raise(ArgumentError, expected(other))

  defp started!({:dictionary, dictionary}, clock),
    do: ours!(List.keyfind(dictionary, :"$initial_call", 0), clock)

  defp started!(nil, clock),
    do: raise(ArgumentError, "the manual clock #{Logex.Lexer.inspected(clock)} is not running")

  defp ours!({_key, {__MODULE__, :init, 1}}, clock), do: clock
  defp ours!(_other, clock), do: raise(ArgumentError, expected(clock) <> ", another process")

  defp expected(other),
    do:
      "expected a manual clock from Logex.Runner.Clock.Manual.start_link/1, got: #{Logex.Lexer.inspected(other)}"
end
