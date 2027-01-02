defmodule Logex.Phase do
  @moduledoc false
  # How a due time of an interval moves past `now`, the one place the runtime does it, for
  # a task that runs and for one whose due time is skipped (decision 39). It is a module of
  # its own so that a law can be proved about it for every input
  # (`laws/test/phase_laws_test.exs`; decision 726), as `Logex.Wrap` is, and a change here
  # that changes the compiled code can break the law's proof
  # (docs/implementation/testing-laws.md). Internal: its callers have checked their
  # arguments.
  #
  # `past/3` gives the next due time: one that has come moves past `now` by whole
  # intervals, so that it keeps its phase and is never more than one interval ahead. One
  # still to come stands, and so does nil, the due time of a task with no interval.

  @doc false
  def past(next, interval, now) when is_integer(next) and next <= now,
    do: next + (div(now - next, interval) + 1) * interval

  def past(next, _interval, _now), do: next
end
