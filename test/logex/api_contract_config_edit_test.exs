Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.ConfigEditWalk do
  @moduledoc """
  Staged edits of a running configuration, over seeded random configurations and random
  host calls, under `api_contract_test.exs`'s contract.

  OE-2: a sixth walk takes staged edits of a running configuration
  (`Logex.Configuration.Edit`) between its cycles, over configurations of periodic tasks,
  an event task with and without an interval, two program types that share a global
  through `var_external` and hold a block two deep, and up to six instances, some on a slow
  task that skips cycles. Each candidate is the running configuration's draws with one to
  three changes allowed while running (a type's version, its timer taken out or given
  back, the blocks, an instance added, removed or retyped, an interval, a priority, the
  order of instances or tasks, a global added, removed or given another initial value, the
  wiring) and, one time in three, one refused, read back through a configuration file's
  text so that each element has its line; now and then one is accepted while an edit is
  open, from the configuration the resource runs, and supersedes it. Accept refuses exactly the diagnostics restated
  from the two configurations, in order; every host mistake is refused with a documented
  message, a candidate `check/1` refuses with `start/1`'s; and every accepted call is made
  twice and gives the same result. Its properties: the forecast is the report a test taken
  at once gives; the writes each report lists, applied to the resource before the step,
  give it after, globals, states, the instances set aside and next due times, each kept
  instance's `switched`, block list and `now` as their rules say; no step moves the clock,
  an overlap count or a trigger's sample; no state holds a var_external (decision 49); a
  step on an edit that has ended, been stepped past or been superseded is refused by the
  generation; at an edit's first test what a superseded edit left is dropped and reported
  (decision 66), and each instance a switch starts, and at a first test each instance and
  global the original lacks, is as a fresh start of the configuration started gives it;
  and a
  test then an untest with no cycle between leaves the resource as the test found it,
  every state, each set aside, the globals and the tasks, but for what either switch
  started, a tag the test joined to its global (decision 55), a timer the untest resumed
  in an instance it brought back from aside (decision 57), or gave back a resume of an
  earlier switch's after the clock moved (decision 56's known limit), and what a switch's
  own rules set: each instance's `now` the resource's (decision 56), a kept one's
  `switched` (OE-1), one set aside that the test brought back as decision 57 left it, and
  a changed interval's next due time (decision 40). Its oracles know nothing of the edit: after every step, a model of the
  scheduler seeded from the resource, M2-1's with M2-4's var_externals, runs each instance
  through `call/4` alone and must give every cycle's outputs, events, globals and states;
  no scan lets a timer gain more than the time since its own state's last scan; and a
  one-shot passes power only where its state's last scan ran the same `ons` rung with its
  condition 0. Its reach covers every refusal, every report kind and each property.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    ce_blocks ce_candidate ce_change ce_located ce_mistakes ce_op ce_qualifiers
    ce_sink ce_source ce_source_of ce_spec ce_walk ce_wire
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Program, Runtime, Scan, Tag}
  alias Logex.Configuration.Edit, as: ConfigEdit
  import Logex.ApiContract.Helper

  @report_kinds Logex.ApiContract.Helper.report_kinds()

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # The continuous task's name, nil for any other.
  defp continuous_of(%{continuous: true, name: name}), do: name
  defp continuous_of(_task), do: nil

  # ---- OE-2: the walk over a configuration's edit ----------------------------------------

  # The host's mistakes a configuration's edit refuses, and the runtime's and start/1's it
  # passes on, by their first words.
  @ce_refusals [
    {:runtime, "expected a %Logex.Runtime{} from Logex.Runtime.start/1"},
    {:not_a_configuration, "expected a %Logex.Configuration{} from"},
    {:not_an_edit, "expected a %Logex.Configuration.Edit{}"},
    {:name, "the candidate is `"},
    {:generation, "this edit expects the resource at generation"},
    {:configuration, "this edit is of another configuration"},
    {:untest_stage, "untest takes an edit"},
    {:test_stage, "test takes an edit"},
    {:assemble_stage, "assemble takes an edit"},
    {:cancel_stage, "cancel takes an edit"},
    {:invalid, "no task `"}
  ]

  # What accept refuses, by the words of each message, as the walk predicts it.
  @ce_diagnostics [
    :kind,
    :task_added,
    :task_removed,
    :single,
    :event_interval,
    :moved,
    :global_type,
    :located,
    :located_new,
    :located_removed,
    :tag_type,
    # Decision 388: a var_output a rung reads, which a hold would set; since the review of
    # RV-10 a kept instance's own such connection before the instance's first run too.
    :read_held,
    :read_held_unrun
  ]

  @ce_reach [
    :forecast,
    :round_trip,
    :round_trip_back,
    :round_trip_started,
    :round_trip_joined,
    # Decision 336: a round trip after the original held the instance unscanned, its
    # timer behind the clock, given back exactly (`ce_script(:held, ...)`).
    :round_trip_held,
    # Decision 336: a resume by the time since the last switch alone, its `last` behind
    # it, the time before it another program's hold.
    :resumed_after_hold,
    # Decision 339: so after a scan since that switch too, the candidate's.
    :resumed_after_scan,
    :unscanned_switch,
    :restart_in_edit,
    :stale,
    :assembled,
    :cancelled_accepted,
    :cancelled_untested,
    :model_after_switch,
    :model_after_prune,
    :pulse_after_switch,
    :retyped_elsewhere,
    :blocked_inside,
    :round_trip_aside,
    :round_trip_next_due,
    :resumed_by_tt,
    :pruned_left,
    :superseded,
    :superseded_aside,
    :superseded_global,
    :superseded_named_again,
    :stale_superseded,
    :with_main,
    # M6-7: an instance's tag, its block instance whole, and a member of it, whose
    # retention an edit changes.
    :retain_tag,
    :retain_block,
    :retain_member,
    # Decision 329: a value reported without a timer's `last`, and `b1` whole without a
    # member the state holds that the version switched to does not declare.
    :retain_no_last,
    :retain_undeclared,
    # Decision 347: a held global kept at its reported value through a cycle while a
    # connection of the configuration running still names it.
    :held_kept,
    # Decisions 386 and 387: a point rewired from one var_output no rung writes to
    # another, and a point no connection drove newly wired from one, held.
    :held_rewired,
    :held_newly_wired
  ]

  # The longest walk of the suite, 16.8 s to 18.2 s over 32 runs of the suite on four
  # cores, 16 alone and 16 four at once, and past ExUnit's default of 60 s on a busier
  # machine: in M3-3's mutation runs, four suites at once, it timed out twice, failing two
  # rows by a timeout that said nothing of their mutants. Its 500 configurations are what
  # its reach needs, so its time is given room rather than its draws cut.
  @tag timeout: 300_000
  test "a configuration's edit refuses every host mistake with a documented ArgumentError, " <>
         "and each step's writes rebuild the resource, which then runs as its rules say" do
    # M4-2's draws, a watchdog, `with main` and a task's kind, moved the seeded stream, and
    # {2026, 10, 13} no longer reached a `tp`'s resume in 500 configurations; this seed
    # reaches every kind and every refusal.
    :rand.seed(:exsss, {2026, 10, 19})

    for _ <- 1..500, do: ce_configuration()

    # Decision 315: then 150 configurations drawn toward what the 500 meet only now and
    # then, an edit superseded while its candidate runs, whose leftovers every prune drops
    # (`:pruned_left`), and a `tof` or `tp` resumed by its `.tt` (`:resumed_by_tt`), each
    # missed at some fresh seeds in four (decision 315's verification, `PLAN.md`).
    Process.put(:ce_bias, true)
    for _ <- 1..150, do: ce_configuration(:scripted)
    Process.delete(:ce_bias)

    # Decision 329: then 10 drawn toward `b1` reported whole while its state holds a member
    # the version switched to does not declare (`:retain_undeclared`), which the 650 meet
    # at some fresh seeds only: an edit adding `blk`'s `m`, tested and untested, superseded
    # by one that only moves `b1`'s `retain`, tested, untested and cancelled.
    for _ <- 1..10, do: ce_configuration(:leftover)

    # Decision 336: then 20 drawn toward `{7613, 10, 19}`'s round trip, a test and an untest
    # at once after the original has held the instance for some cycles since the untest
    # before, unscanned where its task is slow or an event task (`:round_trip_held`): a
    # test and an untest, each after three cycles, three cycles more, and a test and an
    # untest with no cycle before either, the round trip giving back every timer exactly.
    for _ <- 1..20, do: ce_configuration(:held)

    # The review of RV-10: then 20 drawn toward a kept instance's own connection whose
    # var_output a rung reads, accepted straight after a warm restart before the
    # instance's first run (`:read_held_unrun`): every version runs `t1` on `in`, held at 1,
    # copies its `.dn` out through a retained `out` wired to a point, which the restart puts
    # at 0, and the candidate's versions stop writing `out` and read it.
    for _ <- 1..20, do: ce_configuration(:unrun)

    assert Process.get(:ce_refused, MapSet.new()) == MapSet.new(Keyword.keys(@ce_refusals))
    assert Process.get(:ce_diagnosed, MapSet.new()) == MapSet.new(@ce_diagnostics)
    assert Process.get(:ce_kinds, MapSet.new()) == MapSet.new(@report_kinds)
    assert Process.get(:ce_reach, MapSet.new()) == MapSet.new(@ce_reach)
  end

  # A value the type checker cannot see through, so that a host's mistake is passed as the
  # host would pass it.
  defp ce_opaque(value), do: Process.get(:__opaque_to_the_type_checker__, value)

  defp ce_configuration(bias \\ nil) do
    spec = ce_spec_for(bias, ce_spec())
    Process.put(:ce_timers, Map.new(spec.versions, fn {type, v} -> {type, v.timer} end))
    {:ok, config} = ce_config(spec)
    runtime = Runtime.start(config)

    w = %{
      rt: runtime,
      model: ce_seed(runtime),
      spec: spec,
      e: nil,
      c: nil,
      stale: [],
      passed: [],
      sup: [],
      round: nil,
      prev: %{},
      onsp: %{},
      resumed: false,
      moves: %{},
      holds: %{},
      aside_at: %{},
      held_writes: %{},
      held_points: %{},
      o: nil
    }

    ce_walk(ce_script(bias, w), 50)
  end

  # The configurations drawn toward a superseded edit's leftovers begin so: an edit tested
  # and untested, superseded by one that is tested, untested and cancelled, each step
  # checked as any step of the walk is, each switch after three cycles; a candidate
  # refused leaves the rest to the walk.
  defp ce_script(nil, w), do: w

  defp ce_script(:leftover, w) do
    w
    |> ce_forced(&ce_m_added/1)
    |> ce_scripted(:test)
    |> ce_scripted(:untest)
    |> ce_forced(&ce_b1_requalified/1)
    |> ce_scripted(:test)
    |> ce_scripted(:untest)
    |> ce_scripted(:cancel)
  end

  defp ce_script(:held, w) do
    w
    |> ce_cycled(3)
    |> ce_forced(&ce_timer_dropped/1)
    |> ce_scripted(:test)
    |> ce_scripted(:untest)
    |> ce_cycle(5)
    |> ce_at_once(:test)
    |> ce_at_once(:untest)
    |> ce_scripted(:cancel)
  end

  defp ce_script(:unrun, w) do
    w
    |> ce_cycled(3)
    |> ce_warm_restart()
    |> ce_forced(&ce_out_read/1)
  end

  defp ce_script(:scripted, w) do
    w
    |> ce_accept()
    |> ce_scripted(:test)
    |> ce_scripted(:untest)
    |> ce_scripted(:accept)
    |> ce_scripted(:test)
    |> ce_scripted(:untest)
    |> ce_scripted(:cancel)
  end

  # Toward `:retain_undeclared`: every version holds `b1`, and `blk` starts with no `m`.
  defp ce_spec_for(:leftover, spec),
    do: %{
      spec
      | blocks: %{spec.blocks | m: nil},
        versions: Map.new(spec.versions, fn {type, v} -> {type, %{v | blk: true}} end)
    }

  # Toward `:round_trip_held`: every version runs `t1` on `in`, held at 1, and every
  # instance on the slow task, which three cycles may not reach.
  defp ce_spec_for(:held, spec),
    do: %{
      spec
      | instances: for(i <- spec.instances, do: %{i | task: "slow"}),
        versions: Map.new(spec.versions, fn {type, v} -> {type, %{v | ton: pick([15, 30])}} end),
        wiring: Map.new(spec.wiring, fn {name, wires} -> {name, %{wires | "in" => 1}} end)
    }

  # Toward `:read_held_unrun`: every version runs `t1` on `in`, held at 1, its `.dn` copied
  # out through a retained `out`, each instance's wired to a point of its own.
  defp ce_spec_for(:unrun, spec) do
    points = Enum.zip(Enum.map(spec.instances, & &1.name), ~w(o0 o1 o2 o3))

    ce_wire(
      %{
        spec
        | versions:
            Map.new(spec.versions, fn {type, v} ->
              {type, %{v | ton: 15, out: true, pre: false, q: %{v.q | "out" => :retain}}}
            end),
          wiring:
            Map.new(points, fn {name, point} ->
              {name, Map.merge(Map.get(spec.wiring, name, %{}), %{"in" => 1, "out" => point})}
            end)
      },
      true
    )
  end

  defp ce_spec_for(_bias, spec), do: spec

  # A candidate whose every version stops writing `out` and reads it (decision 388).
  defp ce_out_read(spec),
    do: %{
      spec
      | versions: Map.new(spec.versions, fn {type, v} -> {type, %{v | out: false, n: 2}} end)
    }

  # A warm restart, before any edit: the retained `out` keeps its 1, its point goes to 0.
  defp ce_warm_restart(w) do
    {:ok, rt} = ce_attempt(fn -> Runtime.restart(w.rt, :warm) end)
    %{w | rt: rt, model: ce_seed(rt), round: nil}
  end

  # A candidate whose every version runs no instruction on `t1`.
  defp ce_timer_dropped(spec),
    do: %{spec | versions: Map.new(spec.versions, fn {type, v} -> {type, %{v | ton: nil}} end)}

  # A candidate made from the configuration running by `change`, accepted as any.
  defp ce_forced(w, change) do
    w = %{w | spec: ce_running_spec(w)}
    spec = ce_wire(change.(w.spec), true)
    ce_configured(ce_config(spec), spec, w)
  end

  defp ce_m_added(spec), do: %{spec | blocks: %{spec.blocks | m: 1}}

  defp ce_b1_requalified(spec),
    do: %{
      spec
      | blocks: %{spec.blocks | m: nil},
        versions:
          Map.new(spec.versions, fn {type, v} ->
            {type, %{v | q: Map.update!(v.q, "b1", &ce_toggled/1)}}
          end)
    }

  defp ce_toggled(:retain), do: nil
  defp ce_toggled(_none), do: :retain

  defp ce_cycled(w, n), do: Enum.reduce(1..n, w, fn _, w -> ce_cycle(w) end)

  defp ce_at_once(%{e: nil} = w, _step), do: w
  defp ce_at_once(w, step), do: ce_step(step, w)

  # Each switch after a few cycles, so that a timer may be timing when it comes.
  defp ce_scripted(%{e: nil} = w, _step), do: w
  defp ce_scripted(w, :accept), do: ce_accept(w)
  defp ce_scripted(w, :cancel), do: ce_step(:cancel, w)
  defp ce_scripted(w, step), do: ce_step(step, Enum.reduce(1..3, w, fn _, w -> ce_cycle(w) end))

  defp ce_reach(name), do: reached(:ce_reach, name)
  defp ce_reach(name, true), do: ce_reach(name)
  defp ce_reach(_name, false), do: :ok

  # ---- the draws ---------------------------------------------------------------------------

  # One version of a program type, from one vocabulary, so that two versions share their
  # names: `x` a var_input, a var or none, which a switch makes live or unread; the timer
  # `t1`, of one kind for every version of its type (M3-2: a `ton`, a `tof`, a `tp` or an
  # `rto`; a `tof` or a `tp` alone in the configurations drawn toward a resume by `.tt`
  # since decision 315), run at one of two presets or none, its `.pre` written by logic now and
  # then, and its `.dn` copied out or not, which holds an output; a one-shot whose rung
  # changes; `n` with an initial value that changes, or none; `k`, whose type a refused
  # draw changes; `g0` a var_external, a var or none, read and now and then written; and a
  # `blk` instance, two deep, run or not.
  defp ce_timer_kinds(nil), do: ~w(ton ton tof tp rto)
  defp ce_timer_kinds(true), do: ~w(tof tp)

  defp ce_version,
    do: %{
      x: pick([:input, :var, :none]),
      timer: pick(ce_timer_kinds(Process.get(:ce_bias))),
      ton: pick([nil, 15, 30, 30, 45]),
      pre: pick([true, false, false]),
      out: pick([true, true, false]),
      ons: pick([nil, :xic, :xic, :xio]),
      n: pick([nil, 1, 2]),
      k: :bool,
      g: pick([:ext, :ext, :var, :none]),
      gw: pick([true, false, false]),
      blk: pick([true, false])
    }

  defp ce_source(v) do
    q = Map.new(Map.get(v, :q, %{}), fn {name, qualifier} -> {name, ce_word(qualifier)} end)

    decls =
      ["var_input in bool"] ++
        ce_x(v.x) ++
        ["var_output #{q["out"]}out bool", "var_output q bool", "var_output r bool"] ++
        ["var #{q["t1"]}t1 #{v.timer}", "var sp dint 40", "var s bool", "var c bool"] ++
        ["var w bool", "var rd bool"] ++
        ce_n(v.n, q["n"]) ++ ["var k #{v.k}"] ++ ce_g(v.g) ++ ce_blk(v.blk, q["b1"])

    rungs =
      ce_ton(v.timer, v.ton) ++
        if(v.pre, do: ["xio in move sp t1.pre"], else: []) ++
        if(v.out, do: ["xic t1.dn ote out"], else: []) ++
        ce_ons(v.ons) ++
        [if(v.k == :bool, do: "xic in ote k", else: "xic in move 1 k")] ++
        if(v.x == :none, do: [], else: ["xic x ote r"]) ++
        ce_g_rungs(v.g, v.gw) ++
        if(v.blk, do: ["cal b1 in w"], else: []) ++ ce_reader(v.n)

    Enum.join(decls, "\n") <> "\n\n" <> Enum.join(rungs, "\n") <> "\n"
  end

  # Decision 388: a version whose `n` is 2 reads `out`, on no draw of its own, so that a
  # hold of `out`, unwritten where its timer's rung is not drawn, is refused.
  defp ce_reader(2), do: ["xic out ote rd"]
  defp ce_reader(_n), do: []

  defp ce_x(:input), do: ["var_input x bool"]
  defp ce_x(:var), do: ["var x bool"]
  defp ce_x(:none), do: []
  defp ce_n(nil, _q), do: []
  defp ce_n(n, q), do: ["var #{q}n dint #{n}"]
  defp ce_g(:ext), do: ["var_external g0 bool"]
  defp ce_g(:var), do: ["var g0 bool"]
  defp ce_g(:none), do: []
  defp ce_blk(true, q), do: ["var #{q}b1 blk"]
  defp ce_blk(false, _q), do: []

  defp ce_word(nil), do: ""
  defp ce_word(qualifier), do: "#{qualifier} "
  defp ce_ton(_timer, nil), do: []
  defp ce_ton(timer, preset), do: ["xic in #{timer} t1 #{preset}"]
  defp ce_ons(nil), do: []
  defp ce_ons(:xic), do: ["xic in ote c ons s ote q"]
  defp ce_ons(:xio), do: ["xio in ote c ons s ote q"]
  defp ce_g_rungs(:none, _write?), do: []
  defp ce_g_rungs(_g, true), do: ["xic g0 ote w", "xic in ote g0"]
  defp ce_g_rungs(_g, false), do: ["xic g0 ote w"]

  # The two blocks, two deep: `leaf`'s timer at one of two presets, and `blk`'s member `m`
  # with an initial value that changes, or none.
  defp ce_blocks(%{leaf: preset, m: m, ons: ons} = blocks) do
    {:ok, leaf} =
      Logex.compile(
        "function_block leaf\nvar_input go bool\nvar_output done bool\nvar t ton\n\n" <>
          "xic go ton t #{preset}\n",
        name: "leaf"
      )

    member = if m, do: "var #{ce_word(Map.get(blocks, :mq))}m dint #{m}\n", else: ""
    shot = %{nil => "", xic: "xic go ons e ote f\n", xio: "xio go ons e ote f\n"}[ons]

    {:ok, blk} =
      Logex.compile(
        "function_block blk\nvar_input go bool\nvar_output done bool\nvar i1 leaf\n" <>
          "var e bool\nvar f bool\n" <> member <> "\ncal i1 go done\n" <> shot,
        name: "blk",
        types: [leaf]
      )

    blk
  end

  @ce_points [
    {"i0", :bool, "panel.i.0"},
    {"i1", :bool, "panel.i.1"},
    {"o0", :bool, "panel.q.0"},
    {"o1", :bool, "panel.q.1"},
    {"o2", :bool, "panel.q.2"},
    {"o3", :bool, "panel.q.3"}
  ]

  defp ce_spec do
    # M4-2: each task with a watchdog or none, and half the time the continuous task,
    # `main`, which an instance with no task runs, and one `with main` too.
    main =
      if :rand.uniform(2) == 1,
        do: [%{name: "main", continuous: true, single: nil, interval: nil, priority: nil}],
        else: []

    tasks =
      for task <-
            [
              %{name: "fast", single: nil, interval: 10, priority: pick([1, 2])},
              %{name: "slow", single: nil, interval: pick([20, 30]), priority: pick([1, 2, 3])},
              %{name: "ev", single: "i0", interval: pick([nil, 20]), priority: pick([0, 2])}
            ] ++ main,
          do: Map.merge(%{continuous: false, watchdog: pick([nil, 50, 500])}, task)

    on = ["fast", "slow", "slow", "ev", nil] ++ Enum.map(main, & &1.name)

    instances =
      for name <- Enum.take(Enum.shuffle(~w(m1 m2 m3 m4)), 1 + :rand.uniform(3)),
          do: %{name: name, type: pick(~w(a b)), task: pick(on)}

    spec = %{
      tasks: tasks,
      globals:
        for({name, type, at} <- @ce_points, do: %{name: name, type: type, at: at, initial: nil}) ++
          [
            %{name: "g0", type: :bool, at: nil, initial: pick([nil, 1])},
            %{name: "g1", type: :bool, at: nil, initial: nil},
            %{name: "spare", type: :dint, at: nil, initial: nil}
          ],
      instances: instances,
      versions: %{"a" => ce_version(), "b" => ce_version()},
      blocks: %{leaf: pick([20, 25]), m: pick([nil, 1, 2]), ons: pick([nil, :xic, :xio])},
      wiring: %{}
    }

    ce_wire(ce_instance_qualifiers(spec), false)
  end

  # M6-7 (decision 278): each version's qualifiers on its `out`, `t1`, `n` and `b1` lines,
  # and `blk`'s on its member `m`, drawn from a random stream of their own, so that every
  # other draw of the walk, and so its reach, is as it was before M6-7.
  defp ce_instance_qualifiers(spec),
    do: %{
      spec
      | versions:
          Map.new(spec.versions, fn {type, v} ->
            {type, Map.put(v, :q, Map.new(~w(out t1 n b1), &{&1, ce_qualifier()}))}
          end),
        blocks: Map.put(spec.blocks, :mq, ce_qualifier())
    }

  defp ce_qualifier do
    stream = Process.get(:ce_qualifier_stream, :rand.seed_s(:exsss, {2026, 10, 278}))
    {n, stream} = :rand.uniform_s(4, stream)
    Process.put(:ce_qualifier_stream, stream)
    Enum.at([nil, nil, :retain, :non_retain], n - 1)
  end

  # One candidate in two, by the same stream, the qualifiers drawn again.
  defp ce_requalify(spec), do: ce_requalify(ce_qualifier(), spec)
  defp ce_requalify(nil, spec), do: spec
  defp ce_requalify(_draw, spec), do: ce_instance_qualifiers(spec)

  # Every var_input of each instance connected, each var_output now and then to a point or
  # a global nothing else drives; with `keep?`, each instance keeps what it had where that
  # still holds.
  defp ce_wire(spec, keep?) do
    globals = Map.new(spec.globals, &{&1.name, &1})

    {wiring, _driven} =
      Enum.map_reduce(spec.instances, MapSet.new(), fn %{name: name, type: type}, driven ->
        v = spec.versions[type]
        had = if keep?, do: Map.get(spec.wiring, name, %{}), else: %{}

        ins =
          for member <- ["in"] ++ if(v.x == :input, do: ["x"], else: []),
              into: %{},
              do: {member, ce_source_of(Map.get(had, member), globals)}

        {outs, driven} =
          Enum.reduce(~w(out q r), {%{}, driven}, fn member, {outs, driven} ->
            ce_sink(Map.get(had, member), member, globals, {outs, driven})
          end)

        {{name, Map.merge(ins, outs)}, driven}
      end)

    %{spec | wiring: Map.new(wiring)}
  end

  defp ce_source_of(had, globals) when is_binary(had) do
    if Map.has_key?(globals, had), do: had, else: ce_source_of(nil, globals)
  end

  defp ce_source_of(had, _globals) when is_integer(had), do: had
  defp ce_source_of(nil, _globals), do: pick(["i0", "i1", "g1", 0, 1, 1])

  defp ce_sink(had, member, globals, {outs, driven}) when is_binary(had) do
    case Map.has_key?(globals, had) and not MapSet.member?(driven, had) do
      true -> {Map.put(outs, member, had), MapSet.put(driven, had)}
      false -> {outs, driven}
    end
  end

  defp ce_sink(nil, member, globals, {outs, driven}) do
    free =
      for name <- ~w(o0 o1 o2 o3 g1), Map.has_key?(globals, name), name not in driven, do: name

    case {free, :rand.uniform(2)} do
      {[_ | _], 1} ->
        sink = pick(free)
        {Map.put(outs, member, sink), MapSet.put(driven, sink)}

      _ ->
        {outs, driven}
    end
  end

  defp ce_text(spec) do
    tasks =
      for t <- spec.tasks,
          do:
            "task #{t.name}" <>
              ce_opt(t.continuous, " continuous") <>
              ce_opt(t.single, " single #{t.single}") <>
              ce_opt(t.interval, " interval #{t.interval}") <>
              ce_opt(t.priority, " priority #{t.priority}") <>
              ce_opt(t.watchdog, " watchdog #{t.watchdog}")

    globals =
      for g <- spec.globals,
          do:
            "var_global " <>
              ce_opt(Map.get(g, :retain), "#{Map.get(g, :retain)} ") <>
              "#{g.name} #{g.type}" <>
              ce_opt(g.at, " at #{g.at}") <>
              ce_opt(g.initial, " #{g.initial}")

    programs =
      for i <- spec.instances do
        Enum.join(
          ["program #{i.name} #{i.type}" <> ce_opt(i.task, " with #{i.task}")] ++
            for(
              {member, to} <- Enum.sort(Map.get(spec.wiring, i.name, %{})),
              do: "  #{i.name}.#{member} #{to}"
            ),
          "\n"
        )
      end

    Enum.join([Enum.join(tasks, "\n"), Enum.join(globals, "\n") | programs], "\n\n") <> "\n"
  end

  # A part of a line where its field is set, as `if` read it: nil and false are unset.
  defp ce_opt(nil, _text), do: ""
  defp ce_opt(false, _text), do: ""
  defp ce_opt(_value, text), do: text

  defp ce_programs(spec) do
    blk = ce_blocks(spec.blocks)

    Map.new(spec.versions, fn {type, v} ->
      {:ok, program} = Logex.compile(ce_source(v), name: type, types: [blk])
      {type, program}
    end)
  end

  defp ce_config(spec),
    do: Logex.Configuration.compile("plant", ce_text(spec), ce_programs(spec))

  # A candidate: the running configuration's draws with one to three changes, most of them
  # allowed while running and some refused, the wiring then mended, or drawn again.
  @ce_changes [
    :version,
    :version,
    :ton,
    :ton,
    :ton,
    :blocks,
    :add,
    :remove,
    :retype,
    :interval,
    :priority,
    :reorder,
    :reorder_tasks,
    :watchdog,
    :with_main,
    :global_add,
    :global_remove,
    :initial,
    :rewire
  ]

  @ce_refused [
    :kind,
    :task_add,
    :task_remove,
    :single,
    :event_interval,
    :move,
    :global_type,
    :located,
    :tag_type
  ]

  # One to three changes allowed while running, and one time in three one refused too.
  defp ce_candidate(spec) do
    changes =
      for(_ <- 1..:rand.uniform(3), do: pick(@ce_changes)) ++
        if(:rand.uniform(3) == 1, do: [pick(@ce_refused)], else: []) ++
        ce_biased(Process.get(:ce_bias))

    spec = Enum.reduce(changes, spec, &ce_change/2)
    ce_wire(ce_requalify(ce_qualifiers(spec)), :rewire not in changes)
  end

  # Decision 302: each unlocated global's qualifier drawn again, one candidate in two;
  # `:retain_added` and `:retain_removed` join the kinds it must reach. Until decision 315
  # these draws came from a stream of their own, since one draw more from the main stream
  # met a superseded edit's leftover tags, which no prune dropped; since decision 315 every
  # prune drops them, and the draws are the main stream's again, the walk passing at its
  # pinned seed and at 30 fresh ones, `{2026, 11, 1}` to `{2026, 11, 30}`.
  defp ce_qualifiers(spec) do
    draw = :rand.uniform(2)

    globals =
      Enum.map(spec.globals, fn g ->
        roll = :rand.uniform(6)

        cond do
          draw == 1 or g.at != nil -> g
          roll <= 3 -> Map.put(g, :retain, Enum.at([nil, :retain, :non_retain], roll - 1))
          true -> g
        end
      end)

    %{spec | globals: globals}
  end

  # A new version of a type, `k` and its timer's kind kept; or one that keeps all but its
  # timer's instruction, taken out, given back or moved to another preset, so that resumes
  # and their undoing come up.
  defp ce_change(:version, spec) do
    type = pick(~w(a b))
    was = spec.versions[type]
    %{spec | versions: Map.put(spec.versions, type, %{ce_version() | k: was.k, timer: was.timer})}
  end

  defp ce_change(:ton, spec) do
    type = pick(~w(a b))
    was = spec.versions[type]

    %{
      spec
      | versions: Map.put(spec.versions, type, %{was | ton: pick([nil, 15, 30, 45] -- [was.ton])})
    }
  end

  defp ce_change(:blocks, spec),
    do: %{
      spec
      | blocks: %{leaf: pick([20, 25]), m: pick([nil, 1, 2]), ons: pick([nil, :xic, :xio])}
    }

  defp ce_change(:add, spec) do
    case ~w(m1 m2 m3 m4 m5 m6) -- Enum.map(spec.instances, & &1.name) do
      [] ->
        spec

      free ->
        instance = %{
          name: pick(free),
          type: pick(~w(a b)),
          task: pick(["fast", "slow", "ev", nil])
        }

        %{spec | instances: spec.instances ++ [instance]}
    end
  end

  defp ce_change(:remove, %{instances: [_, _ | _] = instances} = spec),
    do: %{spec | instances: List.delete_at(instances, :rand.uniform(length(instances)) - 1)}

  defp ce_change(:remove, spec), do: spec

  # Decisions 43 and 61: a new instance under an old name, on any task.
  defp ce_change(:retype, spec) do
    i = :rand.uniform(length(spec.instances)) - 1

    instances =
      List.update_at(spec.instances, i, fn instance ->
        %{
          instance
          | type: if(instance.type == "a", do: "b", else: "a"),
            task: pick(["fast", "slow", "ev", nil])
        }
      end)

    %{spec | instances: instances}
  end

  defp ce_change(:interval, spec) do
    tasks =
      Enum.map(spec.tasks, fn
        %{interval: nil} = task ->
          task

        task ->
          if :rand.uniform(2) == 1, do: %{task | interval: pick([5, 10, 15, 20, 40])}, else: task
      end)

    %{spec | tasks: tasks}
  end

  # The continuous task takes no priority (decision 111), so its own is left out.
  defp ce_change(:priority, spec) do
    i = :rand.uniform(length(spec.tasks)) - 1

    tasks =
      List.update_at(spec.tasks, i, fn
        %{continuous: true} = task -> task
        task -> %{task | priority: pick([0, 1, 2, 3])}
      end)

    %{spec | tasks: tasks}
  end

  # Decision 129: a watchdog changes while running, and `with main` added or taken away
  # moves nothing.
  defp ce_change(:watchdog, spec) do
    i = :rand.uniform(length(spec.tasks)) - 1
    %{spec | tasks: List.update_at(spec.tasks, i, &%{&1 | watchdog: pick([nil, 30, 50, 500])})}
  end

  defp ce_change(:with_main, spec) do
    main? = Enum.any?(spec.tasks, & &1.continuous)

    instances =
      Enum.map(spec.instances, fn
        %{task: nil} = i when main? -> %{i | task: "main"}
        %{task: "main"} = i -> %{i | task: nil}
        i -> i
      end)

    %{spec | instances: instances}
  end

  defp ce_change(:reorder, spec), do: %{spec | instances: Enum.shuffle(spec.instances)}
  defp ce_change(:reorder_tasks, spec), do: %{spec | tasks: Enum.shuffle(spec.tasks)}

  defp ce_change(:global_add, spec) do
    case Enum.any?(spec.globals, &(&1.name == "g2")) do
      true ->
        spec

      false ->
        %{
          spec
          | globals:
              spec.globals ++ [%{name: "g2", type: :bool, at: nil, initial: pick([nil, 1])}]
        }
    end
  end

  defp ce_change(:global_remove, spec),
    do: %{
      spec
      | globals: Enum.reject(spec.globals, &(&1.name in ~w(spare g2) and :rand.uniform(2) == 1))
    }

  defp ce_change(:initial, spec),
    do: %{spec | globals: Enum.map(spec.globals, &ce_initial/1)}

  defp ce_change(:rewire, spec), do: spec

  # Refused at accept. Decision 129: a task made continuous or timed, its name kept: `main`
  # made periodic where it is declared, `slow` made continuous where it is not.
  defp ce_change(:kind, spec) do
    case Enum.any?(spec.tasks, & &1.continuous) do
      true ->
        %{
          spec
          | tasks:
              Enum.map(
                spec.tasks,
                &if(&1.continuous,
                  do: %{&1 | continuous: false, interval: 25, priority: 4},
                  else: &1
                )
              )
        }

      false ->
        %{
          spec
          | tasks:
              Enum.map(
                spec.tasks,
                &if(&1.name == "slow",
                  do: %{&1 | continuous: true, interval: nil, priority: nil},
                  else: &1
                )
              )
        }
    end
  end

  defp ce_change(:task_add, spec),
    do: %{
      spec
      | tasks:
          spec.tasks ++
            [
              %{
                name: "extra",
                single: nil,
                interval: 5,
                priority: 3,
                continuous: false,
                watchdog: nil
              }
            ]
    }

  defp ce_change(:task_remove, spec) do
    instances = Enum.map(spec.instances, &if(&1.task == "slow", do: %{&1 | task: nil}, else: &1))
    %{spec | tasks: Enum.reject(spec.tasks, &(&1.name == "slow")), instances: instances}
  end

  defp ce_change(:single, spec),
    do: %{
      spec
      | tasks: Enum.map(spec.tasks, &if(&1.single, do: %{&1 | single: pick(~w(i1 g1))}, else: &1))
    }

  defp ce_change(:event_interval, spec),
    do: %{
      spec
      | tasks:
          Enum.map(spec.tasks, fn
            %{single: nil} = task -> task
            %{interval: nil} = task -> %{task | interval: 20}
            task -> %{task | interval: nil}
          end)
    }

  defp ce_change(:move, spec) do
    i = :rand.uniform(length(spec.instances)) - 1
    tasks = ["fast", "slow", "ev", nil]

    %{
      spec
      | instances: List.update_at(spec.instances, i, &%{&1 | task: pick(tasks -- [&1.task])})
    }
  end

  defp ce_change(:global_type, spec),
    do: %{
      spec
      | globals:
          Enum.map(spec.globals, &if(&1.name == "spare", do: %{&1 | type: :bool}, else: &1))
    }

  defp ce_change(:located, spec) do
    case pick([:move, :new, :drop, :to_g1]) do
      :move ->
        ce_located(spec, "o3", &%{&1 | at: "panel.q.7"})

      :new ->
        %{
          spec
          | globals: spec.globals ++ [%{name: "o9", type: :bool, at: "panel.q.9", initial: nil}]
        }

      :drop ->
        %{spec | globals: Enum.reject(spec.globals, &(&1.name == "o3"))}

      :to_g1 ->
        ce_located(spec, "g1", &%{&1 | at: "panel.q.8"})
    end
  end

  defp ce_change(:tag_type, spec) do
    type = pick(~w(a b))
    v = spec.versions[type]

    %{
      spec
      | versions: Map.put(spec.versions, type, %{v | k: if(v.k == :bool, do: :dint, else: :bool)})
    }
  end

  defp ce_located(spec, name, fun),
    do: %{spec | globals: Enum.map(spec.globals, &if(&1.name == name, do: fun.(&1), else: &1))}

  defp ce_initial(%{name: "g0", initial: nil} = global), do: %{global | initial: 1}
  defp ce_initial(%{name: "g0"} = global), do: %{global | initial: nil}
  defp ce_initial(global), do: global

  # ---- what accept refuses, restated from the two configurations -------------------------

  defp ce_predicted(o, c, rt) do
    tasks = Map.new(o.tasks, &{&1.name, &1})
    globals = Map.new(o.globals, &{&1.name, &1})
    instances = Map.new(o.instances, &{&1.name, &1})

    # Decision 129, restated: an instance runs untimed where it has no task or names the
    # continuous task, and one that names a task whose kind changed is told nothing more.
    untimed = fn config -> Enum.find_value(config.tasks, :none, &continuous_of/1) end

    rekinded =
      for t <- c.tasks, w = tasks[t.name], w != nil, w.continuous != t.continuous, do: t.name

    places = {untimed.(o), untimed.(c), rekinded}

    own =
      Enum.flat_map(c.tasks, &ce_task(Map.get(tasks, &1.name), &1)) ++
        Enum.flat_map(c.globals, &ce_global(Map.get(globals, &1.name), &1)) ++
        Enum.flat_map(c.instances, &ce_moved(Map.get(instances, &1.name), &1, places))

    kept_tasks = MapSet.new(c.tasks, & &1.name)
    kept_globals = MapSet.new(c.globals, & &1.name)

    gone =
      for(
        t <- o.tasks,
        t.name not in kept_tasks,
        do:
          {:task_removed, nil,
           "task `#{t.name}` (line #{t.line} of the running configuration) is removed: a task is removed only with a restart"}
      ) ++
        for g <- o.globals,
            g.at != nil,
            g.name not in kept_globals,
            do:
              {:located_removed, nil,
               "`#{g.name}` at `#{g.at}` (line #{g.line} of the running configuration) is removed: located I/O changes only with a restart"}

    types =
      Enum.uniq(
        for i <- c.instances, Map.get(instances, i.name, %{type: nil}).type == i.type, do: i.type
      )

    typed =
      for type <- types,
          was = o.programs[type].tags["k"].type,
          now = c.programs[type].tags["k"],
          was != now.type,
          do:
            {:tag_type, now.line,
             "`k` is a #{was} in the running program and a #{now.type} in the candidate: a tag's type changes only with a restart"}

    {read_test, read_untest} = ce_read_held(o, c, rt)
    Enum.sort_by(own ++ read_test, &elem(&1, 1)) ++ gone ++ read_untest ++ typed
  end

  # Decision 388, restated from the two configurations' text: each connection of the
  # configuration a direction starts from a var_output no rung writes and a rung reads, to a
  # global the direction holds, but a kept instance's own that both make, refused, by the
  # line of the first rung that reads it in its program's text; the candidate's at its own
  # line, the running configuration's, which an untest would hold, after the others. Since
  # the review of RV-10 a kept instance's own is refused too where its var_output holds
  # another value than its point in the resource at accept, as only a start or a restart
  # before the instance's first run leaves it (`:read_held_unrun`).
  defp ce_read_held(o, c, rt) do
    {for(
       {conn, line, how, own} <- ce_held_readers(o, c, rt),
       do:
         {ce_read_kind(own), conn.line,
          ce_read_message(conn, c, {"", line, ce_how(how, :test)}, own)}
     ),
     for(
       {conn, line, how, own} <- ce_held_readers(c, o, rt),
       do:
         {ce_read_kind(own), nil,
          ce_read_message(
            conn,
            o,
            {" (line #{conn.line} of the running configuration)", line, ce_how(how, :untest)},
            own
          )}
     )}
  end

  defp ce_held_readers(from, to, rt) do
    driven = ce_drives(from)
    held = MapSet.new(for {:held, g, _} <- ce_held(from, to, %{globals: %{}}), do: g)
    types = Map.new(to.instances, &{&1.name, &1.type})
    stopped = Map.new(from.instances, &{&1.name, &1.type})
    made = MapSet.new(from.connections, &{&1.instance, &1.member, &1.to})

    for conn <- to.connections,
        conn.to in held,
        conn.member in ~w(out q r),
        program = to.programs[types[conn.instance]],
        not ce_writes?(program, conn.member),
        line = ce_read_line(program, conn.member),
        line != nil,
        own <- [
          MapSet.member?(made, {conn.instance, conn.member, conn.to}) and
            stopped[conn.instance] == types[conn.instance]
        ],
        values <- [ce_own_values(own, conn, rt)],
        ce_own_refused?(values),
        do: {conn, line, conn.to in driven, values}
  end

  # A kept instance's own connection: the var_output's value and its point's in the
  # resource at accept; any other: nil, refused as before.
  defp ce_own_values(false, _conn, _rt), do: nil

  defp ce_own_values(true, conn, rt),
    do: {rt.instances[conn.instance].env[conn.member], Runtime.get!(rt, conn.to)}

  defp ce_own_refused?(nil), do: true
  defp ce_own_refused?({was, value}), do: was !== value

  defp ce_read_kind(nil), do: :read_held
  defp ce_read_kind({_was, _value}), do: :read_held_unrun

  defp ce_read_line(program, member),
    do:
      program.source
      |> String.split("\n")
      |> Enum.find_index(&(&1 =~ ~r/\bxi[co] #{member}\b/))
      |> ce_line_of()

  defp ce_line_of(nil), do: nil
  defp ce_line_of(index), do: index + 1

  defp ce_how(true, :test), do: "the candidate stops driving"
  defp ce_how(true, :untest), do: "only the candidate drives"
  defp ce_how(false, :test), do: "the candidate holds"
  defp ce_how(false, :untest), do: "an untest holds"

  defp ce_read_message(conn, config, {at, line, how}, nil) do
    type = Enum.find(config.instances, &(&1.name == conn.instance)).type

    "`#{conn.instance}.#{conn.member}`#{at} is a var_output no rung of `#{type}` writes and " <>
      "line #{line} of `#{type}` reads, wired to `#{conn.to}`, a global #{how}: holding it " <>
      "would change what that rung gives, so a held point is wired to a var_output a rung " <>
      "reads only with a restart"
  end

  defp ce_read_message(conn, config, {at, line, how}, {was, value}) do
    type = Enum.find(config.instances, &(&1.name == conn.instance)).type

    "`#{conn.instance}.#{conn.member}`#{at} is a var_output no rung of `#{type}` writes and " <>
      "line #{line} of `#{type}` reads, wired to `#{conn.to}`, a global #{how}, and holds " <>
      "#{inspect(was)} where `#{conn.to}` holds #{inspect(value)} until `#{conn.instance}` " <>
      "first runs after a start or a restart: holding it now would change what that rung " <>
      "gives, so the edit is accepted only once `#{conn.instance}` has run, or with a restart"
  end

  defp ce_task(nil, t),
    do: [{:task_added, t.line, "task `#{t.name}` is added: a task is added only with a restart"}]

  defp ce_task(%{continuous: was} = w, %{continuous: now} = t) when was != now do
    kind = fn
      %{continuous: true} -> "continuous"
      %{single: nil} -> "periodic"
      _ -> "an event task"
    end

    [
      {:kind, t.line,
       "task `#{t.name}` is #{kind.(w)} in the running configuration and #{kind.(t)} in the candidate: a task's kind changes only with a restart"}
    ]
  end

  defp ce_task(was, t) do
    single = ce_single_changed(was.single != t.single, was, t)

    interval =
      ce_interval_changed(
        was.single != nil and was.single == t.single and
          was.interval == nil != (t.interval == nil),
        t
      )

    single ++ interval
  end

  defp ce_single_changed(true, was, t),
    do: [
      {:single, t.line,
       "task `#{t.name}`'s single changes from #{ce_named(was.single)} to #{ce_named(t.single)}: a task's single changes only with a restart"}
    ]

  defp ce_single_changed(false, _was, _t), do: []

  defp ce_interval_changed(true, t),
    do: [
      {:event_interval, t.line,
       "task `#{t.name}` has a single, and its interval is #{ce_added(t.interval)}: an event task's interval is added or removed only with a restart"}
    ]

  defp ce_interval_changed(false, _t), do: []

  defp ce_added(nil), do: "removed"
  defp ce_added(_interval), do: "added"

  defp ce_named(nil), do: "none"
  defp ce_named(name), do: "`#{name}`"

  defp ce_global(nil, %{at: nil}), do: []

  defp ce_global(nil, g),
    do: [
      {:located_new, g.line,
       "`#{g.name}` at `#{g.at}` is added: located I/O changes only with a restart"}
    ]

  defp ce_global(was, g) do
    typed = ce_global_retyped(was.type != g.type, was, g)
    located = ce_relocated({was.at, g.at}, g)
    typed ++ located
  end

  defp ce_global_retyped(true, was, g),
    do: [
      {:global_type, g.line,
       "`#{g.name}` is a #{was.type} global in the running configuration and a #{g.type} in the candidate: a global's type changes only with a restart"}
    ]

  defp ce_global_retyped(false, _was, _g), do: []

  defp ce_relocated({same, same}, _g), do: []

  defp ce_relocated({nil, at}, g),
    do: [
      {:located, g.line,
       "`#{g.name}` has no location in the running configuration and is at `#{at}` in the candidate: located I/O changes only with a restart"}
    ]

  defp ce_relocated({at, nil}, g),
    do: [
      {:located, g.line,
       "`#{g.name}` is at `#{at}` in the running configuration and has no location in the candidate: located I/O changes only with a restart"}
    ]

  defp ce_relocated({a, b}, g),
    do: [
      {:located, g.line,
       "`#{g.name}` is at `#{a}` in the running configuration and at `#{b}` in the candidate: located I/O changes only with a restart"}
    ]

  defp ce_moved(%{type: type, task: was}, %{type: type, task: task} = i, {o, c, rekinded}) do
    {from, to} = {ce_place(was, o), ce_place(task, c)}
    ce_moved_to(was in rekinded or task in rekinded, {from, to}, i)
  end

  defp ce_moved(_was, _instance, _places), do: []

  defp ce_moved_to(true, _places, _i), do: []
  defp ce_moved_to(false, {{:untimed, _}, {:untimed, _}}, _i), do: []
  defp ce_moved_to(false, {same, same}, _i), do: []

  defp ce_moved_to(false, {from, to}, i),
    do: [
      {:moved, i.line,
       "`#{i.name}` runs #{ce_with(from)} in the running configuration and #{ce_with(to)} in the candidate: an instance moves to another task only with a restart"}
    ]

  defp ce_place(nil, untimed), do: {:untimed, untimed}
  defp ce_place(untimed, untimed), do: {:untimed, untimed}
  defp ce_place(task, _untimed), do: task

  defp ce_with({:untimed, :none}), do: "with no task"
  defp ce_with({:untimed, task}), do: "with `#{task}`"
  defp ce_with(task), do: "with `#{task}`"

  # ---- the walk ----------------------------------------------------------------------------

  defp ce_walk(w, 0), do: w

  # Right after a test, half the time its untest with no cycle between, the round trip.
  defp ce_walk(%{round: {_, _, _}} = w, n) when n > 0,
    do:
      ce_walk(
        if(:rand.uniform(3) > 1, do: ce_step(:untest, w), else: ce_op(:rand.uniform(12), w)),
        n - 1
      )

  # Right after a switch that resumed a timer, often the switch back, at once or after a
  # short cycle that its task may not scan, which gives the resume back (fix F11).
  defp ce_walk(%{resumed: true, e: edit} = w, n) when n > 0 and edit != nil do
    w = %{w | resumed: false}

    case :rand.uniform(4) do
      1 -> ce_walk(ce_step(:back, w), n - 1)
      2 -> ce_walk(w, n)
      _ -> ce_walk(ce_step(:back, ce_cycle(w, 5)), n - 1)
    end
  end

  defp ce_walk(w, n), do: ce_walk(ce_op(:rand.uniform(12), w), n - 1)

  defp ce_op(op, w) when op <= 5, do: ce_cycle(w)
  defp ce_op(op, %{e: nil} = w) when op in 6..8, do: ce_accept(w)

  # An edit open, now and then another accepted over it, which supersedes it (§4.9): the
  # running configuration's draws changed, the edit it supersedes never stepped again.
  defp ce_op(op, w) when op in 6..9 and w.e != nil do
    case :rand.uniform(ce_supersede(Process.get(:ce_bias))) do
      1 -> ce_accept(w)
      _ -> ce_step(pick([:test, :untest, :assemble, :cancel, :back, :back]), w)
    end
  end

  defp ce_op(9, w), do: ce_cycle(w)

  defp ce_op(10, w), do: ce_restart(w)
  defp ce_op(11, w), do: ce_stale(w)
  defp ce_op(12, w), do: ce_mistakes(w)

  # Toward a superseded edit's leftovers: a new version of a type, which adds or drops a
  # tag, and an instance retyped, whose prune its type's plan does not make.
  defp ce_biased(nil), do: []
  defp ce_biased(true), do: [pick([:version, :retype]), :retype]

  defp ce_supersede(nil), do: 6
  defp ce_supersede(true), do: 2

  defp ce_attempt(fun) do
    result = fun.()
    assert fun.() == result, "the same call gave two results"
    {:ok, result}
  rescue
    error in ArgumentError ->
      kind = Enum.find(@ce_refusals, fn {_, words} -> String.contains?(error.message, words) end)
      assert kind, "undocumented refusal: #{error.message}"
      reached(:ce_refused, elem(kind, 0))
      {:refused, elem(kind, 0), error.message}
  end

  # A cycle, against the model seeded from the resource after the last step, and the two
  # oracles that know nothing of an edit: no scan lets a timer gain more than the time
  # since its instance's last scan, or, where a switch came since that scan, than the
  # time since the walk last saw the timer run, since by decisions 339 to 341 a timer the
  # program holding it runs catches up the time that program held it unscanned before a
  # switch, whoever scanned it since (the exact amount is `ce_restated!/4`'s); and a
  # one-shot passes power only where its instance's last scan ran the same `ons` rung
  # with its condition 0.
  defp ce_cycle(w), do: ce_cycle(w, pick([0, 5, 10, 10, 15, 30]))

  defp ce_gain_bound(false, gap, _since_ran), do: gap
  defp ce_gain_bound(true, _gap, since_ran), do: since_ran

  # A run stamps a timer's `last` with the scan's time.
  defp ce_ran(true, at, now, prev), do: Map.put(prev, at, now)
  defp ce_ran(false, _at, _now, prev), do: prev

  defp ce_cycle(w, elapsed) do
    # Inputs change now and then, so that a timer times for long enough to be done.
    inputs = for name <- ~w(i0 i1), :rand.uniform(4) == 1, into: %{}, do: {name, pick([0, 1])}
    {:ok, {rt, outputs, events}} = ce_attempt(fn -> Runtime.cycle(w.rt, elapsed, inputs) end)

    {model, expected_outputs, expected_events} =
      ce_model_cycle(w.rt.config, w.model, elapsed, inputs)

    assert events == expected_events
    assert outputs == expected_outputs
    assert rt.globals == model.globals
    assert rt.instances == model.states

    # Decision 347: a global the last step reported held keeps the value it reported,
    # whatever the configuration running copies out, until the next step or restart.
    for {global, value} <- w.held_points do
      assert rt.globals[global] == value, "#{global} was held at #{value}"
      ce_reach(:held_kept, Enum.any?(rt.config.connections, &(&1.to == global)))
    end

    {prev, onsp} =
      Enum.reduce(events, {w.prev, w.onsp}, fn
        {:ran, _task, name, now}, {prev, onsp} ->
          before = w.rt.instances[name]
          later = rt.instances[name]
          # Each state's own history: a retyped instance's old state, set aside, and its
          # new one share a name.
          key = {name, later.type}
          gap = now - Map.get(prev, key, 0)

          ran =
            for path <- [["t1"], ["b1", "i1", "t"]],
                %{"acc" => was} <- [get_in(before.env, path)],
                %{"acc" => acc, "last" => last} <- [get_in(later.env, path)] do
              bound = ce_gain_bound(before.switched, gap, now - Map.get(prev, {key, path}, 0))

              assert(
                acc - was <= bound,
                "#{name}.#{Enum.join(path, ".")} gained #{acc - was} in #{bound} ms"
              )

              {{key, path}, last}
            end

          rung = ce_ons_rung(rt.config.programs[later.type])
          ce_pulsed!(later.env["q"] == 1 and rung != nil, onsp, key, {rung, name, before})

          prev =
            Enum.reduce(ran, Map.put(prev, key, now), fn {at, last}, prev ->
              ce_ran(last == now, at, now, prev)
            end)

          {prev, Map.put(onsp, key, ce_ons_last(rung, later.env["c"]))}

        _event, acc ->
          acc
      end)

    ce_reach(
      :unscanned_switch,
      Enum.any?(rt.instances, fn {_n, s} -> s.switched end) and w.round != nil
    )

    %{w | rt: rt, model: model, prev: prev, onsp: onsp, round: nil}
  end

  defp ce_moves_pre?(%Program{source: source}), do: source =~ "move sp t1.pre"

  defp ce_ons_rung(%{source: source}),
    do: Enum.find(String.split(source, "\n"), &String.contains?(&1, " ons "))

  # A one-shot that passes power passes it only where its state's last scan ran the same
  # rung with its condition 0.
  defp ce_pulsed!(true, onsp, key, {rung, name, before}) do
    assert Map.get(onsp, key) == {rung, 0}, "#{name}'s one-shot pulsed"
    ce_reach(:pulse_after_switch, before.switched)
  end

  defp ce_pulsed!(false, _onsp, _key, _seen), do: nil

  defp ce_ons_last(nil, _c), do: nil
  defp ce_ons_last(rung, c), do: {rung, c}

  defp ce_accept(w) do
    w = %{w | spec: ce_running_spec(w)}
    spec = ce_candidate(w.spec)
    ce_configured(ce_config(spec), spec, w)
  end

  defp ce_configured({:ok, candidate}, spec, w), do: ce_accepted(candidate, spec, w)
  defp ce_configured({:error, _diagnostics}, _spec, w), do: w

  # The draws of the configuration the resource runs: an open edit's candidate under test,
  # its original otherwise.
  defp ce_running_spec(%{e: nil, spec: spec}), do: spec

  defp ce_running_spec(%{e: edit, c: {_candidate, spec}} = w),
    do: ce_spec_running(ConfigEdit.stage(edit), spec, w.spec)

  defp ce_spec_running(:testing, candidate, _original), do: candidate
  defp ce_spec_running(_stage, _candidate, original), do: original

  defp ce_accepted(candidate, spec, w) do
    predicted = ce_predicted(w.rt.config, candidate, w.rt)

    ce_accept_answered(
      ce_attempt(fn -> ConfigEdit.accept(w.rt, candidate) end),
      predicted,
      {candidate, spec, w}
    )
  end

  defp ce_accept_answered({:ok, {:error, diagnostics}}, predicted, {_candidate, _spec, w}) do
    assert predicted != []

    assert Enum.map(diagnostics, &{&1.line, &1.message}) ==
             Enum.map(predicted, &{elem(&1, 1), elem(&1, 2)})

    for {kind, _, _} <- predicted, do: reached(:ce_diagnosed, kind)
    w
  end

  defp ce_accept_answered({:ok, {:ok, edit, forecast}}, predicted, {candidate, spec, w}) do
    assert predicted == [], inspect(predicted)
    ce_report!(forecast)
    # The forecast is the report a test taken now gives.
    {_edit, _rt, report} = ConfigEdit.test(edit, w.rt)
    assert report == forecast
    ce_reach(:forecast)

    retyped =
      for i <- candidate.instances,
          o <- w.rt.config.instances,
          o.name == i.name,
          o.type != i.type,
          o.task != i.task,
          do: i

    ce_reach(:retyped_elsewhere, retyped != [])

    # Decision 129: `with main` added or taken away, an instance kept on its type.
    ce_reach(
      :with_main,
      Enum.any?(candidate.instances, fn i ->
        Enum.any?(
          w.rt.config.instances,
          &(&1.name == i.name and &1.type == i.type and &1.task != i.task and
              Enum.sort([&1.task, i.task]) == Enum.sort([nil, "main"]))
        )
      end)
    )

    ce_reach(:superseded, w.e != nil)
    sup = ce_superseded(w.e, w.sup)
    %{w | e: edit, c: {candidate, spec}, o: w.rt.config, round: nil, sup: sup}
  end

  defp ce_superseded(nil, sup), do: sup
  defp ce_superseded(edit, sup), do: [edit | sup]

  defp ce_report!(report) do
    assert report == Enum.sort(report)
    keys = for {kind, name, _detail} <- report, do: {kind, name}
    assert keys == Enum.uniq(keys)

    for {kind, _name, _detail} <- report do
      assert kind in @report_kinds
      reached(:ce_kinds, kind)
    end
  end

  @ce_allowed %{
    test: [:accepted, :untested],
    untest: [:testing],
    assemble: [:testing],
    cancel: [:accepted, :untested]
  }

  defp ce_step(:back, w), do: ce_step(ce_back(ConfigEdit.stage(w.e)), w)

  defp ce_step(step, w) do
    stage = ConfigEdit.stage(w.e)
    allowed? = stage in @ce_allowed[step]
    result = ce_attempt(fn -> apply(ConfigEdit, step, [w.e, w.rt]) end)
    ce_stepped(step, stage, allowed?, result, w)
  end

  defp ce_stepped(_step, _stage, false, result, w) do
    assert {:refused, _kind, _message} = result
    w
  end

  defp ce_stepped(step, stage, true, {:ok, {next, rt, report}}, w)
       when step in [:test, :untest] do
    ce_report!(report)
    assert ConfigEdit.stage(next) == ce_stage_after(step)
    assert rt.config == ConfigEdit.running(next)
    ce_unmoved!(w.rt, rt, report)
    ce_rebuilt!(w.rt, rt, report, :switch)
    first? = step == :test and stage == :accepted
    {holds, aside_at} = ce_holds(w, rt, first?)
    {held, set_aside} = ce_hold_start(first?, w)
    last = ce_held_writes(first?, w)

    held_writes =
      ce_restated!(w.rt, rt, report, {:switch, first?, {w.moves, held, set_aside, last}})

    ce_one_copy!(rt, ce_switched_to(step, w))
    ce_round!(step, w, rt, report)
    ce_reach(:model_after_switch)
    _ = stage

    %{
      w
      | e: next,
        rt: rt,
        model: ce_seed(rt),
        stale: [w.e | w.stale],
        passed: w.sup ++ w.passed,
        sup: [],
        round: ce_round_open(step, w, report),
        resumed: Enum.any?(report, &match?({:resumed, _, _}, &1)),
        moves: ce_moves(w.rt, report),
        holds: holds,
        aside_at: aside_at,
        held_writes: held_writes,
        held_points: ce_held_points(report)
    }
  end

  defp ce_stepped(step, stage, true, {:ok, {kept, rt, report}}, w) do
    ce_report!(report)
    ce_unmoved!(w.rt, rt, report)
    ce_pruned!({step, stage}, {w, rt, report})

    # Cancel from accept leaves what a superseded edit set aside, which no configuration
    # here runs, for the next edit's first test to drop (decision 66).
    ce_one_copy!(rt, ce_left_running(stage, rt))
    assert rt.config == kept
    {_, spec} = w.c
    spec = ce_spec_kept(step, spec, w.spec)

    %{
      w
      | e: nil,
        c: nil,
        rt: rt,
        model: ce_seed(rt),
        spec: spec,
        stale: [w.e | w.stale],
        passed: w.sup ++ w.passed,
        sup: [],
        round: nil,
        held_points: ce_points_after(stage, report, w.held_points)
    }
  end

  # Decision 347: the globals a step reports held, by name, each at the value it reports;
  # cancel from accept changes nothing, so what the last step held stays held.
  defp ce_held_points(report),
    do:
      for(
        {:held, name, value} <- report,
        not String.contains?(name, "."),
        into: %{},
        do: {name, value}
      )

  defp ce_points_after(:accepted, [], points), do: points
  defp ce_points_after(_stage, report, _points), do: ce_held_points(report)

  # An edit's first test knows nothing of the var_outputs an earlier edit's switch started
  # at a held global's value.
  defp ce_held_writes(true, _w), do: %{}
  defp ce_held_writes(false, w), do: w.held_writes

  # Decisions 339 to 341, restated from the two configurations, the walk's own record of
  # the edit's switches and each state alone: a timer's time runs only while a program that
  # runs it holds the instance, and not while it is set aside. For each kept instance,
  # `{held, prior}`: the time from which the program that holds it has held it, and the
  # time the other held it from before, each nil before the edit's first switch. A switch
  # with no scan of the instance and no time since this edit's last one only gives it back
  # to the program that held it before, which holds it on from then: the two swap; any
  # other ends the hold of the program it stops, which held it from `held` to now. And for
  # each instance this edit sets aside, the time it was set aside.
  defp ce_holds(w, later, first?) do
    {before, at} = {w.rt, w.rt.now}
    {from, to} = {before.config, later.config}
    {holds, aside_at} = ce_hold_start(first?, w)
    types = Map.new(to.instances, &{&1.name, &1.type})

    holds =
      for %{name: name, type: type} <- from.instances,
          types[name] == type,
          into: %{},
          do:
            {name,
             ce_hold(
               ce_given?(first?, before.instances[name], at),
               Map.get(holds, name, {nil, nil}),
               at
             )}

    aside =
      for %{name: name, type: type} <- from.instances,
          types[name] != type,
          into: %{},
          do: {name, at}

    {holds, Map.merge(aside_at, aside)}
  end

  # An edit's first test knows nothing of an earlier edit's holds or what it set aside.
  defp ce_hold_start(true, _w), do: {%{}, %{}}
  defp ce_hold_start(false, w), do: {w.holds, w.aside_at}

  # The hold's start of the program a switch stops, or the time an instance back from
  # aside was set aside.
  defp ce_since(false, {name, holds, _aside_at}), do: elem(Map.get(holds, name, {nil, nil}), 0)
  defp ce_since(true, {name, _holds, aside_at}), do: Map.get(aside_at, name)

  # A switch that only gives the instance back resumes nothing more than it gives back.
  defp ce_resumed_to(true, base, _clock), do: base
  defp ce_resumed_to(false, base, {now, since}), do: base + now - max(base, since || base)

  defp ce_move(true, move), do: move
  defp ce_move(false, _move), do: nil

  # A switch that only gives the instance back: not the edit's first, with no scan since
  # the last (`switched`) and no time (its `now` the one that switch gave it).
  defp ce_given?(false, %{switched: true, now: at}, at), do: true
  defp ce_given?(_first?, _state, _at), do: false

  defp ce_hold(true, {held, prior}, _at), do: {prior, held}
  defp ce_hold(false, {held, _prior}, at), do: {at, held}

  # What this edit's last switch moved a timer's `last` from, where this switch only gives
  # the instance back and it is still where that switch left it (fix F11, decision 336).
  defp ce_given_back(left, {found, left}, true), do: found
  defp ce_given_back(last, _move, _given?), do: last

  # Each move of a kept instance's timer's `last` a switch reports, by path, from the
  # `last` it found to the one it left, for the next switch to give back.
  defp ce_moves(before, report),
    do:
      Map.new(
        for {kind, path, gap} <- report,
            kind in [:resumed, :resume_undone],
            [name | rest] = String.split(path, "."),
            state = before.instances[name],
            state != nil,
            not Enum.any?(report, &match?({:instance_back, ^name, _}, &1)),
            %{"last" => last} = get_in(state.env, rest),
            do: {path, {last, ce_last_moved(kind, last, gap)}}
      )

  defp ce_last_moved(:resumed, last, gap), do: last + gap
  defp ce_last_moved(:resume_undone, last, gap), do: last - gap

  defp ce_back(:testing), do: :untest
  defp ce_back(_stage), do: :test

  defp ce_stage_after(:test), do: :testing
  defp ce_stage_after(:untest), do: :untested

  defp ce_switched_to(:test, w), do: ConfigEdit.running(w.e)
  defp ce_switched_to(:untest, w), do: elem(w.c, 0)

  defp ce_round_open(:test, w, report), do: {w.rt, report, w.aside_at}
  defp ce_round_open(:untest, _w, _report), do: nil

  defp ce_pruned!({:cancel, :accepted}, {w, rt, report}) do
    assert report == []
    assert %{rt | generation: w.rt.generation} == w.rt
    ce_reach(:cancelled_accepted)
  end

  defp ce_pruned!({step, _stage}, {w, rt, report}) do
    ce_rebuilt!(w.rt, rt, report, :prune)
    ce_restated!(w.rt, rt, report, {:prune, ce_pruned_to(step, w)})
    assert rt.aside == %{}
    ce_reach(ce_pruned_reach(step))
    ce_reach(:model_after_prune)
  end

  defp ce_pruned_to(:assemble, w), do: w.o
  defp ce_pruned_to(_cancel, w), do: elem(w.c, 0)

  # M6-7 (decisions 270 and 278), restated from the two versions' texts: a tag's line's
  # `retain` alone retains it, `non_retain` and none one; inside `b1`, `blk`'s member `m`
  # by its own line's qualifier where it has one and otherwise by `b1`'s, every other member
  # by `b1`'s, `i1` whole; `b1` reported whole where every member of either version
  # changes alike, and otherwise each member that changes.
  defp ce_retains(from, to) do
    tops =
      for name <- ~w(out t1 n),
          Map.has_key?(from.tags, name) and Map.has_key?(to.tags, name),
          {was, now} = {ce_mark(from.source, name), ce_mark(to.source, name)},
          was == :retain != (now == :retain),
          do: {ce_requalified(now == :retain), name}

    tops ++
      ce_block_retains(Map.has_key?(from.tags, "b1") and Map.has_key?(to.tags, "b1"), from, to)
  end

  defp ce_block_retains(false, _from, _to), do: []

  defp ce_block_retains(true, from, to) do
    {was, now} = {ce_members(from), ce_members(to)}
    all = Enum.uniq(Map.keys(was) ++ Map.keys(now))

    changed =
      for {member, kept} <- now,
          Map.has_key?(was, member) and was[member] != kept,
          do: {member, ce_requalified(kept)}

    for kind <- [:retain_added, :retain_removed],
        members = for({member, ^kind} <- changed, do: member),
        entry <- ce_whole(Enum.sort(members) == Enum.sort(all), kind, members),
        do: entry
  end

  defp ce_whole(_all?, _kind, []), do: []
  defp ce_whole(true, kind, _members), do: [{kind, "b1"}]
  defp ce_whole(false, kind, members), do: for(member <- members, do: {kind, "b1." <> member})

  # Each member of a version's `b1`, `i1` whole, to whether it is retained.
  defp ce_members(program) do
    b1 = ce_mark(program.source, "b1") == :retain
    blk = program.blocks["blk"].body.source

    Map.merge(
      Map.new(~w(go done i1 e f), &{&1, b1}),
      ce_member_m(Regex.run(~r/^var ((?:non_)?retain )?m dint/m, blk), b1)
    )
  end

  defp ce_member_m(nil, _b1), do: %{}
  defp ce_member_m([_line], b1), do: %{"m" => b1}
  defp ce_member_m([_line, ""], b1), do: %{"m" => b1}
  defp ce_member_m([_line, "retain "], _b1), do: %{"m" => true}
  defp ce_member_m([_line, "non_retain "], _b1), do: %{"m" => false}

  defp ce_mark(source, name),
    do: ce_marked(Regex.run(~r/^var(?:_output)? (\S+) #{name} /m, source))

  defp ce_marked([_line, "retain"]), do: :retain
  defp ce_marked([_line, "non_retain"]), do: :non_retain
  defp ce_marked(_none), do: nil

  # Decision 329: `b1` whole as the image keeps it, the members the version switched to
  # declares, `m` left out where its `blk` declares none, though the state still holds it.
  defp ce_declared(value, "b1", to), do: ce_only(value, Map.has_key?(ce_members(to), "m"))
  defp ce_declared(value, _path, _to), do: value

  defp ce_only(value, true), do: value
  defp ce_only(value, false), do: Map.delete(value, "m")

  # Decision 329: as the image keeps it, a timer's `last` left out at any depth.
  defp ce_held_at(env, path), do: image_kept(get_in(env, String.split(path, ".")))

  defp ce_retain_reach(["b1"]), do: :retain_block
  defp ce_retain_reach(["b1", _member]), do: :retain_member
  defp ce_retain_reach([_tag]), do: :retain_tag

  # Decision 302, restated: `retain` alone retains, `non_retain` and none are one.
  defp ce_retained(%{retain: :retain}), do: true
  defp ce_retained(_global), do: false

  defp ce_requalified(true), do: :retain_added
  defp ce_requalified(false), do: :retain_removed

  defp ce_pruned_reach(:assemble), do: :assembled
  defp ce_pruned_reach(_cancel), do: :cancelled_untested

  defp ce_left_running(:accepted, _rt), do: nil
  defp ce_left_running(_stage, rt), do: rt.config

  defp ce_spec_kept(:assemble, candidate, _original), do: candidate
  defp ce_spec_kept(_cancel, _candidate, original), do: original

  # Each report kind of the configuration's, against its rule restated from the two
  # configurations' text and the resource before the step; and what a step leaves in every
  # running state, read from its program's text: a switch every tag its program declares
  # but a var_external, and a prune those alone.
  defp ce_restated!(before, later, report, {:switch, first?, {moves, holds, aside_at, last}}) do
    {from, to} = {before.config, later.config}
    {before, dropped} = ce_left(before, from, first?)
    was = Map.new(from.tasks, &{&1.name, &1})

    tasks =
      for(
        t <- to.tasks,
        o = was[t.name],
        o.interval != t.interval,
        do: {:interval, t.name, {o.interval, t.interval}}
      ) ++
        for(
          t <- to.tasks,
          o = was[t.name],
          o.priority != t.priority,
          do: {:priority, t.name, {o.priority, t.priority}}
        ) ++
        for(
          t <- to.tasks,
          o = was[t.name],
          (o.watchdog || 500) != (t.watchdog || 500),
          do: {:watchdog, t.name, {o.watchdog || 500, t.watchdog || 500}}
        ) ++
        for t <- to.tasks,
            o = was[t.name],
            o.interval != t.interval,
            next = before.tasks[t.name].next_due,
            min(next, before.now + t.interval) != next,
            do: {:next_due, t.name, {next, min(next, before.now + t.interval)}}

    old = Map.new(from.globals, &{&1.name, &1})

    globals =
      for(
        g <- to.globals,
        not Map.has_key?(before.globals, g.name),
        do: {:added, g.name, g.initial || 0}
      ) ++
        for(
          g <- to.globals,
          Map.has_key?(before.globals, g.name),
          o = old[g.name],
          o != nil and (o.initial || 0) != (g.initial || 0),
          do: {:initial_changed, g.name, {o.initial || 0, g.initial || 0}}
        ) ++
        for(
          g <- to.globals,
          Map.has_key?(before.globals, g.name),
          o = old[g.name],
          o != nil and ce_retained(o) != ce_retained(g),
          do: {ce_requalified(ce_retained(g)), g.name, later.globals[g.name]}
        ) ++ ce_held(from, to, later)

    kept =
      for i <- to.instances,
          Enum.any?(from.instances, &(&1.name == i.name and &1.type == i.type)),
          do: i.name

    stopped = for i <- from.instances, i.name not in kept, do: {:instance_stopped, i.name, i.type}

    started =
      for i <- to.instances,
          i.name not in kept,
          do: {ce_started_kind(before.aside[i.name], i.type), i.name, i.type}

    shared =
      for name <- kept,
          type = Enum.find(to.instances, &(&1.name == name)).type,
          {f, t} = {ce_externals(from.programs[type]), ce_externals(to.programs[type])},
          entry <-
            for(
              e <- t,
              e not in f,
              do: {:joined, "#{name}.#{e}", {before.instances[name].env[e], later.globals[e]}}
            ) ++
              for(
                e <- f,
                e not in t,
                Map.has_key?(to.programs[type].tags, e),
                do: {:left, "#{name}.#{e}", later.globals[e]}
              ),
          do: entry

    # Decision 96: a kept instance's `t1.pre`, which its type's stopped version moves `sp`
    # into and the started one does not, keeps its value and is reported by its path.
    unwritten =
      for name <- kept,
          type = Enum.find(to.instances, &(&1.name == name)).type,
          ce_moves_pre?(from.programs[type]) and not ce_moves_pre?(to.programs[type]),
          do: {:unwritten, "#{name}.t1.pre", later.instances[name].env["t1"]["pre"]}

    # M6-7: each kept instance's paths whose retention its type's two versions' texts
    # change, by the instance's name.
    retains =
      for name <- kept,
          type = Enum.find(to.instances, &(&1.name == name)).type,
          {kind, path} <- ce_retains(from.programs[type], to.programs[type]),
          do:
            {kind, "#{name}.#{path}",
             ce_declared(ce_held_at(later.instances[name].env, path), path, to.programs[type])}

    {held_through, held_writes} = ce_held_through(before, later, {from, to, kept}, last)

    restated =
      Enum.sort(
        dropped ++
          tasks ++
          globals ++
          stopped ++
          started ++
          shared ++ unwritten ++ retains ++ ce_orders(from, to) ++ held_through
      )

    given =
      for {kind, name, _} = entry <- report,
          kind in [
            :interval,
            :priority,
            :watchdog,
            :next_due,
            :instance_stopped,
            :instance_added,
            :instance_back,
            :instance_pruned,
            :joined,
            :left,
            :order,
            :unwritten,
            :retain_added,
            :retain_removed,
            :holds,
            :hold_undone
          ] or
            (not String.contains?(to_string(name), ".") and
               kind in [:added, :initial_changed, :held, :pruned]),
          do: entry

    assert given == restated
    ce_newly_reach(from, to)

    for {_kind, path, _value} <- retains,
        do: ce_reach(ce_retain_reach(tl(String.split(path, "."))))

    for name <- kept,
        type = Enum.find(to.instances, &(&1.name == name)).type,
        {_kind, path} <- ce_retains(from.programs[type], to.programs[type]),
        raw = get_in(later.instances[name].env, String.split(path, ".")) do
      ce_reach(:retain_no_last, raw != image_kept(raw))

      ce_reach(
        :retain_undeclared,
        path == "b1" and is_map_key(raw, "m") and
          not Map.has_key?(ce_members(to.programs[type]), "m")
      )
    end

    ce_reach(
      :superseded_named_again,
      Enum.any?(dropped, fn {_kind, name, _} ->
        Enum.any?(to.instances ++ to.globals, &(&1.name == name))
      end)
    )

    # A fresh start of the configuration started, which knows nothing of an edit, for what
    # only it runs or declares: each instance a switch starts is as start/1 starts it, and
    # at the first test so is each instance and each global the original lacks, whatever an
    # edit this one superseded left in the resource (decision 66); what is set aside is
    # then the original's alone.
    fresh = Runtime.start(to)

    for {:instance_added, name, _} <- report,
        do:
          assert(later.instances[name] == ce_held_into(fresh.instances[name], name, report), name)

    ce_first_fresh!(first?, {from, to, old, kept}, later, {fresh, report})

    # Each resume from the resource's clock (decisions 56 and 57), of a timer that was
    # timing; and, but at the first test, no start over a value the state already holds.
    # Decisions 339 to 341 (decision 336's case among them): a kept instance's timer first
    # given back what this edit's last switch moved, where this switch only gives the
    # instance back and its `last` is still where that switch left it, and then resumed
    # by the time the program stopped held it, from its hold's start, scanned or not, and
    # never more than since it last ran; one back from aside by the time set aside alone
    # (decision 340).
    back = for {:instance_back, name, _} <- report, do: name

    for {:resumed, path, gap} <- report do
      [name | rest] = String.split(path, ".")
      state = Map.merge(before.instances, before.aside)[name]
      times = ce_times(state.type, rest)
      %{^times => 1, "last" => last} = get_in(state.env, rest)
      given? = ce_given?(first?, state, before.now) and name not in back
      base = ce_given_back(last, ce_move(given?, moves[path]), given?)
      since = ce_since(name in back, {name, holds, aside_at})
      assert last + gap == ce_resumed_to(given?, base, {later.now, since}), path
      assert gap > 0, path
      ce_reach(:resumed_after_hold, since != nil and since > base and name not in back)
      ce_reach(:resumed_after_scan, since != nil and since > base and not state.switched)
      ce_reach(:resumed_by_tt, times == "tt")
    end

    for {:added, path, _} <- report,
        not first?,
        [name, rest] <- [String.split(path, ".", parts: 2)],
        state = before.instances[name],
        state != nil,
        Enum.any?(from.instances, &(&1.name == name)),
        do:
          assert(
            get_in(state.env, String.split(rest, ".")) == nil,
            "#{path} started over a value"
          )

    # No start rule starts a var_external, whose value is its global's.
    for {:added, path, _} <- report,
        [name, tag] <- [String.split(path, ".", parts: 2)],
        state = later.instances[name],
        do: refute(tag in ce_externals(to.programs[state.type]), "#{path} started")

    ce_declared!(later, &MapSet.subset?/2)
    held_writes
  end

  defp ce_restated!(before, later, report, {:prune, from}) do
    to = later.config

    restated =
      Enum.sort(
        for(
          name <- Map.keys(before.globals),
          not Enum.any?(to.globals, &(&1.name == name)),
          do: {:pruned, name, before.globals[name]}
        ) ++
          for({name, state} <- before.aside, do: {:instance_pruned, name, state.type}) ++
          ce_held(from, to, later)
      )

    given = for {_kind, name, _} = entry <- report, not String.contains?(name, "."), do: entry
    assert given == restated

    # Decision 315: every tag a kept instance holds that its running program does not
    # declare is dropped and reported by its path, whatever left it, an edit this one
    # superseded among them.
    left =
      Enum.sort(
        for {name, state} <- later.instances,
            declared = Map.keys(to.programs[state.type].tags),
            {tag, value} <- before.instances[name].env,
            tag not in declared,
            do: {:pruned, "#{name}.#{tag}", value}
      )

    assert for({:pruned, path, _} = entry <- report, ce_depth(path) == 1, do: entry) == left

    ce_reach(
      :pruned_left,
      Enum.any?(left, fn {:pruned, path, _} ->
        [name, _tag] = String.split(path, ".")
        type = later.instances[name].type
        not Enum.any?(from.instances, &(&1.name == name and &1.type == type))
      end)
    )

    ce_declared!(later, &MapSet.equal?/2)
  end

  # Decision 347, restated from the two configurations' text, the resource before the step
  # and the walk's own record of the last switch's writes: first each var_output that
  # switch started at a held global's value, in an instance this one keeps too, that still
  # holds it with no restart since, given back the value it had, `:hold_undone`; then each
  # connection of the configuration started from a var_output no rung of its program
  # writes, to a global the step holds, started at the global's value where it holds
  # another, `:holds`. Gives the entries and this switch's writes, each `{old, new,
  # restarts}`, a kept instance's alone, `restarts` the resource's restart count, which
  # `ce_restart/1` holds to one more at each restart and `ce_unmoved!/3` to none at a step
  # (RV-3's review, where until then the instance's `first` stood for it).
  defp ce_held_through(before, later, {from, to, kept}, last) do
    undone =
      for {{name, member}, {old, new, restarts}} <- Enum.sort(last),
          name in kept,
          state = before.instances[name],
          state.env[member] == new and before.restarts == restarts,
          do: {name, member, old}

    gave = Map.new(undone, fn {name, member, old} -> {{name, member}, old} end)
    held = for {:held, global, _} <- ce_held(from, to, later), do: global
    types = Map.new(to.instances, &{&1.name, &1.type})

    started =
      for c <- to.connections,
          c.to in held,
          c.member in ~w(out q r),
          not ce_writes?(to.programs[types[c.instance]], c.member),
          base = ce_unheld({c.instance, c.member}, {before, kept, gave}),
          base != later.globals[c.to],
          do: {c.instance, c.member, base, later.globals[c.to]}

    {for({name, member, old} <- undone, do: {:hold_undone, "#{name}.#{member}", old}) ++
       for({name, member, _base, value} <- started, do: {:holds, "#{name}.#{member}", value}),
     for(
       {name, member, base, value} <- started,
       name in kept,
       into: %{},
       do: {{name, member}, {base, value, later.restarts}}
     )}
  end

  # What a var_output holds at a switch before decision 347's write: what the last switch's
  # give-back leaves, or a kept instance's own value, 0 where the switch adds it; one back
  # from aside as it was set aside; one started at 0, its initial value in these draws.
  defp ce_unheld({name, member} = key, {before, kept, gave}),
    do: ce_unheld_of(name in kept, Map.fetch(gave, key), {name, member, before})

  defp ce_unheld_of(true, {:ok, old}, _at), do: old

  defp ce_unheld_of(true, :error, {name, member, before}),
    do: Map.get(before.instances[name].env, member, 0)

  defp ce_unheld_of(false, _gave, {name, member, before}),
    do: ce_aside_value(before.aside[name], member)

  defp ce_aside_value(nil, _member), do: 0
  defp ce_aside_value(state, member), do: Map.get(state.env, member, 0)

  # An instance a switch starts, as start/1 starts it, with decision 347's writes into it.
  defp ce_held_into(state, name, report),
    do:
      Enum.reduce(report, state, fn
        {:holds, path, value}, state ->
          ce_held_member(String.split(path, ".", parts: 2), name, {state, value})

        _entry, state ->
          state
      end)

  defp ce_held_member([name, member], name, {state, value}),
    do: %{state | env: Map.put(state.env, member, value)}

  defp ce_held_member(_path, _name, {state, _value}), do: state

  defp ce_depth(path), do: length(String.split(path, ".")) - 1

  # Decision 66: at an edit's first switch what the resource holds that the original does
  # not declare, which an edit this one superseded left, is dropped before the switch and
  # reported, `:pruned` and `:instance_pruned`; the switch is restated over the rest.
  defp ce_left(before, _from, false), do: {before, []}

  defp ce_left(before, from, true) do
    declared = MapSet.new(from.globals, & &1.name)
    {kept, gone} = Map.split_with(before.globals, fn {name, _} -> name in declared end)
    ce_reach(:superseded_aside, before.aside != %{})
    ce_reach(:superseded_global, gone != %{})

    {%{before | globals: kept, aside: %{}},
     for({name, value} <- gone, do: {:pruned, name, value}) ++
       for({name, state} <- before.aside, do: {:instance_pruned, name, state.type})}
  end

  defp ce_declared!(rt, relation) do
    for {_name, state} <- rt.instances do
      program = rt.config.programs[state.type]
      declared = MapSet.new(Map.keys(program.tags) -- ce_externals(program))
      assert relation.(declared, MapSet.new(Map.keys(state.env)))
    end
  end

  defp ce_externals(program),
    do: for({name, %Tag{section: :var_external}} <- program.tags, do: name)

  # Decision 20 for the plant, from the programs' text: a global a connection copies out a
  # var_output that some rung writes to, or that a rung writes through a var_external.
  defp ce_writes?(program, name), do: program.source =~ ~r/\b(ote|otl|otu) #{name}\b/

  defp ce_drives(config) do
    writes = &ce_writes?/2
    types = Map.new(config.instances, &{&1.name, &1.type})

    MapSet.new(
      for(
        c <- config.connections,
        is_binary(c.to),
        writes.(config.programs[types[c.instance]], c.member),
        do: c.to
      ) ++
        for(
          i <- config.instances,
          program = config.programs[i.type],
          name <- ce_externals(program),
          writes.(program, name),
          do: name
        )
    )
  end

  defp ce_held(from, to, later) do
    declared = MapSet.new(to.globals, & &1.name)
    driven = ce_drives(to)

    held =
      MapSet.union(MapSet.difference(ce_drives(from), driven), ce_newly_frozen(from, to, driven))

    for g <- Enum.sort(held), g in declared, do: {:held, g, later.globals[g]}
  end

  # Decisions 386 and 387, restated from the two configurations' text: a global a
  # connection of the configuration started copies out from a var_output no rung of its
  # program writes, where the stopped one makes no such connection of an instance of the
  # same type and nothing in the started one drives it, holds: rewired from another such
  # var_output, or newly wired where no connection drove it.
  defp ce_newly_frozen(from, to, driven) do
    types = Map.new(to.instances, &{&1.name, &1.type})
    stopped = Map.new(from.instances, &{&1.name, &1.type})
    made = MapSet.new(from.connections, &{&1.instance, &1.member, &1.to})

    MapSet.new(
      for c <- to.connections,
          is_binary(c.to),
          c.member in ~w(out q r),
          not ce_writes?(to.programs[types[c.instance]], c.member),
          not (MapSet.member?(made, {c.instance, c.member, c.to}) and
                 stopped[c.instance] == types[c.instance]),
          c.to not in driven,
          do: c.to
    )
  end

  # Their reach, read off a switch whose report the walk has checked: a point it holds
  # that the stopped configuration copied out from another unwritten var_output, and one
  # no connection of it drove.
  defp ce_newly_reach(from, to) do
    for g <- ce_newly_frozen(from, to, ce_drives(to)) do
      wired_before = Enum.any?(from.connections, &(&1.to == g))
      ce_reach(:held_rewired, wired_before and g not in ce_drives(from))
      ce_reach(:held_newly_wired, not wired_before)
    end
  end

  # Decision 62, restated: the names both have on a task, or of the tasks, in another order.
  defp ce_started_kind(%{type: type}, type), do: :instance_back
  defp ce_started_kind(_aside, _type), do: :instance_added

  defp ce_first_fresh!(false, _configs, _later, _fresh), do: nil

  defp ce_first_fresh!(true, {from, to, old, kept}, later, {fresh, report}) do
    for i <- to.instances,
        i.name not in kept,
        do:
          assert(
            later.instances[i.name] == ce_held_into(fresh.instances[i.name], i.name, report),
            i.name
          )

    for g <- to.globals,
        not Map.has_key?(old, g.name),
        do: assert(later.globals[g.name] == fresh.globals[g.name], g.name)

    assert Enum.sort(Map.keys(later.aside)) ==
             Enum.sort(for i <- from.instances, i.name not in kept, do: i.name)
  end

  defp ce_order_of(true, _task, untimed), do: untimed
  defp ce_order_of(false, task, _untimed), do: task

  defp ce_orders(from, to) do
    # Decision 129: the untimed instances, with no task or `with` the continuous task, are
    # one order, under its name or :none.
    by_task = fn config ->
      untimed = Enum.find_value(config.tasks, :none, &continuous_of/1)

      Enum.group_by(
        config.instances,
        &ce_order_of(&1.task in [nil, untimed], &1.task, untimed),
        & &1.name
      )
    end

    {was, now} = {by_task.(from), by_task.(to)}
    # Decision 129's note: the continuous task's place among the tasks is no order.
    timed = fn config -> for t <- config.tasks, !t.continuous, do: t.name end

    lists =
      [{:tasks, timed.(from), timed.(to)}] ++
        for {task, names} <- now, do: {task, Map.get(was, task, []), names}

    for {name, old, new} <- lists,
        old -- (old -- new) != new -- (new -- old),
        do: {:order, name, new}
  end

  # No step moves the clock, the restart count, an overlap count or a trigger's last
  # sample, and only decision 40 moves a next due time.
  defp ce_unmoved!(before, later, report) do
    assert later.now == before.now
    assert later.restarts == before.restarts
    moved = for {:next_due, task, {_from, to}} <- report, into: %{}, do: {task, to}

    for {name, state} <- before.tasks do
      assert later.tasks[name] == %{state | next_due: Map.get(moved, name, state.next_due)}
    end
  end

  # Decision 49: no state, running or set aside, holds a var_external of its own program,
  # the running configuration's or, set aside, the other's.
  defp ce_one_copy!(rt, other) do
    for {states, config} <- [{rt.instances, rt.config}, {rt.aside, other}],
        config != nil,
        {_name, state} <- states,
        {name, %Tag{section: :var_external}} <- config.programs[state.type].tags,
        do: refute(Map.has_key?(state.env, name))
  end

  # The writes a report lists, applied to the resource before its step, give it after: a
  # global's `:pruned` and an `:instance_pruned` first, which at a first test drop what a
  # superseded edit left before the switch writes over it (decision 66).
  defp ce_rebuilt!(before, later, report, kind) do
    {prunes, report} =
      Enum.split_with(report, fn {kind, name, _} ->
        kind in [:pruned, :instance_pruned] and not String.contains?(to_string(name), ".")
      end)

    gone = fn wanted -> for {^wanted, name, _} <- prunes, do: name end

    base =
      {Map.drop(before.globals, gone.(:pruned)), Map.drop(before.aside, gone.(:instance_pruned))}

    {base_globals, base_aside} = base
    names = fn wanted -> for {^wanted, name, _} <- report, do: name end
    stopped = names.(:instance_stopped)
    back = names.(:instance_back)
    added = names.(:instance_added)

    fresh =
      for name <- added, into: %{} do
        %{type: type} = Enum.find(later.config.instances, &(&1.name == name))
        program = later.config.programs[type]
        externals = for {n, %Tag{section: :var_external}} <- program.tags, do: n
        state = Runtime.instance(program)
        {name, %{state | env: Map.drop(state.env, externals)}}
      end

    instances =
      before.instances
      |> Map.drop(stopped)
      |> Map.merge(Map.take(base_aside, back))
      |> Map.merge(fresh)

    aside =
      base_aside
      |> Map.drop(back)
      |> Map.merge(Map.take(before.instances, stopped))

    {instances, globals} =
      Enum.reduce(report, {instances, base_globals}, fn entry, acc ->
        ce_entry_written(String.split(to_string(elem(entry, 1)), ".", parts: 2), entry, acc)
      end)

    assert later.globals == globals

    assert Map.new(later.instances, fn {n, s} -> {n, s.env} end) ==
             Map.new(instances, fn {n, s} -> {n, s.env} end)

    assert Map.new(later.aside, fn {n, s} -> {n, s.env} end) ==
             Map.new(aside, fn {n, s} -> {n, s.env} end)

    for {name, state} <- later.instances,
        name in back or (kind == :switch and name not in added) do
      assert state.now == later.now
    end

    ce_switched_kept!(kind, later, report, added ++ back)
  end

  defp ce_entry_written([instance, path], {kind, _name, value}, {instances, globals}),
    do:
      {Map.update!(instances, instance, &%{&1 | env: ce_write({kind, path, value}, &1.env)}),
       globals}

  defp ce_entry_written([_global], entry, {instances, globals}),
    do: {instances, ce_global_write(entry, globals)}

  defp ce_switched_kept!(:switch, later, report, started) do
    kept = Map.keys(later.instances) -- started

    for name <- kept do
      state = later.instances[name]
      assert state.switched

      bits =
        for {:ons_blocked, path, _} <- report,
            [^name, bit] <- [String.split(path, ".", parts: 2)],
            do: bit

      assert state.ons_blocked == bits
      ce_reach(:blocked_inside, Enum.any?(bits, &String.contains?(&1, ".")))
    end
  end

  defp ce_switched_kept!(_prune, _later, _report, _started), do: nil

  defp ce_write({kind, path, value}, env)
       when kind in [:added, :input, :left, :holds, :hold_undone],
       do: put_in(env, Enum.map(String.split(path, "."), &Access.key(&1, %{})), value)

  defp ce_write({:preset, path, {_from, to}}, env),
    do: put_in(env, String.split(path, ".") ++ ["pre"], to)

  defp ce_write({:resumed, path, gap}, env),
    do: update_in(env, String.split(path, ".") ++ ["last"], &(&1 + gap))

  defp ce_write({:resume_undone, path, gap}, env),
    do: update_in(env, String.split(path, ".") ++ ["last"], &(&1 - gap))

  defp ce_write({kind, path, _value}, env) when kind in [:pruned, :joined],
    do: ce_deleted(Enum.split(String.split(path, "."), -1), env)

  defp ce_write(_fact, env), do: env

  defp ce_deleted({[], [leaf]}, env), do: Map.delete(env, leaf)
  defp ce_deleted({parent, [leaf]}, env), do: update_in(env, parent, &Map.delete(&1, leaf))

  defp ce_global_write({:added, name, value}, globals), do: Map.put(globals, name, value)
  defp ce_global_write({:pruned, name, _value}, globals), do: Map.delete(globals, name)
  defp ce_global_write(_fact, globals), do: globals

  # A test then an untest with no cycle between leaves the resource as the test found it,
  # every state, each set aside, the globals and the tasks, but for what either switch
  # started, kept unused, and what the switches' own rules set, each named below: found
  # from the states, never from the reports' writes. Since decision 340 an instance the
  # test set aside and the untest brought back, after no time aside, is as it was too.
  defp ce_round!(
         :untest,
         %{round: {before, test_report, set_aside}, c: {candidate, _}},
         later,
         report
       ) do
    started = for {:instance_added, name, _} <- test_report, do: name
    # What a first test dropped of a superseded edit's (decision 66) is not the original's.
    dropped = for {kind, name, _} <- test_report, kind in [:pruned, :instance_pruned], do: name
    {aside, globals} = {Map.drop(before.aside, dropped), Map.drop(before.globals, dropped)}
    assert Map.keys(later.instances) |> Enum.sort() == Map.keys(before.instances) |> Enum.sort()
    assert Map.drop(later.aside, started) |> Map.keys() == Map.keys(aside)
    assert Map.take(later.globals, Map.keys(globals)) == globals
    back = for {:instance_back, name, _} <- report, do: name
    resumed = for {:resumed, path, _} <- report, do: path

    for {name, state} <- before.instances do
      after_env = later.instances[name].env

      # Decision 55: a tag the test joined to its global lost its own value, and the untest
      # leaves it at the global's.
      paths =
        for {kind, path, _} <- test_report ++ report,
            kind in [:added, :input, :joined],
            [^name, p] <- [String.split(path, ".", parts: 2)],
            do: p

      ce_reach(:round_trip_started, paths != [])
      ce_reach(:round_trip_held, ce_behind?(state, later.now))
      ce_reach(:round_trip_joined, Enum.any?(test_report, &match?({:joined, _, _}, &1)))

      expected =
        Enum.reduce(paths, state.env, fn p, env ->
          ce_exempt(get_in(after_env, String.split(p, ".")), p, env)
        end)

      # Decision 340: an instance the test set aside comes back at the untest after no
      # time aside, so nothing is resumed and it is as the test found it.
      for path <- resumed, do: refute(hd(String.split(path, ".")) in back, path)
      ce_reach(:round_trip_back, back != [])

      assert after_env == expected

      ce_blocks_kept!(state.first, later.instances[name], state, name in back)

      # The rest of the state: its type and `first` never touched; its `now` the
      # resource's, which a switch gives a kept instance and one back from aside (decisions
      # 56 and 57); and `switched` set by a switch of a kept one (OE-1), and as set aside
      # for one back.
      assert %{later.instances[name] | env: state.env, ons_blocked: state.ons_blocked} ==
               %{state | now: later.now, switched: state.switched or name not in back}
    end

    # Each instance set aside before the test and still aside after the untest: one the
    # candidate runs as its type came back at the test, its `now` the resource's and each
    # timer that was timing resumed from it (decision 57), each var_output the test held
    # started at its point's value (decisions 347, 386 and 387, the test's `:holds`, which
    # the untest that sets it aside again does not give back), and was set aside again as
    # it then was; any other is untouched. Found from the states alone.
    for {name, state} <- Map.drop(aside, started) do
      back? = Enum.any?(candidate.instances, &(&1.name == name and &1.type == state.type))
      ce_reach(:round_trip_aside, back?)

      assert later.aside[name] ==
               ce_held_into(
                 ce_back_again(back?, state, {later.now, set_aside[name]}),
                 name,
                 ce_back_holds(back?, test_report)
               )
    end

    # Each task as the test found it but for decision 40: a changed interval's next due
    # time is min(next_due, now + new interval) at the test, and again with the old one at
    # the untest, which moves it no further back.
    intervals = Map.new(candidate.tasks, &{&1.name, &1.interval})

    for %{name: name, interval: old} <- before.config.tasks do
      task = before.tasks[name]
      due = ce_next_due(task.next_due, {old, intervals[name]}, later.now)
      ce_reach(:round_trip_next_due, due != task.next_due)
      assert later.tasks[name] == %{task | next_due: due}
    end

    ce_reach(:round_trip)
  end

  defp ce_round!(_step, _w, _later, _report), do: :ok

  # Decision 336: a kept instance unscanned since the switch before the test, `t1` timing
  # with its `last` behind the resource's clock, whose round trip gives it back exactly.
  defp ce_behind?(
         %{switched: true, type: type, env: %{"t1" => %{"last" => last} = t1}},
         now
       )
       when last < now,
       do: Map.get(t1, ce_times(type, ["t1"])) == 1

  defp ce_behind?(_state, _now), do: false

  defp ce_blocks_kept!(true, _later, _state, _back?), do: nil

  defp ce_blocks_kept!(false, later, state, back?),
    do: assert(later.ons_blocked == state.ons_blocked or back?)

  defp ce_back_again(false, state, _now), do: state

  defp ce_back_again(true, state, {now, aside}) do
    env =
      Enum.reduce([["t1"], ["b1", "i1", "t"]], state.env, fn path, env ->
        ce_timing_resumed(get_in(env, path), ce_times(state.type, path), {env, path, now, aside})
      end)

    %{state | env: env, now: now}
  end

  defp ce_back_holds(true, report), do: report
  defp ce_back_holds(false, _report), do: []

  # Decision 340: by the time set aside alone.
  defp ce_timing_resumed(timer, times, {env, path, now, aside})
       when :erlang.map_get(times, timer) == 1 and :erlang.map_get("last", timer) < now do
    last = timer["last"]
    put_in(env, path ++ ["last"], last + now - max(last, aside || last))
  end

  defp ce_timing_resumed(_timer, _times, {env, _path, _now, _aside}), do: env

  # The member whose 1 says a timer is timing, by its kind (M3-2): a `tof` in its delay and
  # a `tp` in its pulse, `.tt`, whatever the rung; a `ton` and an `rto`, `.en`, the rung's.
  # `t1`'s kind is its program type's, one for the walk; the leaf block's timer is a `ton`.
  defp ce_times(type, ["t1"]), do: ce_times(Process.get(:ce_timers)[type])
  defp ce_times(_type, _path), do: "en"

  defp ce_times(kind) when kind in ["tof", "tp"], do: "tt"
  defp ce_times(_kind), do: "en"

  defp ce_next_due(next, {same, same}, _now), do: next
  defp ce_next_due(next, {old, new}, now), do: min(min(next, now + new), now + old)

  # A path a switch started, or a joined tag, is as the round trip left it: there, or not.
  defp ce_exempt(nil, path, env), do: ce_write({:pruned, path, nil}, env)
  defp ce_exempt(value, path, env), do: ce_write({:added, path, value}, env)

  defp ce_restart(w) do
    {:ok, rt} = ce_attempt(fn -> Runtime.restart(w.rt, :cold) end)
    assert rt.aside == %{} and rt.generation == w.rt.generation
    assert rt.restarts == w.rt.restarts + 1
    ce_reach(:restart_in_edit, w.e != nil)

    # A restart starts a held point and the var_output wired to it again, each at 0 in
    # these draws, and nothing drives the point after it either.
    points = for {name, _value} <- w.held_points, into: %{}, do: {name, rt.globals[name]}
    %{w | rt: rt, model: ce_seed(rt), round: nil, held_points: points}
  end

  # A step on an edit that has ended, or that another has stepped past.
  defp ce_stale(%{stale: [old | _]} = w) do
    assert {:refused, :generation, _} = ce_attempt(fn -> ConfigEdit.test(old, w.rt) end)
    ce_reach(:stale)

    for superseded <- Enum.take(w.passed, 1) do
      assert {:refused, :generation, _} = ce_attempt(fn -> ConfigEdit.test(superseded, w.rt) end)
      ce_reach(:stale_superseded)
    end

    w
  end

  defp ce_stale(w), do: w

  defp ce_mistakes(w) do
    assert {:refused, :runtime, _} =
             ce_attempt(fn -> ConfigEdit.accept(ce_opaque(:nope), w.rt.config) end)

    assert {:refused, :not_a_configuration, _} =
             ce_attempt(fn -> ConfigEdit.accept(w.rt, ce_opaque(:nope)) end)

    assert {:refused, :name, _} =
             ce_attempt(fn -> ConfigEdit.accept(w.rt, %{w.rt.config | name: "other"}) end)

    bad = %{w.rt.config | instances: Enum.map(w.rt.config.instances, &%{&1 | task: "nowhere"})}
    {:refused, :invalid, message} = ce_attempt(fn -> ConfigEdit.accept(w.rt, bad) end)
    assert message == ce_message(fn -> Runtime.start(bad) end)

    if w.e do
      assert {:refused, :not_an_edit, _} =
               ce_attempt(fn -> ConfigEdit.test(ce_opaque(:nope), w.rt) end)

      assert {:refused, :runtime, _} =
               ce_attempt(fn -> ConfigEdit.test(w.e, ce_opaque(:nope)) end)

      other =
        Runtime.start(%{
          w.rt.config
          | tasks:
              Enum.map(w.rt.config.tasks, &if(&1.continuous, do: &1, else: %{&1 | priority: 9}))
        })

      other = %{other | generation: w.rt.generation}
      assert {:refused, :configuration, _} = ce_attempt(fn -> ConfigEdit.test(w.e, other) end)
    end

    w
  end

  defp ce_message(fun) do
    fun.()
  rescue
    error in ArgumentError -> error.message
  end

  # ---- the model, M2-1's with M2-4's var_externals, seeded from a resource --------------

  defp ce_seed(rt),
    do: %{
      now: rt.now,
      globals: rt.globals,
      states: rt.instances,
      anchor: Map.new(rt.tasks, fn {name, s} -> {name, s.next_due || 0} end),
      next: Map.new(rt.tasks, fn {name, s} -> {name, s.next_due} end),
      last: Map.new(rt.tasks, fn {name, s} -> {name, Map.get(s, :last, 0)} end),
      overlaps: Map.new(rt.tasks, fn {name, s} -> {name, s.overlaps} end),
      runs: Map.new(rt.tasks, fn {name, _} -> {name, 0} end),
      skipped: Map.new(rt.tasks, fn {name, _} -> {name, 0} end),
      cycles: 0
    }

  defp ce_model_cycle(config, model, elapsed, inputs) do
    now = model.now + elapsed
    globals = Map.merge(model.globals, inputs)
    model = %{model | now: now, globals: globals, cycles: model.cycles + 1}

    {plans, model} =
      config.tasks
      |> Enum.with_index()
      |> Enum.map_reduce(model, fn {task, index}, model ->
        sample = sampled(task.single, globals)
        edge? = task.single != nil and model.last[task.name] == 0 and sample == 1
        come? = task.interval != nil and model.next[task.name] <= now
        model = %{model | last: Map.put(model.last, task.name, sample || 0)}
        ce_model_plan({edge?, come?, sample}, task, index, model)
      end)

    due =
      plans
      |> Enum.reject(&is_nil/1)
      |> Enum.sort_by(fn {task, index, at} -> {task.priority, at, index} end)

    {model, events} =
      Enum.reduce(due, {model, []}, fn {task, _index, at}, {model, events} ->
        {model, events} = ce_model_run(task, at, model, events)

        Enum.reduce(
          for(i <- config.instances, i.task == task.name, do: i),
          {model, events},
          &ce_model_scan(config, &1, task.name, &2)
        )
      end)

    # M4-2: the untimed instances, with no task or `with` the continuous task, last, under
    # its name, or :none where none is declared.
    untimed = Enum.find_value(config.tasks, :none, &continuous_of/1)

    {model, events} =
      Enum.reduce(
        for(i <- config.instances, i.task in [nil, untimed], do: i),
        {model, events},
        &ce_model_scan(config, &1, untimed, &2)
      )

    outputs =
      for g <- config.globals,
          g.at != nil and String.contains?(g.at, ".q."),
          into: %{},
          do: {g.name, model.globals[g.name]}

    {model, outputs, Enum.reverse(events)}
  end

  defp ce_model_plan({true, _come?, _sample}, task, index, model) do
    model = ce_due_skipped(task.interval, task, model)
    {{task, index, model.now}, model}
  end

  defp ce_model_plan({false, true, 1}, task, _index, model), do: {nil, ce_model_skip(task, model)}

  defp ce_model_plan({false, true, _sample}, task, index, model),
    do: {{task, index, model.next[task.name]}, model}

  defp ce_model_plan({false, false, _sample}, _task, _index, model), do: {nil, model}

  defp ce_due_skipped(nil, _task, model), do: model

  defp ce_due_skipped(_interval, task, model),
    do: ce_skipped_if(model.next[task.name] <= model.now, task, model)

  defp ce_skipped_if(true, task, model), do: ce_model_skip(task, model)
  defp ce_skipped_if(false, _task, model), do: model

  defp ce_phase_after(model, task),
    do:
      model.next[task.name] +
        (div(model.now - model.next[task.name], task.interval) + 1) * task.interval

  defp ce_model_skip(task, model),
    do: %{model | next: Map.put(model.next, task.name, ce_phase_after(model, task))}

  defp ce_model_run(task, at, model, events),
    do:
      ce_model_ran(
        task.interval != nil and at == model.next[task.name] and at <= model.now,
        {task, at},
        model,
        events
      )

  defp ce_model_ran(false, _run, model, events), do: {model, events}

  defp ce_model_ran(true, {task, at}, model, events) do
    missed = div(model.now - at, task.interval)

    model = %{
      model
      | next: Map.put(model.next, task.name, ce_phase_after(model, task)),
        overlaps: Map.update!(model.overlaps, task.name, &(&1 + missed))
    }

    {model, overlapped(missed, task, events)}
  end

  defp ce_model_scan(config, instance, task, {model, events}) do
    program = config.programs[instance.type]
    mine = for c <- config.connections, c.instance == instance.name, do: c
    section = fn c -> program.tags[c.member].section end
    externals = for {name, %Tag{section: :var_external}} <- program.tags, do: name

    inputs =
      for c <- mine,
          section.(c) == :var_input,
          into: %{},
          do: {c.member, connected_value(c.to, model)}

    state = model.states[instance.name]
    state = %{state | env: Map.merge(state.env, Map.take(model.globals, externals))}

    {outputs, state} =
      Runtime.call(program, state, inputs, %Scan{now: model.now, first: state.first})

    globals = Map.merge(model.globals, Map.take(state.env, externals))
    state = %{state | env: Map.drop(state.env, externals)}

    globals =
      for c <- mine, section.(c) == :var_output, reduce: globals do
        globals -> Map.put(globals, c.to, outputs[c.member])
      end

    {%{model | states: Map.put(model.states, instance.name, state), globals: globals},
     [{:ran, task, instance.name, model.now} | events]}
  end
end
