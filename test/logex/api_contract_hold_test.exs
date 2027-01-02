defmodule Logex.ApiContractTest.HoldWalk do
  @moduledoc """
  The review of RV-10: the hold walk, a module of its own beside the other walks, so that
  it runs beside them. Over 300 seeded plants of one to three instances of six program
  types, each drawn from one vocabulary of spare var_outputs, two bools, two dints and an
  array of three bools, retained now and then, written or not, read by their rungs in
  every way a rung reads, a contact's, a compare's and an add's value, a tag subscript in
  a read and in a write, a bit number, an element by its number and through a tag, each
  wired to points and globals and now and then to two at once, it takes 30 steps: cycles,
  accepts of a candidate that retypes an instance, changes a type's program, adds, drops or
  rewires a connection or adds an instance, its test, untest, assemble and cancel, and
  warm and cold restarts. Its oracles restate decisions 347, 386, 387 and 388 and the
  review's fan-out and own-source rules from the configurations' text alone, knowing
  nothing of logex:

  - every point a step reports held reads its value after the next cycle, but a point a
    kept instance's own source a rung reads drives, after a restart since accept, which
    no switch starts and which is left as it is;
  - no step starts a var_output a rung of its program reads at its point's value;
  - every point a connection of the configuration a step starts copies out frozen, which
    the step does not report, holds its value across the step and a cycle, where its
    instance has run since the last start or restart; and one of an instance that had not
    when the test set it aside, and that no cycle ran until the untest brought it back,
    takes the value it takes with no edit (decision 724);
  - a forecast is the report a test taken at once gives;
  - every refusal of accept is one of the three the review restates, and the
    configurations bear out its claim: the connection, its var_output unwritten, the
    global held as it says, the candidate's or the running configuration's line, and the
    first rung that reads the var_output on the line it names, another point it drives,
    or, for a kept instance's own source, the two values the resource holds.

  It asserts its reach: each way a rung reads refused, the fan-out of a scalar and of an
  element beside its array, the own source before its instance's first run, each kind of
  hold, a give-back, a point left as it is, assemble and cancel.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, which alone may hold a conditional (`clauses_test.exs`).
  @draws ~w(version spec target once candidate change step pick)a

  @doc false
  def draws, do: @draws

  alias Logex.{Configuration, Runtime}
  alias Logex.Configuration.Edit, as: ConfigEdit

  # Each rung: its text, the var_outputs it writes and those it reads, an element by its
  # name, `o[*]` any element, as a tag subscript reaches.
  @rungs [
    {"xic in ote q", ~w(q), []},
    {"xic in ote a", ~w(a), []},
    {"xic a ote q", ~w(q), ~w(a)},
    {"xic b ote z", [], ~w(b)},
    {"gt n 5 ote z", [], ~w(n)},
    {"xic in add n 1 y", [], ~w(n)},
    {"xic in move 4 n", ~w(n), []},
    {"xic x[i] ote z", [], ~w(i)},
    {"xic in ote x[i]", [], ~w(i)},
    {"xic w.[i] ote z", [], ~w(i)},
    {"xic o[1] ote z", [], ~w(o[1])},
    {"xic o[i] ote z", [], ~w(o[*] i)},
    {"xic in ote o[0]", ~w(o[0]), []},
    {"xic in ote o[i]", ~w(o[*]), ~w(i)}
  ]

  # How each rung reads, for the reach.
  @read_kinds %{
    "xic a ote q" => :read_contact,
    "xic b ote z" => :read_contact,
    "gt n 5 ote z" => :read_compare,
    "xic in add n 1 y" => :read_add,
    "xic x[i] ote z" => :read_subscript,
    "xic in ote x[i]" => :read_write_subscript,
    "xic w.[i] ote z" => :read_bit_number,
    "xic o[1] ote z" => :read_element,
    "xic o[i] ote z" => :read_any_element,
    "xic in ote o[i]" => :read_write_subscript
  }

  @members [
    {"q", :bool},
    {"a", :bool},
    {"b", :bool},
    {"n", :dint},
    {"i", :dint},
    {"o", :array},
    {"o[0]", :bool},
    {"o[1]", :bool},
    {"o[2]", :bool}
  ]

  @reach [
    :read_contact,
    :read_compare,
    :read_add,
    :read_subscript,
    :read_write_subscript,
    :read_bit_number,
    :read_element,
    :read_any_element,
    :read_whole,
    :read_untest,
    :fan,
    :fan_element,
    :fan_untest,
    :unrun,
    :held_347,
    :held_rewired,
    :held_newly_wired,
    :holds,
    :hold_undone,
    :left_as_is,
    :untraced,
    :frozen_kept,
    :assembled,
    :cancelled,
    :restart_in_edit
  ]

  @tag timeout: 300_000
  test "a configuration's edit holds every point it reports held, starts no var_output a " <>
         "rung reads, moves no frozen point unreported, and refuses only what it must" do
    :rand.seed(:exsss, {2026, 11, 2})
    for _ <- 1..300, do: walk(spec(), 30)
    assert Process.get(:hw_reach, MapSet.new()) == MapSet.new(@reach)
  end

  # ---- the draws -------------------------------------------------------------------------

  defp pick(list), do: Enum.at(list, :rand.uniform(length(list)) - 1)

  # A program type's version: every var_output declared, a bool's and a dint's initial
  # drawn, `a` and `b` retained now and then, and one to four rungs of the vocabulary.
  defp version do
    rungs = Enum.take_random(@rungs, 1 + :rand.uniform(3))
    q = fn -> pick(["", "", "retain "]) end

    decls = [
      "var_input in bool",
      "var_output q bool",
      "var_output #{q.()}a bool #{pick([0, 1])}",
      "var_output #{q.()}b bool #{pick([0, 1])}",
      "var_output n dint #{pick([3, 7])}",
      "var_output i dint #{pick([0, 1, 2])}",
      "var_output o bool[3] #{pick([0, 1])} #{pick([0, 1])} #{pick([0, 1])}",
      "var x bool[3] 0 1 0",
      "var w word 2",
      "var y dint",
      "var z bool"
    ]

    lines = Enum.with_index(rungs, length(decls) + 1)

    %{
      source: Enum.join(decls ++ Enum.map(rungs, &elem(&1, 0)), "\n") <> "\n",
      writes: MapSet.new(for {{_text, writes, _reads}, _line} <- lines, key <- writes, do: key),
      reads:
        Enum.reduce(Enum.reverse(lines), %{}, fn {{text, _writes, reads}, line}, acc ->
          Enum.reduce(reads, acc, &Map.put(&2, &1, {line, text}))
        end)
    }
  end

  defp spec do
    types = Map.new(0..5, &{"s#{&1}", version()})
    names = Enum.take_random(~w(m1 m2 m3), :rand.uniform(3))
    instances = for name <- names, do: %{name: name, type: pick(Map.keys(types))}

    conns =
      for i <- instances,
          {member, kind} <- @members,
          :rand.uniform(100) <= 30,
          do: {i.name, member, target(kind)}

    retained = for g <- ~w(w1 w2), :rand.uniform(3) == 1, do: g
    %{types: types, instances: instances, conns: once(conns), retained: retained}
  end

  defp target(:bool), do: pick(~w(k0 k1 k2 k3 la[0] la[1] la[2]))
  defp target(:dint), do: pick(~w(w1 w2))
  defp target(:array), do: "la"

  # Each global driven by one connection, `la` whole or by its elements, not both.
  defp once(conns) do
    {kept, _claimed} =
      Enum.reduce(conns, {[], MapSet.new()}, fn {_i, _m, t} = conn, {kept, claimed} ->
        claims = if t == "la", do: ~w(la la[0] la[1] la[2]), else: [t, "la*" <> t]
        whole = if String.starts_with?(t, "la["), do: ["la"], else: []

        if Enum.any?(claims ++ whole, &MapSet.member?(claimed, &1)),
          do: {kept, claimed},
          else: {[conn | kept], Enum.reduce([t | whole], claimed, &MapSet.put(&2, &1))}
      end)

    Enum.reverse(kept)
  end

  # A candidate: one to three changes, each kept where the configuration compiles.
  defp candidate(spec) do
    changed = Enum.reduce(1..:rand.uniform(3), spec, fn _, s -> change(:rand.uniform(6), s) end)
    names = MapSet.new(changed.instances, & &1.name)
    %{changed | conns: once(for {i, _, _} = c <- changed.conns, i in names, do: c)}
  end

  defp change(1, s) do
    i = pick(s.instances)

    %{
      s
      | instances:
          for(x <- s.instances, do: if(x == i, do: %{x | type: pick(Map.keys(s.types))}, else: x))
    }
  end

  defp change(2, s), do: %{s | types: Map.put(s.types, pick(Map.keys(s.types)), version())}
  defp change(3, s), do: %{s | conns: Enum.drop(Enum.shuffle(s.conns), 1)}

  defp change(4, s) do
    {member, kind} = pick(@members)
    %{s | conns: s.conns ++ [{pick(s.instances).name, member, target(kind)}]}
  end

  defp change(5, %{conns: [_ | _]} = s) do
    {i, m, _t} = conn = pick(s.conns)
    kind = Enum.find_value(@members, fn {member, kind} -> member == m && kind end)
    %{s | conns: List.delete(s.conns, conn) ++ [{i, m, target(kind)}]}
  end

  defp change(5, s), do: change(4, s)

  defp change(6, s) do
    case ~w(m1 m2 m3) -- Enum.map(s.instances, & &1.name) do
      [] ->
        change(2, s)

      free ->
        %{s | instances: s.instances ++ [%{name: pick(free), type: pick(Map.keys(s.types))}]}
    end
  end

  # The next step, by the edit's stage.
  defp step(%{edit: nil}), do: pick([:cycle, :cycle, :accept, :accept, :warm, :cold])
  defp step(%{stage: :accepted}), do: pick([:test, :test, :cancel, :cycle, :warm, :accept])
  defp step(%{stage: :testing}), do: pick([:cycle, :untest, :assemble, :warm, :cold, :accept])
  defp step(%{stage: :untested}), do: pick([:cycle, :test, :cancel, :warm])

  # ---- the plant, as text ----------------------------------------------------------------

  defp text(spec) do
    "task fast interval 10 priority 1\nvar_global pb bool at panel.i.0\n" <>
      Enum.map_join(0..3, &"var_global k#{&1} bool at panel.q.#{&1}\n") <>
      "var_global la bool[3] at panel.q.4\n" <>
      "var_global #{retain("w1", spec.retained)}w1 dint 5\n" <>
      "var_global #{retain("w2", spec.retained)}w2 dint 0\n" <>
      Enum.map_join(spec.instances, fn i ->
        "program #{i.name} #{i.type} with fast\n  #{i.name}.in pb\n" <>
          Enum.map_join(for({n, m, t} <- spec.conns, n == i.name, do: {m, t}), fn {m, t} ->
            "  #{i.name}.#{m} #{t}\n"
          end)
      end)
  end

  defp retain(name, retained), do: retained_word(name in retained)
  defp retained_word(true), do: "retain "
  defp retained_word(false), do: ""

  defp config(spec) do
    types = Enum.uniq(for i <- spec.instances, do: i.type)

    programs =
      Map.new(types, fn type ->
        {:ok, program} = Logex.compile(spec.types[type].source, name: type)
        {type, program}
      end)

    Configuration.compile("plant", text(spec), programs)
  end

  # ---- the walk --------------------------------------------------------------------------

  defp walk(spec, steps) do
    {:ok, config} = config(spec)

    w = %{
      rt: Runtime.start(config),
      spec: spec,
      config: config,
      edit: nil,
      stage: nil,
      candidate: nil,
      original: nil,
      scanned: false,
      restarted: false,
      untraced: %{}
    }

    Enum.reduce(1..steps, w, fn _, w -> act(step(w), w) end)
  end

  defp act(:cycle, w) do
    {rt, _outputs, _events} = Runtime.cycle(w.rt, 10, %{"pb" => pick([0, 1])})
    %{w | rt: rt, scanned: true}
  end

  defp act(mode, w) when mode in [:warm, :cold] do
    reach(:restart_in_edit, w.edit != nil)

    %{
      w
      | rt: Runtime.restart(w.rt, mode),
        scanned: false,
        restarted: w.edit != nil,
        untraced: %{}
    }
  end

  defp act(:accept, w) do
    running = running(w)
    spec = candidate(running.spec)
    accepted(config(spec), spec, %{w | spec: running.spec, config: running.config})
  end

  defp act(:test, w) do
    untraced = untraced(w.scanned, w)
    w = switched(ConfigEdit.test(w.edit, w.rt), :testing, w.candidate, %{w | untraced: %{}})
    %{w | untraced: untraced}
  end

  defp act(:untest, w), do: switched(ConfigEdit.untest(w.edit, w.rt), :untested, w.original, w)

  defp act(:assemble, w) do
    {_config, rt, report} = ConfigEdit.assemble(w.edit, w.rt)
    reach(:assembled, true)
    ended({checked(report, w.candidate, {%{w | untraced: %{}}, rt}), true}, w.candidate, w)
  end

  defp act(:cancel, w) do
    {_config, rt, report} = ConfigEdit.cancel(w.edit, w.rt)
    reach(:cancelled, w.stage == :untested)
    ended(checked_cancel(w.stage, report, {w, rt}), w.original, w)
  end

  # The configuration the resource runs: the candidate under test, the original otherwise.
  defp running(%{stage: :testing} = w), do: w.candidate
  defp running(%{original: nil} = w), do: %{spec: w.spec, config: w.config}
  defp running(w), do: w.original

  defp accepted({:error, _diagnostics}, _spec, w), do: w

  defp accepted({:ok, candidate}, spec, w),
    do: answered(ConfigEdit.accept(w.rt, candidate), {spec, candidate}, w)

  defp answered({:error, diagnostics}, {spec, candidate}, w) do
    for %Logex.Diagnostic{line: line, message: message} <- diagnostics,
        do:
          claimed(
            line,
            message,
            %{spec: w.spec, config: w.config},
            %{spec: spec, config: candidate},
            w.rt
          )

    w
  end

  defp answered({:ok, edit, forecast}, {spec, candidate}, w) do
    {_edit, _rt, report} = ConfigEdit.test(edit, w.rt)
    assert report == forecast

    for {:held, global, _value} <- forecast,
        do: reach(held_kind(global, {w.spec, w.config}), true)

    %{
      w
      | edit: edit,
        stage: :accepted,
        candidate: %{spec: spec, config: candidate},
        original: %{spec: w.spec, config: w.config},
        restarted: false
    }
  end

  defp switched({edit, rt, report}, stage, started, w) do
    for {:hold_undone, _path, _value} <- report, do: reach(:hold_undone, true)
    rt = checked(report, started, {w, rt})
    %{w | edit: edit, stage: stage, rt: rt, scanned: true, untraced: %{}}
  end

  defp checked_cancel(:accepted, [], {w, rt}), do: {rt, w.scanned}
  defp checked_cancel(_stage, report, {w, rt}), do: {checked(report, w.original, {w, rt}), true}

  defp ended({rt, scanned}, kept, w),
    do: %{
      w
      | rt: rt,
        edit: nil,
        stage: nil,
        spec: kept.spec,
        config: kept.config,
        candidate: nil,
        original: nil,
        scanned: scanned,
        restarted: false,
        untraced: %{}
    }

  # ---- the oracles -----------------------------------------------------------------------

  # After a step that starts `started`: each held point reads its value after a cycle, but
  # one left as it is; no var_output a rung reads is started at its point's value; and
  # each point copied out frozen and not reported keeps its value.
  defp checked(report, started, {w, rt}) do
    {after_cycle, _outputs, _events} = Runtime.cycle(rt, 10, %{"pb" => 1})
    held = for {:held, global, value} <- report, into: %{}, do: {global, value}
    left = left_as_is(w.restarted, started, w)

    for {global, value} <- held, global not in left do
      assert Runtime.get!(after_cycle, global) == value, "#{global} held: #{inspect(report)}"
    end

    reach(:left_as_is, Enum.any?(Map.keys(held), &(&1 in left)))

    for {:holds, path, _value} <- report do
      reach(:holds, true)
      [instance, member] = String.split(path, ".", parts: 2)
      version = version_of(started.spec, instance)
      assert read_line(version.reads, member) == nil, "#{path} is read: #{inspect(report)}"
    end

    added = for {:added, global, _value} <- report, do: global

    for {point, value} <- w.untraced, not held?(held, point) do
      reach(:untraced, true)
      assert Runtime.get!(after_cycle, point) == value, "#{point}: #{inspect(report)}"
    end

    for point <- frozen_points(started.spec),
        not held?(held, point),
        not is_map_key(w.untraced, point),
        point not in added,
        w.scanned do
      reach(:frozen_kept, true)

      assert Runtime.get!(after_cycle, point) == Runtime.get!(w.rt, point),
             "#{point} moved unreported: #{inspect(report)}"
    end

    after_cycle
  end

  # At a test of a resource no cycle ran since its last start or restart: each point an
  # instance the candidate retypes copies out frozen, with the value a cycle of no edit
  # gives it, which an untest with no restart between leaves it to take.
  defp untraced(true, _w), do: %{}

  defp untraced(false, %{original: %{spec: spec}, candidate: candidate} = w) do
    {unedited, _outputs, _events} = Runtime.cycle(w.rt, 10, %{"pb" => 1})

    for {instance, member, global} <- spec.conns,
        type_of(candidate.spec, instance) != type_of(spec, instance),
        point <- frozen(member, global, version_of(spec, instance).writes),
        into: %{},
        do: {point, Runtime.get!(unedited, point)}
  end

  # The points a kept instance's own source a rung reads drives, after a restart since
  # accept: no switch starts its var_output, and it is left as it is.
  defp left_as_is(false, _started, _w), do: []

  defp left_as_is(true, %{spec: spec}, w) do
    other = other_side(spec, w)

    for {instance, member, global} <- spec.conns,
        {instance, member, global} in other.conns,
        type_of(other, instance) == type_of(spec, instance),
        read_line(version_of(spec, instance).reads, member) != nil,
        point <- [global | frozen(member, global, MapSet.new())],
        do: point
  end

  defp other_side(spec, %{original: %{spec: spec}} = w), do: w.candidate.spec
  defp other_side(_spec, w), do: w.original.spec

  defp type_of(spec, instance),
    do: Enum.find_value(spec.instances, &type_of_named(&1, instance))

  defp type_of_named(%{name: name, type: type}, name), do: type
  defp type_of_named(_other, _name), do: nil

  defp held?(held, point),
    do: is_map_key(held, point) or is_map_key(held, hd(String.split(point, "[")))

  # Each point a connection copies out frozen: its global, an element's by its name, where
  # its var_output is unwritten; for `o` wired whole, each element of `la` whose element is.
  defp frozen_points(spec),
    do:
      for(
        {instance, member, global} <- spec.conns,
        point <- frozen(member, global, version_of(spec, instance).writes),
        do: point
      )

  defp frozen("o", "la", writes),
    do: for(k <- 0..2, not written?(writes, "o[#{k}]"), do: "la[#{k}]")

  defp frozen(member, global, writes), do: unwritten(written?(writes, member), global)

  defp unwritten(true, _global), do: []
  defp unwritten(false, global), do: [global]

  defp written?(writes, "o"), do: Enum.any?(writes, &String.starts_with?(&1, "o["))

  defp written?(writes, "o[" <> _ = element),
    do: MapSet.member?(writes, element) or MapSet.member?(writes, "o[*]")

  defp written?(writes, member), do: MapSet.member?(writes, member)

  # The line of the first rung that reads a var_output: a scalar by its own reads, an
  # element by its own or any element's, `o` whole by any of its elements'.
  defp read_line(reads, "o"),
    do: first(for {"o[" <> _, {line, _text}} <- reads, do: line)

  defp read_line(reads, "o[" <> _ = element),
    do: first(for key <- [element, "o[*]"], {line, _text} <- [Map.get(reads, key)], do: line)

  defp read_line(reads, member),
    do: first(for {line, _text} <- [Map.get(reads, member)], do: line)

  defp first([]), do: nil
  defp first(lines), do: Enum.min(lines)

  defp rung_at(reads, line),
    do: Enum.find_value(reads, &text_at(&1, line))

  defp text_at({_key, {line, text}}, line), do: text
  defp text_at(_other, _line), do: nil

  defp version_of(spec, instance),
    do: spec.types[Enum.find(spec.instances, &(&1.name == instance)).type]

  # What a forecast's held global was in the configuration running: driven, copied out
  # frozen through a connection, or wired from none.
  defp held_kind(global, {spec, _config}) do
    array = hd(String.split(global, "["))
    wires = for {i, m, t} <- spec.conns, t in [global, array], do: {i, m, t}
    held_from(Enum.any?(wires, &drives?(spec, &1)), wires)
  end

  defp held_from(true, _wires), do: :held_347
  defp held_from(false, []), do: :held_newly_wired
  defp held_from(false, _wires), do: :held_rewired

  # A connection of the configuration stopped drives `global`: its var_output written, an
  # array's whole where any element is.
  defp drives?(spec, {instance, member, _target}),
    do: written?(version_of(spec, instance).writes, member)

  # ---- a refusal's claim ------------------------------------------------------------------

  @read ~r/\A`(\w+)\.([\w\[\]]+)`(?: \(line (\d+) of the running configuration\))? is a var_output no rung of `(\w+)` writes and line (\d+) of `\w+` reads, wired to `([\w\[\]]+)`, a global (the candidate holds|the candidate stops driving|an untest holds|only the candidate drives): holding it would change what that rung gives, so a held point is wired to a var_output a rung reads only with a restart\z/
  @unrun ~r/\A`(\w+)\.([\w\[\]]+)`(?: \(line (\d+) of the running configuration\))? is a var_output no rung of `(\w+)` writes and line (\d+) of `\w+` reads, wired to `([\w\[\]]+)`, a global (the candidate holds|the candidate stops driving|an untest holds|only the candidate drives), and holds (\d+|\[[\d, ]+\]) where `[\w\[\]]+` holds (\d+|\[[\d, ]+\]) until `\w+` first runs after a start or a restart: holding it now would change what that rung gives, so the edit is accepted only once `\w+` has run, or with a restart\z/
  @fan ~r/\A`(\w+)\.([\w\[\]]+)`(?: \(line (\d+) of the running configuration\))? is a var_output no rung of `(\w+)` writes, wired to `([\w\[\]]+)`, a global (the candidate holds|the candidate stops driving|an untest holds|only the candidate drives), and to `([\w\[\]]+)`: holding it would move `[\w\[\]]+`, so a held point is wired to a var_output that drives another point only with a restart\z/

  defp claimed(line, message, original, candidate, rt),
    do:
      claim(
        {Regex.run(@read, message), Regex.run(@unrun, message), Regex.run(@fan, message)},
        {line, message},
        {original, candidate},
        rt
      )

  defp claim({[_ | parts], nil, nil}, at, configs, _rt) do
    [instance, member, running, type, read, global, how] = padded(parts, 7)
    {started, stopped} = sides(running, configs)
    wire!({instance, member, global}, {running, at}, {started, stopped}, how)
    version = version_of(started.spec, instance)
    assert started.spec.instances |> Enum.find(&(&1.name == instance)) |> Map.get(:type) == type
    assert read_line(version.reads, member) == String.to_integer(read), elem(at, 1)
    reach(read_kind(member, rung_at(version.reads, String.to_integer(read))), true)
    reach(:read_untest, running != "")
  end

  defp claim({nil, [_ | parts], nil}, at, configs, rt) do
    [instance, member, running, _type, read, global, how, was, value] = padded(parts, 9)
    {started, stopped} = sides(running, configs)
    wire!({instance, member, global}, {running, at}, {started, stopped}, how)
    version = version_of(started.spec, instance)
    assert read_line(version.reads, member) == String.to_integer(read), elem(at, 1)
    # A kept instance's own connection, both configurations making it.
    assert {instance, member, global} in stopped.spec.conns, elem(at, 1)

    assert Enum.find(stopped.spec.instances, &(&1.name == instance)).type ==
             Enum.find(started.spec.instances, &(&1.name == instance)).type

    assert inspect(host(env_value(rt.instances[instance].env, member))) == was, elem(at, 1)
    assert inspect(Runtime.get!(rt, global)) == value, elem(at, 1)
    assert was != value
    reach(:unrun, true)
  end

  defp claim({nil, nil, [_ | parts]}, at, configs, _rt) do
    [instance, member, running, _type, global, how, other] = padded(parts, 7)
    {started, stopped} = sides(running, configs)
    wire!({instance, member, global}, {running, at}, {started, stopped}, how)

    own = connection(started.spec, {instance, member, global})

    others =
      for {i, m, t} <- started.spec.conns,
          i == instance,
          {i, m, t} != own,
          point <- fanned(member, {m, t}),
          do: point

    assert other in others, elem(at, 1)
    reach(:fan, true)
    reach(:fan_element, String.contains?(member <> other, "["))
    reach(:fan_untest, running != "")
  end

  defp claim(_none, {_line, message}, _configs, _rt), do: flunk("an unknown refusal: #{message}")

  defp padded(parts, n), do: parts ++ List.duplicate("", n - length(parts))

  # The candidate's refusal names its line; the running configuration's, which an untest
  # holds, its line in the running configuration.
  defp sides("", {original, candidate}), do: {candidate, original}
  defp sides(_line, {original, candidate}), do: {original, candidate}

  # The connection the refusal names is the configuration started's, of a var_output its
  # program does not write, its global held as the refusal says.
  defp wire!({instance, member, global}, {running, {line, message}}, {started, stopped}, how) do
    conn = connection(started.spec, {instance, member, global})
    assert conn != nil, message
    assert configured_line(started.config, conn) == line_of(running, line), message
    refute written?(version_of(started.spec, instance).writes, member), message
    assert held_how(stopped.spec, global, how), message
  end

  defp line_of("", line), do: line
  defp line_of(running, _line), do: String.to_integer(running)

  defp configured_line(config, connected),
    do: Enum.find_value(config.connections, &line_connecting(&1, connected))

  defp line_connecting(
         %{instance: instance, member: member, to: global, line: line},
         {instance, member, global}
       ),
       do: line

  defp line_connecting(_other, _connected), do: nil

  # The connection of `member`, or of its array wired whole for an element `la[k]`.
  defp connection(spec, {instance, member, global}),
    do:
      Enum.find(spec.conns, fn {i, m, t} ->
        {i, m, t} == {instance, member, global} or
          ({i, m, t} == {instance, "o", "la"} and member =~ ~r/\Ao\[\d\]\z/ and
             global == "la" <> String.trim_leading(member, "o"))
      end)

  defp held_how(stopped, global, how)
       when how in ["the candidate stops driving", "only the candidate drives"],
       do: stopped_drives?(stopped, global)

  defp held_how(stopped, global, _how), do: not stopped_drives?(stopped, global)

  defp stopped_drives?(spec, global) do
    array = hd(String.split(global, "["))

    Enum.any?(spec.conns, fn {i, m, t} ->
      t in [global, array] and written?(version_of(spec, i).writes, m)
    end)
  end

  # The point another connection of the instance drives from the holder's storage.
  defp fanned(member, {member, t}), do: [t]
  defp fanned("o", {"o[" <> _, t}), do: [t]
  defp fanned("o[" <> k, {"o", "la"}), do: ["la[" <> k]
  defp fanned(_member, _other), do: []

  defp env_value(env, "o[" <> k),
    do: elem(env["o"], String.to_integer(String.trim_trailing(k, "]")))

  defp env_value(env, member), do: env[member]

  defp host(value) when is_tuple(value), do: Tuple.to_list(value)
  defp host(value), do: value

  defp read_kind("o", _text), do: :read_whole
  defp read_kind(_member, text), do: Map.fetch!(@read_kinds, text)

  defp reach(name, true),
    do: Process.put(:hw_reach, MapSet.put(Process.get(:hw_reach, MapSet.new()), name))

  defp reach(_name, _false), do: :ok
end
