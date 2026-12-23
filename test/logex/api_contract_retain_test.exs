Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.RetainWalk do
  @moduledoc """
  What a restart and an edit keep of the retained values, a warm and a cold restart, a
  retained image laid over a changed program and a resource's restarts, over random
  programs and inputs, under `api_contract_test.exs`'s contract.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    rw_op rw_program iw_spec iw_qualifier iw_changed iw_tag_change iw_member_change
    iw_input iw_corrupt iw_mistakes iw_corrupt_toward iw_toward_value rr_op rr_spec
    rr_changed rr_insts rr_corrupt
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Edit, Instance, Runtime, Scan}
  import Logex.ApiContract.Helper

  @junk Logex.ApiContract.Helper.junk()

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # ---- M6-2: warm restarts against the rule restated -------------------------------------

  # M6-2 (docs/organisation.md §4.13, decisions 266, 269 to 271, 273 and 274): programs
  # whose every declaration line's qualifier is drawn, `retain`, `non_retain` or none, a
  # counter, a totaliser behind a one-shot, an rto, a tof, an array, a block `cell` whose own
  # members' qualifiers are drawn too, an instance of it under a `cal` that may be false and
  # an array of two, over random scans and restarts, warm and cold. After each restart its
  # state is the one decision 271's table and decision 270's nearest mark give, restated
  # here from the drawn qualifiers alone, without `Logex.Program`: a cold restart and every
  # leaf no mark retains back at its first value, the var_inputs kept; a retained leaf as it
  # was, a retained timer's `last` the restart's `now` (decision 273); `first` true and no
  # one-shot blocked (decision 274). Its reach: a value kept and one put back warm, one put
  # back cold, a block's member kept out of a retained instance, an element kept, a frozen
  # timer rebased, no edge counted on the first scan after a warm restart, and a one-shot
  # an edit left blocked, as `ons_blocked` holds it, unblocked by a warm restart. Since
  # M6-2's review its program holds a `tp`, an `osr`'s storage and pulse bits, a real, a
  # 2-D array, a typed counter and a long timer too, each kept moved, `rw_types_kept`.
  #
  # Since decision 349 the first scan after each restart that scans runs `fan`'s rung false
  # too, its `tof` restated. Since decision 385 the warm restart itself puts a retained
  # `tof` held on and not timing at rest, `.dn`, `.tt` and `.en` 0, `fan` and `cell`'s own
  # `f`, which a `cal` that may be false holds, on `t`'s qualifier so that its draw is no
  # draw more (`rw_tof_at_rest`, `rw_tof_member_at_rest`), and the first scan runs `fan` by
  # the plain rule, which reads no `first`, its delay resumed where `.tt` was 1.
  @rw_reach ~w(rw_kept rw_reset_warm rw_reset_cold rw_member_out rw_element_kept rw_rebased
               rw_no_edge rw_unblocked rw_types_kept rw_tof_at_rest rw_tof_member_at_rest)a

  test "a warm restart keeps exactly what the nearest mark retains, and a cold one nothing, " <>
         "each timer rebased and no edge on the first scan" do
    :rand.seed(:exsss, {2026, 10, 2706})

    for _ <- 1..60 do
      spec = rw_program()
      {:ok, cell} = Logex.compile(spec.cell, name: "cell")
      {:ok, program} = Logex.compile(spec.program, name: "rw", types: [cell])
      fresh = Runtime.instance(program)
      rw_walk(%{spec: spec, p: program, fresh: fresh.env, s: fresh}, 40)
    end

    assert Process.get(:rw_reach, MapSet.new()) == MapSet.new(@rw_reach)
  end

  defp rw_walk(w, 0), do: w
  defp rw_walk(w, n), do: rw_walk(rw_step(rw_op(), w), n - 1)

  defp rw_step({:scan, inputs, elapsed}, w) do
    {_out, s} = Runtime.scan(w.p, Runtime.put_inputs(w.p, w.s, inputs), elapsed)
    %{w | s: s}
  end

  # The block list an online edit's switch leaves, `e` blocked for the next scan (OE-1).
  defp rw_step(:block, w), do: %{w | s: %{w.s | ons_blocked: ["e"]}}

  defp rw_step({:restart, mode, eye}, w) do
    restarted = Runtime.restart(w.p, w.s, mode)
    expected = rw_expected(mode, w)
    assert restarted.env == expected, inspect({mode, w.spec.quals})
    assert {restarted.first, restarted.ons_blocked, restarted.now} == {true, [], w.s.now}
    rw_reached(mode, w)
    rw_reach(:rw_unblocked, mode == :warm and w.s.ons_blocked != [])
    rw_first_scan(eye, restarted, w)
    %{w | s: restarted}
  end

  # The first scan after a warm restart counts no edge of a retained counter whose `cu`
  # was 0, the eye risen (decision 274).
  defp rw_first_scan(1, restarted, w) do
    inputs = %{"eye" => 1, "run" => 0}
    {_out, s} = Runtime.scan(w.p, Runtime.put_inputs(w.p, restarted, inputs), 10)
    assert s.env["boxes"]["cv"] == restarted.env["boxes"]["cv"]
    rw_reach(:rw_no_edge, rw_kept?(w, ["boxes"]) and w.s.env["boxes"]["cu"] == 0)
    fan = restarted.env["fan"]
    assert s.env["fan"] == tof_off(fan, restarted.now + 10), inspect(fan)
  end

  defp rw_first_scan(0, _restarted, _w), do: :ok

  # M3-2's de-energised `tof`, restated from its value before the run and the run's time,
  # whatever scan it is: the run after an energised one, `.en` 1, starts the delay, adding
  # nothing, and a run in the delay, `.tt` 1, adds the time since its `last`, `.dn` and
  # `.tt` dropping at the preset; otherwise it is at rest, `.dn` and `.tt` 0. Since decision
  # 385 no first scan is told apart: a restart and a start put a retained one held on at
  # rest themselves (`tof_rested/2`), where decision 349's first scan did.
  defp tof_off(%{"en" => en, "tt" => tt, "acc" => acc, "pre" => pre, "last" => last} = tof, now)
       when en == 1 or tt == 1 do
    limit = max(pre, 0)
    acc = min(max(acc, 0) + tof_elapsed(tt, now - last), limit)
    running = tof_one(acc != limit)
    %{tof | "acc" => acc, "dn" => running, "tt" => running, "en" => 0, "last" => now}
  end

  defp tof_off(tof, now), do: %{tof | "dn" => 0, "tt" => 0, "en" => 0, "last" => now}

  defp tof_elapsed(1, elapsed), do: elapsed
  defp tof_elapsed(_tt, _elapsed), do: 0

  defp tof_one(true), do: 1
  defp tof_one(false), do: 0

  # Decision 385, restated: a restart or a start puts a retained `tof` held on and not
  # timing, `.en` 1 and `.tt` 0, at rest, `.dn`, `.tt` and `.en` 0, `.acc` kept, its `last`
  # the restart's `now`; any other is rebased alone, as every timer is (decision 273).
  defp tof_rested(%{"en" => 1, "tt" => 0} = tof, now),
    do: %{tof | "dn" => 0, "tt" => 0, "en" => 0, "last" => now}

  defp tof_rested(tof, now), do: Map.put(tof, "last", now)

  # The rule restated: every leaf at its first value, the var_inputs as they were, and each
  # leaf the nearest mark retains, at a warm restart, as it was, a timer's `last` the
  # restart's `now`.
  defp rw_expected(:cold, w), do: rw_base(w)

  defp rw_expected(:warm, w),
    do:
      Enum.reduce(rw_leaves(w.spec.quals), rw_base(w), fn leaf, env ->
        rw_restored(leaf, env, w)
      end)

  defp rw_base(w), do: Map.merge(w.fresh, Map.take(w.s.env, ~w(eye run)))

  defp rw_restored({path, true, kind}, env, w),
    do: rw_put(env, path, rw_rebased(kind, rw_get(w.s.env, path), w.s.now))

  defp rw_restored({_path, false, _kind}, env, _w), do: env

  defp rw_rebased(:timer, timer, now), do: Map.put(timer, "last", now)
  defp rw_rebased(:tof, tof, now), do: tof_rested(tof, now)
  defp rw_rebased(:value, value, _now), do: value

  # Each leaf, its path, whether the nearest mark retains it, and whether it is a timer:
  # the program's own tags by their line's qualifier, a member of `c1` or of an element of
  # `cs` by its own line in `cell`, else its instance's (decision 270).
  defp rw_leaves(quals) do
    own =
      for {name, kind} <- [
            {"e", :value},
            {"boxes", :value},
            {"total", :value},
            {"lube", :timer},
            {"fan", :tof},
            {"w", :value},
            {"lamp", :value},
            {"pulse", :timer},
            {"os", :value},
            {"op", :value},
            {"sp", :value},
            {"g", :value},
            {"ci", :value},
            {"lng", :timer}
          ],
          do: {[name], rw_flag(quals[name], false), kind}

    cell = for m <- ~w(go q k t f), do: {m, rw_kind(m)}

    own ++
      for(
        {m, kind} <- cell,
        do: {["c1", m], rw_flag(quals[rw_line(m)], rw_flag(quals["c1"], false)), kind}
      ) ++
      for(
        i <- [0, 1],
        {m, kind} <- cell,
        do: {["cs", i, m], rw_flag(quals[rw_line(m)], rw_flag(quals["cs"], false)), kind}
      )
  end

  defp rw_kind("t"), do: :timer
  defp rw_kind("f"), do: :tof
  defp rw_kind(_member), do: :value

  # `cell`'s `f`, decision 385's, on `t`'s line's qualifier, so that its draw is no draw more.
  defp rw_line("f"), do: "cell.t"
  defp rw_line(member), do: "cell." <> member

  defp rw_flag(:retain, _held), do: true
  defp rw_flag(:non_retain, _held), do: false
  defp rw_flag(nil, held), do: held

  defp rw_kept?(w, path),
    do: Enum.any?(rw_leaves(w.spec.quals), &match?({^path, true, _}, &1))

  defp rw_get(env, [name]), do: env[name]
  defp rw_get(env, [name, member]), do: env[name][member]
  defp rw_get(env, [name, i, member]), do: elem(env[name], i)[member]

  defp rw_put(env, [name], value), do: Map.put(env, name, value)
  defp rw_put(env, [name, member], value), do: put_in(env, [name, member], value)

  defp rw_put(env, [name, i, member], value),
    do: Map.put(env, name, put_elem(env[name], i, Map.put(elem(env[name], i), member, value)))

  # Its reach, read off the state before the restart against the first values.
  defp rw_reached(:cold, w),
    do: rw_reach(:rw_reset_cold, Enum.any?(rw_leaves(w.spec.quals), &rw_moved?(&1, w)))

  defp rw_reached(:warm, w) do
    leaves = rw_leaves(w.spec.quals)
    moved = Enum.filter(leaves, &rw_moved?(&1, w))
    rw_reach(:rw_kept, Enum.any?(moved, &match?({_, true, _}, &1)))
    rw_reach(:rw_reset_warm, Enum.any?(moved, &match?({_, false, _}, &1)))

    rw_reach(
      :rw_member_out,
      Enum.any?(moved, &match?({["c1", _], false, _}, &1)) and w.spec.quals["c1"] == :retain
    )

    rw_reach(:rw_element_kept, Enum.any?(moved, &match?({["cs", _, _], true, _}, &1)))

    rw_reach(
      :rw_types_kept,
      Enum.any?(moved, fn {[name | _], kept, _} -> kept and name in ~w(pulse os sp g ci lng) end)
    )

    rw_reach(
      :rw_rebased,
      Enum.any?(leaves, fn leaf -> rw_stale?(leaf, w) end)
    )

    rested = Enum.filter(leaves, &rw_held_on?(&1, w))
    rw_reach(:rw_tof_at_rest, Enum.any?(rested, &match?({["fan"], _, _}, &1)))
    rw_reach(:rw_tof_member_at_rest, Enum.any?(rested, &match?({[_, _ | _], _, _}, &1)))
  end

  # A retained `tof` held on and not timing, which decision 385's rest puts at rest.
  defp rw_held_on?({path, true, :tof}, w),
    do: Map.take(rw_get(w.s.env, path), ["en", "tt"]) == %{"en" => 1, "tt" => 0}

  defp rw_held_on?(_leaf, _w), do: false

  defp rw_moved?({path, _flag, _kind}, w), do: rw_get(w.s.env, path) != rw_get(w.fresh, path)

  defp rw_stale?({path, true, kind}, w) when kind in [:timer, :tof],
    do: rw_get(w.s.env, path)["last"] != w.s.now

  defp rw_stale?(_leaf, _w), do: false

  defp rw_reach(atom, true),
    do: Process.put(:rw_reach, MapSet.put(Process.get(:rw_reach, MapSet.new()), atom))

  defp rw_reach(_atom, false), do: :ok

  # The draws: a step, and a program with every line's qualifier drawn.
  defp rw_op do
    case :rand.uniform(7) do
      7 -> :block
      5 -> {:restart, :warm, pick([0, 1])}
      6 -> {:restart, :cold, pick([0, 1])}
      _ -> {:scan, %{"eye" => pick([0, 1]), "run" => pick([0, 1, 1])}, pick([0, 10, 10, 20, 50])}
    end
  end

  defp rw_program do
    names =
      ~w(e boxes total lube fan w lamp c1 cs cell.go cell.q cell.k cell.t pulse os op sp g ci lng)

    quals = Map.new(names, &{&1, pick([nil, :retain, :non_retain, :retain])})
    word = fn name -> if quals[name], do: "#{quals[name]} ", else: "" end

    cell =
      "function_block cell\nvar_input #{word.("cell.go")}go bool\n" <>
        "var_output #{word.("cell.q")}q bool\nvar #{word.("cell.k")}k dint\n" <>
        "var #{word.("cell.t")}t ton\nvar #{word.("cell.t")}f tof\nxic go ton t 30\n" <>
        "xic t.dn ote q\nxic go add k 1 k\nxic go tof f 30"

    program =
      "var_input eye bool\nvar_input run bool\nvar #{word.("e")}e bool\n" <>
        "var #{word.("boxes")}boxes ctu\nvar #{word.("total")}total dint\n" <>
        "var #{word.("lube")}lube rto\nvar #{word.("fan")}fan tof\nvar #{word.("c1")}c1 cell\n" <>
        "var #{word.("cs")}cs cell[2]\nvar #{word.("w")}w dint[3]\n" <>
        "var_output #{word.("lamp")}lamp bool\nvar q1 bool\nvar q2 bool\n" <>
        "var #{word.("pulse")}pulse tp\nvar #{word.("os")}os bool\nvar #{word.("op")}op bool\n" <>
        "var #{word.("sp")}sp real\nvar #{word.("g")}g dint[2,2]\nvar #{word.("ci")}ci ctu_int\n" <>
        "var #{word.("lng")}lng ton_ltime\n" <>
        "xic eye ctu boxes 1000\nxic eye ons e add total 1 total\nxic run rto lube 100000\n" <>
        "xic run tof fan 40\nxic run cal c1 eye q1\ncal cs[0] run q2\nxic eye cal cs[1] run q2\n" <>
        "xic eye move total w[1]\nxic run ote lamp\nxic eye tp pulse 30\nxic run osr os op\n" <>
        "xic eye add sp 1.5 sp\nxic eye move total g[1,1]\nxic eye ctu ci 1000\n" <>
        "xic run ton lng 30000000"

    %{quals: quals, cell: cell, program: program}
  end

  # ---- M6-4: an image round-tripped through a changed program ---------------------------

  # M6-4 (docs/organisation.md §4.13, decisions 273, 277 and 282): 60 seeded programs of
  # six tags, each of a kind and a qualifier drawn, a dint, an int, an array of three or
  # four, a typed or plain counter, a ton or a tof, a block `cell` or an array of two or
  # three of them, `cell`'s own members' kinds and qualifiers drawn too, scanned at random;
  # their image taken by `Logex.Runtime.retained/2`, now and then one value made a misfit;
  # and a changed program drawn from each, a tag kept, renamed, removed, retyped, resized
  # or requalified, `cell` a new version whose members are retyped, added, removed or
  # requalified, which `instance/2` starts from the image. The state and the dropped list
  # are checked against decision 277 restated from the two specs alone, without
  # `Logex.Program` or `Logex.Image`: a stored kind or value kept only where the changed
  # program declares its path, of exactly its type, retained, the value fitting, under
  # kinds that were each kept, the first failure its reason, once, nothing under it; every
  # other path at the changed program's first value, each kept timer's `last` the start's
  # `now`, 0. An unchanged program's start scans as its warm restart does, and every host
  # mistake of the four doors is an `ArgumentError`. Its reach: a value kept, each reason,
  # a member kept beside a member dropped, a member a block adds started, a kept timer
  # rebased, the unchanged scans and a mistake. Since the maintainer's answers to M6-4: a
  # timer's or counter's preset, drawn and drawn again in a changed program, follows the
  # program, a stored one that differs reported (decision 308), `iw_preset`; and a member
  # every element of an array of cells drops for one reason reported once, `b[*].k`
  # (decision 310), `iw_every`; since decision 378 one that no instruction of the changed
  # program gives, a timer it declares and runs no instruction on, kept as any member and
  # reported as nothing, `iw_preset_unrun`. Since M6-8's review, after the 60, 40 more from a seed of
  # their own drawn toward two rules no walk reached: reals among the tags and an array of
  # eleven or twelve cells, one to three retained values made a misfit or, at a real, an
  # integer, which is taken at its nearest real (decision 311), `iw_int_for_real`, and two
  # elements of one array of cells dropped, one past the ninth, in the order of their
  # subscripts' values, `f[2].k` before `f[10].k` (M6-4's review), `iw_past_nine`, the
  # drops' order restated by value where until then it was the text's.
  #
  # Since decision 349 each start's first scan with every rung false is run beside the
  # walk, each `tof` of the changed program, a tag or a member of a cell, restated by the
  # plain rule, `tof_off/2`; and since decision 385 the start itself puts each kept `tof`
  # held on and not timing at rest, a tag, a cell's member and every element cell's,
  # `tof_rested/2` over the env decision 277 restated lays (`iw_tof_at_rest`).
  @iw_reach ~w(iw_kept iw_undeclared iw_retyped iw_resized iw_unretained iw_misfit
               iw_member iw_added iw_rebased iw_same_scans iw_mistake iw_preset iw_every
               iw_tof_at_rest iw_preset_unrun)a

  @iw_toward_reach ~w(iw_int_for_real iw_past_nine)a

  test "an image round-trips through a changed program: kept by instance, path, exact " <>
         "type, retain and fit, the rest dropped once with its reason" do
    :rand.seed(:exsss, {2026, 10, 2904})
    for _ <- 1..60, do: iw_round(iw_kinds(), &iw_corrupt/2)
    assert Process.get(:iw_reach, MapSet.new()) == MapSet.new(@iw_reach)

    :rand.seed(:exsss, {2026, 10, 2905})
    for _ <- 1..40, do: iw_round(iw_toward(), &iw_corrupt_toward/2)
    assert Process.get(:iw_reach) == MapSet.new(@iw_reach ++ @iw_toward_reach)
  end

  defp iw_round(kinds, corrupted) do
    old = iw_spec(kinds)
    new = old |> iw_changed(kinds) |> iw_unrun(old)
    {p, q} = {iw_compile(old), iw_compile(new)}
    s = iw_scans(p, Runtime.instance(p), :rand.uniform(12))
    image = Runtime.retained(p, s)
    {image, corrupt} = corrupted.(image, iw_retained_leaves(old))
    {started, dropped} = Runtime.instance(q, image)

    {expected, expected_dropped} =
      old |> iw_expected(new, {s.env, Runtime.instance(q).env}, corrupt) |> iw_rested(new)

    assert dropped == expected_dropped
    assert started.env == expected
    assert %Instance{first: true, now: 0, ons_blocked: []} = started
    iw_tofs_first(q, started, new)
    iw_reached(old, new, {s, started, dropped})
    iw_toward_reached(old, new, {corrupt, dropped})
    iw_same(old == new and corrupt == %{}, {p, s, image})
    iw_mistake(iw_mistakes(q, s, image))
  end

  # The first scan of a start with every rung false, beside the walk: each `tof` restated.
  defp iw_tofs_first(program, started, spec) do
    {_out, scanned} =
      Runtime.call(program, started, %{"eye" => 0, "run" => 0}, %Scan{now: 10, first: true})

    for at <- iw_tofs(spec) do
      tof = iw_at(started.env, at)
      assert iw_at(scanned.env, at) == tof_off(tof, 10), inspect({at, tof})
    end
  end

  # Decision 385 restated over the env decision 277's restatement laid: each `tof` held on
  # and not timing at rest, every element cell's among them, its `last` the start's `now`,
  # 0, as it was; one the program does not retain holds its first value, never held on.
  defp iw_rested({env, dropped}, spec) do
    rested =
      Enum.reduce(iw_every_tof(spec), env, fn at, env ->
        tof = iw_get(env, at)
        iw_reach(:iw_tof_at_rest, Map.take(tof, ["en", "tt"]) == %{"en" => 1, "tt" => 0})
        iw_put(env, at, tof_rested(tof, 0))
      end)

    {rested, dropped}
  end

  defp iw_every_tof(spec),
    do:
      for(
        {name, kind, _q} <- spec.tags,
        at <- iw_every_tof_in(name, kind, spec.cell),
        do: at
      )

  defp iw_every_tof_in(name, {:cells, n}, cell),
    do: for(i <- 0..(n - 1), {m, :tof, _q} <- cell, do: [name, {:el, i}, m])

  defp iw_every_tof_in(name, kind, cell), do: iw_tofs_in(name, kind, cell)

  # Each `tof` a scan runs, by its keys into an env: a tag, a cell's member and the member of
  # each element cell a `cal` runs, the first two; none where no instruction runs a timer
  # (decision 378's draw).
  defp iw_tofs(%{presets: %{timer: nil}}), do: []

  defp iw_tofs(spec),
    do:
      for(
        {name, kind, _q} <- spec.tags,
        at <- iw_tofs_in(name, kind, spec.cell),
        do: at
      )

  defp iw_tofs_in(name, :tof, _cell), do: [[name]]

  defp iw_tofs_in(name, :cell, cell),
    do: for({m, :tof, _q} <- cell, do: [name, m])

  defp iw_tofs_in(name, {:cells, _n}, cell),
    do: for(i <- [0, 1], {m, :tof, _q} <- cell, do: [name, {:el, i}, m])

  defp iw_tofs_in(_name, _kind, _cell), do: []

  defp iw_at(value, []), do: value
  defp iw_at(values, [{:el, i} | rest]), do: iw_at(elem(values, i), rest)
  defp iw_at(map, [key | rest]), do: iw_at(Map.fetch!(map, key), rest)

  defp iw_compile(spec) do
    {:ok, cell} = Logex.compile(iw_cell_text(spec.cell, spec.presets), name: "cell")
    {:ok, program} = Logex.compile(iw_text(spec), name: "iw", types: [cell])
    program
  end

  defp iw_scans(program, state, 0), do: {program, state} |> elem(1)

  defp iw_scans(program, state, n) do
    {_out, state} =
      Runtime.call(program, state, iw_input(), %Scan{now: state.now + 10, first: state.first})

    iw_scans(program, state, n - 1)
  end

  # The rule restated: each leaf of a spec with its path, its keys into an env, its type,
  # whether the nearest mark retains it, and the kinds above it, outermost first.
  @iw_counter [
    {"cu", :bool},
    {"r", :bool},
    {"pv", :dint},
    {"q", :bool},
    {"cv", :dint},
    {"ov", :bool}
  ]
  @iw_timer [{"pre", :dint}, {"acc", :dint}, {"dn", :bool}, {"tt", :bool}, {"en", :bool}]

  defp iw_leaves(spec),
    do:
      Enum.flat_map(spec.tags, fn {name, kind, q} ->
        iw_tag(name, kind, iw_mark(q, false), spec.cell)
      end)

  defp iw_retained_leaves(spec), do: Enum.filter(iw_leaves(spec), & &1.retained)

  defp iw_mark(:retain, _held), do: true
  defp iw_mark(:non_retain, _held), do: false
  defp iw_mark(nil, held), do: held

  defp iw_tag(name, kind, flag, _cell) when kind in [:dint, :int, :real],
    do: [%{path: name, at: [name], type: kind, retained: flag, above: []}]

  defp iw_tag(name, {:array, type, n}, flag, _cell),
    do: [%{path: name, at: [name], type: {:array, type, [n]}, retained: flag, above: []}]

  defp iw_tag(name, :ctu, flag, _cell),
    do: iw_members(name, [name], @iw_counter, flag, [{name, "ctu"}]) |> iw_preset("pv")

  defp iw_tag(name, :ctu_int, flag, _cell),
    do: iw_members(name, [name], iw_int_counter(), flag, [{name, "ctu_int"}]) |> iw_preset("pv")

  defp iw_tag(name, timer, flag, _cell) when timer in [:ton, :tof],
    do:
      iw_members(name, [name], @iw_timer, flag, [{name, Atom.to_string(timer)}])
      |> iw_preset("pre")

  defp iw_tag(name, :cell, flag, cell), do: iw_cell(name, [name], flag, cell, [{name, "cell"}])

  defp iw_tag(name, {:cells, n}, flag, cell),
    do:
      Enum.flat_map(0..(n - 1), fn i ->
        iw_cell("#{name}[#{i}]", [name, {:el, i}], flag, cell, [{name, {:array, "cell", [n]}}])
      end)

  # A built-in's preset member, which follows the program (decision 308).
  defp iw_preset(leaves, member),
    do: Enum.map(leaves, &Map.put(&1, :preset, String.ends_with?(&1.path, "." <> member)))

  defp iw_int_counter,
    do: Enum.map(@iw_counter, &iw_int_member/1)

  defp iw_int_member({m, :dint}) when m in ["pv", "cv"], do: {m, :int}
  defp iw_int_member(member), do: member

  defp iw_members(path, at, members, flag, above),
    do:
      Enum.map(members, fn {m, type} ->
        %{path: "#{path}.#{m}", at: at ++ [m], type: type, retained: flag, above: above}
      end)

  defp iw_cell(path, at, flag, cell, above),
    do:
      [%{path: "#{path}.go", at: at ++ ["go"], type: :bool, retained: flag, above: above}] ++
        Enum.flat_map(cell, &iw_cell_member(&1, {path, at, flag, above}))

  defp iw_cell_member({_m, nil, _q}, _at), do: []

  defp iw_cell_member({m, timer, q}, {path, at, flag, above}) when timer in [:ton, :tof],
    do:
      iw_members(
        "#{path}.#{m}",
        at ++ [m],
        @iw_timer,
        iw_mark(q, flag),
        above ++ [{"#{path}.#{m}", Atom.to_string(timer)}]
      )
      |> iw_preset("pre")

  defp iw_cell_member({m, type, q}, {path, at, flag, above}),
    do: [
      %{path: "#{path}.#{m}", at: at ++ [m], type: type, retained: iw_mark(q, flag), above: above}
    ]

  # What a spec declares at each path, a leaf's type or a kind, retained or not.
  defp iw_declared(spec) do
    leaves = iw_leaves(spec)

    Map.new(Enum.map(leaves, &{&1.path, &1.type}) ++ Enum.flat_map(leaves, & &1.above))
  end

  defp iw_retained_kinds(spec),
    do: MapSet.new(for leaf <- iw_retained_leaves(spec), {key, _} <- leaf.above, do: key)

  defp iw_expected(old, new, {old_env, fresh}, corrupt) do
    declared = iw_declared(new)
    retained = MapSet.new(Enum.map(iw_retained_leaves(new), & &1.path))
    given = iw_given_presets(new)
    kinds = iw_retained_kinds(new)
    stored = iw_retained_leaves(old)
    stored_kinds = stored |> Enum.flat_map(& &1.above) |> Enum.uniq() |> Enum.sort()

    {bad, dropped} =
      Enum.reduce(stored_kinds, {MapSet.new(), []}, fn {key, kind}, {bad, dropped} ->
        iw_kind(iw_above_bad?(key, stored, bad), {key, kind}, {declared, kinds}, {bad, dropped})
      end)

    {env, dropped} =
      Enum.reduce(stored, {fresh, dropped}, fn leaf, acc ->
        iw_value(
          Enum.any?(leaf.above, fn {k, _} -> MapSet.member?(bad, k) end),
          iw_given(leaf, given),
          {declared, retained, corrupt, old_env},
          acc
        )
      end)

    {env, dropped |> iw_every(old) |> Enum.sort_by(&iw_order(elem(&1, 0)))}
  end

  # The drops' order restated (M6-4's review): segment by segment, an element by its
  # subscripts' values, `[*]` before every element, so `f[2].k` comes before `f[10].k`,
  # which the text's order puts after it.
  defp iw_order(path), do: Enum.map(String.split(path, "."), &iw_segment/1)

  defp iw_segment(segment),
    do: iw_segment_of(Regex.run(~r/\A([^\[]+)\[([^\]]+)\]\z/, segment), segment)

  defp iw_segment_of(nil, segment), do: {segment, []}

  defp iw_segment_of([_all, name, subscripts], _segment),
    do: {name, Enum.map(String.split(subscripts, ","), &iw_subscript/1)}

  defp iw_subscript("*"), do: -1
  defp iw_subscript(digits), do: String.to_integer(digits)

  # Decision 310 restated: a reason every element of an array of cells gives for one path
  # under it, once, `b[*].k`; the elements at most three, the text's order is the
  # subscripts'.
  defp iw_every(dropped, old),
    do: Enum.reduce(old.tags, dropped, &iw_every_in(&1, &2))

  defp iw_every_in({name, {:cells, n}, _q}, dropped) do
    pattern = ~r/\A#{name}\[(\d+)\]\.(.+)\z/

    {inside, rest} = Enum.split_with(dropped, fn {path, _} -> path =~ pattern end)

    inside
    |> Enum.group_by(fn {path, reason} -> {List.last(Regex.run(pattern, path)), reason} end)
    |> Enum.flat_map(&iw_every_group(&1, name, n))
    |> Kernel.++(rest)
  end

  defp iw_every_in(_tag, dropped), do: dropped

  defp iw_every_group({{under, reason}, group}, name, n) when length(group) == n,
    do: [{"#{name}[*].#{under}", reason}]

  defp iw_every_group({_key, group}, _name, _n), do: group

  # Whether a kind lies under one already dropped.
  defp iw_above_bad?(key, stored, bad),
    do:
      Enum.any?(stored, fn leaf ->
        iw_under?(Enum.map(leaf.above, &elem(&1, 0)), key, bad)
      end)

  defp iw_under?(keys, key, bad),
    do: key in keys and Enum.any?(Enum.take_while(keys, &(&1 != key)), &MapSet.member?(bad, &1))

  defp iw_kind(true, {key, _kind}, _new, {bad, dropped}), do: {MapSet.put(bad, key), dropped}

  defp iw_kind(false, {key, kind}, {declared, kinds}, {bad, dropped}),
    do:
      iw_kind_judged(
        iw_judged(kind, Map.get(declared, key), MapSet.member?(kinds, key)),
        key,
        {bad, dropped}
      )

  defp iw_kind_judged(:ok, _key, acc), do: acc

  defp iw_kind_judged(reason, key, {bad, dropped}),
    do: {MapSet.put(bad, key), [{key, reason} | dropped]}

  defp iw_judged(_stored, nil, _retained), do: :undeclared
  defp iw_judged(stored, stored, true), do: :ok
  defp iw_judged(stored, stored, false), do: :unretained
  defp iw_judged({:array, t, from}, {:array, t, to}, _retained), do: {:resized, from, to}
  defp iw_judged(stored, now, _retained), do: {:retyped, stored, now}

  defp iw_value(true, _leaf, _new, acc), do: acc

  defp iw_value(false, leaf, {declared, retained, corrupt, old_env}, {env, dropped}),
    do:
      iw_value_judged(
        iw_fit(
          iw_judged(leaf.type, Map.get(declared, leaf.path), MapSet.member?(retained, leaf.path)),
          Map.get(corrupt, leaf.path)
        ),
        leaf,
        old_env,
        {env, dropped}
      )

  defp iw_fit(:ok, :misfit), do: :misfit
  defp iw_fit(:ok, {:taken, value}), do: {:taken, value}
  defp iw_fit(judged, _corrupt), do: judged

  # Decision 311 restated: an integer stored for a real taken at its nearest real, which
  # for the walk's small integers is the integer as a float.
  defp iw_value_judged({:taken, value}, leaf, _old_env, {env, dropped}),
    do: {iw_put(env, leaf.at, value), dropped}

  defp iw_value_judged(:ok, %{preset: true} = leaf, old_env, {env, dropped}),
    do: iw_preset_kept(iw_get(old_env, leaf.at), iw_get(env, leaf.at), leaf, {env, dropped})

  defp iw_value_judged(:ok, leaf, old_env, {env, dropped}),
    do: {iw_put(env, leaf.at, iw_get(old_env, leaf.at)), dropped}

  defp iw_value_judged(reason, leaf, _old_env, {env, dropped}),
    do: {env, [{leaf.path, reason} | dropped]}

  # Decision 378 restated: the presets an instruction of the changed program gives, every
  # counter's and, where it runs its timers, every timer's; a stored preset of a path it
  # does not give is kept as any member is, unreported.
  defp iw_given_presets(spec),
    do:
      MapSet.new(
        for leaf <- iw_leaves(spec),
            leaf[:preset] == true,
            iw_gives?(leaf.path, spec.presets),
            do: leaf.path
      )

  defp iw_gives?(path, %{timer: nil}), do: not String.ends_with?(path, ".pre")
  defp iw_gives?(_path, _presets), do: true

  defp iw_given(%{preset: true} = leaf, given),
    do: %{leaf | preset: MapSet.member?(given, leaf.path)}

  defp iw_given(leaf, _given), do: leaf

  # Decision 308 restated: the changed program's preset stands, a stored one that differs
  # reported.
  defp iw_preset_kept(same, same, _leaf, acc), do: acc

  defp iw_preset_kept(stored, now, leaf, {env, dropped}),
    do: {env, [{leaf.path, {:preset, stored, now}} | dropped]}

  defp iw_get(value, []), do: value
  defp iw_get(values, [{:el, i} | rest]), do: iw_get(elem(values, i), rest)
  defp iw_get(map, [key | rest]), do: iw_get(Map.fetch!(map, key), rest)

  defp iw_put(_value, [], new), do: new

  defp iw_put(values, [{:el, i} | rest], new),
    do: put_elem(values, i, iw_put(elem(values, i), rest, new))

  defp iw_put(map, [key | rest], new),
    do: Map.put(map, key, iw_put(Map.fetch!(map, key), rest, new))

  defp iw_reached(old, new, {s, started, dropped}) do
    reasons = Enum.map(dropped, &iw_reason(elem(&1, 1)))

    for r <- ~w(iw_undeclared iw_retyped iw_resized iw_unretained iw_misfit iw_preset)a,
        do: iw_reach(r, r in reasons)

    iw_reach(:iw_every, Enum.any?(dropped, fn {path, _} -> path =~ "[*]" end))

    kept = iw_kept(old, new, dropped)
    iw_reach(:iw_kept, kept != [])

    iw_reach(
      :iw_member,
      Enum.any?(kept, fn leaf ->
        leaf.above != [] and Enum.any?(dropped, &iw_beside?(&1, leaf))
      end)
    )

    iw_reach(:iw_added, iw_added?(old, new, kept))
    iw_reach(:iw_rebased, Enum.any?(kept, &iw_rebased?(&1, s, started)))

    iw_reach(
      :iw_preset_unrun,
      new.presets.timer == nil and Enum.any?(kept, &String.ends_with?(&1.path, ".pre"))
    )
  end

  # M6-8's review: an integer kept at a real, and two drops in one array of cells whose
  # order by value is not the text's.
  defp iw_toward_reached(old, new, {corrupt, dropped}) do
    kept = Enum.map(iw_kept(old, new, dropped), & &1.path)

    iw_reach(
      :iw_int_for_real,
      Enum.any?(corrupt, fn {path, how} -> match?({:taken, _}, how) and path in kept end)
    )

    iw_reach(:iw_past_nine, Enum.sort_by(dropped, &elem(&1, 0)) != dropped)
  end

  defp iw_reason({reason, _, _}), do: :"iw_#{reason}"
  defp iw_reason(reason), do: :"iw_#{reason}"

  # The stored leaves the changed program kept: those of the old spec's retained leaves
  # not dropped and under no dropped kind.
  defp iw_kept(old, _new, dropped) do
    paths = Enum.flat_map(dropped, &iw_each(elem(&1, 0), old))

    Enum.reject(iw_retained_leaves(old), fn leaf ->
      leaf.path in paths or Enum.any?(leaf.above, fn {k, _} -> k in paths end) or
        Enum.any?(paths, &String.starts_with?(leaf.path, &1 <> "."))
    end)
  end

  # A drop's paths, `b[*].k` each element's.
  defp iw_each(path, old) do
    [name | _] = String.split(path, "[")

    for(
      {^name, {:cells, n}, _q} <- old.tags,
      i <- 0..(n - 1),
      path =~ "[*]",
      do: String.replace(path, "[*]", "[#{i}]", global: false)
    ) ++ iw_whole(path =~ "[*]", path)
  end

  defp iw_whole(true, _path), do: []
  defp iw_whole(false, path), do: [path]

  defp iw_beside?({path, _reason}, leaf),
    do: String.starts_with?(path, elem(List.last(leaf.above), 0) <> ".") and path != leaf.path

  defp iw_added?(old, new, kept),
    do:
      Enum.any?(iw_leaves(new), fn leaf ->
        leaf.above != [] and Enum.any?(kept, &(&1.above == leaf.above)) and
          not Enum.any?(iw_leaves(old), &(&1.path == leaf.path))
      end)

  defp iw_rebased?(%{path: path, at: at}, s, started),
    do: String.ends_with?(path, ".acc") and iw_rebased_at(Enum.drop(at, -1), s, started)

  defp iw_rebased_at(at, s, started),
    do:
      Map.get(iw_get(s.env, at), "last", 0) != 0 and Map.get(iw_get(started.env, at), "last") == 0

  defp iw_reach(atom, true),
    do: Process.put(:iw_reach, MapSet.put(Process.get(:iw_reach, MapSet.new()), atom))

  defp iw_reach(_atom, false), do: :ok

  # An unchanged program's start scans as its warm restart does.
  defp iw_same(false, _at), do: :ok

  defp iw_same(true, {p, s, image}) do
    {started, []} = Runtime.instance(p, image)

    Enum.reduce(1..8, {started, Runtime.restart(p, s, :warm)}, fn _, {a, b} ->
      input = iw_input()
      {out_a, a} = Runtime.call(p, a, input, %Scan{now: a.now + 10, first: a.first})
      {out_b, b} = Runtime.call(p, b, input, %Scan{now: b.now + 10, first: b.first})
      assert out_a == out_b
      assert Runtime.retained(p, a) == Runtime.retained(p, b)
      {a, b}
    end)

    iw_reach(:iw_same_scans, true)
  end

  defp iw_mistake(nil), do: :ok

  defp iw_mistake(fun) do
    assert_raise ArgumentError, fun
    iw_reach(:iw_mistake, true)
  end

  # ---- the draws ------------------------------------------------------------------------

  @iw_kinds [
    :dint,
    :int,
    {:array, :int, 3},
    {:array, :int, 4},
    {:array, :dint, 3},
    :ctu,
    :ctu_int,
    :ton,
    :tof,
    :cell,
    {:cells, 2},
    {:cells, 3}
  ]

  # M6-8's review: the kinds of the 40 drawn toward a real and a long array of cells.
  @iw_toward [
    :real,
    :real,
    {:array, :real, 3},
    :dint,
    :ton,
    :cell,
    {:cells, 11},
    {:cells, 12},
    {:cells, 12}
  ]

  defp iw_kinds, do: @iw_kinds
  defp iw_toward, do: @iw_toward

  defp iw_spec(kinds) do
    %{
      presets: iw_presets(),
      tags: for(name <- ~w(a b c d e f), do: {name, pick(kinds), iw_qualifier()}),
      cell: [
        {"k", pick([:dint, :dint, :int]), iw_qualifier()},
        {"t", pick([:ton, :tof]), iw_qualifier()},
        {"z", pick([:dint, nil]), iw_qualifier()}
      ]
    }
  end

  defp iw_qualifier, do: pick([nil, :retain, :retain, :non_retain])

  defp iw_changed(spec, kinds) do
    case :rand.uniform(4) do
      1 ->
        spec

      _ ->
        %{
          presets: pick([spec.presets, spec.presets, iw_presets()]),
          tags: Enum.flat_map(spec.tags, &iw_tag_change(&1, kinds)),
          cell: Enum.map(spec.cell, &iw_member_change/1)
        }
    end
  end

  defp iw_presets, do: %{timer: pick([30, 40]), counter: pick([100, 60])}

  # Decision 378: one changed program in five runs no timer, every timer tag and `cell`'s
  # timer declared and run by no instruction, so no instruction gives a preset the image
  # holds; an unchanged one stays unchanged.
  defp iw_unrun(same, same), do: same
  defp iw_unrun(new, _old), do: iw_unrun_drawn(:rand.uniform(5), new)

  defp iw_unrun_drawn(1, new), do: %{new | presets: %{new.presets | timer: nil}}
  defp iw_unrun_drawn(_draw, new), do: new

  defp iw_tag_change({name, kind, q} = tag, kinds) do
    case :rand.uniform(10) do
      1 -> [{name <> "x", kind, q}]
      2 -> []
      3 -> [{name, pick(kinds), q}]
      4 -> [{name, kind, iw_qualifier()}]
      5 -> [{name, iw_resize(kind), q}]
      _ -> [tag]
    end
  end

  defp iw_resize({:array, type, 3}), do: {:array, type, 4}
  defp iw_resize({:array, type, 4}), do: {:array, type, 3}
  defp iw_resize({:cells, 2}), do: {:cells, 3}
  defp iw_resize({:cells, 3}), do: {:cells, 2}
  defp iw_resize({:cells, 11}), do: {:cells, 12}
  defp iw_resize({:cells, 12}), do: {:cells, 11}
  defp iw_resize(kind), do: kind

  defp iw_member_change({"k", kind, q}) do
    case :rand.uniform(6) do
      1 -> {"k", pick([:dint, :int, nil]), q}
      2 -> {"k", kind, iw_qualifier()}
      _ -> {"k", kind, q}
    end
  end

  defp iw_member_change({"t", kind, q}) do
    case :rand.uniform(6) do
      1 -> {"t", pick([:ton, :tof]), q}
      2 -> {"t", kind, iw_qualifier()}
      _ -> {"t", kind, q}
    end
  end

  # Since the review of M6-4, `z` is added or taken away two times in five as well, the
  # same one draw, so that a member a block's new version adds beside a kept one,
  # `iw_added`, is reached at fresh seeds, where 11 of 30 missed it.
  defp iw_member_change({"z", kind, q}) do
    case :rand.uniform(5) do
      1 -> {"z", pick([:dint, nil]), q}
      n when n in [2, 3] -> {"z", iw_toggled(kind), q}
      _ -> {"z", kind, q}
    end
  end

  defp iw_toggled(nil), do: :dint
  defp iw_toggled(:dint), do: nil

  defp iw_input, do: %{"eye" => pick([0, 1]), "run" => pick([0, 1, 1])}

  # One retained value made a misfit now and then: `{image, %{path => :misfit}}`, or
  # `{image, %{}}`.
  defp iw_corrupt(image, leaves) do
    case {:rand.uniform(4), leaves} do
      {1, [_ | _]} ->
        leaf = pick(leaves)
        {type, _value} = Map.fetch!(image.values, leaf.path)

        {%{image | values: Map.put(image.values, leaf.path, {type, iw_misfit(type)})},
         %{leaf.path => :misfit}}

      _ ->
        {image, %{}}
    end
  end

  # M6-8's review: where an array of eleven or more cells is retained, one member of an
  # element from 0 to 9 and the same member of one past it made misfits, so that the two
  # drops' order by value is not the text's; then up to three more values, a real's an
  # integer, which is kept, or one no real holds, a misfit, and every other a misfit.
  defp iw_corrupt_toward(image, leaves) do
    long =
      Enum.filter(leaves, fn leaf ->
        Enum.any?(leaf.above, &match?({_, {:array, "cell", [n]}} when n >= 11, &1))
      end)

    pair =
      case long do
        [] ->
          []

        _ ->
          leaf = pick(long)
          [name, rest] = String.split(leaf.path, ~r/\[\d+\]/, parts: 2)
          [i, j] = [pick(Enum.to_list(0..9)), pick(Enum.to_list(10..11))]

          for k <- [i, j],
              path = "#{name}[#{k}]#{rest}",
              Map.has_key?(image.values, path),
              do: path
      end

    others = Enum.take_random(leaves, :rand.uniform(4) - 1) |> Enum.map(& &1.path)

    image_corrupt =
      Enum.reduce(Enum.uniq(pair ++ others), {image, %{}}, fn path, {image, corrupt} ->
        {type, _value} = Map.fetch!(image.values, path)
        {value, how} = iw_toward_value(type)

        {%{image | values: Map.put(image.values, path, {type, value})},
         Map.put(corrupt, path, how)}
      end)

    # And, where a real scalar is retained, one of them always an integer, which is kept,
    # so that decision 311 is met at every seed rather than at most.
    case Enum.filter(leaves, &(&1.type == :real)) -- Enum.filter(leaves, &(&1.path in pair)) do
      [] ->
        image_corrupt

      reals ->
        {image, corrupt} = image_corrupt
        path = pick(reals).path

        {%{image | values: Map.put(image.values, path, {:real, 5})},
         Map.put(corrupt, path, {:taken, 5.0})}
    end
  end

  defp iw_toward_value(:real) do
    case :rand.uniform(4) do
      1 -> {7, {:taken, 7.0}}
      2 -> {-3, {:taken, -3.0}}
      3 -> {2 ** 200, :misfit}
      4 -> {1.0e39, :misfit}
    end
  end

  defp iw_toward_value({:array, :real, [n]}) do
    case :rand.uniform(2) do
      1 ->
        ints = Enum.map(1..n, fn _ -> :rand.uniform(9) end)
        {ints, {:taken, List.to_tuple(Enum.map(ints, &(&1 * 1.0)))}}

      2 ->
        {[1], :misfit}
    end
  end

  defp iw_toward_value(type), do: {iw_misfit(type), :misfit}

  defp iw_misfit(:bool), do: 2
  defp iw_misfit(:dint), do: 5_000_000_000
  defp iw_misfit(:int), do: 40_000
  defp iw_misfit({:array, _, _}), do: [1]
  defp iw_misfit(:real), do: 1.0e39

  # Now and then a host's mistake at one of the four doors.
  defp iw_mistakes(q, s, image) do
    junk = pick(@junk)

    case :rand.uniform(6) do
      1 -> fn -> Runtime.instance(q, junk) end
      2 -> fn -> Runtime.retained(junk, s) end
      3 -> fn -> Runtime.retained(q, junk) end
      4 -> fn -> Runtime.instance(q, %{image | values: Map.put(image.values, "a", {junk, 0})}) end
      _ -> nil
    end
  end

  defp iw_word(nil), do: ""
  defp iw_word(q), do: "#{q} "

  defp iw_cell_text(cell, presets) do
    decls =
      for {m, kind, q} <- cell, kind != nil, do: "var #{iw_word(q)}#{m} #{iw_type_word(kind)}"

    rungs =
      for {m, kind, _q} <- cell, kind != nil, rung <- iw_cell_rung(m, kind, presets), do: rung

    Enum.join(["function_block cell", "var_input go bool"] ++ decls ++ rungs, "\n")
  end

  defp iw_cell_rung(_m, kind, %{timer: nil}) when kind in [:ton, :tof], do: []

  defp iw_cell_rung(m, kind, presets) when kind in [:ton, :tof],
    do: ["xic go #{kind} #{m} #{presets.timer}"]

  defp iw_cell_rung(m, _kind, _presets), do: ["xic go add #{m} 1 #{m}"]

  defp iw_text(spec) do
    decls = for {name, kind, q} <- spec.tags, do: "var #{iw_word(q)}#{name} #{iw_type_word(kind)}"

    rungs =
      Enum.flat_map(spec.tags, fn {name, kind, _q} -> iw_rungs(name, kind, spec.presets) end)

    Enum.join(
      ["var_input eye bool", "var_input run bool", "var_output lamp bool"] ++
        decls ++ ["xic eye ote lamp"] ++ rungs,
      "\n"
    )
  end

  defp iw_type_word({:array, type, n}), do: "#{type}[#{n}]"
  defp iw_type_word({:cells, n}), do: "cell[#{n}]"
  defp iw_type_word(atom) when is_atom(atom), do: Atom.to_string(atom)

  defp iw_rungs(name, k, _p) when k in [:dint, :int, :real],
    do: ["xic eye add #{name} 1 #{name}"]

  defp iw_rungs(name, {:array, _, _}, _p), do: ["xic eye add #{name}[1] 1 #{name}[1]"]

  defp iw_rungs(name, k, p) when k in [:ctu, :ctu_int],
    do: ["xic eye ctu #{name} #{p.counter}"]

  defp iw_rungs(_name, k, %{timer: nil}) when k in [:ton, :tof], do: []
  defp iw_rungs(name, k, p) when k in [:ton, :tof], do: ["xic run #{k} #{name} #{p.timer}"]
  defp iw_rungs(name, :cell, _p), do: ["cal #{name} run"]
  defp iw_rungs(name, {:cells, _}, _p), do: ["cal #{name}[0] eye", "cal #{name}[1] run"]

  # ---- M6-8: a resource's restarts and its image through a changed configuration ---------

  # M6-8 (docs/organisation.md §4.13, decisions 271, 277, 305 and 313): 50 seeded
  # configurations of three instances, two of a program type `pp` and one of `qq` under an
  # event task whose `single` is a global `pp` writes, each declaration line of `pp`, of the
  # block `cell` it holds and of `qq` given a qualifier drawn, and each unlocated global's,
  # `tot`, `arr` and the trigger `trig`, beside two input points and an output point; each
  # walked 30 steps of cycles, warm and cold `restart/2`, and now and then its image taken by
  # `Logex.Runtime.retained/1` and laid by `Logex.Runtime.start/2` over a changed
  # configuration drawn from it (`tot` retyped or renamed, `arr` resized or taken out, a
  # qualifier drawn again, `m1` retyped, `m3` taken out or put back, `tot`'s stored value
  # now and then made a misfit), the walk going on over the changed one. Decision 271's
  # table's two rows of a restart are restated here from the draw alone, without
  # `Logex.Program` or `Logex.Image`: each leaf of each instance the nearest mark retains
  # kept warm, a timer's `last` the resource's `now` since decision 382 (its instance's own
  # until then), every other leaf and every leaf cold at its first value, each var_input
  # kept; each global retained kept warm and every other back at its initial value, the
  # input points kept and the output point 0; the clock kept, each instance's `now` the
  # resource's (decision 382) and `first` true; and a retained trigger's last sample the
  # one the resource took last, warm, every other 0 (decisions 305 and 313), told by whether
  # the event task runs in a cycle of 0 ms after it. The image's drops are restated from the
  # two configurations' draws, decision 277's order of judging, by name: a global
  # undeclared, retyped, resized, unretained or a misfit, an instance undeclared or retyped
  # to another program type, each kept value laid over the changed configuration's start,
  # a timer's `last` 0, and the trigger's sample kept with its global. Its reach: each row's
  # kinds of leaf and global, each trigger's case and each resource-level drop; the
  # lone instance's drops are M6-4's walk's (`iw_`), which this one does not repeat. Since
  # decision 349 `pp` holds a `tof`, `f`, on `t`'s qualifier, whose first scan after each
  # restart and start is restated by the plain rule; since decision 385 the warm restart
  # and the start themselves put it at rest where it was held on and not timing, and
  # `cell`'s own `f`, on `cell.t`'s qualifier, which `b`'s `cal` holds while `go` is 0
  # (`rr_tof_at_rest`, `rr_tof_member_at_rest`). Since decision 382 a warm restart counts
  # each kept timer from the resource's `now`, an instance whose last scan came before it
  # among them (`rr_rebased_later`).
  @rr_reach ~w(rr_kept_warm rr_reset_warm rr_reset_cold rr_member_out rr_rebased
               rr_input_kept rr_clock_kept rr_global_kept rr_global_reset rr_output_reset
               rr_sample_kept rr_rise_fires rr_image_kept rr_image_global rr_image_trigger
               rr_undeclared_global rr_retyped_global rr_resized_global rr_unretained_global
               rr_misfit_global rr_retyped_instance rr_undeclared_instance
               rr_member_unretained rr_member_retyped rr_member_misfit rr_tof_at_rest
               rr_tof_member_at_rest rr_rebased_later)a

  test "a resource's warm and cold restarts keep what decision 271's table says, and its " <>
         "image meets a changed configuration by decision 277" do
    :rand.seed(:exsss, {2026, 10, 2708})

    for _ <- 1..50 do
      spec = rr_spec()
      config = rr_config(spec)
      rr_walk(%{spec: spec, config: config, rt: Runtime.start(config), sample: 0}, 30)
    end

    assert Process.get(:rr_reach, MapSet.new()) == MapSet.new(@rr_reach)
  end

  defp rr_walk(w, 0), do: w
  defp rr_walk(w, n), do: rr_walk(rr_step(rr_op(), w), n - 1)

  # A cycle, the trigger's sample the value `trig` holds as it begins (decision 51).
  defp rr_step({:cycle, elapsed, inputs}, w) do
    sample = Runtime.get!(w.rt, "trig")
    {rt, _outputs, _events} = Runtime.cycle(w.rt, elapsed, inputs)
    %{w | rt: rt, sample: sample}
  end

  defp rr_step({:restart, mode}, w) do
    rt = Runtime.restart(w.rt, mode)
    fresh = Runtime.start(w.config)

    for {name, type} <- w.spec.insts do
      before = w.rt.instances[name]
      first = rr_first(type)
      assert fresh.instances[name].env == first
      base = Map.merge(first, Map.take(before.env, ["go"]))
      expected = rr_restarted(mode, rr_leaves(type, w.spec), {base, before.env, w.rt.now})
      rr_rest_reach(rr_restart_leaves(mode, rr_leaves(type, w.spec)), before)
      restarted = rt.instances[name]
      assert restarted.env == expected, inspect({mode, name, w.spec})
      assert {restarted.first, restarted.now} == {true, w.rt.now}
    end

    for {g, _type} <- rr_types(w.spec) do
      assert Runtime.get!(rt, g) ==
               rr_global(
                 mode,
                 rr_quals(w.spec)[g],
                 {Runtime.get!(w.rt, g), rr_initial(g, w.spec)}
               )
    end

    assert Enum.map(~w(eye eye2 lamp1), &Runtime.get!(rt, &1)) ==
             [Runtime.get!(w.rt, "eye"), Runtime.get!(w.rt, "eye2"), 0]

    assert rt.now == w.rt.now
    sample = rr_sample(mode, rr_quals(w.spec)["trig"], w.sample)
    rr_fires!(rt, sample, mode)
    rr_tof_first!(rt)
    rr_restart_reach(mode, w, {rt, fresh})
    %{w | rt: rt, sample: sample}
  end

  defp rr_step(:image, w) do
    {image, misfit} = rr_corrupt(Runtime.retained(w.rt), w.spec)
    spec = rr_changed(w.spec)
    config = rr_config(spec)
    {rt, dropped} = Runtime.start(config, image)
    expected_dropped = rr_dropped(w.spec, spec, misfit)
    assert dropped == expected_dropped, inspect({w.spec, spec, misfit})
    assert image.triggers == rr_triggers(rr_quals(w.spec)["trig"], w.sample)
    fresh = Runtime.start(config)

    for {name, type} <- spec.insts do
      kept = rr_instance_kept?(name, type, w.spec, expected_dropped)
      before = w.rt.instances[name]
      first = rr_first(type)
      assert fresh.instances[name].env == first

      leaves = rr_kept_leaves(name, type, {w.spec, spec}, misfit)
      expected = rr_started(kept, leaves, {first, before})
      rr_rest_reach(rr_start_leaves(kept, leaves), before)

      assert rt.instances[name].env == expected, inspect({name, w.spec, spec})
      assert {rt.instances[name].first, rt.instances[name].now} == {true, 0}
      rr_reach(:rr_image_kept, kept and expected != fresh.instances[name].env)
    end

    for {g, _type} <- rr_types(spec) do
      kept = rr_global_kept?(g, w.spec, expected_dropped)
      assert Runtime.get!(rt, g) == rr_image_global(kept, {w.rt, g}, rr_initial(g, spec))
      rr_reach(:rr_image_global, kept and Runtime.get!(rt, g) != rr_initial(g, spec))
    end

    sample = rr_image_sample(rr_global_kept?("trig", w.spec, expected_dropped), w.sample)
    rr_fires!(rt, sample, :image)
    rr_tof_first!(rt)
    rr_reach(:rr_image_trigger, sample == 1)
    rr_drop_reach(expected_dropped)
    %{w | spec: spec, config: config, rt: rt, sample: sample}
  end

  # Decision 271's restart rows, restated: each leaf at its first value, the var_inputs
  # kept, and at a warm restart each leaf the nearest mark retains as it was, a timer's
  # `last` the resource's `now` (decision 382), a `tof` held on at rest (decision 385).
  defp rr_restarted(:cold, _leaves, {base, _env, _now}), do: base

  defp rr_restarted(:warm, leaves, {base, env, now}),
    do: Enum.reduce(leaves, base, &rr_kept_leaf(&1, &2, {env, now}))

  defp rr_restart_leaves(:warm, leaves), do: leaves
  defp rr_restart_leaves(:cold, _leaves), do: []

  defp rr_start_leaves(true, leaves), do: leaves
  defp rr_start_leaves(false, _leaves), do: []

  defp rr_kept_leaf({path, true, kind}, env, {before, now}),
    do: rw_put(env, path, rw_rebased(kind, rw_get(before, path), now))

  defp rr_kept_leaf({_path, false, _kind}, env, _before), do: env

  # Decision 277, restated: an instance the image keeps starts with each leaf it keeps as
  # it was, a timer's `last` the start's `now`, 0; every other at its first value. Since
  # M6-8's review a leaf it keeps is one the stored program and the changed one both
  # retain, of the same type, its value fitting, under no kind dropped (`rr_members/4`).
  defp rr_started(false, _leaves, {fresh, _before}), do: fresh

  defp rr_started(true, leaves, {fresh, before}),
    do: Enum.reduce(leaves, fresh, &rr_kept_leaf(&1, &2, {before.env, 0}))

  defp rr_global(:warm, :retain, {value, _initial}), do: value
  defp rr_global(_mode, _qualifier, {_value, initial}), do: initial

  defp rr_image_global(true, {rt, g}, _initial), do: Runtime.get!(rt, g)
  defp rr_image_global(false, _was, initial), do: initial

  # Decisions 305 and 313: a retained trigger's last sample kept warm, every other 0.
  defp rr_sample(:warm, :retain, sample), do: sample
  defp rr_sample(_mode, _qualifier, _sample), do: 0

  defp rr_image_sample(true, sample), do: sample
  defp rr_image_sample(false, _sample), do: 0

  defp rr_triggers(:retain, sample), do: %{"trig" => sample}
  defp rr_triggers(_qualifier, _sample), do: %{}

  # The event task runs in the cycle after a restart or a start exactly where its trigger
  # is 1 and its last sample 0, a rising edge.
  defp rr_fires!(rt, sample, mode) do
    {_rt, _outputs, events} = Runtime.cycle(rt, 0, %{})
    trig = Runtime.get!(rt, "trig")
    ran = Enum.any?(events, &match?({:ran, "e", _, _}, &1))
    assert ran == (trig == 1 and sample == 0), inspect({mode, trig, sample})
    rr_reach(:rr_sample_kept, mode == :warm and trig == 1 and sample == 1)
    rr_reach(:rr_rise_fires, mode == :warm and ran and trig == 1)
  end

  # Decision 349: the first scan of each `pp` after a restart or a start, in a cycle of 0 ms
  # beside the walk, runs its `tof` `f` as the plain rule, `tof_off/2`, restates it where
  # its rung is false, and held on where it is true; since decision 385 the restart or the
  # start has put a kept one held on at rest already, which `rr_restarted/3` and
  # `rr_started/3` restate (`rr_rest_reach/3`).
  defp rr_tof_first!(rt) do
    {later, _outputs, events} = Runtime.cycle(rt, 0, %{})

    for {:ran, "fast", name, now} <- events,
        %Instance{type: "pp", first: true, env: %{"f" => f}} <- [rt.instances[name]] do
      go = later.instances[name].env["go"]
      assert later.instances[name].env["f"] == rr_tof_run(go, f, now), inspect({name, f})
    end
  end

  # Decision 385's reach: a kept `tof` held on and not timing before a warm restart or a
  # start, `f` and `b.f`.
  defp rr_rest_reach(leaves, before) do
    for {path, true, :tof} <- leaves,
        Map.take(rw_get(before.env, path), ["en", "tt"]) == %{"en" => 1, "tt" => 0} do
      rr_reach(:rr_tof_at_rest, path == ["f"])
      rr_reach(:rr_tof_member_at_rest, path == ["b", "f"])
    end
  end

  defp rr_tof_run(0, f, now), do: tof_off(f, now)

  defp rr_tof_run(1, f, now),
    do: %{f | "acc" => 0, "dn" => 1, "tt" => 0, "en" => 1, "last" => now}

  # M6-8's review: an instance's first env restated from its program's text, each tag at
  # its type's zero, a timer's and a counter's preset the number on the instruction that
  # runs it, `last` 0, no var_external held (decision 49).
  defp rr_first("qq"), do: %{"n" => 0}

  defp rr_first("pp"),
    do: %{
      "go" => 0,
      "lamp" => 0,
      "c" => %{"cu" => 0, "cv" => 0, "ov" => 0, "pv" => 1000, "q" => 0, "r" => 0},
      "t" => rr_ton(),
      "f" => rr_ton(),
      "a" => {0, 0, 0},
      "k" => 0,
      "b" => %{"go" => 0, "k" => 0, "q" => 0, "t" => rr_ton(), "f" => rr_ton()},
      "q2" => 0
    }

  defp rr_ton, do: %{"acc" => 0, "dn" => 0, "en" => 0, "last" => 0, "pre" => 30, "tt" => 0}

  # M6-8's review (decision 277 inside a resource's instance): the nodes of a program type,
  # each an instance whose kind is judged first or a value, its type, and the leaves of
  # `rr_leaves/2` under it.
  defp rr_nodes("qq", _spec), do: [{["n"], :value, :dint}]

  defp rr_nodes("pp", spec),
    do: [
      {["a"], :value, :int3},
      {["b"], :kind, "cell"},
      {["b", "f"], :kind, "tof"},
      {["b", "go"], :value, :bool},
      {["b", "k"], :value, :dint},
      {["b", "q"], :value, :bool},
      {["b", "t"], :kind, "ton"},
      {["c"], :kind, "ctu"},
      {["f"], :kind, "tof"},
      {["k"], :value, String.to_atom(spec.ktype)},
      {["lamp"], :value, :bool},
      {["q2"], :value, :bool},
      {["t"], :kind, "ton"}
    ]

  # Whether the nearest mark retains anything at or under a node.
  defp rr_held?(path, type, spec),
    do:
      Enum.any?(rr_leaves(type, spec), fn {leaf, kept, _kind} ->
        kept and List.starts_with?(leaf, path)
      end)

  # An instance kept by the image (`rr_instance_kept?/4`): its nodes judged in path order,
  # a kind the stored program retains anything under dropped `:unretained` where the
  # changed one retains nothing under it, everything under it silent; each value it
  # retained judged declared of exactly its type, retained, fitting. `{drops, kept}`, each
  # drop by the instance's path, `kept` the leaves laid back.
  defp rr_members(name, type, {old, new}, misfit) do
    Enum.reduce(rr_nodes(type, old), {[], []}, fn node, acc ->
      rr_node(rr_under_dropped?(node, acc), node, {name, type, old, new, misfit}, acc)
    end)
  end

  defp rr_under_dropped?({path, _, _}, {drops, _kept}),
    do: Enum.any?(drops, fn {dropped, _} -> List.starts_with?(path, dropped) end)

  defp rr_node(true, _node, _at, acc), do: acc

  defp rr_node(false, {path, :kind, _kind}, {_name, type, old, new, _misfit}, acc),
    do: rr_kind(rr_held?(path, type, old), rr_held?(path, type, new), path, acc)

  defp rr_node(false, {path, :value, was}, {name, type, old, new, misfit}, acc) do
    now = rr_node_type(type, new, path)

    rr_value(
      {rr_flag_at(type, old, path), rr_flag_at(type, new, path)},
      {was, now},
      {path, misfit == {name, path}},
      acc
    )
  end

  defp rr_kind(true, false, path, {drops, kept}), do: {[{path, :unretained} | drops], kept}
  defp rr_kind(true, true, path, {drops, kept}), do: {drops, rr_kept_under(path, kept)}
  defp rr_kind(false, _now, _path, acc), do: acc

  # A kind kept keeps every leaf the walk lays whole under it, a timer's map or a counter's.
  defp rr_kept_under(path, kept) when path in [["c"], ["t"], ["f"], ["b", "t"], ["b", "f"]],
    do: [path | kept]

  defp rr_kept_under(_path, kept), do: kept

  defp rr_value({false, _now}, _types, _path, acc), do: acc

  defp rr_value({true, _now}, {was, now}, {path, _misfit}, {drops, kept}) when was != now,
    do: {[{path, {:retyped, was, now}} | drops], kept}

  defp rr_value({true, false}, _types, {path, _misfit}, {drops, kept}),
    do: {[{path, :unretained} | drops], kept}

  defp rr_value({true, true}, _types, {path, true}, {drops, kept}),
    do: {[{path, :misfit} | drops], kept}

  defp rr_value({true, true}, _types, {path, false}, {drops, kept}), do: {drops, [path | kept]}

  defp rr_node_type(type, spec, path),
    do: elem(List.keyfind(rr_nodes(type, spec), path, 0), 2)

  defp rr_flag_at(type, spec, path) do
    {^path, kept, _kind} = List.keyfind(rr_leaves(type, spec), path, 0)
    kept
  end

  # The leaves an instance the image keeps lays back, as `rr_leaves/2` gives them, the rest
  # not kept.
  defp rr_kept_leaves(name, type, {old, new}, misfit) do
    {_drops, kept} = rr_members(name, type, {old, new}, misfit)
    for {path, _flag, kind} <- rr_leaves(type, new), do: {path, path in kept, kind}
  end

  defp rr_member_drops(name, type, {old, new}, misfit) do
    {drops, _kept} = rr_members(name, type, {old, new}, misfit)
    for {path, reason} <- drops, do: {Enum.join([name | path], "."), reason}
  end

  # Each leaf of a program type, its path, whether the nearest mark retains it, and whether
  # it is a timer (decision 270).
  defp rr_leaves("qq", spec), do: [{["n"], rw_flag(spec.qq["n"], false), :value}]

  defp rr_leaves("pp", spec) do
    q = spec.pp

    own =
      for {name, kind} <- [
            {"lamp", :value},
            {"c", :value},
            {"t", :timer},
            {"a", :value},
            {"k", :value},
            {"q2", :value}
          ],
          do: {[name], rw_flag(q[name], false), kind}

    # Decision 349's `tof`, `f`, on `t`'s line's qualifier, so that its draw is no draw more,
    # and decision 385's `b.f` on `cell.t`'s.
    own ++
      [{["f"], rw_flag(q["t"], false), :tof}] ++
      for {m, kind} <- [{"go", :value}, {"q", :value}, {"k", :value}, {"t", :timer}, {"f", :tof}],
          do: {["b", m], rw_flag(q[rw_line(m)], rw_flag(q["b"], false)), kind}
  end

  defp rr_retains?(type, spec), do: Enum.any?(rr_leaves(type, spec), &match?({_, true, _}, &1))

  # The globals by name, each to its type and its qualifier.
  defp rr_types(spec) do
    {tot, type} = spec.tot

    Map.merge(
      %{tot => {:scalar, String.to_atom(type)}, "trig" => {:scalar, :bool}},
      rr_arr_type(spec.arr)
    )
  end

  defp rr_arr_type(nil), do: %{}
  defp rr_arr_type(n), do: %{"arr" => {:array, n}}

  defp rr_quals(spec),
    do: %{elem(spec.tot, 0) => spec.gq["tot"], "trig" => spec.gq["trig"], "arr" => spec.gq["arr"]}

  defp rr_initial("trig", spec), do: spec.inits["trig"]
  defp rr_initial("arr", spec), do: List.duplicate(0, spec.arr)
  defp rr_initial(_tot, spec), do: spec.inits["tot"]

  # Decision 277's drops, restated from the two draws: each global the image holds, a
  # retained one, judged declared, of exactly its type, retained and fitting; each instance
  # it holds, one whose program retains anything, judged declared and of the same program
  # type; by name, in order.
  defp rr_dropped(old, new, misfit) do
    types = rr_types(new)
    quals = rr_quals(new)

    globals =
      for {g, type} <- rr_types(old),
          rr_quals(old)[g] == :retain,
          reason = rr_judged(types[g], type, quals[g], misfit == g),
          reason != :kept,
          do: {g, reason}

    instances =
      for {name, type} <- old.insts,
          rr_retains?(type, old),
          reason = rr_instance_judged(List.keyfind(new.insts, name, 0), type),
          reason != :kept,
          do: {name, reason}

    members =
      for {name, type} <- old.insts,
          rr_retains?(type, old),
          List.keyfind(new.insts, name, 0) == {name, type},
          drop <- rr_member_drops(name, type, {old, new}, misfit),
          do: drop

    Enum.sort(globals ++ instances ++ members)
  end

  defp rr_judged(nil, _was, _qualifier, _misfit), do: :undeclared
  defp rr_judged({:scalar, now}, {:scalar, was}, _q, _m) when now != was, do: {:retyped, was, now}
  defp rr_judged({:array, n}, {:array, m}, _q, _m) when n != m, do: {:resized, [m], [n]}
  defp rr_judged(_now, _was, qualifier, _misfit) when qualifier != :retain, do: :unretained
  defp rr_judged(_now, _was, _qualifier, true), do: :misfit
  defp rr_judged(_now, _was, _qualifier, _misfit), do: :kept

  defp rr_instance_judged(nil, _was), do: :undeclared
  defp rr_instance_judged({_name, now}, was) when now != was, do: {:retyped, was, now}
  defp rr_instance_judged(_instance, _was), do: :kept

  defp rr_instance_kept?(name, type, old, dropped),
    do:
      List.keyfind(old.insts, name, 0) == {name, type} and rr_retains?(type, old) and
        not List.keymember?(dropped, name, 0)

  defp rr_global_kept?(g, old, dropped),
    do:
      Map.has_key?(rr_types(old), g) and rr_quals(old)[g] == :retain and
        not List.keymember?(dropped, g, 0)

  defp rr_restart_reach(mode, w, {rt, fresh}) do
    moved =
      for {name, type} <- w.spec.insts,
          {path, kept, kind} <- rr_leaves(type, w.spec),
          before = w.rt.instances[name],
          rw_get(before.env, path) != rw_get(fresh.instances[name].env, path),
          do: {name, path, kept, kind, before}

    rr_reach(:rr_kept_warm, mode == :warm and Enum.any?(moved, &match?({_, _, true, _, _}, &1)))
    rr_reach(:rr_reset_warm, mode == :warm and Enum.any?(moved, &match?({_, _, false, _, _}, &1)))
    rr_reach(:rr_reset_cold, mode == :cold and moved != [])

    rr_reach(
      :rr_member_out,
      mode == :warm and w.spec.pp["b"] == :retain and
        Enum.any?(moved, &match?({_, ["b", _], false, _, _}, &1))
    )

    rr_reach(
      :rr_rebased,
      mode == :warm and
        Enum.any?(moved, fn {_, path, kept, kind, before} ->
          kept and kind in [:timer, :tof] and rw_get(before.env, path)["last"] != w.rt.now
        end)
    )

    # Decision 382: a kept timer of an instance whose last scan came before the restart's
    # `now`, counted from the restart.
    rr_reach(
      :rr_rebased_later,
      mode == :warm and
        Enum.any?(moved, fn {_, _path, kept, kind, before} ->
          kept and kind in [:timer, :tof] and before.now < w.rt.now
        end)
    )

    rr_reach(:rr_input_kept, Runtime.get!(w.rt, "eye") == 1 or Runtime.get!(w.rt, "eye2") == 1)
    rr_reach(:rr_clock_kept, rt.now > 0)
    rr_reach(:rr_output_reset, Runtime.get!(w.rt, "lamp1") == 1)
    quals = rr_quals(w.spec)

    for {g, _type} <- rr_types(w.spec), Runtime.get!(w.rt, g) != rr_initial(g, w.spec) do
      rr_reach(:rr_global_kept, mode == :warm and quals[g] == :retain)
      rr_reach(:rr_global_reset, mode == :warm and quals[g] != :retain)
    end
  end

  defp rr_drop_reach(dropped) do
    for {name, reason} <- dropped, do: rr_reach(rr_drop_atom(name, reason), true)
  end

  defp rr_drop_atom(name, reason)
       when binary_part(name, 0, 2) in ["m1", "m2", "m3"] and
              byte_size(name) > 2,
       do: rr_member_atom(reason)

  defp rr_drop_atom(name, :undeclared) when name in ~w(m1 m2 m3), do: :rr_undeclared_instance
  defp rr_drop_atom(_name, :undeclared), do: :rr_undeclared_global
  defp rr_drop_atom(_name, {:retyped, was, _now}) when is_binary(was), do: :rr_retyped_instance
  defp rr_drop_atom(_name, {:retyped, _was, _now}), do: :rr_retyped_global
  defp rr_drop_atom(_name, {:resized, _from, _to}), do: :rr_resized_global
  defp rr_drop_atom(_name, :unretained), do: :rr_unretained_global
  defp rr_drop_atom(_name, :misfit), do: :rr_misfit_global

  defp rr_member_atom(:unretained), do: :rr_member_unretained
  defp rr_member_atom({:retyped, _was, _now}), do: :rr_member_retyped
  defp rr_member_atom(:misfit), do: :rr_member_misfit

  defp rr_reach(atom, true), do: reached(:rr_reach, atom)
  defp rr_reach(_atom, false), do: :ok

  # The configuration and its program types, written from the draw.
  defp rr_config(spec) do
    {:ok, cell} = Logex.compile(rr_cell(spec.pp), name: "cell")
    {:ok, pp} = Logex.compile(rr_pp(spec), name: "pp", types: [cell])
    {:ok, qq} = Logex.compile(rr_qq(spec), name: "qq")
    {:ok, config} = Logex.Configuration.compile("plant", rr_text(spec), %{"pp" => pp, "qq" => qq})
    config
  end

  defp rr_word(nil), do: ""
  defp rr_word(qualifier), do: "#{qualifier} "

  defp rr_cell(q),
    do:
      "function_block cell\nvar_input #{rr_word(q["cell.go"])}go bool\n" <>
        "var_output #{rr_word(q["cell.q"])}q bool\nvar #{rr_word(q["cell.k"])}k dint\n" <>
        "var #{rr_word(q["cell.t"])}t ton\nvar #{rr_word(q["cell.t"])}f tof\n" <>
        "xic go ton t 30\nxic t.dn ote q\nxic go add k 1 k\nxic go tof f 30"

  defp rr_pp(spec) do
    {tot, type} = spec.tot
    q = spec.pp

    Enum.join(
      ["var_input go bool", "var_external #{tot} #{type}", "var_external trig bool"] ++
        rr_arr_external(spec.arr) ++
        [
          "var_output #{rr_word(q["lamp"])}lamp bool",
          "var #{rr_word(q["c"])}c ctu",
          "var #{rr_word(q["t"])}t ton",
          "var #{rr_word(q["t"])}f tof",
          "var #{rr_word(q["a"])}a int[3]",
          "var #{rr_word(q["k"])}k #{spec.ktype}",
          "var #{rr_word(q["b"])}b cell",
          "var #{rr_word(q["q2"])}q2 bool",
          "xic go ctu c 1000",
          "xic go ton t 30",
          "xic go tof f 30",
          "xic go add k 1 k",
          "xic go add a[1] 1 a[1]",
          "xic go add #{tot} 1 #{tot}",
          "xic go ote trig",
          "xic t.dn ote lamp",
          "xic go cal b go q2"
        ] ++ rr_arr_rung(spec.arr),
      "\n"
    )
  end

  defp rr_arr_external(nil), do: []
  defp rr_arr_external(n), do: ["var_external arr int[#{n}]"]

  defp rr_arr_rung(nil), do: []
  defp rr_arr_rung(_n), do: ["xic go add arr[0] 1 arr[0]"]

  defp rr_qq(spec) do
    {tot, type} = spec.tot

    "var_external #{tot} #{type}\nvar #{rr_word(spec.qq["n"])}n dint\nadd n 1 n\n" <>
      "add #{tot} 10 #{tot}"
  end

  defp rr_text(spec) do
    {tot, type} = spec.tot

    Enum.join(
      [
        "task fast interval 10 priority 1",
        "task e single trig priority 0",
        "var_global eye bool at sim.i.0",
        "var_global eye2 bool at sim.i.1",
        "var_global lamp1 bool at sim.q.0",
        "var_global #{rr_word(spec.gq["tot"])}#{tot} #{type} #{spec.inits["tot"]}",
        "var_global #{rr_word(spec.gq["trig"])}trig bool #{spec.inits["trig"]}"
      ] ++ rr_arr_global(spec) ++ Enum.map(spec.insts, &rr_instance/1),
      "\n"
    ) <> "\n"
  end

  defp rr_arr_global(%{arr: nil}), do: []
  defp rr_arr_global(spec), do: ["var_global #{rr_word(spec.gq["arr"])}arr int[#{spec.arr}]"]

  defp rr_instance({"m1", "pp"}), do: "program m1 pp with fast\n  m1.go eye\n  m1.lamp lamp1"
  defp rr_instance({"m3", "pp"}), do: "program m3 pp with fast\n  m3.go eye2"
  defp rr_instance({name, "qq"}), do: "program #{name} qq with e"

  # The draws: a step, a configuration, a changed one and a misfit.
  defp rr_op do
    case :rand.uniform(10) do
      n when n <= 6 ->
        {:cycle, pick([0, 5, 10, 10, 20, 40]),
         %{"eye" => pick([0, 1, 1]), "eye2" => pick([0, 1, 1])}}

      n when n <= 8 ->
        {:restart, :warm}

      9 ->
        {:restart, :cold}

      10 ->
        :image
    end
  end

  defp rr_spec do
    %{
      gq: Map.new(~w(tot arr trig), &{&1, rr_qualifier()}),
      pp: Map.new(~w(lamp c t a k b q2 cell.go cell.q cell.k cell.t), &{&1, rr_qualifier()}),
      qq: %{"n" => rr_qualifier()},
      tot: {"tot", "dint"},
      ktype: "dint",
      arr: 2,
      inits: %{"tot" => pick([0, 5]), "trig" => pick([0, 0, 1])},
      insts: [{"m1", "pp"}, {"m2", "qq"}, {"m3", "pp"}]
    }
  end

  defp rr_qualifier, do: pick([nil, :retain, :non_retain, :retain])

  defp rr_changed(spec) do
    %{
      spec
      | tot: rr_tot(pick([:none, :none, :lint, :renamed]), spec.tot),
        arr: rr_arr(pick([:none, :none, :resized, :gone]), spec.arr),
        gq: Map.new(spec.gq, fn {g, q} -> {g, pick([q, q, rr_qualifier()])} end),
        insts: rr_insts(pick([:none, :m1, :m3]), spec.insts),
        # M6-8's review: a program type's own qualifiers drawn again now and then, and its
        # `k` retyped, so that a resource's instance drops a member by decision 277 too.
        pp: Map.new(spec.pp, fn {m, q} -> {m, pick([q, q, q, rr_qualifier()])} end),
        qq: Map.new(spec.qq, fn {m, q} -> {m, pick([q, q, q, rr_qualifier()])} end),
        ktype: pick([spec.ktype, spec.ktype, spec.ktype, rr_other_k(spec.ktype)])
    }
  end

  defp rr_other_k("dint"), do: "int"
  defp rr_other_k("int"), do: "dint"

  defp rr_tot(:none, tot), do: tot
  defp rr_tot(:lint, {name, "dint"}), do: {name, "lint"}
  defp rr_tot(:lint, {name, "lint"}), do: {name, "dint"}
  defp rr_tot(:renamed, {"tot", type}), do: {"tot2", type}
  defp rr_tot(:renamed, {"tot2", type}), do: {"tot", type}

  defp rr_arr(:none, arr), do: arr
  defp rr_arr(:gone, _arr), do: nil
  defp rr_arr(:resized, 2), do: 3
  defp rr_arr(:resized, _arr), do: 2

  defp rr_insts(:none, insts), do: insts

  defp rr_insts(:m1, insts),
    do: List.keyreplace(insts, "m1", 0, {"m1", rr_other(List.keyfind(insts, "m1", 0))})

  defp rr_insts(:m3, insts) do
    case List.keymember?(insts, "m3", 0) do
      true -> List.keydelete(insts, "m3", 0)
      false -> insts ++ [{"m3", "pp"}]
    end
  end

  defp rr_other({_name, "pp"}), do: "qq"
  defp rr_other({_name, "qq"}), do: "pp"

  # One image in four with `tot`'s stored value made one no lint holds, and since M6-8's
  # review one in four of the rest with `m1`'s `k` made one, `{"m1", ["k"]}`.
  defp rr_corrupt(image, spec) do
    {tot, _type} = spec.tot

    case {:rand.uniform(4), image.globals[tot], image.instances["m1"]} do
      {1, {type, _value}, _m1} ->
        {%{image | globals: Map.put(image.globals, tot, {type, 2 ** 70})}, tot}

      {2, _tot, %{values: %{"k" => {type, _value}}}} ->
        {put_in(image.instances["m1"].values["k"], {type, 2 ** 70}), {"m1", ["k"]}}

      _ ->
        {image, nil}
    end
  end

  # ---- M6-8's review: an edit's retain report over arrays of two dimensions -------------

  # M6-8's review (decisions 278, 302, 310, 329 and 330): neither edit walk drew an array
  # of two dimensions whose `retain` an edit moves, so that a report's value as a list of
  # rows, `[[2, 0, 0], [0, 0, 2]]`, was held by unit tests alone. 120 seeded pairs of
  # versions of one program, `g` an int array of two dimensions, `h dint[3]`, `n dint`
  # and `gs` a 2-D array of `cell`s, the block `cell`'s `go`, `k` and `t` members, every
  # line's qualifier drawn in each version
  # and the shapes kept, so that the edit is accepted; the original scanned at random,
  # then accepted, tested and untested. Each retain entry of the test's report, of its
  # forecast and of the untest's is restated from the two versions' qualifiers alone, by
  # decision 270's nearest mark: `g`, `h` and `n` by their own lines, each member of `gs`
  # by its own line where it has a qualifier and by `gs`'s otherwise, `gs` whole where its
  # every member changes alike and otherwise `gs[*].<member>`; its value read from the
  # state the step left as the image keeps it, an array a list of its rows, every element
  # its members, a timer's map without its `last` (decision 329), `gs[*].k` a list of the
  # rows of each element's `k`. Its reach: a 2-D array whole, a 2-D array of blocks whole
  # and by member, each kind.
  @rq_reach ~w(rq_array_rows rq_block_whole rq_member_rows rq_added rq_removed)a

  test "an edit that moves retain on arrays of two dimensions reports each path's value " <>
         "as the image keeps it, a list of its rows" do
    :rand.seed(:exsss, {2026, 10, 3300})

    for _ <- 1..120 do
      shape = %{g: pick([[2, 3], [3, 2], [2, 2]]), gs: pick([[2, 2], [2, 3], [3, 2]])}
      {from, to} = {rq_version(), rq_version()}
      {p, q} = {rq_compile(shape, from), rq_compile(shape, to)}
      s = rq_scans(p, Runtime.instance(p), :rand.uniform(10))
      {:ok, edit, forecast} = Edit.accept(p, q, s)
      {edit, tested, report} = Edit.test(edit, s)
      expected = rq_expected(from, to, tested.env)
      assert rq_retains(report) == expected, inspect({shape, from, to})
      assert rq_retains(forecast) == expected
      {_edit, untested, back} = Edit.untest(edit, tested)
      assert rq_retains(back) == rq_expected(to, from, untested.env)
      rq_reached(expected)
    end

    assert Process.get(:rq_reach, MapSet.new()) == MapSet.new(@rq_reach)
  end

  defp rq_version,
    do: Map.new(~w(g h n gs go k t), &{&1, pick([nil, :retain, :non_retain, :retain])})

  defp rq_compile(shape, v) do
    {:ok, cell} =
      Logex.compile(
        "function_block cell\nvar_input #{rr_word(v["go"])}go bool\n" <>
          "var #{rr_word(v["k"])}k dint\nvar #{rr_word(v["t"])}t ton\n" <>
          "xic go ton t 30\nxic go add k 1 k",
        name: "cell"
      )

    {:ok, program} =
      Logex.compile(
        Enum.join(
          [
            "var_input on bool",
            "var #{rr_word(v["g"])}g int[#{Enum.join(shape.g, ",")}]",
            "var #{rr_word(v["h"])}h dint[3]",
            "var #{rr_word(v["n"])}n dint",
            "var #{rr_word(v["gs"])}gs cell[#{Enum.join(shape.gs, ",")}]",
            "xic on add g[1,1] 1 g[1,1]",
            "xic on add g[0,1] 2 g[0,1]",
            "xic on add h[2] 1 h[2]",
            "xic on add n 3 n",
            "cal gs[0,0] on",
            "xic on cal gs[1,1] on",
            "cal gs[1,0] on"
          ],
          "\n"
        ),
        name: "rq",
        types: [cell]
      )

    program
  end

  defp rq_scans(_program, state, 0), do: state

  defp rq_scans(program, state, n) do
    state = Runtime.put_inputs(program, state, %{"on" => pick([0, 1, 1])})
    {_outputs, state} = Runtime.scan(program, state, pick([0, 10, 20, 40]))
    rq_scans(program, state, n - 1)
  end

  defp rq_retains(report),
    do: for({kind, _, _} = entry <- report, kind in [:retain_added, :retain_removed], do: entry)

  # The nearest mark (decision 270): a line's own `retain` or `non_retain`, and a member
  # with none its instance's.
  defp rq_kept(nil, held), do: held
  defp rq_kept(qualifier, _held), do: qualifier == :retain

  defp rq_leaves(v) do
    gs = rq_kept(v["gs"], false)

    %{
      "g" => rq_kept(v["g"], false),
      "h" => rq_kept(v["h"], false),
      "n" => rq_kept(v["n"], false),
      "go" => rq_kept(v["go"], gs),
      "k" => rq_kept(v["k"], gs),
      "t" => rq_kept(v["t"], gs)
    }
  end

  defp rq_expected(from, to, env) do
    {was, now} = {rq_leaves(from), rq_leaves(to)}
    changed = for {leaf, kept} <- now, was[leaf] != kept, into: %{}, do: {leaf, rq_kind(kept)}

    tops =
      for name <- ~w(g h n),
          Map.has_key?(changed, name),
          do: {changed[name], name, rq_image(env[name])}

    members = Map.take(changed, ~w(go k t))
    Enum.sort(tops ++ rq_block(Map.values(members) |> Enum.uniq(), members, env["gs"]))
  end

  defp rq_kind(true), do: :retain_added
  defp rq_kind(false), do: :retain_removed

  # `gs` whole where its every member changes alike, and otherwise each member that
  # changes, `gs[*].k`, its value the rows of each element's.
  defp rq_block([kind], members, gs) when map_size(members) == 3,
    do: [{kind, "gs", rq_image(gs)}]

  defp rq_block(_kinds, members, gs),
    do:
      for(
        {member, kind} <- members,
        do: {kind, "gs[*]." <> member, rq_rows(gs, &rq_image(Map.fetch!(&1, member)))}
      )

  # A value as the image keeps it (decision 329): an array a list of its rows, a timer's
  # map without its `last`, at any depth.
  defp rq_image(tuple) when is_tuple(tuple), do: rq_rows(tuple, &rq_image/1)
  defp rq_image(%{"pre" => _, "last" => _} = timer), do: rq_image(Map.delete(timer, "last"))
  defp rq_image(%{} = map), do: Map.new(map, fn {key, value} -> {key, rq_image(value)} end)
  defp rq_image(value), do: value

  defp rq_rows(tuple, fun) when is_tuple(tuple),
    do: Enum.map(Tuple.to_list(tuple), &rq_rows(&1, fun))

  defp rq_rows(element, fun), do: fun.(element)

  defp rq_reached(expected) do
    for {kind, path, value} <- expected do
      rq_reach(:rq_array_rows, path == "g" and match?([[_ | _] | _], value))
      rq_reach(:rq_block_whole, path == "gs")

      rq_reach(
        :rq_member_rows,
        String.starts_with?(path, "gs[*].") and match?([[_ | _] | _], value)
      )

      rq_reach(:"rq_#{kind |> Atom.to_string() |> String.replace_prefix("retain_", "")}", true)
    end
  end

  defp rq_reach(atom, true), do: reached(:rq_reach, atom)
  defp rq_reach(_atom, false), do: :ok
end
