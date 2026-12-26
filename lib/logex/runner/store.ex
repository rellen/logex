defmodule Logex.Runner.Store do
  @moduledoc false

  # Decision 515 (d), RV-25: the store's writes while a runner runs and as it ends.
  # Internal.
  # A write of the whole store at a trip, a stop, a cold restart and an edit's step while
  # tripped (decision 705), its copy first where the step stops retaining a value
  # (decision 714), and the period's, on a grid from the start, handed to
  # `Logex.Runner.Writer`; each write's failure reported in `status/1` and to the
  # subscribers (decisions 275, 276 and 391).

  alias Logex.Runtime
  alias Logex.Runner.{Events, Paths, Requests, Schedule, Times, Writer}

  # M6-5 (decisions 275 and 276): the store written whole, where one is named, of
  # `runtime`'s retained image at the host's wall clock's time, synchronously, as the
  # forces file is; a write that fails is reported, `{:retain, {:error, reason}}` to the
  # subscribers and `failed` in `status/1`'s `retain`, the store as it was, and given back
  # as `{:error, {:retain, reason}}`.
  def kept_store(state, runtime), do: kept_store(state, runtime, :event)

  def kept_store(%{retain: nil} = state, _runtime, _when), do: {:ok, state}

  def kept_store(%{retain: retain} = state, runtime, ending) do
    state = drained_writer(state)
    stamped(Times.wall(state.clock), retain, {runtime, ending}, state)
  end

  defp stamped({:ok, at}, retain, made, state),
    do: noted(store_written(retain, text_of(made, at, retain.by), state.write_limit), at, state)

  defp stamped(failed, _retain, _made, state), do: noted(failed, nil, state)

  # Decision 414 (RV-13): the end's write, every orderly exit's, a stop's, a parent's
  # shutdown and a `:normal` exit (decisions 316 and 328), takes the retained image out and
  # makes the store's text in the write's own process, within the write limit
  # (`Writer.written/3`), where the runner made them first, with no limit, in proportion to
  # the retained values (b3-store-image-4): so that the end's write ends within its
  # limit, its text's making counted, as the child spec's shutdown deadline counts it, and
  # a store too big to make and write within it is cut off at it and reported as any write
  # past its limit (decision 391), `{:retain, {:error, :timeout}}` and a stop's answer,
  # where a supervisor killed the runner in its write and no one was told. Since decision
  # 455 (RV-6) every write of the store does so, a trip's, a cold restart's and its
  # write-back where a device refuses it (decision 317) by this clause, `start: :cold`'s
  # and a fresh start's with no store file (first_write/1), and the period's (handed/2),
  # so that the runner answers on once the write limit has passed, a store too big for it
  # cut off at it and reported, `{:retain, {:error, :timeout}}`, the host raising
  # `write_limit:`, where a trip's write of 131,072 retained timers kept the runner some
  # 15 s making its text before the write the limit bounds.
  defp text_of({runtime, _ending}, at, by),
    do: fn -> Logex.Retain.encode(Runtime.retained(runtime), at, by) end

  # An event's write of the store, the owed copy first where one is (decision 360).
  defp store_written(%{owed: nil, at: path}, text, ms), do: Writer.written(path, text, ms)
  defp store_written(%{owed: owed, at: path}, text, ms), do: Writer.stored(path, text, owed, ms)

  # Decision 714: a copy owed of a store that no longer stands is owed no more.
  defp noted({:absent, result}, at, %{retain: retain} = state),
    do: noted(result, at, %{state | retain: %{retain | owed: nil}})

  # Decision 391 (RV-11): a write that lands is the store's age, `written_at`, the last
  # write neither failed nor unknown.
  defp noted(:ok, at, %{retain: retain} = state),
    do: {:ok, %{state | retain: %{retain | written_at: at, failed: nil, unknown: nil}}}

  # Decision 360 (RV-5's review): a copy owed and made by a write over the store, before
  # it, named in `status/1` from then on and owed no more, since decision 418 by the
  # number it took, the store's own write then noted as any; and one that failed again a
  # failed write, the store not written and the copy still owed.
  defp noted({:copied, n, result}, at, %{retain: retain} = state),
    do:
      noted(result, at, %{
        state
        | retain: %{retain | owed: nil, copy: Paths.copy(retain.path, n)}
      })

  # Decision 391 (RV-11's review): an event's write killed at its limit in the owed copy's
  # write, the store's after it not begun, names the copy as unknown, since decision 418
  # by the number it took, the store as it was and the copy still owed, where it named
  # the store, which it could not have reached (`Writer.stored/4`); one killed in the
  # store's write, the copy made, names the store, by the clause above (decision 447); and
  # one killed before its copy took a number, which can land nowhere, a write that failed,
  # `:timeout`, the copy still owed (decision 452).
  defp noted({:uncopied, {:unknown, n}}, _at, %{retain: retain} = state) do
    _ = Events.published(state, [{:retain, {:error, :timeout}}])

    {{:error, {:retain, :timeout}},
     %{state | retain: unknown(retain, Paths.copy(retain.path, n))}}
  end

  defp noted({:uncopied, reason}, _at, state), do: failed(reason, state)

  # Decision 391 (RV-11): a write past its limit, killed or left to finish, may still land
  # once the disk answers, the store the old or the new, so it is neither failed nor
  # written: `status/1`'s `retain` names the store as `unknown`, `failed` nil and
  # `written_at` the last write known made, until a later write lands or fails. It is
  # reported `{:retain, {:error, :timeout}}` once all the same, as decision 401 has it, and
  # the write's caller told `{:error, {:retain, :timeout}}`, a cold restart left tripped
  # and a fresh start not started as for any write that does not land (decision 291).
  defp noted({:error, :timeout}, _at, %{retain: retain} = state) do
    _ = Events.published(state, [{:retain, {:error, :timeout}}])
    {{:error, {:retain, :timeout}}, %{state | retain: unknown(retain, retain.path)}}
  end

  defp noted({:error, reason}, _at, state), do: failed(reason, state)

  defp failed(reason, %{retain: retain} = state) do
    _ = Events.published(state, [{:retain, {:error, reason}}])

    {{:error, {:retain, reason}}, %{state | retain: %{retain | failed: reason, unknown: nil}}}
  end

  # Decision 714: an edit's step while tripped that stops retaining a value, one the
  # resource before it retained and the resource after it does not, would write the store
  # without it, so the store as it stands is first owed a copy, `:standing`, made by the
  # step's write under decision 360's rules: the next `.dropped.<n>` (decision 418), none
  # where the highest holds the same bytes (decision 456), and a copy that fails writes no
  # store and stays owed, every later write making it first. A copy a start still owes is
  # left as it is: no write has replaced the store since, so it is the store as it stands.
  def copy_owed(%{retain: nil} = state, _held), do: state

  def copy_owed(state, held),
    do:
      owing(
        dropped?(Runtime.retained_values(held), Runtime.retained_values(state.runtime)),
        state
      )

  defp owing(false, state), do: state

  defp owing(true, %{retain: %{owed: nil} = retain} = state),
    do: %{state | retain: %{retain | owed: :standing, copy: nil}}

  defp owing(true, state), do: state

  # Every value the first image holds, held by the second: a global by its name, and an
  # instance's by its name, its program's and its path, so that an instance made another
  # program type, its values new ones, holds none of the old.
  # What each retains, its names, program types, paths and their types, is compared first,
  # which costs the tags and no value: the images are made only where that differs, since
  # they cost the values retained, seconds for an array of 32,768 retained timers, in the
  # runner's own process.
  defp dropped?(before, now), do: changed(shape(before) == shape(now), before, now)

  defp changed(true, _before, _now), do: false

  defp changed(false, before, now),
    do:
      not MapSet.subset?(
        values_of(Runtime.retained_image(before)),
        values_of(Runtime.retained_image(now))
      )

  defp shape(%{globals: globals, instances: instances, programs: programs}),
    do:
      {Map.keys(globals), Map.new(instances, fn {name, {type, _env}} -> {name, type} end),
       Map.new(programs, fn {type, program} -> {type, retention(program)} end)}

  defp retention(%{retained: paths, tags: tags, blocks: blocks}),
    do: {paths, Map.new(tags, fn {name, tag} -> {name, tag.type} end), blocks}

  defp values_of(%{globals: globals, instances: instances}),
    do:
      MapSet.new(
        Map.keys(globals) ++
          for(
            {name, %{program: program, values: values}} <- instances,
            path <- Map.keys(values),
            do: {name, program, path}
          )
      )

  # A runner given a store writes it every `retain_period:` ms, on a grid from its start on
  # its clock, as a periodic task's due times are, a due time passed while it was busy or
  # tripped skipped, never made up (decision 707); with no store, nothing. Its writer, a
  # process of its own, is started at the first write it is given.
  def periodic(nil, nil, _taker, _at), do: nil

  def periodic(%{at: path} = retain, every, taker, at),
    do:
      Map.put(retain, :period, %{
        path: path,
        every: every,
        from: at,
        next: at + every,
        taker: taker,
        writer: nil,
        busy: false,
        pending: nil,
        late: nil
      })

  # The period's state is the store's, under `retain`, so that a runner with no store
  # holds nothing more than before (`status/1` shows the store without it).
  defp put_period(%{retain: retain} = state, period),
    do: %{state | retain: %{retain | period: period}}

  def shown_store(nil), do: nil
  def shown_store(retain), do: Map.drop(retain, [:period, :at, :owed, :by, :edit_by])

  # Decision 391: the file a write past its limit may yet land in, the store or its copy,
  # as the host spelled it, `failed` nil; since decision 440 (RV-16) a key of `retain`'s
  # always, nil where no write is unknown, as decision 412 has `copy`.
  def unknown(retain, path), do: %{retain | failed: nil, unknown: path}

  # The next due time after `at`, on the grid.
  defp next_due(%{every: every, from: from}, at), do: from + every * (div(at - from, every) + 1)

  # A restart takes up the grid at its next due time after the restart: a warm one writes
  # nothing of its own, and no due time passed while tripped is made up.
  def period_from(nil, _at), do: nil

  def period_from(%{period: periodic} = retain, at),
    do: %{retain | period: %{periodic | next: next_due(periodic, at)}}

  # The period's take-out is the runner's own work, between rounds, never inside one, and
  # it moves no round's due time (decisions 108 and 122, restated for the period by
  # decision 352, its place decision 712's): with untimed programs, first in the share's slot that comes at or after
  # its due time, out of the slot's S ms, before the requests that waited; with none, at
  # the wake of its due time, or just after the round that runs at it or is running then,
  # its outputs written, so that a round owed at that time runs first. While tripped the
  # runner takes none: the trip wrote the resource as it left it, and an edit's step made
  # since writes what it changes itself (decision 705). (The trip cancels the
  # runner's wake, so no wake and no round reaches period/2 while tripped, and its
  # `status: :running` is a statement of that rule more than a guard: M6-6's review found
  # its removal an equivalent mutant.)
  def after_round(%{untimed: false} = state, now), do: period(state, now)
  def after_round(state, _now), do: state

  def waited(%{untimed: false} = state), do: period(state, state.refreshed)
  def waited(state), do: state

  # The period's own wake, where no round or refresh comes sooner: only a runner with no
  # untimed program needs one, the share's slots coming every C ms otherwise.
  def soonest(round, refresh, %{period: %{next: next}}, false),
    do: Schedule.earliest(Schedule.earliest(round, refresh), next)

  def soonest(nil, refresh, _periodic, _untimed), do: refresh
  def soonest(round, refresh, _periodic, _untimed), do: min(round, refresh)

  # Decision 352 (RV-6): the hand-off timed, from the time the period was found due to its
  # end, the idle watchdog's as any of the runner's own work, one longer tripping it named
  # `:period` (idled/3).
  def period(%{retain: %{period: %{next: next} = periodic}, status: :running} = state, now)
      when now >= next do
    image = taken_out(periodic.taker, state.runtime)
    state = put_period(state, %{periodic | next: next_due(periodic, now)})
    state = period_stamped(Times.wall(state.clock), image, state)
    Requests.idled(Times.now(state) - now, :period, state)
  end

  def period(state, _now), do: state

  # Decision 455 (RV-6): the period's take-out of the retained image, and its text, are the
  # writer's, made in its own process within the write limit from the hand-off (handed/2),
  # so that the runner's own work at a period is the hand-off alone, where the take-out of
  # 32,768 retained timers took 0.9 s and the text 1.2 s and tripped a healthy plant at its
  # first period (b3-store-image-1). Decision 488 (RV-18): what the hand-off sends is the
  # retained values the runner picks out of the resource (`Runtime.retained_values/1`),
  # the image made of them in the writer, so that its cost, a copy into the writer, follows
  # what is retained, not the plant's size, where it sent the whole resource, its programs'
  # code and every instance's state, 36 ms for a program of 65,536 rungs retaining one
  # bool and 91 ms for ten instances of it (RV-6's review). The values are plain data, so
  # what the writer writes is the resource as the runner held it at the hand-off. The
  # hidden seam's `retained/1`, where a test gives one, takes the image out in the runner
  # as before, so that a test sees when the hand-off comes.
  defp taken_out(Runtime, runtime), do: {:values, Runtime.retained_values(runtime)}
  defp taken_out(taker, runtime), do: {:image, taker.retained(runtime)}

  # A period whose wall clock gives no time is a write that fails, reported as one.
  # Decision 517 (c), RV-21: the program the resource runs handed beside it, so that the
  # period's write names it as every write does.
  defp period_stamped({:ok, at}, image, state),
    do: handed(state, {at, {image, state.retain.by}})

  # Decision 394 (RV-11): a wall clock no store's header holds, once the runner runs, a
  # write that fails reported as one, and a trip naming the clock, taken as the runner next
  # handles a message, where the plant ran on with every period's write failing.
  # Decision 441 (RV-16): with no untimed program the period's write comes at the end of
  # the round due with it, its wall clock read in that round: one gone wrong stops the
  # round there, the write failed and reported as before, and trips at once (in_round/1).
  defp period_stamped({:error, {:clock, cause}} = failed, _image, %{in_round: events} = state)
       when is_list(events) do
    {_failed, state} = noted(failed, nil, state)
    throw({Logex.Runner, :clock, cause, state})
  end

  defp period_stamped({:error, {:clock, cause}} = failed, _image, state) do
    {_failed, state} = noted(failed, nil, state)
    send(self(), {Logex.Runner, :clock, cause})
    state
  end

  # The image handed to the writer where it is idle, and otherwise kept until it answers,
  # the newest taken out replacing the one that waited, latest wins. Since RV-4's review
  # the write is limited as every other file write the runner makes is (decision 353):
  # one not answered within the write limit of real time (decision 400) from when it
  # was handed is reported once, `{:retain, {:error, :timeout}}`, and since decision 391
  # named `unknown` in `status/1`, neither failed nor written, the plant running on, where
  # nothing told a stalled disk before. The writer is left to its write, one at a time and
  # the newest image waiting as ever (decision 275), since a write the disk finishes late
  # is still the newest on it: its answer, when it comes, is taken as any, a write made
  # or failed ending the unknown (decision 401). An event's write still waits on it within
  # its own limit and kills it past that (drained_writer/1).
  defp handed(%{retain: %{period: %{busy: true} = periodic}} = state, write),
    do: put_period(state, %{periodic | pending: write})

  defp handed(%{retain: %{period: periodic}} = state, {at, image}) do
    pid = writer(periodic.writer, periodic.path)
    Writer.write(pid, at, image, state.retain.owed)
    token = make_ref()
    late = {Process.send_after(self(), {Writer, :late, token}, state.write_limit), token}
    put_period(state, %{periodic | writer: pid, busy: true, late: late})
  end

  # The period's write past its limit, reported, its writer left to it.
  def late_writer(state) do
    {_failed, state} = noted({:error, :timeout}, nil, state)
    put_period(state, %{state.retain.period | late: nil})
  end

  # A write answered, drained or gone down has its limit's timer cancelled, any message of
  # it already sent passed over as stale.
  defp timer_off(%{late: nil} = periodic), do: periodic

  defp timer_off(%{late: {timer, _token}} = periodic) do
    _ = Process.cancel_timer(timer)
    %{periodic | late: nil}
  end

  defp writer(nil, path) do
    {:ok, pid} = Writer.start_link(path)
    pid
  end

  defp writer(pid, _path), do: pid

  # The writer's answer: a write made is the store's age in `status/1`, one that failed
  # reported as every failed write is, `{:retain, {:error, reason}}` and `failed`, the
  # plant running on; and the image that waited, if any, handed on.
  def period_written(state, at, result) do
    {_written, state} = noted(result, at, state)
    next_write(put_period(state, %{timer_off(state.retain.period) | busy: false}))
  end

  defp next_write(%{retain: %{period: %{pending: nil}}} = state), do: state

  # The hand-off of the image that waited, the resource sent to the writer, is the
  # runner's own work at the period as the first hand-off is (period/2), timed and named
  # `:period` (decision 352, RV-6's review), where it went untimed.
  defp next_write(%{retain: %{period: %{pending: write} = periodic}} = state) do
    at = Times.now(state)
    state = handed(put_period(state, %{periodic | pending: nil}), write)
    Requests.idled(Times.now(state) - at, :period, state)
  end

  # Before a write at an event, a trip, a stop, a shutdown or a cold restart, the
  # writer's write in progress waited for and any pending one dropped, so that the
  # event's write is the last on disk (decision 275). The wait is bounded as a device's
  # close was, by the write limit in real time (decision 400); a writer that has not
  # answered by then is killed, its write reported `:timeout` and the store named
  # `unknown`, the old or the new (decisions 353, 391 and 400), and a new writer started at
  # the next period. A writer gone down before it answered, whose exit the runner has not
  # yet handled, is taken as gone at once, its write reported `{:down, reason}` as
  # writer_down/2 reports it, never waited on to its deadline (M6-6's review).
  defp drained_writer(%{retain: %{period: %{busy: true, writer: pid}}} = state) do
    receive do
      {Writer, ^pid, at, result} ->
        {_written, state} = noted(result, at, state)
        idled_writer(state, pid)

      {:EXIT, ^pid, reason} ->
        {_failed, state} = noted({:error, {:down, reason}}, nil, state)
        idled_writer(state, nil)
    after
      state.write_limit -> hung_writer(state, pid)
    end
  end

  defp drained_writer(%{retain: %{period: %{} = periodic}} = state),
    do: put_period(state, %{periodic | pending: nil})

  defp drained_writer(state), do: state

  defp idled_writer(state, pid),
    do:
      put_period(state, %{timer_off(state.retain.period) | writer: pid, busy: false, pending: nil})

  defp hung_writer(state, pid) do
    killed_writer(pid)
    {_failed, state} = noted({:error, :timeout}, nil, state)
    idled_writer(state, nil)
  end

  defp killed_writer(nil), do: :ok

  defp killed_writer(pid) do
    ref = Process.monitor(pid)
    Process.unlink(pid)
    Process.exit(pid, :kill)

    receive do
      {:DOWN, ^ref, :process, ^pid, _reason} -> :ok
    end

    receive do
      {:EXIT, ^pid, _reason} -> :ok
    after
      0 -> :ok
    end
  end

  # A writer gone down, which the runner traps: the write it held reported failed,
  # `{:down, reason}`, and the image that waited handed to a new one (decision 275: a
  # failed write reported, the plant running on).
  def writer_down(%{retain: %{period: %{busy: true}}} = state, reason) do
    {_failed, state} = noted({:error, {:down, reason}}, nil, state)
    next_write(put_period(state, %{timer_off(state.retain.period) | writer: nil, busy: false}))
  end

  def writer_down(state, _reason),
    do: put_period(state, %{state.retain.period | writer: nil})

  # The writer stopped as the runner terminates, after the stop's or the shutdown's write,
  # which waited for it, or at once where the runner crashed: its write, if any, leaves
  # the old store or the new.
  # Decision 475 (RV-18): a writer stopped in its write, the period's write it held
  # unknown, holds the store at the runner's end as any write cut at its limit does.
  def writer_stopped(%{retain: %{period: %{writer: pid, busy: true}} = retain} = state) do
    killed_writer(pid)
    %{state | retain: unknown(retain, retain.path)}
  end

  def writer_stopped(%{retain: %{period: %{writer: pid}}} = state) do
    killed_writer(pid)
    state
  end

  def writer_stopped(state), do: state
end
