defmodule Logex.ApiContractTest.RunnerWalk do
  @moduledoc """
  M4-6: the runner walk (PLAN.md "M4-6 · The contract walk", `docs/organisation.md`
  §4.11), a module of its own beside `Logex.ApiContractTest`, so that it runs beside the
  other walks rather than after them. It runs `Logex.Runner` on the manual clock over 45
  seeded configurations (30 until M5-15's review), each a fast task, now and then a slow one, an event task on a
  panel's or a drive's input, an event task on a trigger logic writes and the continuous
  task, with an untimed counter under it or with no task, or none, so that about three in
  four have untimed programs, 35 of the 46 walks at this seed, the first walked again among them, and the rest do not; a divide by zero while the panel's dint reads 0; the
  panel and the drive each a simulated device that reports its changes or one that is only
  read; a forces file or none; a poll period, an idle watchdog and a share drawn. Each
  walk takes 70 steps: random waits and presses, forces and unforces, an online edit's
  steps (a candidate's interval, watchdog or untimed counter changed, or a task added,
  which accept refuses), host mistakes, a crash and a fresh start from the same forces
  file, restarts, cold and warm, each reading every device first (decision 142), one now
  and then refused by a device that cannot be opened, for a reason drawn, or by a device
  up whose read fails, in each way `Logex.IO.Sim` fails a read, which the restart gives
  back, and injected faults: a task's step slow by about its watchdog or the continuous
  task's, a host's request slower than the idle watchdog, the runner stuck for less than
  its idle watchdog or for longer than its devices' heartbeat, a device killed, or hung in
  a third of the walks, each hang costing a real-time wait,
  and a device's read, report or write failing in each way `Logex.IO.Sim` acts out, a
  value that does not fit and an address that is no input point's among them. Since M5-13
  every configuration holds a located array in and one out, the panel's `pt int[3]` at
  `panel.i.3` and the drive's `qs bool[2]` at `drive.q.2`, each element a point pressed,
  forced and unforced by its name, `pt[1]`, written at its own address, and refused at its
  own, a 70000 at `panel.i.4` (decision 156, decision 143). Since M5-15 the types are
  mixed: the drive's `dr real` at `drive.i.2` and `dw word` at `drive.i.3`, pressed and
  forced, and `qu uint` at `drive.q.4`, which a program `m2` of a typed counter's array,
  a long timer's array and a real array the panel's dint subscripts writes; a float past a
  single's range at `drive.i.2` is a bad value as one at the panel's dint is. Since
  RV-11 a clock gone wrong is among the faults, the runner's own read of it (decision
  394), and since RV-11's review one device's read alone, which takes the device down,
  its own 0 written as it closes, and trips the runner naming the clock; the life walk's
  period's write meets a wall clock that gives no time; a fresh start after a crash
  meets a forces file it cannot read, and a restart meets one, and since RV-11's review
  the crash may leave forces in the file, which the start does not take and the next
  restart that reads it does (decisions 127 and 390); half the walks give
  `write_limit:` (decision 400), and no write passes it, so `status/1` names no force's
  set unknown (decision 391), but since decision 502 a force's write the walk cuts now and
  then before a restart, holding the VM's file server and sending the runner its limit's
  message, whose set the restart names unknown still, until a later write lands; and
  since RV-19's review a restart that waits for a force's write has a second asked behind
  it, refused once the first is made, where the first's own first round trips the line
  again among it (decision 354). Since
  RV-16 every round's forces are the ones the forces
  file holds as it begins, a force in effect only once its write has landed (decision
  437), and since RV-16's review forces asked together, each before the last is
  answered, are written in the order asked, the last asked the last written; a restart
  now and then reads a device up 700 ms late in real time, past the
  idle watchdog and a poll period and within its opening limit (decision 439); a round
  whose clock goes wrong halfway through stops there, nothing written (decision 441);
  and the share's count with no untimed program is restated, a call made while a
  periodic round is due taking a slot left open at once and the next waiting (decision
  442).

  It is checked against two models that know nothing of the runner's code.

  - The core's: the hidden seam, `steps:`, stands a module in for `Logex.Runtime`'s steps
    that runs each step as the core does and tells the walk what the runner gave it, each
    round's elapsed time and inputs with the clock's time as it began, and each step's
    task and time. The model calls `Logex.Runtime.cycle/3` with those, and every round's
    events, `{:round, now, outputs}` and resource are cycle/3's (a round that trips part
    way, those of the steps it ran); each edit's step is `Logex.Configuration.Edit`'s at
    the step's time on the clock, 0 while tripped (decision 139), its reply and event the
    same; each restart `Logex.Runtime.restart/2`'s; and after every step `status/1`, every
    `get/2` the walk reads, and each device's outputs (the last round's, 0 while tripped,
    or as they were for a device down) are the model's, a device written nothing while
    tripped after its 0. What the runner gave the core is checked too: each round's
    elapsed time is the clock's since the last round, 0 for the first after a start or a
    restart; a forced input reads its force, a reporting device's input its value now,
    every device's its value now in the first round after a start or a restart, which
    read it, and a read device's a value it held within two poll periods of the round,
    and the time passed inside steps while it was read, each pass that ended within that
    window widening it by its own time and no more, which a test of the check's own pins;
    a scheduled round comes exactly when decision 122's back to back rounds or the next periodic due time say, never before a step it waited
    behind, and none is left owed; and a force of a trigger makes its round at once, one
    that changes nothing none (decisions 120 and 138).
  - The watchdogs' and the trip's: a timed task's step longer than its watchdog trips
    `{:watchdog, {:task, ...}}` after it, the round longer than the continuous task's
    `{:watchdog, {:round, ...}}` with each step's time, a slow request `{:watchdog, {:idle,
    ms, work}}`, named since decision 352 by the function the host called, a status, a
    get or a get!, a runner stuck past its devices' deadlines `{:watchdog, {:device,
    "drive", idle + poll}}` (decision 137), each device fault `{:io, device, cause}` in its
    words, a hung device `{:io, device, :timeout}`, and since decision 461 one hung while
    the runner's wake was read late by more than the idle watchdog, the devices' polls not
    yet run, no device judged at the late look and the hung one tripped at the look a
    poll period after it, and since decision 484 one hung while every look is late
    tripped at the first look that finds it unheard past four times the idle watchdog and
    a poll period, the healthy devices heard in each look's turn, and since decision 490
    a look more than that cap after the runner's last, which the model holds, that finds
    every device unheard past the cap, `{:watchdog, {:late, ms}}`, and since RV-19's
    review one that finds a device heard within the cap, sparing the rest or naming a hung
    one, and since M5-9 a step whose run met a major fault, a bit
    whose number the panel's dint
    gives out of range, and since M5-12 an element whose subscript it gives outside its
    array, `{:fault, task, instance, fault}` at the step's end, no later step of its round
    run (decisions 153 and 160), as restated from the record; a fault that
    does not trip trips nothing; and a runner
    stopped or crashed writes every output 0 once where it ran, and nothing where it had
    tripped.

  The walk repeats exactly from fresh processes, and asserts its reach: every event kind,
  every trip reason but `{:internal, message}`, which the host contract makes unreachable
  from a walk and `trip_test.exs` reaches through the seam, and each kind of round, step,
  fault and mistake. No step reads the real clock, but the runner's waits for its devices
  are in real time (decision 125): an open or a close waits for the idle watchdog and a
  poll period, so the walk draws an idle watchdog of 400 or 500 ms, which a device's open
  made late by 100 ms, as on a loaded machine, now and then at a start, must not trip,
  and a hung device costs one such wait or less; and a round's write waits for what is left of
  its step's deadline on the manual clock, its task's watchdog and a poll period less the
  time a slow step passed, so a step slow by its watchdog exactly leaves its write a poll
  period, 3 to 8 ms, of real time.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    editing restart stepped
  )a

  @doc false
  def draws, do: @draws

  # A device or a runner the walk kills is reported by its process as it goes down.
  @moduletag :capture_log

  alias Logex.Configuration
  alias Logex.Configuration.Edit, as: ConfigEdit
  alias Logex.IO.Sim
  alias Logex.Runner
  alias Logex.Runner.Clock.Manual
  alias Logex.Runtime

  @table :logex_runner_walk

  # The hidden seam's stand-in for Logex.Runtime's steps (§4.11, `steps:`): each step is
  # the core's own, and the walk is told what the runner gave the core, the elapsed time
  # and the inputs of each round with the clock's time as it began, and each step's task
  # with the time it took. A step of a task the walk has made slow passes that time on the
  # manual clock after the core has run it, as a slow program would, once.
  defmodule Walked do
    @table :logex_runner_walk

    def cycle_steps(runtime, elapsed, inputs) do
      {test, clock} = walk()
      now = Manual.now_ms(clock)
      inputs = Logex.ApiContractTest.RunnerWalk.delayed(test, now, inputs)
      send(test, {:walked, self(), {:on_file, on_file(:ets.lookup(@table, {test, :file}))}})
      send(test, {:walked, self(), {:steps, elapsed, inputs, now}})
      Runtime.cycle_steps(runtime, elapsed, inputs)
    end

    # Decision 437 (RV-16): the forces file as the round begins, read raw, so that the walk
    # sees that every force the round reads is one the file holds (decision 117).
    defp on_file([{_key, nil}]), do: nil
    defp on_file([{_key, file}]), do: :file.read_file(file, [:raw])

    def cycle_step(runtime, {_kind, task, _run} = step) do
      result = Runtime.cycle_step(runtime, step)
      {test, clock} = walk()
      ms = slow(:ets.take(@table, {test, :slow, task}))
      passed(clock, ms)
      send(test, {:walked, self(), stepped(:ets.take(@table, {test, :wrong_after}), task, ms)})
      result
    end

    # Decision 441 (RV-16): where the walk has set `{test, :wrong_after}`, the runner's
    # readings of the clock give no time from the end of this step on, `{test, :bad_time}`,
    # its round's next reading the first.
    defp stepped([{{test, :wrong_after}, answer}], task, ms) do
      :ets.insert(@table, {{test, :bad_time}, answer})
      {:step, task, ms, :clock}
    end

    defp stepped([], task, ms), do: {:step, task, ms}

    def cycle_outputs(runtime), do: Runtime.cycle_outputs(runtime)

    # M6-6: a period's take-out, told to the walk with the clock's time.
    def retained(runtime) do
      {test, clock} = walk()
      send(test, {:walked, self(), {:retained, Manual.now_ms(clock)}})
      Runtime.retained(runtime)
    end

    defp walk do
      [test | _] = Process.get(:"$ancestors")
      {test, :ets.lookup_element(@table, {test, :clock}, 2)}
    end

    defp slow([{_key, ms}]), do: ms
    defp slow([]), do: 0

    defp passed(_clock, 0), do: :ok

    defp passed(clock, ms) do
      [test | _] = Process.get(:"$ancestors")
      Logex.ApiContractTest.RunnerWalk.passing(test, clock, ms)
    end
  end

  # The manual clock, every reading the runner makes passing `{test, :lag}` ms first where
  # the walk has set it: a host's request that takes that long, for the idle watchdog.
  # Decision 461 (RV-6's review): where the walk has set `{test, :stall}`, the runner's
  # next reading alone passes that many ms, once, the devices' polls due meanwhile not yet
  # run, as a machine that did not run the runner, nor its devices, reads at its wake.
  # Since decision 396 (RV-11) the runner reads the clock as a request comes, to judge
  # whether a round is due, which it then waits for: that first reading, `{test,
  # :lag_from}` set beside the lag, passes nothing, so that the request is judged as it
  # comes and its own work takes the time.
  # A device's readings, made in its own process, pass nothing; but where the walk has set
  # `{test, :late}`, the first a device makes, inside its open, sleeps that many ms in real
  # time first, once, as a loaded machine is late, which the runner's real-time wait for
  # an open, since decision 398 the device's own opening limit, `open:`, must cover.
  defmodule Lagged do
    @behaviour Logex.Runner.Clock
    @table :logex_runner_walk

    @impl true
    def now_ms({clock, test}) do
      lag(Process.get(:"$initial_call"), clock, test)
      timed(Process.get(:"$initial_call"), clock, test)
    end

    # Decision 394 (RV-11): where the walk has set `{test, :bad_time}`, the runner's own
    # reads answer it, no time, a clock gone wrong.
    defp timed({Logex.Runner, :init, 1}, clock, test),
      do: ended_or(:ets.lookup(@table, {test, :wrong_at_end}), clock, test)

    # RV-11's review: where the walk has set `{test, :bad_device}`, `{pid, answer}`, that
    # device's process alone reads the answer, the runner's reads good.
    defp timed({Logex.Runner.Device, :init, 1}, clock, test),
      do: device_or(:ets.lookup(@table, {test, :bad_device}), clock)

    defp timed(_other, clock, _test), do: Manual.now_ms(clock)

    defp bad_or([{_key, answer}], _clock), do: answer
    defp bad_or([], clock), do: Manual.now_ms(clock)

    # Decision 474 (RV-18): where the walk has set `{test, :wrong_at_end}`, the runner's
    # reading at a round's end, once its writes are made (`Logex.Runner.Rounds`'s
    # delivered/5 on its stack), answers no time, and every reading after it, `{test, :bad_time}`.
    defp ended_or([{key, answer}], clock, test),
      do: at_end(round_end?(), key, answer, clock, test)

    defp ended_or([], clock, test), do: bad_or(:ets.lookup(@table, {test, :bad_time}), clock)

    defp at_end(true, key, answer, _clock, test) do
      :ets.delete(@table, key)
      :ets.insert(@table, {{test, :bad_time}, answer})
      answer
    end

    defp at_end(false, _key, _answer, clock, _test), do: Manual.now_ms(clock)

    defp round_end? do
      {:current_stacktrace, frames} = Process.info(self(), :current_stacktrace)
      Enum.any?(frames, &match?({Logex.Runner.Rounds, :delivered, 5, _at}, &1))
    end

    defp device_or([{_key, {pid, answer}}], _clock) when pid == self(), do: answer
    defp device_or(_none, clock), do: Manual.now_ms(clock)

    @impl true
    def wake_at({clock, _test}, pid, message, at), do: Manual.wake_at(clock, pid, message, at)

    @impl true
    def cancel({clock, _test}, timer), do: Manual.cancel(clock, timer)

    # M6-5: the manual clock's wall clock, which a runner given a store writes its header
    # by; RV-11's review: where the walk has set `{test, :bad_wall}`, that answer.
    @impl true
    def wall_ms({clock, test}), do: wall_or(:ets.lookup(@table, {test, :bad_wall}), clock)

    defp wall_or([{_key, answer}], _clock), do: answer
    defp wall_or([], clock), do: Manual.wall_ms(clock)

    defp lag({Logex.Runner, :init, 1}, clock, test),
      do: stalled(:ets.take(@table, {test, :stall}), clock, test)

    defp lag({Logex.Runner.Device, :init, 1}, _clock, test),
      do: late(:ets.take(@table, {test, :late}))

    defp lag(_other, _clock, _test), do: :ok

    defp late([{_key, ms}]), do: Process.sleep(ms)
    defp late([]), do: :ok

    defp lagged([{{test, :lag}, ms}], clock) when ms > 0,
      do: Logex.ApiContractTest.RunnerWalk.passing(test, clock, ms)

    defp lagged(_none, _clock), do: :ok

    defp stalled([{_key, ms}], clock, test),
      do: Logex.ApiContractTest.RunnerWalk.passing(test, clock, ms)

    defp stalled([], clock, test), do: lag_from(:ets.take(@table, {test, :lag_from}), clock, test)

    defp lag_from([_arrival], _clock, _test), do: :ok
    defp lag_from([], clock, test), do: lagged(:ets.lookup(@table, {test, :lag}), clock)
  end

  # Time passed inside a step on the manual clock, which delivers no device's poll on the
  # way, each pass recorded with the time it began, so that a read device's input is
  # allowed the time passed while it was read, and no more (`passes/2`).
  @doc false
  def passing(test, clock, ms) do
    :ets.insert(@table, {{test, :pass, :erlang.unique_integer()}, {Manual.now_ms(clock), ms}})
    delaying(:ets.lookup(@table, {test, :stale}), test, ms)
    Manual.pass(clock, ms)
  end

  # The check's own test (below): from the first time passed inside a step, a read
  # device's change, but a trigger's or a force's, given to the core late by that time
  # less 10 ms, as a runner that took it late would, so that it is never later than a
  # running maximum of the time passed would allow, but later than two poll periods.
  defp delaying([{_key, {names, poll}}], test, ms) when ms - 10 > 2 * poll + 1,
    do: :ets.insert_new(@table, {{test, :delay}, {ms - 10, names}})

  defp delaying(_stale, _test, _ms), do: true

  @doc false
  def delayed(test, now, inputs),
    do: delayed(:ets.lookup(@table, {test, :delay}), test, now, inputs)

  defp delayed([], _test, _now, inputs), do: inputs

  defp delayed([{_key, {delay, names}}], test, now, inputs) do
    {late, given} = Map.split(inputs, names)
    held = :ets.lookup_element(@table, {test, :held}, 2, %{})

    held =
      Enum.reduce(late, held, fn {name, value}, held ->
        Map.update(held, name, {value, now}, fn {_was, since} -> {value, since} end)
      end)

    {due, still} = Enum.split_with(held, fn {_name, {_value, since}} -> since + delay <= now end)
    :ets.insert(@table, {{test, :held}, Map.new(still)})
    Enum.into(for({name, {value, _since}} <- due, do: {name, value}), given)
  end

  # ---- the programs and the configurations -----------------------------------------------

  @programs %{
    "relay" => "var_input in bool\nvar_output out bool\nxic in ote out",
    "count" => "var_output n dint\nadd n 1 n",
    # M6-5: a retained count and a retained global it adds to, which a runner's store keeps
    # across a crash and a fresh start.
    "keep" => "var_external kt dint\nvar retain k dint\nadd k 1 k\nadd kt 1 kt",
    "ratio" => "var_input d dint\nvar_output q dint\ndiv 1000 d q",
    # M5-9: a bit whose number the panel's dint gives, read while the panel's `pb` is
    # pressed: its -4 is out of range, a major fault (decisions 153 and 160).
    "bit" =>
      "var_input n dint\nvar_input on bool\nvar w dint 5\nvar q bool\nxic on xic w.[n] ote q",
    # M5-12: an element whose subscript the panel's dint gives, read and written while the
    # panel's `pa` is pressed: its 7 and -4 are outside the array, a major fault (decision
    # 153).
    "index" => "var_input n dint\nvar_input on bool\nvar w dint[4]\nxic on add w[n] 1 w[n]",
    # M5-13: a located array in and one out, each element a point of its own (decision
    # 156): the panel's three ints at `panel.i.3` to `panel.i.5`, the drive's two lamps at
    # `drive.q.2` and `drive.q.3`.
    "zone" =>
      "var_input t int[3]\nvar_output h bool[2]\ngt t[0] t[1] ote h[0]\ngt t[2] 3 ote h[1]",
    # M5-15: the types together, the drive's real and word points read, the word's bits
    # converted and its bit 3 read, a typed counter's array and a long timer's array run
    # on the panel's `pb`, and a real array's element, whose subscript the panel's dint
    # gives, written while `pa` is pressed: outside it at 7 and -4 as `x1`'s is, a major
    # fault after `x1`'s in its step.
    "mix" =>
      "var_input r real\nvar_input w word\nvar_input on bool\nvar_input go bool\n" <>
        "var_input n dint\nvar_output u uint\nvar_output q lreal\nvar_output b bool\n" <>
        "var c ctd_udint[2]\nvar t ton_ltime[2]\nvar v real[4]\nmove r q\n" <>
        "word_to_uint w u\nxic w.3 ote b\nxic on ctd c[0] 2\nxic on ton t[1] 3000000\n" <>
        "xic go move r v[n]"
  }

  defp programs,
    do:
      Map.new(@programs, fn {name, text} ->
        {:ok, program} = Logex.compile(text, name: name)
        {name, program}
      end)

  # The plant's points: the panel's and the drive's, each with bools and a dint in and out.
  @points [
    {"pa", "bool", "panel.i.0"},
    {"pb", "bool", "panel.i.1"},
    {"pd", "dint", "panel.i.2"},
    {"pt", "int[3]", "panel.i.3"},
    {"qa", "bool", "panel.q.0"},
    {"qn", "dint", "panel.q.1"},
    {"da", "bool", "drive.i.0"},
    {"db", "bool", "drive.i.1"},
    {"qb", "bool", "drive.q.0"},
    {"qc", "dint", "drive.q.1"},
    {"qs", "bool[2]", "drive.q.2"},
    {"dr", "real", "drive.i.2"},
    {"dw", "word", "drive.i.3"},
    {"qu", "uint", "drive.q.4"}
  ]

  @inputs %{
    "pa" => {"panel", "panel.i.0", :bool},
    "pb" => {"panel", "panel.i.1", :bool},
    "pd" => {"panel", "panel.i.2", :dint},
    "pt[0]" => {"panel", "panel.i.3", :int},
    "pt[1]" => {"panel", "panel.i.4", :int},
    "pt[2]" => {"panel", "panel.i.5", :int},
    "da" => {"drive", "drive.i.0", :bool},
    "db" => {"drive", "drive.i.1", :bool},
    "dr" => {"drive", "drive.i.2", :real},
    "dw" => {"drive", "drive.i.3", :word}
  }

  @outputs %{
    "panel" => %{"panel.q.0" => "qa", "panel.q.1" => "qn"},
    "drive" => %{
      "drive.q.0" => "qb",
      "drive.q.1" => "qc",
      "drive.q.2" => "qs[0]",
      "drive.q.3" => "qs[1]",
      "drive.q.4" => "qu"
    }
  }

  # Everything the walk must be seen to reach: every event kind; every trip reason but
  # {:internal, message}; each kind of round (decisions 120, 122, 123 and 138); and each
  # step, refusal and fault.
  @runner_reach [
    # M6-5: a fresh start that restored a count a store kept, and a cold restart's write;
    # and since M6-5's review a fresh start from a store whose first round trips, which
    # writes the store again before the start returns.
    :store_restored,
    :cold_store,
    :store_tripped_at_start,
    # Decision 317: a cold restart a device refused, its store written back.
    :cold_written_back,
    # M6-6: a period's write taken out, in a configuration with untimed programs and in one
    # with none, and a fresh start after a crash that met a period's write.
    :period_written,
    :period_in_slot,
    :period_own_wake,
    :period_restored,
    :ran,
    :fault,
    :overlap,
    :round,
    :trip,
    :restart,
    :edit,
    {:trip, :task},
    {:trip, :round},
    {:trip, :idle},
    # Decision 461 (RV-6's review): a hung device's turn after a late wake, and its trip
    # once the turn is over.
    :hang_late_turn,
    # Decision 484 (RV-18): a hung device while every look is late, tripped at the first
    # look past four times the idle watchdog and a poll period.
    :hang_late_cap,
    # Decision 490 (RV-19): a look more than that cap after the runner's last, every device
    # unheard past the cap, tripped as the runner's own lateness; and since RV-19's review
    # such a look that finds a device heard within the cap, sparing every device or
    # naming one unheard past it.
    {:trip, :late},
    :late_look_spared,
    :late_look_names_device,
    :late_look_after_refresh,
    # Decision 350, met here since decision 484's walks: the trigger `g`'s rise kept back by
    # a trip that stops its round, a round's write meeting the device hung while every
    # look was late.
    :rise_kept_by_trip,
    {:trip, :device},
    {:trip, :error},
    {:trip, :raised},
    {:trip, :thrown},
    {:trip, :exited},
    {:trip, :bad_value},
    {:trip, :unknown_address},
    {:trip, :timeout},
    {:trip, :down},
    {:trip, :bit_out_of_range},
    {:trip, :index_out_of_range},
    # Decision 394 (RV-11): the runner's clock gone wrong, its own read's, and since
    # RV-11's review a device's read's and a period's write's wall clock's.
    {:trip, :clock},
    :clock_device,
    # Decision 441 (RV-16): a round stopped by its clock halfway through, nothing written.
    :clock_mid_round,
    # Decision 474 (RV-18): a round cut at its end by the clock, and one cut by a device's
    # write, each publishing the outputs the devices took.
    :clock_round_end,
    :round_cut_published,
    :round_first,
    :round_scheduled,
    :round_trigger,
    {:trigger_round, :report},
    {:trigger_round, :poll},
    {:trigger_round, :force},
    :logic_round,
    :untimed,
    :timed_only,
    :reporting,
    :read_only,
    :force,
    :forced_trigger,
    :forced_trigger_pressed,
    :unforce,
    :unforce_all,
    :no_forces_file,
    :misforced,
    :accept,
    :accept_refused,
    :test,
    :untest,
    :assemble,
    :cancel,
    :next_due_from_step,
    :test_refused,
    :untest_refused,
    :assemble_refused,
    :cancel_refused,
    :no_edit_held,
    :step_tripped,
    # Decision 705: an edit's step while tripped that writes the store.
    :step_stored,
    :untimed_added,
    :untimed_taken,
    :slow_injected,
    :stuck_small,
    :restart_cold,
    :restart_warm,
    :restart_init_refused,
    :restart_read_refused,
    :restart_running,
    :get_mistake,
    :crash,
    :late_open,
    # Decision 439 (RV-16): a device up a restart read again late, within its own `open:`.
    :late_reread,
    # Decision 390 (RV-11): a fresh start and a restart whose forces file cannot be read;
    # since RV-11's review a fresh start that could not read a file holding forces, and
    # since decision 445 a restart after it that keeps the runner's set, where it read
    # the file and took them.
    :start_forces_unread,
    :restart_forces_unread,
    :start_unread_forces_held,
    # Decision 445 (RV-16): a restart while the file is named, which takes none of it.
    :restart_kept_unread_forces,
    # Decision 400 (RV-11): a runner given `write_limit:`.
    :write_limit_given,
    # Decision 396 (RV-11): with no untimed program, a periodic round due as a host's call
    # comes, which it waits for.
    :owed_periodic,
    :waited_periodic,
    # Decision 442 (RV-16): a call made while a periodic round is due, taking the open slot.
    :open_slot_taken,
    :element_pressed,
    :element_forced,
    :element_misfit,
    :array_forced,
    :array_unforced,
    :real_pressed,
    :word_pressed,
    :real_forced,
    :real_misfit,
    :unzeroed_named,
    :zero_retried,
    :zero_at_stop,
    :down_while_tripped,
    # M6-7: an edit taking `retain` off `keep`'s count or giving it back, a runner that
    # crashed while a candidate ran started on the original, and a fresh start dropping a
    # count the store holds as unretained (decision 277).
    :keep_requalified,
    :original_after_crash,
    :store_unretained,
    # Decision 350: the trigger `g`'s rise standing once `l`'s step has run.
    :rise_stood_at_step,
    # Decision 360 (RV-5): a fresh start that dropped from its store copied it; and decision
    # 355: the store a warm start would read, cut short, refused.
    :store_copied,
    :store_cut_refused,
    # Decision 410 (RV-13): a warm fresh start from a store saved with CRLF line ends and
    # from one saved with a lone CR's, and a forces file saved with CRLF beside it.
    :store_crlf_read,
    :store_cr_read,
    :forces_crlf_read,
    # Decision 437 (RV-16): a round that read a force the file held as it began; and,
    # since RV-16's review, forces asked together, written in the order asked.
    :forces_on_file,
    :forces_together,
    # Decision 468 (RV-18), since its review: a restart asked behind a force, waiting for
    # its write; and decision 475: a runner killed leaving its files' claims to the next
    # start's look.
    :restart_waited_write,
    # RV-19's review (finding 1): a second restart asked during that wait, refused, and
    # refused where the first's own first round tripped the line again (decision 354).
    :second_restart_refused,
    :second_restart_refused_by_trip,
    # Decision 502 (RV-19): a restart after a force's write the walk cut at its limit,
    # naming its set unknown still, and a later write that knows it.
    :restart_after_cut_write,
    :cut_known_by_later_write,
    # Decision 600 (RV-34), since its second host lane's review: two writes cut before the
    # restart, each one's set named.
    :two_writes_cut,
    :files_left_at_kill,
    # Decision 486 (RV-18), since its review: a step past the idle watchdog setting the
    # devices' turn at its end.
    :long_step_turn
  ]

  @paths ~w(pa pb pd da db qa qn qb qc cm cs g r1.out c1.n d1.q c2.n c3.n nothing pt pt[1] qs qs[1] z1.t dr dw qu m2.q m2.c[0].cv m2.t[1].acc m2.v[1] kt k1.k)

  # A draw: the tasks' intervals and watchdogs, an event task on a panel's or a drive's
  # input, a trigger logic writes, the continuous task declared or not, and the untimed
  # counter, with no task or `with main`, or none.
  defp draw do
    %{
      fast: pick([2, 5, 10]),
      slow: pick([nil, 15, 25]),
      event: pick([nil, "pb", "db"]),
      logic: pick([false, true]),
      main: pick([false, true]),
      c2: pick([nil, :none, :main, :main]),
      wd: %{
        "fast" => pick([nil, 20, 30, 40]),
        "slow" => pick([20, 30, 40]),
        "e" => pick([20, 30]),
        "l" => pick([20, 40]),
        "main" => pick([20, 30, 40, nil])
      },
      extra: false,
      # M6-7: whether `keep` retains its count, drawn by the walk (below).
      keep: true,
      # M6-8: the life walk's shelf, `s1`, which no other walk holds.
      shelf: false
    }
  end

  # M6-7 (decision 278): `keep` with its count unretained, `var k dint`, a candidate's
  # version of it now and then.
  @keep_plain "var_external kt dint\nvar k dint\nadd k 1 k\nadd kt 1 kt"

  defp text(d),
    do:
      Enum.join(
        tasks(d) ++
          Enum.map(@points, fn {name, type, at} -> "var_global #{name} #{type} at #{at}" end) ++
          ["var_global cm dint", "var_global cs dint", g_line(d.shelf)] ++
          ["var_global retain kt dint"] ++ instances(d),
        "\n"
      ) <> "\n"

  # M6-8's review: in the life walk the trigger `g` that logic writes is retained, so that
  # its last sample is a store's `trigger` line, kept across a crash and a warm fresh start
  # (decisions 305 and 313).
  defp g_line(false), do: "var_global g bool"
  defp g_line(true), do: "var_global retain g bool"

  defp tasks(d),
    do:
      ["task fast interval #{d.fast} priority 1#{watchdog(d.wd["fast"])}"] ++
        optional(d.slow, &"task slow interval #{&1} priority 2#{watchdog(d.wd["slow"])}") ++
        optional(d.event, &"task e single #{&1} priority 0#{watchdog(d.wd["e"])}") ++
        optional(d.logic, fn _ -> "task l single g priority 3#{watchdog(d.wd["l"])}" end) ++
        optional(d.main, fn _ -> "task main continuous#{watchdog(d.wd["main"])}" end) ++
        optional(d.extra, fn _ -> "task extra interval 7 priority 9" end)

  defp watchdog(nil), do: ""
  defp watchdog(ms), do: " watchdog #{ms}"

  defp optional(nil, _line), do: []
  defp optional(false, _line), do: []
  defp optional(value, line), do: [line.(value)]

  defp instances(d),
    do:
      [
        "program r1 relay with fast\n  r1.in pa\n  r1.out qa",
        "program c1 count with fast\n  c1.n qn",
        "program d1 ratio with #{ratio_task(d.slow)}\n  d1.d pd\n  d1.q qc",
        "program b1 bit with fast\n  b1.n pd\n  b1.on pb",
        "program x1 index with fast\n  x1.n pd\n  x1.on pa",
        "program z1 zone with fast\n  z1.t pt\n  z1.h qs",
        "program m2 mix with fast\n  m2.r dr\n  m2.w dw\n  m2.on pb\n  m2.go pa\n  m2.n pd\n  m2.u qu",
        "program k1 keep with fast"
      ] ++
        optional(d.event, fn _ -> "program r2 relay with e\n  r2.in da\n  r2.out qb" end) ++
        optional(d.logic, fn _ -> "program rg relay with fast\n  rg.in pb\n  rg.out g" end) ++
        optional(d.logic, fn _ -> "program c3 count with l\n  c3.n cs" end) ++
        optional(d.c2, &untimed_counter(&1, d.main)) ++
        optional(d.shelf, fn _ -> "program s1 shelf with fast\n  s1.on pa" end)

  defp ratio_task(nil), do: "fast"
  defp ratio_task(_slow), do: "slow"

  defp untimed_counter(:main, true), do: "program c2 count with main\n  c2.n cm"
  defp untimed_counter(_with, _main), do: "program c2 count\n  c2.n cm"

  defp configured(d, programs) do
    {:ok, config} = Configuration.compile("plant", text(d), keep_version(d.keep, programs))
    config
  end

  defp keep_version(true, programs), do: programs

  defp keep_version(false, programs) do
    {:ok, plain} = Logex.compile(@keep_plain, name: "keep")
    Map.put(programs, "keep", plain)
  end

  # M6-7: a draw of the walk's own stream, seeded from the walk's seed, so that every
  # other draw of the walk is as it was before M6-7.
  defp own(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_own))
    Process.put(:rw_own, stream)
    drawn
  end

  # A candidate: one or two changes a running plant takes, or a task added, which it
  # refuses.
  defp candidate(d) do
    changes = Enum.take_random([:fast, :fast, :slow, :wd, :c2, :c2, :refused], pick([1, 2]))
    keep(own(2), Enum.reduce(changes, d, &changed/2))
  end

  # M6-7: one candidate in two, by the walk's own stream, takes `retain` off `keep`'s
  # count or gives it back.
  defp keep(1, d), do: %{d | keep: not d.keep}
  defp keep(_draw, d), do: d

  # An interval cut more often than lengthened, so that decision 40 moves its next due
  # time from the step's time (decision 139).
  defp changed(:fast, d), do: %{d | fast: pick(shorter(d.fast, [2, 5, 10]))}
  defp changed(:slow, %{slow: nil} = d), do: d
  defp changed(:slow, d), do: %{d | slow: pick(shorter(d.slow, [15, 25, 40]))}

  defp changed(:wd, d),
    do: %{d | wd: Map.put(d.wd, pick(["fast", "slow", "main"]), pick([20, 30, 40]))}

  defp changed(:c2, %{c2: nil} = d), do: %{d | c2: pick([:none, :main])}
  defp changed(:c2, d), do: %{d | c2: nil}
  defp changed(:refused, d), do: %{d | extra: true}

  defp shorter(interval, intervals) do
    others = intervals -- [interval]
    (for(i <- others, i < interval, do: i) |> List.duplicate(2) |> List.flatten()) ++ others
  end

  defp pick(list), do: Enum.at(list, :rand.uniform(length(list)) - 1)

  # ---- the walk --------------------------------------------------------------------------

  setup_all do
    table()
  end

  # The walk's table, owned by a process of its own that outlives either module's tests,
  # since the runner walk and the life walk (M6-8) each use it from their own module.
  @doc false
  def table,
    do:
      tabled(
        Agent.start(fn -> :ets.new(@table, [:named_table, :public, :set]) end,
          name: Module.concat(__MODULE__, Table)
        )
      )

  defp tabled({:ok, _pid}), do: :ok

  defp tabled({:error, {:already_started, pid}}) do
    Agent.get(pid, & &1)
    :ok
  end

  # At 30 walks of 70 steps every atom is reached at this seed, in about 7 s alone, most of
  # it the hung devices' real-time waits. Over 30 other seed families every walk passed,
  # in 5 to 11 s, and 22 reached every atom, the rest missing one, an interval cut a while
  # after the last round (decision 139) or a step taken while tripped, each rare by its
  # nature. M5-15's mixed types changed the draws, and the family {2026, 10, n} missed
  # `:array_unforced`; M5-15 moved the seed to {2027, 10, n}, and its review moved it back
  # and raised the draws instead: 45 walks, a trigger forced half the time to the value it
  # does not read, triggers pressed and forced more often, the panel's dint more often -4,
  # the array unforced whole more often and a continuous task's slow step twice among the
  # injections. Every atom is reached at this seed in about 20 s alone; of the 31 families
  # {2026, 10, n} and {3101..3130, 10, n}, 28 reached every atom, and no check failed in any.
  # Decisions 286 and 287 added a device killed while tripped and the close's last 0, two
  # atoms; at this seed and at {3101..3106, 10, n} every atom is reached. M6-5's review
  # found the model read the store after a fresh start whose first round may trip and
  # write it again, which failed 17 of the families {4101..4130, 10, n} and never the
  # family {2026, 10, n}, which reaches no such start: the model reads it before the start,
  # an atom, `:store_tripped_at_start`, holds the walk to such a start, and the seed moved
  # to {4101, 10, n}, which reaches every atom. Of {4101..4130, 10, n} every walk passed,
  # and the families that miss an atom miss that one, which only some reach, or one of
  # `:zero_at_stop`, `:array_unforced` and `:next_due_from_step`, rare by their nature.
  # Since M6-8's review its time limit is 300 s, the configuration edit walk's: with three
  # busy loops on the machine's four cores the suite ran it past ExUnit's 60 s and timed it
  # out, in one run of six.
  @tag :tmp_dir
  @tag timeout: 300_000
  test "the runner on the manual clock runs each round as cycle/3 runs it, trips as the " <>
         "watchdogs and the faults say, and reaches every event kind and trip reason",
       %{tmp_dir: dir} do
    programs = programs()
    Process.put(:runner_reach, MapSet.new())

    logs =
      for seed <- 1..45 do
        :rand.seed(:exsss, {4101, 10, 19 + seed})
        Process.put(:rw_own, :rand.seed_s(:exsss, {4101, 278, seed}))
        walk(programs, dir, seed, 70)
      end

    # From fresh processes, the first walk again, exactly.
    :rand.seed(:exsss, {4101, 10, 20})
    Process.put(:rw_own, :rand.seed_s(:exsss, {4101, 278, 1}))
    assert walk(programs, dir, 1, 70) == hd(logs)

    assert Process.get(:runner_reach) == MapSet.new(@runner_reach)
  end

  # The walk's check of a read device's input allows the time passed inside a step while it
  # was read, and no more: a runner that gives the core such a change late, once time has
  # passed inside a step, by less than that time but by more than two poll periods, is
  # caught once the time passed is behind it. A check that kept the most time ever passed
  # would allow it for the rest of the walk. Its time limit 300 s, as the other walks',
  # where ExUnit's 60 s stood, which a loaded machine passed once in some twenty suites
  # (the review of RV-13).
  @tag :tmp_dir
  @tag timeout: 300_000
  test "the walk's input check holds a read device's input to the time passed while it " <>
         "was read",
       %{tmp_dir: dir} do
    programs = programs()
    Process.put(:runner_reach, MapSet.new())
    Process.put(:stale_mode, true)

    # Since M5-15's review's draws the first walk to meet it is the 44th (it was within
    # 40 before), so the search runs to 80.
    caught =
      Enum.find_value(1..80, fn seed ->
        :rand.seed(:exsss, {2026, 11, seed})
        Process.put(:rw_own, :rand.seed_s(:exsss, {2026, 278, seed}))

        try do
          walk(programs, dir, seed, 70)
          nil
        rescue
          error in ExUnit.AssertionError -> error.message
        end
      end)

    assert is_binary(caught), "the walk's check caught no input given late"
    assert caught =~ ~r/^(pa|pd|da|dr|dw|pt\[\d\]) read -?[\d.]+ at \d+, held /
  end

  defp walk(programs, dir, seed, steps, life \\ false) do
    Process.put(:rw_together, :rand.seed_s(:exsss, {seed, 437, 278}))
    Process.put(:rw_round_end, :rand.seed_s(:exsss, {seed, 474, 1}))
    Process.put(:rw_late_cap, :rand.seed_s(:exsss, {seed, 484, 1}))
    Process.put(:rw_restart_wait, :rand.seed_s(:exsss, {seed, 468, 1}))
    Process.put(:rw_long_step, :rand.seed_s(:exsss, {seed, 486, 1}))
    Process.put(:rw_late_trip, :rand.seed_s(:exsss, {seed, 490, 1}))
    Process.put(:rw_end_fail, :rand.seed_s(:exsss, {seed, 493, 1}))
    Process.put(:rw_restart_cut, :rand.seed_s(:exsss, {seed, 502, 1}))
    # M6-7: a walk in three, by its own stream, starts with `keep`'s count unretained.
    d = %{draw() | keep: own(3) > 1, shelf: life}
    config = configured(d, programs)
    {:ok, manual} = Manual.start_link()
    test = self()
    :ets.insert(@table, {{test, :clock}, manual})
    :ets.insert(@table, {{test, :lag}, 0})
    :ets.match_delete(@table, {{test, :pass, :_}, :_})
    for key <- [:delay, :held, :stale], do: :ets.delete(@table, {test, key})
    reports = %{"panel" => pick([true, false]), "drive" => pick([true, false])}
    sims = Map.new(reports, fn {name, r} -> {name, sim(r, manual)} end)
    file = life_file(life, pick([nil, Path.join(dir, "forces-#{seed}")]), dir, seed)
    File.rm(file || Path.join(dir, "none"))
    :ets.insert(@table, {{test, :file}, file})
    store = store_beside(file, dir, seed)
    File.rm(Path.join(dir, "retain-#{seed}"))
    for copy <- Path.wildcard(Path.join(dir, "retain-#{seed}.dropped*")), do: File.rm_rf!(copy)
    period = period_beside(store, seed)

    w = %{
      programs: programs,
      draws: %{running: d, original: nil, candidate: nil},
      manual: manual,
      reports: reports,
      lossy: MapSet.new(),
      sims: sims,
      file: file,
      store: store,
      stored: nil,
      # Decision 418 (RV-13): the store's numbered copies as they stood after the last
      # start, number by number, each file's bytes (`copies_standing/1`).
      copies: %{},
      period: period,
      due: nil,
      origin: nil,
      late: 0,
      by_period: false,
      poll: pick([3, 5, 8]),
      idle: pick([400, 500]),
      overhead: pick([10, 20, 50, 90]),
      # Decision 398 (RV-11): each device's opening limited by `open:`, unless set 5000 ms,
      # and in half the walks given, for every device or by name, each past the late open:
      # chosen by the seed, so that no draw of the walk's moves.
      open: Enum.at([nil, nil, 2000, %{"drive" => 2000}], rem(seed, 4)),
      hangs: pick([true, false, false]),
      forces: %{},
      timeline: Map.new(@inputs, fn {name, _} -> {name, [{0, 0}]} end),
      log: [],
      fault: nil,
      failing: nil,
      # Decision 474 (RV-18): a round the clock is to cut at its end, and what it wrote.
      cut_end: false,
      cut_written: nil,
      down: MapSet.new(),
      unzeroed: MapSet.new(),
      maybe: nil,
      sure: false,
      retry_once: nil,
      zero_refused: false,
      tripped_at: nil,
      unforcing: %{},
      hung: %{},
      begun: 0,
      doing: nil,
      crashed: false,
      # M6-7's review: whether the crash after a test that moves `keep`'s `retain` came.
      crashed_under_test: false,
      # M6-8: the life walk's, its shelf's last write, the next start's mode, a changed
      # configuration's changes and a store whose writes fail.
      life: life,
      shelf_stored: nil,
      # Decision 517 (c) (RV-21): the configuration the resource ran at the last write, the
      # program that write names.
      shelf_by: nil,
      # Decision 528 (RV-26): the warning the last fresh start gave, as the model restated
      # it, which every subscription that takes `:retain` hears once as it subscribes.
      life_warning: nil,
      # M6-8's review: the trigger `g`'s last sample, the one its task's cycle took last.
      g_sample: 0,
      start: nil,
      change: nil,
      store_failing: false,
      failed_seen: false,
      # Decision 360 since RV-5's review: whether the changed start meets a directory at
      # the copy's `.tmp`, and the store's text while its copy is owed.
      owing: false,
      owed: nil,
      # Decision 410 (RV-13): the bytes the last fresh start read, the store saved with the
      # line end its text chose, and that text, nil for none (`line_ended!/2`).
      saved: nil,
      # Decision 390 (RV-11): the forces file status/1 names as one the last start or
      # restart could not read, nil for none; and since RV-11's review what the file holds
      # where it is not the set the runner holds, after a fresh start that could not read
      # it, nil where it holds that set.
      unread: nil,
      file_forces: nil,
      # Decision 502 (RV-19): the set a force's write the walk cut at its limit held,
      # which status/1 names unknown until a later write of the file ends, and that force;
      # since decision 600 (RV-34) every such set, newest first and each once, [] where none.
      forces_unknown: [],
      cut_force: nil,
      # Decision 437 (RV-16): the forces file as the round in hand began, as the seam read
      # it (`on_file!/2`).
      on_file: nil,
      # Decisions 396 and 442 (RV-16): the share's count with no untimed program, the ms of
      # rounds since the last slot, whether that slot is open, and whether the walk's
      # waiting call is queued (`shared/4`).
      share: %{used: 0, open: false, queued: false},
      # RV-11's review: the device a clock gone wrong for it alone took down, which wrote
      # its own 0 as it closed.
      clock_down: nil,
      # Decision 400 (RV-11): the write limit given, by the seed, or nil for the default.
      write_limit: Enum.at([nil, nil, 5000, 3000], rem(div(seed, 4), 4))
    }

    reach(:untimed, untimed?(config))
    reach(:timed_only, not untimed?(config))
    reach(:reporting, reports["panel"] or reports["drive"])
    reach(:read_only, not (reports["panel"] and reports["drive"]))

    stale(Process.get(:stale_mode), test, reports, w.poll)
    w = started(w, config)
    w = Enum.reduce_while(1..steps, w, fn _, w -> stepped_on(step(w)) end)
    w = round_end_cut(end_drawn(), settled(w))
    w = late_cap_end(cap_drawn(2), w)
    w = long_step_end(w)
    w = late_trip_end(late_trip_drawn(3), w)
    w = ended(w)
    for {_name, sim} <- sims, do: GenServer.stop(sim)
    GenServer.stop(manual)
    Enum.reverse(w.log)
  end

  # The check's own test reads only the read devices' inputs that are no trigger, and
  # ends its walk at a trip, after which a change held back would be held for as long.
  defp stale(nil, _test, _reports, _poll), do: :ok

  defp stale(true, test, reports, poll) do
    names =
      for {name, {device, _, _}} <- @inputs,
          name not in ["pb", "db"],
          not reports[device],
          do: name

    :ets.insert(@table, {{test, :stale}, {names, poll}})
  end

  defp stepped_on(%{status: :tripped} = w), do: on(Process.get(:stale_mode), w)
  defp stepped_on(w), do: {:cont, w}

  defp on(nil, w), do: {:cont, w}
  defp on(true, w), do: {:halt, w}

  defp sim(reports, manual) do
    {:ok, sim} = Sim.start_link(reports: reports, clock: manual)
    sim
  end

  # M6-5: a runner given a forces file is given a store too, beside it, so that no draw is
  # added and each walk is as it was but for what the store keeps.
  defp store_beside(nil, _dir, _seed), do: nil
  defp store_beside(_file, dir, seed), do: Path.join(dir, "retain-#{seed}")

  # M6-6: a store's period, drawn from the walk's seed rather than its random stream, so
  # that each walk's draws are as they were: 100 ms, 105, between the fast task's rounds,
  # 150 and 250 ms.
  @periods [100, 105, 150, 250]

  defp period_beside(nil, _seed), do: nil
  defp period_beside(_store, seed), do: Enum.at(@periods, rem(seed, length(@periods)))

  # The store as the last runner left it, read before a fresh start, whose first round
  # may trip and write it again (decision 275): what the start reads is checked, never what
  # its own trip wrote after.
  defp store_text(%{store: nil}), do: nil
  defp store_text(%{stored: nil}), do: nil
  defp store_text(w), do: on_disk(w)

  # The store's text as the model reads it: as the runner wrote it, with LF, or, where it
  # is still the bytes the last fresh start read, saved with CRLF or a lone CR's line ends
  # (decision 410, `line_ended!/2`), the text it was saved from, which the runner never
  # writes otherwise.
  defp on_disk(w), do: unsaved(File.read!(w.store), w.saved)

  defp unsaved(saved, {saved, text}), do: text
  defp unsaved(text, _saved), do: text

  # The model's resource at a fresh start (decision 271, restated): with no store, the
  # configuration's; with a store and nothing written yet, the configuration's, written at
  # once; and otherwise the last write's, which the store's lines hold, laid over it. A
  # first round that trips then writes the store again, `tripped/2`'s `stored_at/2`.
  #
  # Each returns the model's resource, its last write and the image the start laid over
  # the configuration, nil where it started from the configuration alone and, with a
  # store, wrote it at once.
  defp fresh_rt(%{start: :cold} = w, config, _text) do
    rt = Runtime.start(config)
    reach(:life_cold_fresh, true)
    reach(:life_cold_discarded, w.stored != restated(rt, w.draws.running.keep))
    {rt, restated(rt, w.draws.running.keep), nil}
  end

  defp fresh_rt(%{change: change, stored: {kt, k}} = w, config, text) when change != nil do
    k = misfit_count(change.k1, k)
    stored_count!(k, text)
    image = image_for(w, kt, k)
    {rt, dropped} = Runtime.start(config, image)
    assert dropped == life_dropped(w), inspect(change)
    life_started!(w, {rt, config}, image, dropped)
    for {path, reason} <- dropped, do: reach(life_atom(path, reason), true)
    {rt, w.stored, image}
  end

  defp fresh_rt(%{store: nil}, config, nil), do: {Runtime.start(config), nil, nil}

  defp fresh_rt(%{stored: nil} = w, config, nil) do
    rt = Runtime.start(config)
    {rt, restated(rt, w.draws.running.keep), nil}
  end

  defp fresh_rt(%{stored: stored} = w, config, text) do
    {kt, k} = stored
    assert text =~ "\nglobal kt dint #{kt}\n"
    stored_count!(k, text)
    reach(:store_restored, is_integer(k) and k > 0)
    reach(:period_restored, w.by_period and is_integer(k) and k > 0)
    image = image_for(w, kt, k)

    # M6-7: a count the store holds that the program started does not retain is dropped
    # as unretained (decision 277), which status/1 says.
    {rt, dropped} = Runtime.start(config, image)
    assert dropped == unretained(k, w.draws.running.keep)
    life_started!(w, {rt, config}, image, dropped)
    reach(:store_unretained, dropped != [])
    {rt, stored, image}
  end

  # Decision 355, restated (RV-5): the store a warm fresh start would read, cut at a byte
  # its own text chooses, short of its last newline, so that no draw is taken, is refused
  # before anything starts, naming the store and a line; the store put back whole, the
  # start is made from it. A store of version 2 ends with its count of lines, so every
  # such cut loses or cuts its end line.
  defp cut_refused!(%{start: :cold}, _text, _opts), do: :ok
  defp cut_refused!(_w, nil, _opts), do: :ok

  defp cut_refused!(w, text, opts) do
    File.write!(w.store, binary_part(text, 0, rem(:erlang.phash2(text), byte_size(text) - 1)))
    error = assert_raise(ArgumentError, fn -> Runner.start_link(opts) end)
    assert error.message =~ ~r/\A#{Regex.escape(w.store)}: line \d+: /, error.message
    File.write!(w.store, text)
    reach(:store_cut_refused, true)
  end

  # Decision 535, restated (RV-27): in the life walk, one warm fresh start in two that
  # reads a store, by the store's own text, so that no draw is taken, is first given the
  # store with its `resource` and `program` lines taken away and its count mended, as a
  # hand edit leaves it, and is refused at its first line, which says that a store of
  # `logex retain 3` names the program that wrote it, no device read or written, each
  # (since decision 604, RV-34, of `logex retain 4`, the runner's version, the refusals
  # waiting the digest's, which a store refused for another line is not told),
  # sim's reads and writes as they were (RV-27's review, where this said no device
  # opened and asserted none of it); the store put back, the start is made from it.
  # Decision 539, restated (RV-28): the other warm fresh start in two, by the same draw, is
  # first given the store with its `program` lines taken away and its `resource` line kept,
  # its count mended, and is refused at that line, which names the program in part,
  # wherever the store's text puts it, no device read or written, and then given the store
  # back. Decision 540 (RV-28): each refusal ends with the way to start anyway, `start:
  # :cold`, which copies the store first, as the cut-short store's does.
  defp unnamed_refused!(%{life: false}, _text, _opts), do: :ok
  defp unnamed_refused!(%{start: :cold}, _text, _opts), do: :ok
  defp unnamed_refused!(_w, nil, _opts), do: :ok

  defp unnamed_refused!(w, text, opts),
    do: unnamed_drawn!(rem(:erlang.phash2({text, :unnamed}), 2), w, text, opts)

  defp unnamed_drawn!(0, w, "logex retain 4\n" <> _ = text, opts) do
    [header, configuration | rest] = String.split(text, "\n")
    kept = Enum.reject(rest, &String.match?(&1, ~r/\A(resource|program) /))
    {lines, ["end " <> _, ""]} = Enum.split(kept, -2)
    count = 3 + length(lines)

    File.write!(
      w.store,
      Enum.join([header, configuration | lines], "\n") <> "\nend #{count} lines\n"
    )

    devices = for {_name, sim} <- Enum.sort(w.sims), do: {Sim.reads(sim), Sim.writes(sim)}

    assert_raise ArgumentError,
                 "#{w.store}: line 1: `logex retain 4` heads a store that names the program " <>
                   "that wrote it, and the store names none: a store that names the program " <>
                   "that wrote it gives `resource <scheme> <digest>` straight after its " <>
                   "configuration's line, and then a `program <type> <scheme> <digest>` a " <>
                   "type: start it with start: :cold to start over it, which copies it first " <>
                   "to the next `.dropped.<n>` beside it and then writes a new store over it",
                 fn -> Runner.start_link(opts) end

    assert for({_name, sim} <- Enum.sort(w.sims), do: {Sim.reads(sim), Sim.writes(sim)}) ==
             devices

    File.write!(w.store, text)
    reach(:life_unnamed_refused, true)
  end

  defp unnamed_drawn!(1, w, "logex retain 4\n" <> _ = text, opts) do
    [header, configuration | rest] = String.split(text, "\n")
    kept = Enum.reject(rest, &String.starts_with?(&1, "program "))
    {lines, ["end " <> _, ""]} = Enum.split(kept, -2)
    "resource " <> _ = resource = Enum.find(lines, &String.starts_with?(&1, "resource "))
    at = 3 + Enum.find_index(lines, &(&1 == resource))

    File.write!(
      w.store,
      Enum.join([header, configuration | lines], "\n") <> "\nend #{3 + length(lines)} lines\n"
    )

    devices = for {_name, sim} <- Enum.sort(w.sims), do: {Sim.reads(sim), Sim.writes(sim)}

    assert_raise ArgumentError,
                 "#{w.store}: line #{at}: `#{resource}` names the resource of the store's " <>
                   "writer, and the store names no program type: a store that names the " <>
                   "program that wrote it gives `resource <scheme> <digest>` straight after " <>
                   "its configuration's line, and then a `program <type> <scheme> <digest>` a " <>
                   "type: start it with start: :cold to start over it, which copies it first " <>
                   "to the next `.dropped.<n>` beside it and then writes a new store over it",
                 fn -> Runner.start_link(opts) end

    assert for({_name, sim} <- Enum.sort(w.sims), do: {Sim.reads(sim), Sim.writes(sim)}) ==
             devices

    File.write!(w.store, text)
    reach(:life_unprogrammed_refused, true)
  end

  defp unnamed_drawn!(_draw, _w, _text, _opts), do: :ok

  # The way out a refusal of the store tells (decisions 417, 540 and 545), restated.
  @life_way_out "start it with start: :cold to start over it, which copies it first to the " <>
                  "next `.dropped.<n>` beside it and then writes a new store over it"

  # Decision 544, restated (RV-29): of the warm fresh starts that read a version 3 store,
  # one in two, by the store's own text, so that no draw is taken, is first given the store
  # with its `resource` line taken away and its count left as it was, as a hand edit that
  # forgot the count leaves it, and is told that count alone, at the end line, decision
  # 531's refusal waiting for it as 535's and 539's do; and then, the count mended, 531's
  # refusal at the first `program` line, with the way out; each with no device read or
  # written, the store then put back. Decision 545, restated (RV-29): the other half is
  # first given the store renamed, its configuration's line naming another configuration,
  # and is told that a renamed configuration starts only cold, with the full way out; and
  # then the renamed store with its `resource` line taken away and its count mended, told
  # both, the way out once, at line 2 (decision 573). RV-29's review:
  # decision 544's cut half and 545's way out once beside a cut restated too, the store
  # with its `resource` line taken away cut short after its last line of values, its end
  # line lost, told the cut alone, with the way out, where the first half is drawn, and,
  # renamed too, told the renamed configuration with the way out and the cut with none,
  # where the other is: in neither is 531's refusal told beside the cut.
  defp named_refused!(%{life: false}, _text, _opts), do: :ok
  defp named_refused!(%{start: :cold}, _text, _opts), do: :ok
  defp named_refused!(_w, nil, _opts), do: :ok

  defp named_refused!(w, text, opts),
    do: named_drawn!(rem(:erlang.phash2({text, :named}), 2), w, text, opts)

  defp named_drawn!(0, w, "logex retain 4\n" <> _ = text, opts) do
    {lines, count} = unresourced(text)
    n = length(lines) + 1

    refused_so!(
      w,
      opts,
      Enum.join(lines, "\n") <> "\nend #{count} lines\n",
      "#{w.store}: line #{n}: the store's end line counts #{count} lines, and the store has " <>
        "#{n}: a line was lost or doubled, or a hand edit added or removed one without " <>
        "changing the count, which counts every line, the end line among them, and the " <>
        "store is not read"
    )

    refused_so!(
      w,
      opts,
      Enum.join(lines, "\n") <> "\nend #{n} lines\n",
      "#{w.store}: #{no_resource(lines)}: " <> @life_way_out
    )

    refused_so!(
      w,
      opts,
      Enum.join(lines, "\n") <> "\n",
      "#{w.store}: #{life_cut(lines)}: " <> @life_way_out
    )

    File.write!(w.store, text)
    reach(:life_unresourced_counted, true)
  end

  defp named_drawn!(1, w, "logex retain 4\n" <> _ = text, opts) do
    name = Keyword.fetch!(opts, :configuration).name

    renamed =
      &String.replace(&1, "\nconfiguration #{name} written ", "\nconfiguration other written ")

    told =
      "#{w.store}: line 2: the store is of configuration `other`, and this configuration is " <>
        "`#{name}`: a store starts only the configuration it was written for, so a renamed " <>
        "configuration starts only cold"

    refused_so!(w, opts, renamed.(text), told <> ": " <> @life_way_out)
    {lines, _count} = unresourced(text)
    unresourced = Enum.join(lines, "\n") <> "\nend #{length(lines) + 1} lines\n"

    refused_so!(
      w,
      opts,
      renamed.(unresourced),
      told <> ": " <> @life_way_out <> "\n#{w.store}: #{no_resource(lines)}"
    )

    refused_so!(
      w,
      opts,
      renamed.(Enum.join(lines, "\n") <> "\n"),
      told <> ": " <> @life_way_out <> "\n#{w.store}: #{life_cut(lines)}"
    )

    File.write!(w.store, text)
    reach(:life_renamed_refused, true)
  end

  defp named_drawn!(_draw, _w, _text, _opts), do: :ok

  # Decision 641, restated (RV-34): of the warm fresh starts that read a version 4 store,
  # one in two, by the store's own text, so that no draw is taken, is first given the store
  # with its `digest` line naming a scheme this logex does not read, `sha256` and 64
  # digits, as a later logex might write it, and is refused at that line, which names the
  # scheme and the one this logex reads, `md5`, with the way out and no digest. The other
  # is first given the store with the word of the scheme taken from its `digest` line,
  # and is told the form that names the scheme and the line to write, the scheme's word
  # and the digest of its value lines, which is the store's own, with the way out. Each
  # with no device read or written, the store then put back.
  defp scheme_refused!(%{life: false}, _text, _opts), do: :ok
  defp scheme_refused!(%{start: :cold}, _text, _opts), do: :ok
  defp scheme_refused!(_w, nil, _opts), do: :ok

  defp scheme_refused!(w, text, opts),
    do: scheme_drawn!(rem(:erlang.phash2({text, :scheme}), 2), w, text, opts)

  defp scheme_drawn!(0, w, "logex retain 4\n" <> _ = text, opts) do
    [_line, digest] = Regex.run(~r/^digest md5 ([0-9a-f]{32})$/m, text)
    n = length(String.split(text, "\n")) - 2
    later = "digest sha256 " <> String.duplicate("0", 64)

    refused_so!(
      w,
      opts,
      String.replace(text, "\ndigest md5 #{digest}\n", "\n#{later}\n"),
      "#{w.store}: line #{n}: #{life_quoted(later)} names the scheme `sha256`, which this " <>
        "logex does not read: it reads `md5`: " <> @life_way_out
    )

    File.write!(w.store, text)
    reach(:life_scheme_unread, true)
  end

  defp scheme_drawn!(1, w, "logex retain 4\n" <> _ = text, opts) do
    [_line, digest] = Regex.run(~r/^digest md5 ([0-9a-f]{32})$/m, text)
    n = length(String.split(text, "\n")) - 2

    refused_so!(
      w,
      opts,
      String.replace(text, "\ndigest md5 #{digest}\n", "\ndigest #{digest}\n"),
      "#{w.store}: line #{n}: `digest #{digest}` is no digest's line of a store of `logex " <>
        "retain 4`, which names each digest's scheme: it is `digest <scheme> <digest>`, as " <>
        "`digest md5 <32 lowercase hexadecimal digits>`, and the store's value lines' " <>
        "digest is `md5 #{digest}`: to keep them write `digest md5 #{digest}` in its place, " <>
        "and to start anyway: " <> @life_way_out
    )

    File.write!(w.store, text)
    reach(:life_scheme_unnamed, true)
  end

  defp scheme_drawn!(_draw, _w, _text, _opts), do: :ok

  # The store given `edited`, a warm start refused with `message`, whole, no device read or
  # written.
  defp refused_so!(w, opts, edited, message) do
    File.write!(w.store, edited)
    devices = for {_name, sim} <- Enum.sort(w.sims), do: {Sim.reads(sim), Sim.writes(sim)}
    assert_raise ArgumentError, message, fn -> Runner.start_link(opts) end

    assert for({_name, sim} <- Enum.sort(w.sims), do: {Sim.reads(sim), Sim.writes(sim)}) ==
             devices
  end

  # A version 3 store's lines with its `resource` line taken away, its end line apart, and
  # the count that end line gave.
  defp unresourced(text) do
    {lines, ["end " <> ended, ""]} =
      text
      |> String.split("\n")
      |> Enum.reject(&String.starts_with?(&1, "resource "))
      |> Enum.split(-2)

    {lines, String.to_integer(hd(String.split(ended, " ")))}
  end

  # Decision 355's refusal of those lines cut short after the last of them, its end line
  # lost, at that line, which it quotes as a refusal quotes a text, at most 60 bytes and
  # then `…` (RV-5), without the way out.
  defp life_cut(lines),
    do:
      "line #{length(lines)}: #{life_quoted(List.last(lines))} is the store's last line, and " <>
        "no end line: a store of `logex retain 4` ends with `end <count> lines`, its count " <>
        "of lines, so this one was cut short, and a store cut short is not read"

  defp life_quoted(<<shown::binary-size(60), _, _::binary>>), do: "`#{shown}…`"
  defp life_quoted(text), do: "`#{text}`"

  # Decision 531's refusal of those lines, at their first `program` line.
  defp no_resource(lines) do
    at = Enum.find_index(lines, &String.starts_with?(&1, "program "))

    "line #{at + 1}: `#{Enum.at(lines, at)}` names a program type of the store's writer, " <>
      "and the store names no resource: a store that names the program that wrote it " <>
      "gives `resource <scheme> <digest>` straight after its configuration's line, and " <>
      "then a `program <type> <scheme> <digest>` a type"
  end

  # Decision 410, restated (RV-13): a store and a forces file saved with CRLF line ends,
  # or a lone CR's, are read as the runner wrote them, with LF. Before each warm fresh
  # start that reads a store, the store, and the forces file where it holds a force, are
  # saved again with the line end the store's own text chooses, so that no draw is taken,
  # LF, CRLF or a lone CR, and the model reads each as it was; the copy a start makes is
  # the bytes it read, the store as saved, and the runner's next write of either is LF's.
  defp line_ended!(%{start: :cold}, text), do: text
  defp line_ended!(_w, nil), do: nil

  defp line_ended!(w, text) do
    ending = Enum.at(["\n", "\r\n", "\r"], rem(:erlang.phash2(text), 3))
    saved = String.replace(life_rv21(w, text), "\n", ending)
    File.write!(w.store, saved)
    forces_ended!(w.file, ending)
    reach(:store_crlf_read, ending == "\r\n")
    reach(:store_cr_read, ending == "\r")
    saved
  end

  defp saved_as(nil, _text), do: nil
  defp saved_as(saved, text), do: {saved, text}

  defp forces_ended!(nil, _ending), do: :ok
  defp forces_ended!(file, ending), do: forces_saved!(File.read(file), file, ending)

  # The file's lines saved again with that line end, however they end as it stands: the
  # runner writes the forces file only when a force changes, so the file an earlier start
  # of the walk saved with CRLF may stand still, and its `\n` alone replaced again made
  # `\r\r\n`, which decision 410 reads as a line left empty (found as decision 641
  # changed the store's text, which chooses the line end, and two starts in a row over one
  # forces file drew CRLF).
  defp forces_saved!({:ok, text}, file, ending) when text != "" do
    File.write!(file, String.replace(text, ["\r\n", "\r", "\n"], ending))
    reach(:forces_crlf_read, ending == "\r\n")
  end

  defp forces_saved!(_none, _file, _ending), do: :ok

  # Decision 360, restated (RV-5): a warm fresh start whose matching drops anything copies
  # the store it read, byte for byte, before its first write; any other start, cold, from
  # no store or dropping nothing, makes none and leaves every earlier copy as it was. The
  # drops are the model's own, restated from the draws (`life_dropped/1`, `unretained/2`),
  # and the copies' files read at the start's return, before any write. Decision 418,
  # restated (RV-13): each copy a name of its own, `<store>.dropped.<n>`, n one past the
  # highest number standing as the start began, read from the store's directory by the
  # walk itself before the start (`copies_standing/1`), and none replaced: every copy that
  # stood then stands after it, byte for byte, and the copy made, where one is, under the
  # next number. The copy is a write limited by decision 353, since decision 400 to the
  # write limit: on a loaded machine one past it is named unknown under its number, and
  # may land after, so the model then reads that number as the copy or no file; and one
  # killed before it took a number is a copy that failed, `:timeout`, which lands nowhere.
  defp copied_at(%{store: nil} = w, _text, _standing, _cold), do: w

  # Decision 456, restated (RV-6): before it copies, a start, warm or cold, compares the
  # bytes it would copy with the highest-numbered copy standing, and where they are the
  # same makes no copy, `copy` naming that one (same_copy/7).
  defp copied_at(w, text, standing, cold) do
    drops = drops_restated(w)
    highest = Enum.max([0 | Map.keys(standing)])
    same = Map.get(standing, highest, :none) == copied_bytes(cold, text)
    retain = Runner.status(w.runner).retain
    {made, owed} = same_copy(same, cold, drops, retain, text, w, highest)
    copies = copies_standing(w)
    assert Map.take(copies, Map.keys(standing)) == standing
    copy_landed!(made, copies)
    reach(:store_copied, drops != [])
    reach(:store_copy_kept, drops == [] and standing != %{})
    reach(:store_copy_numbered_past, match?({n, [_text]} when n > 1, made))
    reach(:life_copied_changed, drops != [] and w.change != nil)
    owing(%{w | copies: copies, owed: owed})
  end

  # The store's copies standing in its directory, `%{n => bytes}`: each file named the
  # store's name, `.dropped.` and a whole number in decimal digits, by its number's value.
  defp copies_standing(%{store: nil}), do: %{}

  defp copies_standing(w) do
    base = Path.basename(w.store)

    for name <- File.ls!(Path.dirname(w.store)),
        [_name, digits] <- [Regex.run(~r/\A#{Regex.escape(base)}\.dropped\.(\d+)\z/, name)],
        into: %{},
        do: {String.to_integer(digits), File.read!(Path.join(Path.dirname(w.store), name))}
  end

  # Decision 417, restated (RV-13): a cold start over a store a fresh start would refuse
  # copies it first, under the next number, and writes the store only once the copy is
  # made; one over a store that reads whole makes none. One cold start in two, by the
  # store's own text so that no draw is taken, meets the store cut at a byte that text
  # chooses, short of its last newline, which decision 355 refuses, the copy then the cut
  # bytes; the store is written over at once, as every cold start writes it. Decisions 535
  # and 539, restated (RV-28's review): in the life walk, one cold start in four by the
  # same draw, half of those whose store is not cut, meets a version 3 store a hand edit
  # left naming its program not at all or its resource alone, half each by the store's
  # text, the copy then those bytes (unnamed_store/2).
  defp cold_cut!(%{start: :cold, store: store, stored: stored} = w)
       when store != nil and stored != nil,
       do: cold_cut(rem(:erlang.phash2({on_disk(w), :cold}), 4), w, on_disk(w))

  defp cold_cut!(_w), do: nil

  defp cold_cut(draw, w, text) when draw in [0, 2] do
    cut = binary_part(text, 0, rem(:erlang.phash2(text), byte_size(text) - 1))
    File.write!(w.store, cut)
    cut
  end

  defp cold_cut(3, %{life: true} = w, "logex retain 4\n" <> _ = text) do
    {kind, unnamed} = unnamed_store(rem(:erlang.phash2({text, :unnamed}), 2), text)
    File.write!(w.store, unnamed)
    reach(kind, true)
    unnamed
  end

  defp cold_cut(_whole, _w, _text), do: nil

  # A version 3 store's text as a hand edit leaves it, its count mended: its `resource`
  # and `program` lines taken away, which decision 535 refuses, or its `program` lines
  # alone, its `resource` line kept, which decision 539 refuses.
  defp unnamed_store(0, text),
    do: {:life_cold_unnamed_copied, naming_taken(text, ~r/\A(resource|program) /)}

  defp unnamed_store(1, text),
    do: {:life_cold_unprogrammed_copied, naming_taken(text, ~r/\Aprogram /)}

  defp naming_taken(text, taken) do
    [header, configuration | rest] = String.split(text, "\n")
    {lines, ["end " <> _, ""]} = Enum.split(Enum.reject(rest, &String.match?(&1, taken)), -2)
    Enum.join([header, configuration | lines], "\n") <> "\nend #{3 + length(lines)} lines\n"
  end

  defp copied_bytes(nil, text), do: text
  defp copied_bytes(cut, _text), do: cut

  # A start that copies nothing, warm and dropping nothing, is told as before whatever
  # stands; one that copies, the highest copy's bytes its own, names that copy, made with
  # no write, the copies' `.tmp` never touched, so owed by none, a directory there among
  # them; or, its comparison killed at its limit on a loaded machine before any number
  # was told, a copy that failed, `:timeout`, owed, which a cold start is refused for.
  defp same_copy(false, cold, drops, retain, text, w, highest),
    do: told_copy(cold, drops, retain, text, w, highest + 1)

  defp same_copy(true, nil, [], retain, text, w, highest),
    do: told_copy(nil, [], retain, text, w, highest + 1)

  defp same_copy(true, nil, _drops, %{copy: nil, failed: :timeout} = retain, text, _w, _highest) do
    assert Map.fetch!(retain, :unknown) == nil
    {nil, text}
  end

  defp same_copy(true, cold, _drops, retain, text, w, highest) do
    assert %{copy: copy, failed: nil} = retain
    assert copy == copy_named(w, highest), inspect(retain)
    reach(:store_copy_same_kept, true)
    {{highest, [copied_bytes(cold, text)]}, nil}
  end

  defp told_copy(nil, drops, retain, text, w, next), do: copy_told(drops, retain, text, w, next)

  # The cold start's copy of the cut store, made in the walk's limit, or past it unknown
  # (decision 391), in which case the start was refused and no runner would be here.
  defp told_copy(cut, _drops, retain, _text, w, next) do
    assert retain.copy == copy_named(w, next), inspect(retain)
    assert retain.dropped == []
    reach(:cold_copied_cut, true)
    {{next, [cut]}, nil}
  end

  defp copy_landed!(nil, _copies), do: :ok

  defp copy_landed!({n, texts}, copies),
    do: assert(copy_read(Map.get(copies, n)) in Enum.map(texts, &copy_read/1), inspect(n))

  # While the copy is owed and cannot be made, a directory at the copies' `.tmp`, every
  # write over the store fails, the first round's trip's among them, and leaves the store
  # as the start read it (`copy_owed/1`); a copy owed because its write ran past its limit
  # is made by the next write, before the store's, which then lands (`owed_made!/1`).
  defp owing(%{owed: nil} = w), do: w
  defp owing(%{owing: true} = w), do: %{w | store_failing: true, failed_seen: false}
  defp owing(w), do: w

  defp drops_restated(%{start: :cold}), do: []
  defp drops_restated(%{stored: nil}), do: []

  defp drops_restated(%{change: change, stored: {_kt, _k}} = w) when change != nil,
    do: life_dropped(w)

  defp drops_restated(%{stored: {_kt, k}} = w), do: unretained(k, w.draws.running.keep)

  # The copy the start made, by what status/1 names, `{n, texts}`, its number and what
  # its file may hold, or nil for none, and the copy owed: no copy where nothing was
  # dropped; the copy where it was made, under the next number; where its write ran past
  # its limit, its number named unknown, the copy or no file; and since RV-5's review,
  # where the start met a directory at the copies' `.tmp`, none, the copy owed, the
  # store's text as read (`copy_owed/1`). A copy past its limit is owed too, and the next
  # write over the store makes it, under the next number then standing.
  # Decision 412 (RV-13): `copy` always there, nil where nothing was dropped, where it was
  # no key.
  defp copy_told([], retain, _text, _w, _next) do
    assert Map.fetch(retain, :copy) == {:ok, nil}
    {nil, nil}
  end

  defp copy_told(_drops, retain, text, %{owing: true} = w, next) do
    assert owed_told(retain, copy_named(w, next)), inspect(retain)
    {nil, text}
  end

  # Decision 391 (RV-11): a copy past its limit is unknown, its path named, `failed` nil,
  # where it was `failed: :timeout`; it may land, so the walk reads its number as the copy
  # or no file. Since decision 418 one killed before it took a number is `failed:
  # :timeout`, no file named, a copy that lands nowhere. Each is owed, as the runner owes
  # it, so that the next write's copy is checked, its number and its bytes, by
  # `owed_made!/1` (the review of RV-13), where the model forgot it.
  defp copy_told(_drops, %{copy: nil, failed: nil, unknown: copy}, text, w, next)
       when is_binary(copy) do
    assert copy == copy_named(w, next)
    {{next, [text, nil]}, text}
  end

  # Decision 440 (RV-16), the leave for `unknown` absent: always there, nil.
  defp copy_told(_drops, %{copy: nil, failed: :timeout} = retain, text, _w, _next) do
    assert Map.fetch!(retain, :unknown) == nil
    {nil, text}
  end

  defp copy_told(_drops, retain, text, w, next) do
    assert retain.copy == copy_named(w, next)
    {{next, [text]}, nil}
  end

  defp copy_named(w, n), do: "#{w.store}.dropped.#{n}"

  # The copy owed: the directory at its `.tmp` refused it, `failed: :eisdir`, known; or,
  # past its limit, it is unknown (decision 391), or, since decision 418, killed before it
  # took a number, `failed: :timeout`.
  # Decision 440 (RV-16), the leave for `unknown` absent: always there, nil.
  defp owed_told(%{copy: nil, failed: failed} = retain, _copy) when failed in [:eisdir, :timeout],
    do: Map.fetch!(retain, :unknown) == nil

  defp owed_told(%{copy: nil, failed: nil, unknown: copy}, copy), do: true
  defp owed_told(_retain, _copy), do: false

  defp copy_read(nil), do: {:error, :enoent}
  defp copy_read(text), do: {:ok, text}

  # The image a warm fresh start lays over the configuration: the runner walk's, the
  # retained global and the count; the life walk's, the last write as the model restated
  # it (`life_image/2`), with the count the store's text holds, a misfit where a hand edit
  # made it one.
  defp image_for(%{life: false}, kt, k),
    do: %{
      configuration: "plant",
      globals: %{"kt" => {:dint, kt}},
      instances: kept_count(k),
      triggers: %{}
    }

  defp image_for(%{shelf_stored: image}, _kt, k),
    do: %{image | instances: Map.merge(image.instances, kept_count(k))}

  # M6-8's review: the model's start from the image held leaf by leaf to the image restated
  # (decision 277), read through `get/2`, not through the image: each value it holds kept
  # where no drop names it or a path above it, and every other at the configuration's first
  # value, as every path of the walk's that the image does not hold.
  defp life_started!(%{life: false}, _rt, _image, _dropped), do: :ok

  defp life_started!(_w, {rt, config}, image, dropped) do
    fresh = Runtime.start(config)
    drops = Enum.map(dropped, &elem(&1, 0))

    held =
      Enum.map(image.globals, fn {name, {_type, value}} -> {name, value} end) ++
        for {name, %{values: values}} <- image.instances,
            {path, {_type, value}} <- values,
            do: {name <> "." <> path, value}

    for {path, value} <- held do
      life_leaf!(Enum.any?(drops, &life_covers?(&1, path)), path, value, {rt, fresh})
    end

    for path <- @paths,
        not List.keymember?(held, path, 0),
        do: assert(Runtime.get(rt, path) == Runtime.get(fresh, path), path)

    reach(:life_leaf_kept, Enum.any?(held, &String.starts_with?(elem(&1, 0), "s1.gs[")))
  end

  defp life_leaf!(true, path, _value, {rt, fresh}),
    do: assert(Runtime.get(rt, path) == Runtime.get(fresh, path), path)

  defp life_leaf!(false, path, value, {rt, _fresh}),
    do: assert(Runtime.get(rt, path) == {:ok, value}, path)

  # A drop names a path, the paths under it and, `[*]`, the path at every element.
  defp life_covers?(drop, path),
    do:
      path == drop or String.starts_with?(path, drop <> ".") or
        path =~ ~r/\A#{drop |> Regex.escape() |> String.replace("\\[\\*\\]", "\\[\\d+\\]")}\z/

  # M6-7: the count in the store's lines where the program that wrote it retained it, and
  # no line of `k1` where it did not.
  defp stored_count!(nil, text), do: refute(text =~ "\ninstance k1 ")
  defp stored_count!(k, text), do: assert(text =~ "\ninstance k1 keep\nk1.k dint #{k}\n")

  defp kept_count(nil), do: %{}

  defp kept_count(k),
    do: %{"k1" => %{program: "keep", kinds: %{}, values: %{"k" => {:dint, k}}}}

  defp unretained(k, false) when is_integer(k), do: [{"k1.k", :unretained}]
  defp unretained(_k, _keep), do: []

  # M6-6, restated (decision 275): a store's period on a grid from the runner's start, its
  # anchor, which the first round's elapsed time gives; a round that begins at or after a
  # due time not yet taken counted, at most one with no untimed program, the period's own
  # wake or the round due with it coming first, and with untimed programs at most C + 1,
  # the share's slot coming after C ms of rounds (decision 122).
  defp own_wake?(nil, _at), do: false
  defp own_wake?(%{at: last}, at), do: at > last

  defp due_unset(nil), do: nil
  defp due_unset(_period), do: :unset

  defp period_round(%{due: :unset} = w, at, elapsed),
    do: %{w | origin: at - elapsed, due: at - elapsed + w.period}

  defp period_round(%{due: due} = w, at, _elapsed) when is_integer(due) and at >= due do
    w = %{w | late: w.late + 1}
    bound = late_bound(untimed?(w.config), w.overhead)
    assert w.late <= bound, "#{w.late} rounds began after the period due at #{due}"
    w
  end

  defp period_round(w, _at, _elapsed), do: w

  defp late_bound(false, _overhead), do: 1
  defp late_bound(true, overhead), do: max(1, round((100 - overhead) / overhead)) + 1

  defp grid_after(w, at), do: w.origin + w.period * (div(at - w.origin, w.period) + 1)

  # A restart takes up the grid at its next due time after the restart.
  defp period_restarted(%{due: nil} = w), do: w
  defp period_restarted(w), do: %{w | due: grid_after(w, now(w)), late: 0}

  # The writer's write handed on and answered, before a crash, so that the store holds
  # the last period's write the model knows of.
  defp writer_settled(w) do
    {:links, links} = Process.info(w.runner, :links)

    for pid <- links,
        {:dictionary, dictionary} <- [Process.info(pid, :dictionary)],
        dictionary[:"$initial_call"] == {Logex.Runner.Writer, :init, 1},
        _ <- 1..2 do
      :sys.get_state(pid)
      :sys.get_state(w.runner)
    end

    drained(w)
  end

  # What a store write holds of the model's resource: the retained global and the
  # retained count, the only values the walk's programs retain.
  defp restated(rt, keep), do: {Runtime.get!(rt, "kt"), count_kept(keep, rt)}

  # M6-8's review: a changed configuration's write, which may hold no `kt`, is restated by
  # the life walk alone (`life_image/2`), and the model's last write is then the changed
  # one, which only the cold start that follows it reads.
  defp restated_in(%{change: nil} = w, rt), do: restated(rt, w.draws.running.keep)
  defp restated_in(_w, _rt), do: :changed

  # M6-7: the count, where the program running retains it, and nil where an edit took its
  # `retain` away.
  defp count_kept(true, rt), do: Runtime.get!(rt, "k1.k")
  defp count_kept(false, _rt), do: nil

  # The writes at events (decisions 275 and 291): a trip's of the resource as it left it,
  # and a cold restart's of the resource as the restart starts it, before any device is
  # released or read, so whether or not a device then refuses it.
  defp stored_at(%{store: nil} = w, _rt), do: w
  # M6-8: a write while the store's writes fail leaves the last write the store's.
  defp stored_at(%{store_failing: true} = w, _rt), do: %{w | failed_seen: true}

  defp stored_at(w, rt), do: shelved(%{w | stored: restated_in(w, rt), by_period: false}, rt)

  defp cold_stored(:cold, w) do
    reach(:cold_store, w.store != nil)
    # The write holds the cold restart's resource, its trigger's last sample 0; a device
    # that then refuses the restart leaves the trip's, which `refused_store/2` writes back.
    %{stored_at(%{w | g_sample: 0}, Runtime.restart(w.rt, :cold)) | g_sample: w.g_sample}
  end

  defp cold_stored(:warm, w), do: w

  # Decision 317: a cold restart a device refuses writes the store back, after its zeros,
  # with the resource the runner still holds, the trip's; a warm one wrote none.
  defp refused_store(:cold, w) do
    reach(:cold_written_back, w.store != nil)
    stored_at(w, w.rt)
  end

  defp refused_store(:warm, w), do: w

  # A runner started on the configuration, its first round run at once before it returns,
  # and the walk subscribed to every kind of event.
  defp started(w, config) do
    text = store_text(w)
    # RV-11's review: a fresh start reads the forces the file holds, which a fresh start
    # before it that could not read the file did not take.
    w = %{w | forces: on_file(w), file_forces: nil}

    opts =
      [
        configuration: config,
        io: Map.new(w.sims, fn {name, sim} -> {name, {Sim, sim: sim}} end),
        clock: {Lagged, {w.manual, self()}},
        poll: w.poll,
        idle: w.idle,
        overhead: w.overhead,
        forces: w.file,
        retain: w.store,
        retain_period: w.period,
        steps: Walked
      ] ++ start_option(w.start) ++ open_option(w.open) ++ limit_option(w.write_limit)

    reach(:write_limit_given, w.write_limit != nil)
    cut_refused!(w, text, opts)
    unnamed_refused!(w, text, opts)
    named_refused!(w, text, opts)
    scheme_refused!(w, text, opts)
    saved = line_ended!(w, text)
    w = %{w | saved: saved_as(saved, text)}
    cold = cold_cut!(w)
    standing = copies_standing(w)
    late = late_open()
    unreadable = start_unreadable(w)
    warning = life_warning(w, config, saved)
    {:ok, runner} = Runner.start_link(opts)
    reach(:start_forces_unread, unreadable)
    w = unread_started(unreadable, %{w | unread: unread_after(unreadable, w)})

    assert :ets.lookup(@table, {self(), :late}) == []
    reach(:late_open, late)
    :ok = Runner.subscribe(runner, [:overlap, :fault, :trip, :restart, :edit, :ran, :round])
    {rt, stored, image} = fresh_rt(w, config, text)

    w =
      Map.merge(w, %{
        runner: runner,
        config: config,
        rt: rt,
        stored: stored,
        due: due_unset(w.period),
        late: 0,
        edit: nil,
        expect: [],
        status: :running,
        trip: nil,
        rounds: 0,
        logical: 0,
        last: nil,
        first: true,
        floor: nil,
        round: nil,
        outputs: nil,
        written: %{},
        zeroed: %{},
        logic: logic_values(config, rt),
        longest: longest(%{}, config),
        subscribed: false,
        down: MapSet.new(),
        hung: %{},
        start: nil,
        g_sample: sample_of(image),
        share: %{used: 0, open: false, queued: false}
      })

    w = shelved_at_start(image, w, rt)
    life_drops!(w)
    w = life_warned!(warning, w)
    w = copied_at(w, saved, standing, cold)
    # The first round's record came before the subscription: it ends with no event, and
    # where a fresh start reads forces that make a major fault, as M5-12's element can
    # (`pa` and `pd` forced), it trips, the runner's status naming the reason.
    w = consumed(w)
    w = first_round(Runner.status(w.runner).trip, w)
    reach(:store_tripped_at_start, text != nil and w.status == :tripped)
    life_store!(w)
    checked(%{w | subscribed: true})
  end

  # A start from the configuration alone writes the store at once where there is one; a
  # start from an image writes none. Its trigger's last sample the image's, 0 otherwise.
  defp shelved_at_start(nil, w, rt), do: shelved(w, rt)
  defp shelved_at_start(_image, w, _rt), do: w

  defp sample_of(%{triggers: %{"g" => sample}}), do: sample
  defp sample_of(_image), do: 0

  # Decisions 305 and 313, restated: a retained trigger's last sample kept warm, 0 cold.
  defp restart_sample(:warm, sample), do: sample
  defp restart_sample(:cold, _sample), do: 0

  defp first_round(nil, w), do: round_ended(w, w.round.outputs)

  defp first_round(reason, %{round: round} = w) do
    expected = round.trip || ended_trip(round.steps, w, round)
    assert reason == expected, "tripped #{inspect(reason)}, the rules give #{inspect(expected)}"
    reach(:trip, true)
    reach(trip_kind(reason), true)
    reach(:rise_kept_by_trip, round.g_rise and w.g_sample == 0)
    w = all_steps(round.steps, w, round.took)
    tripped(%{w | rt: round.rt, round: nil, fault: nil}, reason)
  end

  # Now and then the first device opened is late, by more than an idle watchdog of 60 or
  # 80 ms and a poll period would cover, and since decision 398 (RV-11) by more than the
  # walk's own 400 or 500 and a poll period, which limited every device call before it,
  # and by less than the opening limit, `open:`, 2000 ms where the walk gives it and
  # 5000 unless set: a loaded machine, or a drive slow to connect, which must trip
  # nothing, the runner waiting for an open in real time within the device's own limit.
  defp late_open do
    late = :rand.uniform(6) == 1
    marked(late)
  end

  defp marked(true), do: :ets.insert(@table, {{self(), :late}, 700})
  defp marked(false), do: false

  defp ended(w) do
    w = settled(w)
    before = writes(w)
    :ok = Runner.stop(w.runner)
    w = drained(w)
    stopped!(w, before)
    w
  end

  # Every output written 0 once by a runner stopped or gone while it ran, nothing by one
  # that had tripped but, since decision 286, the 0 once more on a device whose trip's 0
  # may not have been taken, and every device that was up closed.
  defp stopped!(w, before) do
    for {name, sim} <- w.sims, not MapSet.member?(w.down, name) do
      assert Sim.closed?(sim)
      after_ = Sim.writes(sim)
      zeros = Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)
      zeroed!(stop_kind(w, name), before[name], after_, zeros)
    end
  end

  # Decision 286, restated: a tripped runner's device whose 0 the walk made fail and whose
  # poll has not been seen to write it again (the model's `maybe` and `retry_once`) is
  # tried once more as it closes. Its last write before the stop not the 0, the trip's 0
  # was not taken and the close writes it; its last write the 0, it may have been taken,
  # by the trip or by its own latch, or not, the outputs having been 0 already.
  # Right after a refused restart whose 0 the walk made fail, with no time passed and so no
  # poll, the 0 was certainly not taken, and the close writes it.
  defp stop_kind(w, name), do: stop_kind(w, name, now(w))

  defp stop_kind(
         %{status: :tripped, maybe: name, retry_once: name, zero_refused: true, tripped_at: at},
         name,
         at
       ),
       do: :unzeroed

  defp stop_kind(%{status: :tripped, maybe: name, retry_once: name}, name, _now), do: :unknown
  defp stop_kind(w, _name, _now), do: w.status

  defp zeroed!(:running, before, after_, zeros),
    do: assert(Enum.drop(after_, length(before)) == [zeros])

  defp zeroed!(:tripped, before, after_, _zeros), do: assert(after_ == before)

  defp zeroed!(:unzeroed, before, after_, zeros),
    do: last_zero!(false, Enum.drop(after_, length(before)), zeros)

  defp zeroed!(:unknown, before, after_, zeros),
    do: last_zero!(List.last(before) == zeros, Enum.drop(after_, length(before)), zeros)

  defp last_zero!(false, added, zeros) do
    assert added == [zeros], "the close did not try the 0 once more"
    reach(:zero_at_stop, true)
  end

  defp last_zero!(true, added, zeros), do: assert(added in [[], [zeros]])

  defp writes(w), do: Map.new(w.sims, fn {name, sim} -> {name, Sim.writes(sim)} end)

  # ---- the steps -------------------------------------------------------------------------

  # A step: a tripped runner restarted, more often than not soon; otherwise a wait, a
  # press, forcing, an edit's step, a fault, a host's mistake or a crash.
  # M6-8: the life walk's steps, one in ten, by the walk's own stream.
  defp step(%{life: true} = w), do: life_stepped(life(10), %{w | doing: nil})
  defp step(w), do: stepped(%{w | doing: nil})

  defp stepped(%{status: :tripped} = w) do
    case :rand.uniform(10) do
      n when n <= 4 -> restart(w)
      n -> running_step(n, w)
    end
  end

  defp stepped(w), do: running_step(:rand.uniform(12), w)

  defp running_step(n, w) when n <= 3, do: wait(w, :rand.uniform(26) - 1)
  defp running_step(n, w) when n <= 5, do: press(w)
  defp running_step(6, w), do: forcing(Process.get(:stale_mode), w)
  defp running_step(n, w) when n in [7, 11], do: editing(w)
  defp running_step(8, %{status: :running} = w), do: inject(w)
  defp running_step(8, %{status: :tripped} = w), do: killed_tripped(w)
  defp running_step(9, w), do: mistaken(w)
  defp running_step(10, %{file: file, crashed: false} = w) when file != nil, do: crashed(w)
  defp running_step(_n, w), do: wait(w, :rand.uniform(6))

  defp wait(w, ms) do
    target = now(w) + ms
    :ok = Manual.advance(w.manual, ms)
    checked(missed(consumed(w), target))
  end

  # A press, now and then of a trigger that is forced, whose device's change the runner
  # reads as the force and makes no round of (decision 117).
  defp press(w) do
    forced = for name <- triggers(w.config), Map.has_key?(w.forces, name), do: name

    name =
      pick(
        forced ++
          forced ++ forced ++ triggers(w.config) ++ ["pd", "pd"] ++ Enum.sort(Map.keys(@inputs))
      )

    {device, address, type} = @inputs[name]
    reach(:forced_trigger_pressed, name in forced)
    reach(:element_pressed, String.contains?(name, "["))
    reach(:real_pressed, type == :real)
    reach(:word_pressed, type == :word)
    set(w, name, device, address, value(type))
  end

  defp set(w, name, device, address, value) do
    :ok = Sim.set(w.sims[device], address, value)
    checked(consumed(timed_value(%{w | doing: :report}, name, value)))
  end

  defp timed_value(w, name, value) do
    now = Manual.now_ms(w.manual)
    %{w | timeline: Map.update!(w.timeline, name, &[{now, value} | &1])}
  end

  defp value(:bool), do: pick([0, 1])
  defp value(:dint), do: pick([0, 0, 3, 7, -4, -4])
  defp value(:int), do: pick([0, 2, 3, 5, -1])
  defp value(:real), do: pick([0.0, 2.5, -1.25, 37.5])
  defp value(:word), do: pick([0, 8, 65_535, 3])

  # ---- forcing ---------------------------------------------------------------------------

  # The check's own test forces nothing, a force being read exactly.
  defp forcing(nil, w), do: forcing(w)
  defp forcing(true, w), do: wait(w, 1)

  defp forcing(%{file: nil} = w) do
    {name, _} = pick(Enum.sort(@inputs))

    raises(
      "the runner keeps no forces file, so a force would not survive a crash: start it " <>
        "with forces: a path",
      fn -> Runner.force(w.runner, name, 1) end
    )

    reach(:no_forces_file, true)
    checked(w)
  end

  defp forcing(w) do
    w = %{settled(w) | doing: :force}
    together(paired(4), forcing_drawn(:rand.uniform(6), w))
  end

  # RV-16's review, decision 437 restated: two to four forces asked together, each sent
  # before the one before it is answered, so that those after the first come while a
  # write is out and wait their turn behind it: they are written in the order asked, each
  # built on the set the one before it left, the last asked the last written, the first
  # point asked again last holding its second value. Plain inputs only, no trigger and
  # no array, so that no round runs meanwhile; drawn by a stream of their own, so that no
  # other draw moves. Decision 465 (RV-18) restated: every one sent while the runner is
  # held, so that each after the first is in its mailbox before the first's write ends,
  # and those are joined into one write, two writes for them all, each counted as the
  # process the runner makes for it (`:procs` traced on the runner alone), every caller
  # answered `:ok`.
  defp together(1, w) do
    w = settled(w)
    plain = Enum.sort(Map.keys(@inputs)) -- (["pt[0]", "pt[1]", "pt[2]"] ++ triggers(w.config))
    [{first, _value} | _] = drawn = for _ <- 1..paired(3), do: paired_force(plain)
    asked = drawn ++ [paired_force([first])]
    :ok = :sys.suspend(w.runner)
    requests = for {name, value} <- asked, do: send_force(w.runner, name, value)
    :erlang.trace(w.runner, true, [:procs])
    :ok = :sys.resume(w.runner)

    for(
      request <- requests,
      do: assert(:gen_server.wait_response(request, 60_000) == {:reply, :ok})
    )

    :erlang.trace(w.runner, false, [:procs])
    assert writes_made(w.runner) == 2
    reach(:forces_together, true)
    forced(%{w | forces: Enum.into(asked, w.forces)})
  end

  defp together(_n, w), do: w

  # The processes the traced runner made, each a write of the forces file: no round runs
  # in the together step, so none is the store's (decision 465's count).
  defp writes_made(runner) do
    receive do
      {:trace, ^runner, :spawn, _pid, _mfa} -> 1 + writes_made(runner)
      {:trace, ^runner, _event, _pid, _detail} -> writes_made(runner)
    after
      0 -> 0
    end
  end

  defp send_force(runner, name, value),
    do: :gen_server.send_request(runner, {:force, name, value})

  defp paired_force(names) do
    name = paired_pick(names)
    {_device, _address, type} = @inputs[name]
    {name, paired_pick(paired_values(type))}
  end

  defp paired_pick(list), do: Enum.at(list, paired(length(list)) - 1)

  defp paired_values(:bool), do: [0, 1]
  defp paired_values(:dint), do: [0, 3, 7, -4]
  defp paired_values(:real), do: [0.0, 2.5, -1.25, 37.5]
  defp paired_values(:word), do: [0, 8, 65_535, 3]

  # RV-16's review: the stream of the forces asked together, seeded by each walk from its
  # seed, so that every other draw of every walk is as it was before it.
  defp paired(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_together))
    Process.put(:rw_together, stream)
    drawn
  end

  defp forcing_drawn(n, w) when n <= 3 do
    name =
      pick(triggers(w.config) ++ triggers(w.config) ++ ["pt[1]"] ++ Enum.sort(Map.keys(@inputs)))

    {_device, _address, type} = @inputs[name]
    value = forced_value(w, name, type)
    kick = kicks?(w, name, value)
    began = w.begun
    forces = force_drawn(w, name, value)
    reach(:force, true)
    reach(:forced_trigger, kick == 1)
    reach(:element_forced, String.contains?(name, "["))
    reach(:real_forced, type == :real)

    # A force that changes what a trigger reads makes its round at once, before it returns,
    # and one that does not makes none (decisions 120 and 138).
    w = drained(%{w | forces: Map.merge(w.forces, forces)})
    assert w.begun - began == kick
    forced(w)
  end

  defp forcing_drawn(n, w) when n <= 5 do
    name =
      pick(
        Enum.sort(Map.keys(w.forces)) ++
          [pick(Enum.sort(Map.keys(@inputs)))] ++ whole_unforced(w.forces)
      )

    forced(%{w | forces: Map.drop(w.forces, unforce_drawn(w, name))})
  end

  defp forcing_drawn(6, w) do
    assert Runner.unforce_all(w.runner) == :ok
    reach(:unforce_all, map_size(w.forces) > 0)
    forced(%{w | forces: %{}, unforcing: w.forces})
  end

  # A trigger forced, half the time to the other value than it reads, so that the force
  # makes its round (M5-15's review); any other point to a value drawn.
  defp forced_value(%{status: :running} = w, name, :bool) do
    reads = Map.get_lazy(w.forces, name, fn -> Runtime.get!(w.rt, name) end)
    flipped(name in triggers(w.config) and :rand.uniform(2) == 1, reads)
  end

  defp forced_value(_w, _name, type), do: value(type)

  defp flipped(true, reads), do: 1 - reads
  defp flipped(false, _reads), do: value(:bool)

  # Decision 241: `pt[1]` drawn, the array `pt` is forced whole, each element to the value
  # drawn, as a list of its shape, and unforced whole, every element, so that the draws'
  # stream is the one an element's force drew; no element is a trigger.
  defp force_drawn(w, "pt[1]", value) do
    assert Runner.force(w.runner, "pt", [value, value, value]) == :ok
    reach(:array_forced, true)
    Map.new(["pt[0]", "pt[1]", "pt[2]"], &{&1, value})
  end

  defp force_drawn(w, name, value) do
    assert Runner.force(w.runner, name, value) == :ok
    %{name => value}
  end

  # M5-15's review: an array forced, now and then whole, is unforced whole twice as often.
  defp whole_unforced(%{"pt[1]" => _} = forces), do: List.duplicate("pt[1]", map_size(forces) + 1)
  defp whole_unforced(_forces), do: []

  defp unforce_drawn(w, "pt[1]") do
    assert Runner.unforce(w.runner, "pt") == :ok
    reach(:array_unforced, Enum.any?(["pt[0]", "pt[1]", "pt[2]"], &Map.has_key?(w.forces, &1)))
    reach(:unforce, Map.has_key?(w.forces, "pt[1]"))
    ["pt[0]", "pt[1]", "pt[2]"]
  end

  defp unforce_drawn(w, name) do
    assert Runner.unforce(w.runner, name) == :ok
    reach(:unforce, Map.has_key?(w.forces, name))
    [name]
  end

  defp kicks?(%{status: :running} = w, name, value) do
    reads = Map.get_lazy(w.forces, name, fn -> Runtime.get!(w.rt, name) end)
    kicked(name in triggers(w.config) and value != reads)
  end

  defp kicks?(_tripped, _name, _value), do: 0

  defp kicked(true), do: 1
  defp kicked(false), do: 0

  # The forces file holds every force, one a line, in name order (decision 140).
  defp forced(w) do
    text = for {name, value} <- Enum.sort(w.forces), into: "", do: "#{name} #{value}\n"
    assert File.read!(w.file) == text
    checked(%{consumed(w) | unforcing: %{}, unread: nil, file_forces: nil})
  end

  # ---- an online edit --------------------------------------------------------------------

  defp editing(%{edit: nil} = w) do
    case :rand.uniform(4) do
      1 -> held_none(w)
      _ -> accept(w)
    end
  end

  defp editing(w) do
    case :rand.uniform(5) do
      1 -> accept(w)
      n when n <= 3 -> edit_step(w, pick(refused(ConfigEdit.stage(w.edit))))
      _ -> edit_step(w, onward(ConfigEdit.stage(w.edit)))
    end
  end

  # The steps a stage refuses, each the host's mistake in Logex.Configuration.Edit's words.
  defp refused(:testing), do: [:test, :cancel]
  defp refused(_accepted_or_untested), do: [:untest, :assemble]

  defp onward(:accepted), do: pick([:test, :test, :cancel])
  defp onward(:testing), do: pick([:untest, :assemble])
  defp onward(:untested), do: pick([:test, :cancel])

  defp held_none(w) do
    step = pick([:test, :untest, :assemble, :cancel])

    raises(
      "the runner holds no edit: #{step}/1 is a step of the edit accept/2 accepts",
      fn -> apply(Runner, step, [w.runner]) end
    )

    reach(:no_edit_held, true)
    checked(w)
  end

  # The step's time on the runner's clock, the time since the last round began, 0 while
  # tripped (decision 139).
  defp step_time(%{status: :running} = w), do: Manual.now_ms(w.manual) - w.last.at
  defp step_time(_tripped), do: 0

  defp accept(w) do
    w = settled(w)
    draw = candidate(w.draws.running)
    candidate = configured(draw, w.programs)
    accepted(ConfigEdit.accept(w.rt, candidate, step_time(w)), {draw, candidate}, w)
  end

  defp accepted({:ok, edit, forecast}, {draw, candidate}, w) do
    assert Runner.accept(w.runner, candidate) == {:ok, forecast}
    reach(:accept, true)

    # M6-7, restated from the two draws: `keep`'s count reported where its `retain` comes
    # or goes, with the value the resource holds, which the switch writes nothing for.
    assert for({kind, "k1.k", value} <- forecast, do: {kind, value}) ==
             requalified_count(w.draws.running.keep, draw.keep, Runtime.get!(w.rt, "k1.k"))

    reach(:keep_requalified, w.draws.running.keep != draw.keep)
    w = %{w | edit: edit, expect: [{:edit, :accept, forecast}]}
    w = put_in(w.draws.original, w.draws.running)
    checked(consumed(put_in(w.draws.candidate, draw)))
  end

  defp accepted({:error, diagnostics}, {_draw, candidate}, w) do
    assert Runner.accept(w.runner, candidate) == {:error, diagnostics}
    reach(:accept_refused, true)
    checked(consumed(w))
  end

  defp requalified_count(same, same, _k), do: []
  defp requalified_count(false, true, k), do: [{:retain_added, k}]
  defp requalified_count(true, false, k), do: [{:retain_removed, k}]

  defp edit_step(w, step) do
    w = settled(w)
    expected = model_step(w, step)
    reply = reply(fn -> apply(Runner, step, [w.runner]) end)
    edited(w, step, expected, reply)
  end

  defp model_step(w, step) when step in [:test, :untest] do
    apply(ConfigEdit, step, [w.edit, w.rt, step_time(w)])
  rescue
    error in ArgumentError -> {:raise, error.message}
  end

  defp model_step(w, step) do
    apply(ConfigEdit, step, [w.edit, w.rt])
  rescue
    error in ArgumentError -> {:raise, error.message}
  end

  defp reply(call) do
    call.()
  rescue
    error in ArgumentError -> {:raise, error.message}
  end

  defp edited(w, step, {:raise, message}, reply) do
    assert reply == {:raise, message}
    reach(:"#{step}_refused", true)
    checked(w)
  end

  defp edited(w, step, {edit, rt, report}, reply) when step in [:test, :untest] do
    assert reply == {:ok, report}
    reach(step, true)

    reach(
      :next_due_from_step,
      step_time(w) > 0 and Enum.any?(report, &match?({:next_due, _, _}, &1))
    )

    reach(:step_tripped, w.status == :tripped)
    config = ConfigEdit.running(edit)
    running = stepped_to(step == :test, w.draws)
    w = %{w | edit: edit, rt: rt, expect: [{:edit, step, report}]}

    w = step_stored(reconfigured(put_in(w.draws.running, running), config))
    crash_under_test(checked(consumed(w)), step)
  end

  defp edited(w, step, {config, rt, report}, reply) do
    assert reply == {:ok, report}
    reach(step, true)
    running = stepped_to(step == :assemble, w.draws)
    changes? = {step, stage_of(w.edit)} != {:cancel, :accepted}
    w = %{w | edit: nil, rt: rt, expect: [{:edit, step, report}]}
    w = reconfigured(put_in(w.draws.running, running), config)
    checked(consumed(stored_step(changes?, w)))
  end

  # Decision 705, restated: a step that changes the resource, taken while tripped, writes
  # the store of the resource as it leaves it; a cancel from the accept changes nothing.
  defp stored_step(true, w), do: step_stored(w)
  defp stored_step(false, w), do: w

  defp step_stored(%{status: :tripped} = w) do
    reach(:step_stored, w.store != nil)
    stored_at(w, w.rt)
  end

  defp step_stored(w), do: w

  defp stage_of(nil), do: nil
  defp stage_of(edit), do: ConfigEdit.stage(edit)

  defp stepped_to(true, %{candidate: candidate}), do: candidate
  defp stepped_to(false, %{original: original}), do: original

  # M6-7's review: a test that gives `keep`'s count `retain` or takes it away, in a walk
  # with a store, is followed one time in two, by the walk's own stream, by a period's
  # wait and a crash, once a walk beside the crash drawn among the steps, and the fresh
  # start is on the original configuration, so that decision 277's matching meets a store
  # the candidate wrote, a count kept that the original does not retain among it
  # (`:store_unretained`). The crash drawn among the steps, once a walk and most often
  # within its first steps, came before any edit's test in nearly every walk with a store.
  defp crash_under_test(
         %{draws: %{candidate: %{keep: candidate}, original: %{keep: original}}} = w,
         :test
       )
       when candidate != original,
       do: crash_drawn(own(2), w)

  defp crash_under_test(w, _step), do: w

  defp crash_drawn(1, %{file: file, crashed_under_test: false} = w) when file != nil,
    do: crashed(wait(%{w | crashed_under_test: true}, w.period + w.draws.running.fast), 1)

  defp crash_drawn(_draw, w), do: w

  # After a step the rounds read the configuration the resource runs, and the next is
  # planned again from the last, never before the step (decisions 129 and 139).
  defp reconfigured(%{status: :running} = w, config) do
    reach(:untimed_added, untimed?(config) and not untimed?(w.config))
    reach(:untimed_taken, untimed?(w.config) and not untimed?(config))

    %{
      w
      | config: config,
        longest: longest(w.longest, config),
        floor: now(w),
        late: 0,
        share: recounted(untimed?(config) == untimed?(w.config), w.share)
    }
  end

  defp reconfigured(w, config),
    do: %{
      w
      | config: config,
        longest: longest(w.longest, config),
        share: recounted(untimed?(config) == untimed?(w.config), w.share)
    }

  # Decision 396 (RV-11's review), restated: a step that adds the first untimed program or
  # takes away the last begins the share's count again, and since decision 442 (RV-16)
  # closes a slot left open.
  defp recounted(true, share), do: share
  defp recounted(false, _share), do: %{used: 0, open: false, queued: false}

  defp now(w), do: Manual.now_ms(w.manual)

  # ---- a host's mistakes -----------------------------------------------------------------

  defp mistaken(w) do
    w = settled(w)
    mistaken_drawn(:rand.uniform(4), w)
  end

  defp mistaken_drawn(2, w) do
    {name, value, message} =
      pick([
        {"qa", 1, "`qa` is an output point, at `panel.q.0`: only an input point is forced"},
        {"pa", 2, "`pa` is a bool, forced to 0 or 1, got: 2"}
      ])

    raises(misforced(w.file, message), fn -> Runner.force(w.runner, name, value) end)
    reach(:misforced, w.file != nil)
    checked(w)
  end

  defp mistaken_drawn(3, w) do
    path = pick(["nothing", "c1.nothing", "zz"])
    {:error, reason} = Runtime.get(w.rt, path)
    raises(reason, fn -> Runner.get!(w.runner, path) end)
    reach(:get_mistake, true)
    checked(w)
  end

  defp mistaken_drawn(_restart, w), do: restarted_running(w)

  # A runner with no forces file takes no force at all, which it says first.
  defp misforced(nil, _message),
    do:
      "the runner keeps no forces file, so a force would not survive a crash: start it " <>
        "with forces: a path"

  defp misforced(_file, message), do: message

  defp restarted_running(%{status: :running} = w) do
    raises("the runner is running: restart/2 starts a runner again once it has tripped", fn ->
      Runner.restart(w.runner, :cold)
    end)

    reach(:restart_running, true)
    checked(w)
  end

  defp restarted_running(w), do: restart(w)

  defp raises(message, fun), do: assert_raise(ArgumentError, message, fun)

  # ---- a restart -------------------------------------------------------------------------

  # A tripped runner restarted, :cold or :warm (decision 113): every device read once, in
  # device-name order, as a start reads them (decision 142), each that went down opened
  # again, one now and then refusing to open, or one up giving a read that fails, which
  # leaves the runner tripped with its first reason, every device that answers written 0
  # once more (decision 136). The device's own reason is the restart's, whatever it is.
  defp restart(w) do
    mode = pick([:cold, :warm])
    w = cold_stored(mode, w)
    down = Enum.sort(MapSet.to_list(w.down))
    up = for name <- Enum.sort(Map.keys(w.sims)), Enum.all?(down, &(&1 > name)), do: name

    refusal =
      case {down != [] and :rand.uniform(3) == 1, up != [] and :rand.uniform(4) == 1} do
        {true, _} ->
          {:init, hd(down), pick([:refused, :unplugged, {:no_route, :rand.uniform(9)}])}

        {false, true} ->
          {:read, pick(up), pick(read_hows())}

        {false, false} ->
          nil
      end

    restart(refusal, mode, w)
  end

  defp restart(nil, mode, w) do
    w = period_restarted(w)
    unreadable = restart_unreadable(w)
    late = late_reread(w)
    waits = restart_waits(unreadable, w)
    w = restart_cut(restart_cuts(waits, unreadable, w), w)
    w = restarted(waits, mode, w)
    reach(:late_reread, late)
    reach(:restart_forces_unread, unreadable)
    w = restart_took(unreadable, w.unread, %{w | unread: unread_after(unreadable, w)})
    reach(:"restart_#{mode}", true)

    # Its first round ran before it returned.
    w = drained(w)
    reach(:second_restart_refused_by_trip, waits and w.status == :tripped)
    assert w.round == nil and (w.first == false or w.status == :tripped)
    cut_known(checked(consumed(w)))
  end

  defp restart({callback, device, how}, mode, w) do
    before = writes(w)
    Sim.fail(w.sims[device], callback, refusal_how(callback, how))

    # Now and then a device up does not take the refusal's 0 (decision 262), which its
    # next poll writes again.
    unzero =
      pick([nil, nil | Enum.reject(Enum.sort(Map.keys(w.sims)), &MapSet.member?(w.down, &1))])

    zero_fails(unzero, w)

    assert Runner.restart(w.runner, mode) ==
             {:error, {:io_init, device, refusal_cause(callback, device, how)}}

    reach(:"restart_#{callback}_refused", true)
    w = refused_store(mode, consumed(w))

    for {name, sim} <- w.sims, not MapSet.member?(w.down, name) do
      zeros = Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)

      assert Enum.drop(Sim.writes(sim), length(before[name])) ==
               written_again(name == unzero, zeros)
    end

    # Every device up released and written its 0 again, which each takes but the one drawn,
    # so that status/1 names the devices down and that one, until its poll's 0 is taken
    # (decision 262). The restart read the file before it released anything, and took
    # what it holds (decision 127), and since decision 445 read none of it while it was
    # named, keeping the runner's set and the file named.
    checked(%{
      refused_read(w)
      | zeroed: %{},
        unzeroed: w.down,
        maybe: unzero,
        sure: true,
        retry_once: unzero,
        zero_refused: true,
        tripped_at: now(w)
    })
  end

  # Decision 468 (RV-18), restated since RV-18's review: one restart in three that reads
  # the forces file, by a stream of its own seeded by each walk (`:rw_restart_wait`), so
  # that no other draw moves, is asked behind a force of a plain input, both sent while
  # the runner is held so that the restart comes while the force's write is out: the
  # restart waits for the write, its caller answered first, and reads the file as the
  # write left it, the force in the runner's set, the file named unread no more where it
  # was; where the restart read the file while the write was out it was answered first.
  defp restart_waits(false, %{file: file}) when is_binary(file), do: restart_wait_drawn(3) == 1
  defp restart_waits(_unreadable, _w), do: false

  defp restarted(false, mode, w) do
    assert Runner.restart(w.runner, mode) == :ok
    w
  end

  defp restarted(true, mode, w) do
    plain = Enum.sort(Map.keys(@inputs)) -- (["pt[0]", "pt[1]", "pt[2]"] ++ triggers(w.config))
    name = Enum.at(plain, restart_wait_drawn(length(plain)) - 1)
    {_device, _address, type} = @inputs[name]
    values = paired_values(type)
    value = Enum.at(values, restart_wait_drawn(length(values)) - 1)
    :ok = :sys.suspend(w.runner)
    force = send_force(w.runner, name, value)
    restart = :gen_server.send_request(w.runner, {:restart, mode})
    status = :gen_server.send_request(w.runner, :status)
    again = :gen_server.send_request(w.runner, {:restart, mode})
    :ok = :sys.resume(w.runner)
    forces = Map.put(w.forces, name, value)

    # Decision 500 (RV-19), restated: the wait off the runner's path, so that status/1,
    # asked after the restart, is answered while it waits, ahead of the write's answer in
    # the runner's mailbox: the line tripped, the force on its way in `forcing`; where the
    # runner waited inside the restart and answered it only once the restart was made.
    assert {:reply, %{status: :tripped, forcing: ^forces, forces: before}} =
             :gen_server.wait_response(status, 60_000)

    assert before == w.forces
    assert :gen_server.wait_response(restart, 60_000) == {:reply, :ok}

    # RV-19's review (finding 1), restated: a second restart asked during the wait is
    # taken once the first is made and is refused in decision 133's words, the line
    # running, or tripped again by the first's own first round, a trip it was asked before
    # (decision 354), where it was made and cleared that trip.
    assert :gen_server.wait_response(again, 60_000) ==
             {:reply,
              {:raise,
               %ArgumentError{
                 message:
                   "the runner is running: restart/2 starts a runner again once it has tripped"
               }}}

    reach(:second_restart_refused, true)
    assert :gen_server.wait_response(force, 0) == {:reply, :ok}
    reach(:restart_waited_write, true)
    text = for {forced, at} <- Enum.sort(forces), into: "", do: "#{forced} #{at}\n"
    assert File.read!(w.file) == text
    %{w | forces: forces, file_forces: nil, unread: nil}
  end

  defp restart_wait_drawn(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_restart_wait))
    Process.put(:rw_restart_wait, stream)
    drawn
  end

  # Decision 502 (RV-19), restated: one restart in three that reads the forces file and
  # waits for no write, by a stream of its own seeded by each walk (`:rw_restart_cut`), so
  # that no other draw moves, comes after a force of a plain input whose write the walk
  # cuts at its limit: the VM's file server held, so that the write waits in its rename,
  # the limit's own message sent to the runner cuts it, the force answered `{:error,
  # {:forces, :timeout}}`, not taken, and its set named unknown; the file server let go,
  # the cut write's rename lands, the file holding the force. The restart reads the file
  # as it stands, the force in the runner's set, and names the set unknown still, the
  # write having been able to land after its read, where it named it no more; a later
  # write that lands, the same force asked again once the restart is answered, knows it.
  defp restart_cuts(false, false, %{file: file, unread: nil}) when is_binary(file),
    do: restart_cut_drawn(3) == 1

  defp restart_cuts(_waits, _unreadable, _w), do: false

  defp restart_cut(false, w), do: w

  # Decision 600 (RV-34), restated: one cut restart in two, by the same stream, cuts a
  # second force's write after the first, its own force drawn so: every write goes through
  # the one `.tmp`, so the second's delete of the first's waits in the held server, where
  # it is cut; once the server is let go the first's rename lands and the second's delete
  # finds nothing, so the file holds the first's set, and status/1 names both sets, newest
  # first and each once, through the restart, where it named the newest alone and so not
  # the set the file then held; the later write that knows them asks the second's force
  # again.
  defp restart_cut(true, w) do
    plain = Enum.sort(Map.keys(@inputs)) -- (["pt[0]", "pt[1]", "pt[2]"] ++ triggers(w.config))
    cuts = for _cut <- 1..restart_cut_drawn(2), do: cut_drawn(plain)
    # No `.tmp` left standing, whose delete would wait in the held server ahead of the
    # write's rename.
    File.rm(w.file <> ".tmp")
    server = Process.whereis(:file_server_2)
    :ok = :sys.suspend(server)

    try do
      cuts
      |> Enum.zip([:rename, :delete])
      |> Enum.each(fn {{name, value}, waits} -> cut_force!(w, server, {name, value}, waits) end)
    after
      :sys.resume(server)
    end

    sets = for {name, value} <- cuts, do: Map.put(w.forces, name, value)
    held = hd(sets)
    text = for {forced, at} <- Enum.sort(held), into: "", do: "#{forced} #{at}\n"
    assert File.read!(w.file) == text
    unknown = Enum.uniq(Enum.reverse(sets))
    assert %{forces: forces, forces_unknown: ^unknown} = Runner.status(w.runner)
    assert forces == w.forces
    reach(:restart_after_cut_write, true)
    reach(:two_writes_cut, length(cuts) == 2)
    %{w | file_forces: held, forces_unknown: unknown, cut_force: List.last(cuts)}
  end

  defp cut_drawn(plain) do
    name = Enum.at(plain, restart_cut_drawn(length(plain)) - 1)
    {_device, _address, type} = @inputs[name]
    values = paired_values(type)
    {name, Enum.at(values, restart_cut_drawn(length(values)) - 1)}
  end

  # A force whose write waits in the held file server's mailbox, in its rename or its
  # delete of the `.tmp` (`waits`), cut there by its limit's own message: `{:error,
  # {:forces, :timeout}}`, not taken.
  defp cut_force!(w, server, {name, value}, waits) do
    force = send_force(w.runner, name, value)
    %{writing: %{write: {writer, ref}}} = :sys.get_state(w.runner)
    rename_waiting(server, {writer, waits}, System.monotonic_time(:millisecond) + 5000)
    send(w.runner, {Logex.Runner.Writer, :forces_late, ref})
    assert :gen_server.wait_response(force, 5000) == {:reply, {:error, {:forces, :timeout}}}
  end

  defp restart_cut_drawn(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_restart_cut))
    Process.put(:rw_restart_cut, stream)
    drawn
  end

  # The cut write's rename, or since decision 600 its delete, waiting in the held file
  # server's mailbox, once it does, within the walk's own limit of real time.
  defp rename_waiting(server, writer, until) do
    {:messages, messages} = Process.info(server, :messages)
    rename_found(Enum.any?(messages, &rename_of?(&1, writer)), server, writer, until)
  end

  defp rename_of?({:"$gen_call", {pid, _tag}, request}, {writer, waits}) when pid == writer,
    do: elem(request, 0) == waits

  defp rename_of?(_message, _writer), do: false

  defp rename_found(true, _server, _writer, _until), do: :ok

  defp rename_found(false, server, writer, until) do
    assert System.monotonic_time(:millisecond) < until, "the force's write made no rename"
    Process.sleep(1)
    rename_waiting(server, writer, until)
  end

  # The set the cut write held named unknown through the restart (checked/1), and known
  # once a later write lands: the same force asked again.
  defp cut_known(%{cut_force: nil} = w), do: w

  defp cut_known(%{cut_force: {name, value}} = w) do
    assert Runner.force(w.runner, name, value) == :ok
    reach(:cut_known_by_later_write, true)
    forced(%{w | forces: Map.put(w.forces, name, value), forces_unknown: [], cut_force: nil})
  end

  # Decision 439 (RV-16), restated: every device a restart reads again is limited by its
  # own opening limit, `open:`, 2000 ms where the walk gives it and 5000 unless set, the
  # heartbeat by the idle watchdog and a poll period as before: now and then, by the
  # walk's own time, the first device up and not hung is read again 700 ms late in real
  # time, its sim held meanwhile and let go by a process of the walk's, past the walk's
  # idle watchdog and a poll period and within its opening limit, which must refuse
  # nothing. Its release, which reaches no adapter, is answered at once.
  defp late_reread(%{logical: now} = w) when rem(now, 4) == 1,
    do: reread_late(Enum.reject(Enum.sort(Map.keys(w.sims)), &held_back?(&1, w)), w)

  defp late_reread(_w), do: false

  defp held_back?(name, w), do: MapSet.member?(w.down, name) or Map.has_key?(w.hung, name)

  defp reread_late([name | _up], w) do
    sim = w.sims[name]
    :sys.suspend(sim)

    spawn(fn ->
      Process.sleep(700)
      :sys.resume(sim)
    end)

    true
  end

  defp reread_late([], _w), do: false

  defp zero_fails(nil, _w), do: :ok
  defp zero_fails(name, w), do: Sim.fail(w.sims[name], :write, {:error, :eio})

  defp written_again(true, _zeros), do: []
  defp written_again(false, zeros), do: [zeros]

  defp refusal_how(:init, reason), do: {:error, reason}
  defp refusal_how(:read, how), do: how

  defp refusal_cause(:init, _device, reason), do: reason
  defp refusal_cause(:read, device, how), do: cause(device, :read, how)

  # ---- a crash and a fresh start ---------------------------------------------------------

  # The runner killed, as a machine that loses it: each device it had writes every output
  # 0 once, where it had not, and closes (decision 115); and a runner started again from
  # the same forces file comes back with every force (decision 127).
  defp crashed(w), do: crashed(w, own(2))

  defp crashed(w, draw), do: original_again(draw, %{killed(w) | crashed: true, edit: nil})

  defp killed(w) do
    w = writer_settled(settled(w))
    devices = device_pids(w.runner)
    watched = Enum.map(devices, fn {_name, pid} -> Process.monitor(pid) end)
    before = writes(w)
    Process.unlink(w.runner)
    ref = Process.monitor(w.runner)
    Process.exit(w.runner, :kill)
    assert_receive {:DOWN, ^ref, :process, _, :killed}, 5000
    for ref <- watched, do: assert_receive({:DOWN, ^ref, :process, _, _}, 5000)
    w = drained(w)
    stopped!(w, before)
    files_left!(walk_files(w), w.runner)
    reach(:crash, true)
    w
  end

  # Decision 475 (RV-18), restated since RV-18's review: a runner killed hands nothing on,
  # its claim on each of its files left under its dead pid, the first of them told a
  # start's check as left (`Logex.Runner.Paths.held/1`), which the next start takes once
  # the VM's file server has answered a look behind every call the killed runner's writes
  # left in its queue, at once on the walk's disk; and one that ends in order, every
  # write of its files ended, gives each up.
  defp walk_files(w),
    do:
      for(
        {path, role} <- [{w.store, :retain}, {w.file, :forces}],
        path != nil,
        do: {Path.expand(path), role}
      )

  defp files_left!([], _runner), do: :ok

  defp files_left!([{path, role} | _] = files, runner) do
    assert Logex.Runner.Paths.held(files) == {:left, path, runner, role}
    reach(:files_left_at_kill, true)
  end

  defp files_given_up!(files) do
    assert Logex.Runner.Paths.held(files) == :ok
    reach(:files_given_up, files != [])
  end

  # M6-7: half the time a runner that crashed while a candidate ran starts again on the
  # original configuration, meeting the candidate's store by decision 277's matching.
  defp original_again(1, %{draws: %{running: running, original: original}} = w)
       when original != nil and running != original do
    reach(:original_after_crash, true)
    started(put_in(w.draws.running, original), configured(original, w.programs))
  end

  defp original_again(_draw, w), do: started(w, w.config)

  defp device_pids(runner) do
    {:links, links} = Process.info(runner, :links)

    for pid <- links,
        {:dictionary, dictionary} <- [Process.info(pid, :dictionary)],
        dictionary[:"$initial_call"] == {Logex.Runner.Device, :init, 1},
        do: {:sys.get_state(pid).name, pid}
  end

  # ---- M6-8: the store across every end and start ----------------------------------------

  # M6-8 (PLAN.md "M6-8 · The contract walk", decisions 271, 277, 316, 327 and 328): the
  # life walk, the runner walk's 20 seeded walks of 50 steps with a store in four of five,
  # its configurations holding a shelf too, `s1`, whose array, array of timers and array of
  # a block's instances it retains whole. One step in ten, by the walk's own stream, is the
  # life walk's: an orderly end, `stop/2`, a parent's `:shutdown` or `{:shutdown, term}`
  # exit, a parent's `:normal` exit or a `GenServer.stop/3` from another process, running
  # or tripped, then a fresh start, warm or now and then `start: :cold`; a crash then a
  # fresh start with `start: :cold`; a crash and a warm fresh start, with a store or none;
  # the store's writes made to fail for a while, its `.tmp` a directory, the plant running
  # on, then a crash half the time; or a crash then a fresh start on a changed
  # configuration that meets the old store, `kt` retyped, unretained or renamed, `k1`
  # retyped to another program type, its count retyped or made a misfit in the store's
  # text, the shelf's array resized, one timer's preset changed or both, or the block's
  # member retyped, which then ends and starts cold on the walk's own configuration. Its
  # model knows the last write: each end's write is the resource as it ended, a cold
  # start's the configuration's initial values, a write that failed none; the store's text
  # after every end and start the model's last write; each warm start's resource the last
  # write laid over the configuration, the shelf's paths among `get/2`'s; and a changed
  # configuration's drops decision 277's, restated from the change drawn, in `status/1` and
  # in the core's `start/2` alike.
  @life_reach [
    # RV-11's review: a period's write whose wall clock gives no time (decision 394).
    {:trip, :clock_wall},
    :life_stop_fresh,
    :life_shutdown_fresh,
    :life_normal_fresh,
    :life_gen_stop_fresh,
    :life_end_tripped,
    :life_stop_tripped,
    :life_shutdown_tripped,
    :life_normal_tripped,
    :life_gen_stop_tripped,
    :life_end_cold,
    :life_cold_fresh,
    :life_cold_discarded,
    :life_no_store,
    :life_write_failed,
    :life_failed_kept,
    :life_kt_retyped,
    :life_kt_unretained,
    :life_kt_undeclared,
    :life_k1_retyped,
    :life_k_retyped,
    :life_k_misfit,
    :life_k_unretained,
    :life_resized,
    :life_preset_one,
    :life_preset_every,
    :life_member_every,
    :life_trigger_kept,
    :life_latest_wins,
    :life_leaf_kept,
    :life_changed_store,
    # Decision 360 (RV-5): a changed configuration's start copied the store it dropped
    # from, and a later start that dropped nothing left the copy where it was.
    :life_copied_changed,
    :store_copy_kept,
    # And since RV-5's review a copy that failed, owed: the period's writes replacing no
    # store while it is, and the end's write making it.
    :life_copy_owed,
    :life_copy_made_late,
    # Decision 410 (RV-13): a warm fresh start from a store saved with CRLF line ends and
    # from one saved with a lone CR's, and a forces file saved with CRLF beside it.
    :store_crlf_read,
    :store_cr_read,
    :forces_crlf_read,
    # Decision 418 (RV-13): a start that dropped made a copy numbered past one that stood;
    # and decision 417: a cold start over a store cut short copied it first.
    :store_copy_numbered_past,
    :cold_copied_cut,
    # Decision 456 (RV-6): a start whose copy's bytes the highest copy standing held made
    # none and named that one.
    :store_copy_same_kept,
    # Decision 472 (RV-18): an orderly end while the forces file was named unread, holding
    # forces the runner did not, wrote the runner's set over it.
    :life_end_wrote_unread_forces,
    # Decision 493 (RV-19): that write failed, a stop answering it and a shutdown
    # publishing it.
    :life_end_forces_failed,
    :life_stop_forces_told,
    :life_shutdown_forces_told,
    # Since RV-19's review: both of an end's writes failed, the store kept as it was.
    :life_end_both_failed,
    :life_end_store_kept,
    # Decision 475 (RV-18), since its review: an orderly end giving its files up, and a
    # crash leaving them to the next start's look.
    :files_given_up,
    :files_left_at_kill,
    # Decision 350: the trigger `g`'s rise kept back by a trip that stops its round before
    # `l`'s step, its last sample, a store's `trigger` line, as it was.
    :rise_kept_by_trip,
    # Decision 517 (c) (RV-21): a warm fresh start warned that its store was written by
    # another program, a changed configuration's and one an edit's step left behind the
    # last write, and one warned of nothing.
    :life_warned,
    :life_unwarned,
    :life_warned_changed,
    :life_warned_stepped,
    # Decision 527 (RV-26): a warm start given types laid out anew, every one's bytes other
    # than the store's writer's and its text as it prints the same, warned of nothing.
    :life_laid_out_unwarned,
    # Decision 528 (RV-26): a subscription of `:retain` sent the warning once as it
    # subscribed, after the start and later in the runner's life.
    :life_warning_heard,
    :life_warning_heard_later,
    # Decision 530 (RV-26): a warm start that read the store as RV-21's logex wrote it,
    # `logex retain 2`, and one that warned by its types' bytes where their texts as they
    # print were the same.
    :life_rv21_read,
    :life_rv21_laid_out_warned,
    # Decision 532 (RV-27): a warm start given types laid out anew whose words logex reads
    # in any case and bits in brackets are written otherwise than its store's writer's,
    # warned of nothing; and decision 535: a store of version 3 whose naming lines a hand
    # edit took away, refused at its first line.
    :life_cased_unwarned,
    :life_unnamed_refused,
    # Decision 539 (RV-28): a store of version 3 whose `program` lines a hand edit took
    # away, its `resource` line kept, refused at that line.
    :life_unprogrammed_refused,
    # RV-28's review: a cold start over each, copying it first (decision 417).
    :life_cold_unnamed_copied,
    :life_cold_unprogrammed_copied,
    # Decision 544 (RV-29): a store of version 3 whose `resource` line a hand edit took
    # away, its count not mended, told the count alone and then, mended, 531's refusal;
    # and decision 545: a renamed configuration's store told the full way out, alone and
    # beside 531's refusal, once.
    :life_unresourced_counted,
    :life_renamed_refused,
    # Decision 641 (RV-34): a store whose `digest` line names a scheme this logex does not
    # read, refused naming it, and one whose `digest` line names none, told the line to
    # write.
    :life_scheme_unread,
    :life_scheme_unnamed
  ]

  # The life walk's body, which `Logex.ApiContractTest.LifeWalk`, below, runs in a module
  # of its own, so that it runs beside this one rather than after it.
  @doc false
  def life_walks(dir) do
    programs = Map.merge(programs(), shelf_programs(%{}))
    Process.put(:runner_reach, MapSet.new())

    logs =
      for seed <- 1..20 do
        life_seed(6801, seed)
        walk(programs, dir, seed, 50, true)
      end

    # From fresh processes, the first walk again, exactly.
    life_seed(6801, 1)
    assert walk(programs, dir, 1, 50, true) == hd(logs)

    missing = MapSet.difference(MapSet.new(@life_reach), Process.get(:runner_reach))
    assert missing == MapSet.new()
  end

  defp life_seed(family, seed) do
    :rand.seed(:exsss, {family, 10, seed})
    Process.put(:rw_own, :rand.seed_s(:exsss, {family, 278, seed}))
    Process.put(:rw_life, :rand.seed_s(:exsss, {family, 280, seed}))
  end

  # The life walk's own stream, so that its steps change no other walk's draws.
  defp life(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_life))
    Process.put(:rw_life, stream)
    drawn
  end

  defp life_pick(list), do: Enum.at(list, life(length(list)) - 1)

  # A life walk has a store in four of five walks, and none in the fifth (decision 271's
  # last row).
  defp life_file(false, file, _dir, _seed), do: file
  defp life_file(true, _file, dir, seed), do: life_store_file(life(5), dir, seed)

  defp life_store_file(1, _dir, _seed), do: nil
  defp life_store_file(_draw, dir, seed), do: Path.join(dir, "forces-#{seed}")

  defp start_option(nil), do: []
  defp start_option(mode), do: [start: mode]

  # Decision 390 (RV-11): now and then, by the walk's own state so that no draw moves, a
  # fresh start after a crash meets a directory in the forces file's place, and starts
  # with none, naming the file in status/1, until a force's write; and a restart meets
  # one, and keeps the forces the runner holds, the restart going on, naming it until a
  # force's write. The file is put back as it was, once the start or the restart has
  # read it. Since RV-11's review the crash may leave forces in the file, which the fresh
  # start that cannot read it does not take, and since decision 445 no restart takes them
  # while the file is named, the runner's own set kept, until a force's write writes it
  # over them.
  defp start_unreadable(%{file: file, crashed: true, logical: now})
       when is_binary(file) and rem(now, 2) == 0,
       do: unreadable(file)

  defp start_unreadable(_w), do: false

  defp restart_unreadable(%{file: file, logical: now}) when is_binary(file) and rem(now, 3) == 0,
    do: unreadable(file)

  defp restart_unreadable(_w), do: false

  defp unreadable(file) do
    File.rm(file)
    File.mkdir!(file)
    true
  end

  defp unread_after(false, _w), do: nil

  defp unread_after(true, w) do
    File.rmdir!(w.file)

    File.write!(
      w.file,
      for({name, value} <- Enum.sort(on_file(w)), into: "", do: "#{name} #{value}\n")
    )

    {w.file, :eisdir}
  end

  # The forces the file holds: the runner's set, or since RV-11's review the set a fresh
  # start could not read, until a write of the file or a start that reads it.
  defp on_file(%{file_forces: nil, forces: forces}), do: forces
  defp on_file(%{file_forces: held}), do: held

  # A fresh start that could not read the file holds no force, the file holding what it
  # held (RV-11's review).
  defp unread_started(false, w), do: w

  defp unread_started(true, %{forces: held} = w) do
    reach(:start_unread_forces_held, map_size(held) > 0)
    %{w | forces: %{}, file_forces: held_on_file(held)}
  end

  defp held_on_file(held) when map_size(held) == 0, do: nil
  defp held_on_file(held), do: held

  # Decision 445 (RV-16), restated: while the file a start or a restart could not read is
  # named, a restart reads none of it and keeps the runner's own set, the file named still
  # and holding what it held, the forces a fresh start before it could not read among
  # them, until a force's write writes the runner's set over it, where a restart that read
  # the file took them (RV-11's review); otherwise a restart that reads the file takes
  # what it holds (decision 127), and one that cannot keeps the runner's set, the file as
  # it was.
  defp restart_took(_unreadable, {_file, _reason} = unread, w) do
    reach(:restart_kept_unread_forces, w.file_forces != nil)
    %{w | unread: unread}
  end

  defp restart_took(true, nil, w), do: w
  defp restart_took(false, nil, w), do: %{w | forces: on_file(w), file_forces: nil}

  # A refused restart reads the file as a restart that goes on does, before it releases
  # anything, and while the file is named reads none of it (decision 445).
  defp refused_read(%{unread: nil} = w), do: %{w | forces: on_file(w), file_forces: nil}
  defp refused_read(w), do: w

  defp limit_option(nil), do: []
  defp limit_option(ms), do: [write_limit: ms]

  defp open_option(nil), do: []
  defp open_option(open), do: [open: open]

  defp life_stepped(n, w) when n >= 9, do: lived(life(11), w)
  defp life_stepped(_draw, w), do: stepped(w)

  defp lived(n, w) when n <= 4 do
    w = trip_before(life(4), w)
    life_ended(Enum.at([:stop, :shutdown, :normal, :gen_stop], n - 1), w, life_mode(w))
  end

  defp lived(5, w), do: life_cold(w)
  defp lived(6, w), do: life_failing(w)
  defp lived(n, w) when n <= 9, do: life_changed(w)
  defp lived(10, w), do: life_crashed(w)
  defp lived(11, w), do: life_held(w)

  # M6-8's review: one end in four of a running runner tripped first, a device killed, so
  # that each kind of end is walked tripped as well as running.
  defp trip_before(1, %{status: :running} = w),
    do: injected({:kill, life_pick(["panel", "drive"])}, settled(w))

  defp trip_before(_draw, w), do: w

  defp life_mode(%{store: nil}), do: nil
  defp life_mode(_w), do: life_pick([nil, nil, :cold])

  # An orderly end, every output 0 once where it ran and as stop/2 writes them where it
  # had tripped, every device closed, and the store written last with the resource as it
  # ended (decisions 316, 327 and 328); then a fresh start, warm or cold.
  defp life_ended(kind, w, mode), do: life_ended(kind, w, mode, w.config)

  defp life_ended(kind, w, mode, config) do
    w = writer_settled(settled(w))
    watched = for {_name, pid} <- device_pids(w.runner), do: Process.monitor(pid)
    before = writes(w)
    failing = end_fails(w)
    listener = forces_listener(w)
    Process.unlink(w.runner)
    ref = Process.monitor(w.runner)
    life_end(kind, w.runner, failing)
    assert_receive {:DOWN, ^ref, :process, _, _reason}, 5000
    for ref <- watched, do: assert_receive({:DOWN, ^ref, :process, _, _}, 5000)
    w = drained(w)
    stopped!(w, before)
    files_given_up!(walk_files(w))
    reach(:life_end_tripped, w.status == :tripped)
    reach(:"life_#{kind}_tripped", w.status == :tripped)
    reach(:life_end_cold, mode == :cold)
    forces_told!(listener, failing, kind)
    w = ended_unread(failing, w)
    w = stored_at(store_failed(failing, w), w.rt)
    life_store!(w)
    w = store_freed(failing, w)
    w = owed_made!(w)
    w = started(%{w | start: mode, change: nil, edit: nil}, config)
    reach(:"life_#{kind}_fresh", true)
    w
  end

  # Decision 472 (RV-18), restated: an orderly end while the file a start or a restart
  # could not read is named writes the runner's own set over the file, so that the next
  # fresh start reads that and brings back nothing the HMI was not showing, where the file
  # kept the forces no one had forced since and the next start took them.
  defp ended_unread(false, %{unread: {_file, _reason}} = w) do
    text = for {name, value} <- Enum.sort(w.forces), into: "", do: "#{name} #{value}\n"
    assert File.read!(w.file) == text
    reach(:life_end_wrote_unread_forces, w.file_forces != nil)
    %{w | file_forces: nil, unread: nil}
  end

  # Decision 493 (RV-19), restated: that write failed, the file holds what it held, the
  # forces no one forced since among them, which the next fresh start, reading the file,
  # takes (on_file/1); the failure told to the stop's caller and published (above).
  defp ended_unread(failed, w) when failed in [:forces, :both] do
    File.rmdir!(w.file <> ".tmp")
    text = for {name, value} <- Enum.sort(on_file(w)), into: "", do: "#{name} #{value}\n"
    assert File.read!(w.file) == text
    %{w | unread: nil}
  end

  defp ended_unread(false, w), do: w

  # Decision 493 (RV-19), restated: one orderly end in two while the forces file is named
  # unread, by a stream of its own seeded by each walk (`:rw_end_fail`), so that no other
  # draw moves, meets a directory at the file's `.tmp`, its write of the runner's own set
  # failing `:eisdir`: a stop/2 answers `{:error, {:forces, :eisdir}}`, the store's write
  # landing, and every orderly end, a shutdown, which answers no caller, among them,
  # publishes `{:forces, {:error, :eisdir}}` to a subscriber of `:forces`, where a
  # shutdown told it to no one; an end whose write lands publishes nothing.
  defp end_fails(%{unread: {file, _reason}} = w), do: end_failing(end_fail_drawn(2), file, w)
  defp end_fails(_w), do: false

  defp end_failing(1, file, w) do
    File.mkdir!(file <> ".tmp")
    store_fails(end_fail_drawn(2), w)
  end

  defp end_failing(_draw, _file, _w), do: false

  # Decision 493 (RV-19), restated since RV-19's review (finding 4): one such end in two
  # whose runner keeps a store and owes no copy meets a directory at the store's `.tmp`
  # too, both of its writes failing: a stop answers both in one error, `{:error, [forces:
  # :eisdir, retain: :eisdir]}`, in the order written, where it answered the store's
  # alone; the store holds what it held, which the next start reads.
  defp store_fails(1, %{store: store, owed: nil, owing: false}) when is_binary(store) do
    File.mkdir!(store <> ".tmp")
    :both
  end

  defp store_fails(_draw, _w), do: :forces

  defp end_fail_drawn(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_end_fail))
    Process.put(:rw_end_fail, stream)
    drawn
  end

  # A subscriber of `:forces` alone, in a process of its own so that the walk's own kinds
  # stay as they are, which gives the walk every event it was sent once the runner is gone.
  defp forces_listener(%{unread: {_file, _reason}, runner: runner}) do
    walk = self()

    listener =
      spawn_link(fn ->
        :ok = Runner.subscribe(runner, [:forces])
        send(walk, {:listening, self()})
        ref = Process.monitor(runner)
        listened(walk, ref, [])
      end)

    assert_receive {:listening, ^listener}, 5000
    listener
  end

  defp forces_listener(_w), do: nil

  defp listened(walk, ref, heard) do
    receive do
      {:DOWN, ^ref, :process, _pid, _reason} -> send(walk, {:listened, self(), heard})
      {Runner, _runner, event} -> listened(walk, ref, heard ++ [event])
    end
  end

  defp forces_told!(nil, _failing, _kind), do: :ok

  defp forces_told!(listener, failing, kind) do
    assert_receive {:listened, ^listener, heard}, 5000
    assert heard == forces_heard(failing)
    reach(:life_end_forces_failed, failing != false)
    reach(:"life_#{kind}_forces_told", failing != false)
    reach(:life_end_both_failed, failing == :both)
  end

  defp forces_heard(false), do: []
  defp forces_heard(_failed), do: [{:forces, {:error, :eisdir}}]

  # The store's write failed beside the forces file's (store_fails/2): the store as it
  # was, the model's write not made, and the directory taken away before the next start.
  defp store_failed(:both, w), do: %{w | store_failing: true, failed_seen: false}
  defp store_failed(_failing, w), do: w

  defp store_freed(:both, w) do
    File.rmdir!(w.store <> ".tmp")
    reach(:life_end_store_kept, w.failed_seen)
    %{w | store_failing: false}
  end

  defp store_freed(_failing, w), do: w

  # Decision 360 since RV-5's review: a copy owed is made by the end's write, which wrote
  # the store after it, of the store as the start read it.
  defp owed_made!(%{owed: nil} = w), do: w

  # Since decision 418 (RV-13) under the next number past those that stood, every one
  # of them as it was, and one past its limit that landed late beside it holding the same;
  # and since decision 456 (RV-6) none where the highest that stood, one that landed late
  # and was read before, holds the copy's bytes, that one the copy.
  defp owed_made!(w) do
    copies = copies_standing(w)
    assert Map.take(copies, Map.keys(w.copies)) == w.copies
    made = Map.drop(copies, Map.keys(w.copies))
    owed_numbered!(made, w)
    reach(:life_copy_made_late, true)
    %{w | copies: copies, owed: nil}
  end

  defp owed_numbered!(made, w) when made == %{},
    do: assert(Map.fetch!(w.copies, Enum.max(Map.keys(w.copies))) == w.owed)

  defp owed_numbered!(made, w) do
    assert Enum.min(Map.keys(made)) == 1 + Enum.max([0 | Map.keys(w.copies)]), inspect(made)
    assert Enum.uniq(Map.values(made)) == [w.owed]
  end

  defp life_end(:stop, runner, failing), do: assert(Runner.stop(runner) == stop_answer(failing))

  defp life_end(kind, runner, _failing), do: life_end(kind, runner)

  defp stop_answer(:both), do: {:error, [forces: :eisdir, retain: :eisdir]}
  defp stop_answer(:forces), do: {:error, {:forces, :eisdir}}
  defp stop_answer(false), do: :ok

  defp life_end(:shutdown, runner),
    do: Process.exit(runner, life_pick([:shutdown, {:shutdown, :end_of_shift}]))

  defp life_end(:normal, runner), do: Process.exit(runner, :normal)

  defp life_end(:gen_stop, runner) do
    reason = life_pick([:normal, :shutdown, {:shutdown, :end_of_shift}])
    assert Task.await(Task.async(fn -> GenServer.stop(runner, reason) end), 10_000) == :ok
  end

  # M6-8's review (decision 275's latest wins): the writer held, `:sys.suspend/1`, for three
  # periods or more, so that one period's write is in progress and the later ones wait, the
  # newest taken out replacing the one that waited; then let go, the store holding the
  # newest, the model's last write, which `life_store!/1` reads.
  defp life_held(%{store: nil} = w), do: wait(w, 5)

  defp life_held(w) do
    w = writer_settled(settled(wait(w, w.period)))
    w = life_hold(writers(w.runner), w)
    life_heard!(w)
    w
  end

  defp life_hold([], w), do: w

  defp life_hold([writer], w) do
    :ok = :sys.suspend(writer)
    w = wait(w, 3 * w.period + life(w.period))
    :ok = :sys.resume(writer)
    w = writer_settled(settled(w))
    life_store!(w)
    reach(:life_latest_wins, w.status == :running and w.by_period)
    w
  end

  defp writers(runner) do
    {:links, links} = Process.info(runner, :links)

    for pid <- links,
        {:dictionary, dictionary} <- [Process.info(pid, :dictionary)],
        dictionary[:"$initial_call"] == {Logex.Runner.Writer, :init, 1},
        do: pid
  end

  # A crash then a fresh start with `start: :cold`: the store read for nothing and written
  # at once with the configuration's initial values (decision 271's fourth row).
  defp life_cold(%{store: nil} = w), do: life_crashed(w)
  defp life_cold(w), do: started(%{killed(w) | start: :cold, edit: nil}, w.config)

  # A crash and a warm fresh start, from the store's last write, or with no store from
  # nothing, the retained global's count lost (decision 271's last row); and since decision
  # 527 (RV-26), one in two by the store's own text, so that no draw is taken, given its
  # program types compiled again from their texts laid out anew (`life_laid_out/1`), which
  # warns of nothing where the store names the same programs as they print
  # (`life_warned!/2`), the walk running on with them.
  defp life_crashed(w) do
    reach(:life_no_store, w.store == nil and Runtime.get!(w.rt, "kt") != 0)
    w = killed(w)
    started(%{w | edit: nil}, life_layout(life_laid?(w), w.config))
  end

  defp life_laid?(%{store: nil}), do: false
  defp life_laid?(w), do: rem(:erlang.phash2({File.read(w.store), :laid}), 2) == 0

  defp life_layout(false, config), do: config

  defp life_layout(true, config),
    do: %{config | programs: Map.new(config.programs, fn {name, p} -> {name, life_relaid(p)} end)}

  defp life_relaid(program) do
    types =
      for {name, block} <- Enum.sort(program.blocks) do
        {:ok, type} = Logex.compile(life_laid_out(block.body.source), name: name)
        type
      end

    {:ok, relaid} =
      Logex.compile(life_laid_out(program.source), name: program.name, types: types)

    relaid
  end

  # Decision 532 (RV-27): the words logex reads in any case that the walk's texts hold, which
  # a type laid out anew writes in upper case (`life_laid_out/1`) and the model reads
  # lowercased (`life_printed/2`), with the word `function_block` that heads a block's.
  @life_any_case ~w(var var_input var_output var_external retain bool int dint real lreal) ++
                   ~w(word uint ton ton_ltime ctd ctd_udint xic ote add div gt move cal) ++
                   ~w(word_to_uint)

  # Decision 527 (RV-26): a program's text laid out anew, each line where it was, so that
  # every rung keeps its line: its elements two spaces apart behind two spaces and a
  # comment after them, each whole number written in base 16, CRLF line ends, and an empty
  # line and a comment after the last; and since RV-26's review each number in a name's
  # brackets too, the shelf's subscripts and sizes, `bins[16#0]`, `tl[16#1].dn` and
  # `int[16#3]`, which every shelf holds. Decision 532 (RV-27): and each word logex reads
  # in any case, of those the walk's texts hold, in upper case, `XIC`, `VAR_INPUT`,
  # `TON[16#2]` and a block's `FUNCTION_BLOCK`, and a bit's number in brackets, `w.[16#3]`
  # for `w.3`, which the mix's text holds.
  defp life_laid_out(text),
    do:
      Enum.map_join(String.split(text, "\n"), "\r\n", fn line ->
        "  " <>
          Enum.map_join(String.split(line, " "), "  ", &life_shouted(life_hex(&1))) <>
          "  // laid out"
      end) <> "\r\n\r\n// laid out anew\r\n"

  defp life_shouted(word),
    do:
      Regex.replace(~r/\A([A-Za-z_]\S*)\.(\d+)\z/, word, fn _all, name, n ->
        name <> ".[16#" <> Integer.to_string(String.to_integer(n), 16) <> "]"
      end)
      |> String.split("[", parts: 2)
      |> life_upper()

  defp life_upper([word | sizes]),
    do:
      Enum.join(
        [life_up(String.downcase(word) in ["function_block" | @life_any_case], word) | sizes],
        "["
      )

  defp life_up(true, word), do: String.upcase(word)
  defp life_up(false, word), do: word

  defp life_hex(word), do: life_hexed(Integer.parse(word), word)

  defp life_hexed({n, ""}, _word) when n >= 0, do: "16#" <> Integer.to_string(n, 16)

  defp life_hexed(_other, word),
    do:
      Regex.replace(~r/\[(\d+)\]/, word, fn _all, n ->
        "[16#" <> Integer.to_string(String.to_integer(n), 16) <> "]"
      end)

  # The store's writes made to fail, its `.tmp` a directory, for a period or more: each
  # write reported and the store left as it was, the plant running on; then a crash half
  # the time, whose fresh start meets the last write that succeeded.
  defp life_failing(%{store: nil} = w), do: wait(w, 5)

  # RV-11's review: one failing write in four, by the walk's own state so that no draw
  # moves, is a period's whose wall clock gives no time, which trips the runner naming the
  # clock (decision 394).
  defp life_failing(%{status: :running, due: due, logical: now} = w)
       when is_integer(due) and rem(now, 4) == 1,
       do: clock_injected(:wall, settled(w))

  defp life_failing(w) do
    w = writer_settled(settled(w))
    beside = w.store <> ".tmp"
    File.mkdir!(beside)
    w = wait(%{w | store_failing: true, failed_seen: false}, w.period + life(w.period))
    w = writer_settled(settled(w))
    life_failed!(w.failed_seen, Runner.status(w.runner).retain)
    reach(:life_write_failed, w.failed_seen)
    File.rmdir!(beside)
    life_after_failure(life(2), %{w | store_failing: false})
  end

  # A write reported failed is `failed` in status/1, or since decision 391 (RV-11), one
  # past its limit, which may still land, `unknown`, `failed` nil.
  defp life_failed!(true, %{failed: nil, unknown: path}), do: assert(is_binary(path))
  defp life_failed!(true, retain), do: assert(retain.failed != nil)
  defp life_failed!(false, _retain), do: :ok

  defp life_after_failure(1, w) do
    reach(:life_failed_kept, w.failed_seen)
    life_crashed(w)
  end

  defp life_after_failure(_draw, w), do: checked(w)

  # A crash, then a fresh start on a changed configuration that meets the old store, its
  # drops decision 277's; then an end and a cold start on the walk's own configuration.
  defp life_changed(%{store: nil} = w), do: life_crashed(w)

  defp life_changed(w) do
    change =
      life_some(%{
        kt: life_pick([nil, nil, :lint, :plain, :gone]),
        k1: life_pick([nil, nil, :keepx, :int, :misfit, :unkept]),
        s1: life_pick([nil, :resized, :preset_one, :preset_all, :every])
      })

    w = %{killed(w) | edit: nil}
    misfit_store(change.k1, w)
    w = misfit_shelved(change.k1, w)
    owing = copy_blocked(rem(:erlang.phash2({File.read!(w.store), :owed}), 2), w)
    config = life_configured(w.draws.running, change, w.programs)
    w = copy_owed(started(%{w | change: change, owing: owing}, config))
    # Decision 528 (RV-26): the changed start's warning heard again by a subscription made
    # once the runner has run on, its writes made.
    life_heard!(w)
    reach(:life_warning_heard_later, w.life_warning != nil and w.rounds > 0)
    life_ended(:stop, %{w | owing: false}, :cold, configured(w.draws.running, w.programs))
  end

  # Decision 360 since RV-5's review, restated: the changed start, one in two by the
  # store's own text, so that no draw is taken, meets a directory at the copy's `.tmp`,
  # its copy then failing and owed.
  defp copy_blocked(0, w) do
    File.mkdir!(w.store <> ".dropped.tmp")
    true
  end

  defp copy_blocked(_other, _w), do: false

  # While the copy is owed no write replaces the store: a period's write, a period or more
  # of them, or a trip's, each made to fail by the copy before it, the store as the start
  # read it and the copy the one before; then the directory taken away, and the next
  # write, a period's, or the end's where the runner is tripped and takes none, makes the
  # copy first (`owed_made!/1`), the end's write then its own alone where a period's made
  # it, as every end's in the walk is, within the walk's limit.
  defp copy_owed(%{owing: false} = w), do: w
  defp copy_owed(%{owed: nil} = w), do: unblocked(w)

  defp copy_owed(w) do
    w = writer_settled(settled(w))
    ms = w.period + rem(:erlang.phash2(w.owed), w.period)
    w = writer_settled(settled(wait(w, ms)))
    retain = Runner.status(w.runner).retain
    life_failed!(w.failed_seen, retain)
    assert retain.copy == nil
    assert File.read!(w.store) == w.owed
    copies = copies_standing(w)
    assert Map.take(copies, Map.keys(w.copies)) == w.copies
    assert Enum.uniq(Map.values(Map.drop(copies, Map.keys(w.copies)))) in [[], [w.owed]]
    reach(:life_copy_owed, w.failed_seen)
    w = unblocked(%{w | store_failing: false})
    writer_settled(settled(wait(w, ms)))
  end

  defp unblocked(w) do
    File.rmdir!(w.store <> ".dropped.tmp")
    w
  end

  defp life_some(%{kt: nil, k1: nil, s1: nil} = change), do: %{change | s1: :resized}
  defp life_some(change), do: change

  # A count in the store's text that no dint holds, as a hand edit leaves it.
  defp misfit_store(:misfit, %{stored: {_kt, k}} = w) when is_integer(k) do
    text = on_disk(w)
    assert text =~ "\nk1.k dint #{k}\n"
    edited = String.replace(text, "\nk1.k dint #{k}\n", "\nk1.k dint 3000000000\n")
    File.write!(w.store, life_resealed(edited))
  end

  defp misfit_store(_change, _w), do: :ok

  # Since decision 604 (RV-34) a hand edit mends the store's digest, as the store's pages
  # tell an operator to: the MD5 of every line after the configuration's but the naming
  # lines, the digest's and the end line, each ended by LF; a store of a version that holds
  # no digest is left as it is. Since decision 641 the digest stands after its scheme's
  # word, `md5`.
  defp life_resealed(text) do
    [_header, _configuration | lines] = String.split(text, "\n", trim: true)
    unsealed = ["resource ", "program ", "digest ", "end "]
    values = for line <- lines, not String.starts_with?(line, unsealed), do: [line, ?\n]
    Regex.replace(~r/^digest md5 [0-9a-f]{32}$/m, text, "digest md5 #{life_md5(values)}")
  end

  # The model's last write as the hand edit left the store's text.
  defp misfit_shelved(:misfit, %{stored: {_kt, k}, shelf_stored: image} = w) when is_integer(k),
    do: %{w | shelf_stored: put_in(image.instances["k1"].values["k"], {:dint, 3_000_000_000})}

  defp misfit_shelved(_change, w), do: w

  defp misfit_count(:misfit, k) when is_integer(k), do: 3_000_000_000
  defp misfit_count(_change, k), do: k

  # Decision 277's drops, restated from the change drawn: `k1`'s, where the store holds
  # its count, judged declared, of the same program type, of exactly its type, retained and
  # fitting; `kt`'s; and the shelf's, its every element's alike once (decision 310).
  defp life_dropped(%{change: change, stored: {_kt, k}} = w),
    do:
      k1_dropped(k, change.k1, kept_count?(change.k1, w.draws.running.keep)) ++
        kt_dropped(change.kt) ++ s1_dropped(change.s1)

  # `:unkept`, the count's `retain` taken away in the changed configuration.
  defp kept_count?(:unkept, _keep), do: false
  defp kept_count?(_change, keep), do: keep

  defp k1_dropped(nil, _change, _retains), do: []
  defp k1_dropped(_k, :keepx, _retains), do: [{"k1", {:retyped, "keep", "keepx"}}]
  defp k1_dropped(_k, :int, _retains), do: [{"k1.k", {:retyped, :dint, :int}}]
  defp k1_dropped(_k, _change, false), do: [{"k1.k", :unretained}]
  defp k1_dropped(_k, :misfit, true), do: [{"k1.k", :misfit}]
  defp k1_dropped(_k, nil, true), do: []

  defp kt_dropped(nil), do: []
  defp kt_dropped(:lint), do: [{"kt", {:retyped, :dint, :lint}}]
  defp kt_dropped(:plain), do: [{"kt", :unretained}]
  defp kt_dropped(:gone), do: [{"kt", :undeclared}]

  defp s1_dropped(nil), do: []
  defp s1_dropped(:resized), do: [{"s1.bins", {:resized, [2], [3]}}]
  defp s1_dropped(:preset_one), do: [{"s1.tl[0].pre", {:preset, 50, 70}}]
  defp s1_dropped(:preset_all), do: [{"s1.tl[*].pre", {:preset, 50, 70}}]
  defp s1_dropped(:every), do: [{"s1.gs[*].j", {:retyped, :dint, :int}}]

  defp life_atom("kt", {:retyped, _, _}), do: :life_kt_retyped
  defp life_atom("kt", :unretained), do: :life_kt_unretained
  defp life_atom("kt", :undeclared), do: :life_kt_undeclared
  defp life_atom("k1", _reason), do: :life_k1_retyped
  defp life_atom("k1.k", {:retyped, _, _}), do: :life_k_retyped
  defp life_atom("k1.k", :misfit), do: :life_k_misfit
  defp life_atom("k1.k", :unretained), do: :life_k_unretained
  defp life_atom("s1.bins", _reason), do: :life_resized
  defp life_atom("s1.tl[0].pre", _reason), do: :life_preset_one
  defp life_atom("s1.tl[*].pre", _reason), do: :life_preset_every
  defp life_atom("s1.gs[*].j", _reason), do: :life_member_every

  # The runner's drops in status/1, the core's (decision 277), after a changed start.
  defp life_drops!(%{change: nil}), do: :ok

  defp life_drops!(w),
    do: assert(Runner.status(w.runner).retain.dropped == life_dropped(w))

  # The store's text the model's last write, after every end and start of the walk's own
  # configuration: the retained global and the count, where the program running retains
  # it (`stored_count!/2`).
  #
  # Since M6-8's review the store's text whole after its header, restated from the model's
  # last write by the store's form (decision 276) without `Logex.Retain`: its globals, its
  # trigger and its instances by name, each instance's kinds and values in path order, an
  # element by its subscripts' values; after a changed configuration's start and end too.
  defp life_store!(%{life: false}), do: :ok
  defp life_store!(%{store: nil}), do: :ok

  defp life_store!(w) do
    text = on_disk(w)
    life_counts!(w, text)
    life_body!(w.shelf_stored, w.shelf_by, text)
    reach(:life_changed_store, w.change != nil)
  end

  defp life_counts!(%{change: nil, stored: {kt, k}}, text) do
    assert text =~ "\nglobal kt dint #{kt}\n"
    stored_count!(k, text)
  end

  defp life_counts!(_w, _text), do: :ok

  defp life_body!(nil, _by, _text), do: :ok

  # Since decision 355 the header `logex retain 2` and the last line the count of every
  # line, the header, the configuration's line and the end line among them; and since
  # decision 517 (c) (RV-21) after the configuration's line the program that wrote it, the
  # configuration the resource ran at the model's last write (`life_by/1`), and since
  # decision 530 (RV-26) under the header `logex retain 3`, a store that names its program;
  # and since decision 604 (RV-34) under `logex retain 4`, the MD5 of its value lines, each
  # after the program's lines ended by LF, just before the end line, counted; and since
  # decision 641 (RV-34) each digest after the word of its scheme, `md5`.
  defp life_body!(image, by, text) do
    [_text, body, digest, count] =
      Regex.run(
        ~r/\Alogex retain 4\nconfiguration plant written \S+\n(.*)digest md5 ([0-9a-f]{32})\nend (\d+) lines\n\z/s,
        text
      )

    values = life_body(image)
    assert body == life_by(by) <> values
    assert digest == life_md5(values)
    assert String.to_integer(count) == 4 + length(:binary.matches(body, "\n"))

    reach(
      :life_trigger_kept,
      body =~ ~r/\ntrigger g 1\n/ or String.starts_with?(body, "trigger g 1")
    )
  end

  # Decision 517 (c) (RV-21), restated: the program a configuration runs as a store names
  # it, `resource` the MD5 of the configuration's own lines as its text prints them with
  # no line of their own, and `program` a type, in name order, the MD5 of its text and of
  # each user block's after it, by name; and since decision 527 (RV-26) each text as it
  # prints (`life_printed/1`).
  defp life_by(config),
    do:
      "resource md5 #{life_md5(life_lines(config))}\n" <>
        Enum.map_join(Enum.sort(config.programs), fn {name, program} ->
          "program #{name} md5 #{life_md5(life_texts(program))}\n"
        end)

  defp life_md5(text), do: Base.encode16(:erlang.md5(text), case: :lower)

  defp life_lines(config),
    do:
      Logex.Configuration.Text.print(%{
        config
        | tasks: Enum.map(config.tasks, &%{&1 | line: nil}),
          globals: Enum.map(config.globals, &%{&1 | line: nil}),
          instances: Enum.map(config.instances, &%{&1 | line: nil}),
          connections: Enum.map(config.connections, &%{&1 | line: nil})
      })

  defp life_texts(program),
    do:
      life_printed(program.source, :program) <>
        Enum.map_join(Enum.sort(program.blocks), fn {name, block} ->
          "\n#{name}\n#{life_printed(block.body.source, :block)}"
        end)

  # Decision 527 (RV-26), restated from a program's text: each rung a line, a line's end
  # LF, CRLF or a lone CR alike, a comment and an empty line dropped, each element one
  # space from the next, and a literal by its value, the walk's texts writing each as its
  # decimal or, laid out anew (`life_laid_out/1`), in base 16; and since RV-26's review a
  # number in a name's brackets by its value too. Decision 532 (RV-27): and each word
  # logex reads in any case lowercased, of the words the walk's texts hold
  # (`@life_any_case`), whole or before an array's sizes, and in a block's text the word
  # that heads it; and a literal bit number in brackets the plain bit, `w.[16#3]` as
  # `w.3`, the walk's texts holding no tag's in brackets but the bit program's `w.[n]`.
  defp life_printed(text, kind),
    do:
      text
      |> String.split(["\r\n", "\r", "\n"])
      |> Enum.map(fn line ->
        line
        |> String.replace(~r{//.*}, "")
        |> String.split()
        |> Enum.map_join(" ", &life_read(life_valued(&1), kind))
      end)
      |> Enum.reject(&(&1 == ""))
      |> Enum.join("\n")

  defp life_read(word, kind),
    do:
      Regex.replace(~r/\.\[(\d+)\]/, word, ".\\1")
      |> String.split("[", parts: 2)
      |> life_lowered(kind)

  defp life_lowered([word | sizes], kind),
    do: Enum.join([life_lower(String.downcase(word), word, kind) | sizes], "[")

  defp life_lower(lower, _word, _kind) when lower in @life_any_case, do: lower
  defp life_lower("function_block", _word, :block), do: "function_block"
  defp life_lower(_lower, word, _kind), do: word

  defp life_valued("16#" <> hex), do: Integer.to_string(String.to_integer(hex, 16))

  defp life_valued(word),
    do:
      Regex.replace(~r/\[16#([0-9A-F]+)\]/, word, fn _all, hex ->
        "[" <> Integer.to_string(String.to_integer(hex, 16)) <> "]"
      end)

  # Decision 517 (c) (RV-21), restated: a warm fresh start whose store's last write was made
  # by another configuration than the one it is given warns, naming the configuration's
  # own lines where they differ and each program type whose text differs or that only one
  # of the two has, in name order; a cold start, a start with no store or none written yet
  # warns of nothing. Since decision 530 (RV-26) a type's text as it prints for a store of
  # `logex retain 3`, and its bytes for one of `logex retain 2` that names its program, as
  # RV-21's logex wrote it (`life_rv21/2`), read from the bytes the start read.
  defp life_warning(%{life: false}, _config, _saved), do: :unread
  defp life_warning(%{store: nil}, _config, _saved), do: :unread
  defp life_warning(%{start: :cold}, _config, _saved), do: nil
  defp life_warning(_w, _config, nil), do: nil

  defp life_warning(w, config, saved) do
    form = life_form(saved)
    reach(:life_rv21_read, form == :bytes)

    reach(
      :life_rv21_laid_out_warned,
      form == :bytes and life_differences(w, config, :bytes) != [] and
        life_differences(w, config, :printed) == []
    )

    life_warned(life_differences(w, config, form), w.store)
  end

  defp life_form("logex retain 2" <> _rest), do: :bytes
  defp life_form(_saved), do: :printed

  defp life_differences(w, config, form),
    do:
      life_lines_differ(life_lines(w.shelf_by) == life_lines(config)) ++
        Enum.flat_map(
          Enum.sort(Enum.uniq(Map.keys(w.shelf_by.programs) ++ Map.keys(config.programs))),
          &life_type_differs(
            &1,
            life_text_of(w.shelf_by, &1, form),
            life_text_of(config, &1, form)
          )
        )

  defp life_lines_differ(true), do: []

  defp life_lines_differ(false),
    do: ["the configuration's tasks, globals, instances or connections differ"]

  defp life_text_of(config, name, form),
    do: life_text_or_none(Map.get(config.programs, name), form)

  defp life_text_or_none(nil, _form), do: nil
  defp life_text_or_none(program, :printed), do: life_texts(program)
  defp life_text_or_none(program, :bytes), do: life_bytes(program)

  # Decision 517 (c) (RV-21), restated as RV-21's logex digested a type: its text's bytes
  # and each block's, by name.
  defp life_bytes(program),
    do:
      program.source <>
        Enum.map_join(Enum.sort(program.blocks), fn {name, block} ->
          "\n#{name}\n#{block.body.source}"
        end)

  # Decisions 530 (RV-26) and 534, restated: one warm start in two of the life walk's,
  # by the store's own text, so that no draw is taken, reads the store as RV-21's logex
  # wrote it, `logex retain 2` with each type's digest of its text's bytes, which the model
  # reads as the same last write (`on_disk/1`) and the start compares by the bytes.
  defp life_rv21(%{shelf_by: nil}, text), do: text
  defp life_rv21(w, text), do: life_rewritten(rem(:erlang.phash2({text, :rv21}), 2), w, text)

  # Since decision 604 (RV-34) made from the runner's version 4: its digest line, which
  # version 2 never holds, taken away and the count lowered; and since decision 641 each
  # naming line's digest alone, as version 2 wrote it, no scheme's word before it.
  defp life_rewritten(0, w, "logex retain 4\n" <> rest),
    do:
      "logex retain 2\n" <>
        Regex.replace(
          ~r/^program (\S+) md5 [0-9a-f]{32}$/m,
          Regex.replace(~r/^resource md5 ([0-9a-f]{32})$/m, life_unsealed(rest), "resource \\1"),
          fn _line, name ->
            "program #{name} #{life_md5(life_bytes(Map.fetch!(w.shelf_by.programs, name)))}"
          end
        )

  defp life_rewritten(_draw, _w, text), do: text

  defp life_unsealed(rest) do
    [_text, body, count] =
      Regex.run(~r/\A(.*)digest md5 [0-9a-f]{32}\nend (\d+) lines\n\z/s, rest)

    body <> "end #{String.to_integer(count) - 1} lines\n"
  end

  defp life_type_differs(_name, same, same), do: []
  defp life_type_differs(name, nil, _text), do: ["`#{name}` is not in the store"]
  defp life_type_differs(name, _text, nil), do: ["`#{name}` is not in this start"]
  defp life_type_differs(name, _stored, _text), do: ["`#{name}`'s text differs"]

  defp life_warned([], _store), do: nil

  defp life_warned(differences, store),
    do:
      "#{store}: the store was written by another program than the one this start was " <>
        "given: #{Enum.join(life_capped(differences), ", ")}; whether by a deploy of changed files, or an " <>
        "edit tested or assembled online that never reached the files, this start runs the " <>
        "program it was given, with the store's retained values laid over it by name and type"

  # The first ten differences and then their count, as every list a refusal or a warning
  # gives is capped (RV-26: types laid out anew beside a store of RV-21's form differ in
  # every one, eleven).
  defp life_capped(differences) when length(differences) > 10,
    do: Enum.take(differences, 10) ++ ["and #{length(differences) - 10} more"]

  defp life_capped(differences), do: differences

  # The warning the start gave, as the model restated it, its reach by whether the start
  # was given the walk's own configuration, an edit's step since the last write, or a
  # changed one.
  defp life_warned!(:unread, w), do: w

  defp life_warned!(expected, w) do
    assert Runner.status(w.runner).retain.warning == expected
    reach(:life_warned, expected != nil)
    reach(:life_unwarned, expected == nil and w.stored != nil)
    reach(:life_warned_changed, expected != nil and w.change != nil)
    reach(:life_warned_stepped, expected != nil and w.change == nil)
    reach(:life_laid_out_unwarned, expected == nil and life_relaid_since?(w.shelf_by, w.config))

    reach(:life_cased_unwarned, expected == nil and life_cased_apart?(w.shelf_by, w.config))

    w = %{w | life_warning: expected}
    life_heard!(w)
    w
  end

  # Decision 528 (RV-26), restated: a subscription of `:retain`, in a process of its own so
  # that the walk's own kinds stay as they are, is sent the warning the model restated
  # as it subscribes, and nothing where there is none; subscribing again with `:retain`
  # among the kinds, nothing more; and since RV-26's review, the same subscription made
  # of other kinds, nothing, and of `:retain` once more, the warning again, as it takes
  # it again. Made after the start and again later in the runner's life (`life_held/1`),
  # the warning standing for it.
  defp life_heard!(w) do
    walk = self()
    runner = w.runner

    listener =
      spawn(fn ->
        :ok = Runner.subscribe(runner, [:retain])
        first = life_warnings([])
        :ok = Runner.subscribe(runner, [:trip, :retain])
        again = life_warnings([])
        :ok = Runner.subscribe(runner, [:trip])
        away = life_warnings([])
        :ok = Runner.subscribe(runner, [:retain])
        send(walk, {:warnings, self(), {first, again, away, life_warnings([])}})
      end)

    assert_receive {:warnings, ^listener, heard}, 5000
    warned = life_heard(w.life_warning)
    assert heard == {warned, [], [], warned}
    reach(:life_warning_heard, w.life_warning != nil)
  end

  defp life_heard(nil), do: []
  defp life_heard(warning), do: [warning]

  defp life_warnings(heard) do
    receive do
      {Runner, _runner, {:retain, {:warning, message}}} -> life_warnings([message | heard])
    after
      0 -> Enum.reverse(heard)
    end
  end

  # Decision 527 (RV-26): the store's writer and the start's programs of one text as it
  # prints, a type's bytes differing.
  defp life_relaid_since?(nil, _config), do: false

  defp life_relaid_since?(by, config),
    do:
      Enum.any?(config.programs, fn {name, program} ->
        life_source(Map.get(by.programs, name)) not in [nil, program.source]
      end)

  defp life_source(nil), do: nil
  defp life_source(program), do: program.source

  # Decision 532 (RV-27): whether the store's writer's types and the start's were one laid
  # out anew and the other not, `XIC` and the mix's `w.[16#3]` in the texts of the one
  # where the other writes `xic` and `w.3`; never where no store names its writer.
  defp life_cased_apart?(nil, _config), do: false
  defp life_cased_apart?(by, config), do: life_cased?(by) != life_cased?(config)

  defp life_cased?(config),
    do: Enum.any?(config.programs, fn {_name, p} -> p.source =~ ~r/\bXIC\b|\.\[16#/ end)

  defp life_body(image),
    do:
      Enum.map_join(Enum.sort(image.globals), fn {name, entry} ->
        "global #{name} #{life_entry(entry)}\n"
      end) <>
        Enum.map_join(Enum.sort(image.triggers), fn {name, sample} ->
          "trigger #{name} #{sample}\n"
        end) <> Enum.map_join(Enum.sort(image.instances), &life_instance/1)

  defp life_instance({name, %{program: program, kinds: kinds, values: values}}) do
    lines =
      Enum.map(kinds, fn {path, {:array, kind, dims}} -> {path, life_sized(kind, dims)} end) ++
        Enum.map(values, fn {path, entry} -> {path, life_entry(entry)} end)

    "instance #{name} #{program}\n" <>
      Enum.map_join(Enum.sort_by(lines, &life_order(elem(&1, 0))), fn {path, line} ->
        "#{name}.#{path} #{line}\n"
      end)
  end

  defp life_entry({{:array, type, dims}, list}),
    do: life_sized(type, dims) <> Enum.map_join(List.flatten(list), &" #{&1}")

  defp life_entry({type, value}), do: "#{type} #{value}"

  defp life_sized(word, dims), do: "#{word}[#{Enum.join(dims, ",")}]"

  # Path order: segment by segment, an element by its subscripts' values.
  defp life_order(path), do: Enum.map(String.split(path, "."), &life_segment/1)

  defp life_segment(segment),
    do: life_segment_of(Regex.run(~r/\A([^\[]+)\[([\d,]+)\]\z/, segment), segment)

  defp life_segment_of(nil, segment), do: {segment, []}

  defp life_segment_of([_all, name, subscripts], _segment),
    do: {name, Enum.map(String.split(subscripts, ","), &String.to_integer/1)}

  # The shelf's paths, which the runner restores from its store as the model does; since
  # M6-8's review each element's member of the block `gs[*].j` and the other timer's preset
  # too.
  @life_paths ~w(s1.bins s1.tl[0].acc s1.tl[1].acc s1.tl[0].pre s1.gs[1].go) ++
                ~w(s1.gs[0].j s1.gs[1].j s1.tl[1].pre s1.tl[0].dn g)

  defp life_paths!(%{life: false}), do: :ok

  defp life_paths!(w),
    do:
      for(path <- @life_paths, do: assert(Runner.get(w.runner, path) == Runtime.get(w.rt, path)))

  # The life walk's last write, which a warm start lays over: since M6-8's review the
  # image restated from the model's resource through `get/2`, not taken by
  # `Logex.Runtime.retained/1`, of what the configuration running retains, the changed one's
  # where it runs (`life_changed/1`): `kt` (or `kt2`, or none where unretained), the
  # trigger `g` and its last sample where its task is declared, the count where `keep`
  # retains it, and the shelf's array, timers and block's instances whole, each member but
  # a timer's `last`.
  defp shelved(%{life: false} = w, _rt), do: w
  defp shelved(w, rt), do: %{w | shelf_stored: life_image(rt, w), shelf_by: w.config}

  defp life_image(rt, w) do
    change = w.change || %{kt: nil, k1: nil, s1: nil}

    %{
      configuration: "plant",
      globals: Map.merge(life_kt(change.kt, rt), %{"g" => {:bool, Runtime.get!(rt, "g")}}),
      triggers: life_trigger(w.draws.running.logic, w.g_sample),
      instances:
        Map.merge(
          life_count(kept_count?(change.k1, w.draws.running.keep), change.k1, rt),
          %{"s1" => shelf_image(rt, change.s1)}
        )
    }
  end

  defp life_kt(:plain, _rt), do: %{}
  defp life_kt(:gone, rt), do: %{"kt2" => {:dint, Runtime.get!(rt, "kt2")}}
  defp life_kt(:lint, rt), do: %{"kt" => {:lint, Runtime.get!(rt, "kt")}}
  defp life_kt(nil, rt), do: %{"kt" => {:dint, Runtime.get!(rt, "kt")}}

  defp life_trigger(true, sample), do: %{"g" => sample}
  defp life_trigger(false, _sample), do: %{}

  defp life_count(false, _change, _rt), do: %{}

  defp life_count(true, change, rt),
    do: %{
      "k1" => %{
        program: k1_program(change),
        kinds: %{},
        values: %{"k" => {String.to_atom(count_type(change)), Runtime.get!(rt, "k1.k")}}
      }
    }

  defp k1_program(:keepx), do: "keepx"
  defp k1_program(_change), do: "keep"

  defp shelf_image(rt, change),
    do: %{
      program: "shelf",
      kinds: %{"tl" => {:array, "ton", [2]}, "gs" => {:array, "gate", [2]}},
      values:
        Map.new(shelf_leaves(change), fn {path, type} ->
          {path, {type, Runtime.get!(rt, "s1." <> path)}}
        end)
    }

  defp shelf_leaves(change),
    do:
      [{"bins", {:array, :int, [bins(change)]}}] ++
        for(
          i <- 0..1,
          {m, type} <- [{"acc", :dint}, {"dn", :bool}, {"en", :bool}, {"pre", :dint}],
          do: {"tl[#{i}].#{m}", type}
        ) ++
        for(i <- 0..1, do: {"tl[#{i}].tt", :bool}) ++
        for(
          i <- 0..1,
          {m, type} <- [{"go", :bool}, {"j", String.to_atom(gate_type(change))}],
          do: {"gs[#{i}].#{m}", type}
        )

  # The life walk's configurations: the walk's own, and one changed (`life_changed/1`).
  defp life_configured(d, change, programs) do
    text =
      text(d)
      |> kt_line(change.kt)
      |> String.replace("program k1 keep with fast", k1_line(change.k1))

    types =
      programs
      |> Map.merge(shelf_programs(change))
      |> Map.put("keep", keep_program("keep", kept_count?(change.k1, d.keep), change))
      |> Map.put("keepx", keep_program("keepx", kept_count?(change.k1, d.keep), change))

    {:ok, config} = Configuration.compile("plant", text, types)
    config
  end

  defp kt_line(text, nil), do: text
  defp kt_line(text, :lint), do: String.replace(text, "retain kt dint", "retain kt lint")
  defp kt_line(text, :plain), do: String.replace(text, "retain kt dint", "kt dint")
  defp kt_line(text, :gone), do: String.replace(text, "retain kt dint", "retain kt2 dint")

  defp k1_line(:keepx), do: "program k1 keepx with fast"
  defp k1_line(_change), do: "program k1 keep with fast"

  defp keep_program(name, retain, change) do
    {kt, type} = kept_global(change[:kt])

    {:ok, program} =
      Logex.compile(
        "var_external #{kt} #{type}\nvar #{retain_word(retain)}k #{count_type(change[:k1])}\n" <>
          "add k 1 k\nadd #{kt} 1 #{kt}",
        name: name
      )

    program
  end

  defp kept_global(:lint), do: {"kt", "lint"}
  defp kept_global(:gone), do: {"kt2", "dint"}
  defp kept_global(_change), do: {"kt", "dint"}

  defp retain_word(true), do: "retain "
  defp retain_word(false), do: ""

  defp count_type(:int), do: "int"
  defp count_type(_change), do: "dint"

  # The shelf: an array, an array of timers and an array of a block's instances, each
  # retained whole, run on the panel's `pa`; a change resizes the array, changes one
  # timer's preset or both, or retypes the block's member. Since M6-8's review the member,
  # `j`, is the block's var_output, filled into `j0` and `j1`, which the shelf does not
  # retain, so that `get/2` reads `s1.gs[0].j`, a `var` of a block being hidden outside it;
  # and the second timer and the second gate run on the first timer's done bit, so that the
  # elements of each array hold different values, which a start that put one element's
  # value in another would show.
  defp shelf_programs(change) do
    {:ok, gate} =
      Logex.compile(
        "function_block gate\nvar_input go bool\nvar_output j #{gate_type(change[:s1])}\n" <>
          "xic go add j 1 j",
        name: "gate"
      )

    {p0, p1} = presets(change[:s1])

    {:ok, shelf} =
      Logex.compile(
        "var_input on bool\nvar retain bins int[#{bins(change[:s1])}]\nvar retain tl ton[2]\n" <>
          "var retain gs gate[2]\nvar j0 dint\nvar j1 dint\n" <>
          "xic on add bins[0] 1 bins[0]\nxic on ton tl[0] #{p0}\n" <>
          "xic tl[0].dn ton tl[1] #{p1}\ncal gs[0] on j0\nxic on cal gs[1] tl[0].dn j1",
        name: "shelf",
        types: [gate]
      )

    %{"shelf" => shelf}
  end

  defp gate_type(:every), do: "int"
  defp gate_type(_change), do: "dint"

  defp presets(:preset_one), do: {70, 50}
  defp presets(:preset_all), do: {70, 70}
  defp presets(_change), do: {50, 50}

  defp bins(:resized), do: 3
  defp bins(_change), do: 2

  # ---- the faults ------------------------------------------------------------------------

  # A kind of fault, each kind as likely as another, and then one of its kind.
  defp inject(w) do
    w = settled(w)
    kinds = Enum.group_by(injections(w), &elem(&1, 0))
    injected(pick(kinds[pick([:slow | Enum.sort(Map.keys(kinds))])]), w)
  end

  # Each way `Logex.IO.Sim` fails a read, a report or a write.
  defp read_hows,
    do: [
      {:error, :eio},
      :raise,
      :throw,
      :exit,
      {:value, [0], 2},
      {:value, [7], 1},
      {:value, [4], 70_000},
      {:value, [2], 1.0e39}
    ]

  defp injections(w) do
    devices = ["panel", "drive"]
    hows = read_hows()

    [{:slow, "fast"}, {:stuck, :small}, {:stuck, :big}] ++
      optional(w.config.tasks |> Enum.find(&(&1.name == "slow")), fn _ -> {:slow, "slow"} end) ++
      optional(continuous(w.config), &{:slow, &1}) ++
      optional(continuous(w.config), &{:slow, &1}) ++
      optional(not untimed?(w.config), fn _ -> {:idle} end) ++
      for(device <- devices, do: {:kill, device}) ++
      for(device <- devices, w.hangs, do: {:hang, device}) ++
      for(device <- devices, how <- hows, do: {:read, device, how}) ++
      for(device <- devices, how <- Enum.take(hows, 4), do: {:write, device, how}) ++
      for(device <- devices, w.reports[device], how <- hows, do: {:report, device, how})
  end

  defp injected({:slow, task}, w) do
    ms = slow_ms(task, w)
    :ets.insert(@table, {{self(), :slow, task}, ms})
    w = wait_for_slow(w, task, 60)
    reach(:slow_injected, true)
    checked(w)
  end

  defp injected({:idle}, w) do
    lag = w.idle + pick([1, 1, 2, 5])
    idle_or_clock(lag - w.idle, lag, w)
  end

  defp injected({:stuck, size}, w) do
    :ok = Manual.advance(w.manual, w.poll)
    stuck_after(size, consumed(w))
  end

  defp injected({:kill, device}, w) do
    [pid] = for {^device, pid} <- device_pids(w.runner), do: pid
    Process.exit(pid, :kill)
    w = %{w | fault: {:io, device, {:down, :killed}}, down: MapSet.put(w.down, device)}
    tripped!(until_tripped(w))
  end

  defp injected({:hang, device}, w) do
    [pid] = for {^device, pid} <- device_pids(w.runner), do: pid
    :sys.suspend(pid)

    w = %{
      w
      | fault: {:io, device, :timeout},
        down: MapSet.put(w.down, device),
        hung: Map.put(w.hung, device, now(w))
    }

    hung(rem(div(w.logical, 3), 2), w)
  end

  defp injected({callback, device, how}, w) do
    Sim.fail(w.sims[device], callback, how)
    fault = {:io, device, cause(device, callback, how)}
    w = %{w | fault: fault, failing: failing(callback, fault)}
    fault_acted(callback, device, how, w)
  end

  defp hung(0, w) do
    :ok = Manual.advance(w.manual, w.idle + 2 * w.poll + 2)
    tripped!(consumed(w))
  end

  # Decision 461 (RV-6), restated since its review, by the walk's own state so that no
  # draw moves: the runner's next wake read late by the idle watchdog, a poll period and a
  # millisecond, the devices' polls due meanwhile not yet run. The look at it judges no
  # device, the hung one too, now past the idle watchdog and a poll period unheard, so
  # the runner runs on; the next look, a poll period on, its turn over, trips it. The
  # round the late wake runs, if any, comes at the stall's end (`floor`); one that writes
  # the hung device meets it there, the same trip, and the turn is then not reached.
  defp hung(1, w) do
    k = w.idle + w.poll + 1
    at = runner_wake(Manual.pending(w.manual), w.runner)
    :ets.insert(@table, {{self(), :stall}, k})
    :ok = Manual.advance(w.manual, at - now(w))
    late_looked(consumed(%{w | floor: at + k}))
  end

  # Decision 484 (RV-18), restated: one walk in two where devices may hang, by a stream of
  # its own seeded by each walk (`:rw_late_cap`), so that no other draw moves and no step
  # comes after it, ends, after its last step and before its stop, where the runner runs
  # and no fault is pending, with a device hung while every look is late: a stall of the
  # idle watchdog, a poll period and a millisecond at each of the runner's wakes, the
  # devices' polls due meanwhile delivered at the advance to the next, so that each look
  # gives a turn of its own and the healthy devices are heard in it. The hung one, unheard
  # from its last word, read from the runner as it hangs, trips at the first look that
  # finds it unheard past four times the idle watchdog and a poll period, in that look's
  # turn, and at none before but where a round's write meets it, the same trip; where
  # every look being late left it unjudged until a look came on time.
  defp late_cap_end(1, %{status: :running, fault: nil, round: nil, hangs: true} = w),
    do: cap_hung(for(name <- ["drive", "panel"], not held_back?(name, w), do: name), w)

  defp late_cap_end(_draw, w), do: w

  defp cap_hung([], w), do: w

  defp cap_hung(devices, w) do
    device = Enum.at(devices, cap_drawn(length(devices)) - 1)
    [pid] = for {^device, pid} <- device_pids(w.runner), do: pid
    :sys.suspend(pid)

    w = %{
      w
      | fault: {:io, device, :timeout},
        down: MapSet.put(w.down, device),
        hung: Map.put(w.hung, device, now(w))
    }

    every_late(Map.fetch!(:sys.get_state(w.runner).heard, device), w)
  end

  defp cap_drawn(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_late_cap))
    Process.put(:rw_late_cap, stream)
    drawn
  end

  defp every_late(heard, w) do
    k = w.idle + w.poll + 1
    at = runner_wake(Manual.pending(w.manual), w.runner)
    :ets.insert(@table, {{self(), :stall}, k})
    :ok = Manual.advance(w.manual, at - now(w))
    capped(at + k - heard > 4 * w.idle + w.poll, heard, consumed(%{w | floor: at + k}))
  end

  defp capped(true, _heard, w) do
    reach(:hang_late_cap, true)
    tripped!(w)
  end

  defp capped(false, _heard, %{status: :tripped} = w), do: tripped!(w)

  defp capped(false, heard, w) do
    assert Runner.status(w.runner).latest_wake > w.idle
    every_late(heard, w)
  end

  # Decision 486 (RV-18), restated since RV-18's review: every walk whose watchdogs leave
  # room for it ends, after decision 484's end and before its stop, where the runner runs
  # and no fault is pending, with a step past the idle watchdog of the first task, the
  # fast task or the continuous one, whose own watchdog and the round's leave room for one
  # (idle 400 against the 500 of a task that sets none), the step 401 ms or more and short
  # of each, drawn by a stream of its own seeded by each walk (`:rw_long_step`), so that
  # no other draw moves: the step sets the devices' turn at its end, read from the runner
  # as decision 484's end reads `heard`, so that the next round's look judges no device
  # within a poll period of it but one past the cap; and the line runs on, every device
  # heard at its next poll, the model's rounds as ever. A step of the idle watchdog or
  # less sets none, which the walk does not draw.
  defp long_step_end(%{status: :running, fault: nil, round: nil} = w),
    do: long_stepped(Enum.find(long_rooms(w), &(elem(&1, 1) >= 1)), w)

  defp long_step_end(w), do: w

  defp long_rooms(w) do
    limit = round_limit_of(continuous(w.config), w.config)
    tasks = ["fast" | List.wrap(named_task(continuous(w.config)))]
    for task <- tasks, do: {task, min(watchdog(task, w.config), limit) - w.idle - 1}
  end

  defp named_task(task) when is_binary(task), do: task
  defp named_task(_none), do: nil

  defp round_limit_of(nil, _config), do: 2_147_483_647
  defp round_limit_of(task, config), do: watchdog(task, config)

  defp long_stepped(nil, w), do: w

  defp long_stepped({task, room}, w) do
    ms = w.idle + long_drawn(room)
    before = passes()
    :ets.insert(@table, {{self(), :slow, task}, ms})
    w = wait_for_slow(w, task, 60)
    long_turned(passes() -- before, ms, w)
  end

  defp long_turned([{at, ms}], ms, %{status: :running} = w) do
    assert :sys.get_state(w.runner).turn == at + ms
    reach(:long_step_turn, true)
    :ok = Manual.advance(w.manual, w.poll)
    checked(consumed(w))
  end

  defp long_turned(_passes, _ms, w), do: w

  defp passes,
    do:
      for(
        {{_test, :pass, _n}, passed} <- :ets.match_object(@table, {{self(), :pass, :_}, :_}),
        do: passed
      )

  defp long_drawn(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_long_step))
    Process.put(:rw_long_step, stream)
    drawn
  end

  # Decision 490 (RV-19), restated since RV-19's review: one walk in three, by a stream of
  # its own seeded by each walk (`:rw_late_trip`), so that no other draw moves and no step
  # comes after it, ends, after decision 486's end and before its stop, where the runner
  # runs and no fault is pending, with one late look. The walk first runs the runner to
  # its next wake on time, at `at0`, its look there the runner's last, which the model
  # holds itself; then reads each device's last word, from the runner as decision 484's
  # end reads `heard`, and the devices' polls the clock delivers before the runner's next
  # wake, at `at1`, each a word heard then; hangs one device in two, by the same stream,
  # its polls unheard; and stalls the wake at `at1` by `k`, past the idle watchdog so the
  # look is in its own turn, the devices judged against the cap, four times the idle
  # watchdog and a poll period, drawn so that the device last heard is unheard past the
  # cap or within it by up to a poll period, and a hung one past it. The model's rule:
  # the first device in name order unheard past the cap is named, `{:io, device,
  # :timeout}`, killed, but where the look comes more than the cap after `at0` and every
  # device is unheard past it, the runner's lateness, `{:watchdog, {:late, ms}}`, `ms` the
  # time since `at0`, no device killed by the naming, a hung one by the trip's 0; and no
  # device unheard past the cap trips nothing, however late. The model held no `looked`
  # of its own and drew only every device unheard past the cap (RV-19's review, finding
  # 4).
  defp late_trip_end(1, %{status: :running, fault: nil, round: nil} = w),
    do: late_look(late_trip_drawn(2), 12, w)

  defp late_trip_end(_draw, w), do: w

  # The runner run on, a wake at a time on time, to the first of twelve whose look fits:
  # one walk in two a refresh's, no round due at it, every device then healthy and the
  # stall past the cap, so that the trip's `ms` counts from that look and no round's end
  # (`:late_look_after_refresh`); and in the other one after which a device's poll comes
  # before the runner's next wake, a word heard since the look, so that a look more than
  # the cap after it may find a device heard within the cap. Where none of twelve fits,
  # the twelfth, as drawn.
  defp late_look(kind, n, w) do
    at0 = runner_wake(Manual.pending(w.manual), w.runner)
    refresh = next_at(w) > at0
    :ok = Manual.advance(w.manual, at0 - now(w))
    w = consumed(w)
    late_looked(kind, late_fits?(kind, refresh, w), n, at0, w)
  end

  defp late_fits?(1, refresh, _w), do: refresh
  defp late_fits?(_kind, _refresh, %{status: :running} = w), do: polled_before(w) != %{}
  defp late_fits?(_kind, _refresh, _w), do: true

  defp late_looked(1, true, _n, at0, w), do: late_trip_from(at0, :refresh, w)
  defp late_looked(_kind, true, _n, at0, w), do: late_trip_from(at0, :drawn, w)

  defp late_looked(kind, false, n, _at0, %{status: :running, fault: nil, round: nil} = w)
       when n > 1,
       do: late_look(kind, n - 1, w)

  defp late_looked(_kind, false, _n, at0, w), do: late_trip_from(at0, :drawn, w)

  # Each device's poll the clock delivers before the runner's next wake, by name.
  defp polled_before(w) do
    pids = device_pids(w.runner)

    {before, _wake} =
      Enum.split_while(Manual.pending(w.manual), &(not runner_wake?(&1, w.runner)))

    for {at, pid, {Logex.Runner.Device, :poll, _}} <- before,
        {name, ^pid} <- pids,
        into: %{},
        do: {name, at}
  end

  defp late_trip_from(at0, look, %{status: :running, fault: nil, round: nil} = w) do
    cap = 4 * w.idle + w.poll
    pids = Enum.sort(device_pids(w.runner))
    heard = :sys.get_state(w.runner).heard
    at1 = runner_wake(Manual.pending(w.manual), w.runner)
    polled = polled_before(w)
    {hung, band} = late_case(look, pids, polled)
    unheard = for {name, _pid} <- pids, do: {name, at1 - last_word(name, hung, heard, polled)}
    k = late_stall(band, late_trip_drawn(w.poll), hung, unheard, {cap, at1 - at0})
    assert k > w.idle
    late = for {name, u} <- unheard, do: {name, u + k}
    gap = at1 + k - at0

    expected =
      late_expected(Enum.find(late, &(elem(&1, 1) > cap)), late_all?(late, cap), gap > cap, gap)

    hang(hung, pids)
    :ets.insert(@table, {{self(), :stall}, k})
    w = late_down(expected, hung, at0, %{w | fault: expected})
    :ok = Manual.advance(w.manual, at1 - now(w))
    reach(:late_look_after_refresh, look == :refresh and expected == {:watchdog, {:late, gap}})
    late_tripped(expected, gap > cap, consumed(%{w | floor: at1 + k}))
  end

  defp late_trip_from(_at0, _look, w), do: w

  # After a refresh's look every device healthy and the stall past the cap; otherwise one
  # walk in two every device healthy, the stall within the cap, and in the other a device
  # hung, one whose poll the clock does not deliver before the wake where there is one,
  # and the stall past the cap or within it, each by its draw.
  defp late_case(:refresh, _pids, _polled), do: {nil, 1}
  defp late_case(:drawn, pids, polled), do: late_drawn(late_trip_drawn(2), pids, polled)

  defp late_drawn(1, _pids, _polled), do: {nil, 2}

  defp late_drawn(_draw, pids, polled) do
    {unpolled, polled} = Enum.split_with(pids, fn {name, _pid} -> polled[name] == nil end)
    {late_hung(unpolled ++ polled, length(unpolled)), late_trip_drawn(2)}
  end

  defp runner_wake?({_at, pid, {Runner, :wake, _token}}, runner), do: pid == runner
  defp runner_wake?(_timer, _runner), do: false

  defp late_hung(pids, 0), do: elem(Enum.at(pids, late_trip_drawn(length(pids)) - 1), 0)
  defp late_hung(pids, n), do: elem(Enum.at(pids, late_trip_drawn(n) - 1), 0)

  # A device's last word before the late look: the poll the clock delivers before the
  # runner's wake, if any, and the runner's `heard` otherwise, a hung device's always.
  defp last_word(name, name, heard, _polled), do: Map.fetch!(heard, name)
  defp last_word(name, _hung, heard, polled), do: Map.get(polled, name, Map.fetch!(heard, name))

  # The stall: the device last heard unheard past the cap by 1 to a poll period ms (1), or
  # within it by 0 to a poll period less one (2), the look then more than the cap after
  # the last where a device was heard since it (`span`, the time from the last look to
  # the wake); a hung device always past it.
  defp late_stall(band, j, nil, unheard, {cap, span}),
    do: late_band(band, j, min_unheard(unheard), cap, span)

  defp late_stall(band, j, hung, unheard, {cap, _span}) do
    {_name, u} = List.keyfind(unheard, hung, 0)
    others = List.keydelete(unheard, hung, 0)
    late_hung_band(band, j, u, min_unheard(others), cap)
  end

  defp late_band(1, j, u, cap, _span), do: cap - u + j
  defp late_band(_band, j, u, cap, span) when span > u, do: cap - u - rem(j - 1, span - u)
  defp late_band(_band, j, u, cap, _span), do: cap - u - (j - 1)

  defp late_hung_band(2, _j, u, others, cap) when u > others, do: cap - others
  defp late_hung_band(_band, j, u, others, cap), do: cap - min(u, others) + j

  defp min_unheard([]), do: 0
  defp min_unheard(unheard), do: Enum.min(for {_name, u} <- unheard, do: u)

  defp late_all?(late, cap), do: Enum.all?(late, &(elem(&1, 1) > cap))

  defp late_expected(nil, _all, _past, _gap), do: nil
  defp late_expected(_found, true, true, gap), do: {:watchdog, {:late, gap}}
  defp late_expected({name, _unheard}, _all, _past, _gap), do: {:io, name, :timeout}

  defp hang(nil, _pids), do: :ok
  defp hang(name, pids), do: :ok = :sys.suspend(Map.fetch!(Map.new(pids), name))

  # The model's devices down at the trip: the one named, killed, and a hung one, which the
  # trip's 0 kills where it is not the one named, as any device that does not answer it.
  defp late_down(nil, _hung, _at0, w), do: w

  defp late_down({:io, name, :timeout}, hung, at0, w),
    do: late_hung_down(hung, at0, %{w | down: MapSet.put(w.down, name)})

  defp late_down({:watchdog, {:late, _ms}}, hung, at0, w), do: late_hung_down(hung, at0, w)

  defp late_hung_down(nil, _at0, w), do: w

  defp late_hung_down(hung, at0, w),
    do: %{w | down: MapSet.put(w.down, hung), hung: Map.put(w.hung, hung, at0)}

  defp late_tripped(nil, past, w) do
    reach(:late_look_spared, past)
    checked(w)
  end

  defp late_tripped({:io, _name, :timeout}, past, w) do
    reach(:late_look_names_device, past)
    tripped!(w)
  end

  defp late_tripped({:watchdog, {:late, _ms}}, _past, w), do: tripped!(w)

  defp late_trip_drawn(n) do
    {drawn, stream} = :rand.uniform_s(n, Process.get(:rw_late_trip))
    Process.put(:rw_late_trip, stream)
    drawn
  end

  defp runner_wake(pending, runner),
    do: hd(for {at, pid, {Runner, :wake, _token}} <- pending, pid == runner, do: at)

  defp late_looked(%{status: :tripped} = w), do: tripped!(w)

  defp late_looked(w) do
    reach(:hang_late_turn, true)
    assert Runner.status(w.runner).latest_wake > w.idle
    :ok = Manual.advance(w.manual, w.poll)
    tripped!(consumed(w))
  end

  # Decision 394 (RV-11): one request in two of the idle watchdog's kind, by the lag it
  # drew, so that no draw moves, meets a clock gone wrong instead.
  defp idle_or_clock(1, _lag, w), do: clock_injected(w)

  defp idle_or_clock(_other, lag, w) do
    :ets.insert(@table, [{{self(), :lag}, lag}, {{self(), :lag_from}, :arrival}])
    work = slow_request(rem(div(w.logical, 2), 3), w)
    :ets.insert(@table, {{self(), :lag}, 0})
    # Decision 352 (RV-6): the trip names the runner's own work it was met in, by the
    # function the host called, a status, a get or a get! (RV-6's review, where the walk
    # asked a status alone); the walks meet the slow request too seldom to reach each, so
    # each name is pinned in `trip_test.exs`, and the walk restates the one it makes.
    w = %{w | fault: {:watchdog, {:idle, lag, work}}}
    w = consumed(w)

    # The time the request took passed inside it, the devices' polls on the way waiting
    # for the clock's next advance, which delivers them.
    :ok = Manual.advance(w.manual, 0)
    tripped!(consumed(w))
  end

  # The request slow by the lag, by the walk's own state, so that no draw moves: each is
  # served whole before the trip it meets, so it answers as a running runner does.
  defp slow_request(0, w) do
    assert Runner.status(w.runner).status == :running
    :status
  end

  defp slow_request(1, w) do
    assert {:ok, value} = Runner.get(w.runner, "pa")
    assert value in [0, 1]
    :get
  end

  defp slow_request(2, w) do
    assert Runner.get!(w.runner, "pa") in [0, 1]
    :get!
  end

  # RV-11's review: by the walk's own state, so that no draw moves, one clock gone wrong
  # in three is a device's read alone, the others the runner's own read; the wall clock
  # at a period's write is the life walk's (life_failing/1).
  defp clock_injected(w), do: clock_injected(rem(w.logical, 3), w)

  # A device's own read of the clock gives no time: the device goes down at its next
  # poll, writing its own 0 as it closes, and the runner trips naming the clock, as it
  # does however it finds the device gone; the restart opens the device again.
  defp clock_injected(1, w) do
    names = Enum.sort(Map.keys(w.sims))
    name = Enum.at(names, rem(div(w.logical, 3), length(names)))
    [pid] = for {^name, pid} <- device_pids(w.runner), do: pid
    :ets.insert(@table, {{self(), :bad_device}, {pid, :late}})

    w = %{
      w
      | fault: {:clock, {:now_ms, :late}},
        down: MapSet.put(w.down, name),
        clock_down: name
    }

    :ok = Manual.advance(w.manual, w.poll)
    w = until_tripped(w)
    :ets.delete(@table, {self(), :bad_device})
    reach(:clock_device, true)
    tripped!(consumed(w))
  end

  # The wall clock gives no time as a period's write takes it: the write fails and the
  # runner trips naming the clock, its own write at the trip failing so too, the store
  # as the last write left it; a restart while the wall clock answers so is refused, and
  # once it is mended the walk's restarts restart.
  defp clock_injected(:wall, w) do
    :ets.insert(@table, {{self(), :bad_wall}, :late})
    w = %{w | fault: {:clock, {:wall_ms, :late}}, store_failing: true}
    w = wall_tripped(w, w.period + 100)
    assert Runner.restart(w.runner, :warm) == {:error, {:clock, {:wall_ms, :late}}}
    assert %{status: :tripped, trip: {:clock, {:wall_ms, :late}}} = Runner.status(w.runner)
    :ets.delete(@table, {self(), :bad_wall})
    tripped!(consumed(%{w | store_failing: false}))
  end

  defp clock_injected(_runner_read, w), do: runner_clock_injected(w)

  # The clock moved on a millisecond at a time until a round's step comes and its clock
  # trips the runner (decision 441).
  defp clock_stopped(%{status: :tripped} = w, _left), do: w
  defp clock_stopped(_w, 0), do: flunk("no round's step met the clock gone wrong")

  defp clock_stopped(w, left) do
    :ok = Manual.advance(w.manual, 1)
    clock_stopped(consumed(w), left - 1)
  end

  # The clock moved on a millisecond at a time until the period's write trips the runner.
  defp wall_tripped(%{status: :tripped} = w, _left), do: w
  defp wall_tripped(_w, 0), do: flunk("no period's write tripped the runner")

  defp wall_tripped(w, left) do
    :ok = Manual.advance(w.manual, 1)
    wall_tripped(consumed(w), left - 1)
  end

  # Decision 394 (RV-11): the clock gives the runner no time as it serves a request, which
  # it answers with the last time it refreshed at, and it trips naming the clock as it
  # takes its own notice; a restart while the clock answers so is refused, the runner
  # tripped as it was, and once it is mended the walk's restarts restart.
  defp runner_clock_injected(w), do: runner_clock_injected(rem(div(w.logical, 3), 2), w)

  # Decision 441 (RV-16), restated: half the runner's own reads gone wrong, by the walk's
  # own time, so that no draw moves, come halfway through a round, after its step: the
  # round stops there, publishing as far as it ran, and no device is written its
  # outputs, each device's every write since the round began its last outputs, a poll's
  # write again, or the trip's zeros (mid_round(0, w)); a restart while the clock answers
  # so is refused. The other half are read out of a round (mid_round(2, w)). Since
  # decision 474 (RV-18) a walk now and then ends with a round the clock cuts at its end
  # (mid_round(1, w), round_end_cut/2).
  defp runner_clock_injected(1, w), do: mid_round(0, w)
  defp runner_clock_injected(0, w), do: mid_round(2, w)

  defp mid_round(2, w) do
    :ets.insert(@table, {{self(), :bad_time}, :late})
    w = %{w | fault: {:clock, {:now_ms, :late}}}
    assert %{status: :running} = Runner.status(w.runner)
    w = until_tripped(w)
    assert Runner.restart(w.runner, :warm) == {:error, {:clock, {:now_ms, :late}}}
    assert %{status: :tripped, trip: {:clock, {:now_ms, :late}}} = Runner.status(w.runner)
    :ets.delete(@table, {self(), :bad_time})
    tripped!(consumed(w))
  end

  # Decision 474 (RV-18), restated: a reading gone wrong at a round's end, once every
  # device has been written its outputs: the round publishes its own event with every
  # output, as the devices took them, uncounted, and trips naming the clock, each
  # device's every write since the round began its last outputs, the round's, a poll's
  # write again, or the trip's zeros.
  defp mid_round(1, w) do
    :ets.insert(@table, {{self(), :wrong_at_end}, :late})
    before = writes(w)
    w = clock_stopped(%{w | fault: {:clock, {:now_ms, :late}}, cut_end: true}, 200)
    assert w.cut_written != nil, "no round's end met the clock gone wrong"

    for {name, sim} <- w.sims do
      zeros = Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)
      allowed = [List.last(before[name]), w.cut_written[name], zeros]

      for write <- Enum.drop(Sim.writes(sim), length(before[name])),
          do: assert(write in allowed, "#{name} was written #{inspect(write)}")
    end

    reach(:clock_round_end, true)
    assert Runner.restart(w.runner, :warm) == {:error, {:clock, {:now_ms, :late}}}
    :ets.delete(@table, {self(), :bad_time})
    tripped!(consumed(%{w | cut_end: false, cut_written: nil}))
  end

  defp mid_round(0, w) do
    :ets.insert(@table, {{self(), :wrong_after}, :late})
    before = writes(w)
    w = clock_stopped(%{w | fault: {:clock, {:now_ms, :late}}}, 200)

    for {name, sim} <- w.sims do
      zeros = Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)
      last = List.last(before[name])

      for write <- Enum.drop(Sim.writes(sim), length(before[name])),
          do: assert(write in [last, zeros], "#{name} was written #{inspect(write)}")
    end

    reach(:clock_mid_round, true)
    assert Runner.restart(w.runner, :warm) == {:error, {:clock, {:now_ms, :late}}}
    :ets.delete(@table, {self(), :bad_time})
    tripped!(consumed(w))
  end

  # Decision 474 (RV-18), restated: one walk in three, by a stream of its own seeded by
  # each walk (`:rw_round_end`), ends, after its last step and before its stop, so that no
  # other draw moves and no step after it, with a round the clock cuts at its end, where
  # the runner runs and no fault is pending.
  defp round_end_cut(1, %{status: :running, fault: nil, round: nil} = w), do: mid_round(1, w)
  defp round_end_cut(_draw, w), do: w

  defp end_drawn do
    {drawn, stream} = :rand.uniform_s(3, Process.get(:rw_round_end))
    Process.put(:rw_round_end, stream)
    drawn
  end

  # A write's failure told to the simulated device is acted out on its next write: a
  # round's or a poll's write again, which trips the runner for it. Where a round's major
  # fault trips it first, before its write, the failure meets either the trip's 0, which
  # fails and is passed over, so that the device keeps the outputs last written, or a
  # poll's write again just before it, the device latched by its own fault and written 0,
  # its notice coming to a runner tripped already (M5-15's review): which of the two the
  # walk does not know, the device's poll and the round falling in one advance.
  defp failing(:write, fault), do: fault
  defp failing(_callback, _fault), do: nil

  # A runner stuck in its own work. A round in the poll period the walk passes first may
  # trip it already, a major fault among its steps (M5-15's review: the panel's dint at -4
  # while `pb` is pressed): then no deadline trips it again, a tripped runner keeping its
  # first reason.
  defp stuck_after(_size, %{status: :tripped} = w), do: checked(w)

  defp stuck_after(size, w) do
    k = stuck(size, w)
    :sys.suspend(w.runner)
    :ok = Manual.advance(w.manual, k)
    :sys.resume(w.runner)
    stuck_for(size, %{w | floor: now(w)})
  end

  defp stuck_for(:small, w) do
    reach(:stuck_small, true)
    checked(consumed(w))
  end

  defp stuck_for(:big, w) do
    w = %{w | fault: {:watchdog, {:device, "drive", w.idle + w.poll}}}
    tripped!(consumed(w))
  end

  defp fault_acted(:report, device, _how, w) do
    w = %{w | lossy: MapSet.put(w.lossy, device)}

    {name, {^device, address, _type}} =
      pick(for {_name, {^device, _, :bool}} = input <- Enum.sort(@inputs), do: input)

    {_at, was} = hd(w.timeline[name])
    value = 1 - was
    :ok = Sim.set(w.sims[device], address, value)
    tripped!(consumed(timed_value(w, name, value)))
  end

  defp fault_acted(_callback, _device, _how, w) do
    :ok = Manual.advance(w.manual, w.poll + 1)
    tripped!(consumed(w))
  end

  defp cause(_device, _callback, {:error, reason}), do: {:error, reason}

  defp cause(device, callback, :raise),
    do:
      {:raised,
       "the simulated device #{inspect(device)} raised in #{callback}, as fail/3 told it"}

  defp cause(_device, callback, :throw), do: {:thrown, {Sim, callback}}
  defp cause(_device, callback, :exit), do: {:exited, {Sim, callback}}
  # Decision 399 (RV-11): each address a fault names as the configuration writes it, the
  # device's name, `i` for a reading and the address's fields, `panel.i.0`.
  defp cause(device, _callback, {:value, [0], value}), do: {:bad_value, "#{device}.i.0", value}

  # M5-13: an element of the panel's located array, whose int 70000 does not fit, is a bad
  # value at its own address, refused as any point's is (decision 143); the drive has no
  # input there.
  defp cause("panel", _callback, {:value, [4], value}) do
    reach(:element_misfit, true)
    {:bad_value, "panel.i.4", value}
  end

  # M5-15: a float past a single's range at the drive's real point, as at the panel's dint,
  # is a bad value (decision 166).
  defp cause(device, _callback, {:value, [2], value}) do
    reach(:real_misfit, device == "drive")
    {:bad_value, "#{device}.i.2", value}
  end

  defp cause(device, _callback, {:value, address, _value}),
    do: {:unknown_address, Enum.join([device, "i" | address], ".")}

  # A step slow by about its task's watchdog, or the continuous task's over the round,
  # either side of it; one whose watchdog is far longer is slow by less than the idle
  # watchdog, so that its devices are heard throughout.
  defp slow_ms(task, w) do
    limits =
      for limit <- round_limit(continuous(w.config), w) ++ [watchdog(task, w.config)],
          limit <= 42,
          do: limit

    near(Enum.take(limits, pick([1, 1, 2])))
  end

  defp round_limit(nil, _w), do: []
  defp round_limit(task, w), do: [watchdog(task, w.config)]

  defp near([]), do: :rand.uniform(30)
  defp near(limits), do: max(1, pick(limits) + pick([-2, -1, 0, 1, 2, 3]))

  defp stuck(:small, w), do: :rand.uniform(w.idle - 1)
  defp stuck(:big, w), do: w.idle + w.poll + :rand.uniform(20)

  # A slow task's step is run within its interval, the walk moving the clock on until it is.
  defp wait_for_slow(_w, task, 0), do: flunk("the slow #{task} never ran")

  defp wait_for_slow(w, task, n),
    do: slow_waited(:ets.lookup(@table, {self(), :slow, task}), w, {task, n})

  defp slow_waited([], w, _waiting), do: w

  defp slow_waited([_], %{status: :tripped} = w, {task, _n}) do
    :ets.delete(@table, {self(), :slow, task})
    w
  end

  defp slow_waited([_], w, {task, n}) do
    target = now(w) + 1
    :ok = Manual.advance(w.manual, 1)
    wait_for_slow(missed(consumed(w), target), task, n - 1)
  end

  # The fault tripped the runner for the reason the watchdogs and the faults' rules give.
  defp tripped!(w) do
    assert w.status == :tripped, "#{inspect(w.fault)} did not trip the runner"
    assert w.fault == nil
    checked(w)
  end

  defp until_tripped(%{status: :tripped} = w), do: w

  defp until_tripped(w) do
    receive do
      {:walked, runner, record} when runner == w.runner -> until_tripped(record(w, record))
      {Runner, runner, event} when runner == w.runner -> until_tripped(event(w, event))
    after
      5000 -> flunk("no trip came")
    end
  end

  # ---- the model's stream ----------------------------------------------------------------

  # Every message the runner has sent: a :sys call answered after them marks the end.
  defp consumed(w) do
    :sys.get_state(w.runner)
    drained(w)
  end

  defp drained(w) do
    receive do
      {:walked, runner, record} when runner == w.runner -> drained(record(w, record))
      {Runner, runner, event} when runner == w.runner -> drained(event(w, event))
    after
      0 -> w
    end
  end

  defp logged(w, entry), do: %{w | log: [entry | w.log]}

  # Decision 437 (RV-16): the forces file as a round begins, read by the seam.
  defp record(w, {:on_file, read}), do: %{w | on_file: read}

  # A round begins: the runner gave the core its elapsed time and inputs.
  defp record(w, {:steps, elapsed, inputs, at} = record) do
    assert w.status == :running, "a round ran while tripped: #{inspect(record)}"
    assert w.round == nil
    w = logged(w, record) |> period_round(at, elapsed)
    kind = round_kind(w, inputs)
    timed!(w, kind, elapsed, at)
    inputs!(w, inputs, at)
    on_file!(w, w.on_file)
    {rt, steps} = Runtime.cycle_steps(w.rt, elapsed, inputs)
    {cycled, outputs, events} = Runtime.cycle(w.rt, elapsed, inputs)
    reach(:"round_#{kind}", true)
    reach({:trigger_round, w.doing || :poll}, kind == :trigger)
    {g_sample, g_rise} = g_sampled(w.g_sample, Runtime.get!(w.rt, "g"), w.draws.running.logic)

    %{
      w
      | g_sample: g_sample,
        logical: w.logical + elapsed,
        begun: w.begun + 1,
        round: %{
          at: at,
          rt: rt,
          steps: steps,
          ran: [],
          seen: [],
          took: 0,
          times: [],
          cycled: cycled,
          outputs: outputs,
          expected: events,
          trip: nil,
          g_rise: g_rise
        }
    }
  end

  # M6-6, restated (decision 275): a period's write taken out while running, between two
  # rounds, at or after its due time, of the resource as the last round left it, which the
  # store then holds; the next due time the grid's next after it, from the runner's start.
  defp record(w, {:retained, at} = record) do
    w = logged(w, record)
    assert w.status == :running, "a period's write taken out while tripped"
    assert w.round == nil, "a period's write taken out inside a round"
    assert is_integer(w.due) and at >= w.due, "a period's write at #{at}, due #{inspect(w.due)}"
    reach(:period_written, true)
    reach(:period_in_slot, untimed?(w.config))
    reach(:period_own_wake, not untimed?(w.config) and own_wake?(w.last, at))

    %{period_stored(w) | due: grid_after(w, at), late: 0}
  end

  # Decision 441 (RV-16), restated: a step after which the runner's clock gives no time
  # ends its round there: the step ran, its events and its resource kept, but its time is
  # none the runner could read, so no task's longest run is moved by it, and the round
  # trips naming the clock, no later step run and no output written.
  defp record(w, {:step, task, _ms, :clock} = record) do
    w = logged(w, record)
    %{steps: [{_kind, ^task, _} = step | rest]} = round = w.round
    assert round.trip == nil, "a step ran after #{inspect(round.trip)}"
    {rt, events} = Runtime.cycle_step(round.rt, step)

    %{
      w
      | g_sample: g_stood(task, round.g_rise, w.g_sample),
        round:
          Map.merge(round, %{
            rt: rt,
            steps: rest,
            ran: round.ran ++ events,
            trip: {:clock, {:now_ms, :late}},
            clock: true
          })
    }
  end

  defp record(w, {:step, task, ms} = record) do
    w = logged(w, record)
    %{steps: [{kind, ^task, _} = step | rest]} = round = w.round
    assert round.trip == nil, "a step ran after #{inspect(round.trip)}"
    {rt, events} = Runtime.cycle_step(round.rt, step)
    limit = watchdog(task, w.config)
    trip = major(events) || task_trip(kind == :timed and ms > limit, task, ms, limit)

    %{
      w
      | g_sample: g_stood(task, round.g_rise, w.g_sample),
        longest: Map.update(w.longest, task, ms, &max(&1, ms)),
        round: %{
          round
          | rt: rt,
            steps: rest,
            ran: round.ran ++ events,
            took: round.took + ms,
            times: round.times ++ [{task, ms}],
            trip: trip
        }
    }
  end

  # Decision 350, restated: the trigger `g`'s sample as a round begins, the one its task `l`
  # reads, stands as its last at once, but a rise, which makes `l` run, only once `l`'s
  # step has run; a round a trip stops before it keeps the last sample as it was.
  defp g_sampled(0, 1, logic) when logic != nil, do: {0, true}
  defp g_sampled(_last, sample, _logic), do: {sample, false}

  defp g_stood("l", true, _sample) do
    reach(:rise_stood_at_step, true)
    1
  end

  defp g_stood(_task, _rise, sample), do: sample

  # M5-9, restated (decisions 153 and 160): a step whose run met a major fault trips at its
  # end, for the first, before any later step of its round and before a watchdog.
  defp major(events) do
    Enum.find(events, fn
      {:fault, _task, _instance, %Logex.Fault{severity: :major}} -> true
      _event -> false
    end)
  end

  defp task_trip(true, task, ms, limit), do: {:watchdog, {:task, task, ms, limit}}
  defp task_trip(false, _task, _ms, _limit), do: nil

  # The round's events as the runner published them, the steps' and then its own; and
  # every other event, between rounds.
  defp event(%{round: round} = w, {:round, now, outputs} = event) when round != nil do
    w = logged(w, event)
    reach(:round, true)
    assert round.seen == round.expected
    assert now == w.logical
    round_published(outputs == round.outputs, outputs, w)
  end

  defp event(%{round: round} = w, {:trip, reason} = event) when round != nil do
    w = logged(w, event)
    assert round.seen == round.ran
    expected = round.trip || ended_trip(round.steps, w, round)
    assert reason == expected, "tripped #{inspect(reason)}, the rules give #{inspect(expected)}"
    reach(:trip, true)
    reach(trip_kind(reason), true)
    reach(:rise_kept_by_trip, round.g_rise and w.g_sample == 0)
    w = stepped_all(round, w)
    tripped(%{w | rt: round.rt, round: nil, fault: nil}, reason)
  end

  defp event(%{round: round} = w, event) when round != nil do
    w = logged(w, event)
    reach(elem(event, 0), true)
    %{w | round: %{round | seen: round.seen ++ [event]}}
  end

  defp event(w, {:trip, reason} = event) do
    w = logged(w, event)
    assert reason == w.fault, "tripped #{inspect(reason)}, the fault was #{inspect(w.fault)}"
    reach(:trip, true)
    reach(trip_kind(reason), true)
    tripped(%{w | fault: nil}, reason)
  end

  defp event(w, {:restart, mode} = event) do
    w = logged(w, event)
    reach(:restart, true)
    rt = Runtime.restart(w.rt, mode)

    %{
      w
      | rt: rt,
        g_sample: restart_sample(mode, w.g_sample),
        status: :running,
        trip: nil,
        first: true,
        floor: nil,
        down: MapSet.new(),
        hung: %{},
        zeroed: %{},
        unzeroed: MapSet.new(),
        maybe: nil,
        retry_once: nil,
        clock_down: nil,
        logic: logic_values(w.config, rt)
    }
  end

  defp event(w, {:edit, _step, _report} = event) do
    w = logged(w, event)
    reach(:edit, true)
    assert [^event | rest] = w.expect
    %{w | expect: rest}
  end

  defp event(_w, event), do: flunk("an event outside a round: #{inspect(event)}")

  defp round_published(true, outputs, %{cut_end: true} = w), do: cut_ended(w, outputs)
  defp round_published(true, outputs, w), do: round_ended(w, outputs)

  # Decision 474 (RV-18), restated: a round a device's write cut, the fault the walk
  # injected at that device, a write told to fail, a hang or a kill, publishes its own
  # event with the outputs of every device its writes reached, each device before the
  # failing one in name order, where it published none; its trip follows.
  defp round_published(false, outputs, %{fault: {:io, name, _cause}} = w) do
    reached = for {device, points} <- @outputs, device < name, {_at, global} <- points, do: global
    assert outputs == Map.take(w.round.outputs, reached)
    reach(:round_cut_published, true)
    w
  end

  defp round_published(false, outputs, w),
    do: flunk("a round published #{inspect(outputs)} cut by #{inspect(w.fault)}")

  # A trip after every step of a round ran: the continuous task's watchdog over the round,
  # or a device's fault as the round's outputs were written.
  defp ended_trip([], w, round), do: round_trip(w, round) || w.fault
  defp ended_trip(_steps, _w, _round), do: nil

  # Decision 441 (RV-16): a round its clock stopped never timed itself.
  defp stepped_all(%{clock: true}, w), do: w
  defp stepped_all(round, w), do: all_steps(round.steps, w, round.took)

  defp all_steps([], w, took), do: %{w | longest: continuous_ran(w, took)}
  defp all_steps(_steps, w, _took), do: w

  defp tripped(w, reason) do
    w = stored_at(w, w.rt)

    written =
      Map.new(w.sims, fn {name, _sim} ->
        {name, zeroed_unless_down(MapSet.member?(w.down, name), name, %{w | trip: reason})}
      end)

    maybe = maybe_unzeroed(w, reason)

    %{
      w
      | status: :tripped,
        trip: reason,
        written: written,
        failing: nil,
        unzeroed: w.down,
        maybe: maybe,
        sure: false,
        retry_once: maybe,
        zero_refused: false,
        tripped_at: now(w)
    }
  end

  # Decision 262, restated: status/1 names each device whose outputs are not known to be
  # 0, every device down at the trip; and a device whose write the walk made fail, where a
  # round's major fault tripped first, either took that failure with the trip's 0, so that
  # it is named and its poll writes the 0 again, once, the failure told only once, or with
  # its poll's write again just before, latched by its own fault and written 0: which, the
  # walk does not know until a poll period has passed since the trip, when it is 0 and
  # named no more.
  defp maybe_unzeroed(%{failing: {:io, name, _cause} = fault, down: down}, reason)
       when reason != fault,
       do: kept_up(MapSet.member?(down, name), name)

  defp maybe_unzeroed(_w, _reason), do: nil

  defp kept_up(true, _name), do: nil
  defp kept_up(false, name), do: name

  # RV-11's review: a device a clock gone wrong for it took down wrote its own 0 as it
  # closed (decision 394).
  defp zeroed_unless_down(true, name, %{clock_down: name}),
    do: Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)

  defp zeroed_unless_down(true, name, w), do: Map.get(w.written, name)

  defp zeroed_unless_down(false, name, %{failing: {:io, name, _cause} = fault} = w)
       when w.trip != fault,
       do: {:either, [Map.get(w.written, name), zeroed_unless_down(false, name, nil)]}

  defp zeroed_unless_down(false, name, _w),
    do: Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)

  # Decision 233, restated: an index fault reads every subscript in a tuple, here the one
  # subscript of the panel's dint into a `dint[4]`, outside 0 to 3.
  defp trip_kind({:fault, _task, _instance, %Logex.Fault{kind: :index_out_of_range} = fault}) do
    assert {i} = fault.read
    assert i not in 0..3
    {:trip, :index_out_of_range}
  end

  defp trip_kind({:fault, _task, _instance, %Logex.Fault{kind: kind}}), do: {:trip, kind}
  defp trip_kind({:watchdog, {kind, _, _, _, _}}), do: {:trip, kind}
  defp trip_kind({:watchdog, {kind, _, _, _}}), do: {:trip, kind}
  defp trip_kind({:watchdog, {kind, _, _}}), do: {:trip, kind}
  defp trip_kind({:watchdog, {kind, _}}), do: {:trip, kind}
  defp trip_kind({:clock, {:now_ms, _answer}}), do: {:trip, :clock}
  defp trip_kind({:clock, {:wall_ms, _answer}}), do: {:trip, :clock_wall}
  defp trip_kind({:io, _device, cause}) when is_atom(cause), do: {:trip, cause}
  defp trip_kind({:io, _device, cause}), do: {:trip, elem(cause, 0)}

  # A round that ran whole: the resource cycle/3 gives, its outputs written to every device
  # that is up, and the logic's triggers sampled for the next.
  # Decision 474 (RV-18), restated: a round the clock cut at its end, every device written
  # its outputs, is no round run: its count, its plan and the share's count stand as they
  # were, its continuous run timed before its writes; its outputs are the devices'.
  defp cut_ended(w, outputs) do
    round = w.round
    assert round.steps == [] and round.trip == nil
    assert round_trip(w, round) == nil
    assert round.rt == round.cycled
    written = round_written(outputs)

    %{
      w
      | rt: round.cycled,
        round: nil,
        outputs: outputs,
        written: written,
        cut_written: written,
        longest: continuous_ran(w, round.took)
    }
  end

  defp round_written(outputs),
    do:
      Map.new(@outputs, fn {device, points} ->
        {device, Map.new(points, fn {address, global} -> {address, outputs[global]} end)}
      end)

  defp round_ended(w, outputs) do
    round = w.round
    assert round.steps == [], "a round ended with steps left: #{inspect(round.steps)}"
    assert round.trip == nil, "no trip came where one was due: #{inspect(round.trip)}"
    assert round_trip(w, round) == nil, "no trip came where the round outlasted its watchdog"
    assert round.rt == round.cycled
    {logic, changed} = logic_changed(w, round.cycled)
    reach(:logic_round, changed)

    written =
      Map.new(@outputs, fn {device, points} ->
        {device, Map.new(points, fn {address, global} -> {address, outputs[global]} end)}
      end)

    %{
      w
      | rt: round.cycled,
        round: nil,
        rounds: w.rounds + 1,
        outputs: outputs,
        written: written,
        first: false,
        floor: nil,
        logic: logic,
        last: %{at: round.at, took: round.took, again: changed},
        longest: continuous_ran(w, round.took),
        share: shared(untimed?(w.config), w.share, round.took, slots_of(w.overhead))
    }
  end

  # Decisions 396 and 442, restated: with no untimed program each round counts whole, a
  # millisecond at least, and the round that completes C ms of them brings the slot,
  # which begins the count again; one that finds nothing queued stays open until a
  # request takes it, and one that finds the walk's waiting request serves it and
  # closes. A request queued is answered by the round it waited for in any case. With
  # untimed programs the walk sends no call while a round is owed, and counts nothing.
  defp shared(true, share, _took, _c), do: %{share | queued: false}

  defp shared(false, %{used: used} = share, took, c) when used + max(took, 1) >= c,
    do: %{used: 0, open: not share.queued, queued: false}

  defp shared(false, share, took, _c),
    do: %{share | used: share.used + max(took, 1), queued: false}

  defp slots_of(p), do: max(1, round((100 - p) / p))

  defp round_trip(w, round), do: round_over(continuous(w.config), round, w)

  defp round_over(nil, _round, _w), do: nil

  defp round_over(task, round, w),
    do: over(round.took > watchdog(task, w.config), task, round, w)

  defp over(false, _task, _round, _w), do: nil

  defp over(true, task, round, w),
    do: {:watchdog, {:round, task, round.took, watchdog(task, w.config), round.times}}

  defp continuous_ran(w, took), do: longest_round(continuous(w.config), w.longest, took)

  defp longest_round(nil, longest, _took), do: longest
  defp longest_round(task, longest, took), do: Map.update(longest, task, took, &max(&1, took))

  # ---- the rules restated ----------------------------------------------------------------

  defp untimed?(%Configuration{tasks: tasks, instances: instances}) do
    timed = for %Configuration.Task{continuous: false, name: name} <- tasks, do: name
    Enum.any?(instances, &(&1.task not in timed))
  end

  defp continuous(config), do: continuous(untimed?(config), config)
  defp continuous(false, _config), do: nil

  defp continuous(true, config),
    do: Enum.find_value(config.tasks, :none, &named_continuous/1)

  defp named_continuous(%{continuous: true, name: name}), do: name
  defp named_continuous(_task), do: nil

  defp watchdog(:none, _config), do: 500

  defp watchdog(task, config),
    do: Configuration.watchdog(Enum.find(config.tasks, &(&1.name == task)))

  defp longest(longest, config),
    do:
      Map.merge(
        Map.new(Enum.map(config.tasks, & &1.name) ++ List.wrap(continuous(config)), &{&1, 0}),
        longest
      )

  defp triggers(config),
    do: for(%{single: single} <- config.tasks, Map.has_key?(@inputs, single || ""), do: single)

  defp logic_values(config, rt),
    do:
      Map.new(
        for(
          %{single: single} <- config.tasks,
          single != nil,
          not Map.has_key?(@inputs, single),
          do: {single, Runtime.get!(rt, single)}
        )
      )

  defp logic_changed(w, rt) do
    now = Map.new(w.logic, fn {name, _} -> {name, Runtime.get!(rt, name)} end)
    {now, now != w.logic}
  end

  # A round is the first after a start or a restart, a trigger's (a change of an event
  # task's trigger, from its device or a force, at once), or the schedule's.
  defp round_kind(%{first: true}, _inputs), do: :first

  defp round_kind(w, inputs) do
    changed =
      Enum.any?(triggers(w.config), fn name ->
        Map.has_key?(inputs, name) and inputs[name] != Runtime.get!(w.rt, name)
      end)

    due_to(changed)
  end

  defp due_to(true), do: :trigger
  defp due_to(false), do: :scheduled

  defp timed!(_w, :first, elapsed, _at), do: assert(elapsed == 0)

  defp timed!(w, kind, elapsed, at) do
    assert elapsed == at - w.last.at, "a round's elapsed time is the time since the last"
    scheduled!(kind, w, at)
  end

  defp scheduled!(:trigger, _w, _at), do: :ok

  defp scheduled!(:scheduled, w, at),
    do: assert(at == next_at(w), "a round at #{at}, the schedule's at #{inspect(next_at(w))}")

  # When the next scheduled round comes: back to back while untimed programs exist or
  # logic changed a trigger (decisions 122 and 123), else the next periodic due time; never
  # before the last round ended, nor before a step it waited behind.
  defp next_at(%{last: last} = w) do
    again = untimed?(w.config) or last.again
    gap = earliest(back_to_back(again, last.took), due_in(Runtime.next_due_in(w.rt)))
    planned(gap, last, w.floor)
  end

  defp back_to_back(false, _took), do: nil
  defp back_to_back(true, took), do: max(took, 1)

  defp due_in(:infinity), do: nil
  defp due_in(ms), do: ms

  defp earliest(nil, other), do: other
  defp earliest(one, nil), do: one
  defp earliest(one, other), do: min(one, other)

  defp planned(nil, _last, _floor), do: nil
  defp planned(gap, last, floor), do: max(last.at + max(gap, last.took), floor || 0)

  # After the clock moved, no scheduled round is left owed up to the advance's target:
  # one due later, after time passed inside a step, waits for the next advance.
  defp missed(%{status: :running, last: last} = w, target) when last != nil do
    at = next_at(w)
    assert at == nil or at > target, "a round due at #{at} had not come by #{target}"
    w
  end

  defp missed(w, _target), do: w

  # Each input point as the round reads it: a force's value, exactly; a reporting
  # device's as it is now; and a read device's as it was within two poll periods, and the
  # time passed inside steps while it was read, of now.
  defp inputs!(w, inputs, at) do
    for {name, value} <- w.forces, do: assert(inputs[name] == value)

    passes = for {_key, pass} <- :ets.match_object(@table, {{self(), :pass, :_}, :_}), do: pass

    for {name, {device, _address, type}} <- @inputs, not Map.has_key?(w.forces, name) do
      value = Map.get(inputs, name, Runtime.get!(w.rt, name))
      to = min(at, Map.get(w.hung, device, at))
      held = held(w.timeline[name], to - window(w, device, passes, to), to) ++ unforcing(w, name)

      assert read_as?(type, held, value),
             "#{name} read #{inspect(value)} at #{at}, held #{inspect(held)}"
    end
  end

  # Decision 437 (RV-16), restated: a force is in effect from the first round after its
  # write lands and in none before, so that every round reads a force only once the file
  # holds it (decision 117): as each round begins the file holds exactly the forces the
  # round reads, in its own words, a line each, however its lines end (decision 410). A
  # file a start or a restart could not read is no set the runner holds (decision 390):
  # while one stands nothing is asserted of it; with no forces file there is none.
  defp on_file!(%{file: nil}, nil), do: :ok
  defp on_file!(%{unread: {_file, _reason}}, _read), do: :ok

  defp on_file!(w, {:ok, text}) do
    held =
      for line <- String.split(text, ["\r\n", "\r", "\n"], trim: true), into: %{} do
        [name, value] = String.split(line, " ")
        {name, value}
      end

    assert held == Map.new(w.forces, fn {name, value} -> {name, "#{value}"} end),
           "a round read #{inspect(w.forces)}, the file holding #{inspect(text)}"

    reach(:forces_on_file, map_size(w.forces) > 0)
  end

  defp on_file!(%{forces: forces}, {:error, :enoent}) when map_size(forces) == 0, do: :ok

  # A real point's reading by value, its device's 0 and the 0.0 the resource holds one
  # reading (M5-15); every other point's exactly, so that a float at an integer or a bool
  # point is no reading of it (M5-15's review).
  defp read_as?(type, held, value) when type in [:real, :lreal],
    do: Enum.any?(held, &(&1 == value))

  defp read_as?(_type, held, value), do: value in held

  # Each trigger an unforce of all changes is its own round, reading those after it as
  # they were, forced (decision 138).
  defp unforcing(w, name), do: List.wrap(w.unforcing[name])

  # A start's and a restart's first round reads every device as it is then (decision 142).
  defp window(%{first: true}, _device, _passes, _to), do: 0

  defp window(w, device, passes, to),
    do: reported(w.reports[device] and not MapSet.member?(w.lossy, device), w, passes, to)

  # A read device's last read is within a poll period, or two where a read failed, of
  # now, and the time passed inside steps while it was read: each pass that ended within
  # that window held its polls back for as long as it passed, which widens the window in
  # turn.
  defp reported(true, _w, _passes, _to), do: 0
  defp reported(false, w, passes, to), do: allowed(2 * w.poll + 1, 2 * w.poll + 1, passes, to)

  defp allowed(window, read, passes, to) do
    passed = for {at, ms} <- passes, at + ms > to - window, reduce: 0, do: (sum -> sum + ms)
    widened(read + passed, window, read, passes, to)
  end

  defp widened(window, window, _read, _passes, _to), do: window
  defp widened(wider, _window, read, passes, to), do: allowed(wider, read, passes, to)

  defp held(timeline, from, to) do
    {within, before} = Enum.split_while(timeline, fn {at, _} -> at > from end)
    {_at, then} = List.first(before, {0, 0})
    [then | for({at, value} <- within, at <= to, do: value)]
  end

  # Decision 287: a device whose 0 was taken killed while the runner is tripped is named in
  # status/1's `unzeroed` until a restart opens it again, as one down at the trip is. One
  # whose 0 the walk does not yet know taken is left alone, and with none up it is a wait.
  defp killed_tripped(w) do
    w.sims
    |> Map.keys()
    |> Enum.sort()
    |> Enum.reject(&(MapSet.member?(w.down, &1) or &1 == w.maybe))
    |> killed_while_tripped(w)
  end

  defp killed_while_tripped([], w), do: wait(w, :rand.uniform(6))

  defp killed_while_tripped(up, w) do
    device = pick(up)
    [pid] = for {^device, pid} <- device_pids(w.runner), do: pid
    ref = Process.monitor(pid)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, _, :killed}, 5000
    reach(:down_while_tripped, true)

    checked(
      consumed(%{
        w
        | down: MapSet.put(w.down, device),
          unzeroed: MapSet.put(w.unzeroed, device)
      })
    )
  end

  # M6-8: a period's write while the store's writes fail leaves the last write the store's.
  defp period_stored(%{store_failing: true} = w), do: %{w | failed_seen: true}

  defp period_stored(w), do: shelved(%{w | stored: restated_in(w, w.rt), by_period: true}, w.rt)

  # ---- the checks after every step -------------------------------------------------------

  # A round owed is run before a host's call, which would otherwise wait for the share's
  # slot (decision 131); and since decision 396 (RV-11), with no untimed program, a
  # periodic round due, which a host's call would otherwise wait for, as for the slot.
  defp settled(%{status: :running, last: last} = w) when last != nil do
    owed(next_at(w) <= now(w), w)
  end

  defp settled(w), do: w

  defp owed(false, w), do: w

  defp owed(true, w) do
    reach(:owed_periodic, not untimed?(w.config))
    waiting(not untimed?(w.config) and own(2) == 1, w)
  end

  defp waiting(false, w) do
    :ok = Manual.advance(w.manual, 0)
    settled(consumed(w))
  end

  # Decision 396 (RV-11), restated: with no untimed program a host's call made while a
  # periodic round is due waits for it, unanswered until the advance that delivers its
  # wake, and is answered after it, by the walk's own stream so that no draw moves.
  defp waiting(true, w) do
    request = :gen_server.send_request(w.runner, :status)
    :sys.get_state(w.runner)
    took_slot(w.share.open, request, w)
  end

  # Decision 442 (RV-16), restated: a slot that found nothing queued is open, and the call
  # made while the round is due takes it, answered at once, ahead of the round, the slot
  # closed behind it, so that a second call made then waits for the round; with none open
  # the call waits for the round, as decision 396 has it.
  defp took_slot(true, request, w) do
    assert {:reply, status} = :gen_server.wait_response(request, 0)
    assert status.rounds == w.rounds
    reach(:open_slot_taken, true)
    second = :gen_server.send_request(w.runner, :status)
    :sys.get_state(w.runner)
    took_slot(false, second, %{w | share: %{w.share | open: false}})
  end

  defp took_slot(false, request, w) do
    assert :gen_server.wait_response(request, 0) == :timeout
    before = w.rounds
    :ok = Manual.advance(w.manual, 0)
    w = settled(consumed(%{w | share: %{w.share | queued: true}}))
    assert {:reply, status} = :gen_server.wait_response(request, 5000)
    assert status.rounds > before and status.rounds <= w.rounds
    reach(:waited_periodic, true)
    w
  end

  defp checked(w) do
    w = settled(w)
    assert w.round == nil
    assert w.expect == []
    status = Runner.status(w.runner)

    assert Map.take(status, [:status, :trip, :rounds, :now, :overlaps, :forces, :edit]) == %{
             status: w.status,
             trip: w.trip,
             rounds: w.rounds,
             now: w.logical,
             overlaps: Runtime.overlaps(w.rt),
             forces: w.forces,
             edit: stage_of(w.edit)
           }

    assert status.runs ==
             Map.new(w.longest, fn {task, ms} -> {task, {ms, watchdog(task, w.config)}} end)

    # Decision 390: the forces file a start or a restart could not read, named until a
    # force's write lands or a restart reads it. Decision 391: the set a force's write
    # past its limit held, which no walk's write is, the disk healthy and its limit of
    # real time, so none (RV-11's review). Decision 440 (RV-16): each key always there,
    # nil where nothing stands, and the store's report's `unknown` so. Decision 466
    # (RV-18): `forcing`, the set a write that is out holds, always there, nil at every
    # check, every force the walk asks answered before it checks.
    assert Map.fetch!(status, :forces_unread) == w.unread
    # Decision 600 (RV-34): every set a cut write held, newest first, [] where none.
    assert Map.fetch!(status, :forces_unknown) == w.forces_unknown
    assert Map.fetch!(status, :forcing) == nil
    retain_keys!(status.retain)

    for path <- @paths, do: assert(Runner.get(w.runner, path) == Runtime.get(w.rt, path))
    life_paths!(w)

    w = unzeroed!(w, status.unzeroed)

    for {name, sim} <- w.sims, Map.has_key?(w.written, name) do
      assert Sim.outputs(sim) in outputs_of(w.written[name]), "#{name}'s outputs"
    end

    zeroed_once(w)
  end

  defp outputs_of({:either, outputs}), do: outputs
  defp outputs_of(outputs), do: [outputs]

  # Decision 440 (RV-16): a store's report holds `unknown` always, nil or a file's path.
  defp retain_keys!(nil), do: :ok
  defp retain_keys!(%{unknown: unknown}) when unknown == nil or is_binary(unknown), do: :ok

  # Decision 262: the devices status/1 names while tripped, none while running.
  defp unzeroed!(%{status: :running} = w, named) do
    assert named == []
    w
  end

  defp unzeroed!(%{maybe: nil} = w, named) do
    assert named == Enum.sort(w.unzeroed)
    reach(:unzeroed_named, named != [])
    w
  end

  defp unzeroed!(%{maybe: name} = w, named),
    do: unzeroed_by(now(w) - w.tripped_at >= w.poll, name, w, named)

  # Right after a refused restart whose 0 the walk made fail, before any poll, it is named.
  defp unzeroed_by(false, name, %{sure: true} = w, named) do
    assert named == Enum.sort(MapSet.put(w.unzeroed, name))
    %{w | sure: false}
  end

  defp unzeroed_by(false, name, w, named) do
    assert named in [Enum.sort(w.unzeroed), Enum.sort(MapSet.put(w.unzeroed, name))]
    w
  end

  defp unzeroed_by(true, name, w, named) do
    assert named == Enum.sort(w.unzeroed), "#{name}'s 0 not taken a poll period on"
    zeros = Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)
    %{w | maybe: nil, written: Map.put(w.written, name, zeros)}
  end

  # Every output written 0 once at a trip, and nothing after it until a restart, but the
  # one write of 0 again a poll makes where the trip's 0 was not taken (decision 262).
  defp zeroed_once(%{status: :tripped} = w) do
    counts = Map.new(w.sims, fn {name, sim} -> {name, length(Sim.writes(sim))} end)

    w =
      Enum.reduce(w.zeroed, w, fn {name, count}, w ->
        rezeroed(counts[name] - count, name, w)
      end)

    %{w | zeroed: Map.merge(counts, w.zeroed)}
  end

  defp zeroed_once(w), do: w

  defp rezeroed(0, _name, w), do: w

  defp rezeroed(1, name, %{retry_once: name} = w) do
    zeros = Map.new(Map.fetch!(@outputs, name), fn {address, _} -> {address, 0} end)
    assert List.last(Sim.writes(w.sims[name])) == zeros, "#{name} was written while tripped"
    reach(:zero_retried, true)
    %{w | retry_once: nil, zeroed: Map.update!(w.zeroed, name, &(&1 + 1))}
  end

  defp rezeroed(_more, name, _w), do: flunk("#{name} was written while tripped")

  defp reach(name, true),
    do: Process.put(:runner_reach, MapSet.put(Process.get(:runner_reach), name))

  defp reach(_name, _false), do: :ok
end

defmodule Logex.ApiContractTest.LifeWalk do
  @moduledoc """
  M6-8: the runner walk's life walk (`Logex.ApiContractTest.RunnerWalk.life_walks/1`,
  whose comment gives it whole), the runner's store across every end and start, a module
  of its own so that it runs beside the runner walk rather than after it.
  """
  use ExUnit.Case, async: true

  # A device or a runner the walk kills is reported by its process as it goes down.
  @moduletag :capture_log

  setup_all do
    Logex.ApiContractTest.RunnerWalk.table()
  end

  # Its time limit is a guard against a hang, which the walk does not assert: 900 s,
  # twelve times its 74 s alone, about half of them its own real-time waits. M6-8's review
  # set 300 s on a walk of some 12 s alone; grown since, it passed 300 s at a load average
  # near 18 on 4 cores, and under 18 busy loops ran 485 s to its end, every check passed.
  @tag :tmp_dir
  @tag timeout: 900_000
  test "the runner's store across every end and start: each warm start the last write, a " <>
         "cold one none, a failed write none, and a changed configuration's drops",
       %{tmp_dir: dir} do
    Logex.ApiContractTest.RunnerWalk.life_walks(dir)
  end
end
