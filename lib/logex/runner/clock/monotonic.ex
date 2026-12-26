defmodule Logex.Runner.Clock.Monotonic do
  # Published text: M4-1; docs/organisation.md §4.11 and its "Risks".

  @moduledoc """
  The monotonic clock of the computer. The runner uses it unless its option `clock:` gives
  another clock (`Logex.Runner.Clock`).

  Its time is `System.monotonic_time/1` in milliseconds. `wake_at/4` uses
  `Process.send_after/4` with an absolute time on this clock. So a deadline never drifts by
  the time that a wake takes. The clock does not read its term, which is `nil` by convention.

  It sends a message for a time in the past immediately. A time later than the VM can time
  is an error of the host. On OTP 28, a measurement gave a limit of about 292 years after the VM
  starts.

  Its time comes from the source that `erlang:system_info(:os_monotonic_time_source)`
  names, which is `CLOCK_MONOTONIC` on Linux. That source does not count the time for which
  the computer is suspended. What a sleep does to a runner is **unverified**.
  """

  @behaviour Logex.Runner.Clock

  alias Logex.Runner.Clock

  @impl Clock
  def now_ms(_clock), do: System.monotonic_time(:millisecond)

  @impl Clock
  def wake_at(_clock, pid, message, at_ms),
    do: timed(Clock.receiver!(pid), message, Clock.time!(at_ms))

  # A time already past is now, so that one from before the VM started, which
  # Process.send_after/4 refuses, is sent at once too; one later than the VM can time is
  # the host's mistake.
  defp timed(pid, message, at) do
    Process.send_after(pid, message, max(at, now_ms(nil)), abs: true)
  rescue
    ArgumentError ->
      reraise ArgumentError,
              "the monotonic clock cannot wait until #{at}, later than the VM can time",
              __STACKTRACE__
  end

  # M6-5 (decision 276): the machine's wall clock, for a store's header alone.
  @impl Clock
  def wall_ms(_clock), do: System.os_time(:millisecond)

  @impl Clock
  def cancel(_clock, timer) do
    _ = Process.cancel_timer(Clock.timer!(timer))
    :ok
  end
end
