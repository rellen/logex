defmodule Logex.PhaseLawsTest do
  @moduledoc """
  A task's next due time (decision 726): `Logex.Phase.past/3`, which each periodic run and each
  due time that an edge skips passes through, for every due time, interval and time.
  """
  use ExUnit.Case
  use Lynx.Case
  alias Logex.Phase

  # A due time still to come stands. One that has come moves past now, no more than one
  # interval past it, by a whole number of intervals.
  def in_phase?(due, next, _interval, now) when next > now, do: due === next

  def in_phase?(due, next, interval, now),
    do: due > now and due - interval <= now and rem(due - next, interval) === 0

  laws "phase" do
    postlude "phase"

    law next_due(next, interval, now),
      requires: is_integer(next) and is_integer(interval) and interval > 0 and is_integer(now),
      ensures: in_phase?(Phase.past(next, interval, now), next, interval, now),
      proof: ~LEAN"exact T next interval now requires"
  end
end
