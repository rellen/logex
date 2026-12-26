defmodule Logex.RetainEditTest do
  # M6-7 (docs/organisation.md §4.9 and §4.13, decisions 270, 277, 278 and 302): an online
  # edit that adds or takes away `retain` on a program's tags, members, arrays and instances
  # reports `:retain_added` or `:retain_removed` by path, with the value the path holds,
  # and writes nothing; the next warm restart and the next store write follow the program
  # running; and a crash while a candidate is tested, then a fresh start with the original
  # configuration, meets the candidate's store by decision 277's matching.
  use ExUnit.Case, async: true

  alias Logex.{Configuration, Edit, Retain, Runner, Runtime}
  alias Logex.IO.Sim
  alias Logex.Runner.Clock.Manual

  @moduletag :tmp_dir
  @moduletag capture_log: true

  defp compiled(source, types \\ []) do
    {:ok, program} = Logex.compile(source, name: "p", types: types)
    program
  end

  # A program scanned `n` times with `go` high, each scan 10 ms on.
  defp scanned(program, n) do
    state = Runtime.put_inputs(program, Runtime.instance(program), %{"go" => 1})

    Enum.reduce(1..n, state, fn _, state ->
      {_outputs, state} = Runtime.scan(program, state, 10)
      state
    end)
  end

  defp kinds(report), do: for({kind, path, _value} <- report, do: {kind, path})

  @plain """
  var_input go bool
  var Q1count dint
  var_output Q2lamp bool
  var Q3lim int[3] 1 2 3
  var Q4t1 ton
  xic go move 5 count
  xic go ote lamp
  xic go ton t1 100
  """

  defp plain(count, lamp \\ "", lim \\ "", t1 \\ ""),
    do:
      compiled(
        String.replace(@plain, ["Q1", "Q2", "Q3", "Q4"], fn
          "Q1" -> count
          "Q2" -> lamp
          "Q3" -> lim
          "Q4" -> t1
        end)
      )

  describe "a program's tags (decisions 278 and 302)" do
    test "an edit that only changes a tag's qualifier reports it by path, with the value it " <>
           "holds, and writes nothing; untest reports the reverse, assemble and cancel neither" do
      running = plain("", "retain ")
      candidate = plain("retain ", "", "retain ", "retain ")
      state = scanned(running, 3)

      expected_test = [
        {:retain_added, "count", 5},
        {:retain_added, "lim", [1, 2, 3]},
        # Decision 329: an instance's value as the image keeps it, its `last` left out.
        {:retain_added, "t1", Map.delete(state.env["t1"], "last")},
        {:retain_removed, "lamp", 1}
      ]

      {:ok, edit, forecast} = Edit.accept(running, candidate, state)
      assert forecast == expected_test

      {edit, tested, report} = Edit.test(edit, state)
      assert report == expected_test
      # Nothing written: the state as the step found it but for the switch's own mark.
      assert tested == %{state | switched: true}

      {edit, untested, report} = Edit.untest(edit, tested)

      assert report ==
               Enum.sort(
                 for {kind, path, value} <- expected_test,
                     do: {swapped(kind), path, value}
               )

      assert untested == tested

      # Cancel from an untest prunes nothing here and reports no qualifier.
      assert {^running, ^untested, []} = Edit.cancel(edit, untested)

      # Assemble from a test reports none either: the switch has said it.
      {:ok, edit, _forecast} = Edit.accept(running, candidate, state)
      {edit, tested, _report} = Edit.test(edit, state)
      assert {^candidate, ^tested, []} = Edit.assemble(edit, tested)
    end

    test "`non_retain` and no qualifier are one: a report only where `retain` comes or goes" do
      for from <- ["", "retain ", "non_retain "], to <- ["", "retain ", "non_retain "] do
        running = plain(from, from, from, from)
        candidate = plain(to, to, to, to)
        state = scanned(running, 1)
        {:ok, _edit, report} = Edit.accept(running, candidate, state)

        expected = expected_kinds(from, to)

        assert Enum.uniq(for({kind, _, _} <- report, do: kind)) == expected, inspect({from, to})
        assert length(report) == 4 * length(expected)
      end
    end

    test "a qualifier changed with the type is refused for the type alone; a tag the " <>
           "candidate adds retained is `:added` alone" do
      running = plain("")
      state = scanned(running, 1)

      retyped =
        compiled(String.replace(@plain, "var Q1count dint", "var retain count int") |> blank())

      assert {:error, [diagnostic]} = Edit.accept(running, retyped, state)

      assert diagnostic.message ==
               "`count` is a dint in the running program and an int in the candidate: a " <>
                 "tag's type changes only with a restart"

      added = compiled("var retain spare dint 4\n" <> blank(@plain) <> "xic go move 1 spare\n")
      {:ok, _edit, report} = Edit.accept(running, added, state)
      assert report == [{:added, "spare", 4}]
    end

    test "the next warm restart and the image follow the program running at each stage" do
      running = plain("")
      candidate = plain("retain ")
      state = scanned(running, 2)
      {:ok, edit, _forecast} = Edit.accept(running, candidate, state)

      kept = fn edit, state ->
        program = Edit.running(edit)
        warm = Runtime.restart(program, state, :warm)
        {warm.env["count"], Map.has_key?(Runtime.retained(program, state).values, "count")}
      end

      assert kept.(edit, state) == {0, false}
      {edit, tested, _} = Edit.test(edit, state)
      assert kept.(edit, tested) == {5, true}
      {edit, untested, _} = Edit.untest(edit, tested)
      assert kept.(edit, untested) == {0, false}
      {edit, tested, _} = Edit.test(edit, untested)
      {kept_program, assembled, _} = Edit.assemble(edit, tested)
      assert Runtime.restart(kept_program, assembled, :warm).env["count"] == 5
    end
  end

  # The blocks: `latch` counts while its input is high; `cell` holds one and an array of
  # two; the program holds a cell and an array of two cells.
  defp latch(q \\ "", s \\ ""),
    do:
      Logex.compile("function_block latch\nvar_input #{s}s bool\nvar #{q}k dint\nxic s add k 1 k",
        name: "latch"
      )
      |> elem(1)

  defp cell(latch, l \\ ""),
    do:
      Logex.compile(
        "function_block cell\nvar_input go bool\nvar #{l}l latch\nvar ws latch[2]\n" <>
          "cal l go\ncal ws[0] go\ncal ws[1] go",
        name: "cell",
        types: [latch]
      )
      |> elem(1)

  defp holding(cell, c \\ ""),
    do:
      compiled(
        "var_input go bool\nvar #{c}c cell\nvar hs cell[2]\ncal c go\ncal hs[0] go\ncal hs[1] go",
        [cell]
      )

  describe "members, at depth, and arrays of instances (decisions 259, 270 and 310)" do
    test "a block's own member marked: each instance's member by path, an array of " <>
           "instances' by `[*]`, its value a list of each element's" do
      running = holding(cell(latch()))
      candidate = holding(cell(latch("retain ")))
      state = scanned(running, 3)
      {:ok, edit, forecast} = Edit.accept(running, candidate, state)

      assert forecast == [
               {:retain_added, "c.l.k", 3},
               {:retain_added, "c.ws[*].k", [3, 3]},
               {:retain_added, "hs[*].l.k", [3, 3]},
               {:retain_added, "hs[*].ws[*].k", [[3, 3], [3, 3]]}
             ]

      {_edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      assert tested == %{state | switched: true}
    end

    # M6-7's review: a `[*]` value is each element's in the elements' order, an array of
    # two dimensions a list of its rows, the rightmost subscript fastest; only some
    # elements scanned, so that an order or a row read wrongly shows.
    test "a `[*]` value lists each element's in the elements' order, a 2-D array's by rows" do
      gates = fn q ->
        compiled(
          "var_input go bool\nvar #{q}gs latch[2,3]\ncal gs[0,0] go\ncal gs[1,2] go",
          [latch()]
        )
      end

      running = gates.("")
      state = scanned(running, 2)

      marked = compiled(running.source, [latch("retain ")])
      {:ok, edit, forecast} = Edit.accept(running, marked, state)
      assert forecast == [{:retain_added, "gs[*].k", [[2, 0, 0], [0, 0, 2]]}]
      {_edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      assert tested == %{state | switched: true}

      {:ok, _edit, forecast} = Edit.accept(running, gates.("retain "), state)
      [one, zero] = [%{"k" => 2, "s" => 1}, %{"k" => 0, "s" => 0}]
      assert forecast == [{:retain_added, "gs", [[one, zero, zero], [zero, zero, one]]}]

      halves = fn latch ->
        compiled("var_input go bool\nvar hs cell[2]\ncal hs[1] go", [cell(latch)])
      end

      running = halves.(latch())

      {:ok, _edit, forecast} =
        Edit.accept(running, halves.(latch("retain ")), scanned(running, 3))

      assert forecast == [
               {:retain_added, "hs[*].l.k", [0, 3]},
               {:retain_added, "hs[*].ws[*].k", [[0, 0], [3, 3]]}
             ]
    end

    test "an instance marked whole is one path, its value its map" do
      running = holding(cell(latch()))
      candidate = holding(cell(latch()), "retain ")
      state = scanned(running, 1)
      {:ok, _edit, forecast} = Edit.accept(running, candidate, state)
      # Decision 329: as the image keeps it, the array of instances inside a list.
      one = %{"k" => 1, "s" => 1}
      assert forecast == [{:retain_added, "c", %{"go" => 1, "l" => one, "ws" => [one, one]}}]
    end

    test "a member only one version of a block declares is in no change: the instance " <>
           "is reported member by member" do
      {:ok, wide} =
        Logex.compile(
          "function_block latch\nvar_input s bool\nvar k dint\nvar m dint\nxic s add k 1 k",
          name: "latch"
        )

      running = compiled("var_input go bool\nvar s1 latch\ncal s1 go", [latch()])
      candidate = compiled("var_input go bool\nvar retain s1 latch\ncal s1 go", [wide])
      state = scanned(running, 2)
      {:ok, _edit, forecast} = Edit.accept(running, candidate, state)

      assert forecast == [
               {:added, "s1.m", 0},
               {:retain_added, "s1.k", 2},
               {:retain_added, "s1.s", 1}
             ]

      # And back: the member the running version lacks stays out of the change.
      {:ok, _edit, forecast} = Edit.accept(candidate, running, scanned(candidate, 2))
      assert kinds(forecast) == [{:retain_removed, "s1.k"}, {:retain_removed, "s1.s"}]
    end

    test "a mark moved between an instance and its members reports only the paths whose " <>
           "retention it changes, and one that keeps them nothing" do
      state = scanned(holding(cell(latch())), 1)
      running = holding(cell(latch()), "retain ")
      candidate = holding(cell(latch("retain ")))
      {:ok, _edit, forecast} = Edit.accept(running, candidate, state)

      assert kinds(forecast) ==
               [
                 {:retain_removed, "c.go"},
                 {:retain_removed, "c.l.s"},
                 {:retain_removed, "c.ws[*].s"},
                 {:retain_added, "hs[*].l.k"},
                 {:retain_added, "hs[*].ws[*].k"}
               ]
               |> Enum.sort()

      # `l` retained whole by its line, or by each of its members' lines: the same leaves,
      # whatever `retained` spells them, so only the array `ws` the second marks too.
      running = holding(cell(latch(), "retain "))
      candidate = holding(cell(latch("retain ", "retain ")))
      assert running.retained == ["c.l", "hs[*].l"]
      assert "c.l.k" in candidate.retained and "c.l" not in candidate.retained
      {:ok, _edit, forecast} = Edit.accept(running, candidate, scanned(running, 1))
      assert kinds(forecast) == [{:retain_added, "c.ws"}, {:retain_added, "hs[*].ws"}]
    end
  end

  # Decision 329 (the maintainer, 2026-10-31): the value of a path that holds an instance,
  # at any depth, is exactly what the retained image keeps of it: the members its type
  # declares, each timer's `last` left out, and nothing the type does not declare.
  defp timed_latch(q \\ "", t \\ ""),
    do:
      Logex.compile(
        "function_block latch\nvar_input s bool\nvar #{q}k dint\nvar #{t}t ton\n" <>
          "xic s add k 1 k\nxic s ton t 100",
        name: "latch"
      )
      |> elem(1)

  defp timed(latch, q \\ ""),
    do:
      compiled(
        "var_input go bool\nvar #{q}s1 latch\nvar #{q}ts ton[2]\nvar #{q}hs latch[2]\n" <>
          "cal s1 go\nton ts[0] 50\ncal hs[1] go",
        [latch]
      )

  # A reported value laid out as the image's values, each leaf by its path: a map by its
  # members, a list of maps by its elements' subscripts, a list of rows by both, and any
  # other value a leaf, an elementary array's list among them.
  defp laid(path, %{} = map), do: Enum.flat_map(map, fn {k, v} -> laid(path <> "." <> k, v) end)

  defp laid(path, [%{} | _] = elements),
    do: elements |> Enum.with_index() |> Enum.flat_map(fn {v, i} -> laid("#{path}[#{i}]", v) end)

  defp laid(path, [[%{} | _] | _] = rows),
    do:
      for(
        {row, i} <- Enum.with_index(rows),
        {v, j} <- Enum.with_index(row),
        leaf <- laid("#{path}[#{i},#{j}]", v),
        do: leaf
      )

  defp laid(path, value), do: [{path, value}]

  defp image_of(program, state),
    do: Map.new(Runtime.retained(program, state).values, fn {path, {_type, v}} -> {path, v} end)

  describe "an instance's value, as the image keeps it (decision 329)" do
    test "a built-in instance, a block's instance holding a timer and arrays of each, " <>
           "marked whole: no `last` at any depth, exactly the image's leaves" do
      running = timed(timed_latch())
      candidate = timed(timed_latch(), "retain ")
      state = scanned(running, 2)
      {:ok, edit, forecast} = Edit.accept(running, candidate, state)

      timing = %{"acc" => 10, "dn" => 0, "en" => 1, "tt" => 1}
      idle = %{"acc" => 0, "dn" => 0, "en" => 0, "tt" => 0}
      at = fn timer, pre -> Map.put(timer, "pre", pre) end

      assert forecast == [
               {:retain_added, "hs",
                [
                  %{"k" => 0, "s" => 0, "t" => at.(idle, 100)},
                  %{"k" => 2, "s" => 1, "t" => at.(timing, 100)}
                ]},
               {:retain_added, "s1", %{"k" => 2, "s" => 1, "t" => at.(timing, 100)}},
               {:retain_added, "ts", [at.(timing, 50), at.(idle, 0)]}
             ]

      # The state holds every `last`; the report none.
      assert state.env["s1"]["t"]["last"] == 20
      assert elem(state.env["ts"], 0)["last"] == 20

      {edit, tested, report} = Edit.test(edit, state)
      assert report == forecast
      assert tested == %{state | switched: true}

      # Each reported value, laid out leaf by leaf, is the candidate's image, exactly.
      laid = Map.new(for {_kind, path, value} <- report, leaf <- laid(path, value), do: leaf)
      assert laid == image_of(candidate, tested)

      # And untest's, the original's, the same values the other way.
      {_edit, _untested, report} = Edit.untest(edit, tested)
      assert report == for({_kind, path, value} <- forecast, do: {:retain_removed, path, value})
    end

    test "a `[*]` path whose member is a timer lists each element's without its `last`, " <>
           "and a block's timer member alone is its map without it" do
      running = timed(timed_latch())
      candidate = timed(timed_latch("", "retain "))
      state = scanned(running, 3)
      {:ok, _edit, forecast} = Edit.accept(running, candidate, state)

      timer = fn acc, en, pre ->
        %{"acc" => acc, "dn" => 0, "en" => en, "tt" => en, "pre" => pre}
      end

      assert forecast == [
               {:retain_added, "hs[*].t", [timer.(0, 0, 100), timer.(20, 1, 100)]},
               {:retain_added, "s1.t", timer.(20, 1, 100)}
             ]

      # A 2-D array of a block's instances holding a timer: rows of maps, none a `last`.
      grid = fn q ->
        compiled("var_input go bool\nvar #{q}gs latch[2,2]\ncal gs[1,0] go", [timed_latch()])
      end

      state = scanned(grid.(""), 2)
      {:ok, _edit, forecast} = Edit.accept(grid.(""), grid.("retain "), state)
      off = %{"k" => 0, "s" => 0, "t" => timer.(0, 0, 100)}
      on = %{"k" => 2, "s" => 1, "t" => timer.(10, 1, 100)}
      assert forecast == [{:retain_added, "gs", [[off, off], [on, off]]}]
    end

    test "what the instance holds that its type does not declare is left out, as the " <>
           "image leaves it, and stays in the state" do
      running = timed(timed_latch())
      candidate = timed(timed_latch(), "retain ")
      state = scanned(running, 2)
      left = put_in(state.env["s1"]["zz"], 9)
      {:ok, edit, forecast} = Edit.accept(running, candidate, left)
      assert {:retain_added, "s1", value} = List.keyfind(forecast, "s1", 1)
      refute Map.has_key?(value, "zz")

      assert value == %{"k" => 2, "s" => 1, "t" => Map.delete(state.env["s1"]["t"], "last")}

      {_edit, tested, _report} = Edit.test(edit, left)
      assert tested.env["s1"]["zz"] == 9
    end

    test "a configuration's instance: a timer's value without its `last`, by the " <>
           "instance's name" do
      source = fn q ->
        {:ok, pump} =
          Logex.compile("var_input run bool\nvar #{q}t ton\nxic run ton t 500", name: "pump")

        {:ok, config} =
          Configuration.compile(
            "plant",
            "task fast interval 10 priority 1\nvar_global run_i bool at panel.i.0\n" <>
              "program p1 pump with fast\n  p1.run run_i\n",
            %{"pump" => pump}
          )

        config
      end

      runtime =
        Enum.reduce(1..3, Runtime.start(source.("")), fn _, rt ->
          elem(Runtime.cycle(rt, 10, %{"run_i" => 1}), 0)
        end)

      {:ok, edit, forecast} = Configuration.Edit.accept(runtime, source.("retain "))

      assert forecast == [
               {:retain_added, "p1.t",
                %{"acc" => 20, "dn" => 0, "en" => 1, "pre" => 500, "tt" => 1}}
             ]

      {_edit, _tested, report} = Configuration.Edit.test(edit, runtime)
      assert report == forecast
    end
  end

  describe "the cost (M6-7)" do
    # Reductions of `fun` in a process of its own, its heap big enough that the collector
    # does not run during it.
    defp reductions(fun) do
      parent = self()

      {_pid, ref} =
        :erlang.spawn_opt(
          fn ->
            {:reductions, a} = Process.info(self(), :reductions)
            fun.()
            {:reductions, b} = Process.info(self(), :reductions)
            send(parent, {:reductions, b - a})
          end,
          [:monitor, min_heap_size: 8_000_000]
        )

      receive do
        {:reductions, r} ->
          receive do
            {:DOWN, ^ref, _, _, _} -> r
          end
      end
    end

    defp sized(n, q),
      do:
        compiled(
          "var_input go bool\n" <>
            Enum.map_join(1..n, "", &"var #{q}c#{&1} dint\nvar #{q}l#{&1} latch\n") <>
            Enum.map_join(1..n, "", &"xic go add c#{&1} 1 c#{&1}\ncal l#{&1} go\n"),
          [latch()]
        )

    test "an edit's reports of retention grow linearly in the paths it changes" do
      [small, large] =
        for n <- [16, 64] do
          {running, candidate} = {sized(n, ""), sized(n, "retain ")}
          state = scanned(running, 1)
          {:ok, edit, forecast} = Edit.accept(running, candidate, state)
          assert length(forecast) == 2 * n

          {reductions(fn -> Edit.accept(running, candidate, state) end),
           reductions(fn -> Edit.test(edit, state) end)}
        end

      assert elem(large, 0) < 4.6 * elem(small, 0)
      assert elem(large, 1) < 4.6 * elem(small, 1)
    end

    # A plan of no retained path pays one clause a switch: an edit of programs that mark
    # nothing and one of programs that mark every line `non_retain`, which retain nothing,
    # switch at the same cost. (Their accepts differ, as at the parent, in the programs'
    # own checks.) Held equal until decision 357, a bound since: the marked edit's switch
    # costs no more than the unmarked one's. Since RV-7's review the two are counted one
    # after the other nine times and the least of their differences held, the difference
    # within one state of the VM's, which moves a count by a few reductions as other tests
    # run (`retain_configuration_test.exs`'s paired/2). No mutant moves one side alone: the
    # bound states the rule more than it guards it, and is kept so (decision 463).
    test "an edit of programs that retain nothing pays nothing for the qualifiers" do
      state = scanned(sized(16, ""), 1)
      {:ok, edit, _} = Edit.accept(sized(16, ""), sized(16, ""), state)
      marked = sized(16, "non_retain ")
      {:ok, marked_edit, _} = Edit.accept(marked, marked, state)

      {marked, unmarked} =
        Enum.min_by(
          for _ <- 1..9 do
            {reductions(fn -> Edit.test(marked_edit, state) end),
             reductions(fn -> Edit.test(edit, state) end)}
          end,
          fn {a, b} -> a - b end
        )

      assert marked <= unmarked, "marked #{marked}, unmarked #{unmarked}"
    end
  end

  # A box counter in a configuration: the original keeps its lamp and not its count, the
  # candidate its count and not its lamp.
  @tally """
  var_input eye bool
  var_external total_boxes dint
  var_output QLlamp bool
  var QBboxes ctu
  var e bool

  xic eye ctu boxes 1000
  xic eye ons e add total_boxes 1 total_boxes
  xic eye otl lamp
  """

  @plant """
  task fast interval 10 priority 1
  var_global eye_1 bool at panel.i.0
  var_global lamp_q bool at panel.q.0
  var_global QTtotal_boxes dint 0
  program t1 tally with fast
    t1.eye eye_1
    t1.lamp lamp_q
  """

  defp configured(boxes, lamp, total) do
    {:ok, tally} =
      Logex.compile(String.replace(@tally, ["QL", "QB"], &%{"QL" => lamp, "QB" => boxes}[&1]),
        name: "tally"
      )

    {:ok, config} =
      Configuration.compile("plant", String.replace(@plant, "QT", total), %{"tally" => tally})

    config
  end

  defp original, do: configured("", "retain ", "retain ")
  defp candidate, do: configured("retain ", "", "retain ")

  describe "a configuration's instances (decision 302's form)" do
    test "an instance's paths are reported by the instance's name beside a global's" do
      runtime =
        Enum.reduce([0, 1, 0, 1], Runtime.start(original()), fn eye, rt ->
          elem(Runtime.cycle(rt, 10, %{"eye_1" => eye}), 0)
        end)

      both = configured("retain ", "", "")
      {:ok, edit, forecast} = Configuration.Edit.accept(runtime, both)

      assert [
               {:retain_added, "t1.boxes", %{"cv" => 2, "q" => 0}},
               {:retain_removed, "t1.lamp", 1},
               {:retain_removed, "total_boxes", 2}
             ] = forecast

      {_edit, tested, report} = Configuration.Edit.test(edit, runtime)
      assert report == forecast

      for path <- ~w(t1.boxes.cv t1.lamp total_boxes lamp_q eye_1) do
        assert Runtime.get!(tested, path) == Runtime.get!(runtime, path), path
      end

      warm = Runtime.restart(tested, :warm)
      assert Enum.map(~w(t1.boxes.cv t1.lamp total_boxes), &Runtime.get!(warm, &1)) == [2, 0, 0]
    end
  end

  # ---- through the runner, on the manual clock ------------------------------------------

  # A clock started at a time a store's header names to the second, 2026-10-30T14:00:00Z.
  @wall 1_793_368_800_000

  defp rig(dir) do
    {:ok, clock} = Manual.start_link(now: @wall)
    {:ok, panel} = Sim.start_link(clock: clock)
    store = Path.join(dir, "plant.retain")

    opts = [
      configuration: original(),
      io: %{"panel" => {Sim, sim: panel}},
      clock: {Manual, clock},
      poll: 10,
      retain: store,
      retain_period: 100
    ]

    %{clock: clock, panel: panel, store: store, opts: opts}
  end

  defp pressed(%{panel: panel, clock: clock}, eyes) do
    for eye <- eyes do
      Sim.set(panel, "panel.i.0", eye)
      Manual.advance(clock, 10)
    end
  end

  # The instance's retained paths in the store as the last write left it, the writer
  # settled first.
  defp stored(rig, runner) do
    Manual.advance(rig.clock, 100)
    synced(runner)
    {image, _written} = Retain.decode!(File.read!(rig.store), {rig.store, "plant"})
    Enum.sort(Map.keys(image.instances["t1"].values))
  end

  defp synced(runner) do
    for _ <- 1..2 do
      _ = :sys.get_state(writer(runner))
      _ = :sys.get_state(runner)
    end
  end

  defp writer(runner) do
    {:links, links} = Process.info(runner, :links)

    Enum.find(links, fn pid ->
      match?(
        {:dictionary, %{"$initial_call": {Logex.Runner.Writer, :init, 1}}},
        dictionary(Process.info(pid, :dictionary))
      )
    end)
  end

  defp dictionary({:dictionary, dictionary}), do: {:dictionary, Map.new(dictionary)}
  defp dictionary(nil), do: nil

  # A trip, the panel's read failing, and a warm restart, the eye low so that nothing
  # counts and nothing latches in its first round: the count and the lamp as it keeps them.
  defp warm(rig, runner) do
    Sim.set(rig.panel, "panel.i.0", 0)
    Manual.advance(rig.clock, 10)
    Sim.fail(rig.panel, :read, {:error, :eio})
    Manual.advance(rig.clock, 10)
    assert %{status: :tripped} = Runner.status(runner)
    assert Runner.restart(runner, :warm) == :ok
    {Runner.get!(runner, "t1.boxes.cv"), Runner.get!(runner, "t1.lamp")}
  end

  defp killed(runner) do
    Process.unlink(runner)
    ref = Process.monitor(runner)
    Process.exit(runner, :kill)
    assert_receive {:DOWN, ^ref, :process, _, :killed}
  end

  defp opener_down(panel), do: down(GenServer.call(panel, :holder))

  defp down(nil), do: :ok

  defp down({pid, _device}) do
    ref = Process.monitor(pid)
    assert_receive {:DOWN, ^ref, :process, _, _}, 5000
  end

  @lamp ["lamp"]

  describe "through Logex.Runner (PLAN M6-7's Done-when)" do
    test "an edit that only changes qualifiers reports them by path and writes nothing; the " <>
           "next period's write follows the program running at each stage",
         %{tmp_dir: dir} do
      rig = rig(dir)
      {:ok, runner} = Runner.start_link(rig.opts)
      pressed(rig, [1, 0, 1])
      before = for path <- ~w(t1.boxes.cv t1.lamp total_boxes), do: Runner.get!(runner, path)
      assert before == [2, 1, 2]
      assert stored(rig, runner) == @lamp

      assert {:ok, forecast} = Runner.accept(runner, candidate())

      assert kinds(forecast) == [
               {:retain_added, "t1.boxes"},
               {:retain_removed, "t1.lamp"}
             ]

      # Accepted, the original still runs, and the period's write is its.
      assert stored(rig, runner) == @lamp

      assert {:ok, report} = Runner.test(runner)
      assert kinds(report) == kinds(forecast)

      assert for(path <- ~w(t1.boxes.cv t1.lamp total_boxes), do: Runner.get!(runner, path)) ==
               before

      boxes = stored(rig, runner)
      assert "boxes.cv" in boxes and "lamp" not in boxes

      assert {:ok, report} = Runner.untest(runner)
      assert kinds(report) == [{:retain_added, "t1.lamp"}, {:retain_removed, "t1.boxes"}]
      assert stored(rig, runner) == @lamp

      assert {:ok, []} = Runner.cancel(runner)
      assert stored(rig, runner) == @lamp

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      assert {:ok, []} = Runner.assemble(runner)
      assert stored(rig, runner) == boxes
      assert Runner.stop(runner) == :ok
    end

    test "the next warm restart follows the program running at each stage", %{tmp_dir: dir} do
      rig = rig(dir)
      {:ok, runner} = Runner.start_link(rig.opts)
      pressed(rig, [1, 0, 1])

      # Accepted, the original runs: its lamp kept, its count not.
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert warm(rig, runner) == {0, 1}
      pressed(rig, [1, 0, 1])

      assert {:ok, _report} = Runner.test(runner)
      assert warm(rig, runner) == {2, 0}
      pressed(rig, [1, 0, 1])

      assert {:ok, _report} = Runner.untest(runner)
      assert warm(rig, runner) == {0, 1}
      pressed(rig, [1, 0, 1])

      # Cancelled, the original runs on.
      assert {:ok, []} = Runner.cancel(runner)
      assert warm(rig, runner) == {0, 1}
      pressed(rig, [1, 0, 1])

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      assert {:ok, []} = Runner.assemble(runner)
      assert warm(rig, runner) == {2, 0}
      assert Runner.stop(runner) == :ok
    end

    test "a crash while a candidate is tested, then a fresh start with the original " <>
           "configuration, meets the candidate's store by decision 277's matching",
         %{tmp_dir: dir} do
      rig = rig(dir)
      {:ok, runner} = Runner.start_link(rig.opts)
      pressed(rig, [1, 0, 1])
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      pressed(rig, [0, 1, 0])
      boxes = stored(rig, runner)
      assert "boxes.cv" in boxes and "lamp" not in boxes
      written = File.read!(rig.store)
      killed(runner)
      assert File.read!(rig.store) == written

      opener_down(rig.panel)
      {:ok, runner} = Runner.start_link(rig.opts)

      # The original retains the lamp, which the store does not hold, and not the count,
      # which it does: the count dropped as unretained, the lamp started as declared.
      assert Runner.status(runner).retain.dropped == [{"t1.boxes", :unretained}]
      assert Runner.get!(runner, "t1.boxes.cv") == 0
      assert Runner.get!(runner, "t1.lamp") == 0
      assert Runner.get!(runner, "total_boxes") == 3
      assert Runner.stop(runner) == :ok
    end
  end

  # ---- a step while tripped (decision 705) -----------------------------------------------

  # The panel's read failed: the trip writes the store, and no period runs from then on.
  # The clock moved a second, so that a write made later is at another time.
  defp trip(rig, runner) do
    Sim.fail(rig.panel, :read, {:error, :eio})
    Manual.advance(rig.clock, 10)
    assert %{status: :tripped} = Runner.status(runner)
    Manual.advance(rig.clock, 1000)
  end

  # Killed, as a power cut would, and started again with `configuration`.
  defp restarted_after_kill(rig, runner, configuration) do
    killed(runner)
    opener_down(rig.panel)

    {:ok, runner} =
      Runner.start_link(Keyword.put(rig.opts, :configuration, configuration))

    runner
  end

  # The store gone, so that the next write of it is seen.
  defp removed(rig), do: File.rm!(rig.store)
  defp written?(rig), do: File.exists?(rig.store)

  # A box counter counts two boxes, and the runner trips.
  defp counted_and_tripped(dir, extra \\ []) do
    rig = rig(dir)
    rig = %{rig | opts: Keyword.merge(rig.opts, extra)}
    {:ok, runner} = Runner.start_link(rig.opts)
    pressed(rig, [1, 0, 1])
    trip(rig, runner)
    {rig, runner}
  end

  describe "an edit's step while tripped writes the store (decision 705)" do
    test "a test step writes it, so that a count newly retained survives a kill; accept " <>
           "writes none",
         %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      tripped_store = File.read!(rig.store)
      refute tripped_store =~ "t1.boxes"

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert File.read!(rig.store) == tripped_store

      :ok = Runner.subscribe(runner, [:edit, :retain])
      assert {:ok, report} = Runner.test(runner)
      assert_received {Runner, ^runner, {:edit, :test, ^report}}
      refute_received {Runner, ^runner, {:retain, _}}
      assert File.read!(rig.store) =~ "t1.boxes.cv dint 2"

      assert %{status: :tripped, retain: %{failed: nil, unknown: nil, written_at: at}} =
               Runner.status(runner)

      assert at == ~U[2026-10-30 14:00:01Z]

      runner = restarted_after_kill(rig, runner, candidate())
      assert Runner.get!(runner, "t1.boxes.cv") == 2
      # The store names the program the step left running.
      assert %{warning: nil, dropped: []} = Runner.status(runner).retain
      assert Runner.stop(runner) == :ok
    end

    test "a global newly retained by the configuration alone is written too",
         %{tmp_dir: dir} do
      unmarked = configured("", "retain ", "")
      marked = configured("", "retain ", "retain ")
      {rig, runner} = counted_and_tripped(dir, configuration: unmarked)
      refute File.read!(rig.store) =~ "total_boxes"

      assert {:ok, _forecast} = Runner.accept(runner, marked)
      assert {:ok, _report} = Runner.test(runner)

      runner = restarted_after_kill(rig, runner, marked)
      assert Runner.get!(runner, "total_boxes") == 2
      assert Runner.stop(runner) == :ok
    end

    test "an untest writes it: the store is the original's again", %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      removed(rig)
      assert {:ok, _report} = Runner.untest(runner)
      assert written?(rig)

      runner = restarted_after_kill(rig, runner, original())
      assert Runner.get!(runner, "t1.lamp") == 1
      assert %{warning: nil, dropped: []} = Runner.status(runner).retain
      assert Runner.stop(runner) == :ok
    end

    test "an assemble and a cancel from an untest write it, a cancel from the accept none",
         %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      removed(rig)
      assert {:ok, []} = Runner.cancel(runner)
      refute written?(rig)

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      assert {:ok, _report} = Runner.untest(runner)
      removed(rig)
      assert {:ok, []} = Runner.cancel(runner)
      assert written?(rig)

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      removed(rig)
      assert {:ok, []} = Runner.assemble(runner)
      assert written?(rig)

      runner = restarted_after_kill(rig, runner, candidate())
      assert Runner.get!(runner, "t1.boxes.cv") == 2
      assert Runner.stop(runner) == :ok
    end

    test "a step taken while running writes none, nor after a restart", %{tmp_dir: dir} do
      rig = rig(dir)
      {:ok, runner} = Runner.start_link(Keyword.put(rig.opts, :retain_period, 3_600_000))
      pressed(rig, [1, 0, 1])
      removed(rig)

      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      assert {:ok, _report} = Runner.untest(runner)
      assert {:ok, []} = Runner.cancel(runner)
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      assert {:ok, []} = Runner.assemble(runner)
      refute written?(rig)

      trip(rig, runner)
      assert Runner.restart(runner, :warm) == :ok
      removed(rig)
      assert {:ok, _forecast} = Runner.accept(runner, original())
      assert {:ok, _report} = Runner.test(runner)
      refute written?(rig)
      assert Runner.stop(runner) == :ok
    end

    test "a write that fails is reported as any failed write; the step is taken and " <>
           "answered all the same, the runner still tripped",
         %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      removed(rig)
      File.mkdir!(rig.store)
      :ok = Runner.subscribe(runner, [:retain])

      assert {:ok, [_ | _]} = Runner.test(runner)
      assert_received {Runner, ^runner, {:retain, {:error, reason}}}

      assert %{status: :tripped, edit: :testing, retain: %{failed: ^reason}} =
               Runner.status(runner)

      assert Runner.get!(runner, "t1.boxes.cv") == 2

      # Mended, the next step's write lands and clears it.
      File.rmdir!(rig.store)
      assert {:ok, []} = Runner.assemble(runner)
      assert %{retain: %{failed: nil}} = Runner.status(runner)
      assert File.regular?(rig.store)
      assert Runner.stop(runner) == :ok
    end

    test "with no store a step while tripped writes nothing", %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir, retain: nil, retain_period: nil)
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert {:ok, _report} = Runner.test(runner)
      assert {:ok, []} = Runner.assemble(runner)
      assert %{status: :tripped, retain: nil} = Runner.status(runner)
      refute written?(rig)
      assert Runner.stop(runner) == :ok
    end
  end

  # ---- the copy before a step's write (decision 714) ---------------------------------------

  # Every copy beside the store, and the store's own `.tmp`s left out.
  defp copies(%{store: store}), do: Enum.sort(Path.wildcard(store <> ".dropped.?"))
  defp copy(rig, n), do: rig.store <> ".dropped.#{n}"

  # The candidate accepted and tested on the tripped runner.
  defp stepped(runner, candidate) do
    assert {:ok, _forecast} = Runner.accept(runner, candidate)
    assert {:ok, _report} = Runner.test(runner)
    runner
  end

  # The count newly retained, nothing taken away.
  defp both, do: configured("retain ", "retain ", "retain ")

  defp replanted(from, to) do
    {:ok, tally} =
      Logex.compile(String.replace(@tally, ["QL", "QB"], &%{"QL" => "retain ", "QB" => ""}[&1]),
        name: "tally"
      )

    {:ok, other} =
      Logex.compile(String.replace(@tally, ["QL", "QB"], &%{"QL" => "retain ", "QB" => ""}[&1]),
        name: "other"
      )

    plant = String.replace(String.replace(@plant, "QT", "retain "), from, to)

    {:ok, config} =
      Configuration.compile("plant", plant, %{"tally" => tally, "other" => other})

    config
  end

  # Decision 714's review: what each side retains is compared before either image is made,
  # so that a step that stops retaining nothing costs no value retained.
  test "a step that changes no retention costs no more for more retained values" do
    cost = fn n ->
      {:ok, program} =
        Logex.compile("var a bool\nvar retain t ton[#{n}]\nxic a ton t[0] 5", name: "many")

      {:ok, config} =
        Configuration.compile("plant", "program p many", %{"many" => program})

      runtime = Logex.Runtime.start(config)
      state = %{retain: %{owed: nil, copy: nil}, runtime: runtime}
      {:reductions, before} = Process.info(self(), :reductions)
      assert Logex.Runner.Store.copy_owed(state, runtime) == state
      {:reductions, later} = Process.info(self(), :reductions)
      later - before
    end

    cost.(1)
    small = cost.(1_000)
    assert cost.(8_000) < 2 * small + 2_000
  end

  describe "an edit's step while tripped that stops retaining a value copies the store first " <>
             "(decision 714)" do
    test "a test step copies the store as it stood, then writes; an untest that drops the " <>
           "count the test retained copies it again",
         %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      tripped_store = File.read!(rig.store)
      assert {:ok, _forecast} = Runner.accept(runner, candidate())
      assert copies(rig) == []

      assert {:ok, _report} = Runner.test(runner)
      assert copies(rig) == [copy(rig, 1)]
      assert File.read!(copy(rig, 1)) == tripped_store
      tested = File.read!(rig.store)
      refute tested =~ "t1.lamp"

      assert %{copy: copied, failed: nil, unknown: nil} = Runner.status(runner).retain
      assert copied == copy(rig, 1)

      assert {:ok, _report} = Runner.untest(runner)
      assert copies(rig) == [copy(rig, 1), copy(rig, 2)]
      assert File.read!(copy(rig, 2)) == tested
      assert Runner.status(runner).retain.copy == copy(rig, 2)
      assert Runner.stop(runner) == :ok
    end

    test "a global newly not retained, an instance removed and one made another program " <>
           "type each copy",
         %{tmp_dir: dir} do
      for {name, candidate} <- [
            global: configured("", "retain ", ""),
            removed: replanted("t1", "t2"),
            retyped: replanted("t1 tally", "t1 other")
          ] do
        sub = Path.join(dir, "#{name}")
        File.mkdir!(sub)
        {rig, runner} = counted_and_tripped(sub)
        tripped_store = File.read!(rig.store)
        stepped(runner, candidate)
        assert {name, copies(rig)} == {name, [copy(rig, 1)]}
        assert File.read!(copy(rig, 1)) == tripped_store
        assert Runner.stop(runner) == :ok
      end
    end

    test "a step that stops retaining nothing copies nothing", %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      stepped(runner, both())
      assert File.read!(rig.store) =~ "t1.boxes.cv dint 2"
      assert copies(rig) == []
      assert Runner.status(runner).retain.copy == nil
      assert Runner.stop(runner) == :ok
      assert copies(rig) == []
    end

    test "a step taken while running that stops retaining copies nothing", %{tmp_dir: dir} do
      rig = rig(dir)
      {:ok, runner} = Runner.start_link(rig.opts)
      pressed(rig, [1, 0, 1])
      stepped(runner, candidate())
      assert "boxes.cv" in stored(rig, runner)
      assert Runner.stop(runner) == :ok
      assert copies(rig) == []
    end

    test "a copy that fails writes no store and stays owed, the copy in status/1 nil, " <>
           "until the next write makes it: a period's after a restart",
         %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      stepped(runner, candidate())
      tested = File.read!(rig.store)
      assert Runner.status(runner).retain.copy == copy(rig, 1)
      File.mkdir!(rig.store <> ".dropped.tmp")
      :ok = Runner.subscribe(runner, [:retain])

      assert {:ok, [_ | _]} = Runner.untest(runner)
      assert_received {Runner, ^runner, {:retain, {:error, reason}}}
      assert File.read!(rig.store) == tested
      assert copies(rig) == [copy(rig, 1)]

      assert %{status: :tripped, edit: :untested, retain: %{copy: nil, failed: ^reason}} =
               Runner.status(runner)

      File.rmdir!(rig.store <> ".dropped.tmp")
      assert Runner.restart(runner, :warm) == :ok
      assert File.read!(rig.store) == tested
      assert "lamp" in stored(rig, runner)
      assert copies(rig) == [copy(rig, 1), copy(rig, 2)]
      assert File.read!(copy(rig, 2)) == tested
      assert %{copy: copied, failed: nil} = Runner.status(runner).retain
      assert copied == copy(rig, 2)
      assert Runner.stop(runner) == :ok
    end

    test "a store that cannot be read is a copy that failed, nothing written over it",
         %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      # A link to itself in the store's place: no read follows it, and a write would
      # rename a file over it.
      removed(rig)
      File.ln_s!(rig.store, rig.store)
      stepped(runner, candidate())
      assert %File.Stat{type: :symlink} = File.lstat!(rig.store)
      assert %{copy: nil, failed: :eloop, unknown: nil} = Runner.status(runner).retain
      assert copies(rig) == []
      removed(rig)
      assert Runner.stop(runner) == :ok
    end

    test "a store no longer there is written, no copy made or owed", %{tmp_dir: dir} do
      {rig, runner} = counted_and_tripped(dir)
      removed(rig)
      stepped(runner, candidate())
      assert written?(rig)

      assert %{copy: nil, failed: nil, unknown: nil, written_at: ~U[2026-10-30 14:00:01Z]} =
               Runner.status(runner).retain

      assert Runner.stop(runner) == :ok
      assert copies(rig) == []
    end

    test "a copy a fresh start still owes is the one made, the start's store kept",
         %{tmp_dir: dir} do
      rig = rig(dir)
      {:ok, runner} = Runner.start_link(rig.opts)
      pressed(rig, [1, 0, 1])
      assert Runner.stop(runner) == :ok
      standing = File.read!(rig.store)
      File.mkdir!(rig.store <> ".dropped.tmp")
      opener_down(rig.panel)

      # The candidate retains no lamp: the start drops it, and its copy fails and is owed.
      {:ok, runner} = Runner.start_link(Keyword.put(rig.opts, :configuration, candidate()))
      assert %{copy: nil, dropped: [_ | _]} = Runner.status(runner).retain
      pressed(rig, [1, 0, 1])
      trip(rig, runner)
      assert File.read!(rig.store) == standing

      File.rmdir!(rig.store <> ".dropped.tmp")
      removed(rig)
      stepped(runner, original())
      assert File.read!(copy(rig, 1)) == standing
      assert Runner.stop(runner) == :ok
    end
  end

  defp swapped(:retain_added), do: :retain_removed
  defp swapped(:retain_removed), do: :retain_added

  defp blank(source), do: String.replace(source, ["Q1", "Q2", "Q3", "Q4"], "")

  defp expected_kinds(same, same), do: []
  defp expected_kinds("retain ", _to), do: [:retain_removed]
  defp expected_kinds(_from, "retain "), do: [:retain_added]
  defp expected_kinds(_from, _to), do: []
end
