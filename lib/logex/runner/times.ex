defmodule Logex.Runner.Times do
  @moduledoc false

  # Decision 515 (d), RV-25: the runner's clock as the runner reads it. Internal.
  # The clock and its callbacks checked at the start; every time and wall-clock reading
  # checked, one that is no time the runner can hold told to the runner, which trips
  # naming the clock (decision 394), or raised to the host at a start.

  # Decision 394 (RV-11): the times a runner holds, as the renewal's `:atomics` holds them.
  @time_range -9_223_372_036_854_775_808..9_223_372_036_854_775_807

  def now(%{clock: {module, clock}} = state), do: whole(time(module, clock), state)

  # The clock read as clocked/1 reads it, its failure a shutdown, without the closure, so
  # that the check of its answer costs a round nothing more than the closure did.
  defp time(module, clock) do
    module.now_ms(clock)
  rescue
    exception -> exit({:shutdown, {:clock, Exception.message(exception)}})
  catch
    :exit, reason -> exit({:shutdown, {:clock, reason}})
  end

  # c3-io-contract-9 (RV-4): a time that is no whole number of milliseconds is a clock that
  # fails. Decision 394 (RV-11): it, and one out of the range a time is held in, a signed
  # 64-bit integer as the renewal's `:atomics` and the timers take, trips the runner,
  # naming the clock, `{:clock, {:now_ms, answer}}`, where it stopped it as a shutdown: the
  # runner tells itself, a message it takes as it next handles one, and the work in hand
  # goes on with the last time it refreshed its devices at, so that no read of the clock
  # halfway through a request ends the runner; since decision 441 (RV-16) a reading inside
  # a round is thrown with the state it found, the round stopping there and tripping at
  # once (in_round/1), where it ran on with no time passed; the trip zeroes every output,
  # and a restart brings the line back once the clock is mended (clock_answer/1, the range
  # as built, decision 441).
  defp whole(ms, _state) when is_integer(ms) and ms in @time_range, do: ms

  defp whole(other, %{in_round: events} = state) when is_list(events),
    do: throw({Logex.Runner, :clock, {:now_ms, other}, state})

  defp whole(other, state), do: wrong_clock({:now_ms, other}, Map.get(state, :refreshed, 0))

  defp wrong_clock(cause, fallback) do
    send(self(), {Logex.Runner, :clock, cause})
    fallback
  end

  # A restart's look at the clock first (decision 394): one that still answers no time is
  # the restart's answer, `{:error, {:clock, cause}}`, the runner left tripped, and so is a
  # wall clock no store's header holds where a store is named; a mended one restarts, the
  # clock's notices from before it, sent while the runner stood tripped, taken as nothing.
  def clock_answer(%{clock: {module, clock}} = state),
    do: walled_answer(time_answer(time(module, clock)), state)

  defp time_answer(ms) when is_integer(ms) and ms in @time_range, do: :ok
  defp time_answer(other), do: {:error, {:now_ms, other}}

  defp walled_answer(:ok, %{retain: nil}), do: :ok
  defp walled_answer(:ok, state), do: wall_answer(wall(state.clock))
  defp walled_answer(failed, _state), do: failed

  defp wall_answer({:ok, _at}), do: :ok
  defp wall_answer({:error, {:clock, cause}}), do: {:error, cause}

  def clock_notices_dropped do
    receive do
      {Logex.Runner, :clock, _cause} -> clock_notices_dropped()
    after
      0 -> :ok
    end
  end

  # A clock that has gone down, or fails, stops the runner, a shutdown, every device zeroed
  # and closed as at a stop: a runner cannot run without its clock, and a test's manual
  # clock goes down with the test that started it, before the runner has taken its
  # parent's exit.
  def clocked(call) do
    call.()
  rescue
    exception -> exit({:shutdown, {:clock, Exception.message(exception)}})
  catch
    :exit, reason -> exit({:shutdown, {:clock, reason}})
  end

  # A clock is a module that implements Logex.Runner.Clock and the term its callbacks take,
  # which the clock checks itself when it is first read, here, in its own words.
  def clock!({module, clock}) when is_atom(module) do
    implements!(lacking_clock(module, Code.ensure_loaded?(module)), module)
    timed!(module.now_ms(clock), module)
    {module, clock}
  end

  def clock!(other),
    do:
      raise(
        ArgumentError,
        "the runner's clock: is {module, clock}, a module that implements " <>
          "Logex.Runner.Clock and the clock its callbacks take, got: #{Logex.Lexer.inspected(other)}"
      )

  # c3-io-contract-9 (RV-4): a clock's time is a whole number of milliseconds, its first
  # answer checked here, in the caller; one later that is not stops the runner (whole/1).
  defp timed!(ms, _module) when is_integer(ms) and ms in @time_range, do: :ok

  # Decision 394 (RV-11): one out of the range a time is held in, at start too.
  defp timed!(ms, module) when is_integer(ms),
    do:
      raise(
        ArgumentError,
        "the runner's clock #{quoted(Logex.Lexer.inspected(module))} gave #{Logex.Lexer.shown_number(ms)} from now_ms/1: a clock's time is " <>
          "a whole number of milliseconds from -9223372036854775808 to 9223372036854775807"
      )

  defp timed!(other, module),
    do:
      raise(
        ArgumentError,
        "the runner's clock #{quoted(Logex.Lexer.inspected(module))} gave #{Logex.Lexer.inspected(other)} from now_ms/1: a " <>
          "clock's time is a whole number of milliseconds"
      )

  defp lacking_clock(_module, false), do: :no_module

  defp lacking_clock(module, true),
    do:
      for(
        {f, a} <- [now_ms: 1, wake_at: 4, cancel: 2],
        not function_exported?(module, f, a),
        do: "#{f}/#{a}"
      )

  defp implements!([], _module), do: :ok

  defp implements!(:no_module, module),
    do:
      raise(
        ArgumentError,
        "the runner's clock #{quoted(Logex.Lexer.inspected(module))} is no module"
      )

  defp implements!(callbacks, module),
    do:
      raise(
        ArgumentError,
        "the runner's clock #{quoted(Logex.Lexer.inspected(module))} does not implement Logex.Runner.Clock: it " <>
          "has no " <> Enum.join(callbacks, ", ")
      )

  # The host's wall clock, to the second, for a store's header, `{:ok, at}`; since RV-4
  # (c2-runner-persist-6) an answer that is no whole number of milliseconds since the Unix
  # epoch from year 0 to year 9999, `{:error, {:clock, {:wall_ms, answer}}}`, a write it
  # was asked for failing so, reported as any failed write. A time before 1970 is a
  # negative number, and taken; since RV-4's review a year before 0, which a `DateTime`
  # holds to year -9999 and a header would spell `-0001-...`, is refused as the message
  # says.
  def wall({module, clock}), do: walled(clocked(fn -> module.wall_ms(clock) end))

  defp walled(ms) when is_integer(ms), do: in_range(DateTime.from_unix(ms, :millisecond), ms)
  defp walled(other), do: {:error, {:clock, {:wall_ms, other}}}

  defp in_range({:ok, %DateTime{year: year}}, ms) when year >= 0,
    do: {:ok, Logex.Retain.at(ms)}

  defp in_range(_beyond, ms), do: {:error, {:clock, {:wall_ms, ms}}}

  # At a fresh start, in the caller: a wall clock that gives no time a store's header can
  # hold is the host's mistake, before anything starts.
  def wall!({module, _clock} = clock), do: wall_ok!(wall(clock), module)

  defp wall_ok!({:ok, at}, _module), do: at

  defp wall_ok!({:error, {:clock, {:wall_ms, answer}}}, module),
    do:
      raise(
        ArgumentError,
        "the runner's clock #{quoted(Logex.Lexer.inspected(module))} gave #{Logex.Lexer.inspected(answer)} from wall_ms/1: " <>
          "a store's header is written at the wall clock's time, a whole number of " <>
          "milliseconds since the Unix epoch from year 0 to year 9999"
      )

  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
