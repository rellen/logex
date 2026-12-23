Code.require_file("api_contract_helper.exs", __DIR__)

defmodule Logex.ApiContractTest.PulseJumpWalk do
  @moduledoc """
  The pulse coils and forward jumps, run over random inputs, scans, restarts and online
  edits, under `api_contract_test.exs`'s contract.

  M3-4: a tenth walk runs the pulse coils, `osr` and `osf`, each on a chain of contacts,
  its storage bit declared 0 or 1, and one inside a block a `cal` runs, in three versions of
  its body, over random inputs, scans, restarts and online edits that change a coil's
  chain, its kind, its storage bit's initial value, what follows it, its presence, the
  order of its rung or the block's body. Its oracle restates IEC's transition-sensing
  coils from the programs' text, over the input image, and knows nothing of the block
  list: every scan is exact for each coil that has run under its own rung's text with no
  switch since, or since its instance started; a coil a switch came before pulses no edge
  unless it last ran under the same rung text, and then may or may not; every coil writes
  its storage bit with the power it receives and passes that power on; a coil a block's
  false `cal` freezes, or that the program no longer runs, leaves both its bits alone; a
  switch keeps every bit as it was; the writes each report lists rebuild the state; a test
  then an untest with no scan between gives every bit back; and a restart starts each at
  its declared value. Every accepted call is made twice and gives the same result.

  M3-5: the compile walk's words and mistakes gain `jmp` and `lbl`, and its reach every
  diagnostic and the warning they bring. An eleventh walk runs forward jumps over six
  rungs in a random order, an `ote`, a one-shot, an `ons`, an `osr` or an `osf`, the two
  sides of a ctud, a `ton` and a `cal` of a block whose body may jump over its own
  one-shot, with up to three jumps among them, each to the label of a later rung or of a
  last one, the one-shot, each side and the `cal` now and then on a leg of a group whose
  other leg passes no power, over random inputs, scan intervals, restarts and online edits
  that change a chain, add, remove or retarget a jump, swap two rungs, change the
  one-shot's kind, put a rung's memory in a group or take it out, or change the block's
  body. Its oracle restates the scan from the programs' text, rung by
  rung over the input image, and knows nothing of the block list: a skipped rung changes
  nothing it writes; a rung that runs does what its text says, the timer timing from the
  time the walk last saw it run, so no skipped scan stamps it; and a one-shot or counter a
  switch came before counts or pulses no edge unless it last ran under the same rung text,
  however many scans skipped it since (decision 106), and a restart with no scan since
  leaves every memory fresh, so an edge after it is real. A switch keeps every value, and
  a test then an untest with no scan between gives the state back. Every accepted call is
  made twice and gives the same result.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    jp_items jp_jumps_at jp_op jp_program jp_rung pc_coil_change pc_maybe pc_program
    pc_source pc_text pc_texts
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Edit, Runtime}
  import Logex.ApiContract.Helper

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  # ---- M3-4: the pulse coils, against IEC's transition-sensing coils restated ----------

  # What the coil walk must be seen to do, at least once each.
  @pc_reach [
    :rose,
    :fell,
    :first_held,
    :passed_on,
    :frozen,
    :frozen_pulse_held,
    :removed_pulse_held,
    :kept_across,
    :edge_blocked,
    :edge_kept,
    :blocked_pulsed_later,
    :added,
    :pruned,
    :round_trip,
    :restarted
  ]

  @pc_inputs ~w(e1 e2 e3 on)

  test "pulse coils run as IEC's restated from the text: every scan exact where no switch " <>
         "came since a coil last ran, no pulse an edit made, and the power passed on" do
    :rand.seed(:exsss, {2026, 10, 444})
    Process.put(:pc_programs, %{})

    # Sized from its rarest atom, a removed coil's pulse bit held at 1, which needs the
    # coil to pulse on the scan before the switch that removes it: about 16 a run at 800
    # walks over the seeds {n, 77, 7}, {n, 1, 1} and {7, n, 2026}, n to 25, and the reach
    # holds at each of them and of {n, 3, 33} and {99, n, 5}, n to 35.
    for _ <- 1..800 do
      spec = pc_spec()
      program = pc_program(spec)

      w = %{
        spec: spec,
        p: program,
        s: Runtime.instance(program),
        e: nil,
        c: nil,
        clean: Map.new(pc_texts(spec), fn {bit, _text} -> {bit, true} end),
        last: pc_texts(spec),
        round: nil,
        blocked: [],
        restarted: false
      }

      pc_walk(w, 60)
    end

    assert Process.get(:pc_reach, MapSet.new()) == MapSet.new(@pc_reach)
  end

  defp pc_reached(name), do: reached(:pc_reach, name)

  # A program's coils, drawn: `r` and `f`, each an `osr` or an `osf` on a chain of
  # contacts, its storage bit declared 0 or 1 and its rung now and then ending in an `ote`
  # that shows the power the coil passes on; and a block `b`, in one of three versions of
  # its body, a coil inside it, which a `cal` on `on` runs. A coil's two bits are declared
  # only where the coil is, so an edit adds and drops them.
  defp pc_spec, do: %{r: pc_maybe(&pc_coil/0), f: pc_maybe(&pc_coil/0), b: pc_maybe(&pc_v/0)}

  defp pc_maybe(fun), do: if(:rand.uniform(4) == 1, do: nil, else: fun.())

  defp pc_coil,
    do: %{
      kind: pick([:osr, :osf]),
      chain: pc_chain(),
      init: pick([0, 1]),
      y: pick([true, false])
    }

  defp pc_v, do: pick([1, 2, 3])

  defp pc_chain,
    do: for(_ <- 1..:rand.uniform(2), do: {pick([:xic, :xic, :xio]), pick(~w(e1 e2 e3))})

  # The candidate: one or two of the changes an edit may make to a coil, none of which a
  # restart needs: its chain, its kind, its storage bit's initial value, whether an `ote`
  # follows it, its presence, the block's version, or the order of the two coils' rungs.
  defp pc_candidate(spec),
    do:
      Enum.reduce(1..:rand.uniform(2), spec, fn _, spec -> pc_change(:rand.uniform(9), spec) end)

  defp pc_change(1, spec), do: pc_coil_change(spec, :r)
  defp pc_change(2, spec), do: pc_coil_change(spec, :f)
  defp pc_change(3, spec), do: %{spec | r: pick([nil, pc_coil()])}
  defp pc_change(4, spec), do: %{spec | f: pick([nil, pc_coil()])}
  defp pc_change(5, spec), do: %{spec | b: pick([nil, 1, 2, 3])}
  defp pc_change(6, spec), do: Map.put(spec, :swapped, not Map.get(spec, :swapped, false))
  defp pc_change(_n, spec), do: pc_coil_change(spec, pick([:r, :f]))

  defp pc_coil_change(spec, coil) do
    case spec[coil] do
      nil ->
        spec

      c ->
        Map.put(
          spec,
          coil,
          case :rand.uniform(4) do
            1 -> %{c | chain: pc_chain()}
            2 -> %{c | kind: if(c.kind == :osr, do: :osf, else: :osr)}
            3 -> %{c | init: 1 - c.init}
            4 -> %{c | y: not c.y}
          end
        )
    end
  end

  @pc_bodies %{1 => "xic go osr s p", 2 => "xio go osr s p", 3 => "xic go osf s p"}

  defp pc_body(version) do
    {:ok, edge} =
      Logex.compile(
        "function_block edge\nvar_input go bool\nvar_output p bool\nvar s bool\n" <>
          @pc_bodies[version],
        name: "edge"
      )

    edge
  end

  defp pc_program(spec) do
    known = Process.get(:pc_programs)

    case known do
      %{^spec => program} ->
        program

      _ ->
        types = if spec.b, do: [pc_body(spec.b)], else: []
        {:ok, program} = Logex.compile(pc_source(spec), name: "pc", types: types)
        Process.put(:pc_programs, Map.put(known, spec, program))
        program
    end
  end

  defp pc_source(spec) do
    coils = for name <- [:r, :f], c = spec[name], do: {name, c}

    declarations =
      Enum.map(@pc_inputs, &"var_input #{&1} bool") ++
        Enum.flat_map(coils, fn {name, c} ->
          ["var s#{name} bool #{c.init}", "var_output p#{name} bool", "var_output y#{name} bool"]
        end) ++
        if(spec.b, do: ["var b edge", "var_output bu bool"], else: [])

    rungs = Enum.map(coils, &pc_text/1)
    rungs = if Map.get(spec, :swapped, false), do: Enum.reverse(rungs), else: rungs
    cal = if spec.b, do: ["xic on cal b e1 bu"], else: []
    Enum.join(declarations ++ rungs ++ cal, "\n")
  end

  defp pc_text({name, c}),
    do:
      "#{pc_chain_text(c.chain)} #{c.kind} s#{name} p#{name}" <>
        if(c.y, do: " ote y#{name}", else: "")

  defp pc_chain_text(chain), do: Enum.map_join(chain, " ", fn {c, input} -> "#{c} #{input}" end)

  # Each coil, by its storage bit's path, to the text of the rung it runs under: the
  # block's by its body's rung, under the `cal` rung, which no version changes.
  defp pc_texts(spec),
    do:
      Map.new(
        for(name <- [:r, :f], c = spec[name], do: {"s#{name}", pc_text({name, c})}) ++
          if(spec.b, do: [{"b.s", @pc_bodies[spec.b]}], else: [])
      )

  defp pc_walk(w, 0), do: w

  defp pc_walk(w, n),
    do:
      pc_walk(
        pc_op(pick(~w(scan scan scan scan accept test untest assemble cancel restart)a), w),
        n - 1
      )

  defp pc_running(%{e: nil} = w), do: {w.p, w.spec}
  defp pc_running(%{e: edit} = w), do: pc_side(Edit.stage(edit), w)

  defp pc_side(:testing, w), do: {Edit.running(w.e), w.c}
  defp pc_side(_stage, w), do: {Edit.running(w.e), w.spec}

  defp pc_op(:scan, w) do
    {program, spec} = pc_running(w)
    inputs = for name <- @pc_inputs, :rand.uniform(2) == 1, into: %{}, do: {name, pick([0, 1])}
    before = Runtime.put_inputs(program, w.s, inputs)
    {:ok, {_outputs, later}} = attempt(fn -> Runtime.scan(program, before, 10) end)
    w = pc_check_scan(w, spec, before, later)
    %{w | s: later, round: nil, restarted: false}
  end

  defp pc_op(:restart, w) do
    {program, spec} = pc_running(w)
    s = Runtime.restart(program, w.s, pick([:cold, :warm]))

    # Each bit starts again at its declared value.
    for {name, c} <- [r: spec.r, f: spec.f], c != nil do
      assert {s.env["s#{name}"], s.env["p#{name}"]} == {c.init, 0}
    end

    pc_reached(:restarted)
    clean = Map.new(pc_texts(spec), fn {bit, _text} -> {bit, true} end)
    %{w | s: s, clean: clean, last: pc_texts(spec), round: nil, restarted: true}
  end

  defp pc_op(:accept, %{e: nil} = w) do
    candidate = pc_candidate(w.spec)

    {:ok, {:ok, edit, _forecast}} =
      attempt(fn -> Edit.accept(w.p, pc_program(candidate), w.s) end)

    %{w | e: edit, c: candidate}
  end

  defp pc_op(:test, %{e: e} = w) when e != nil,
    do: pc_switch(Edit.stage(e) in [:accepted, :untested], :test, w)

  defp pc_op(:untest, %{e: e} = w) when e != nil,
    do: pc_switch(Edit.stage(e) == :testing, :untest, w)

  defp pc_op(:assemble, %{e: e} = w) when e != nil,
    do: pc_finish(Edit.stage(e) == :testing, :assemble, w)

  defp pc_op(:cancel, %{e: e} = w) when e != nil,
    do: pc_finish(Edit.stage(e) in [:accepted, :untested], :cancel, w)

  defp pc_op(_op, w), do: w

  defp pc_finish(false, _step, w), do: w

  defp pc_finish(true, step, w) do
    {:ok, {program, s, report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)
    assert s.env == pc_rebuilt(w.s.env, report)
    reached_when(Enum.any?(report, &match?({:pruned, _, _}, &1)), :pc_reach, :pruned)
    spec = ct_spec_kept(step, w)
    %{w | p: program, s: s, e: nil, c: nil, spec: spec, round: nil}
  end

  defp pc_switch(false, _step, w), do: w

  defp pc_switch(true, step, w) do
    {_from, to} = ct_sides(step, w)
    {:ok, {edit, s, report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)

    # The writes the report lists rebuild the state: no switch writes a coil's bits, but
    # a tag it adds starts at its initial value.
    assert s.env == pc_rebuilt(w.s.env, report)
    reached_when(Enum.any?(report, &match?({:added, _, _}, &1)), :pc_reach, :added)

    # Each coil's bits the program started declares are kept as the state held them, or
    # started at their initial values where the state lacked them.
    for bit <- Map.keys(pc_texts(to)), is_integer(pc_at(w.s.env, bit)) do
      assert pc_at(s.env, bit) == pc_at(w.s.env, bit)
      pc_reached(:kept_across)
    end

    blocked = for {:ons_blocked, path, _value} <- report, do: path
    reached_when(blocked != [], :pc_reach, :edge_blocked)

    # A test then an untest with no scan between gives every bit back.
    pc_round_trip!(step == :untest and w.round != nil, s, w)

    round = ct_round_of(step, w.s.env)

    # A restart with no scan since leaves every bit as a fresh instance's, so an edge a coil
    # sees after it is a real one, whatever its rung's text was.
    last = pc_last_after(w.restarted, w.last, to)
    blocked = Enum.uniq(blocked ++ w.blocked)
    %{w | e: edit, s: s, clean: %{}, last: last, round: round, blocked: blocked}
  end

  defp pc_rebuilt(env, report),
    do:
      Enum.reduce(report, env, fn
        {:added, name, value}, env -> Map.put(env, name, value)
        {:pruned, name, _value}, env -> Map.delete(env, name)
        _fact, env -> env
      end)

  defp pc_at(env, path), do: get_in(env, String.split(path, "."))

  # The scan, restated: each coil IEC's transition-sensing coil, over the input image, from
  # the state before the scan. A coil whose storage bit says the power it last received
  # pulses where that power rose, for `osr`, or fell, for `osf`, never on a first scan,
  # exactly where it has run under its rung's text with no switch since; one a switch came
  # before pulses no edge unless it last ran under the same text, and then may or may not,
  # the edit's block list being the implementation's and no part of this oracle. Every
  # coil writes its storage bit with the power it receives, and passes that power on; a
  # coil the program does not run, removed or frozen in its block, leaves both bits alone.
  defp pc_check_scan(w, spec, before, later) do
    image = Map.take(before.env, @pc_inputs)
    texts = pc_texts(spec)

    ran =
      for {name, c} <- [r: spec.r, f: spec.f], c != nil do
        cond = pc_eval(c.chain, image)
        bit = "s#{name}"
        pulse = pc_coil!(c.kind, cond, bit, "p#{name}", {before, later, w, texts})
        pc_passed_on!(c.y, later.env["y#{name}"], cond)

        reached_when(
          pulse == 1 and w.clean[bit] == true and bit in w.blocked,
          :pc_reach,
          :blocked_pulsed_later
        )

        bit
      end

    ran = ran ++ pc_block(spec.b, image, {before, later, w, texts})

    # A removed coil's pulse bit holds what its last run gave it.
    for name <- ~w(r f), spec[String.to_atom(name)] == nil, is_integer(before.env["p#{name}"]) do
      assert later.env["p#{name}"] == before.env["p#{name}"]
      reached_when(later.env["p#{name}"] == 1, :pc_reach, :removed_pulse_held)
    end

    %{
      w
      | clean: Enum.reduce(ran, w.clean, &Map.put(&2, &1, true)),
        last: Enum.reduce(ran, w.last, &Map.put(&2, &1, texts[&1]))
    }
  end

  defp pc_block(nil, _image, _ctx), do: []

  defp pc_block(version, %{"on" => 1} = image, {_before, later, _w, _texts} = ctx) do
    {kind, cond} = pc_body_coil(version, image["e1"] == 1)
    pulse = pc_coil!(kind, cond, "b.s", "b.p", ctx)
    assert later.env["bu"] == pulse
    ["b.s"]
  end

  defp pc_block(_version, _image, {before, later, _w, _texts}) do
    assert later.env["b"] == before.env["b"] and later.env["bu"] == before.env["bu"]
    pc_reached(:frozen)
    reached_when(later.env["b"]["p"] == 1, :pc_reach, :frozen_pulse_held)
    []
  end

  defp pc_body_coil(1, e1), do: {:osr, e1}
  defp pc_body_coil(2, e1), do: {:osr, not e1}
  defp pc_body_coil(3, e1), do: {:osf, e1}

  # One coil's run: its storage bit takes the power, and its pulse bit the edge where the
  # oracle allows one, checked against the state; the pulse it gave.
  defp pc_coil!(kind, cond, bit, pulse, {before, later, w, texts}) do
    stored = pc_at(before.env, bit)
    edge? = pc_edge?(kind, cond, stored)

    allowed =
      ct_allowed(before.first, Map.get(w.clean, bit, false), Map.get(w.last, bit) == texts[bit])

    reached_when(before.first and edge?, :pc_reach, :first_held)
    got = pc_at(later.env, pulse)
    assert pc_at(later.env, bit) == pc_one(cond)
    assert got in Enum.map(allowed, &pc_one(edge? and &1)), "#{pulse}: #{got} from #{stored}"
    reached_when(got == 1, :pc_reach, pc_edge_reach(kind))

    reached_when(got == 1 and not Map.get(w.clean, bit, false), :pc_reach, :edge_kept)
    got
  end

  defp pc_edge_reach(:osr), do: :rose
  defp pc_edge_reach(_osf), do: :fell

  defp pc_passed_on!(y, _got, _cond) when y in [nil, false], do: nil

  defp pc_passed_on!(_y, got, cond) do
    assert got == pc_one(cond)
    pc_reached(:passed_on)
  end

  defp pc_round_trip!(false, _s, _w), do: nil

  defp pc_round_trip!(true, s, w) do
    assert Map.take(s.env, Map.keys(w.round)) == w.round
    pc_reached(:round_trip)
  end

  defp pc_last_after(true, last, to), do: Map.merge(last, pc_texts(to))
  defp pc_last_after(_restarted, last, _to), do: last

  defp pc_edge?(:osr, cond, stored), do: cond and not pc_closed?(stored)
  defp pc_edge?(:osf, cond, stored), do: not cond and pc_closed?(stored)

  defp pc_closed?(1), do: true
  defp pc_closed?(_value), do: false

  defp pc_eval(chain, image),
    do: Enum.all?(chain, fn {c, input} -> c == :xic == (image[input] == 1) end)

  defp pc_one(true), do: 1
  defp pc_one(false), do: 0

  # ---- M3-5: the walk of forward jumps --------------------------------------------------

  @jp_reach [
    :jumpless,
    :jumped,
    :not_taken,
    :landed,
    :jump_skipped,
    :held_ote,
    :passed_on,
    :caught_up,
    :counted,
    :counted_down,
    :side_skipped,
    :coil_rose,
    :coil_fell,
    :late_edge,
    :blocked_through_skip,
    :leg_held,
    :edge_kept,
    :block_skipped,
    :block_frozen,
    :jump_added,
    :jump_removed,
    :label_moved,
    :round_trip,
    :restarted
  ]

  @jp_inputs ~w(e1 e2 e3 m1 m2 m3)

  # The block a `cal` runs, in three versions of its body: a jump on its `skip` over its
  # one-shot, the one-shot alone, and a jump over the one-shot on its inverted input.
  # Since decision 351 a label heads a rung that writes, here the body's own `l`, which
  # every version declares, so that an edit of the version keeps it.
  @jp_bodies %{
    1 => ["xic skip jmp done", "xic go ons e ote q", "lbl done ote l"],
    2 => ["xic go ons e ote q"],
    3 => ["xic skip jmp done", "xio go ons e ote q", "lbl done ote l"]
  }

  test "forward jumps skip exactly the rungs their text says, a skipped rung frozen, its " <>
         "timer catching up, and no edge an edit made, however many scans skip it" do
    :rand.seed(:exsss, {2026, 10, 555})
    Process.put(:jp_programs, %{})

    # Sized from its rarest atom, a one-shot or counter side on a group's leg whose rung an
    # edit changed meeting an edge at its first run after a skip: 8 at this seed, about 6 a
    # run at 400 walks and never under 2 over the seeds {n, 77, 7}, {n, 1, 1} and
    # {7, n, 2026}, n to 22, at each of which the reach holds; on a leg or not, 28 here,
    # about 20 a run and never under 10.
    for _ <- 1..400 do
      spec = jp_spec()
      reached_when(spec.jumps == [], :jp_reach, :jumpless)
      program = jp_program(spec)

      w = %{
        spec: spec,
        p: program,
        s: Runtime.instance(program),
        e: nil,
        c: nil,
        clean: Map.new(jp_texts(spec), fn {mem, _text} -> {mem, true} end),
        last: jp_texts(spec),
        skips: %{},
        ran_at: %{},
        round: nil,
        restarted: false
      }

      jp_walk(w, 60)
    end

    assert Process.get(:jp_reach, MapSet.new()) == MapSet.new(@jp_reach)
  end

  defp jp_reached(name), do: reached(:jp_reach, name)

  # A program, drawn: six rungs in a random order, an `ote`, a one-shot, an `ons`, an
  # `osr` or an `osf`, the two sides of a ctud, each with a `move` of its count after it,
  # a `ton` and a `cal` of a block whose body may jump, each on a chain of contacts; and up
  # to three jumps among them, each on `m1`, `m2` or `m3`, put before one of the six and
  # going to the label of it or of a later one, or of a last rung of its own, now and then
  # with an `ote` after it on its rung. The one-shot, each side and the `cal`, with their
  # chains, stand now and then on a leg of a group, first or second, whose other leg,
  # `xic e3 xio e3`, passes no power, so the rung does what it would do without the group.
  @jp_rungs [:y, :s, :c, :d, :t, :b]
  @jp_grouped [:s, :c, :d, :b]

  defp jp_spec,
    do: %{
      order: Enum.shuffle(@jp_rungs),
      chains: Map.new(@jp_rungs, &{&1, pc_chain()}),
      jumps: for(_ <- 1..pick([0, 1, 2, 2, 3, 3])//1, do: jp_jump()),
      one_shot: pick([:ons, :osr, :osf]),
      b: pick([1, 2, 3]),
      legs: Map.new(@jp_grouped, &{&1, jp_leg()})
    }

  defp jp_leg, do: pick([nil, 1, 2])

  defp jp_jump do
    at = :rand.uniform(6) - 1

    %{
      at: at,
      to: at + :rand.uniform(7 - at) - 1,
      on: {pick([:xic, :xic, :xio]), pick(~w(m1 m2 m3))},
      q: pick([true, false])
    }
  end

  # The candidate: one or two changes an edit may make: a rung's chain, a jump added,
  # removed or sent to another label, two rungs swapped, the one-shot's kind, the block's
  # version, or a memory's rung put in a group, moved to its other leg or taken out.
  defp jp_candidate(spec),
    do:
      Enum.reduce(1..:rand.uniform(2), spec, fn _, spec -> jp_change(:rand.uniform(8), spec) end)

  # A chain changed, the one-shot's twice as often as another's.
  defp jp_change(1, spec), do: put_in(spec, [:chains, pick([:s | @jp_rungs])], pc_chain())

  defp jp_change(2, %{jumps: jumps} = spec) when length(jumps) < 3,
    do: %{spec | jumps: jumps ++ [jp_jump()]}

  defp jp_change(3, %{jumps: [_ | _] = jumps} = spec),
    do: %{spec | jumps: List.delete_at(jumps, :rand.uniform(length(jumps)) - 1)}

  defp jp_change(4, %{jumps: [_ | _] = jumps} = spec) do
    i = :rand.uniform(length(jumps)) - 1
    j = Enum.at(jumps, i)
    %{spec | jumps: List.replace_at(jumps, i, %{j | to: j.at + :rand.uniform(7 - j.at) - 1})}
  end

  defp jp_change(5, %{order: order} = spec) do
    i = :rand.uniform(5) - 1
    {a, b} = {Enum.at(order, i), Enum.at(order, i + 1)}
    %{spec | order: order |> List.replace_at(i, b) |> List.replace_at(i + 1, a)}
  end

  defp jp_change(6, spec), do: %{spec | b: pick([1, 2, 3])}
  defp jp_change(7, spec), do: %{spec | one_shot: pick([:ons, :osr, :osf])}
  defp jp_change(8, spec), do: put_in(spec, [:legs, pick(@jp_grouped)], jp_leg())
  defp jp_change(_n, spec), do: jp_change(1, spec)

  defp jp_body(version) do
    {:ok, hop} =
      Logex.compile(
        "function_block hop\nvar_input skip bool\nvar_input go bool\nvar_output q bool\n" <>
          "var e bool\nvar l bool\n" <> Enum.join(@jp_bodies[version], "\n"),
        name: "hop"
      )

    hop
  end

  defp jp_program(spec) do
    known = Process.get(:jp_programs)

    case known do
      %{^spec => program} ->
        program

      _ ->
        {:ok, program} =
          Logex.compile(jp_source(spec), name: "jp", types: [jp_body(spec.b)])

        Process.put(:jp_programs, Map.put(known, spec, program))
        program
    end
  end

  defp jp_source(spec) do
    declarations =
      Enum.map(@jp_inputs, &"var_input #{&1} bool") ++
        Enum.map(~w(y p q1 q2 q3 bq), &"var_output #{&1} bool") ++
        ["var_output ku dint", "var_output kd dint"] ++
        ["var s bool", "var c ctud", "var t ton", "var b hop", "var landed bool"]

    Enum.join(declarations ++ Enum.map(jp_items(spec), & &1.text), "\n")
  end

  # The program's rungs, in order, each with what the oracle needs: the jumps put before
  # each of the six, then that rung, labelled where a jump goes to it, and a last rung
  # where one goes past them all.
  defp jp_items(spec) do
    targets = MapSet.new(spec.jumps, & &1.to)
    numbered = Enum.with_index(spec.jumps, 1)

    rungs =
      for {which, pos} <- Enum.with_index(spec.order),
          item <- jp_jumps_at(numbered, pos) ++ [jp_rung(which, pos, targets, spec)],
          do: item

    rungs ++
      if(MapSet.member?(targets, 6),
        do: [%{kind: :end, label: "L6", text: "lbl L6 ote landed"}],
        else: []
      )
  end

  defp jp_jumps_at(numbered, pos),
    do:
      for(
        {%{at: ^pos} = j, i} <- numbered,
        do: %{
          kind: :jmp,
          i: i,
          on: j.on,
          to: "L#{j.to}",
          q: j.q,
          label: nil,
          text:
            "#{elem(j.on, 0)} #{elem(j.on, 1)} jmp L#{j.to}" <>
              if(j.q, do: " ote q#{i}", else: "")
        }
      )

  defp jp_rung(which, pos, targets, spec) do
    label = if MapSet.member?(targets, pos), do: "L#{pos}", else: nil
    head = if label, do: "lbl #{label} ", else: ""

    rung = head <> jp_legs(spec.legs[which], pc_chain_text(spec.chains[which]), which, spec)

    %{
      kind: which,
      label: label,
      chain: spec.chains[which],
      one_shot: spec.one_shot,
      rung: rung,
      text: rung <> jp_after(which)
    }
  end

  # A memory and its chain, alone or on a leg of a group, its coil or `ote` after it.
  defp jp_legs(nil, chain, which, spec), do: chain <> jp_tail(which, spec)

  defp jp_legs(leg, chain, :s, %{one_shot: :ons}),
    do: jp_group(leg, chain <> " ons s") <> " ote p"

  defp jp_legs(leg, chain, which, spec), do: jp_group(leg, chain <> jp_tail(which, spec))

  defp jp_group(1, memory), do: "( #{memory} | xic e3 xio e3 )"
  defp jp_group(2, memory), do: "( xic e3 xio e3 | #{memory} )"

  defp jp_tail(:y, _spec), do: " ote y"
  defp jp_tail(:s, %{one_shot: :ons}), do: " ons s ote p"
  defp jp_tail(:s, %{one_shot: coil}), do: " #{coil} s p"
  defp jp_tail(:c, _spec), do: " ctu c 3"
  defp jp_tail(:d, _spec), do: " ctd c 3"
  defp jp_tail(:t, _spec), do: " ton t 200"
  defp jp_tail(:b, _spec), do: " cal b m3 e1 bq"

  # Each side of the counter is followed, on a rung of its own that no jump comes between,
  # by a `move` of the count, so the oracle sees what each side did.
  defp jp_after(:c), do: "\nmove c.cv ku"
  defp jp_after(:d), do: "\nmove c.cv kd"
  defp jp_after(_which), do: ""

  # Each edge memory, by its path, to the text it runs under, its rung's whole, its label
  # among it: the block's by its `cal` rung and its body's one-shot rung (decision 32).
  defp jp_texts(spec) do
    items =
      Map.new(
        for %{kind: kind, rung: rung} <- jp_items(spec),
            kind in [:s, :c, :d, :b],
            do: {kind, rung}
      )

    %{
      "s" => items.s,
      "c.cu" => items.c,
      "c.cd" => items.d,
      "b.e" => [items.b, Enum.find(@jp_bodies[spec.b], &(&1 =~ "ons"))]
    }
  end

  defp jp_walk(w, 0), do: w

  defp jp_walk(w, n),
    do:
      jp_walk(
        jp_op(pick(~w(scan scan scan scan scan accept test untest assemble cancel restart)a), w),
        n - 1
      )

  defp jp_running(%{e: nil} = w), do: {w.p, w.spec}
  defp jp_running(%{e: edit} = w), do: jp_side(Edit.stage(edit), w)

  defp jp_side(:testing, w), do: {Edit.running(w.e), w.c}
  defp jp_side(_stage, w), do: {Edit.running(w.e), w.spec}

  defp jp_op(:scan, w) do
    {program, spec} = jp_running(w)
    inputs = for name <- @jp_inputs, :rand.uniform(2) == 1, into: %{}, do: {name, pick([0, 1])}
    before = Runtime.put_inputs(program, w.s, inputs)
    dt = pick([10, 30, 100])
    {:ok, {_outputs, later}} = attempt(fn -> Runtime.scan(program, before, dt) end)
    w = jp_check_scan(w, spec, before, later)
    %{w | s: later, round: nil, restarted: false}
  end

  defp jp_op(:restart, w) do
    {program, spec} = jp_running(w)
    s = Runtime.restart(program, w.s, pick([:cold, :warm]))
    jp_reached(:restarted)
    clean = Map.new(jp_texts(spec), fn {mem, _text} -> {mem, true} end)

    %{
      w
      | s: s,
        clean: clean,
        last: jp_texts(spec),
        skips: %{},
        ran_at: %{},
        round: nil,
        restarted: true
    }
  end

  defp jp_op(:accept, %{e: nil} = w) do
    candidate = jp_candidate(w.spec)
    if length(candidate.jumps) > length(w.spec.jumps), do: jp_reached(:jump_added)
    if length(candidate.jumps) < length(w.spec.jumps), do: jp_reached(:jump_removed)

    if length(candidate.jumps) == length(w.spec.jumps) and candidate.jumps != w.spec.jumps,
      do: jp_reached(:label_moved)

    {:ok, {:ok, edit, _forecast}} =
      attempt(fn -> Edit.accept(w.p, jp_program(candidate), w.s) end)

    %{w | e: edit, c: candidate}
  end

  defp jp_op(:test, %{e: e} = w) when e != nil,
    do: jp_switch(Edit.stage(e) in [:accepted, :untested], :test, w)

  defp jp_op(:untest, %{e: e} = w) when e != nil,
    do: jp_switch(Edit.stage(e) == :testing, :untest, w)

  defp jp_op(:assemble, %{e: e} = w) when e != nil,
    do: jp_finish(Edit.stage(e) == :testing, :assemble, w)

  defp jp_op(:cancel, %{e: e} = w) when e != nil,
    do: jp_finish(Edit.stage(e) in [:accepted, :untested], :cancel, w)

  defp jp_op(_op, w), do: w

  defp jp_finish(false, _step, w), do: w

  defp jp_finish(true, step, w) do
    {:ok, {program, s, report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)
    assert s.env == pc_rebuilt(w.s.env, report)
    spec = ct_spec_kept(step, w)
    %{w | p: program, s: s, e: nil, c: nil, spec: spec, round: nil}
  end

  defp jp_switch(false, _step, w), do: w

  defp jp_switch(true, step, w) do
    {:ok, {edit, s, report}} = attempt(fn -> apply(Edit, step, [w.e, w.s]) end)

    # Both programs declare every tag, so a switch writes nothing: every value is kept.
    assert s.env == pc_rebuilt(w.s.env, report) and s.env == w.s.env

    # A test then an untest with no scan between gives the state back.
    jp_round_trip!(step == :untest and w.round != nil, s, w)

    round = ct_round_of(step, w.s.env)

    # A restart with no scan since leaves every memory as a fresh instance's, so an edge
    # one sees after it is a real one, whatever its rung's text was.
    {_from, to} = ct_sides(step, w)
    last = jp_last_after(w.restarted, w.last, to)
    %{w | e: edit, s: s, clean: %{}, last: last, round: round}
  end

  # The scan, restated from the text over the input image and the state before it: the
  # rungs run top to bottom, and a `jmp` whose chain is true, once its rung is done, skips
  # every rung up to the one its label heads, which runs. A skipped rung changes nothing it
  # writes. A rung that runs does what its text says, a timer timing from the time this
  # walk last saw it run; a one-shot or counter a switch came before counts or pulses no
  # edge unless it last ran under the same text, and then may or may not, however many
  # scans skipped it since: the edit's block list is the implementation's and no part of
  # this oracle.
  defp jp_check_scan(w, spec, before, later) do
    image = Map.take(before.env, @jp_inputs)
    ctx = %{before: before, later: later, image: image, texts: jp_texts(spec), spec: spec}
    count = before.env["c"]["cv"]

    {w, skip} =
      Enum.reduce(jp_items(spec), {Map.merge(w, %{count: count, sides: %{}}), nil}, fn
        item, {w, skip} -> jp_item(item, skip, w, ctx)
      end)

    assert skip == nil
    jp_counter!(w.count, ctx)

    # One side of the counter blocked and skipped while the other ran (decision 106).
    for {mem, other} <- [{"c.cu", "c.cd"}, {"c.cd", "c.cu"}],
        w.sides[mem] == :skipped and w.sides[other] == :ran and mem in before.ons_blocked,
        do: jp_reached(:side_skipped)

    Map.drop(w, [:count, :sides])
  end

  # The counter after the scan: the count its sides left, and its outputs from it; a
  # counter neither side ran is as it was.
  defp jp_counter!(count, ctx) do
    now = ctx.later.env["c"]
    assert now["cv"] == count

    assert {now["qu"], now["qd"]} == {pc_one(count >= 3), pc_one(count <= 0)} or
             now == ctx.before.env["c"]
  end

  defp jp_item(%{label: label} = item, skip, w, ctx) when skip != nil and label != skip do
    jp_reached(:jump_skipped)
    {jp_frozen(item, w, ctx), skip}
  end

  defp jp_item(item, skip, w, ctx) do
    reached_when(skip != nil, :jp_reach, :landed)
    jp_run(item, w, ctx)
  end

  defp jp_round_trip!(false, _s, _w), do: nil

  defp jp_round_trip!(true, s, w) do
    assert s.env == w.round
    jp_reached(:round_trip)
  end

  defp jp_last_after(true, last, to), do: Map.merge(last, jp_texts(to))
  defp jp_last_after(_restarted, last, _to), do: last

  defp jp_cond(chain, image), do: pc_eval(chain, image)

  defp jp_run(%{kind: :jmp} = j, w, ctx) do
    on = jp_cond([j.on], ctx.image)
    jp_passed_on!(j.q, ctx.later.env["q#{j.i}"], on)
    jp_reached(jp_jump_reach(on))
    {w, jp_jumped_to(on, j.to)}
  end

  defp jp_run(%{kind: :end}, w, _ctx), do: {w, nil}

  defp jp_run(%{kind: :y, chain: chain}, w, ctx) do
    assert ctx.later.env["y"] == pc_one(jp_cond(chain, ctx.image))
    {w, nil}
  end

  # The one-shot: an `ons` and an `osr` see the power they receive rise, an `osf` see it
  # fall, its storage bit holding the power its last run received.
  defp jp_run(%{kind: :s, chain: chain, one_shot: kind}, w, ctx) do
    on = jp_cond(chain, ctx.image)
    stored = pc_closed?(ctx.before.env["s"])
    got = ctx.later.env["p"]
    edge? = jp_one_shot_edge(kind, on, stored)
    jp_edge!("s", edge?, got, w, ctx)
    reached_when(got == 1 and kind != :ons, :jp_reach, jp_coil_reach(kind))

    assert ctx.later.env["s"] == pc_one(on)
    {jp_ran(w, "s", ctx), nil}
  end

  # Each side of the counter, what it did read from the `move` after it, against the
  # count the scan had reached: a side counts by one on an edge where the oracle allows.
  defp jp_run(%{kind: :c, chain: chain}, w, ctx) do
    on = jp_cond(chain, ctx.image)
    after_up = ctx.later.env["ku"]
    counted = after_up - w.count
    assert counted in [0, 1]
    jp_edge!("c.cu", on and not pc_closed?(ctx.before.env["c"]["cu"]), counted, w, ctx)
    reached_when(counted == 1, :jp_reach, :counted)
    assert ctx.later.env["c"]["cu"] == pc_one(on)
    {%{jp_ran(w, "c.cu", ctx) | count: after_up}, nil}
  end

  defp jp_run(%{kind: :d, chain: chain}, w, ctx) do
    on = jp_cond(chain, ctx.image)
    after_down = ctx.later.env["kd"]
    counted = w.count - after_down
    assert counted in [0, 1]
    jp_edge!("c.cd", on and not pc_closed?(ctx.before.env["c"]["cd"]), counted, w, ctx)
    reached_when(counted == 1, :jp_reach, :counted_down)
    assert ctx.later.env["c"]["cd"] == pc_one(on)
    {%{jp_ran(w, "c.cd", ctx) | count: after_down}, nil}
  end

  defp jp_run(%{kind: :t, chain: chain}, w, ctx) do
    on = jp_cond(chain, ctx.image)
    was = ctx.before.env["t"]
    now = ctx.later.now
    ran_at = Map.get(w.ran_at, "t", was["last"])
    # No scan that skipped the timer stamped its `last`.
    assert was["last"] == ran_at

    acc = jp_timed(on and was["en"] == 1, was, now - ran_at)

    reached_when(
      on and was["en"] == 1 and now - ran_at > now - ctx.before.now,
      :jp_reach,
      :caught_up
    )

    expected = jp_timer(on, acc, now)

    assert ctx.later.env["t"] == expected
    {%{w | ran_at: Map.put(w.ran_at, "t", now)}, nil}
  end

  defp jp_run(%{kind: :b, chain: chain}, w, ctx), do: jp_called(jp_cond(chain, ctx.image), w, ctx)

  defp jp_called(true, w, ctx), do: jp_block(w, ctx)
  defp jp_called(false, w, ctx), do: {jp_frozen(%{kind: :b}, w, ctx), nil}

  defp jp_passed_on!(q, _got, _on) when q in [nil, false], do: nil

  defp jp_passed_on!(_q, got, on) do
    assert got == pc_one(on)
    reached_when(on, :jp_reach, :passed_on)
  end

  defp jp_jump_reach(true), do: :jumped
  defp jp_jump_reach(false), do: :not_taken

  defp jp_jumped_to(true, to), do: to
  defp jp_jumped_to(false, _to), do: nil

  defp jp_one_shot_edge(:osf, on, stored), do: not on and stored
  defp jp_one_shot_edge(_rising, on, stored), do: on and not stored

  defp jp_coil_reach(:osr), do: :coil_rose
  defp jp_coil_reach(_osf), do: :coil_fell

  defp jp_timed(true, was, gap), do: min(max(was["acc"], 0) + gap, 200)
  defp jp_timed(false, _was, _gap), do: 0

  defp jp_timer(true, acc, now),
    do: %{
      "pre" => 200,
      "acc" => acc,
      "dn" => pc_one(acc == 200),
      "tt" => pc_one(acc != 200),
      "en" => 1,
      "last" => now
    }

  defp jp_timer(false, _acc, now),
    do: %{"pre" => 200, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => now}

  # The block's body: its one-shot skipped where its version jumps on `skip`, `m3`.
  defp jp_block(w, ctx) do
    jumps? = ctx.spec.b in [1, 3]
    jp_body(jumps? and ctx.image["m3"] == 1, w, ctx)
  end

  defp jp_body(true, w, ctx) do
    assert Map.take(ctx.later.env["b"], ~w(e q)) == Map.take(ctx.before.env["b"], ~w(e q))
    assert ctx.later.env["bq"] == ctx.before.env["b"]["q"]
    jp_reached(:block_skipped)
    {jp_skipped(w, "b.e"), nil}
  end

  defp jp_body(false, w, ctx) do
    go = ctx.image["e1"] == 1
    on = jp_body_on(ctx.spec.b, go)
    got = ctx.later.env["b"]["q"]
    jp_edge!("b.e", on and not pc_closed?(ctx.before.env["b"]["e"]), got, w, ctx)
    assert ctx.later.env["b"]["e"] == pc_one(on) and ctx.later.env["bq"] == got
    {jp_ran(w, "b.e", ctx), nil}
  end

  defp jp_body_on(3, go), do: not go
  defp jp_body_on(_version, go), do: go

  # One run of an edge memory: what it gave, 1 or 0, where the oracle allows an edge.
  @jp_memories %{"s" => :s, "c.cu" => :c, "c.cd" => :d, "b.e" => :b}

  defp jp_edge!(mem, edge?, got, w, ctx) do
    same = Map.get(w.last, mem) == ctx.texts[mem]

    allowed = ct_allowed(ctx.before.first, Map.get(w.clean, mem, false), same)

    assert got in Enum.map(allowed, &pc_one(edge? and &1)), "#{mem}: #{got}"
    skipped = Map.get(w.skips, mem, 0) > 0

    jp_blocked_through_skip(
      edge? and skipped and not same and not ctx.before.first and
        not Map.get(w.clean, mem, false),
      mem,
      ctx
    )

    reached_when(got == 1 and skipped and Map.get(w.clean, mem, false), :jp_reach, :late_edge)
    reached_when(got == 1 and not Map.get(w.clean, mem, false), :jp_reach, :edge_kept)
  end

  defp jp_blocked_through_skip(false, _mem, _ctx), do: nil

  defp jp_blocked_through_skip(true, mem, ctx) do
    jp_reached(:blocked_through_skip)

    reached_when(
      ctx.spec.legs[@jp_memories[mem]] != nil and mem != "b.e",
      :jp_reach,
      :leg_held
    )
  end

  defp jp_ran(w, mem, ctx),
    do: %{
      w
      | clean: Map.put(w.clean, mem, true),
        last: Map.put(w.last, mem, ctx.texts[mem]),
        skips: Map.put(w.skips, mem, 0),
        sides: Map.put(w.sides, mem, :ran)
    }

  defp jp_skipped(w, mem),
    do: %{
      w
      | skips: Map.update(w.skips, mem, 1, &(&1 + 1)),
        sides: Map.put(w.sides, mem, :skipped)
    }

  # A rung that does not run changes nothing it writes.
  defp jp_frozen(%{kind: :jmp, i: i}, w, ctx) do
    assert ctx.later.env["q#{i}"] == ctx.before.env["q#{i}"]
    w
  end

  defp jp_frozen(%{kind: :end}, w, _ctx), do: w

  defp jp_frozen(%{kind: :y, chain: chain}, w, ctx) do
    assert ctx.later.env["y"] == ctx.before.env["y"]
    reached_when(ctx.before.env["y"] != pc_one(jp_cond(chain, ctx.image)), :jp_reach, :held_ote)
    w
  end

  defp jp_frozen(%{kind: :s}, w, ctx) do
    assert Map.take(ctx.later.env, ~w(s p)) == Map.take(ctx.before.env, ~w(s p))
    jp_skipped(w, "s")
  end

  # A skipped side leaves its memory and its `move` alone; the other side may run.
  defp jp_frozen(%{kind: :c}, w, ctx) do
    assert {ctx.later.env["c"]["cu"], ctx.later.env["ku"]} ==
             {ctx.before.env["c"]["cu"], ctx.before.env["ku"]}

    jp_skipped(w, "c.cu")
  end

  defp jp_frozen(%{kind: :d}, w, ctx) do
    assert {ctx.later.env["c"]["cd"], ctx.later.env["kd"]} ==
             {ctx.before.env["c"]["cd"], ctx.before.env["kd"]}

    jp_skipped(w, "c.cd")
  end

  defp jp_frozen(%{kind: :t}, w, ctx) do
    assert ctx.later.env["t"] == ctx.before.env["t"]
    w
  end

  defp jp_frozen(%{kind: :b}, w, ctx) do
    assert ctx.later.env["b"] == ctx.before.env["b"] and
             ctx.later.env["bq"] == ctx.before.env["bq"]

    jp_reached(:block_frozen)
    jp_skipped(w, "b.e")
  end
end
