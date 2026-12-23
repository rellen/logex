Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.ResourceWalk do
  @moduledoc """
  Configurations run as resources, over seeded random configurations and random host
  calls, under `api_contract_test.exs`'s contract.

  M2-1: a fourth walk runs configurations as resources, through `start/1`, `cycle/3`,
  `get/2`, `next_due_in/1`, `overlaps/1` and `restart/2`. Every accepted cycle is checked
  against a model that restates the scheduler's rules and scans each instance through
  `call/4` alone, and against an oracle that knows nothing of how due tasks are found:
  every period of a task up to now is either run or counted as missed. Every host mistake
  is refused with a documented message, a configuration started with one mistake is
  refused whether the mistake is the host's or one a text could make, and every accepted
  call is made twice and gives the same result. Its reach covers every refusal and what
  the scheduler must be seen to do.

  M2-6: the same walk draws event tasks, a task with a single alone or with an interval
  too, beside periodic ones, its trigger an input point, an output point read back or an
  unlocated global a connection drives. Its model restates decision 39 in phase points
  from each task's anchor, and its oracle counts the skipped ones: every period of a task
  with an interval up to now is run, counted as missed, or skipped under a high trigger.
  Oracles that know only each trigger's samples, read from outside before each cycle,
  check that a task with a single alone runs exactly on the rising edges of its trigger,
  one with an interval too on every edge, never while its trigger stays 1 and at most once
  a cycle, and that tasks run in priority order. A configuration started with a single
  that is no name, or that names no bool global, or with an event task's interval of 0, is
  refused, and the reach covers each kind of edge, skip and late cycle (decisions 50 to 52).
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    config_inputs config_operation
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Instance, Runtime, Scan, Tag}
  import Logex.ApiContract.Helper

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # ---- M2-1: the walk over a configuration -----------------------------------------------

  # The refusals of a resource's calls, by the words that tell their kinds apart. Each line
  # of a refusal is one problem, and each must be one of these: the first whose words it
  # holds, so an instance's unknown tag, "is a program instance of `motor`, which declares
  # no", is told from the instance named whole by coming first.
  @config_refusals [
    {:runtime, "expected a %Logex.Runtime{} from Logex.Runtime.start/1"},
    {:elapsed, "elapsed_ms must be"},
    {:inputs, "inputs must be a map of input-point names"},
    {:key, "is not a point name"},
    {:output_point, "is an output point"},
    {:unlocated, "is a global with no location"},
    {:reaches, "reaches into the program instance"},
    {:no_point, "is not an input point"},
    {:bool, "is a bool: only 0 or 1 fit"},
    {:dint, "is a dint: its value must be an integer"},
    {:dint_range, "is outside -2147483648 to 2147483647"},
    # M5-8: a word point's value, an integer from 0 to 65535 (decision 156).
    {:word_range, "is a word: "},
    {:path, "is not an access path"},
    {:neither, "is neither a global nor a program instance"},
    {:too_deep, "goes too deep"},
    {:instance_key, "`, not an input point"},
    {:task, "is a task, not"},
    {:configuration, "is the configuration's name"},
    {:no_tag, "which declares no"},
    {:whole_instance, "is a program instance of `"},
    {:whole_block, "an access path names one of its members"},
    {:internal_member, "an access path reads only its public members"},
    {:no_member, "is not a member of"},
    {:mode, "restart takes :cold or :warm"},
    # start/1 checks its configuration again: a host's mistake that check/1 raises, or a
    # diagnostic it gives, formatted.
    {:fractional, "a priority is 0, the highest, to 65535, found 1.5"},
    {:priority, "a priority is 0 to 65535, and 0 is the highest"},
    # M2-6: a task's single, a bool global's name, as a host gives one or a text could; an
    # event task's interval of 0 is told so before any other's, whose words its own share.
    {:single_interval, "a task that runs only on the rising edges of its single"},
    {:interval, "an interval is at least 1 ms"},
    {:single_host, "a single is a bool global's name, or nil for none"},
    {:single_dint, "is a dint: a single is a bool global"},
    {:single_unknown, "the single of `t9`: no global"},
    {:lines, "a configuration's lines are all nil"},
    {:line, "a line is a positive integer"}
  ]

  # What the walk must see the scheduler do, at least once each.
  @config_reach [
    :ran_task,
    :ran_taskless,
    :overlap,
    :overlap_many,
    :no_task_due,
    :elapsed_zero,
    :priority_order,
    :due_time_order,
    :read_back,
    :constant,
    :copy_out_seen,
    :first_scan_ons,
    :timer_done,
    :infinity,
    :restart,
    :image_kept,
    # M2-6: event tasks, alone and with an interval.
    :edge_event,
    :edge_both,
    :held_skip,
    :late_edge_skip,
    :falling_due,
    :first_cycle_edge,
    :restart_refire,
    :logic_trigger,
    :overlap_under_single,
    :tie_event_periodic,
    # M5-8: a word's bit read through a connection, at a point or not.
    :word_bit,
    # Decision 350: a round cut after its first step, as a trip cuts it, keeping back the
    # rise of a task whose step it did not run.
    :cut_rise_kept
  ]

  # The program types a configuration of the walk draws from: a contact, a latch, a timer
  # with a dint preset and output, and a one-shot.
  @types %{
    "relay" => "var_input in bool\nvar_output out bool\nxic in ote out",
    "latch" =>
      "var_input set bool\nvar_input reset bool\nvar_output q bool\nxic set otl q\nxic reset otu q",
    "timer" =>
      "var_input go bool\nvar_input sp dint\nvar_output done bool\nvar_output acc dint\n" <>
        "var t1 ton\nxio go move sp t1.pre\nxic t1.dn ote done\nmove t1.acc acc\nxic go ton t1 30",
    "pulse" => "var_input in bool\nvar_output out bool\nvar s bool\nxic in ons s ote out",
    # M5-8: a word's bit 3 read by a contact and its low byte masked into a word.
    "bits" =>
      "var_input w word\nvar_output out bool\nvar_output lo word\nxic w.3 ote out\n" <>
        "and w 16#00ff lo"
  }

  # The globals: input points, output points and unlocated globals, bool and dint, and
  # since M5-8 a word at each kind of point and one unlocated.
  @points [
    {"i0", :bool, "panel.i.0"},
    {"i1", :bool, "panel.i.1"},
    {"i2", :bool, "panel.i.2"},
    {"d0", :dint, "drive.i.0"},
    {"o0", :bool, "panel.q.0"},
    {"o1", :bool, "panel.q.1"},
    {"o2", :bool, "panel.q.2"},
    {"a0", :dint, "drive.q.0"},
    {"g0", :bool, nil},
    {"g1", :bool, nil},
    {"n0", :dint, nil},
    {"w0", :word, "drive.i.1"},
    {"w1", :word, "drive.q.1"},
    {"wn", :word, nil}
  ]

  # The one global with an initial value, which a restart puts back.
  @initials %{"n0" => 7}

  # The bool globals a task's single may name (M2-6).
  @triggers ~w(i0 i1 i2 i0 o0 g0 g1)

  # Its draws are sized from the rate of its rarest atom, `:due_time_order`, seen in about
  # one configuration in 26 over the seeds {n, 77, 7}, n from 1 to 60. At 150
  # configurations a run, 1 of the 260 seeds {n, 77, 7}, n to 60, and {n, 1, 1} and
  # {7, n, 2026}, n to 100, missed it. At 400 it was expected more than 15 times a run.
  # M2-6 draws a task with a single for 1 in 2 tasks, which makes two periodic runs of one
  # priority rarer, so the walk took 500 configurations, its reach held at this seed and,
  # in its place, at each of {n, 77, 7}, {n, 1, 1} and {7, n, 2026}, n from 1 to 100, its
  # rarest atoms reached by at least 2 configurations a run (`:due_time_order`), 3
  # (`:first_cycle_edge`) and 5 (`:tie_event_periodic`), and every other by 7 or more.
  # Since M2-6's review it takes 1000, the maintainer's choice, for margin: at those 300
  # seeds every refusal is reached a run and its rarest atoms by at least 11
  # configurations (`:due_time_order`), 15 (`:first_cycle_edge`), 16
  # (`:tie_event_periodic`) and 19 (`:logic_trigger`), and every other by 56 or more; at
  # this seed, by 15, 37, 20 and 48.
  test "a resource refuses every host mistake with a documented ArgumentError, accepts " <>
         "every call without one, and runs as its rules say" do
    programs =
      Map.new(@types, fn {name, source} ->
        {:ok, program} = Logex.compile(source, name: name)
        {name, program}
      end)

    :rand.seed(:exsss, {2026, 10, 2})

    for _ <- 1..1000 do
      config = configuration(programs)
      model = model(config)
      runtime = Runtime.start(config)
      Process.put(:config_samples, %{})
      Process.put(:config_fresh, :start)
      config_walk(config, runtime, model, 50)
    end

    expected = MapSet.new(Enum.map(@config_refusals, &elem(&1, 0)))
    assert Process.get(:config_refused, MapSet.new()) == expected
    assert Process.get(:config_reach, MapSet.new()) == MapSet.new(@config_reach)
  end

  defp configuration(programs) do
    tasks =
      for name <- Enum.take(Enum.shuffle(~w(fast mid slow)), :rand.uniform(4) - 1),
          do: task_of(pick([:periodic, :periodic, :periodic, :event, :both, :both]), name)

    # Names drawn in a random order, so that declaration order is not name order, and no
    # order a name gives can pass for the one the configuration declares.
    instances =
      for name <- Enum.take(Enum.shuffle(~w(m1 m2 m3 m4 m5)), :rand.uniform(4)),
          do: %Logex.Configuration.Instance{
            name: name,
            type: pick(Map.keys(programs)),
            task: pick([nil | Enum.map(tasks, & &1.name)])
          }

    globals =
      for {name, type, at} <- @points,
          do: %Logex.Configuration.Global{
            name: name,
            type: type,
            at: at,
            initial: @initials[name]
          }

    {connections, _driven} =
      Enum.flat_map_reduce(instances, MapSet.new(), fn instance, driven ->
        program = programs[instance.type]
        tags = program.tags |> Map.values() |> Enum.sort_by(& &1.name)

        ins =
          for %Tag{section: :var_input} = tag <- tags,
              do: %Logex.Configuration.Connection{
                instance: instance.name,
                member: tag.name,
                to: source_for(tag.type)
              }

        Enum.flat_map_reduce(
          for(%Tag{section: :var_output} = tag <- tags, do: tag),
          driven,
          fn tag, driven ->
            sinks =
              for {name, type, at} <- @points,
                  type == tag.type,
                  at == nil or String.contains?(at, ".q."),
                  name not in driven,
                  :rand.uniform(2) == 1,
                  do: name

            outs =
              for sink <- Enum.take(sinks, 2),
                  do: %Logex.Configuration.Connection{
                    instance: instance.name,
                    member: tag.name,
                    to: sink
                  }

            {outs, Enum.reduce(outs, driven, &MapSet.put(&2, &1.to))}
          end
        )
        |> then(fn {outs, driven} -> {ins ++ outs, driven} end)
      end)

    Logex.Configuration.new!(
      name: "plant",
      programs: Map.values(programs),
      tasks: tasks,
      globals: globals,
      instances: instances,
      connections: connections
    )
  end

  # M2-6: a task of a kind drawn, its trigger a bool global: an input point, an output point
  # read back, or an unlocated global a connection may drive.
  defp task_of(kind, name) do
    task = %Logex.Configuration.Task{name: name, priority: pick([0, 1, 2, 2, 65_535])}
    triggered(kind, task)
  end

  defp triggered(:periodic, task), do: %{task | interval: pick([5, 10, 15, 30])}
  defp triggered(:event, task), do: %{task | single: pick(@triggers)}

  defp triggered(:both, task),
    do: %{task | single: pick(@triggers), interval: pick([5, 10, 15, 30])}

  # A var_input's source: a global of its type, an output point read back among them, or a
  # constant.
  defp source_for(:bool), do: pick(~w(i0 i1 i2 i0 i1 o0 g0 g1) ++ [0, 1])
  defp source_for(:dint), do: pick(["d0", "d0", "n0", "a0", 0, 40, 25])
  defp source_for(:word), do: pick(["w0", "w0", "wn", "w1", 0, 8, 65_535])

  # The walk's own model of a resource, from the rules in Logex.Runtime's moduledoc and
  # docs/organisation.md §4.6, each instance scanned by Runtime.call/4 alone: the input
  # image and every global, each instance's state, and each task's next due time, which
  # is a multiple of its interval since every task is due at 0, nil for a task with no
  # interval. M2-6: each task with a single keeps its trigger's last sample, 0 at start,
  # and counts the due times it skipped, phase points passed while its trigger samples 1
  # (decisions 39 and 51), apart from its periodic runs.
  # A task's first due time, `at`, and none for a task with no interval.
  defp due_at(nil, _at), do: nil
  defp due_at(_interval, at), do: at

  defp model(config),
    do: %{
      now: 0,
      globals: Map.new(config.globals, &{&1.name, Map.get(@initials, &1.name, 0)}),
      states: Map.new(config.instances, &{&1.name, Runtime.instance(config.programs[&1.type])}),
      anchor: Map.new(config.tasks, &{&1.name, 0}),
      next: Map.new(config.tasks, &{&1.name, due_at(&1.interval, 0)}),
      last: Map.new(config.tasks, &{&1.name, 0}),
      overlaps: Map.new(config.tasks, &{&1.name, 0}),
      runs: Map.new(config.tasks, &{&1.name, 0}),
      skipped: Map.new(config.tasks, &{&1.name, 0}),
      cycles: 0
    }

  # A restart, from the rules alone: the clock and the input points kept, every other
  # global at its initial value, each instance through restart/3 at the kept clock, its
  # timers counted from it (decision 382), and every task anchored at the kept clock, with
  # nothing run or missed since.
  defp model_restart(config, model, mode),
    do: %{
      model
      | globals:
          Map.new(model.globals, fn {name, value} ->
            {name, kept(name in input_points(), value, Map.get(@initials, name, 0))}
          end),
        states:
          Map.new(model.states, fn {name, state} ->
            {name, Runtime.restart(config.programs[state.type], %{state | now: model.now}, mode)}
          end),
        anchor: Map.new(config.tasks, &{&1.name, model.now}),
        next: Map.new(config.tasks, &{&1.name, due_at(&1.interval, model.now)}),
        last: Map.new(config.tasks, &{&1.name, 0}),
        overlaps: Map.new(config.tasks, &{&1.name, 0}),
        runs: Map.new(config.tasks, &{&1.name, 0}),
        skipped: Map.new(config.tasks, &{&1.name, 0})
    }

  defp kept(true, value, _initial), do: value
  defp kept(false, _value, initial), do: initial

  defp input_points, do: for({name, _, at} <- @points, at != nil, at =~ ".i.", do: name)

  defp model_cycle(config, model, elapsed, inputs) do
    now = model.now + elapsed
    globals = Map.merge(model.globals, inputs)
    model = %{model | now: now, globals: globals, cycles: model.cycles + 1}

    # Every trigger sampled before any scan, then what each task does: an edge runs at
    # now; a due time that has come runs at it while the trigger samples 0, or is skipped
    # with every phase point up to now while it samples 1, an edge cycle's among them.
    {plans, model} =
      config.tasks
      |> Enum.with_index()
      |> Enum.map_reduce(model, fn {task, index}, model ->
        sample = sampled(task.single, globals)
        edge? = task.single != nil and model.last[task.name] == 0 and sample == 1
        come? = task.interval != nil and model.next[task.name] <= now
        model = %{model | last: Map.put(model.last, task.name, sample || 0)}
        model_plan({edge?, come?, sample}, task, index, model)
      end)

    due =
      plans
      |> Enum.reject(&is_nil/1)
      |> Enum.sort_by(fn {task, index, at} -> {task.priority, at, index} end)

    {model, events} =
      Enum.reduce(due, {model, []}, fn {task, _index, at}, {model, events} ->
        {model, events} = model_run(task, at, model, events)

        Enum.reduce(
          for(i <- config.instances, i.task == task.name, do: i),
          {model, events},
          &model_scan(config, &1, task.name, &2)
        )
      end)

    {model, events} =
      Enum.reduce(
        for(i <- config.instances, i.task == nil, do: i),
        {model, events},
        &model_scan(config, &1, :none, &2)
      )

    outputs =
      for {name, _type, at} <- @points,
          at != nil and String.contains?(at, ".q."),
          into: %{},
          do: {name, model.globals[name]}

    {model, outputs, Enum.reverse(events)}
  end

  # The phase points of a task from its anchor: the first after now, and how many lie from
  # its next due time to now.
  defp phase_after(model, task),
    do:
      model.anchor[task.name] +
        (div(model.now - model.anchor[task.name], task.interval) + 1) * task.interval

  defp phase_points(model, task),
    do:
      div(model.now - model.anchor[task.name], task.interval) -
        div(model.next[task.name] - model.anchor[task.name], task.interval) + 1

  defp model_plan({true, come?, _sample}, task, index, model) do
    model = model_skip(come?, task, model)
    {{task, index, model.now}, model}
  end

  defp model_plan({false, true, 1}, task, _index, model), do: {nil, model_skip(true, task, model)}

  defp model_plan({false, true, _sample}, task, index, model),
    do: {{task, index, model.next[task.name]}, model}

  defp model_plan({false, false, _sample}, _task, _index, model), do: {nil, model}

  defp model_skip(false, _task, model), do: model

  defp model_skip(true, task, model),
    do: %{
      model
      | next: Map.put(model.next, task.name, phase_after(model, task)),
        skipped: Map.update!(model.skipped, task.name, &(&1 + phase_points(model, task)))
    }

  # A run at its due time is periodic: the phase points from it up to now are the one run
  # and the periods it missed. A run at now that is no due time is an edge's, which moves
  # nothing.
  defp model_run(task, at, model, events) do
    periodic? = task.interval != nil and at == model.next[task.name] and at <= model.now
    model_periodic(periodic?, task, model, events)
  end

  defp model_periodic(false, _task, model, events), do: {model, events}

  defp model_periodic(true, task, model, events) do
    missed = phase_points(model, task) - 1

    model = %{
      model
      | next: Map.put(model.next, task.name, phase_after(model, task)),
        overlaps: Map.update!(model.overlaps, task.name, &(&1 + missed)),
        runs: Map.update!(model.runs, task.name, &(&1 + 1))
    }

    {model, overlapped(missed, task, events)}
  end

  defp model_scan(config, instance, task, {model, events}) do
    program = config.programs[instance.type]
    mine = for c <- config.connections, c.instance == instance.name, do: c
    section = fn c -> program.tags[c.member].section end

    inputs =
      for c <- mine,
          section.(c) == :var_input,
          into: %{},
          do: {c.member, connected_value(c.to, model)}

    state = model.states[instance.name]

    {outputs, state} =
      Runtime.call(program, state, inputs, %Scan{now: model.now, first: state.first})

    bits_scanned(instance.type, inputs, outputs)

    globals =
      for c <- mine, section.(c) == :var_output, reduce: model.globals do
        globals -> Map.put(globals, c.to, outputs[c.member])
      end

    {%{model | states: Map.put(model.states, instance.name, state), globals: globals},
     [{:ran, task, instance.name, model.now} | events]}
  end

  # M5-8: a `bits` instance's outputs against an oracle that knows nothing of logex, a
  # word's bit 3 and its low byte, by division.
  defp bits_scanned("bits", %{"w" => w}, outputs) do
    assert outputs["out"] == rem(div(w, 8), 2)
    assert outputs["lo"] == rem(w, 256)
    config_reach(:word_bit, outputs["out"] == 1)
  end

  defp bits_scanned(_type, _inputs, _outputs), do: :ok

  defp config_walk(_config, _runtime, _model, 0), do: :ok

  defp config_walk(config, runtime, model, n),
    do:
      config_stepped(
        config_operation(:rand.uniform(8), config, runtime),
        {config, runtime, model, n}
      )

  defp config_stepped({:cycle, mistake?, elapsed, inputs}, {_config, runtime, _model, _n} = at),
    do:
      config_cycled(
        config_attempt(fn -> Runtime.cycle(runtime, elapsed, inputs) end),
        {mistake?, elapsed, inputs},
        at
      )

  defp config_stepped({:get, mistake?, path}, {config, runtime, model, n}) do
    config_got(
      config_attempt(fn -> Runtime.get!(runtime, path) end),
      mistake?,
      path,
      {config, runtime, model}
    )

    config_walk(config, runtime, model, n - 1)
  end

  defp config_stepped({:bad_runtime, call}, {config, runtime, model, n}) do
    assert config_attempt(call) == :refused
    config_walk(config, runtime, model, n - 1)
  end

  defp config_stepped({:start, spoiled}, {config, runtime, model, n}) do
    assert config_attempt(fn -> Runtime.start(spoiled) end) == :refused
    config_walk(config, runtime, model, n - 1)
  end

  defp config_stepped({:restart, mistake?, mode}, {_config, runtime, _model, _n} = at),
    do:
      config_restarted(
        config_attempt(fn -> Runtime.restart(runtime, mode) end),
        mistake?,
        mode,
        at
      )

  defp config_cycled(
         {:ok, {next, outputs, events}},
         {mistake?, elapsed, inputs},
         {config, runtime, model, n}
       ) do
    before = model
    refute mistake?, "a host mistake was accepted: #{inspect({elapsed, inputs})}"
    cut!(config, {runtime, elapsed, inputs}, Process.get(:config_samples, %{}))
    samples!(config, runtime, inputs, events)

    {model, expected_outputs, expected_events} =
      model_cycle(config, model, elapsed, inputs)

    assert events == expected_events
    assert outputs == expected_outputs
    assert Runtime.overlaps(next) == model.overlaps
    observe(config, {before, model}, events, elapsed)
    check_model(config, next, model)
    config_walk(config, next, model, n - 1)
  end

  defp config_cycled(:refused, {mistake?, elapsed, inputs}, {config, runtime, model, n}) do
    assert mistake?,
           "a call without a host mistake was refused: #{inspect({elapsed, inputs})}"

    config_walk(config, runtime, model, n - 1)
  end

  defp config_got({:ok, value}, mistake?, path, {config, runtime, model}) do
    refute mistake?, "a bad path was read: #{inspect(path)}"
    assert value == model_get(config, model, path)
    assert Runtime.get(runtime, path) == {:ok, value}
  end

  defp config_got(:refused, mistake?, path, {_config, runtime, _model}) do
    assert mistake?, "a good path was refused: #{inspect(path)}"
    refused_get(runtime, path)
  end

  defp config_restarted({:ok, next}, mistake?, mode, {config, _runtime, model, n}) do
    refute mistake?, "a bad restart was accepted: #{inspect(mode)}"
    model = model_restart(config, model, mode)
    config_reach(:restart, true)

    config_reach(
      :image_kept,
      Enum.any?(input_points(), &(Runtime.get!(next, &1) != 0))
    )

    check_restarted(config, next, model)
    Process.put(:config_samples, %{})
    Process.put(:config_fresh, :restart)
    config_walk(config, next, model, n - 1)
  end

  defp config_restarted(:refused, mistake?, mode, {config, runtime, model, n}) do
    assert mistake?, "a good restart was refused: #{inspect(mode)}"
    config_walk(config, runtime, model, n - 1)
  end

  # Right after a restart, every task with an interval is due at once, so next_due_in/1 is
  # 0 if there is one and :infinity if not, however many event tasks there are (decision
  # 50), and every value is the model's.
  defp due_in(nil, _now), do: :infinity
  defp due_in(next, now), do: next - now

  defp check_restarted(config, runtime, model) do
    periodic? = Enum.any?(config.tasks, &(&1.interval != nil))
    assert Runtime.next_due_in(runtime) == due_at_once(periodic?)
    assert Runtime.overlaps(runtime) == model.overlaps
    for {name, value} <- model.globals, do: assert(Runtime.get!(runtime, name) == value)

    for instance <- config.instances,
        {tag, value} <- model.states[instance.name].env,
        is_integer(value),
        do: assert(Runtime.get!(runtime, "#{instance.name}.#{tag}") == value)
  end

  # Everything the scheduler's rules say a model must also show: the next due time, every
  # global, and every tag of every instance.
  defp due_at_once(true), do: 0
  defp due_at_once(false), do: :infinity

  defp check_model(config, runtime, model) do
    next = model.next |> Map.values() |> Enum.reject(&is_nil/1) |> Enum.min(fn -> nil end)
    expected = due_in(next, model.now)
    assert Runtime.next_due_in(runtime) == expected
    # After a cycle no task is overdue: each it ran moved past now.
    assert expected == :infinity or expected > 0
    config_reach(:infinity, expected == :infinity)

    for {name, value} <- model.globals, do: assert(Runtime.get!(runtime, name) == value)

    for instance <- config.instances,
        {tag, value} <- model.states[instance.name].env,
        is_integer(value),
        do: assert(Runtime.get!(runtime, "#{instance.name}.#{tag}") == value)

    # Every period of a task up to now is either run, counted as missed or, for a task
    # with a single, skipped under a high trigger (decision 39): an oracle that knows
    # nothing of how the scheduler finds them. A task with a single alone has no periods
    # and never overlaps.
    for task <- config.tasks, task.interval != nil do
      assert model.runs[task.name] + model.overlaps[task.name] + model.skipped[task.name] ==
               div(model.now - model.anchor[task.name], task.interval) + 1
    end

    for task <- config.tasks, task.interval == nil, do: assert(model.overlaps[task.name] == 0)
  end

  # M2-6: oracles that know only each trigger's samples, read from outside before the
  # cycle through get!/2 and the inputs it sends, the last sample 0 after a start or a
  # restart: a task with a single alone runs exactly on its trigger's rising edges, and one
  # with an interval too on every edge, never while its trigger stays 1, and at most once a
  # cycle; and the tasks run in priority order. Its reach is the walk's.
  # A trigger's rising edge runs its task once, a held one never, and a task with a single
  # alone exactly on its edges.
  defp edge_ran!(true, runs, name), do: assert(runs == 1, "#{name} missed an edge")
  defp edge_ran!(false, _runs, _name), do: nil

  defp held_ran!(true, runs, name), do: assert(runs == 0, "#{name} ran under a held trigger")
  defp held_ran!(false, _runs, _name), do: nil

  defp single_ran!(nil, runs, edge?), do: assert(runs == bit(edge?))
  defp single_ran!(_interval, _runs, _edge?), do: nil

  # Decision 350, restated from the triggers' samples alone: the same cycle cut after its
  # first step, as a trip at that step's end cuts a round, beside the walk. Each task with
  # a single keeps its last sample as it was where its sample is a rise and its step is not
  # the one run, and takes its sample otherwise.
  defp cut!(config, {runtime, elapsed, inputs}, seen) do
    {cut, steps} = Runtime.cycle_steps(runtime, elapsed, inputs)
    cut_after(steps, cut, {config, runtime, inputs, seen})
  end

  defp cut_after([{_kind, first, _run} = step, _ | _], cut, {config, runtime, inputs, seen}) do
    {partial, _events} = Runtime.cycle_step(cut, step)

    for task <- config.tasks, task.single != nil do
      sample = Map.get(inputs, task.single, Runtime.get!(runtime, task.single))
      last = Map.get(seen, task.name, 0)
      kept = {last, sample} == {0, 1} and task.name != first
      assert partial.tasks[task.name].last == cut_last(kept, last, sample), task.name
      config_reach(:cut_rise_kept, kept)
    end
  end

  defp cut_after(_steps, _cut, _at), do: :ok

  defp cut_last(true, last, _sample), do: last
  defp cut_last(false, _last, sample), do: sample

  defp samples!(config, runtime, inputs, events) do
    seen = Process.get(:config_samples, %{})
    fresh = Process.get(:config_fresh, :start)

    samples =
      for task <- config.tasks,
          task.single != nil,
          into: %{},
          do: {task.name, Map.get(inputs, task.single, Runtime.get!(runtime, task.single))}

    ran = Enum.dedup(for {:ran, task, _, _} <- events, task != :none, do: task)
    running = MapSet.new(for i <- config.instances, i.task != nil, do: i.task)

    for task <- config.tasks, task.single != nil, MapSet.member?(running, task.name) do
      edge? = Map.get(seen, task.name, 0) == 0 and samples[task.name] == 1
      held? = Map.get(seen, task.name, 0) == 1 and samples[task.name] == 1
      runs = Enum.count(ran, &(&1 == task.name))
      assert runs <= 1, "#{task.name} ran #{runs} times in one cycle"
      edge_ran!(edge?, runs, task.name)
      held_ran!(held?, runs, task.name)
      single_ran!(task.interval, runs, edge?)
      config_reach(:edge_event, edge? and task.interval == nil)
      config_reach(:edge_both, edge? and task.interval != nil)
      config_reach(:first_cycle_edge, edge? and fresh == :start)
      config_reach(:restart_refire, edge? and fresh == :restart)
      config_reach(:logic_trigger, edge? and task.single in ~w(o0 g0 g1) and fresh == false)
    end

    by_name = Map.new(config.tasks, &{&1.name, &1})
    order = for name <- ran, do: by_name[name]

    for [a, b] <- Enum.chunk_every(order, 2, 1, :discard) do
      assert a.priority <= b.priority

      config_reach(
        :tie_event_periodic,
        a.priority == b.priority and a.single == nil != (b.single == nil)
      )
    end

    Process.put(:config_samples, Map.merge(seen, samples))
    Process.put(:config_fresh, false)
  end

  defp observe(config, {before, model}, events, elapsed) do
    ran = for {:ran, task, instance, _} <- events, do: {task, instance}

    # M2-6: a due time skipped under a held trigger, one cycle's skips at an edge after a
    # late host (decision 51), a periodic run in a cycle that samples 0 of a due time that
    # came while the trigger was last seen 1 (decision 52), and an overlap of a task with
    # a single and an interval.
    for task <- config.tasks, task.single != nil and task.interval != nil do
      skipped = model.skipped[task.name] - before.skipped[task.name]
      ran? = Enum.any?(ran, &(elem(&1, 0) == task.name))
      config_reach(:held_skip, skipped > 0 and not ran?)
      config_reach(:late_edge_skip, skipped > 1 and ran?)

      config_reach(
        :falling_due,
        before.last[task.name] == 1 and model.last[task.name] == 0 and
          model.runs[task.name] > before.runs[task.name]
      )

      config_reach(
        :overlap_under_single,
        Enum.any?(events, &match?({:overlap, name, _} when name == task.name, &1))
      )
    end

    config_reach(:ran_task, Enum.any?(ran, &(elem(&1, 0) != :none)))
    config_reach(:ran_taskless, Enum.any?(ran, &(elem(&1, 0) == :none)))
    config_reach(:overlap, Enum.any?(events, &match?({:overlap, _, _}, &1)))
    config_reach(:overlap_many, Enum.any?(events, &match?({:overlap, _, m} when m > 1, &1)))
    config_reach(:no_task_due, config.tasks != [] and Enum.all?(ran, &(elem(&1, 0) == :none)))
    config_reach(:elapsed_zero, elapsed == 0 and model.cycles > 1)

    # Priority put a task declared later first; or, at one priority, an earlier due time
    # did.
    declared = config.tasks |> Enum.with_index() |> Map.new(fn {t, i} -> {t.name, {t, i}} end)
    order = for {task, _} <- Enum.dedup_by(ran, &elem(&1, 0)), task != :none, do: declared[task]
    indexes = Enum.map(order, &elem(&1, 1))
    config_reach(:priority_order, indexes != Enum.sort(indexes))

    # Two periodic runs of one priority, the one due earlier first; a task with a single
    # among them where it ran periodically (M2-6).
    periodic? = &(model.runs[&1.name] > before.runs[&1.name])

    config_reach(
      :due_time_order,
      Enum.any?(Enum.chunk_every(order, 2, 1, :discard), fn [{a, _}, {b, _}] ->
        a.priority == b.priority and periodic?.(a) and periodic?.(b) and
          before.next[a.name] < before.next[b.name]
      end)
    )

    config_reach(:read_back, Enum.any?(config.connections, &(&1.to in ~w(o0 a0))) and ran != [])
    config_reach(:constant, Enum.any?(config.connections, &is_integer(&1.to)) and ran != [])

    config_reach(
      :copy_out_seen,
      Enum.any?(
        config.connections,
        &(&1.to in ~w(g0 g1 n0) and model.globals[&1.to] != Map.get(@initials, &1.to, 0))
      )
    )

    config_reach(
      :first_scan_ons,
      Enum.any?(config.instances, &(&1.type == "pulse")) and model.cycles == 1
    )

    config_reach(
      :timer_done,
      Enum.any?(model.states, fn {_, s} -> match?(%{"t1" => %{"dn" => 1}}, s.env) end)
    )
  end

  defp config_reach(name, true), do: reached(:config_reach, name)
  defp config_reach(_name, false), do: :ok

  defp model_get(config, model, path), do: model_got(String.split(path, "."), config, model)

  defp model_got([global], _config, model), do: model.globals[global]

  defp model_got([instance | members], config, model) do
    get_in(model.states[instance].env, members)
    |> zero_for_nil()
    |> tap(fn _ -> assert Enum.any?(config.instances, &(&1.name == instance)) end)
  end

  defp zero_for_nil(nil), do: 0
  defp zero_for_nil(value), do: value

  # get/2 gives the reason get!/2 raises for a path that is a string (decision 41), and
  # raises for one that is not, as get!/2 does.
  defp refused_get(runtime, path) when is_binary(path) do
    error = assert_raise ArgumentError, fn -> Runtime.get!(runtime, path) end
    assert Runtime.get(runtime, path) == {:error, error.message}
  end

  defp refused_get(runtime, path),
    do: assert_raise(ArgumentError, fn -> Runtime.get(runtime, path) end)

  # One operation: a cycle, good or bad; a read, good or bad; or a call on something that
  # is not a runtime.
  defp config_operation(kind, _config, _runtime) when kind in [1, 2, 3] do
    elapsed =
      pick([0, 0, 1, 5, 5, 10, 10, 13, 30, 47, 100] ++ if(kind == 3, do: [-1, 1.5], else: []))

    {inputs, bad?} = config_inputs(kind == 3)
    {:cycle, bad? or not (is_integer(elapsed) and elapsed >= 0), elapsed, inputs}
  end

  defp config_operation(4, config, _runtime) do
    good =
      Enum.map(@points, &elem(&1, 0)) ++
        for instance <- config.instances,
            tag <- Map.keys(config.programs[instance.type].tags),
            tag not in ["t1"],
            do: "#{instance.name}.#{tag}"

    timers =
      for i <- config.instances,
          i.type == "timer",
          m <- ~w(pre acc dn tt en),
          do: "#{i.name}.t1.#{m}"

    {:get, false, pick(good ++ timers)}
  end

  defp config_operation(5, config, _runtime) do
    instance = pick(config.instances).name

    bad =
      [5, "", "a..b", "a b", "zz", "i0.x", instance, "#{instance}.zz", "#{instance}.in.x"] ++
        ["plant" | Enum.map(config.tasks, & &1.name)] ++
        for i <- config.instances,
            i.type == "timer",
            p <- ["t1", "t1.last", "t1.Acc", "t1.acc.x"],
            do: "#{i.name}.#{p}"

    {:get, true, pick(bad)}
  end

  defp config_operation(6, config, _runtime) do
    junk = pick([5, nil, %{}, config])

    {:bad_runtime,
     pick([
       fn -> Runtime.cycle(junk, 0, %{}) end,
       fn -> Runtime.get!(junk, "i0") end,
       fn -> Runtime.get(junk, "i0") end,
       fn -> Runtime.next_due_in(junk) end,
       fn -> Runtime.overlaps(junk) end,
       fn -> Runtime.restart(junk, :cold) end
     ])}
  end

  defp config_operation(7, _config, _runtime) do
    mode = pick([:cold, :warm, :cold, :warm, :hot, nil])
    {:restart, mode not in [:cold, :warm], mode}
  end

  # The configuration started again with one mistake: a fractional priority, a line no
  # file gives or a single that is no name, which no configuration text can say, or a
  # priority past 65535, an interval of 0 or a single that names no bool global, which a
  # text can (decisions 36 and 37; M2-6). A negative priority was the first until a
  # negative literal lexed (M3-3, decision 97): a text can say one now.
  defp config_operation(8, config, _runtime) do
    task = fn single, interval, priority ->
      %{
        config
        | tasks:
            config.tasks ++
              [
                %Logex.Configuration.Task{
                  name: "t9",
                  single: single,
                  interval: interval,
                  priority: priority
                }
              ]
      }
    end

    [first | rest] = config.globals

    {:start,
     pick([
       task.(nil, 10, 1.5),
       task.(nil, 10, 65_536),
       task.(nil, 0, 0),
       task.("i0", 0, 0),
       task.("d0", nil, 0),
       task.("zz", nil, 1),
       task.(7, 10, 0),
       %{config | globals: [%{first | line: 3} | rest]},
       %{config | globals: [%{first | line: 0} | rest]}
     ])}
  end

  # Inputs: a few input points with values that fit, and, for a bad step, one mistake.
  defp input_value(:bool), do: pick([0, 1])
  defp input_value(:dint), do: pick([0, 20, 40, -5])
  defp input_value(:word), do: pick([0, 8, 9, 0x00F7, 0xFFFF, 0x1234])

  defp config_inputs(false) do
    inputs =
      for {name, type, at} <- @points,
          at != nil and String.contains?(at, ".i."),
          :rand.uniform(3) == 1,
          into: %{},
          do: {name, input_value(type)}

    {inputs, false}
  end

  defp config_inputs(true) do
    {good, false} = config_inputs(false)

    bad =
      pick([
        {7, 1},
        {"o0", 1},
        {"g0", 1},
        {"m1.in", 1},
        {"m1", 1},
        {"m2", 1},
        {"fast", 1},
        {"plant", 1},
        {"zz", 1},
        {"i0", 2},
        {"d0", 1.5},
        {"d0", 3_000_000_000},
        {"w0", 65_536},
        {"w0", -1}
      ])

    case pick([:pair, :pair, :pair, :list]) do
      :pair -> {Map.put(good, elem(bad, 0), elem(bad, 1)), true}
      :list -> {[{"i0", 1}], true}
    end
  end

  defp config_attempt(fun) do
    result = fun.()
    assert fun.() == result, "the same call gave two results"
    {:ok, result}
  rescue
    error in ArgumentError ->
      for line <- String.split(error.message, "\n") do
        kind = Enum.find(@config_refusals, fn {_, words} -> String.contains?(line, words) end)
        assert kind, "undocumented refusal: #{line}"
        reached(:config_refused, elem(kind, 0))
      end

      :refused
  end

  # ---- M2-4: globals shared through var_external, against a model of one map ----------

  # Each program type, and what one scan of it does to the globals and its own state, as
  # Elixir: `{globals, own}` from `{globals, own, inputs, first}`, `inputs` its var_inputs
  # as copied in. A var_external is the global itself, read and written in place, the
  # pointer reading of IEC and MatIEC: the model knows nothing of a merge or a split.
  @ext_types %{
    "copy" => "var_external i0 bool\nvar_external g0 bool\nxic i0 ote g0",
    "chain" =>
      "var_external g0 bool\nvar_external g1 bool\nvar_external q0 bool\nxic g0 ote g1\n" <>
        "xic g1 ote q0",
    "latch" =>
      "var_external i1 bool\nvar_external g1 bool\nvar_external i0 bool\nxic i1 otl g1\n" <>
        "xic i0 otu g1",
    "pulse" => "var_external g0 bool\nvar_external q1 bool\nvar s bool\nxic g0 ons s ote q1",
    "mover" =>
      "var_external d0 dint\nvar_external n0 dint\nvar_external a0 dint\n" <>
        "gt d0 10 move d0 n0\nmove n0 a0",
    "mixed" =>
      "var_input in bool\nvar_output out bool\nvar_external g0 bool\nxic in ote g0\n" <>
        "xio g0 ote out",
    # Since M6-3's review, a real global and an int array global, so that a warm restart
    # keeps each kind the walk can retain.
    "keeper" =>
      "var_external g0 bool\nvar_external r0 real\nvar_external v0 int[2]\n" <>
        "xic g0 add r0 0.5 r0\nxic g0 add v0[1] 1 v0[1]"
  }

  defp ext_run("copy", {gl, own, _in, _first}), do: {Map.put(gl, "g0", gl["i0"]), own}

  defp ext_run("chain", {gl, own, _in, _first}) do
    gl = Map.put(gl, "g1", gl["g0"])
    {Map.put(gl, "q0", gl["g1"]), own}
  end

  defp ext_run("latch", {gl, own, _in, _first}) do
    gl = ext_when(gl["i1"] == 1, gl, "g1", 1)
    {ext_when(gl["i0"] == 1, gl, "g1", 0), own}
  end

  defp ext_run("pulse", {gl, own, _in, first}) do
    fired = gl["g0"] == 1 and own["s"] == 0 and not first
    {Map.put(gl, "q1", ext_bit(fired)), %{"s" => gl["g0"]}}
  end

  defp ext_run("mover", {gl, own, _in, _first}) do
    gl = ext_when(gl["d0"] > 10, gl, "n0", gl["d0"])
    {Map.put(gl, "a0", gl["n0"]), own}
  end

  defp ext_run("mixed", {gl, own, inputs, _first}) do
    gl = Map.put(gl, "g0", inputs["in"])
    {gl, Map.put(own, "out", ext_bit(gl["g0"] == 0))}
  end

  defp ext_run("keeper", {gl, own, _in, _first}), do: {ext_keep(gl["g0"] == 1, gl), own}

  defp ext_keep(true, gl),
    do:
      gl
      |> Map.put("r0", gl["r0"] + 0.5)
      |> Map.put("v0", List.update_at(gl["v0"], 1, &(&1 + 1)))

  defp ext_keep(false, gl), do: gl

  defp ext_when(true, gl, name, value), do: Map.put(gl, name, value)
  defp ext_when(false, gl, _name, _value), do: gl

  defp ext_bit(true), do: 1
  defp ext_bit(false), do: 0

  @ext_globals [
    {"i0", :bool, "panel.i.0", nil},
    {"i1", :bool, "panel.i.1", nil},
    {"d0", :dint, "drive.i.0", nil},
    {"g0", :bool, nil, nil},
    {"g1", :bool, nil, 1},
    {"n0", :dint, nil, 7},
    {"q0", :bool, "panel.q.0", nil},
    {"q1", :bool, "panel.q.1", nil},
    {"a0", :dint, "drive.q.0", nil},
    {"r0", :real, nil, 1.5},
    {"v0", {:array, :int, [2]}, nil, [3, 4]}
  ]

  @ext_reach ~w(restart saw_earlier_write missed_later_write output_via_external
                copy_out_over_external pulse_fired dint_moved not_due
                ext_retained_kept ext_retained_lost ext_retained_read ext_unretained_warm
                ext_retained_real_kept ext_retained_array_kept)a

  # 120 configurations of up to six instances of the types above, 40 steps each: a cycle,
  # or now and then a restart. After each, every global, every var_external of every
  # instance read as its instance's path, every tag of its own, and no var_external held
  # in any instance's state, against the model; and the reach asserted whole: a global
  # another instance changed earlier in the cycle read through a var_external, a write a
  # reader earlier in the cycle missed, an output point written through one, a copy-out
  # over the same scan's write through one, a one-shot fired, a dint moved, a task not due.
  # Since M6-3 each unlocated global's qualifier is drawn, `retain`, `non_retain` or none,
  # and a warm restart keeps exactly the retained ones, restated here from the draw alone
  # (decisions 268 and 271), every other global as a cold one puts it: its reach a retained
  # global kept warm, one put back cold, one kept and read through a var_external after
  # the restart, and one with no `retain` put back warm; and since M6-3's review a real
  # global and an int array global among them, each kept warm.
  test "a resource whose programs share globals through var_external runs as a model of " <>
         "one map of globals says, with one copy of each" do
    programs =
      Map.new(@ext_types, fn {name, source} ->
        {:ok, program} = Logex.compile(source, name: name)
        {name, program}
      end)

    :rand.seed(:exsss, {2026, 10, 424})

    for _ <- 1..120 do
      config = ext_config(programs)
      ext_walk(config, Runtime.start(config), ext_model(config), 40)
    end

    assert Process.get(:ext_reach, MapSet.new()) == MapSet.new(@ext_reach)
  end

  defp ext_reach(name, true), do: reached(:ext_reach, name)
  defp ext_reach(_name, false), do: :ok

  defp ext_config(programs) do
    tasks =
      for name <- Enum.take(Enum.shuffle(~w(fast mid slow)), :rand.uniform(4) - 1),
          do: %Logex.Configuration.Task{
            name: name,
            interval: pick([5, 10, 15, 30]),
            priority: pick([0, 1, 1, 2])
          }

    instances =
      for name <- Enum.take(Enum.shuffle(~w(m1 m2 m3 m4 m5 m6)), :rand.uniform(6)),
          do: %Logex.Configuration.Instance{
            name: name,
            type: pick(Map.keys(@ext_types)),
            task: pick([nil | Enum.map(tasks, & &1.name)])
          }

    # A mixed instance copies `in` from a bool global or a constant, and drives `out` into
    # an unlocated global or an output point no other connection drives.
    {connections, _sinks} =
      Enum.flat_map_reduce(instances, ~w(g0 g1 q0 q1), &ext_wire/2)

    used = MapSet.new(instances, & &1.type)

    Logex.Configuration.new!(
      name: "plant",
      programs: for({name, p} <- programs, name in used, do: p),
      tasks: tasks,
      globals:
        for(
          {name, type, at, initial} <- @ext_globals,
          do: %Logex.Configuration.Global{
            name: name,
            type: type,
            at: at,
            initial: initial,
            retain: ext_qualifier(at)
          }
        ),
      instances: instances,
      connections: connections
    )
  end

  # M6-3: an unlocated global's qualifier drawn; a located one takes no `retain`.
  defp ext_qualifier(nil), do: pick([nil, :retain, :non_retain, :retain])
  defp ext_qualifier(_at), do: nil

  defp ext_wire(%Logex.Configuration.Instance{type: "mixed", name: name}, sinks) do
    source = %Logex.Configuration.Connection{
      instance: name,
      member: "in",
      to: pick(~w(i0 i1 g0 g1 q0) ++ [0, 1])
    }

    ext_sink(sinks, source, name)
  end

  defp ext_wire(_instance, sinks), do: {[], sinks}

  defp ext_sink([], source, _name), do: {[source], []}

  defp ext_sink(sinks, source, name) do
    sink = pick(sinks)

    {[source, %Logex.Configuration.Connection{instance: name, member: "out", to: sink}],
     sinks -- [sink]}
  end

  defp ext_initial(name),
    do: Enum.find_value(@ext_globals, fn {n, _, _, i} -> n == name and (i || 0) end)

  defp ext_input?(name),
    do: Enum.any?(@ext_globals, fn {n, _, at, _} -> n == name and at != nil and at =~ ".i." end)

  defp ext_model(config),
    do: %{
      now: 0,
      globals: Map.new(@ext_globals, fn {n, _, _, i} -> {n, i || 0} end),
      own: Map.new(config.instances, &{&1.name, ext_own(&1.type)}),
      first: Map.new(config.instances, &{&1.name, true}),
      next: Map.new(config.tasks, &{&1.name, 0}),
      writer: %{},
      read: %{}
    }

  defp ext_own("pulse"), do: %{"s" => 0}
  defp ext_own("mixed"), do: %{"out" => 0}
  defp ext_own(_type), do: %{}

  defp ext_walk(_config, _runtime, _model, 0), do: :ok

  defp ext_walk(config, runtime, model, n) do
    {runtime, model} = ext_step(:rand.uniform(12), config, runtime, model)
    ext_check(config, runtime, model)
    ext_walk(config, runtime, model, n - 1)
  end

  defp ext_step(1, config, runtime, model) do
    mode = pick([:cold, :warm])
    retained = for %{retain: :retain, name: g} <- config.globals, into: MapSet.new(), do: g
    ext_restart_reach(mode, retained, config, model)

    model = %{
      model
      | globals:
          Map.new(model.globals, fn {g, v} ->
            {g,
             ext_restarted(mode, MapSet.member?(retained, g), {ext_input?(g), v, ext_initial(g)})}
          end),
        own: Map.new(config.instances, &{&1.name, ext_own(&1.type)}),
        first: Map.new(config.instances, &{&1.name, true}),
        next: Map.new(config.tasks, &{&1.name, model.now})
    }

    ext_reach(:restart, true)
    {Runtime.restart(runtime, mode), model}
  end

  defp ext_step(_cycle, config, runtime, model) do
    elapsed = pick([0, 1, 5, 5, 10, 10, 15, 30, 47])

    inputs =
      for {name, type, at, _} <- @ext_globals,
          at != nil and at =~ ".i.",
          :rand.uniform(2) == 1,
          into: %{},
          do: {name, ext_input(type)}

    {runtime, outputs, events} = Runtime.cycle(runtime, elapsed, inputs)
    {model, ran} = ext_cycle(config, model, elapsed, inputs)
    assert for({:ran, task, instance, _} <- events, do: {task, instance}) == ran

    assert outputs ==
             for(
               {name, _, at, _} <- @ext_globals,
               at != nil and at =~ ".q.",
               into: %{},
               do: {name, model.globals[name]}
             )

    {runtime, model}
  end

  defp ext_kept(true, value, _initial), do: value
  defp ext_kept(false, _value, initial), do: initial

  # The rule restated: a warm restart keeps a retained global, and every other global, and
  # every global at a cold one, is kept where it is an input point and put back otherwise.
  defp ext_restarted(:warm, true, {_input, value, _initial}), do: value

  defp ext_restarted(_mode, _retained, {input, value, initial}),
    do: ext_kept(input, value, initial)

  defp ext_restart_reach(mode, retained, config, model) do
    moved = for {g, v} <- model.globals, v != ext_initial(g), into: MapSet.new(), do: g
    kept = MapSet.intersection(moved, retained)

    read =
      for i <- config.instances,
          {name, %Tag{section: :var_external}} <- config.programs[i.type].tags,
          into: MapSet.new(),
          do: name

    unretained = for g <- moved, not MapSet.member?(retained, g), not ext_input?(g), do: g
    ext_reach(:ext_retained_kept, mode == :warm and MapSet.size(kept) > 0)
    ext_reach(:ext_retained_lost, mode == :cold and MapSet.size(kept) > 0)
    ext_reach(:ext_retained_read, mode == :warm and not MapSet.disjoint?(kept, read))
    ext_reach(:ext_unretained_warm, mode == :warm and unretained != [])
    ext_reach(:ext_retained_real_kept, mode == :warm and MapSet.member?(kept, "r0"))
    ext_reach(:ext_retained_array_kept, mode == :warm and MapSet.member?(kept, "v0"))
  end

  defp ext_input(:bool), do: pick([0, 1])
  defp ext_input(:dint), do: pick([0, 5, 11, 40])

  defp ext_cycle(config, model, elapsed, inputs) do
    now = model.now + elapsed
    model = %{model | now: now, globals: Map.merge(model.globals, inputs), writer: %{}, read: %{}}

    due =
      config.tasks
      |> Enum.with_index()
      |> Enum.filter(fn {task, _} -> model.next[task.name] <= now end)
      |> Enum.sort_by(fn {task, index} -> {task.priority, model.next[task.name], index} end)
      |> Enum.map(&elem(&1, 0))

    ext_reach(:not_due, length(due) < length(config.tasks) and due != [])

    {model, ran} =
      Enum.reduce(due, {model, []}, fn task, {model, ran} ->
        periods = div(now - model.next[task.name], task.interval)
        next = model.next[task.name] + (periods + 1) * task.interval
        model = %{model | next: Map.put(model.next, task.name, next)}

        Enum.reduce(
          for(i <- config.instances, i.task == task.name, do: i),
          {model, ran},
          &ext_scan(config, &1, task.name, &2)
        )
      end)

    {model, ran} =
      Enum.reduce(
        for(i <- config.instances, i.task == nil, do: i),
        {model, ran},
        &ext_scan(config, &1, :none, &2)
      )

    {model, Enum.reverse(ran)}
  end

  defp ext_scan(config, instance, task, {model, ran}) do
    mine = for c <- config.connections, c.instance == instance.name, do: c

    inputs =
      for c <- mine,
          c.member == "in",
          into: %{},
          do: {"in", ext_source(c.to, model.globals)}

    {written, own} =
      ext_run(
        instance.type,
        {model.globals, model.own[instance.name], inputs, model.first[instance.name]}
      )

    globals =
      for c <- mine, c.member == "out", reduce: written do
        globals -> Map.put(globals, c.to, own["out"])
      end

    externals =
      for {name, %Tag{section: :var_external}} <- config.programs[instance.type].tags,
          do: name

    changed = for {g, v} <- written, v != model.globals[g], do: g
    others = for {g, w} <- model.writer, w != instance.name, do: g
    ext_reach(:saw_earlier_write, Enum.any?(externals, &(&1 in others)))

    ext_reach(
      :missed_later_write,
      Enum.any?(changed, &(Map.get(model.read, &1, instance.name) != instance.name))
    )

    ext_reach(:output_via_external, Enum.any?(changed, &(&1 in ~w(q0 q1 a0))))

    ext_reach(
      :copy_out_over_external,
      Enum.any?(
        mine,
        &(&1.member == "out" and written[&1.to] != own["out"] and &1.to in externals)
      )
    )

    ext_reach(:pulse_fired, instance.type == "pulse" and written["q1"] == 1)
    ext_reach(:dint_moved, "n0" in changed)

    model = %{
      model
      | writer: Enum.reduce(changed, model.writer, &Map.put(&2, &1, instance.name)),
        read: Enum.reduce(externals, model.read, &Map.put(&2, &1, instance.name))
    }

    {%{
       model
       | globals: globals,
         own: Map.put(model.own, instance.name, own),
         first: Map.put(model.first, instance.name, false)
     }, [{task, instance.name} | ran]}
  end

  defp ext_source(to, globals) when is_binary(to), do: globals[to]
  defp ext_source(constant, _globals), do: constant

  # Every global; every var_external of every instance, read as its global; every own
  # tag; and no var_external in any instance's state, the opaque resource looked into on
  # purpose (decision 49), since no public call can see a stale copy.
  defp ext_check(config, runtime, model) do
    for {name, value} <- model.globals, do: assert(Runtime.get!(runtime, name) == value, name)

    for instance <- config.instances do
      program = config.programs[instance.type]
      %Runtime{instances: %{} = states} = runtime
      %Instance{env: env} = Map.fetch!(states, instance.name)

      for {name, %Tag{section: :var_external}} <- program.tags do
        assert Runtime.get!(runtime, "#{instance.name}.#{name}") == model.globals[name]
        refute Map.has_key?(env, name), "#{instance.name} holds #{name}"
      end

      for {name, value} <- model.own[instance.name],
          do: assert(Runtime.get!(runtime, "#{instance.name}.#{name}") == value)
    end
  end
end
