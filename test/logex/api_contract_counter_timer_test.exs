Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.CounterTimerWalk do
  @moduledoc """
  IEC's counters and the other timers, run over random inputs, scans, restarts and
  online edits, under `api_contract_test.exs`'s contract.

  M3-1: a seventh walk runs IEC's counters, an up counter with its reset above or below
  its rung, a down counter with its load, an up-down counter run from two rungs with its
  preset now and then moved to the top, and an up counter inside a block a `cal` runs,
  in three versions of its body, over random inputs, scans, restarts and online edits that
  change a preset, a rung, a block's body or a counter's presence, and now and then a
  counter's kind, which accept refuses. Its oracle restates IEC's bodies from the
  programs' text, rung by rung over the input image, and knows nothing of the block list:
  every scan is exact for each counter side that has run under its own rung's text with no
  switch since, or since its instance started; a side a switch came before counts no edge
  unless it last ran under the same rung text, and then may or may not; a switch keeps
  every counter both programs declare as it was but for `pv`, which at a first test moves
  to the new preset where logic left the old (decisions 23 and 27); the writes each report
  lists rebuild the state; each forecast holds at the counter's next run; a test then an
  untest with no scan between gives every counter back; and a restart starts each at its
  preset. Every accepted call is made twice and gives the same result.

  M3-2: an eighth walk runs the other timers, an off-delay `tof`, a pulse `tp`, a retentive
  `rto` with its reset above or below its rung, and a pulse inside a block a `cal` runs,
  in three versions of its body, over random inputs and scan intervals, restarts and online
  edits that change a preset, a rung, a reset's place, a block's body or a timer's presence,
  and now and then the `tof`'s kind, which accept refuses. Since M5-6 each of the three
  is a long timer half the time, `tof_ltime`, `tp_ltime` or `rto_ltime`, its preset the
  same number of ms in ns and each millisecond adding 1,000,000 ns, restated, and an edit
  now and then changes the `tof`'s unit, which accept refuses too. Its oracle restates each rule
  from the programs' text, IEC's TOF and TP and the conventional RTO, rung by rung over the
  input image at the scan's time, and knows nothing of the block list: every scan is exact
  but where a pulse a switch came before last ran under the same rung text, which may or
  may not start; one whose text changed starts none; a switch keeps every timer both
  programs run as it was but for `.pre` and `last`, `.pre` moving at a first test to the
  new preset where logic left the old; the writes each report lists rebuild the state; each
  forecast holds at the run its type's rule decides it; a test then an untest with no scan
  between gives every timer back; and a restart starts each at its preset. Every accepted
  call is made twice and gives the same result.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    ct_b ct_maybe ct_op ct_program ct_source tm_maybe tm_op tm_program tm_rungs
    tm_source
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Diagnostic, Edit, Runtime}
  import Logex.ApiContract.Helper

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # A note, a reach atom an oracle reports, where its condition holds, and none where not.
  defp noted(true, note), do: [note]
  defp noted(false, _note), do: []

  # The time a timer's run adds where it was timing, `en` or `tt` 1, and none where not.
  defp timing(1, elapsed), do: elapsed
  defp timing(_on, _elapsed), do: 0

  # ---- M3-1: counters, against IEC's rules restated from the programs' text -------------

  # What the counter walk must be seen to do, at least once each.
  @ct_reach [
    :negative_preset,
    :counted,
    :first_held,
    :reset_held,
    :loaded,
    :overflow,
    :both_edges,
    :frozen,
    :kept_across,
    :edge_blocked,
    :edge_kept,
    :blocked_counted_later,
    :preset_moved,
    :preset_kept,
    :forecast_drops,
    :forecast_rises,
    :round_trip,
    :retype_refused,
    :restarted,
    # M5-5: a count in each width, an alias's among them, an unsigned counter stopped at
    # 0, an edit of a counter's width refused and one of its alias accepted.
    :in_int,
    :in_dint,
    :in_lint,
    :in_udint,
    :in_ulint,
    :in_alias,
    :underflow,
    :width_refused,
    :alias_kept
  ]

  @ct_inputs ~w(e1 e2 e3 rs ld on)

  test "counters run as IEC's, restated from the programs' text: every scan exact where no " <>
         "switch came since a counter last ran, no count an edit made, and each switch's " <>
         "report rebuilding the state" do
    :rand.seed(:exsss, {2026, 10, 314})
    Process.put(:ct_programs, %{})

    for _ <- 1..300 do
      spec = ct_spec()
      program = ct_program(spec)
      w = %{spec: spec, p: program, s: Runtime.instance(program), e: nil, c: nil}
      # A new instance's memories are as its program leaves them: each side counts as last
      # run under its own rung, with no switch since.
      clean = Map.new(ct_texts(spec), fn {side, _text} -> {side, true} end)
      w = %{w | s: w.s} |> Map.merge(%{clean: clean, last: ct_texts(spec), forecast: []})
      ct_walk(Map.merge(w, %{round: nil, blocked: [], restarted: false}), 60)
    end

    assert Process.get(:ct_reach, MapSet.new()) == MapSet.new(@ct_reach)
  end

  defp ct_reached(name), do: reached(:ct_reach, name)

  # A program's counters, drawn: an up counter `u` with its reset above or below its rung, a
  # down counter `d` with its load, an up-down counter `b`, its two sides on two rungs and
  # now and then a preset moved near the top, and a block `s1` holding an up counter, in
  # one of three versions of its body, which a `cal` on `on` runs.
  defp ct_spec,
    do: %{
      u:
        ct_maybe(fn ->
          %{p: pick([1, 2, 3]), chain: ct_chain(), reset: pick([:above, :below])}
        end),
      kind_u: "ctu",
      # M5-5: each counter's width, a type word's suffix, `_dint` the alias of none
      # (decisions 158 and 163).
      wu: ct_width(),
      wd: ct_width(),
      wb: ct_width(),
      d: ct_maybe(fn -> %{p: pick([1, 2]), chain: ct_chain(), load: pick([:above, :below])} end),
      b:
        ct_maybe(fn ->
          %{p: pick([2, 3]), up: ct_chain(), down: ct_chain(), big: pick([true, false])}
        end),
      s: ct_maybe(fn -> pick([1, 2, 3]) end)
    }

  defp ct_width, do: pick(["", "_int", "_dint", "_lint", "_udint", "_ulint"])

  # A signed width's negative presets, drawn as often as two of the five others; none for
  # an unsigned width, where a negative preset is refused, so one taken to an unsigned width
  # is made positive.
  defp ct_negatives(width) when width in ["_udint", "_ulint"], do: []
  defp ct_negatives(_signed), do: [-1, -3]

  defp ct_unsigned([], preset), do: abs(preset)
  defp ct_unsigned(_signed, preset), do: preset

  # The other word of a dint counter, which names the same type, or any width for another.
  defp ct_alias(""), do: "_dint"
  defp ct_alias("_dint"), do: ""
  defp ct_alias(_width), do: ct_width()

  # The width a suffix names, the alias's the dint's.
  defp ct_plain(""), do: "dint"
  defp ct_plain("_" <> width), do: width

  # Each width's limits, restated: IEC's Table 10, not Logex.Declarations.
  defp ct_limits("int"), do: {-32_768, 32_767}
  defp ct_limits("dint"), do: {-2_147_483_648, 2_147_483_647}
  defp ct_limits("lint"), do: {-9_223_372_036_854_775_808, 9_223_372_036_854_775_807}
  defp ct_limits("udint"), do: {0, 4_294_967_295}
  defp ct_limits("ulint"), do: {0, 18_446_744_073_709_551_615}

  # The word an instance's type is named by in a message: its kind's, with its width's
  # suffix but for the dint's, whichever word declared it (decision 163).
  defp ct_named(kind, width) when width in ["", "_dint"], do: kind
  defp ct_named(kind, width), do: kind <> width

  defp ct_maybe(fun), do: if(:rand.uniform(4) == 1, do: nil, else: fun.())

  defp ct_chain,
    do: for(_ <- 1..:rand.uniform(2), do: {pick([:xic, :xic, :xio]), pick(~w(e1 e2 e3))})

  # The candidate: one to two of the changes an edit may make, or now and then a change of
  # `u`'s kind, which accept refuses.
  defp ct_candidate(spec),
    do:
      Enum.reduce(1..:rand.uniform(2), spec, fn _, spec -> ct_change(:rand.uniform(18), spec) end)

  # Decision 191: a signed counter's preset may be negative, as IEC's PV may.
  defp ct_change(1, %{u: %{} = u} = spec),
    do: %{spec | u: %{u | p: pick([0, 1, 2, 3, 4] ++ ct_negatives(spec.wu))}}

  defp ct_change(2, %{u: %{} = u} = spec), do: %{spec | u: %{u | chain: ct_chain()}}
  defp ct_change(3, %{u: %{} = u} = spec), do: %{spec | u: %{u | reset: pick([:above, :below])}}
  defp ct_change(4, spec), do: %{spec | u: pick([nil, %{p: 2, chain: ct_chain(), reset: :above}])}
  defp ct_change(5, %{d: %{} = d} = spec), do: %{spec | d: %{d | p: pick([1, 2, 3])}}

  defp ct_change(6, %{b: %{} = b} = spec),
    do: %{spec | b: %{b | p: pick([0, 1, 2, 3, 4] ++ ct_negatives(spec.wb))}}

  defp ct_change(7, %{b: %{} = b} = spec), do: %{spec | b: %{b | up: ct_chain()}}
  defp ct_change(8, %{b: %{} = b} = spec), do: %{spec | b: %{b | down: ct_chain()}}
  defp ct_change(9, %{b: %{} = b} = spec), do: %{spec | b: %{b | big: not b.big}}
  defp ct_change(10, spec), do: %{spec | s: pick([nil, 1, 2, 3])}
  defp ct_change(11, %{u: %{}} = spec), do: %{spec | kind_u: pick(["ctud", spec.kind_u])}
  # M5-5: `u`'s width, which accept refuses, or its alias, which changes no type.
  defp ct_change(12, %{u: %{} = u} = spec) do
    width = pick([ct_width(), ct_alias(spec.wu)])
    %{spec | wu: width, u: %{u | p: ct_unsigned(ct_negatives(width), u.p)}}
  end

  # A preset moved, the commonest change, to 0 now and then, so that forecasts come both
  # ways under any seed (M5-5's review: 4 seeds in 20 saw no forecast one way or the other;
  # since, none in 81). `u`'s width moves to its alias as often as to any width.
  defp ct_change(n, spec) when n in 13..17, do: ct_change(pick([1, 6]), spec)
  defp ct_change(18, %{s: version} = spec) when version in [1, 2], do: %{spec | s: 3 - version}
  defp ct_change(_n, spec), do: %{spec | d: pick([nil, %{p: 1, chain: ct_chain(), load: :below}])}

  @ct_bodies %{
    1 => "xic go ctu c 2",
    2 => "xic go ctu c 4",
    3 => "xic go xio clr ctu c 2"
  }

  defp ct_body(version) do
    {:ok, tally} =
      Logex.compile(
        "function_block tally\nvar_input go bool\nvar_input clr bool\nvar_output q bool\n" <>
          "var c ctu\nxic clr ote c.r\n#{@ct_bodies[version]}\nxic c.q ote q",
        name: "tally"
      )

    tally
  end

  # Each spec's program, compiled once a run.
  defp ct_program(spec) do
    known = Process.get(:ct_programs)

    case known do
      %{^spec => program} ->
        program

      _ ->
        {:ok, program} = Logex.compile(ct_source(spec), name: "ct", types: ct_types(spec))
        Process.put(:ct_programs, Map.put(known, spec, program))

        if Enum.any?(ct_rungs(spec), &match?({:count, _, _, _, p} when p < 0, &1)),
          do: ct_reached(:negative_preset)

        program
    end
  end

  defp ct_types(%{s: nil}), do: []
  defp ct_types(%{s: version}), do: [ct_body(version)]

  defp ct_source(spec) do
    declarations =
      Enum.map(@ct_inputs, &"var_input #{&1} bool") ++
        ["var_output y bool", "var_output n dint"] ++
        if(spec.u, do: ["var u #{spec.kind_u}#{spec.wu}"], else: []) ++
        if(spec.d, do: ["var d ctd#{spec.wd}"], else: []) ++
        if(spec.b, do: ["var b ctud#{spec.wb}"], else: []) ++
        if(spec.s, do: ["var s1 tally"], else: [])

    Enum.join(declarations ++ Enum.map(ct_rungs(spec), &ct_text/1) ++ ["xic e2 move 1 n"], "\n")
  end

  # The rungs, in order, as the model runs them: `{:set, counter, member, chain-or-input}`,
  # `{:count, counter, side, chain, preset}`, `{:move, counter, value}` and `{:cal, version}`.
  defp ct_rungs(spec),
    do: ct_u(spec.u) ++ ct_d(spec.d) ++ ct_b(spec.b, spec.wb) ++ ct_s(spec.s)

  defp ct_u(nil), do: []

  defp ct_u(%{reset: :above} = u),
    do: [{:set, "u", "r", "rs"}, {:count, "u", :up, u.chain, u.p}]

  defp ct_u(%{reset: :below} = u),
    do: [{:count, "u", :up, u.chain, u.p}, {:set, "u", "r", "rs"}]

  defp ct_d(nil), do: []

  defp ct_d(%{load: :above} = d),
    do: [{:set, "d", "ld", "ld"}, {:count, "d", :down, d.chain, d.p}]

  defp ct_d(%{load: :below} = d),
    do: [{:count, "d", :down, d.chain, d.p}, {:set, "d", "ld", "ld"}]

  defp ct_b(nil, _width), do: []

  # M5-5: the preset moved to the top of `b`'s own width.
  defp ct_b(b, width),
    do:
      if(b.big, do: [{:move, "b", elem(ct_limits(ct_plain(width)), 1)}], else: []) ++
        [
          {:set, "b", "r", "rs"},
          {:set, "b", "ld", "ld"},
          {:count, "b", :up, b.up, b.p},
          {:count, "b", :down, b.down, b.p}
        ]

  defp ct_s(nil), do: []
  defp ct_s(version), do: [{:cal, version}]

  defp ct_text({:set, counter, member, input}), do: "xic #{input} ote #{counter}.#{member}"
  defp ct_text({:move, counter, value}), do: "xic e3 move #{value} #{counter}.pv"
  defp ct_text({:cal, _version}), do: "xic on cal s1 e1 rs y"

  defp ct_text({:count, counter, side, chain, preset}),
    do: "#{ct_chain_text(chain)} #{ct_mnemonic(side)} #{counter} #{preset}"

  defp ct_chain_text(chain), do: Enum.map_join(chain, " ", fn {c, input} -> "#{c} #{input}" end)

  defp ct_mnemonic(:up), do: "ctu"
  defp ct_mnemonic(:down), do: "ctd"

  # Each counter's side, to the text of the rung it runs under, its preset left out: the
  # block's by the text of its body's rung.
  defp ct_texts(spec),
    do:
      Map.new(
        for(
          {:count, counter, side, chain, _p} <- ct_rungs(spec),
          do: {{counter, side}, {ct_chain_text(chain), ct_mnemonic(side)}}
        ) ++
          for(
            {:cal, version} <- ct_rungs(spec),
            do: {{"s1.c", :up}, String.replace(@ct_bodies[version], ~r/ \d+$/, "")}
          )
      )

  # Each counter's kind and preset, in this spec.
  defp ct_kinds(spec),
    do:
      Map.new(
        ct_kind("u", spec.u, &{spec.kind_u, &1.p}) ++
          ct_kind("d", spec.d, &{"ctd", &1.p}) ++
          ct_kind("b", spec.b, &{"ctud", &1.p}) ++
          ct_kind("s1.c", spec.s, &{"ctu", ct_body_preset(&1)})
      )

  # A counter the drawn program holds, by its kind and preset; none where it holds none.
  defp ct_kind(_name, drawn, _kind) when drawn in [nil, false], do: []
  defp ct_kind(name, drawn, kind), do: [{name, kind.(drawn)}]

  defp ct_body_preset(2), do: 4
  defp ct_body_preset(_version), do: 2

  defp ct_walk(w, 0), do: w

  defp ct_walk(w, n),
    do:
      ct_walk(
        ct_op(pick(~w(scan scan scan scan accept test untest assemble cancel restart)a), w),
        n - 1
      )

  defp ct_level(name) when name in ["rs", "ld"], do: pick([0, 0, 0, 0, 0, 1])
  defp ct_level(_name), do: pick([0, 1])

  defp ct_running(%{e: nil} = w), do: {w.p, w.spec}
  defp ct_running(%{e: edit} = w), do: ct_side_of(Edit.stage(edit), w)

  defp ct_side_of(:testing, w), do: {Edit.running(w.e), w.c}
  defp ct_side_of(_stage, w), do: {Edit.running(w.e), w.spec}

  defp ct_op(:scan, w) do
    {program, spec} = ct_running(w)
    # A reset or a load is rare, so counts build up, to a preset and past it.
    inputs = for name <- @ct_inputs, :rand.uniform(3) == 1, into: %{}, do: {name, ct_level(name)}
    before = Runtime.put_inputs(program, w.s, inputs)
    {:ok, {_outputs, later}} = attempt(fn -> Runtime.scan(program, before, 10) end)
    w = ct_check_scan(w, spec, before, later)
    %{w | s: later, round: nil, restarted: false}
  end

  defp ct_op(:restart, w) do
    {program, spec} = ct_running(w)
    s = Runtime.restart(program, w.s, pick([:cold, :warm]))

    for {name, {kind, preset}} <- ct_kinds(spec) do
      assert ct_at(s.env, name) == ct_initial(kind, preset)
    end

    ct_reached(:restarted)
    clean = Map.new(ct_texts(spec), fn {side, _text} -> {side, true} end)
    %{w | s: s, clean: clean, last: ct_texts(spec), forecast: [], round: nil, restarted: true}
  end

  defp ct_op(:accept, %{e: nil} = w) do
    candidate = ct_candidate(w.spec)

    case Edit.accept(w.p, ct_program(candidate), w.s) do
      {:ok, edit, _forecast} ->
        # M5-5: an edit of `u`'s word that changes no type, its alias, is accepted.
        if w.spec.u != nil and candidate.u != nil and candidate.wu != w.spec.wu,
          do: ct_reached(:alias_kept)

        %{w | e: edit, c: candidate}

      {:error, [%Diagnostic{stage: :edit, message: message}]} ->
        was = ct_named(w.spec.kind_u, w.spec.wu)
        now = ct_named(candidate.kind_u, candidate.wu)
        assert w.spec.u != nil and candidate.u != nil and was != now

        assert message ==
                 "`u` is a #{was} in the running program and a #{now} in the candidate: a " <>
                   "tag's type changes only with a restart"

        ct_reached(
          if candidate.kind_u != w.spec.kind_u, do: :retype_refused, else: :width_refused
        )

        w
    end
  end

  defp ct_op(:test, %{e: e} = w) when e != nil,
    do: ct_switch(Edit.stage(e) in [:accepted, :untested], :test, w)

  defp ct_op(:untest, %{e: e} = w) when e != nil,
    do: ct_switch(Edit.stage(e) == :testing, :untest, w)

  defp ct_op(:assemble, %{e: e} = w) when e != nil,
    do: ct_finish(Edit.stage(e) == :testing, :assemble, w)

  defp ct_op(:cancel, %{e: e} = w) when e != nil,
    do: ct_finish(Edit.stage(e) in [:accepted, :untested], :cancel, w)

  defp ct_op(_op, w), do: w

  defp ct_finish(false, _step, w), do: w

  defp ct_finish(true, step, w) do
    {:ok, {program, s, _report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)
    spec = ct_spec_kept(step, w)
    %{w | p: program, s: s, e: nil, c: nil, spec: spec, round: nil}
  end

  defp ct_switch(false, _step, w), do: w

  defp ct_switch(true, step, w) do
    first? = Edit.stage(w.e) == :accepted
    {from, to} = ct_sides(step, w)
    {:ok, {edit, s, report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)

    # The writes the report lists rebuild the state.
    assert s.env == ct_rebuilt(w.s.env, report)

    for {name, {kind, preset}} <- ct_kinds(to) do
      was = ct_kinds(from)[name]
      now = ct_at(s.env, name)
      old = ct_at(w.s.env, name)

      # A counter both programs declare, of one kind, keeps its count and its memories, and
      # at a first test its `pv` moves to the new preset where logic left the old, or is
      # kept (decisions 23 and 27).
      ct_kept!(match?({^kind, _}, was) and is_map(old), {now, old}, {first?, was, preset})
    end

    blocked = for {:ons_blocked, path, _value} <- report, do: path
    ct_reached_when(blocked != [], :edge_blocked)

    # A test then an untest with no scan between gives the counters back.
    ct_round_trip!(step == :untest and w.round != nil, to, s, w)

    forecast =
      for {kind, name, {cv, pv}} <- report,
          kind in [:dn_drops, :dn_rises],
          do: {kind, name, cv, pv}

    round = ct_round_of(step, w.s.env)
    blocked = Enum.uniq(blocked ++ w.blocked)

    # A restart with no scan since leaves every memory as a fresh instance's, so an edge a
    # counter sees after it is a real one, whatever its rung's text was.
    last = ct_last_after(w.restarted, w.last, to)

    %{w | e: edit, s: s, clean: %{}, forecast: forecast, round: round, blocked: blocked}
    |> Map.put(:last, last)
  end

  defp ct_rebuilt(env, report),
    do:
      Enum.reduce(report, env, fn
        {:added, name, value}, env -> ct_put(env, name, value)
        {:preset, name, {_from, to}}, env -> ct_put(env, name <> ".pv", to)
        _fact, env -> env
      end)

  defp ct_at(env, name), do: get_in(env, String.split(name, "."))
  defp ct_put(env, name, value), do: put_in(env, String.split(name, "."), value)

  defp ct_initial("ctu", p), do: %{"cu" => 0, "r" => 0, "pv" => p, "q" => 0, "cv" => 0, "ov" => 0}

  defp ct_initial("ctd", p),
    do: %{"cd" => 0, "ld" => 0, "pv" => p, "q" => 0, "cv" => 0, "un" => 0}

  defp ct_initial("ctud", p),
    do: %{
      "cu" => 0,
      "cd" => 0,
      "r" => 0,
      "ld" => 0,
      "pv" => p,
      "qu" => 0,
      "qd" => 0,
      "cv" => 0,
      "ov" => 0,
      "un" => 0
    }

  defp ct_kept!(false, _counters, _preset), do: nil

  defp ct_kept!(true, {now, old}, {first?, was, preset}) do
    assert Map.delete(now, "pv") == Map.delete(old, "pv")
    ct_reached(:kept_across)
    ct_preset!(first?, {now, old}, was, preset)
  end

  defp ct_preset!(false, _counters, _was, _preset), do: nil

  defp ct_preset!(true, {now, old}, {_kind, from_p}, preset) do
    assert now["pv"] == ct_moved_pv(old["pv"] == from_p, preset, old["pv"])
    ct_reached_when(old["pv"] != now["pv"], :preset_moved)
    ct_reached_when(old["pv"] == now["pv"] and now["pv"] != preset, :preset_kept)
  end

  defp ct_moved_pv(true, preset, _old), do: preset
  defp ct_moved_pv(false, _preset, old), do: old

  defp ct_round_trip!(false, _to, _s, _w), do: nil

  defp ct_round_trip!(true, to, s, w) do
    for {name, _} <- ct_kinds(to), is_map(ct_at(w.round, name)) do
      assert ct_at(s.env, name) == ct_at(w.round, name)
    end

    ct_reached(:round_trip)
  end

  defp ct_last_after(true, last, to), do: Map.merge(last, ct_texts(to))
  defp ct_last_after(_restarted, last, _to), do: last

  defp ct_reached_when(true, name), do: ct_reached(name)
  defp ct_reached_when(false, _name), do: nil

  defp ct_check_scan(w, spec, before, later) do
    image = Map.take(before.env, @ct_inputs)
    texts = ct_texts(spec)
    kinds = ct_kinds(spec)
    start = Map.new(kinds, fn {name, _kind} -> {name, ct_at(before.env, name)} end)

    ctx = %{
      image: image,
      w: w,
      texts: texts,
      kinds: kinds,
      widths: %{"u" => spec.wu, "d" => spec.wd, "b" => spec.wb, "s1.c" => ""},
      first: before.first
    }

    {possible, ran} =
      Enum.reduce(ct_rungs(spec), {[{start, []}], []}, fn rung, acc -> ct_run(rung, acc, ctx) end)

    got = Map.new(kinds, fn {name, _kind} -> {name, ct_at(later.env, name)} end)
    matching = for {counters, notes} <- possible, counters == got, do: notes
    assert matching != [], "no IEC reading gives #{inspect(got)} from #{inspect(start)}"
    notes = hd(matching)
    Enum.each(for(note when is_atom(note) <- notes, do: note), &ct_reached/1)
    ct_reached_when(Enum.count(notes, &(&1 == {:side, "b"})) == 2, :both_edges)

    # Each forecast holds at the next run, where the count and the preset did not move.
    for {kind, name, cv, pv} <- w.forecast,
        {name, :up} in ran or {name, :down} in ran,
        got[name]["cv"] == cv and got[name]["pv"] == pv do
      done = Map.get(got[name], "qu", got[name]["q"])
      assert done == ct_forecast_done(kind)
      ct_reached(ct_forecast_reach(kind))
    end

    ct_reached_when(before.first and Enum.any?(ran, &ct_cond(&1, spec, image)), :first_held)

    forecast =
      Enum.reject(w.forecast, fn {_k, name, _cv, _pv} ->
        {name, :up} in ran or {name, :down} in ran
      end)

    %{
      w
      | clean: Enum.reduce(ran, w.clean, &Map.put(&2, &1, true)),
        last: Enum.reduce(ran, w.last, &Map.put(&2, &1, texts[&1])),
        forecast: forecast
    }
  end

  defp ct_cond({"s1.c", :up}, _spec, image), do: image["on"] == 1 and image["e1"] == 1

  defp ct_cond({counter, side}, spec, image) do
    [chain] = for {:count, ^counter, ^side, chain, _} <- ct_rungs(spec), do: chain
    ct_eval(chain, image)
  end

  defp ct_eval(chain, image),
    do: Enum.all?(chain, fn {c, input} -> c == :xic == (image[input] == 1) end)

  defp ct_run({:set, counter, member, input}, {possible, ran}, ctx),
    do:
      {for({c, notes} <- possible, do: {put_in(c, [counter, member], ctx.image[input]), notes}),
       ran}

  defp ct_run({:move, counter, value}, {possible, ran}, ctx),
    do:
      {for(
         {c, notes} <- possible,
         do: {ct_if(ctx.image["e3"] == 1, c, [counter, "pv"], value), notes}
       ), ran}

  defp ct_run({:count, counter, side, chain, _preset}, {possible, ran}, ctx) do
    cond = ct_eval(chain, ctx.image)
    {kind, _} = ctx.kinds[counter]

    {Enum.flat_map(possible, &ct_side(&1, counter, {kind, side, cond}, ctx)),
     [{counter, side} | ran]}
  end

  defp ct_run({:cal, version}, {possible, ran}, %{image: %{"on" => 1} = image} = ctx) do
    cond = image["e1"] == 1 and (version != 3 or image["rs"] != 1)

    possible =
      possible
      |> Enum.map(fn {c, notes} -> {put_in(c, ["s1.c", "r"], image["rs"]), notes} end)
      |> Enum.flat_map(&ct_side(&1, "s1.c", {"ctu", :up, cond}, ctx))

    {possible, [{"s1.c", :up} | ran]}
  end

  defp ct_run({:cal, _version}, {possible, ran}, _ctx) do
    ct_reached(:frozen)
    {possible, ran}
  end

  defp ct_if(true, map, path, value), do: put_in(map, path, value)
  defp ct_if(false, map, _path, _value), do: map

  # One side, as IEC's body runs it: the edge counted where allowed, and, where only a
  # switch's block decides it, both readings.
  defp ct_forecast_done(:dn_drops), do: 0
  defp ct_forecast_done(:dn_rises), do: 1

  defp ct_forecast_reach(:dn_drops), do: :forecast_drops
  defp ct_forecast_reach(:dn_rises), do: :forecast_rises

  defp ct_side({counters, notes}, counter, {kind, side, cond}, ctx) do
    key = {counter, side}
    clean? = Map.get(ctx.w.clean, key, false)

    allowed = ct_allowed(ctx.first, clean?, Map.get(ctx.w.last, key) == ctx.texts[key])

    c = counters[counter]
    mem = ct_memory(side)
    edge? = cond and c[mem] == 0
    held = ct_reset_held(edge? and c["r"] == 1 and kind != "ctd")

    for ok <- Enum.uniq(allowed) do
      {c, counted} = ct_iec({kind, Map.fetch!(ctx.widths, counter)}, side, c, edge? and ok, cond)
      sides = for :counted <- counted, do: {:side, counter}
      why = ct_why(counted, ok, clean?, key, ctx)
      {Map.put(counters, counter, c), notes ++ held ++ counted ++ sides ++ why}
    end
  end

  # A count after a switch: one kept, where only the block list decides it, or a counter
  # an edit blocked, counting at a later run.
  defp ct_why([:counted | _], true, false, _key, _ctx), do: [:edge_kept]

  defp ct_why([:counted | _], true, true, {counter, side}, ctx),
    do: ct_counted_later("#{counter}.#{ct_memory(side)}" in ctx.w.blocked)

  defp ct_why(_counted, _ok, _clean?, _key, _ctx), do: []

  # M5-5: each counter stops at its width's limits, decision 71 by width.
  defp ct_iec({kind, width}, side, c, edge, cond) do
    {min, max} = ct_limits(ct_plain(width))
    mem = ct_memory(side)
    ov = Map.get(c, "ov", 0)
    un = Map.get(c, "un", 0)

    {cv, ov, un, notes} =
      ct_counted(
        {kind, side, edge},
        {c["r"], c["ld"], c["cv"], c["pv"]},
        {min, max, ov, un},
        width
      )

    c = Map.merge(c, %{"cv" => cv, mem => bit(cond)})
    c = ct_flag(c, "ov", ov)
    c = ct_flag(c, "un", un)
    {ct_done(kind, c), notes}
  end

  # IEC's CTU, CTD and CTUD in order: R, then LD, then an edge at a limit, then an edge.
  defp ct_counted({kind, _side, _edge}, {1, _ld, _cv, _pv}, _limits, _width) when kind != "ctd",
    do: {0, 0, 0, []}

  defp ct_counted({kind, _side, _edge}, {_r, 1, _cv, pv}, _limits, _width) when kind != "ctu",
    do: {pv, 0, 0, [:loaded]}

  defp ct_counted({_kind, :up, true}, {_r, _ld, max, _pv}, {_min, max, _ov, un}, _width),
    do: {max, 1, un, [:overflow]}

  defp ct_counted({_kind, :up, true}, {_r, _ld, cv, _pv}, {_min, _max, ov, un}, width),
    do: {cv + 1, ov, un, [:counted | ct_in(width)]}

  defp ct_counted({_kind, :down, true}, {_r, _ld, min, _pv}, {min, _max, ov, _un}, _width),
    do: {min, ov, 1, ct_under(min)}

  defp ct_counted({_kind, :down, true}, {_r, _ld, cv, _pv}, {_min, _max, ov, un}, width),
    do: {cv - 1, ov, un, [:counted | ct_in(width)]}

  defp ct_counted(_run, {_r, _ld, cv, _pv}, {_min, _max, ov, un}, _width), do: {cv, ov, un, []}

  defp ct_flag(c, flag, value) when is_map_key(c, flag), do: Map.put(c, flag, value)
  defp ct_flag(c, _flag, _value), do: c

  defp ct_reset_held(true), do: [:reset_held]
  defp ct_reset_held(false), do: []

  defp ct_counted_later(true), do: [:blocked_counted_later]
  defp ct_counted_later(false), do: []

  defp ct_in("_dint"), do: [:in_dint, :in_alias]
  defp ct_in(width), do: [:"in_#{ct_plain(width)}"]

  defp ct_under(0), do: [:underflow]
  defp ct_under(_min), do: []

  defp ct_done("ctu", c), do: %{c | "q" => bit(c["cv"] >= c["pv"])}
  defp ct_done("ctd", c), do: %{c | "q" => bit(c["cv"] <= 0)}

  defp ct_done("ctud", c),
    do: %{c | "qu" => bit(c["cv"] >= c["pv"]), "qd" => bit(c["cv"] <= 0)}

  # ---- M3-2: the other timers, against IEC's and the conventional rules restated --------

  # What the timer walk must be seen to do, at least once each.
  @tm_reach [
    :delay_ended,
    :delay_cut,
    :pulsed,
    :retrigger_ignored,
    :pulse_held,
    :first_held,
    :reset_held,
    :retained,
    :rto_done,
    :frozen,
    :kept_across,
    :edge_blocked,
    :edge_kept,
    :blocked_pulsed_later,
    :preset_moved,
    :forecast_drops,
    :forecast_rises,
    :forecast_waits,
    :round_trip,
    :retype_refused,
    :restarted,
    :long_timed,
    :unit_refused,
    # The review of RV-10, decision 381: a `ton` and an `rto` a jump held from counting,
    # timing at their last run, whose raised `.pre` their catch-up alone reaches, forecast
    # to rise and borne out at their next run.
    :jumped,
    :caught_up_rise_ton,
    :caught_up_rise_rto
  ]

  @tm_inputs ~w(e1 e2 e3 rs on)

  # M5-6 (decision 158): a long timer counts nanoseconds, IEC's LTIME's unit, on logex's
  # clock of milliseconds, restated here: each millisecond adds 1,000,000.
  @tm_ns 1_000_000

  test "the other timers run as IEC's and the conventional RTO, restated from the " <>
         "programs' text: every scan exact but where only an edit's block decides a pulse, " <>
         "and each switch's report rebuilding the state" do
    :rand.seed(:exsss, {2026, 10, 1414})
    Process.put(:tm_programs, %{})

    for _ <- 1..300 do
      spec = tm_spec()
      program = tm_program(spec)
      clean = Map.new(tm_texts(spec), fn {key, _text} -> {key, true} end)

      w = %{
        spec: spec,
        p: program,
        s: Runtime.instance(program),
        e: nil,
        c: nil,
        clean: clean,
        last: tm_texts(spec),
        forecast: [],
        round: nil,
        blocked: [],
        restarted: false
      }

      tm_walk(w, 60)
    end

    # The review of RV-10: then 60 drawn toward a frozen `ton` and `rto` (decision 381):
    # `f` an on-delay timer, and `f` and `l` on rungs a jump on `e3` skips, so that each is
    # held from counting while time runs and catches up at its next run.
    for _ <- 1..60 do
      spec = Map.put(%{tm_spec() | kind_f: "ton"}, :jump, "e3")
      program = tm_program(spec)
      clean = Map.new(tm_texts(spec), fn {key, _text} -> {key, true} end)

      w = %{
        spec: spec,
        p: program,
        s: Runtime.instance(program),
        e: nil,
        c: nil,
        clean: clean,
        last: tm_texts(spec),
        forecast: [],
        round: nil,
        blocked: [],
        restarted: false
      }

      tm_walk(w, 60)
    end

    assert Process.get(:tm_reach, MapSet.new()) == MapSet.new(@tm_reach)
  end

  defp tm_reached(name), do: reached(:tm_reach, name)

  # A program's timers, drawn: an off-delay `f`, a pulse `h`, a retentive `l` with its reset
  # above or below its rung, and a block `s1` holding a pulse, in one of three versions of
  # its body, which a `cal` on `on` runs. Presets are a few scans long.
  # Since M5-6 each of `f`, `h` and `l` is drawn a long timer half the time, `ns`, its
  # preset the same number of ms in ns.
  defp tm_spec,
    do: %{
      f: tm_maybe(fn -> %{p: pick([0, 20, 40]), chain: tm_chain(), ns: tm_ns()} end),
      kind_f: "tof",
      h: tm_maybe(fn -> %{p: pick([0, 20, 40]), chain: tm_chain(), ns: tm_ns()} end),
      l:
        tm_maybe(fn ->
          %{p: pick([30, 60]), chain: tm_chain(), reset: pick([:above, :below]), ns: tm_ns()}
        end),
      s: tm_maybe(fn -> pick([1, 2, 3]) end)
    }

  defp tm_ns, do: pick([false, true])

  defp tm_maybe(fun), do: if(:rand.uniform(4) == 1, do: nil, else: fun.())

  defp tm_chain,
    do: for(_ <- 1..:rand.uniform(2), do: {pick([:xic, :xic, :xio]), pick(~w(e1 e2 e3))})

  # The candidate: one or two of the changes an edit may make, or now and then a change of
  # `f`'s kind, which accept refuses.
  # The review of RV-10: a candidate of the plants drawn toward a frozen timer raises `f`'s
  # preset by 20 ms or, more often, `l`'s by 30.
  defp tm_candidate(%{jump: _} = spec), do: tm_raised(pick([:f, :l, :l]), spec)

  defp tm_candidate(spec),
    do:
      Enum.reduce(1..:rand.uniform(2), spec, fn _, spec -> tm_change(:rand.uniform(12), spec) end)

  defp tm_raised(:f, %{f: %{} = f} = spec), do: %{spec | f: %{f | p: f.p + 20}}
  defp tm_raised(:l, %{l: %{} = l} = spec), do: %{spec | l: %{l | p: l.p + 30}}
  defp tm_raised(_timer, spec), do: tm_change(pick([1, 5]), spec)

  defp tm_change(1, %{f: %{} = f} = spec), do: %{spec | f: %{f | p: pick([0, 10, 20, 40])}}
  defp tm_change(2, %{f: %{} = f} = spec), do: %{spec | f: %{f | chain: tm_chain()}}
  defp tm_change(3, %{h: %{} = h} = spec), do: %{spec | h: %{h | p: pick([0, 10, 20, 40])}}
  defp tm_change(4, %{h: %{} = h} = spec), do: %{spec | h: %{h | chain: tm_chain()}}
  defp tm_change(5, %{l: %{} = l} = spec), do: %{spec | l: %{l | p: pick([10, 30, 60])}}
  defp tm_change(6, %{l: %{} = l} = spec), do: %{spec | l: %{l | reset: pick([:above, :below])}}

  defp tm_change(7, spec),
    do: %{spec | h: pick([nil, %{p: 20, chain: tm_chain(), ns: tm_kept_ns(spec.h)}])}

  defp tm_change(8, spec), do: %{spec | s: pick([nil, 1, 2, 3])}
  defp tm_change(9, %{f: %{}} = spec), do: %{spec | kind_f: pick(["ton", spec.kind_f])}
  defp tm_change(10, %{f: %{} = f} = spec), do: %{spec | f: %{f | ns: not f.ns}}
  defp tm_change(11, spec), do: tm_change(pick([1, 3, 5]), spec)

  defp tm_change(_n, spec),
    do: %{spec | f: pick([nil, %{p: 20, chain: tm_chain(), ns: tm_kept_ns(spec.f)}])}

  # A timer an edit adds keeps the unit of the one it replaces, or is drawn.
  defp tm_kept_ns(%{ns: ns}), do: ns
  defp tm_kept_ns(nil), do: tm_ns()

  @tm_bodies %{
    1 => "xic go tp t 20",
    2 => "xic go tp t 40",
    3 => "xic go xio clr tp t 20"
  }

  defp tm_body(version) do
    {:ok, pulse} =
      Logex.compile(
        "function_block pulse\nvar_input go bool\nvar_input clr bool\nvar_output q bool\n" <>
          "var t tp\n#{@tm_bodies[version]}\nxic t.tt ote q",
        name: "pulse"
      )

    pulse
  end

  defp tm_program(spec) do
    known = Process.get(:tm_programs)

    case known do
      %{^spec => program} ->
        program

      _ ->
        types = if spec.s, do: [tm_body(spec.s)], else: []
        {:ok, program} = Logex.compile(tm_source(spec), name: "tm", types: types)
        Process.put(:tm_programs, Map.put(known, spec, program))
        program
    end
  end

  defp tm_source(spec) do
    declarations =
      Enum.map(@tm_inputs, &"var_input #{&1} bool") ++
        ["var_output y bool"] ++
        for({name, word} <- Enum.sort(tm_words(spec)), name != "s1.t", do: "var #{name} #{word}") ++
        if(spec.s, do: ["var s1 pulse"], else: [])

    Enum.join(declarations ++ Enum.map(tm_rungs(spec), &tm_text/1), "\n")
  end

  # The rungs, in order, as the model runs them: `{:timer, name, kind, chain, preset}`,
  # `{:set, name, member, input}` and `{:cal, version}`.
  # A long timer's preset is in ns (M5-6).
  defp tm_rungs(spec),
    do:
      tm_jump(
        Map.get(spec, :jump),
        if(spec.f, do: [{:timer, "f", spec.kind_f, spec.f.chain, tm_p(spec.f)}], else: []) ++
          if(spec.h, do: [{:timer, "h", "tp", spec.h.chain, tm_p(spec.h)}], else: []) ++
          tm_l(spec.l) ++ if(spec.s, do: [{:cal, spec.s}], else: [])
      )

  # The review of RV-10: `f`'s and `l`'s rungs on rungs a jump skips while `input` is 1,
  # `{:jumped, input, rungs}`, the rest after its label.
  defp tm_jump(nil, rungs), do: rungs

  defp tm_jump(input, rungs) do
    {jumped, rest} = Enum.split_with(rungs, &tm_skipped?/1)
    [{:jumped, input, jumped} | rest]
  end

  defp tm_skipped?({:timer, name, _kind, _chain, _p}), do: name in ["f", "l"]
  defp tm_skipped?({:set, "l", _member, _input}), do: true
  defp tm_skipped?(_rung), do: false

  # The rungs, a jumped group's among them in its place.
  defp tm_flat(spec),
    do: Enum.flat_map(tm_rungs(spec), &tm_unjumped/1)

  defp tm_unjumped({:jumped, _input, rungs}), do: rungs
  defp tm_unjumped(rung), do: [rung]

  defp tm_p(%{p: p, ns: true}), do: p * @tm_ns
  defp tm_p(%{p: p}), do: p

  defp tm_l(nil), do: []

  defp tm_l(%{reset: :above} = l),
    do: [{:set, "l", "r", "rs"}, {:timer, "l", "rto", l.chain, tm_p(l)}]

  defp tm_l(%{reset: :below} = l),
    do: [{:timer, "l", "rto", l.chain, tm_p(l)}, {:set, "l", "r", "rs"}]

  # Each timer's type word, its kind's or since M5-6 its long timer's, and what a
  # millisecond adds to its `.acc`.
  defp tm_words(spec),
    do:
      Map.new(
        for(
          {name, kind, %{ns: ns}} <- [
            {"f", spec.kind_f, spec.f},
            {"h", "tp", spec.h},
            {"l", "rto", spec.l}
          ],
          do: {name, tm_word(ns, kind)}
        )
      )

  defp tm_scales(spec),
    do: Map.new(tm_words(spec), fn {name, word} -> {name, tm_scale(word =~ "_ltime")} end)

  defp tm_word(ns, kind) when ns in [nil, false], do: kind
  defp tm_word(_ns, kind), do: "#{kind}_ltime"

  defp tm_scale(true), do: @tm_ns
  defp tm_scale(false), do: 1

  defp tm_text({:timer, name, kind, chain, preset}),
    do: "#{tm_chain_text(chain)} #{kind} #{name} #{preset}"

  defp tm_text({:set, name, member, input}), do: "xic #{input} ote #{name}.#{member}"
  defp tm_text({:cal, _version}), do: "xic on cal s1 e1 rs y"

  defp tm_text({:jumped, input, rungs}),
    do: Enum.join(["xic #{input} jmp over" | Enum.map(rungs, &tm_text/1)] ++ ["lbl over"], "\n")

  defp tm_chain_text(chain), do: Enum.map_join(chain, " ", fn {c, input} -> "#{c} #{input}" end)

  # Each pulse's rung text, its preset left out, the block's by its body's rung: what decides
  # whether an edit blocks its edge.
  defp tm_texts(spec),
    do:
      Map.new(
        for({:timer, "h", _kind, chain, _p} <- tm_flat(spec), do: {"h", tm_chain_text(chain)}) ++
          for(
            {:cal, version} <- tm_flat(spec),
            do: {"s1.t", String.replace(@tm_bodies[version], ~r/ \d+$/, "")}
          )
      )

  # Each timer's kind and preset, in this spec.
  defp tm_kinds(spec),
    do:
      Map.new(
        for({:timer, name, kind, _chain, p} <- tm_flat(spec), do: {name, {kind, p}}) ++
          for({:cal, version} <- tm_flat(spec), do: {"s1.t", {"tp", tm_body_preset(version)}})
      )

  defp tm_body_preset(2), do: 40
  defp tm_body_preset(_version), do: 20

  defp tm_walk(w, 0), do: w

  defp tm_walk(w, n),
    do:
      tm_walk(
        tm_op(pick(~w(scan scan scan scan scan accept test untest assemble cancel restart)a), w),
        n - 1
      )

  defp tm_running(%{e: nil} = w), do: {w.p, w.spec}
  defp tm_running(%{e: edit} = w), do: tm_side_of(Edit.stage(edit), w)

  defp tm_side_of(:testing, w), do: {Edit.running(w.e), w.c}
  defp tm_side_of(_stage, w), do: {Edit.running(w.e), w.spec}

  defp tm_level("rs"), do: pick([0, 0, 0, 0, 0, 1])
  defp tm_level(_name), do: pick([0, 1])

  defp tm_op(:scan, w) do
    {program, spec} = tm_running(w)
    inputs = for name <- @tm_inputs, :rand.uniform(3) == 1, into: %{}, do: {name, tm_level(name)}
    before = Runtime.put_inputs(program, w.s, inputs)
    ms = pick([0, 5, 10, 10, 20, 45])
    {:ok, {_outputs, later}} = attempt(fn -> Runtime.scan(program, before, ms) end)
    w = tm_check_scan(w, spec, before, later)
    %{w | s: later, round: nil, restarted: false}
  end

  defp tm_op(:restart, w) do
    {program, spec} = tm_running(w)
    s = Runtime.restart(program, w.s, pick([:cold, :warm]))

    for {name, {kind, preset}} <- tm_kinds(spec),
        do: assert(tm_at(s.env, name) == tm_initial(kind, preset))

    tm_reached(:restarted)
    clean = Map.new(tm_texts(spec), fn {key, _text} -> {key, true} end)
    %{w | s: s, clean: clean, last: tm_texts(spec), forecast: [], round: nil, restarted: true}
  end

  defp tm_op(:accept, %{e: nil} = w) do
    candidate = tm_candidate(w.spec)

    case Edit.accept(w.p, tm_program(candidate), w.s) do
      {:ok, edit, _forecast} ->
        %{w | e: edit, c: candidate}

      # A timer of another type, a kind or since M5-6 a unit, changes only with a restart.
      {:error, [%Diagnostic{stage: :edit, message: message}]} ->
        {old, new} = {tm_words(w.spec), tm_words(candidate)}
        assert [name] = for({n, word} <- old, Map.get(new, n, word) != word, do: n)

        assert message =~
                 "`#{name}` is #{tm_a(old[name])} in the running program and #{tm_a(new[name])}"

        tm_reached(
          if old[name] =~ "_ltime" or new[name] =~ "_ltime",
            do: :unit_refused,
            else: :retype_refused
        )

        w
    end
  end

  defp tm_op(:test, %{e: e} = w) when e != nil,
    do: tm_switch(Edit.stage(e) in [:accepted, :untested], :test, w)

  defp tm_op(:untest, %{e: e} = w) when e != nil,
    do: tm_switch(Edit.stage(e) == :testing, :untest, w)

  defp tm_op(:assemble, %{e: e} = w) when e != nil,
    do: tm_finish(Edit.stage(e) == :testing, :assemble, w)

  defp tm_op(:cancel, %{e: e} = w) when e != nil,
    do: tm_finish(Edit.stage(e) in [:accepted, :untested], :cancel, w)

  defp tm_op(_op, w), do: w

  defp tm_finish(false, _step, w), do: w

  defp tm_finish(true, step, w) do
    {:ok, {program, s, _report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)
    spec = ct_spec_kept(step, w)
    %{w | p: program, s: s, e: nil, c: nil, spec: spec, round: nil}
  end

  defp tm_switch(false, _step, w), do: w

  defp tm_switch(true, step, w) do
    first? = Edit.stage(w.e) == :accepted
    {from, to} = ct_sides(step, w)
    {:ok, {edit, s, report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)

    # The writes the report lists rebuild the state.
    assert s.env == tm_rebuilt(w.s.env, report)

    # A timer both programs run, of one kind, keeps every member but `.pre` and `last`, and
    # at a first test its `.pre` moves to the new preset where logic left the old, which no
    # logic here moves (decisions 23 and 27).
    for {name, {kind, preset}} <- tm_kinds(to),
        {^kind, from_p} <- [tm_kinds(from)[name]],
        old = tm_at(w.s.env, name),
        is_map(old) do
      now = tm_at(s.env, name)
      assert Map.drop(now, ["pre", "last"]) == Map.drop(old, ["pre", "last"])
      tm_reached(:kept_across)
      tm_preset!(first?, {now, old}, from_p, preset)
    end

    blocked = for {:ons_blocked, path, _value} <- report, do: path
    tm_reached_when(blocked != [], :edge_blocked)
    tm_round_trip!(step == :untest and w.round != nil, to, s, w)

    kinds = tm_kinds(to)

    forecast =
      for {kind, name, {_acc, _pre}} <- report,
          kind in [:dn_drops, :dn_rises],
          do: {kind, name, elem(kinds[name], 0)}

    # Exactly the forecasts each type's rule gives, from the state the switch leaves, for
    # each timer whose `.pre` it moved (decisions 93 to 95).
    scales = tm_scales(to)

    expected =
      for {:preset, name, {_from, _to}} <- report,
          {type, _p} = kinds[name],
          timer = tm_at(s.env, name),
          kind <- tm_expected(type, timer, tm_caught(timer, s.now, Map.get(scales, name, 1))),
          do: tm_caught_up_rise(kind, type, timer, name)

    assert Enum.sort(forecast) == Enum.sort(expected)

    round = ct_round_of(step, w.s.env)
    last = tm_last_after(w.restarted, w.last, to)

    %{
      w
      | e: edit,
        s: s,
        clean: %{},
        forecast: forecast,
        round: round,
        blocked: Enum.uniq(blocked ++ w.blocked),
        last: last
    }
  end

  defp tm_rebuilt(env, report),
    do:
      Enum.reduce(report, env, fn
        {:added, name, value}, env -> tm_put(env, name, value)
        {:preset, name, {_from, to}}, env -> tm_put(env, name <> ".pre", to)
        {:resumed, name, gap}, env -> update_in(env, tm_path(name <> ".last"), &(&1 + gap))
        {:resume_undone, name, gap}, env -> update_in(env, tm_path(name <> ".last"), &(&1 - gap))
        _fact, env -> env
      end)

  defp tm_path(name), do: String.split(name, ".")
  defp tm_at(env, name), do: get_in(env, tm_path(name))
  defp tm_put(env, name, value), do: put_in(env, tm_path(name), value)

  defp tm_initial("rto", p), do: Map.put(tm_initial("ton", p), "r", 0)

  defp tm_initial(_kind, p),
    do: %{"pre" => p, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => 0}

  # The scan, restated: every timer as its rule leaves it, run rung by rung over the input
  # image at the scan's `now`, from the state before the scan. A pulse a switch came before
  # starts on an edge only where it last ran under the same rung text, and then may or may
  # not, the edit's block list being the implementation's and no part of this oracle.
  defp tm_check_scan(w, spec, before, later) do
    image = Map.take(before.env, @tm_inputs)
    kinds = tm_kinds(spec)
    start = Map.new(kinds, fn {name, _} -> {name, tm_at(before.env, name)} end)

    ctx = %{
      image: image,
      w: w,
      texts: tm_texts(spec),
      first: before.first,
      now: later.now,
      scales: tm_scales(spec)
    }

    {possible, ran} =
      Enum.reduce(tm_rungs(spec), {[{start, []}], %{}}, fn rung, acc -> tm_run(rung, acc, ctx) end)

    got = Map.new(kinds, fn {name, _} -> {name, tm_at(later.env, name)} end)
    matching = for {timers, notes} <- possible, timers == got, do: notes
    assert matching != [], "no reading gives #{inspect(got)} from #{inspect(start)}"
    Enum.each(hd(matching), &tm_reached/1)

    # Each forecast holds at the timer's next run where its rule says it is decided.
    for {kind, name, type} <- w.forecast, Map.has_key?(ran, name) do
      tm_forecast(kind, type, got[name], ran[name])
    end

    forecast =
      Enum.reject(w.forecast, fn {kind, name, type} ->
        Map.has_key?(ran, name) and not tm_pending(kind, type, got[name], ran[name])
      end)

    %{
      w
      | clean: Enum.reduce(Map.keys(ran), w.clean, &Map.put(&2, &1, true)),
        last: Enum.reduce(Map.keys(ran), w.last, &tm_last(&2, &1, ctx.texts)),
        forecast: forecast
    }
  end

  defp tm_last(last, name, texts) when is_map_key(texts, name),
    do: Map.put(last, name, texts[name])

  defp tm_last(last, _name, _texts), do: last

  defp tm_expected("tof", %{"tt" => 1, "acc" => acc, "pre" => pre}, _caught) when acc >= pre,
    do: [:dn_drops]

  # A tof whose rung was true, its `.pre` moved to 0: its delay ends on the falling edge's
  # own scan (decision 93).
  defp tm_expected("tof", %{"en" => 1, "pre" => pre}, _caught) when pre <= 0, do: [:dn_drops]

  defp tm_expected("tp", %{"tt" => 1, "acc" => acc, "pre" => pre}, _caught) when acc >= pre,
    do: [:dn_rises]

  # A `ton` and an `rto` with the time each catches up at its next run, timing at its last
  # (the review after Milestone 6, b4-edit-3, and decision 381).
  defp tm_expected("rto", %{"dn" => 1, "acc" => acc, "pre" => pre}, caught)
       when acc + caught < pre,
       do: [:dn_drops]

  defp tm_expected("rto", %{"dn" => 0, "acc" => acc, "pre" => pre}, caught)
       when acc + caught >= pre,
       do: [:dn_rises]

  defp tm_expected("ton", %{"dn" => 1, "acc" => acc, "pre" => pre}, caught)
       when acc + caught < pre,
       do: [:dn_drops]

  defp tm_expected("ton", %{"dn" => 0, "en" => 1, "acc" => acc, "pre" => pre}, caught)
       when acc + caught >= pre,
       do: [:dn_rises]

  defp tm_expected(_type, _timer, _caught), do: []

  defp tm_caught(%{"en" => 1, "last" => last}, now, scale) when now > last,
    do: (now - last) * scale

  defp tm_caught(_timer, _now, _scale), do: 0

  # Decision 381's reach: a rise of a `ton` or an `rto` whose `.acc` is short of its new
  # `.pre`, which its catch-up alone reaches.
  defp tm_caught_up_rise(:dn_rises, type, %{"acc" => acc, "pre" => pre}, name)
       when type in ["ton", "rto"] and acc < pre do
    tm_reached(:"caught_up_rise_#{type}")
    {:dn_rises, name, type}
  end

  defp tm_caught_up_rise(kind, type, _timer, name), do: {kind, name, type}

  # A tof's drop holds where its next run finds its rung false; a pulse's end at its next run
  # whatever, `.dn` the rung's; an rto's at its next run with its rung true and `r` 0, a drop
  # where enough time has not passed.
  defp tm_forecast(:dn_drops, "tof", timer, {false, _r}) do
    assert timer["dn"] == 0
    tm_reached(:forecast_drops)
  end

  defp tm_forecast(:dn_rises, "tp", timer, {cond, _r}) do
    assert timer["tt"] == 0 and timer["dn"] == bit(cond)
    tm_reached(:forecast_rises)
  end

  defp tm_forecast(:dn_drops, "rto", timer, {true, 0}) do
    assert timer["dn"] == 0 or timer["acc"] == timer["pre"]
    tm_reached(:forecast_drops)
  end

  defp tm_forecast(:dn_rises, "rto", timer, {true, 0}) do
    assert timer["dn"] == 1
    tm_reached(:forecast_rises)
  end

  # Decision 381: an on-delay timer's rise, at its next run with its rung true.
  defp tm_forecast(:dn_rises, "ton", timer, {true, _r}) do
    assert timer["dn"] == 1
    tm_reached(:forecast_rises)
  end

  defp tm_forecast(_kind, _type, _timer, _run), do: :ok

  # A tof's drop at a preset of 0 still holds after a run with its rung true, which keeps
  # `.dn` set: it waits for the next run with its rung false.
  defp tm_pending(:dn_drops, "tof", %{"pre" => pre}, {true, _r}) when pre <= 0 do
    tm_reached(:forecast_waits)
    true
  end

  defp tm_pending(_kind, _type, _timer, _run), do: false

  defp tm_eval(chain, image),
    do: Enum.all?(chain, fn {c, input} -> c == :xic == (image[input] == 1) end)

  defp tm_run({:set, name, member, input}, {possible, ran}, ctx),
    do:
      {for({t, notes} <- possible, do: {put_in(t, [name, member], ctx.image[input]), notes}), ran}

  defp tm_run({:timer, name, kind, chain, _p}, {possible, ran}, ctx) do
    cond = tm_eval(chain, ctx.image)

    {Enum.flat_map(possible, &tm_one(&1, name, {kind, cond}, ctx)),
     tm_ran(ran, name, cond, possible)}
  end

  defp tm_run({:cal, version}, {possible, ran}, %{image: %{"on" => 1} = image} = ctx) do
    cond = image["e1"] == 1 and (version != 3 or image["rs"] != 1)

    {Enum.flat_map(possible, &tm_one(&1, "s1.t", {"tp", cond}, ctx)),
     tm_ran(ran, "s1.t", cond, possible)}
  end

  defp tm_run({:cal, _version}, {possible, ran}, _ctx) do
    tm_reached(:frozen)
    {possible, ran}
  end

  # A jump taken skips its rungs, each timer on them frozen, its `last` where it was; one
  # not taken runs them.
  defp tm_run({:jumped, input, rungs}, acc, ctx),
    do: tm_jumped(ctx.image[input] == 1, rungs, acc, ctx)

  defp tm_jumped(true, _rungs, acc, _ctx) do
    tm_reached(:jumped)
    acc
  end

  defp tm_jumped(false, rungs, acc, ctx), do: Enum.reduce(rungs, acc, &tm_run(&1, &2, ctx))

  # The timers that ran, each with its rung and, for an rto, the reset it saw.
  defp tm_ran(ran, name, cond, [{timers, _} | _]),
    do: Map.put(ran, name, {cond, Map.get(timers[name], "r", 0)})

  defp tm_one({timers, notes}, name, {kind, cond}, ctx) do
    t = timers[name]
    scale = Map.get(ctx.scales, name, 1)
    elapsed = tm_elapsed(t["last"], ctx.now, scale)
    long = noted(scale > 1 and elapsed > 0, :long_timed)

    edges = tm_edges(name, kind, ctx)
    first = noted(ctx.first and kind == "tp" and cond and t["en"] == 0, :first_held)

    for {t2, more} <- tm_rule(kind, t, cond, elapsed, edges) do
      {Map.put(timers, name, Map.put(t2, "last", ctx.now)),
       notes ++ more ++ first ++ long ++ tm_why(:pulsed in more, edges, name, ctx)}
    end
  end

  # A pulse after a switch: one only the block list decided, or one an edit blocked,
  # pulsing at a later run.
  defp tm_why(true, [false, true], _name, _ctx), do: [:edge_kept]

  defp tm_why(true, [true], name, ctx),
    do: noted((name <> ".en") in ctx.w.blocked, :blocked_pulsed_later)

  defp tm_why(_pulsed, _edges, _name, _ctx), do: []

  # Where a pulse may start on an edge: never on a first scan; always where it last ran
  # under its own text with no switch since; maybe where a switch came since and the text is
  # the same; never where the text changed.
  defp tm_edges(_name, kind, _ctx) when kind != "tp", do: [true]

  defp tm_edges(name, "tp", ctx),
    do:
      ct_allowed(
        ctx.first,
        Map.get(ctx.w.clean, name, false),
        Map.get(ctx.w.last, name) == ctx.texts[name]
      )

  # The off-delay timer: IEC's TOF, `.dn` its Q (decision 93).
  defp tm_rule("tof", t, true, _elapsed, _edges) do
    notes = noted(t["tt"] == 1, :delay_cut)
    [{%{t | "acc" => 0, "dn" => 1, "tt" => 0, "en" => 1}, notes}]
  end

  defp tm_rule("tof", t, false, elapsed, _edges),
    do: tm_off(t["tt"] == 1 or t["en"] == 1, t, elapsed)

  # The on-delay timer, which `f` becomes where an edit that drops it changes its kind too
  # and a later one gives it back.
  defp tm_rule("ton", t, true, elapsed, _edges) do
    lim = max(t["pre"], 0)
    acc = min(max(t["acc"], 0) + timing(t["en"], elapsed), lim)
    done = bit(acc == lim)
    [{%{t | "acc" => acc, "dn" => done, "tt" => 1 - done, "en" => 1}, []}]
  end

  defp tm_rule("ton", t, false, _elapsed, _edges),
    do: [{%{t | "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0}, []}]

  # The pulse timer: IEC's TP, its pulse `.tt` (decisions 74, 75 and 94).
  defp tm_rule("tp", t, cond, elapsed, edges) do
    lim = max(t["pre"], 0)

    for edge_ok <- Enum.uniq(edges) do
      edge = cond and t["en"] == 0
      tm_tp(t["tt"] == 1, edge and edge_ok, cond, {t, edge, elapsed, lim})
    end
  end

  # The retentive timer: the conventional RTO, cleared by `r` (decisions 76, 90 and 95).
  defp tm_rule("rto", t, cond, elapsed, _edges) do
    lim = max(t["pre"], 0)
    tm_rto(t["r"] == 1, cond, {t, elapsed, lim})
  end

  # IEC's TOF de-energised: timing out its delay where it was on or timing.
  defp tm_off(true, t, elapsed) do
    lim = max(t["pre"], 0)
    acc = min(max(t["acc"], 0) + timing(t["tt"], elapsed), lim)
    on = bit(acc < lim)
    notes = noted(on == 0 and t["tt"] == 1, :delay_ended)
    [{%{t | "acc" => acc, "dn" => on, "tt" => on, "en" => 0}, notes}]
  end

  defp tm_off(false, t, _elapsed), do: [{%{t | "dn" => 0, "tt" => 0, "en" => 0}, []}]

  # IEC's TP: a pulse timing, one started by an edge the block list lets through, a rung
  # held after its pulse, and a rung de-energised.
  defp tm_tp(true, _started, cond, {t, edge, elapsed, lim}) do
    acc = min(max(t["acc"], 0) + elapsed, lim)
    tm_pulse(t, acc, lim, cond, noted(edge, :retrigger_ignored))
  end

  defp tm_tp(false, true, cond, {t, _edge, _elapsed, lim}),
    do: tm_pulse(t, 0, lim, cond, [:pulsed])

  defp tm_tp(false, false, true, {t, _edge, _elapsed, _lim}),
    do: {%{t | "tt" => 0, "en" => 1}, noted(t["dn"] == 1, :pulse_held)}

  defp tm_tp(false, false, false, {t, _edge, _elapsed, _lim}),
    do: {%{t | "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0}, []}

  # The conventional RTO: `r` first, then the rung.
  defp tm_rto(true, cond, {t, _elapsed, _lim}) do
    held = noted(cond and t["acc"] > 0, :reset_held)
    [{%{t | "acc" => 0, "dn" => 0, "tt" => 0, "en" => bit(cond)}, held}]
  end

  defp tm_rto(false, true, {t, elapsed, lim}) do
    kept = noted(t["en"] == 0 and t["acc"] > 0, :retained)
    acc = min(max(t["acc"], 0) + timing(t["en"], elapsed), lim)
    done = bit(acc == lim)
    notes = noted(done == 1 and t["dn"] == 0, :rto_done)
    [{%{t | "acc" => acc, "dn" => done, "tt" => 1 - done, "en" => 1}, kept ++ notes}]
  end

  defp tm_rto(false, false, {t, _elapsed, _lim}), do: [{%{t | "tt" => 0, "en" => 0}, []}]

  defp tm_pulse(t, acc, lim, cond, notes) when acc < lim,
    do: {%{t | "acc" => acc, "dn" => 0, "tt" => 1, "en" => tm_bit(cond)}, notes}

  defp tm_pulse(t, acc, _lim, true, notes),
    do: {%{t | "acc" => acc, "dn" => 1, "tt" => 0, "en" => 1}, notes}

  defp tm_pulse(t, _acc, _lim, false, notes),
    do: {%{t | "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0}, notes}

  defp tm_elapsed(last, now, scale) when is_integer(last), do: max(now - last, 0) * scale
  defp tm_elapsed(_last, _now, _scale), do: 0

  defp tm_preset!(false, _timers, _from_p, _preset), do: nil

  defp tm_preset!(true, {now, old}, from_p, preset) do
    assert now["pre"] == ct_moved_pv(old["pre"] == from_p, preset, old["pre"])
    tm_reached_when(old["pre"] != now["pre"], :preset_moved)
  end

  defp tm_round_trip!(false, _to, _s, _w), do: nil

  defp tm_round_trip!(true, to, s, w) do
    for {name, _} <- tm_kinds(to),
        is_map(tm_at(w.round, name)),
        do: assert(tm_at(s.env, name) == tm_at(w.round, name))

    tm_reached(:round_trip)
  end

  defp tm_last_after(true, last, to), do: Map.merge(last, tm_texts(to))
  defp tm_last_after(_restarted, last, _to), do: last

  defp tm_reached_when(true, name), do: tm_reached(name)
  defp tm_reached_when(false, _name), do: nil

  defp tm_bit(true), do: 1
  defp tm_bit(false), do: 0

  defp tm_a("rto" <> _ = word), do: "an #{word}"
  defp tm_a(word), do: "a #{word}"
end
