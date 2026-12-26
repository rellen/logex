defmodule Logex.Runner.Clock do
  # Published text: M4-1 and M6-5; docs/organisation.md §4.11; decisions 276, 322, 353, 394 and
  # 400.

  @moduledoc """
  The behaviour of a clock, from which the wall-clock runner reads the time, so that a test
  can move time.

  `Logex.Runtime` reads no clock. The runner reads the time of the plant through this
  behaviour, and no other part of logex reads it. The runner and its writer also read the
  monotonic clock of the computer. They do this only to limit a file call to `write_limit:`
  in real time. A manual clock does not move that time.

  ## A clock

  A clock is a module and a term that the callbacks of the module take: `{module, clock}`.
  logex has 2 clocks:

  - `Logex.Runner.Clock.Monotonic` is the monotonic clock of the computer. It does not read
    its term.
  - `Logex.Runner.Clock.Manual` is a process that a test moves. Its term is its pid.

  Time is a whole number of milliseconds, an integer that never goes back.

  ## The callbacks

  `now_ms/1` gives the time of the clock.

  `wake_at/4` sends a message to a process 1 time, at an absolute time on the clock, and not
  earlier. For a time in the past, it sends the message at the first moment at which the clock
  can. For the manual clock, that is its next `advance/2`. `wake_at/4` gives a reference for
  `cancel/2`.

  `cancel/2` stops a timer before the clock delivers it. It returns `:ok` both when a timer
  waits and when none waits. A message that was sent stays in the mailbox of its receiver. So
  a receiver that cancels a timer must ignore an old message of it.

  `wall_ms/1` is optional. It gives the wall clock of the host, in whole milliseconds from
  the Unix epoch. A runner with `retain:` writes it into the header of its store, for a
  person and for `status/1`. The runner never times anything by it.

  The monotonic clock gives the wall clock of the computer, `System.os_time/1`. The manual
  clock gives its own time, as milliseconds from the epoch. A runner with no store can use a
  clock without `wall_ms/1`. A runner with `retain:` refuses such a clock as an error of the
  host.

  ## Errors of the host

  A receiver is a process, given by its pid. A time is an integer. A timer is the reference
  that `wake_at/4` gave. Anything else is an error of the host. For each such error, the 2
  clocks raise an `ArgumentError` with the same message.

  The runner checks a clock of the host also, when it starts. A time from `now_ms/1` must be a
  whole number from -9223372036854775808 to 9223372036854775807. A time from `wall_ms/1` must
  be a whole number of milliseconds since the Unix epoch, from year 0 to year 9999. A value
  that is not is an error of the host when the start of the runner reads it. After the start,
  a clock that gives such a value is a clock that fails (`Logex.Runner`).
  """

  @typedoc """
  The term that the callbacks of a clock take. `Logex.Runner.Clock.Manual` takes its pid.
  `Logex.Runner.Clock.Monotonic` does not read it.
  """
  @type clock :: term

  @doc """
  Gives the time of the clock, in whole milliseconds. It is never less than a time that the
  clock gave before.
  """
  @callback now_ms(clock) :: integer

  @doc "Sends `message` to `pid` 1 time, at `at_ms` on the clock and not earlier."
  @callback wake_at(clock, pid, message :: term, at_ms :: integer) :: reference

  @doc "Stops a timer of `wake_at/4`, if the clock did not deliver it."
  @callback cancel(clock, timer :: reference) :: :ok

  @doc "Gives the wall clock of the host, in whole milliseconds since the Unix epoch."
  @callback wall_ms(clock) :: integer

  @optional_callbacks wall_ms: 1

  @doc false
  # The checks both clocks make of what a host hands them, one message a rule.
  @spec receiver!(pid) :: pid
  def receiver!(pid) when is_pid(pid), do: pid

  def receiver!(other),
    do:
      raise(
        ArgumentError,
        "a timer wakes a process, given by its pid, got: #{Logex.Lexer.inspected(other)}"
      )

  @doc false
  @spec time!(integer) :: integer
  def time!(at) when is_integer(at), do: at

  def time!(other),
    do:
      raise(
        ArgumentError,
        "a timer's time is a whole number of milliseconds on its clock, got: #{Logex.Lexer.inspected(other)}"
      )

  @doc false
  @spec timer!(reference) :: reference
  def timer!(timer) when is_reference(timer), do: timer

  def timer!(other),
    do:
      raise(
        ArgumentError,
        "a timer is cancelled by the reference wake_at/4 gave it, got: #{Logex.Lexer.inspected(other)}"
      )
end
