defmodule Logex.ApiContractTest do
  @moduledoc """
  M1-5's contract, over seeded random programs and random host calls. A mistake in the
  source is a returned diagnostic; a mistake by the host is an `ArgumentError` whose
  message is one of the documented kinds; a call without one is accepted; and nothing else
  ever escapes. The seed is fixed, so a failure reproduces.

  A property pins only what its generator reaches, so each test asserts its reach: every
  stage's diagnostics, and every kind of refusal a host can cause.

  M1-6: the programs hold timers, one-shots, members and comparisons. Every accepted scan
  is checked against an oracle for `ton` and `ons`, and every accepted call is made twice
  and must give the same result, since the runtime is a pure function of its arguments.
  A timer's invariants hold right after its `ton` runs, and a member written below the
  `ton` takes effect at the next scan, so the generated `ton` comes last: at the end of the
  scan the oracle sees the timer as its `ton` left it. The reach assertions cover every
  M1-6 diagnostic and warning, and what a timer and a one-shot do.

  OE-1: a third walk takes online edits (`Logex.Edit`) between its scans, the candidates
  drawn from one vocabulary so that two programs share their names, and now and then
  swaps a program without an edit (a plain swap), so a state holds what does not fit.
  Every host mistake it makes is refused with a documented message, and every step it may
  take is accepted, made twice and gives the same result. The writes each report lists,
  applied to the state before the step, give the state after it, and each kind of entry is
  checked against the rule restated from the two programs' text. Each held output is
  checked independently of the edit too: one the program that runs next does not show
  against the host's own image of its outputs, the latest value each scan gave it, and
  one it still shows against what its next scan gives, unless a restart comes first. Its
  reach covers every report kind, every refusal and every oracle.

  Its timers (decision 23, fixes F1 and F6): each switch's `.pre`, `.dn` forecasts and
  resumes are checked against the rules restated from the text, with the walk's own
  record of what the edit's last switch left and found. Three oracles do not restate
  those rules: no scan but a plain swap's lets a timer gain more than the scan's own time,
  as one caught up after a switch would (§4.9's Resume rule); the scan right after a
  switch does to `.dn` what the switch forecast; and a test then an untest with no scan
  between leaves the original's tags as they were, a timer the test resumed included, but
  for what either switch started, found from the two programs' text and the state and
  never from the reports, and its next scan's outputs with them (fixes F1 and F11). Right
  after a switch that resumed a timer, the walk often switches back at once, and now and
  then restarts first, which starts the timer again, so that the switch back must give
  no resume back.

  Its one-shots (decision 21, fixes F2, F3 and F7): each switch's block list is checked
  against the rule restated from the text, with the walk's own record of which side of
  the edit last scanned and what an earlier edit left pending. Two oracles do not restate
  it (F11): a one-shot pulses only if the previous scan ran the same `ons` rung text with
  its condition 0, which the rung writes to a tag of its own, wherever the program scanned
  writes the bit through its `ons` alone; and the round trip leaves the block list as it
  found it too, but before a first scan, which blocks every `ons`. Now and then a host
  finalises an edit at one boundary and takes another before any scan, so a block is
  still pending.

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

  M2-5: a fifth walk takes online edits of programs that hold user function blocks, a
  block inside a block among them, drawn from versions that change a block's body, add
  and drop its members and timers, and change a member's kind, which accept refuses. Its
  oracles: the writes each report lists, applied by path, rebuild the state; a switch
  leaves every member of the program it starts present at every depth, and a prune none
  but the kept program's; a test then an untest with no scan between gives back every
  value neither switch started, a timer's `last` included, found from the reports' starts
  alone; and on any scan that runs a one-shot one or two levels down, whose chain of rungs,
  from the program's `cal` to the body's `ons` rung, differs in its text from the one it
  last ran under, the one-shot passes no power: on the scan right after a switch, or on a
  later one, where its instance's `cal` was false until then (decision 32).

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

  M4-6: the runner walk, `Logex.Runner` on the manual clock over seeded configurations with
  and without untimed programs, devices that report and that do not, waits, presses,
  faults, edits, forces, restarts and a crash, against a model that calls `cycle/3` with
  what the runner gave the core and a model of the watchdogs and the trip, is
  `Logex.ApiContractTest.RunnerWalk`, below, a module of its own so that it runs beside
  this one.

  M5-15: the walks' cross-type reach, every pair of types and programs and resources that
  mix them, is `Logex.ApiContractTest.CrossTypeWalk`, below, a module of its own too; and
  since M5-15 the runner walk's configurations mix the types, a real and a word point, a
  uint output, a typed counter's array, a long timer's array and a real array a tag
  subscripts among them.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    ar_block ar_declarations ar_divisor ar_initial ar_program ar_source ar_text
    ay_rung ay_source ay_value ce_blocks ce_candidate ce_change ce_located
    ce_mistakes ce_op ce_qualifiers ce_sink ce_source ce_source_of ce_spec ce_walk
    ce_wire config_inputs config_operation ct_b ct_maybe ct_op ct_program rw_op rw_program
    iw_spec iw_qualifier iw_changed iw_tag_change iw_member_change iw_input iw_corrupt
    iw_mistakes iw_corrupt_toward iw_toward_value
    rr_op rr_spec rr_changed rr_insts rr_corrupt
    ct_source edit_program ia_rungs ia_spec jp_items jp_jumps_at jp_op
    jp_program jp_rung operation pc_coil_change pc_maybe pc_program pc_source
    pc_text pc_texts re_source re_text source tm_maybe tm_op tm_program tm_rungs
    tm_source ts_inputs ts_rung variant
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Diagnostic, Edit, Instance, Program, Runtime, Scan, Tag}
  alias Logex.Configuration.Edit, as: ConfigEdit

  @words ~w(var var_input var_output var_external bool dint xic xio ote otl otu move a b c) ++
           ~w(start stop Motor) ++
           ~w(ton ons eq ne lt gt le ge t1 t1.dn t1.acc t1.pre t1.zz t1.et a.b s1 n d.3) ++
           ~w(jmp lbl jmp lbl done top) ++
           ["(", "|", ")", "0", "1", "7", "1200", "3000000000", "retain", "\n", "\n"]

  # Words that are lex errors: in a soup they end the compile at the lexer.
  @lex_errors ["@", "1bst"]

  # Declaration mistakes a soup of words almost never assembles.
  @declaration_mistakes [
    "var ( xic a ) bool",
    "var d ( xic a )",
    "var e bool ( xic a )",
    "var a bool",
    # M6-1: `var retain r bool` is a valid line since `retain` landed (decision 267), so
    # the line in its place is one the qualifiers still refuse, keeping the draws.
    "var retain non_retain r bool",
    "var bool dint",
    "var f bool 7",
    "var g dint 3000000000",
    "var h bool 1 2",
    "var_input i bool 0",
    "var t2 ton 5",
    "var_output t3 ton",
    "var ton",
    "var t4.x bool"
  ]

  # Rung mistakes, one or more for each diagnostic in @m16_diagnostics, which a soup of
  # words rarely assembles: most need a declared timer, which a soup declares half the time.
  @rung_mistakes [
    "xic a ton t1 5 ton t1 6",
    "ote t1.dn",
    "xic t1.zz ote a",
    "xic a.b ote a",
    "xic d.3 ote a",
    "xic d.32 ote a",
    "move t1.acc.x n",
    "move t1 n",
    "xic a ton t1 n",
    "ton t1 3000000000",
    "ton a 5",
    "eq a n ote a",
    "gt n 18446744073709551616 ote a",
    "xic t9.dn ote a",
    "xic a ton t1 5 ote a",
    "xic a ons s1 ote b\nxio a ons s1",
    "xic panel.i.0 ote a",
    "xic a jmp nowhere",
    "lbl top xic a ote b\nxic b jmp top",
    "lbl here xic a jmp here",
    "xic a lbl inside",
    "xic a jmp done jmp done\nlbl done",
    "xic a jmp done\nlbl done\nlbl Done",
    "lbl done\nlbl done",
    "lbl bool"
  ]

  # M1-6's diagnostics, and since M2-2 a location in a rung, by a fragment of each, that
  # the compile test must reach.
  @m16_diagnostics [
    "is already run by the `ton`",
    "a declaration takes `retain` or `non_retain`, not both",
    "but logic may write only",
    "is not a member of",
    "only an instance of a function block has members",
    "which has bits 0 to",
    "goes too deep",
    "name one of its members",
    "takes its preset as a number",
    "takes a preset of 0 to",
    "`ton` runs a ton or ton_ltime, but",
    "`eq` reads a number or a bit string, but",
    "`gt` reads a number or a bit string: `18446744073709551616`",
    "`t9` is not declared",
    "follows `ton t1` on its path",
    "is already the storage bit of the `ons`",
    "not an initial value on its declaration",
    "an instance is the program's own",
    "needs a tag name before the type `ton`",
    "is a location, written only after `at`",
    "names no label",
    "jumps back, to the rung on line",
    "jumps to its own rung",
    "is not first on its rung",
    "already labels",
    "differ only in case: labels are",
    "is a second `jmp` in this rung",
    "takes a label",
    # Decision 351: a rung that writes nothing, a soup's commonest. One of empty groups
    # alone, which no soup assembles, is `compile_total_test.exs`'s.
    "this rung writes nothing and jumps nowhere"
  ]

  # And its warnings, which only a program that compiles gets.
  @m16_warnings [
    "compares two literals",
    "the storage bit of the `ons`",
    "no `ton` runs it",
    "but no `jmp` names it"
  ]

  @junk [
    0,
    1,
    2,
    -1,
    1.0,
    nil,
    true,
    :x,
    "s",
    [],
    %{},
    {1},
    <<255>>,
    2_147_483_648,
    %Scan{now: 0, first: true}
  ]

  # M5-3: IEC's eight integer widths, each its kind and N (Ed 3 Table 10), restated here
  # and never read from Logex.Declarations, with Figure 11's "i" cells among them.
  @widths %{
    sint: {:signed, 8},
    int: {:signed, 16},
    dint: {:signed, 32},
    lint: {:signed, 64},
    usint: {:unsigned, 8},
    uint: {:unsigned, 16},
    udint: {:unsigned, 32},
    ulint: {:unsigned, 64}
  }

  # The widths in the table's order, a list: a map's keys come in an order that may differ
  # from one run of the VM to the next, an atom key being ordered by its index in the atom
  # table, so a draw from `Map.keys(@widths)` repeats only where the atoms were made in one
  # order (M5-4).
  @width_types [:sint, :int, :dint, :lint, :usint, :uint, :udint, :ulint]

  @figure_11 %{
    sint: [:int, :dint, :lint],
    int: [:dint, :lint],
    dint: [:lint],
    lint: [],
    usint: [:uint, :udint, :ulint, :int, :dint, :lint],
    uint: [:udint, :ulint, :dint, :lint],
    udint: [:ulint, :lint],
    ulint: []
  }

  # M5-8: IEC's four bit strings, each its N (Ed 3 Table 10 features 18 to 21), in the
  # table's order, restated here: 0 to 2^N - 1, the unsigned integer IEC compares one as.
  @bit_types [:byte, :word, :dword, :lword]
  @bit_widths %{byte: 8, word: 16, dword: 32, lword: 64}

  # Each width's range from IEC's footnotes c and d.
  defp width_range(type), do: width_range_of(Map.fetch!(@widths, type))
  defp width_range_of({:signed, n}), do: -Integer.pow(2, n - 1)..(Integer.pow(2, n - 1) - 1)//1
  defp width_range_of({:unsigned, n}), do: 0..(Integer.pow(2, n) - 1)//1

  # A var_input's values either side of its type's edges: since M5-3 every width's limits
  # and one past each, its zero and a float.
  @edges Map.merge(
           %{bool: [0, 1, 0, 1, 2, 1.0, true]},
           Map.new(@widths, fn
             {type, {:signed, n}} ->
               {low, high} = {-Integer.pow(2, n - 1), Integer.pow(2, n - 1) - 1}
               {type, [0, low, high, low - 1, high + 1, 1.0, %{}]}

             {type, {:unsigned, n}} ->
               high = Integer.pow(2, n) - 1
               {type, [0, 1, high, -1, high + 1, 1.0, %{}]}
           end)
         )
         |> Map.merge(
           Map.new(@bit_widths, fn {type, n} ->
             high = Integer.pow(2, n) - 1
             {type, [0, 1, high, div(high, 3), -1, high + 1, 1.0, %{}]}
           end)
         )

  # The documented kinds of refusal, by their first words. A scan's block list, which only
  # the runtime fills in (OE-1), is a kind of its own, so the walk is seen to reach it.
  @refusals [
    "input ",
    "inputs must be",
    "scan.ons_blocked",
    "scan.",
    "state.",
    "time went backwards",
    "expected a %Logex.",
    "elapsed_ms must be",
    "restart takes",
    "this state is an instance"
  ]

  # What the M1-6 oracle must see a timer and a one-shot do, at least once each.
  @behaviours [:idle, :timing, :done, :clamped, :negative_preset, :fired, :held_first]

  setup do
    :rand.seed(:exsss, {2026, 9, 29})
    :ok
  end

  defp pick(list), do: Enum.at(list, :rand.uniform(length(list)) - 1)

  # A third of the time a well-formed program, so the success path and its warnings are
  # reached. Otherwise a soup of words after the declarations, one of them malformed: a soup
  # that lexes and parses reaches validation, and one with a lex-error word ends at the
  # lexer. The compile test asserts that every stage is reached.
  defp source, do: source(:rand.uniform(3))

  defp source(1) do
    inputs = Enum.filter(~w(start stop), fn _ -> :rand.uniform(2) == 1 end)
    bools = inputs ++ ~w(a b c)
    # Half the programs time and one-shot on `go`, a third of those also moving into the
    # timer's members; and a third carry one of the M1-6 warnings' cases. A timed program
    # has the dint input, which it moves into its timer's .pre.
    timed? = :rand.uniform(2) == 1
    dint_input = Enum.filter(["var_input sp dint"], fn _ -> timed? or :rand.uniform(2) == 1 end)
    members? = timed? and :rand.uniform(3) == 1
    warned = if :rand.uniform(3) == 1, do: [pick(warned())], else: []

    # M5-3: half the programs take an input of a random width, moved into a width Figure 11
    # widens it into and converted into another, wrapping where it does not fit.
    widths = Enum.take([width_draw()], min(:rand.uniform(3) - 1, 1))
    # M5-8: and a third take a value of a bit string or an integer type, its bits and a
    # bitwise instruction, a shift by an sint tag and one by a literal; since decision 206
    # of a bool too.
    bits = Enum.take([bits_draw()], min(:rand.uniform(3) - 1, 1) * (:rand.uniform(2) - 1))

    declarations =
      Enum.map(inputs, &"var_input #{&1} bool") ++
        Enum.flat_map(widths, &elem(&1, 0)) ++
        Enum.flat_map(bits, &elem(&1, 0)) ++
        dint_input ++
        Enum.map(~w(a b c), &"#{pick(~w(var var_output))} #{&1} bool") ++
        ["var_output n dint 7"] ++
        if(timed?,
          do: [
            "var_input go bool",
            "var t1 ton",
            "var s1 bool",
            "var_output p bool"
          ],
          else: []
        ) ++
        Enum.flat_map(warned, &elem(&1, 0))

    outputs =
      ["ote #{pick(~w(a b c))}", "otl #{pick(~w(a b c))}", "otu a", "move 5 n", "move 1 b"] ++
        ["( xic a | ) ote c", "eq n 7 ote b", "lt n #{pick([5, 7, 9])} ote c"] ++
        if(timed?, do: ["ge t1.acc #{pick([0, 5, 20])} ote c", "xic t1.dn ote b"], else: [])

    rungs =
      for _ <- 1..:rand.uniform(5) do
        contacts =
          Enum.map_join(1..:rand.uniform(3), " ", fn _ ->
            "#{pick(~w(xic xio))} #{pick(bools)}"
          end)

        "#{contacts} #{pick(outputs)}"
      end

    moves = Enum.map(dint_input, fn _ -> "xic a move sp n" end)

    # A dint input moved into .pre while `go` is off, so while the timer is reset, keeps the
    # exact oracle below true; it may be negative, which times as 0.
    member_moves =
      if(members?, do: ["xic a move #{pick([3, 50])} t1.pre", "xic b move 0 t1.acc"], else: []) ++
        if timed?, do: ["xio go move sp t1.pre"], else: []

    # The one-shot and the timer come last, so the oracle sees them as they left them: a
    # timer's invariants hold right after its `ton` runs. Nothing follows the `ton`.
    timing =
      if timed?,
        do: ["xic go ons s1 ote p", "xic go ton t1 #{pick([0, 10, 25, 5000])}"],
        else: []

    Enum.join(
      declarations ++
        rungs ++
        moves ++
        Enum.flat_map(widths, &elem(&1, 1)) ++
        Enum.flat_map(bits, &elem(&1, 1)) ++
        Enum.flat_map(warned, &elem(&1, 1)) ++ member_moves ++ timing,
      "\n"
    )
  end

  defp source(2), do: soup(@words)
  defp source(3), do: soup(@words ++ @lex_errors)

  defp width_draw, do: width_draw(pick(@width_types))

  defp width_draw(from) do
    wide = pick([from | Map.fetch!(@figure_11, from)])
    to = pick(@width_types -- [from])

    {[
       "var_input w #{from}",
       "var_output wide #{wide}",
       "var_output narrow #{to}",
       "var_output wok bool"
     ], ["move w wide", "#{from}_to_#{to} w narrow ote wok"]}
  end

  # M5-8: a value of a bit string or an integer type, its bits read by a contact and
  # cleared by a coil, a bitwise instruction with a literal mask, and a shift or rotate by
  # an sint tag and by a literal, each restated below in the oracle (bitwised/3). Since
  # decision 206 a bool's too, a one-bit pattern read and cleared whole, its literal shift
  # 0 or 1; and for a bool or a bit string the bit read inverted by `not` into the type, a
  # bool widening into a bit string.
  defp bits_draw,
    do: bits_draw(pick([:bool | @bit_types] ++ @width_types), pick(~w(shl shr rol ror)))

  defp bits_draw(type, shift) do
    n = bits_n(type)
    {low, high} = bits_range(type)
    {read, cleared} = bits_named(type, n)

    {[
       "var_input bw #{type}",
       "var_input bn sint",
       "var_output bm #{type}",
       "var_output bs #{type}",
       "var_output bl #{type}",
       "var_output bok bool",
       "var_output bb bool",
       "var_output bset #{type}"
     ] ++ inverted_declared(type) ++ widened_declared(type),
     [
       "#{pick(~w(and or xor))} bw #{pick(Enum.uniq([0, 1, high, max(low, -1), div(high, 3)]))} bm",
       "#{shift} bw bn bs ote bok",
       "#{pick(~w(shl shr rol ror))} bw #{literal_count(n)} bl",
       "xic #{read} ote bb",
       "move bw bset",
       "xic bb otu #{cleared}"
     ] ++ inverted_rung(type) ++ widened_rungs(type)}
  end

  # Decision 214: `not` and a shift of the drawn type into a type Ed 3 Figure 11 widens it
  # into, restated here, computed in the source's bits and widened by value.
  @wider %{
    bool: [:byte, :word, :dword, :lword],
    byte: [:word, :dword, :lword],
    word: [:dword, :lword],
    dword: [:lword],
    sint: [:int, :dint, :lint],
    int: [:dint, :lint],
    dint: [:lint],
    usint: [:uint, :udint, :ulint, :int, :dint, :lint],
    uint: [:udint, :ulint, :dint, :lint],
    udint: [:ulint, :lint]
  }

  defp widened_declared(type) when is_map_key(@wider, type),
    do: [
      "var_output bnw #{pick(@wider[type])}",
      "var_output bsw #{pick(@wider[type])}",
      "var_output bokw bool"
    ]

  defp widened_declared(_widest), do: []

  defp widened_rungs(type) when is_map_key(@wider, type),
    do: ["not bw bnw", "#{pick(~w(shl shr rol ror))} bw bn bsw ote bokw"]

  defp widened_rungs(_widest), do: []

  # A bool has no bits: it is read and cleared whole, its one bit bit 0.
  defp bits_named(:bool, _n), do: {"bw", "bset"}
  defp bits_named(_type, n), do: {"bw.#{:rand.uniform(n) - 1}", "bset.#{pick([0, n - 1])}"}

  defp literal_count(1), do: pick([0, 1])
  defp literal_count(n), do: :rand.uniform(n - 1)

  defp inverted_declared(type) when type in [:bool | @bit_types],
    do: ["var_output bv #{type}"]

  defp inverted_declared(_integer), do: []

  defp inverted_rung(type) when type in [:bool | @bit_types], do: ["not bb bv"]
  defp inverted_rung(_integer), do: []

  defp bits_n(:bool), do: 1
  defp bits_n(type) when is_map_key(@bit_widths, type), do: Map.fetch!(@bit_widths, type)
  defp bits_n(type), do: elem(Map.fetch!(@widths, type), 1)

  defp bits_kind(:bool), do: :unsigned
  defp bits_kind(type) when is_map_key(@bit_widths, type), do: :unsigned
  defp bits_kind(type), do: elem(Map.fetch!(@widths, type), 0)

  defp bits_range(type) do
    %{first: first, last: last} = width_range_of({bits_kind(type), bits_n(type)})
    {first, last}
  end

  # Programs that compile with an M1-6 warning: declarations, then rungs.
  defp warned,
    do: [
      {[], ["eq 1 #{pick([1, 2])} ote c"]},
      {["var s2 bool"], ["xic a ons s2 ote b", "xio a ote s2"]},
      {["var t2 ton"], ["xic t2.dn ote c"]},
      {[], ["lbl spare xic a ote c"]}
    ]

  defp soup(words) do
    lines =
      for _ <- 1..:rand.uniform(6) do
        Enum.map_join(1..:rand.uniform(7), " ", fn _ -> pick(words) end)
      end

    declarations =
      for name <- ~w(a b c start stop), :rand.uniform(3) > 1 do
        "#{pick(~w(var var_input var_output))} #{name} #{pick(~w(bool bool dint))}"
      end ++
        Enum.filter(["var t1 ton", "var s1 bool", "var n dint", "var d dint"], fn _ ->
          :rand.uniform(2) == 1
        end)

    mistakes = [pick(@declaration_mistakes)] ++ lines ++ [pick(@rung_mistakes)]
    Enum.join(declarations ++ mistakes, "\n")
  end

  # Its draws are sized from the rate of its rarest diagnostics, "goes too deep", "is
  # already run by the `ton`" and "is already the storage bit of the `ons`", each given for
  # about one source in 120 over the seeds {n, 77, 7}, n from 1 to 60. At 600 sources a
  # run, 4 of the 260 seeds {n, 77, 7}, n to 60, and {n, 1, 1} and {7, n, 2026}, n to 100,
  # missed one. At 2,000 each is expected more than 15 times a run, and the reach holds at
  # this seed and, in its place, at each of {n, 77, 7}, {n, 1, 1} and {7, n, 2026}, n from
  # 1 to 100, every fragment given for 7 sources a run or more.
  test "compile/2 never raises for any source, and its diagnostics are in line order" do
    results = for _ <- 1..2000, do: Logex.compile(source(), name: "p")

    reached =
      for result <- results, into: MapSet.new(), do: compiled_in_order(result)

    assert reached == MapSet.new([:ok, :lex, :parse, :validate])

    errors = for {:error, diagnostics} <- results, d <- diagnostics, do: d.message
    warnings = for {:ok, program} <- results, w <- program.warnings, do: w.message

    for {fragment, messages} <-
          Enum.map(@m16_diagnostics, &{&1, errors}) ++ Enum.map(@m16_warnings, &{&1, warnings}) do
      assert Enum.any?(messages, &String.contains?(&1, fragment)),
             "no source reached the message containing #{inspect(fragment)}"
    end
  end

  defp compiled_in_order({:ok, %Program{name: "p", warnings: warnings}}) do
    assert warnings == Enum.sort_by(warnings, & &1.line)
    :ok
  end

  defp compiled_in_order({:error, [%Diagnostic{stage: stage} | _] = diagnostics}) do
    assert Enum.all?(
             diagnostics,
             &match?(%Diagnostic{line: line} when is_integer(line) and line > 0, &1)
           )

    assert diagnostics == Enum.sort_by(diagnostics, & &1.line)
    stage
  end

  # Its draws are sized from the rate of its rarest behaviour, a clamped timer, seen in
  # about one program in nine over the seeds {n, 77, 7}, n from 1 to 60. At 40 programs a
  # run, 4 of the 260 seeds {n, 77, 7}, n to 60, and {n, 1, 1} and {7, n, 2026}, n to 100,
  # missed one atom: a clamped timer, a negative preset or the "scan.ons_blocked" refusal.
  # At 150 a clamped timer is expected more than 15 times a run, and the reach holds at
  # this seed and, in its place, at each of {n, 77, 7}, {n, 1, 1} and {7, n, 2026}, n from
  # 1 to 100, every atom reached by 5 programs a run or more.
  test "the runtime refuses every host mistake with a documented ArgumentError, accepts " <>
         "every call without one, and nothing else escapes" do
    programs =
      Stream.repeatedly(fn -> Logex.compile(source(), name: "p") end)
      |> Stream.flat_map(fn
        {:ok, program} -> [program]
        {:error, _} -> []
      end)
      |> Enum.take(150)

    assert length(programs) == 150
    assert Enum.any?(programs, &match?(%{tags: %{"sp" => %Tag{section: :var_input}}}, &1))
    assert Enum.any?(programs, &match?(%{tags: %{"t1" => %Tag{type: %Logex.FbType{}}}}, &1))
    assert Enum.any?(programs, &String.contains?(&1.source, "move 0 t1.acc"))

    for program <- programs do
      # Another program's instance, for the owner check.
      {:ok, other} = Logex.compile(program.source, name: "q")
      walk(program, Runtime.instance(other), Runtime.instance(program), steps(program))
    end

    # M5-3: and a program of each width, a call at each of its edges, so every width's two
    # limits are drawn whatever the seed, each judged by the contract's own words; since
    # M5-8 each bit string's and each width's bits and bitwise instructions so too.
    # Each of the twelve types a bits draw, the tagged shift's four kinds in turn.
    draws =
      Enum.map(@width_types, &width_draw/1) ++
        Enum.zip_with(
          [:bool | @bit_types] ++ @width_types,
          Stream.cycle(~w(shl shr rol ror)),
          &bits_draw/2
        )

    for {inputs, rungs} <- draws do
      from = draw_type(inputs)
      {:ok, program} = Logex.compile(Enum.join(inputs ++ rungs, "\n"), name: "p")
      state = Runtime.instance(program)

      for inputs <- edge_calls(inputs, from) do
        scan = %Scan{now: state.now, first: state.first}

        call = fn ->
          scanned(program, state, inputs, Runtime.call(program, state, inputs, scan))
        end

        assert attempt(call) == :refused == bad_inputs?(program, inputs)
      end

      {:ok, other} = Logex.compile(program.source, name: "q")
      walk(program, Runtime.instance(other), state, steps(program))
    end

    # "state." is left out: only an instance edited by hand, outside the contract, gets it.
    assert Process.get(:refused, MapSet.new()) == MapSet.new(@refusals -- ["state."])
    assert Process.get(:behaviours, MapSet.new()) == MapSet.new(@behaviours)

    # M5-3: every width's two limits accepted and scanned, and a conversion that wraps
    # and one that fits.
    limits = for type <- @width_types, limit <- [:low, :high, :inside], do: {type, limit}

    assert Process.get(:widths, MapSet.new()) ==
             MapSet.new(limits ++ [{:wrapped, true}, {:wrapped, false}])

    # M5-8: every bit string's two limits, each bitwise instruction, each shift or rotate
    # by a negative count, one past the width and one inside it, and a bit set and clear;
    # since decision 206 a bool's two values, and a bool's bit inverted into a bool and
    # into each bit string; and since decision 214 each type Figure 11 widens into a wider
    # one inverted and shifted there in its own width.
    bits =
      for(type <- @bit_types, limit <- [:low, :high, :inside], do: {type, limit}) ++
        [{:bool, :low}, {:bool, :high}] ++
        for(type <- [:bool | @bit_types], do: {:inverted, type}) ++
        for(type <- Map.keys(@wider), do: {:widened, type}) ++
        for(op <- ~w(and or xor)a, do: {:bitwise, op}) ++
        for(op <- ~w(shl shr rol ror)a, count <- [:negative, :past, :inside], do: {op, count}) ++
        [{:bit, 0}, {:bit, 1}]

    assert Process.get(:bits, MapSet.new()) == MapSet.new(bits)
  end

  # A call at each of a draw's input's edges, and for a bits draw at each of its count's,
  # a negative one, one past every width and 0 among them.
  defp edge_calls(inputs, from) do
    own = for value <- @edges[from], do: %{draw_input(inputs) => value}
    own ++ count_calls(draw_input(inputs))
  end

  defp count_calls("bw"), do: for(value <- @edges[:sint], do: %{"bw" => 1, "bn" => value})
  defp count_calls(_w), do: []

  # The input and its type a draw's program reads: the width draw's `w` or the bits draw's
  # `bw`.
  defp draw_type(["var_input " <> declaration | _]),
    do: declaration |> String.split(" ") |> List.last() |> String.to_existing_atom()

  defp draw_input(["var_input " <> declaration | _]), do: hd(String.split(declaration, " "))

  # A timed program walks longer, so a timer is seen through its edges: a preset set while
  # it is reset and then timed, a gap long enough to clamp.
  defp steps(%Program{tags: %{"go" => _}}), do: 90
  defp steps(%Program{tags: %{"w" => _}}), do: 60
  defp steps(%Program{tags: %{"bw" => _}}), do: 60
  defp steps(_program), do: 30

  # Random operations on one instance. Each says whether it is a host mistake, and the
  # runtime must agree: refuse it if so, accept it if not.
  defp walk(_program, _other, _state, 0), do: :ok

  defp walk(program, other, state, n) do
    {mistake?, call} = operation(program, other, state)

    walked(attempt(call), mistake?, {program, other, state, n})
  end

  defp walked({:ok, %Instance{} = next}, mistake?, {program, other, state, n}) do
    refute mistake?, "a host mistake was accepted"
    assert next.now >= state.now
    walk(program, other, next, n - 1)
  end

  defp walked(:refused, mistake?, {program, other, state, n}) do
    assert mistake?, "a call without a host mistake was refused"
    walk(program, other, state, n - 1)
  end

  defp operation(program, other, state), do: operation(:rand.uniform(7), program, other, state)

  defp operation(1, program, _other, state) do
    inputs = inputs(program)
    {bad_inputs?(program, inputs), fn -> Runtime.put_inputs(program, state, inputs) end}
  end

  defp operation(2, program, _other, state) do
    elapsed = pick([0, 0, 5, 10, 25, 5000, 10_000_000_000, -1, 1.5, nil])

    {not (is_integer(elapsed) and elapsed >= 0),
     fn -> scanned(program, state, %{}, Runtime.scan(program, state, elapsed)) end}
  end

  defp operation(3, program, _other, state) do
    inputs = inputs(program)

    scan = %Scan{
      now: state.now + pick([0, 3, 10, 4990, 10_000_000_000, -1]),
      first: pick([state.first, state.first, not state.first])
    }

    {bad_inputs?(program, inputs) or scan.now < state.now or scan.first != state.first,
     fn -> scanned(program, state, inputs, Runtime.call(program, state, inputs, scan)) end}
  end

  defp operation(4, program, _other, state) do
    mode = pick([:cold, :warm, :hot])
    {mode == :hot, fn -> Runtime.restart(program, state, mode) end}
  end

  defp operation(5, program, other, state) do
    args = [
      pick([program, :x, %{}]),
      pick([state, other, %{}, nil]),
      pick([%{}, [], nil]),
      pick([
        %Scan{now: state.now, first: state.first},
        %Scan{now: state.now, first: state.first, ons_blocked: ["s1"]},
        0,
        nil
      ])
    ]

    {args != [program, state, %{}, %Scan{now: state.now, first: state.first}],
     fn -> scanned(program, state, %{}, apply(Runtime, :call, args)) end}
  end

  # The other entry points, given a bad program, state or inputs map.
  defp operation(6, program, other, state) do
    p = pick([program, program, :x, nil])
    s = pick([state, state, other, nil, %{}])
    inputs = pick([%{}, %{}, [], nil])

    case :rand.uniform(4) do
      1 ->
        {p != program, fn -> kept(Runtime.instance(p), state) end}

      2 ->
        {[p, s, inputs] != [program, state, %{}], fn -> Runtime.put_inputs(p, s, inputs) end}

      3 ->
        {[p, s] != [program, state], fn -> scanned(program, state, %{}, Runtime.scan(p, s)) end}

      4 ->
        {[p, s] != [program, state], fn -> Runtime.restart(p, s, :cold) end}
    end
  end

  # M1-6: a timed program's `go` held or dropped, so its timer and one-shot run often.
  # Dropping `go` often sets a new preset for `xio go move sp t1.pre`, sometimes negative.
  defp operation(7, %Program{tags: %{"go" => _} = tags} = program, _other, state) do
    inputs = go(pick([1, 1, 0]), Map.has_key?(tags, "sp"))
    {false, fn -> Runtime.put_inputs(program, state, inputs) end}
  end

  defp operation(7, program, other, state), do: operation(1, program, other, state)

  defp go(0, true), do: %{"go" => 0, "sp" => pick([-5, -5, 40])}
  defp go(go, _sp?), do: %{"go" => go}

  # A new instance is checked and set aside: the walk goes on with its own.
  defp kept(%Instance{now: 0, first: true}, state), do: state

  # The contract's own words: only a declared var_input, a bool 0 or 1, a dint in 32 bits,
  # and since M5-3 each integer width in its own range.
  defp bad_inputs?(program, inputs), do: Enum.any?(inputs, &bad_input?(program.tags, &1))

  defp bad_input?(tags, {key, value}), do: not fits?(Map.get(tags, key), value)

  defp fits?(%Tag{section: :var_input, type: :bool}, value), do: value in [0, 1]

  defp fits?(%Tag{section: :var_input, type: type}, value) when is_map_key(@widths, type),
    do: is_integer(value) and value in width_range(type)

  defp fits?(%Tag{section: :var_input, type: type}, value) when is_map_key(@bit_widths, type),
    do: is_integer(value) and value in 0..(Integer.pow(2, @bit_widths[type]) - 1)

  defp fits?(_tag, _value), do: false

  defp scanned(program, {outputs, %Instance{} = state}) do
    var_outputs = for {name, %{section: :var_output}} <- program.tags, do: name
    assert Enum.sort(Map.keys(outputs)) == Enum.sort(var_outputs)
    assert Enum.all?(Map.values(outputs), &is_integer/1)
    state
  end

  # A scan whose state before it is known: the M1-6 oracle, M5-3's, then the checks above.
  defp scanned(program, before, inputs, {outputs, %Instance{} = later} = result) do
    timed(program, before, Map.merge(before.env, inputs), outputs, later)
    widened(program, Map.merge(before.env, inputs), outputs)
    bitwised(program, Map.merge(before.env, inputs), outputs)
    scanned(program, result)
  end

  # M5-3's oracle: `move w wide` writes the input as it is, every width it is moved into
  # holding it (Figure 11), and `<from>_to_<to> w narrow` its low N bits, two's complement
  # where signed, with power where it fits, restated as a remainder by 2^N taken back into
  # the range. Each width's two limits are seen accepted, and a conversion that wraps and
  # one that fits.
  defp widened(
         %Program{tags: %{"w" => %Tag{type: from}, "narrow" => %Tag{type: to}}},
         env,
         outputs
       ) do
    w = env["w"]
    assert outputs["wide"] == w
    assert outputs["narrow"] == wrapped_into(to, w)
    fits = w in width_range(to)
    assert outputs["wok"] == Map.fetch!(%{true => 1, false => 0}, fits)
    width_reached({:wrapped, not fits})
    first..last//1 = width_range(from)
    width_reached({from, limit_of(w, first, last)})
  end

  defp widened(_program, _env, _outputs), do: :ok

  # M5-8's oracle, restated with arithmetic and never Bitwise: a value's pattern in its
  # type's N bits, the bitwise function bit by bit, a shift or rotate by decision 165's
  # rules, and a bit read and cleared in two's complement where signed.
  defp bitwised(%Program{tags: %{"bw" => %Tag{type: type}}, source: source}, env, outputs) do
    w = env["bw"]
    n = bits_n(type)
    [_, op, mask] = Regex.run(~r/^(and|or|xor) bw (-?\d+) bm$/m, source)
    [_, tagged] = Regex.run(~r/^(shl|shr|rol|ror) bw bn bs ote bok$/m, source)
    [_, literal, count] = Regex.run(~r/^(shl|shr|rol|ror) bw (\d+) bl$/m, source)
    bit = bit_drawn(Regex.run(~r/^xic bw(?:\.(\d+))? ote bb$/m, source))
    cleared = bit_drawn(Regex.run(~r/^xic bb otu bset(?:\.(\d+))?$/m, source))

    assert outputs["bm"] == bitwise_of(op, type, w, String.to_integer(mask))
    {shifted, power} = shift_of(tagged, type, w, env["bn"])
    assert {outputs["bs"], outputs["bok"]} == {shifted, power}
    assert outputs["bl"] == elem(shift_of(literal, type, w, String.to_integer(count)), 0)
    b = bit_at(type, w, bit)
    assert outputs["bb"] == b
    assert outputs["bset"] == cleared_of(b, type, w, cleared)
    inverted_of(type, b, outputs)
    widened_of(Regex.run(~r/^(shl|shr|rol|ror) bw bn bsw ote bokw$/m, source), type, env, outputs)

    first..last//1 = width_range_of({bits_kind(type), n})
    bits_reached({:bitwise, String.to_atom(op)})
    bits_reached({String.to_atom(tagged), count_kind(env["bn"], n)})
    bits_reached({String.to_atom(literal), count_kind(String.to_integer(count), n)})
    bits_reached({:bit, b})
    bits_kind_reached(type, limit_of(w, first, last))
  end

  defp bitwised(_program, _env, _outputs), do: :ok

  defp bit_drawn([_, bit]), do: String.to_integer(bit)
  defp bit_drawn([_]), do: 0

  # `not bb bv`: since decision 214 the bool's one bit inverted in the bool, IEC's typing of
  # NOT, and then widened into bv's type by Figure 11, by value, so 1 - bb in a bool and in
  # each bit string alike.
  defp inverted_of(type, b, %{"bv" => bv}) do
    assert bv == from_bits(Enum.map(bits_list(b, 1), &(1 - &1)))
    bits_reached({:inverted, type})
  end

  defp inverted_of(_integer, _b, _outputs), do: :ok

  # Decision 214: the source's every bit inverted, and shifted or rotated, within its own
  # N bits, each read as the source's type, a value the wider destination holds unchanged.
  defp widened_of([_, op], type, %{"bw" => w, "bn" => n}, outputs) do
    n_bits = bits_n(type)
    inverted = from_bits(Enum.map(bits_list(pattern_of(type, w), n_bits), &(1 - &1)))
    assert outputs["bnw"] == valued_of(type, inverted)
    assert {outputs["bsw"], outputs["bokw"]} == shift_of(op, type, w, n)
    bits_reached({:widened, type})
  end

  defp widened_of(nil, _type, _env, _outputs), do: :ok

  defp bits_kind_reached(type, limit) when is_map_key(@bit_widths, type) or type == :bool,
    do: bits_reached({type, limit})

  defp bits_kind_reached(_integer, _limit), do: :ok

  defp count_kind(count, _n) when count < 0, do: :negative
  defp count_kind(count, n) when count >= n, do: :past
  defp count_kind(_count, _n), do: :inside

  defp bits_reached(atom),
    do: Process.put(:bits, MapSet.put(Process.get(:bits, MapSet.new()), atom))

  defp pattern_of(type, value), do: Integer.mod(value, Integer.pow(2, bits_n(type)))

  defp valued_of(type, p) do
    half = Integer.pow(2, bits_n(type) - 1)
    signed_of(bits_kind(type), p, half)
  end

  defp signed_of(:signed, p, half) when p >= half, do: p - 2 * half
  defp signed_of(_kind, p, _half), do: p

  defp bits_list(p, n), do: for(i <- 0..(n - 1), do: rem(div(p, Integer.pow(2, i)), 2))

  defp from_bits(bits),
    do:
      bits |> Enum.with_index() |> Enum.map(fn {b, i} -> b * Integer.pow(2, i) end) |> Enum.sum()

  defp bitwise_of(op, type, a, b) do
    n = bits_n(type)
    pairs = Enum.zip(bits_list(pattern_of(type, a), n), bits_list(pattern_of(type, b), n))
    valued_of(type, from_bits(Enum.map(pairs, &one_bit(op, &1))))
  end

  defp one_bit("and", {a, b}), do: a * b
  defp one_bit("or", {a, b}), do: max(a, b)
  defp one_bit("xor", {a, b}), do: rem(a + b, 2)

  defp shift_of(_op, _type, a, count) when count < 0, do: {a, 0}

  defp shift_of(op, type, a, count) do
    n = bits_n(type)
    {valued_of(type, moved_of(op, pattern_of(type, a), count, n)), 1}
  end

  defp moved_of(op, _p, count, n) when op in ["shl", "shr"] and count >= n, do: 0
  defp moved_of("shl", p, count, n), do: Integer.mod(p * Integer.pow(2, count), Integer.pow(2, n))
  defp moved_of("shr", p, count, _n), do: div(p, Integer.pow(2, count))

  defp moved_of("rol", p, count, n) do
    r = Integer.mod(count, n)
    Integer.mod(p * Integer.pow(2, r) + div(p, Integer.pow(2, n - r)), Integer.pow(2, n))
  end

  defp moved_of("ror", p, count, n) do
    r = Integer.mod(count, n)
    div(p, Integer.pow(2, r)) + Integer.mod(p, Integer.pow(2, r)) * Integer.pow(2, n - r)
  end

  defp bit_at(type, value, i), do: rem(div(pattern_of(type, value), Integer.pow(2, i)), 2)

  # `bset` is the value with bit i cleared where `bb`, the drawn bit, is set.
  defp cleared_of(0, _type, value, _i), do: value

  defp cleared_of(1, type, value, i) do
    p = pattern_of(type, value)
    valued_of(type, p - bit_at(type, value, i) * Integer.pow(2, i))
  end

  defp limit_of(w, w, _last), do: :low
  defp limit_of(w, _first, w), do: :high
  defp limit_of(_w, _first, _last), do: :inside

  defp wrapped_into(type, value) do
    first..last//1 = width_range(type)
    span = last - first + 1
    first + Integer.mod(value - first, span)
  end

  defp width_reached(atom),
    do: Process.put(:widths, MapSet.put(Process.get(:widths, MapSet.new()), atom))

  defp timed(%Program{tags: %{"go" => _}} = program, before, env, outputs, later) do
    go = env["go"]

    # ons: power once a rise is seen, never on the first scan; the bit follows `go`.
    fires = go == 1 and before.env["s1"] == 0 and not before.first
    assert outputs["p"] == bit(fires)
    assert later.env["s1"] == go
    behaviour(:fired, fires)
    behaviour(:held_first, before.first and go == 1)

    # ton, whose rung is last: the timer as its ton left it, `last` stamped on every run.
    t1 = later.env["t1"]
    assert Enum.sort(Map.keys(t1)) == ~w(acc dn en last pre tt)
    assert t1["en"] == go
    assert t1["last"] == later.now
    timer(go, program, before.env["t1"], t1)
  end

  defp timed(_program, _before, _env, _outputs, _later), do: :ok

  defp timer(1, program, was, t1) do
    limit = max(t1["pre"], 0)
    assert t1["acc"] in 0..limit//1
    assert t1["dn"] == bit(t1["acc"] == limit)
    assert t1["tt"] == 1 - t1["dn"]
    behaviour(done_or_timing(t1["dn"]), true)
    behaviour(:negative_preset, t1["pre"] < 0)
    exact(String.contains?(program.source, "move 0 t1.acc"), was, t1, limit)
  end

  defp timer(0, _program, _was, t1) do
    assert %{"acc" => 0, "dn" => 0, "tt" => 0} = t1
    behaviour(:idle, true)
  end

  defp done_or_timing(1), do: :done
  defp done_or_timing(_dn), do: :timing

  # Where no rung writes a member, .acc is exactly the delta formula's: nothing on the scan
  # that first sees the rung true, then the time since the ton last ran, added to .acc
  # floored at 0, and capped.
  defp exact(true, _was, _t1, _limit), do: :ok

  defp exact(false, was, t1, limit) do
    delta = since_enabled(was["en"], t1["last"], was["last"])
    assert t1["acc"] == min(max(was["acc"], 0) + delta, limit)
    behaviour(:clamped, was["acc"] + delta > limit and delta > 1_000_000)
  end

  # Decision 264: a condition as the bit it is, 1 or 0.
  defp bit(true), do: 1
  defp bit(false), do: 0

  # A note, a reach atom an oracle reports, where its condition holds, and none where not.
  defp noted(true, note), do: [note]
  defp noted(false, _note), do: []

  # The time a timer's run adds where it was timing, `en` or `tt` 1, and none where not.
  defp timing(1, elapsed), do: elapsed
  defp timing(_on, _elapsed), do: 0

  defp since_enabled(1, last, was), do: last - was
  defp since_enabled(_en, _last, _was), do: 0

  defp behaviour(_name, false), do: :ok

  defp behaviour(name, true),
    do: Process.put(:behaviours, MapSet.put(Process.get(:behaviours, MapSet.new()), name))

  defp inputs(program) do
    var_inputs = for {name, %Tag{section: :var_input}} <- program.tags, do: name
    names = Map.keys(program.tags) ++ ["zz", "Start", "t1.dn", <<255>>, :start, 7]
    Map.new(1..:rand.uniform(3), fn _ -> pair(:rand.uniform(2), var_inputs, names, program) end)
  end

  # Half the pairs set a var_input near its type's edges, so a good input map is common.
  defp pair(1, [_ | _] = var_inputs, _names, program) do
    name = pick(var_inputs)
    {name, pick(@edges[program.tags[name].type])}
  end

  defp pair(_, _var_inputs, names, _program),
    do: {pick(names), pick([0, 1, 1, 0, 2_147_483_647] ++ @junk)}

  # Records each documented kind of refusal it sees, for the reach assertion. An accepted
  # call is made twice and must give the same result: nothing in the runtime reads a clock
  # or any state but its arguments (docs/organisation.md §4.6).
  defp attempt(fun, refusals \\ @refusals, key \\ :refused) do
    result = fun.()
    assert fun.() == result, "the same call gave two results"
    {:ok, result}
  rescue
    error in ArgumentError ->
      kind = Enum.find(refusals, &String.starts_with?(error.message, &1))
      assert kind, "undocumented refusal: #{error.message}"
      reached(key, kind)
      :refused
  end

  defp reached(key, name),
    do: Process.put(key, MapSet.put(Process.get(key, MapSet.new()), name))

  # A reach where its condition holds, and none where not (decision 264).
  defp reached_when(true, key, name), do: reached(key, name)
  defp reached_when(false, _key, _name), do: nil

  # A coil's tag written with the power it receives, where the rung has one.
  defp coil_written(nil, env, _powered), do: env
  defp coil_written(coil, env, powered), do: Map.put(env, coil, bit(powered))

  # A resource's cycles 10 ms apart, the first at 0 with no time passed.
  defp cycle_elapsed(0), do: 0
  defp cycle_elapsed(_now), do: 10

  defp cycle_now(0), do: 10
  defp cycle_now(now), do: now + 10

  # ---- OE-1: the walk with online edits -------------------------------------------------

  # The refusals an edit gives, and the runtime's that it passes on, by their first words.
  @edit_refusals [
    "expected a %Logex.",
    "the candidate is",
    "this state is an instance",
    "state.",
    "test takes",
    "untest takes",
    "assemble takes",
    "cancel takes"
  ]

  @report_kinds [
    :added,
    :dn_drops,
    :dn_rises,
    :held,
    :initial_changed,
    :input,
    :ons_blocked,
    :preset,
    :preset_kept,
    :pruned,
    :resume_undone,
    :resumed,
    :unread,
    # Decision 96: a member input no logic of the program started writes any more.
    :unwritten,
    # OE-2: a configuration's edit gives these too, and every kind above by path.
    :instance_added,
    :instance_back,
    :instance_pruned,
    :instance_stopped,
    :interval,
    :joined,
    :left,
    :next_due,
    :order,
    :priority,
    # Decision 129 (M4-2): a task's watchdog, which a switch writes nothing for.
    :watchdog,
    # Decision 302: a global's qualifier, added or taken away, which a switch writes
    # nothing for.
    :retain_added,
    :retain_removed,
    # Decision 347: a var_output no rung writes, wired to a global the step holds,
    # started at the global's value, and given back by the next switch.
    :holds,
    :hold_undone
  ]

  # The kinds only a configuration's edit gives, which the walk of a lone instance's edit
  # cannot reach.
  @configuration_kinds [
    :holds,
    :hold_undone,
    :instance_added,
    :instance_back,
    :instance_pruned,
    :instance_stopped,
    :interval,
    :joined,
    :left,
    :next_due,
    :order,
    :priority,
    :watchdog
  ]

  @timer_kinds [:dn_drops, :dn_rises, :preset, :preset_kept, :resume_undone, :resumed]

  # What the walk must see happen, and its oracles check, at least once each.
  @edit_reach [
    # Decision 329: a tag's value reported as the image keeps it, a timer's `last` out.
    :retain_no_last,
    :diagnosed,
    :forecast,
    :plain_swap,
    :swap_outside,
    :swap_lacking,
    :misfit,
    :stale,
    :initial_started,
    :initial_input,
    :restart_in_edit,
    :second_test,
    :held_point,
    :held_shown,
    :held_shown_scan,
    :assembled,
    :cancelled_accepted,
    :cancelled_untested,
    :pre_followed,
    :pre_outright,
    :pre_frozen,
    :pre_restored,
    :undo_after_restart,
    :resumed_scan,
    :dn_scan,
    :round_trip,
    :round_trip_timer,
    :round_trip_resumed,
    :round_trip_started,
    :round_trip_ons,
    :ons_new,
    :ons_changed,
    :ons_written,
    :ons_untouched,
    :ons_same_side,
    :ons_pending,
    :ons_switch_edge,
    :ons_blocked_edge
  ]

  @allowed %{
    test: [:accepted, :untested],
    untest: [:testing],
    assemble: [:testing],
    cancel: [:accepted, :untested]
  }

  # One vocabulary, so two draws share their names: `start` and `stop` move between
  # var_input and var, `a`, `b` and `c` between var and var_output, `n`'s initial value
  # changes, and `r` and `t1` change type now and then, which a plain swap leaves in the
  # state and an edit refuses. Decision 29's exceptions are reached too: `n` is left out one
  # time in three, so a state can lack it where both programs declare it, and a switch
  # starts it at a changed initial value; and `sp` takes an initial value now and then, and
  # moves between var and var_input, so one whose initial value changes becomes an input.
  # `s1` is a var_output driven by a one-shot's storage bit, and `cn` the one-shot's
  # condition, which the rung writes just before it; `s1` is declared now and then with no
  # `ons` on it, and written now and then by another instruction after the `ons`, as only a
  # program with a warning can.
  defp edit_source do
    inputs = Enum.flat_map(~w(start stop), &declared(&1, pick(~w(var_input var_input var none))))
    sp = pick(["var_input sp dint", "var sp dint", "var sp dint 5", nil])
    bools = Enum.map(~w(a b c), &{&1, pick(~w(var var_output var_output))})
    r = pick([:bool, :dint, nil])
    t1 = pick([:ton, :ton, :bool, nil])
    ons = pick([nil, nil, :tags, :rung, :rung, :written])

    declarations =
      Enum.map(inputs, fn {name, section} -> "#{section} #{name} bool" end) ++
        Enum.reject([sp], &is_nil/1) ++
        Enum.map(bools, fn {name, section} -> "#{section} #{name} bool" end) ++
        Enum.take(["var_output n dint #{pick(["", "7", "9"])}"], pick([0, 1, 1])) ++
        typed("r", r) ++ typed("t1", t1) ++ timer_input(t1) ++ ons_tags(ons)

    # M6-7: each line that may take a qualifier given one now and then.
    declarations = Enum.map(declarations, &qualified/1)

    writable =
      ~w(a b c) ++
        for({name, "var"} <- inputs, do: name) ++
        for({name, :bool} <- [{"r", r}, {"t1", t1}], do: name)

    readable = writable ++ for({name, "var_input"} <- inputs, do: name) ++ timer_bit(t1)

    rungs =
      for _ <- 1..:rand.uniform(4) do
        "#{pick(~w(xic xio))} #{pick(readable)} #{pick(~w(ote ote otl otu))} #{pick(writable)}"
      end ++
        Enum.filter(["xic #{pick(readable)} move #{pick(["5", "7"] ++ sp_word(sp))} n"], fn _ ->
          :rand.uniform(2) == 1
        end) ++
        moves_into("r", r) ++
        ons_rungs(ons, readable) ++ preset_rung(t1, readable, sp) ++ timer_rung(t1)

    Enum.join(declarations ++ rungs, "\n")
  end

  # M6-7 (decision 278): a qualifier drawn on a program's `var` or `var_output` line, the
  # lines that may take one, none half the time; a variant redraws it. From a random
  # stream of its own, so that every other draw of the walk, and so its reach, is as it
  # was before M6-7.
  defp qualified("var_output " <> rest), do: "var_output " <> qualifier() <> rest
  defp qualified("var " <> rest), do: "var " <> qualifier() <> rest
  defp qualified(line), do: line

  defp qualifier do
    stream = Process.get(:qualifier_stream, :rand.seed_s(:exsss, {2026, 10, 278}))
    {n, stream} = :rand.uniform_s(4, stream)
    Process.put(:qualifier_stream, stream)
    Enum.at(["", "", "retain ", "non_retain "], n - 1)
  end

  defp unqualified(line),
    do: String.replace(line, ~r/^(var|var_output) (retain|non_retain) /, "\\1 ")

  defp declared(_name, "none"), do: []
  defp declared(name, section), do: [{name, section}]

  defp typed(_name, nil), do: []
  defp typed(name, type), do: ["var #{name} #{type}"]

  defp timer_input(:ton), do: ["var_input go bool"]
  defp timer_input(_t1), do: []

  defp timer_bit(:ton), do: ["t1.dn"]
  defp timer_bit(_t1), do: []

  # A timer no `ton` runs keeps whatever a plain swap left under its name, as a misfit.
  defp timer_rung(:ton),
    do: Enum.take(["xic go ton t1 #{pick([30, 5000])}"], :rand.uniform(3) - 1)

  defp timer_rung(_t1), do: []

  # Logic that changes the timer's `.pre`, so a switch finds one that is not a preset.
  defp preset_rung(:ton, readable, sp),
    do:
      Enum.take(
        ["xic #{pick(readable)} move #{pick(["40", "7"] ++ sp_word(sp))} t1.pre"],
        :rand.uniform(2) - 1
      )

  defp preset_rung(_t1, _readable, _sp), do: []

  defp ons_tags(nil), do: []
  defp ons_tags(_ons), do: ["var_output s1 bool", "var_output p bool", "var cn bool"]

  defp ons_rungs(:rung, readable), do: ["xic #{pick(readable)} ote cn ons s1 ote p"]

  defp ons_rungs(:written, readable),
    do: ons_rungs(:rung, readable) ++ ["xic #{pick(readable)} #{pick(~w(otu otl ote))} s1"]

  defp ons_rungs(_ons, _readable), do: []

  defp sp_word(nil), do: []
  defp sp_word(_sp), do: ["sp"]

  defp moves_into(name, :dint), do: ["move 3 #{name}"]
  defp moves_into(_name, _type), do: []

  defp edit_program do
    case Logex.compile(edit_source(), name: "p") do
      {:ok, program} -> program
      {:error, _} -> edit_program()
    end
  end

  defp variant(%Program{source: source}) do
    {declarations, rungs} = Enum.split_with(String.split(source, "\n"), &(&1 =~ ~r/^var/))
    n = "var_output n dint #{pick(["", "7", "9"])}"
    declarations = Enum.map(declarations, &String.replace(&1, ~r/^var_output n dint.*/, n))
    declarations = Enum.map(declarations, &qualified(unqualified(&1)))
    ton = "ton t1 #{pick([0, 30, 5000])}"
    rungs = Enum.map(drop_one(rungs), &String.replace(&1, ~r/ton t1 \d+/, ton))

    case Logex.compile(Enum.join(declarations ++ rungs, "\n"), name: "p") do
      {:ok, program} -> program
      {:error, _} -> edit_program()
    end
  end

  defp without_ton(%Program{source: source}) do
    lines = Enum.reject(String.split(source, "\n"), &(&1 =~ ~r/ ton t1 /))
    {:ok, program} = Logex.compile(Enum.join(lines, "\n"), name: "p")
    program
  end

  # The running program with a `ton` on its timer, where it declares one and runs none.
  defp with_ton(%Program{source: source} = p),
    do: with_ton(source =~ ~r/^var ((non_)?retain )?t1 ton$/m and not (source =~ ~r/ ton t1 /), p)

  defp with_ton(true, %Program{source: source}) do
    {:ok, program} = Logex.compile(source <> "\nxic go ton t1 #{pick([30, 5000])}", name: "p")
    program
  end

  defp with_ton(false, p), do: variant(p)

  defp drop_one([]), do: []
  defp drop_one(rungs), do: List.delete_at(rungs, :rand.uniform(length(rungs)) - 1)

  defp edit_attempt(fun), do: attempt(fun, @edit_refusals, :edit_refused)

  test "an online edit refuses every host mistake with a documented ArgumentError, and " <>
         "each step gives the report its rules and its writes say" do
    :rand.seed(:exsss, {2026, 10, 1})

    # Its rarer cases, a resume undone after a restart or a round trip that resumed a timer,
    # come up a few times a run, so the reach is measured beyond the seeds the draw was
    # tuned on: 200 walks missed an atom at 4 of the seeds 1 to 60, and 400 at none.
    for _ <- 1..400 do
      program = edit_program()
      {:ok, other} = Logex.compile(program.source, name: "q")

      walk = %{
        p: program,
        s: Runtime.instance(program),
        e: nil,
        o: nil,
        c: nil,
        points: %{},
        shows: %{},
        pre: %{},
        timed: [],
        round: nil,
        scanned: nil,
        prev: nil
      }

      edit_walk(Map.put(walk, :other, Runtime.instance(other)), 60)
    end

    assert Process.get(:edit_refused, MapSet.new()) == MapSet.new(@edit_refusals)
    assert Process.get(:kinds, MapSet.new()) == MapSet.new(@report_kinds -- @configuration_kinds)
    assert Process.get(:edit_reach, MapSet.new()) == MapSet.new(@edit_reach)
  end

  defp edit_walk(w, 0), do: w
  defp edit_walk(w, n), do: edit_walk(edit_op(op(w, :rand.uniform(12)), w), n - 1)

  # The operation that follows, as the walk or a trial run draws it; but right after a
  # switch that resumed a timer, half the time a scan, which must not catch the timer up; a
  # quarter of the time the switch back with no scan between, which gives the resume back;
  # and a quarter a restart, which starts the timer again, and then the switch back, which
  # then gives nothing back (fix F11). Resumes are rare, and a resume this edit's last
  # switch made is what each of the three needs.
  defp op(%{e: nil}, otherwise), do: otherwise
  defp op(w, otherwise), do: op(Edit.stage(w.e), names(w.timed, :resumed), otherwise)

  defp op(stage, [_ | _], _otherwise) when stage in [:testing, :untested],
    do: pick([1, 1, :back, :restart_back])

  defp op(_stage, _resumed, otherwise), do: otherwise

  defp edit_op(:back, w), do: step(back(Edit.stage(w.e)), w)
  defp edit_op(:restart_back, w), do: edit_op(:back, edit_op(10, w))

  defp edit_op(op, w) when op <= 4, do: edit_scan(w, :running)

  # One candidate in seven is a new program; the rest are the running program changed: with
  # one rung dropped, and `n`'s initial value and the timer's preset redrawn, so the two
  # keep their types, a value a plain swap left is reached, and the timer's `ton` changes
  # its preset; three in seven with its `ton` dropped, so the `ton` goes and comes back
  # while the timer is timing, which its untest resumes; or two in seven with it given
  # back, so a test resumes the timer, where it declares one and runs none (and otherwise
  # as the first). Two times in three a test and an untest with no scan between follow at
  # once, so an untest gives a resume back (fix F11).
  defp edit_op(op, %{e: nil, p: p} = w) when op in [5, 6],
    do:
      pick([&Function.identity/1, &there_and_back/1, &there_and_back/1]).(
        accept(
          pick([
            edit_program(),
            variant(p),
            without_ton(p),
            without_ton(p),
            without_ton(p),
            with_ton(p),
            with_ton(p)
          ]),
          w
        )
      )

  defp edit_op(op, w) when op in 5..9, do: step(pick([:test, :untest, :assemble, :cancel]), w)

  defp edit_op(10, %{p: p, s: s} = w) do
    {:ok, s} = edit_attempt(fn -> Runtime.restart(p, s, :cold) end)
    edit_reach(:restart_in_edit, w.e != nil)
    %{w | s: s, timed: [], round: nil, shows: %{}}
  end

  # A plain swap, within the runtime's contract while no edit is open: a scan of another
  # program over the state. An edit often follows, and is accepted only against a program
  # that has run the state: a variant of it, which keeps its types, so a value the swap
  # left that does not fit is reached; or the program swapped out, whose tags the state
  # still holds.
  defp edit_op(11, %{e: nil} = w), do: swap(edit_program(), w)

  # With an edit open, a trial run: a test, a scan of the candidate, an untest and a scan
  # of the original, each step refused where the stage does not allow it; or a test and an
  # untest with no scan between. A timer whose `ton` the candidate drops is then given it
  # back while it was timing. Or the edit is finalised at one boundary, a test and an
  # assemble, and another taken before any scan, so a one-shot it blocked is still pending
  # (fix F2).
  defp edit_op(11, w), do: pick([&trial/1, &trial/1, &there_and_back/1, &again/1]).(w)

  # A host mistake: a renamed candidate, another program's state, a bad state, something
  # that is not a program or an edit, or an edit given another program's state.
  defp edit_op(12, %{p: p, s: s} = w) do
    {:ok, renamed} = Logex.compile(p.source, name: "q")
    {candidate, step} = {edit_program(), pick([:test, :untest, :assemble, :cancel])}

    {junk, bad} =
      {pick([nil, %{}, renamed.rungs]), pick([%{s | switched: nil}, %{s | now: -1}, nil])}

    not_edit = pick([junk, p])

    calls =
      [
        fn -> Edit.accept(p, renamed, s) end,
        fn -> Edit.accept(p, candidate, w.other) end,
        fn -> Edit.accept(junk, p, s) end,
        fn -> Edit.accept(p, junk, s) end,
        fn -> Edit.accept(p, p, bad) end,
        fn -> apply(Edit, step, [not_edit, s]) end,
        fn -> Edit.running(not_edit) end,
        fn -> Edit.stage(not_edit) end
      ] ++ open_mistakes(w, step, bad)

    assert :refused = edit_attempt(pick(calls))
    w
  end

  # Decision 171: a swap to a program under which a value the state holds is an integer
  # outside its tag's type, `r`'s 3 under a bool, is the host's mistake, refused by the
  # swap's first call, the state kept as it was; and since decision 173 so is a value that
  # is no integer under a bool or a dint, a timer's map under what is now a bool, and since
  # decision 184 an integer under what is now a timer; the rule restated, with no call into
  # Logex.Declarations.
  # Decision 654: a swap whose program declares a timer the state does not hold, one the
  # walk's programs add, is refused by the swap's first call, the state kept. The walk then
  # hands the timer in as a map of no members, which is a timer held, and swaps on.
  defp swap(new, w), do: held(Enum.filter(new.tags, &lacking?(&1, w.s.env)), new, w)

  defp lacking?({name, %Tag{type: %Logex.FbType{name: "ton"}}}, env),
    do: not is_map_key(env, name)

  defp lacking?(_no_timer, _env), do: false

  defp held([], new, w),
    do: swapped(Enum.any?(w.s.env, &outside_type?(new.tags, &1)), new, w)

  defp held(lacked, new, w) do
    edit_reach(:swap_lacking, true)
    assert :refused = edit_attempt(fn -> Runtime.scan(new, w.s, 0) end)
    env = Enum.reduce(lacked, w.s.env, fn {name, _tag}, env -> Map.put(env, name, %{}) end)
    held([], new, %{w | s: %{w.s | env: env}})
  end

  defp swapped(true, new, w) do
    edit_reach(:swap_outside, true)
    assert :refused = edit_attempt(fn -> Runtime.scan(new, w.s, 0) end)
    w
  end

  defp swapped(false, new, %{p: old} = w) do
    edit_reach(:plain_swap, true)
    swapped = edit_scan(%{w | p: new}, :plain_swap)
    candidate = pick([variant(swapped.p), old])
    pick([&edit_op(1, &1), &accept(candidate, &1), &step(:test, accept(candidate, &1))]).(swapped)
  end

  defp outside_type?(tags, {name, value}), do: outside_type?(Map.get(tags, name), value)

  defp outside_type?(%Tag{type: :bool}, value) when is_integer(value), do: value not in 0..1

  defp outside_type?(%Tag{type: :dint}, value) when is_integer(value),
    do: value not in -2_147_483_648..2_147_483_647

  defp outside_type?(%Tag{type: type}, _no_integer) when type in [:bool, :dint], do: true

  # Decision 184: an instance's tag holds a map of its members, so a swap that leaves a
  # bool's or a dint's value under what is now a timer is refused too.
  defp outside_type?(%Tag{type: %Logex.FbType{}}, value), do: not is_map(value)
  defp outside_type?(%Tag{type: {:block, _}}, value), do: not is_map(value)
  defp outside_type?(_tag, _value), do: false

  defp open_mistakes(%{e: nil}, _step, _bad), do: []

  defp open_mistakes(%{e: edit} = w, step, bad),
    do: [fn -> Edit.test(edit, w.other) end, fn -> apply(Edit, step, [edit, bad]) end]

  defp trial(w) do
    w = step(:untest, edit_op(1, step(:test, w)))
    edit_op(op(w, 1), w)
  end

  defp back(:testing), do: :untest
  defp back(:untested), do: :test

  defp there_and_back(w), do: step(:untest, step(:test, w))

  defp again(w) do
    w = step(:assemble, step(:test, w))
    step(:test, accept(variant(w.p), w))
  end

  # A scan of the program the host runs, with inputs that fit: the host's image of its
  # outputs takes what the scan gives. A plain swap's scan catches a frozen timer up, as
  # it always has, so only another is held to the bound on what a timer gains.
  defp edit_scan(%{p: p} = w, scan) do
    inputs =
      for {name, %Tag{section: :var_input, type: type}} <- p.tags,
          :rand.uniform(2) == 1,
          into: %{},
          do: {name, pick(@edges[type] |> Enum.take(2))}

    elapsed = pick([0, 10, 25, 5000])
    {:ok, s} = edit_attempt(fn -> Runtime.put_inputs(p, w.s, inputs) end)
    {:ok, {outputs, later}} = edit_attempt(fn -> Runtime.scan(p, s, elapsed) end)
    assert Enum.sort(Map.keys(outputs)) == outputs_of(p)
    assert later.switched == false
    timed!(scan, p, s, later, w.timed)
    pulsed!(scan, p, s, later, outputs, w.prev)
    shown_scan!(scan, outputs, w.shows)
    prev = %{rung: ons_line(p), cn: later.env["cn"]}

    %{
      w
      | s: later,
        points: Map.merge(w.points, outputs),
        timed: [],
        round: nil,
        prev: prev,
        shows: %{}
    }
  end

  defp accept(candidate, %{p: p, s: s} = w),
    do: edit_accepted(edit_attempt(fn -> Edit.accept(p, candidate, s) end), candidate, w)

  defp edit_accepted({:ok, {:ok, edit, forecast}}, candidate, %{p: p, s: s} = w) do
    report!(forecast)
    assert {_, _, ^forecast} = Edit.test(edit, s)
    assert Edit.stage(edit) == :accepted and Edit.running(edit) == p
    edit_reach(:forecast, true)
    %{w | e: edit, o: p, c: candidate, pre: %{}, scanned: nil}
  end

  defp edit_accepted({:ok, {:error, diagnostics}}, candidate, %{p: p} = w) do
    assert Enum.all?(diagnostics, &match?(%Diagnostic{stage: :edit, severity: :error}, &1))
    assert Enum.map(diagnostics, & &1.line) == Enum.sort(Enum.map(diagnostics, & &1.line))
    cited = for d <- diagnostics, do: d.message |> String.split("`") |> Enum.at(1)

    retyped =
      for {name, %Tag{type: type}} <- candidate.tags,
          match?(%Tag{}, p.tags[name]) and p.tags[name].type != type,
          do: name

    assert Enum.sort(cited) == Enum.sort(retyped) and retyped != []
    edit_reach(:diagnosed, true)
    w
  end

  defp step(name, %{e: nil, s: s} = w) do
    assert :refused = edit_attempt(fn -> apply(Edit, name, [nil, s]) end)
    w
  end

  defp step(name, %{e: edit, s: s} = w) do
    stage = Edit.stage(edit)
    result = edit_attempt(fn -> apply(Edit, name, [edit, s]) end)
    stepped(name, stage, stage in @allowed[name], result, w)
  end

  defp stepped(_name, _stage, false, result, w) do
    assert result == :refused, "a step at the wrong stage was accepted"
    w
  end

  defp stepped(name, stage, true, {:ok, {next, later, report}}, %{s: before} = w)
       when name in [:test, :untest] do
    report!(report)

    assert later == %{
             before
             | env: rebuilt(before.env, report),
               switched: true,
               ons_blocked: names(report, :ons_blocked)
           }

    to = Edit.running(next)
    switched!(w.p, to, before, later, report, {name, stage})
    requalified!(w.p, to, later, report)
    held!(w.p, to, report, later, w.points)
    pre = timers!(w.p, to, before, later, report, w.pre)
    scanned = ons!(sides(name, w), before, later, report, w.scanned)
    edit_reach(:second_test, name == :test and stage == :untested)
    round = round_trip!(name, w.round, {w.p, to, stage}, before, later, report)

    timed =
      for {kind, _, _} = entry <- report, kind in [:dn_drops, :dn_rises, :resumed], do: entry

    %{
      w
      | e: next,
        s: later,
        p: to,
        pre: pre,
        timed: timed,
        round: round,
        scanned: scanned,
        shows: shown(report, to)
    }
  end

  defp stepped(:cancel, :accepted, true, {:ok, {program, later, report}}, %{s: before} = w) do
    assert {program, later, report} == {w.o, before, []}
    edit_reach(:cancelled_accepted, true)
    %{w | e: nil, p: program, round: nil}
  end

  defp stepped(name, _stage, true, {:ok, {kept, later, report}}, %{s: before} = w) do
    report!(report)
    dropped = dropped(name, w)
    assert kept == Edit.running(w.e)
    assert later == %{before | env: rebuilt(before.env, report)}
    assert Enum.sort(Map.keys(later.env)) == Enum.sort(Map.keys(kept.tags))

    assert for({:pruned, tag, value} <- report, do: {tag, value}) ==
             Enum.sort(
               for {tag, value} <- before.env, not Map.has_key?(kept.tags, tag), do: {tag, value}
             )

    held!(dropped, kept, report, before, w.points)
    edit_reach(pruned(name), true)
    %{w | e: nil, s: later, p: kept, round: nil, shows: shown(report, kept)}
  end

  defp dropped(:assemble, w), do: w.o
  defp dropped(:cancel, w), do: w.c

  defp pruned(:assemble), do: :assembled
  defp pruned(:cancel), do: :cancelled_untested

  defp report!(report) do
    assert report == Enum.sort(report)
    keys = for {kind, name, _detail} <- report, do: {kind, name}
    assert keys == Enum.uniq(keys)

    for {kind, name, _detail} <- report do
      assert kind in @report_kinds and is_binary(name)
      reached(:kinds, kind)
    end
  end

  # The writes a report lists, applied to a state's env.
  defp rebuilt(env, report), do: Enum.reduce(report, env, &write/2)

  defp write({kind, name, value}, env) when kind in [:added, :input],
    do: Map.put(env, name, value)

  defp write({:preset, name, {_from, to}}, env), do: put_in(env, [name, "pre"], to)
  defp write({:resumed, name, gap}, env), do: update_in(env, [name, "last"], &(&1 + gap))
  defp write({:resume_undone, name, gap}, env), do: update_in(env, [name, "last"], &(&1 - gap))
  defp write({:pruned, name, _value}, env), do: Map.delete(env, name)
  defp write(_fact, env), do: env

  # M6-7 (decisions 278 and 302): a tag both programs declare, of one type, whose line
  # says `retain` in one program's text and not in the other's, reported with the value
  # the state holds after the switch, which writes nothing for it.
  defp requalified!(from, to, later, report) do
    expected =
      for {tag, %Tag{type: type}} <- to.tags,
          match?(%Tag{type: ^type}, from.tags[tag]),
          kept <- [retained_line?(to.source, tag)],
          kept != retained_line?(from.source, tag),
          do: {retain_kind(kept), tag, image_kept(Map.fetch!(later.env, tag))}

    assert for(
             {kind, _, _} = entry <- report,
             kind in [:retain_added, :retain_removed],
             do: entry
           ) ==
             Enum.sort(expected)

    edit_reach(
      :retain_no_last,
      Enum.any?(expected, fn {_kind, tag, value} -> is_map(value) and value != later.env[tag] end)
    )
  end

  # Decision 329, restated: a value is what the retained image keeps, a timer's map
  # without its `last`, at any depth, and an array a list, as a host is given one.
  defp image_kept(%{"pre" => _, "last" => _} = timer), do: image_kept(Map.delete(timer, "last"))
  defp image_kept(%{} = map), do: Map.new(map, fn {key, value} -> {key, image_kept(value)} end)

  defp image_kept(tuple) when is_tuple(tuple),
    do: Enum.map(Tuple.to_list(tuple), &image_kept/1)

  defp image_kept(value), do: value

  defp retained_line?(source, tag), do: source =~ ~r/^(var|var_output) retain #{tag} /m

  defp retain_kind(true), do: :retain_added
  defp retain_kind(false), do: :retain_removed

  # A switch's rules, restated from the two programs: which tags start, at what value,
  # which inputs go live or unread, and which initial values changed.
  defp switched!(from, to, before, later, report, {name, stage}) do
    first_test? = name == :test and stage == :accepted
    initial = Program.initial_env(to)

    started = starts(from, to, before.env, first_test?)
    inputs = var_inputs(to)
    assert names(report, :added) == Enum.sort(started -- inputs)

    assert names(report, :input) ==
             Enum.sort(
               Enum.uniq((inputs -- var_inputs(from)) ++ (started -- (started -- inputs)))
             )

    assert names(report, :unread) == Enum.sort(var_inputs(from) -- inputs)

    for {kind, tag, value} <- report, kind in [:added, :input, :unread] do
      assert value == Map.get(later.env, tag, 0)
      assert kind == :unread or value == entry_value(tag in started, initial, before.env, tag)
    end

    old = Program.initial_env(from)

    changed =
      for {tag, %Tag{type: type}} <- to.tags,
          type in [:bool, :dint],
          match?(%Tag{type: ^type}, from.tags[tag]),
          old[tag] != initial[tag],
          do: tag

    reported = for tag <- changed, tag not in started, tag not in inputs, do: tag

    assert for({:initial_changed, _, _} = entry <- report, do: entry) ==
             Enum.sort(for tag <- reported, do: {:initial_changed, tag, {old[tag], initial[tag]}})

    edit_reach(:initial_started, Enum.any?(changed, &(&1 in started)))
    edit_reach(:initial_input, Enum.any?(changed, &(&1 in inputs and &1 not in started)))

    edit_reach(
      :misfit,
      first_test? and
        Enum.any?(started, &(Map.has_key?(before.env, &1) and Map.has_key?(from.tags, &1)))
    )

    edit_reach(
      :stale,
      first_test? and
        Enum.any?(started, &(Map.has_key?(before.env, &1) and not Map.has_key?(from.tags, &1)))
    )

    # Decision 96: `t1.pre`, which the program stopped moves a value into and the program
    # started does not, where it declares `t1` a timer, keeps its value and is reported.
    assert for({:unwritten, _, _} = entry <- report, do: entry) ==
             unwritten(moves_pre?(from) and not moves_pre?(to) and ton?(to), later.env)
  end

  defp moves_pre?(%Program{source: source}), do: source =~ ~r/ move \S+ t1\.pre$/m
  defp ton?(%Program{tags: tags}), do: match?(%Tag{type: %Logex.FbType{name: "ton"}}, tags["t1"])

  defp unwritten(true, env), do: [{:unwritten, "t1.pre", member_at(env["t1"], "pre")}]
  defp unwritten(false, _env), do: []

  defp member_at(%{} = instance, member), do: Map.get(instance, member, 0)
  defp member_at(_not_an_instance, _member), do: 0

  # The tags a switch starts at their initial value, from the text and the state: one the
  # state lacks, and at the first test one the candidate adds or whose value does not fit.
  defp starts(from, to, env, first_test?),
    do:
      for(
        {tag, declared} <- to.tags,
        not Map.has_key?(env, tag) or
          (first_test? and
             (not Map.has_key?(from.tags, tag) or not typed_as?(declared, env[tag]))),
        do: tag
      )

  # A tag started holds its initial value; any other the value it held, a section change
  # included (decision 25).
  defp entry_value(true, initial, _env, tag), do: initial[tag]
  defp entry_value(false, _initial, env, tag), do: env[tag]

  defp typed_as?(%Tag{type: :bool}, value), do: value in [0, 1]

  defp typed_as?(%Tag{type: :dint}, value),
    do: is_integer(value) and value in -2_147_483_648..2_147_483_647//1

  defp typed_as?(%Tag{}, %{} = timer), do: Enum.sort(Map.keys(timer)) == ~w(acc dn en last pre tt)
  defp typed_as?(%Tag{}, _value), do: false

  # Decision 20 restated from the text, and F4 checked against the host's own image: a
  # held output is one of either program's outputs that the program stopped (or dropped)
  # wrote, and the program kept does not write as an output. One the program kept shows
  # holds the state's value, and every such one is reported; one it does not show holds
  # what the host last received for it, and is reported only when the edit knows it.
  defp held!(stopped, kept, report, state, points) do
    expected =
      for tag <- Enum.uniq(outputs_of(stopped) ++ outputs_of(kept)),
          writes?(stopped, tag),
          not (tag in outputs_of(kept) and writes?(kept, tag)),
          do: tag

    reported = names(report, :held)
    assert reported -- expected == []
    assert Enum.filter(expected, &(&1 in outputs_of(kept))) -- reported == []

    for {:held, tag, value} <- report do
      held_value(tag in outputs_of(kept), tag, value, state, points)
    end
  end

  defp held_value(true, tag, value, state, _points) do
    assert value == Map.get(state.env, tag, 0)
    edit_reach(:held_shown, true)
  end

  defp held_value(false, tag, value, _state, points) do
    assert Map.fetch(points, tag) == {:ok, value}
    edit_reach(:held_point, true)
  end

  # F4, independently of the edit: a held output the program that runs next still shows is
  # what that program's next scan gives the host, unless a restart comes first.
  defp shown(report, kept),
    do: for({:held, tag, value} <- report, tag in outputs_of(kept), into: %{}, do: {tag, value})

  defp shown_scan!(:running, outputs, shows) do
    assert Map.take(outputs, Map.keys(shows)) == shows
    edit_reach(:held_shown_scan, shows != %{})
  end

  defp shown_scan!(_plain_swap, _outputs, _shows), do: :ok

  defp writes?(program, tag),
    do:
      Regex.match?(
        ~r/(^|\s)((ote|otl|otu|ons) #{tag}|move \S+ #{tag})(\s|$)/m,
        program.source
      )

  # Decision 23 and fixes F1 and F6, restated from the two programs' text: each timer
  # either program declares, as the start rules left it, takes the `.pre` the walk's own
  # record of the edit's last switch, or the presets, say; is reported so; and resumes where it
  # was timing and not run since. Returns the record for the next switch: for each timer,
  # the `.pre` this switch left and the one it found.
  #
  # Decisions 339 to 341: a timer's time runs only while a program that runs it holds the
  # instance. The record's `:hold`, `{held, prior}`, restated from the walk's own record of
  # the switches: the time from which the program that holds the instance has held it, and
  # the time the other held it from before, nil before the edit's first switch. A switch
  # with no scan since the last, whose clock a lone instance's scans alone move, only gives
  # the instance back, the two swapped; any other ends the hold of the program it stops.
  defp timers!(from, to, before, later, report, record) do
    started = rebuilt(before.env, for({k, _, _} = e <- report, k in [:added, :input], do: e))
    timers = Enum.uniq(timers_of(from) ++ timers_of(to))
    {given?, {held, _prior} = hold} = given_back(record, before)

    {expected, next} =
      Enum.reduce(timers, {[], %{}}, fn tag, {expected, next} ->
        timer!(
          started[tag],
          {tag, ton_of(from, tag), ton_of(to, tag)},
          {later, given?, held},
          record[tag],
          {expected, next}
        )
      end)

    assert for({kind, _, _} = entry <- report, kind in @timer_kinds, do: entry) ==
             Enum.sort(expected)

    Map.put(next, :hold, hold_after(given?, hold, later.now))
  end

  defp given_back(%{hold: hold}, %Instance{switched: true}), do: {true, hold}
  defp given_back(%{hold: hold}, _scanned), do: {false, hold}
  defp given_back(_first, _state), do: {false, {nil, nil}}

  defp hold_after(true, {held, prior}, _now), do: {prior, held}
  defp hold_after(false, {held, _prior}, now), do: {now, held}

  # A timer's map may lack members: a plain swap that writes `t1.pre` where the program
  # swapped out held a bool leaves `%{"pre" => 40}`, which no `ton` has run since.
  defp timer!(%{"pre" => pre} = was, {tag, from, to}, {later, given?, held}, undo, acc) do
    {expected, next} = acc
    {how, target} = pre_target(undo, pre, from, to)
    now = later.now
    found = was["last"]
    edit_reach(:undo_after_restart, given? and found?(undo) and not left?(undo, found))
    was = resume_undone(was, undo, given?)
    # A switch that only gives the instance back resumes nothing more.
    resumed? = from == nil and to != nil and was["en"] == 1 and was["last"] < now and not given?
    moved = Map.put(was, "pre", target)
    last = resumed_to(resumed?, was["last"], {now, held})
    assert later.env[tag] == last_put(moved, last)

    entries =
      preset_entries(tag, pre, target, to, {was, caught_up(was, last, now)}) ++
        last_entries(tag, found, last)

    edit_reach(how, target != pre or how == :pre_frozen)
    {entries ++ expected, Map.put(next, tag, {target, pre, last_moved(found, last)})}
  end

  defp timer!(_not_a_timer, _timer, _later, _undo, acc), do: acc

  # A map a plain swap left with no `last` keeps none.
  defp last_put(timer, nil), do: timer
  defp last_put(timer, last), do: Map.put(timer, "last", last)

  # A resume moves `last` on by the time the program stopped has held the instance, from
  # the later of `last` and its hold's start (decisions 336 and 339), to `now` where the
  # hold is from before the edit.
  defp resumed_to(true, last, {now, held}), do: last + now - max(last, held || last)
  defp resumed_to(false, last, _clock), do: last

  # The net move of `last`, on a resume and back a resume given back.
  defp last_entries(tag, found, last) when last > found, do: [{:resumed, tag, last - found}]
  defp last_entries(tag, found, last) when last < found, do: [{:resume_undone, tag, found - last}]
  defp last_entries(_tag, _found, _last), do: []

  defp last_moved(same, same), do: nil
  defp last_moved(found, left), do: {found, left}

  defp left?({_, _, {_found, left}}, left), do: true
  defp left?(_undo, _last), do: false

  # Where this edit's last switch moved the timer's `last`, a resume or a resume given
  # back, and no scan has run since, a `last` still where it left it goes back to the one
  # that switch found (decision 336, both ways); not after a restart, which started the
  # timer again.
  defp resume_undone(%{"last" => left} = was, {_, _, {found, left}}, true),
    do: Map.put(was, "last", found)

  defp resume_undone(was, _undo, _switched), do: was

  defp found?({_, _, last}), do: last != nil
  defp found?(nil), do: false

  defp pre_target({pre, found, _last}, pre, _from, _to), do: {:pre_restored, found}
  defp pre_target(_undo, pre, from, nil) when from != nil and pre != 0, do: {:pre_frozen, pre}
  defp pre_target(_undo, pre, _from, nil), do: {:frozen_unseen, pre}
  defp pre_target(_undo, _pre, nil, to), do: {:pre_outright, to}
  defp pre_target(_undo, from, from, to), do: {:pre_followed, to}
  defp pre_target(_undo, pre, _from, _to), do: {:kept, pre}

  defp preset_entries(_tag, pre, pre, to, _was) when to in [nil, pre], do: []
  defp preset_entries(tag, pre, pre, to, _was), do: [{:preset_kept, tag, {pre, to}}]

  defp preset_entries(tag, pre, target, nil, _was), do: [{:preset, tag, {pre, target}}]

  defp preset_entries(tag, pre, target, _to, was),
    do: [{:preset, tag, {pre, target}} | dn_forecast(tag, was, target)]

  # F6's forecast, with the time a timer timing at its last run catches up at its next,
  # from that run to the switch (the review after Milestone 6, b4-edit-3, and decision 381):
  # a drop only where `.acc` and that time stay below the new `.pre`, a rise where they
  # reach it.
  defp dn_forecast(tag, {%{"dn" => 1, "acc" => acc}, caught}, pre)
       when max(acc, 0) + caught < pre,
       do: [{:dn_drops, tag, {max(acc, 0), pre}}]

  defp dn_forecast(tag, {%{"dn" => 0, "en" => 1, "acc" => acc}, caught}, pre)
       when max(acc, 0) + caught >= pre,
       do: [{:dn_rises, tag, {max(acc, 0), pre}}]

  defp dn_forecast(_tag, _was, _pre), do: []

  defp caught_up(%{"en" => 1}, last, now) when is_integer(last) and now > last, do: now - last
  defp caught_up(_was, _last, _now), do: 0

  # The timers a program declares, and the preset of the `ton` that runs one, from its text.
  defp timers_of(program),
    do:
      for(
        [_, tag] <- Regex.scan(~r/^var (?:(?:non_)?retain )?(\S+) ton$/m, program.source),
        do: tag
      )

  defp ton_of(program, tag), do: preset_of(Regex.run(~r/(^|\s)ton #{tag} (\d+)/, program.source))

  defp preset_of([_, _, preset]), do: String.to_integer(preset)
  defp preset_of(nil), do: nil

  # Independent of the rules, a scan's timers against `ton` itself. Resume: no scan lets
  # a timer its program runs gain more than the scan's own time, as one caught up after a
  # switch would; reached where the last switch resumed the timer, and catching up would
  # have broken the bound. F6: the scan right after a switch, with the timer's rung true and
  # its `.pre` as the switch left it, drops `.dn` where the switch said it would, unless
  # `.pre` - `.acc` ms passed, and raises it where the switch said it would (forecast!/5).
  defp timed!(:plain_swap, _program, _before, _later, _timed), do: :ok

  defp timed!(:running, program, before, later, timed) do
    dt = later.now - before.now

    for tag <- timers_of(program), ton_of(program, tag) != nil do
      was = acc_of(before.env[tag])
      timer = later.env[tag]
      assert timer["acc"] <= was + dt

      edit_reach(
        :resumed_scan,
        tag in names(timed, :resumed) and timer["en"] == 1 and was + dt < max(timer["pre"], 0)
      )

      for {kind, ^tag, {acc, pre}} <- timed, kind in [:dn_drops, :dn_rises] do
        forecast!(kind, {acc, pre}, before.env[tag], timer, dt)
      end
    end
  end

  # A forecast speaks of the timer as the switch left it, a drop of a `.dn` at 1 and a rise
  # of one at 0, and is borne out by the next scan wherever the rung is true and `.pre` as
  # it was.
  defp forecast!(kind, {acc, pre}, was, timer, dt) do
    assert {was["dn"], acc, pre} == {dn_before(kind), acc_of(was), was["pre"]}

    borne_out(
      timer["en"] == 1 and timer["pre"] == pre and (kind == :dn_rises or dt < pre - acc),
      kind,
      timer
    )
  end

  defp borne_out(true, kind, timer) do
    assert timer["dn"] == 1 - dn_before(kind)
    edit_reach(:dn_scan, true)
  end

  defp borne_out(false, _kind, _timer), do: nil

  defp dn_before(:dn_drops), do: 1
  defp dn_before(:dn_rises), do: 0

  defp acc_of(%{"acc" => acc}), do: max(acc, 0)
  defp acc_of(_not_a_timer), do: 0

  # F1 and F11, independent of the rules and of the reports: a test then an untest with no
  # scan between leaves the original's tags as they were, and so its next scan's outputs, a
  # timer the test resumed included, but for the writes no untest undoes, found from the
  # two programs' text and the state: a tag either switch started, which the state lacked
  # or (at a first test) held a value of the wrong type for, at its initial value. A test
  # starts the round; an untest that follows it at once ends it; a scan, a restart,
  # accept, assemble and cancel clear it, through the walk.
  defp round_trip!(:test, _round, {from, to, stage}, before, _later, report) do
    started = starts(from, to, before.env, stage == :accepted)
    {before, report, Map.merge(before.env, Map.take(Program.initial_env(to), started))}
  end

  defp round_trip!(:untest, nil, _programs, _before, _later, _report), do: nil

  defp round_trip!(:untest, {was, tested, kept}, {_from, original, _stage}, before, later, report) do
    lacked = for {tag, _} <- original.tags, not Map.has_key?(before.env, tag), do: tag
    initial = Program.initial_env(original)
    expected = %{was | env: Map.merge(kept, Map.take(initial, lacked))}
    tags = Map.keys(original.tags)
    assert Map.take(later.env, tags) == Map.take(expected.env, tags)
    # Before a first scan, which blocks every `ons`, the list makes no difference.
    assert later.ons_blocked == was.ons_blocked or was.first
    {outputs, _} = Runtime.scan(original, expected, 10)
    assert {^outputs, _} = Runtime.scan(original, later, 10)
    edit_reach(:round_trip, true)

    edit_reach(
      :round_trip_timer,
      Enum.any?(tested ++ report, &(elem(&1, 0) in [:preset, :preset_kept]))
    )

    edit_reach(:round_trip_resumed, names(tested, :resumed) != [])

    edit_reach(
      :round_trip_started,
      Enum.any?(original.tags, fn {tag, _} ->
        not Map.has_key?(was.env, tag) and Map.has_key?(kept, tag) and kept[tag] != initial[tag]
      end)
    )

    edit_reach(:round_trip_ons, names(tested, :ons_blocked) != [])
    nil
  end

  # Decision 21 and fixes F2, F3 and F7, restated from the two programs' text, with the
  # walk's own record of which side of the edit left the storage bits and what is pending
  # against it: `s1` is blocked where the program started has its `ons`, unless the side
  # that last scanned is the one started, or has that `ons` in the same rung text and
  # writes `s1` no other way; or where it is pending and the program started has its
  # `ons`. Returns the record for the next switch.
  defp ons!({stops, sides}, before, later, report, scanned) do
    {last, pending} = scanned = ons_basis(scanned, before, stops)
    to = sides[started(stops)]
    {own, how} = own_blocks(last == stops, sides[last], to, before)
    kept = for "s1" <- pending, ons_line(to) != nil, do: "s1"
    assert names(report, :ons_blocked) == Enum.sort(Enum.uniq(own ++ kept))

    for {:ons_blocked, bit, value} <- report, do: assert(value == later.env[bit])

    edit_reach(how, how != :none)
    edit_reach(:ons_pending, own == [] and kept != [])
    scanned
  end

  defp sides(:test, w), do: {:original, %{original: w.o, candidate: w.c}}
  defp sides(:untest, w), do: {:candidate, %{original: w.o, candidate: w.c}}

  defp started(:original), do: :candidate
  defp started(:candidate), do: :original

  defp ons_basis(_known, %Instance{switched: false}, stops), do: {stops, []}
  defp ons_basis(nil, %Instance{ons_blocked: pending}, stops), do: {stops, pending}
  defp ons_basis(known, _state, _stops), do: known

  defp own_blocks(false, _last, to, _before), do: {[], same_side(ons_line(to))}

  defp own_blocks(true, last, to, before),
    do: own_ons(ons_line(last), ons_line(to), elsewhere?(last), Map.has_key?(before.env, "s1"))

  defp same_side(nil), do: :none
  defp same_side(_rung), do: :ons_same_side

  defp own_ons(_rung, nil, _elsewhere?, _existing?), do: {[], :none}
  defp own_ons(nil, _rung, _elsewhere?, true), do: {["s1"], :ons_new}
  defp own_ons(nil, _rung, _elsewhere?, false), do: {["s1"], :none}
  defp own_ons(rung, rung, true, _existing?), do: {["s1"], :ons_written}
  defp own_ons(rung, rung, false, _existing?), do: {[], :ons_untouched}
  defp own_ons(_rung, _changed, _elsewhere?, _existing?), do: {["s1"], :ons_changed}

  # The rung of the program's `ons`, as its text, and whether anything else writes `s1`.
  defp ons_line(program),
    do: Enum.find(String.split(program.source, "\n"), &String.contains?(&1, " ons s1 "))

  defp elsewhere?(program),
    do: Regex.match?(~r/(^|\s)((ote|otl|otu) s1|move \S+ s1)(\s|$)/m, program.source)

  # F11, independent of the rules: a one-shot pulses only if the previous scan ran the same
  # `ons` rung text with its condition 0. Read where the program scanned writes `s1` through
  # its `ons` alone, as a one-shot's own scans then bear it out, and not at a plain swap's
  # scan, which nothing blocks. Reached by a real edge on the scan right after a switch,
  # and by a block that kept a would-be pulse off.
  defp pulsed!(:plain_swap, _program, _state, _later, _outputs, _prev), do: :ok

  defp pulsed!(:running, program, state, later, outputs, prev),
    do: pulse!(ons_line(program), elsewhere?(program), state, later, outputs, prev)

  defp pulse!(nil, _elsewhere?, _state, _later, _outputs, _prev), do: :ok
  defp pulse!(_rung, true, _state, _later, _outputs, _prev), do: :ok

  defp pulse!(rung, false, state, _later, %{"p" => 1}, prev) do
    assert %{rung: ^rung, cn: 0} = prev
    edit_reach(:ons_switch_edge, state.switched)
  end

  defp pulse!(_rung, false, state, later, %{"p" => 0}, _prev),
    do:
      edit_reach(
        :ons_blocked_edge,
        "s1" in state.ons_blocked and later.env["cn"] == 1 and state.env["s1"] == 0 and
          not state.first
      )

  defp names(report, kind), do: for({^kind, name, _} <- report, do: name)

  defp var_inputs(program),
    do: Enum.sort(for {name, %Tag{section: :var_input}} <- program.tags, do: name)

  defp outputs_of(program),
    do: Enum.sort(for {name, %Tag{section: :var_output}} <- program.tags, do: name)

  defp edit_reach(name, true), do: reached(:edit_reach, name)

  defp edit_reach(_name, false), do: :ok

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

  # A task's sample of its trigger's global, none for a task with no trigger.
  defp sampled(nil, _globals), do: nil
  defp sampled(trigger, globals), do: globals[trigger]

  # The continuous task's name, nil for any other.
  defp continuous_of(%{continuous: true, name: name}), do: name
  defp continuous_of(_task), do: nil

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

  defp overlapped(missed, task, events) when missed > 0,
    do: [{:overlap, task.name, missed} | events]

  defp overlapped(_missed, _task, events), do: events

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

  # A connection's far end, a global by its name or a constant.
  defp connected_value(global, model) when is_binary(global), do: model.globals[global]
  defp connected_value(constant, _model), do: constant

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

  # ---- M2-5: the walk with online edits of programs that hold blocks --------------------

  # Versions of a block `blk`, of a block `wrap` that holds one, and programs that hold
  # either, drawn so that two programs share their names: a body changed in its `ons` rung,
  # a member added with an initial value that changes, a member whose kind changes, and a
  # timer added, dropped or given one of three presets, or whose `.pre` logic moves; `wrap`
  # runs its `blk` always, under
  # a condition, under a one-shot of its own, or not at all; a program runs `x` under a
  # condition or not, holds a `wrap`, or a second `blk` it runs or does not.
  @fb_blk [
    "var e bool\nxic go ons e ote p",
    "var e bool\nxio go ons e ote p",
    "var e bool\nvar n dint 2\nxic go ons e ote p\nxic go move 3 n",
    "var e dint\nxic go move 1 e\nxic go ote p",
    "var t1 ton\nxic go ton t1 50\nxic t1.dn ote p",
    "var t1 ton\nxic go ton t1 80\nxic t1.dn ote p",
    "var e bool\nvar t1 ton\nxic go ons e ote p\nxic go ton t1 50",
    "var e bool\nvar n dint 5\nxic go ons e ote p\nxic go move 3 n",
    "var e bool\nvar t1 ton\nxic go ons e ote p\nxic t1.dn ote p",
    "var t1 ton\nxic go ton t1 20\nxic t1.dn ote p",
    "var t1 ton\nxic go ton t1 50\nxic go move 7 t1.pre\nxic t1.dn ote p"
  ]

  @fb_wrap [
    "cal inner a q",
    "xic a cal inner a q",
    "var k bool\nxic a ons k cal inner a q",
    "xic a ote q"
  ]

  @fb_head "var_input g bool\nvar_input h bool\nvar_input en bool\nvar_output p bool\nvar_output q bool\n"

  @fb_programs [
    "var x blk\nxic en cal x g p",
    "var x blk\nvar w wrap\nxic en cal x g p\ncal w h q",
    "var x blk\nvar w wrap\ncal x g p\ncal w h q",
    "var x blk\nvar w wrap\nxic g ote p\ncal w h q",
    "var w wrap\nxic g ote p\nxic en cal w h q",
    "var x blk\nvar w wrap\nvar y blk\nxic en cal x g p\nxic en cal w h q\ncal y h q",
    "var x blk\nvar y blk\nvar w wrap\nxic en cal x g p\ncal w g q"
  ]

  # What the walk must see happen, and its oracles check, at least once each: every switch
  # and prune, a report kind by a path inside an instance, a refused member kind change, a
  # round trip, and a scan right after a switch where an `ons` whose chain of rungs changed
  # ran, one and two levels down.
  @fb_reach [
    :test,
    :untest,
    :assemble,
    :cancel,
    :refused,
    :round_trip,
    :round_trip_timer,
    :ons_x_changed_ran,
    :ons_inner_changed_ran,
    :ons_x_changed_late,
    :ons_inner_changed_late,
    {:nested, :added},
    {:nested, :dn_drops},
    {:nested, :dn_rises},
    {:nested, :initial_changed},
    {:nested, :ons_blocked},
    {:nested, :preset},
    {:nested, :preset_kept},
    {:nested, :pruned},
    {:nested, :resume_undone},
    {:nested, :resumed},
    # Decision 96: a block's `.pre` its body moves a value into, and the other version not.
    {:nested, :unwritten}
  ]

  # Under which chain of rungs each one-shot last ran, none known yet (below).
  @fb_unknown %{x: :any, inner: :any}

  defp fb_programs do
    for {b, bi} <- Enum.with_index(@fb_blk),
        {wr, wi} <- Enum.with_index(@fb_wrap),
        {pr, pi} <- Enum.with_index(@fb_programs),
        {:ok, blk} =
          Logex.compile("function_block blk\nvar_input go bool\nvar_output p bool\n" <> b,
            name: "blk"
          ),
        {:ok, wrap} =
          Logex.compile(
            "function_block wrap\nvar_input a bool\nvar_output q bool\nvar inner blk\n" <> wr,
            name: "wrap",
            types: [blk]
          ),
        {:ok, program} <- [Logex.compile(@fb_head <> pr, name: "m", types: [blk, wrap])],
        do: {{bi, wi, pi}, program}
  end

  # Its reach holds at this seed and at each of the seeds 1 to 30 in its place. Its rarest
  # atoms, a one-shot two levels down checked on a later scan, a nested `:dn_rises` and a
  # nested `:resume_undone`, came 7 to 18, 6 to 20 and 7 to 32 times a run over those 31,
  # and a nested `:preset_kept` 173 to 302.
  # Drawn as the design pass drew them, 800 walks, two presets, steps mostly past both,
  # and a candidate drawn mostly with the running block's version, a nested `:dn_rises`
  # came one to four times a run, and three seeds of the 30 missed it.
  test "an online edit of a program that holds blocks: each report's writes rebuild the " <>
         "state by path, a switch leaves every member present, a prune leaves no other, a " <>
         "round trip gives every value back, and no one-shot fires on a changed chain" do
    :rand.seed(:exsss, {2026, 10, 2})
    programs = fb_programs()

    for _ <- 1..1600 do
      {key, program} = pick(programs)
      w = %{p: program, s: Runtime.instance(program), e: nil, key: key, c: nil, last: key}
      fb_walk(Map.merge(w, %{round: nil, after: false, wrote: @fb_unknown}), programs, 100)
    end

    assert Process.get(:fb_reach, MapSet.new()) == MapSet.new(@fb_reach)
  end

  defp fb_walk(w, _programs, 0), do: w

  defp fb_walk(w, programs, n),
    do:
      fb_walk(
        fb_op(pick(~w(scan scan scan accept test untest assemble cancel restart)a), w, programs),
        programs,
        n - 1
      )

  defp fb_running(%{e: nil, p: p}), do: p
  defp fb_running(%{e: edit}), do: Edit.running(edit)

  defp fb_key(%{e: nil, key: key}), do: key
  defp fb_key(%{e: edit, key: key, c: c}), do: fb_key(Edit.stage(edit), key, c)
  defp fb_key(:testing, _key, c), do: c
  defp fb_key(_stage, key, _c), do: key

  defp fb_op(:scan, w, _programs) do
    program = fb_running(w)

    inputs =
      for {name, %Tag{section: :var_input}} <- program.tags,
          :rand.uniform(3) == 1,
          into: %{},
          do: {name, pick([0, 1])}

    # Inputs change one time in three and time moves in steps of up to 60 ms, often short,
    # so a timer inside a block is done, or timing between two presets, when an edit moves
    # its `.pre`.
    {_outputs, later} =
      Runtime.scan(
        program,
        Runtime.put_inputs(program, w.s, inputs),
        pick([0, 10, 10, 20, 30, 60])
      )

    wrote = fb_pulses!(w, fb_key(w), later)
    %{w | s: later, round: nil, after: false, last: fb_key(w), wrote: wrote}
  end

  defp fb_op(:restart, w, _programs) do
    s = Runtime.restart(fb_running(w), w.s, pick([:cold, :warm]))
    %{w | s: s, round: nil, wrote: @fb_unknown}
  end

  # A candidate is, a third of the time each, any program, one with the running block's
  # version, or the running one with only its block's version drawn again.
  defp fb_op(:accept, %{e: nil, key: {b, wr, pr}} = w, programs) do
    same_block = for {{^b, _, _}, _} = entry <- programs, do: entry
    same_rest = for {{_, ^wr, ^pr}, _} = entry <- programs, do: entry
    {key, candidate} = pick(pick([programs, same_block, same_rest]))
    fb_accepted(Edit.accept(w.p, candidate, w.s), key, w)
  end

  defp fb_op(:test, w, _programs) when w.e != nil do
    fb_switch(Edit.stage(w.e) in [:accepted, :untested], :test, w)
  end

  defp fb_op(:untest, w, _programs) when w.e != nil do
    fb_switch(Edit.stage(w.e) == :testing, :untest, w)
  end

  defp fb_op(:assemble, w, _programs) when w.e != nil,
    do: fb_prune(Edit.stage(w.e) == :testing, :assemble, w)

  defp fb_op(:cancel, w, _programs) when w.e != nil,
    do: fb_prune(Edit.stage(w.e) in [:accepted, :untested], :cancel, w)

  defp fb_op(_op, w, _programs), do: w

  defp fb_accepted({:ok, edit, _forecast}, key, w), do: %{w | e: edit, c: key, round: nil}

  defp fb_accepted({:error, diagnostics}, _key, w) do
    assert Enum.all?(diagnostics, &match?(%Diagnostic{stage: :edit}, &1))
    fb_reach(:refused)
    w
  end

  defp fb_switch(false, _step, w), do: w

  defp fb_switch(true, step, w) do
    stage = Edit.stage(w.e)
    {edit, later, report} = apply(Edit, step, [w.e, w.s])
    fb_rebuilt!(step, w.s, later, report)
    assert Enum.sort(names(report, :ons_blocked)) == Enum.sort(later.ons_blocked)
    started = Program.initial_env(Edit.running(edit))
    assert fb_missing(fb_leaves(started), later.env) == []
    fb_round!(step, stage, w.round, later, report)
    round = fb_round(step, w.s, report)
    %{w | e: edit, s: later, round: round, after: true}
  end

  defp fb_prune(false, _step, w), do: w

  defp fb_prune(true, step, w) do
    {kept, later, report} = apply(Edit, step, [w.e, w.s])
    fb_rebuilt!(step, w.s, later, report)
    assert fb_missing(fb_leaves(later.env), Program.initial_env(kept)) == []
    key = fb_kept(step, w)
    %{w | e: nil, p: kept, s: later, key: key, round: nil}
  end

  defp fb_kept(:assemble, w), do: w.c
  defp fb_kept(:cancel, w), do: w.key

  # The writes a report lists, applied by path to the state before its step.
  defp fb_rebuilt!(step, before, later, report) do
    fb_reach(step)
    for {kind, name, _} <- report, String.contains?(name, "."), do: fb_reach({:nested, kind})
    assert Enum.reduce(report, before.env, &fb_write/2) == later.env
  end

  defp fb_path(name), do: String.split(name, ".")

  defp fb_write({kind, name, value}, env) when kind in [:added, :input],
    do: put_in(env, Enum.map(fb_path(name), &Access.key(&1, %{})), value)

  defp fb_write({:preset, name, {_from, to}}, env), do: put_in(env, fb_path(name) ++ ["pre"], to)

  defp fb_write({:resumed, name, gap}, env),
    do: update_in(env, fb_path(name) ++ ["last"], &(&1 + gap))

  defp fb_write({:resume_undone, name, gap}, env),
    do: update_in(env, fb_path(name) ++ ["last"], &(&1 - gap))

  defp fb_write({:pruned, name, _value}, env) do
    {parent, [leaf]} = Enum.split(fb_path(name), -1)
    fb_drop(parent, leaf, env)
  end

  defp fb_write(_fact, env), do: env

  defp fb_drop([], leaf, env), do: Map.delete(env, leaf)
  defp fb_drop(parent, leaf, env), do: update_in(env, parent, &Map.delete(&1, leaf))

  defp fb_leaves(map, prefix \\ []),
    do:
      Enum.flat_map(map, fn
        {key, %{} = inner} -> fb_leaves(inner, prefix ++ [key])
        {key, value} -> [{prefix ++ [key], value}]
      end)

  defp fb_missing(leaves, env), do: for({path, _} <- leaves, get_in(env, path) == nil, do: path)

  # A test then an untest with no scan between leaves every value as it was, but for what
  # either switch started, found from the reports' starts alone: a timer included.
  defp fb_round(:test, before, report), do: {before, report}
  defp fb_round(:untest, _before, _report), do: nil

  defp fb_round!(:untest, :testing, {before, tested}, later, untested) do
    started =
      for {kind, name, _} <- tested ++ untested, kind in [:added, :input], do: fb_path(name)

    changed =
      for {path, value} <- fb_leaves(before.env),
          not Enum.any?(started, &List.starts_with?(path, &1)),
          get_in(later.env, path) != value,
          do: {path, value}

    assert changed == []
    fb_reach(:round_trip)

    timer? = Enum.any?(fb_leaves(before.env), fn {path, _} -> List.last(path) == "last" end)
    fb_reach(:round_trip_timer, timer?)
  end

  defp fb_round!(_step, _stage, _round, _later, _report), do: :ok

  # Decision 21's oracle, from the programs' text alone: a one-shot of `blk` that runs
  # under a chain of rungs, from the program's `cal` down to the body's `ons` rung, other
  # than the one it last ran under passes no power; and `blk`'s output, where only that
  # rung writes it, is then 0. The chain is each rung's text: the `ons` rung of each
  # version, or none. Under which chain each one-shot last ran is known from the walk
  # alone: none after a start or a restart, whose first run fires (PLAN M2-5, `first` is
  # the program's), and unknown where a `wrap` runs its `blk` under a one-shot of its own.
  # It fails where a block is used up by a scan whose `cal` was false (a pulse after it).
  @fb_ons_text %{
    0 => "xic go ons e ote p",
    1 => "xio go ons e ote p",
    2 => "xic go ons e ote p",
    6 => "xic go ons e ote p",
    7 => "xic go ons e ote p",
    8 => "xic go ons e ote p"
  }

  # The versions whose output only the `ons` rung writes.
  @fb_observable [0, 1, 2, 6, 7]

  defp fb_pulses!(%{s: %Instance{first: true}, wrote: wrote}, {_b, wr, pr} = key, later),
    do: %{
      x: fb_ran(fb_x_ran(pr, later.env), fb_x_chain(key), wrote.x),
      inner: fb_ran(fb_inner_ran(wr, pr, later.env), fb_inner_chain(key), wrote.inner)
    }

  defp fb_pulses!(%{wrote: wrote, after: switched}, {b, wr, pr} = key, later) do
    body = b in @fb_observable
    x_ran = fb_x_ran(pr, later.env)
    x_chain = fb_x_chain(key)
    late = fb_late(switched, :ons_x_changed_late)

    fb_pulse!(
      [:ons_x_changed_ran | late],
      body and x_ran == true,
      wrote.x not in [:any, x_chain],
      later.env["x"]
    )

    inner_ran = fb_inner_ran(wr, pr, later.env)
    inner_chain = fb_inner_chain(key)
    late = fb_late(switched, :ons_inner_changed_late)

    fb_pulse!(
      [:ons_inner_changed_ran | late],
      body and inner_ran == true,
      wrote.inner not in [:any, inner_chain],
      later.env["w"]["inner"]
    )

    %{x: fb_ran(x_ran, x_chain, wrote.x), inner: fb_ran(inner_ran, inner_chain, wrote.inner)}
  end

  # A pulse checked on a later scan than the one right after a switch, its `cal` false on
  # those between.
  defp fb_late(true, _atom), do: []
  defp fb_late(false, atom), do: [atom]

  # Whether each instance's body ran: true, false, or :unknown where it ran under a
  # one-shot of `wrap`'s own.
  defp fb_x_ran(pr, env), do: pr == 2 or (pr in [0, 1, 5, 6] and env["en"] == 1)

  defp fb_inner_ran(wr, pr, env) when wr in [0, 1],
    do: fb_wrap_ran(pr, env) and (wr == 0 or env["w"]["a"] == 1)

  defp fb_inner_ran(2, pr, env), do: fb_wrap_ran(pr, env) and :unknown
  defp fb_inner_ran(_wr, _pr, _env), do: false

  defp fb_ran(true, chain, _wrote), do: chain
  defp fb_ran(false, _chain, wrote), do: wrote
  defp fb_ran(:unknown, _chain, _wrote), do: :any

  defp fb_wrap_ran(pr, _env) when pr in [1, 2, 3, 6], do: true
  defp fb_wrap_ran(pr, env) when pr in [4, 5], do: env["en"] == 1
  defp fb_wrap_ran(_pr, _env), do: false

  defp fb_pulse!(atoms, ran, true, %{"p" => p}) when ran in [true] do
    assert p == 0
    Enum.each(atoms, &fb_reach/1)
  end

  defp fb_pulse!(_atom, _ran, _changed, _instance), do: :ok

  defp fb_x_chain({b, _wr, pr}),
    do: {Enum.at(~w(xen xen bare none xnone xen xen), pr), Map.get(@fb_ons_text, b)}

  defp fb_inner_chain({b, wr, pr}),
    do: {Enum.at(~w(none h h h en en g), pr), Enum.at(@fb_wrap, wr), Map.get(@fb_ons_text, b)}

  defp fb_reach(atom), do: reached(:fb_reach, atom)

  defp fb_reach(atom, true), do: fb_reach(atom)
  defp fb_reach(_atom, false), do: :ok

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

  defp ct_spec_kept(:assemble, w), do: w.c
  defp ct_spec_kept(_cancel, w), do: w.spec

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

  # The scan, restated: every counter as IEC's body leaves it, run rung by rung over the
  # input image, from the state before the scan. A side runs exactly where it has run under
  # its rung's text with no switch since; one a switch came before counts no edge, unless
  # it last ran under the same text, in which case it may count it, the edit's block list
  # being the implementation's and no part of this oracle.
  defp ct_sides(:test, w), do: {w.spec, w.c}
  defp ct_sides(_untest, w), do: {w.c, w.spec}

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

  defp ct_round_of(:test, env), do: env
  defp ct_round_of(_untest, _env), do: nil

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

  defp ct_memory(:up), do: "cu"
  defp ct_memory(:down), do: "cd"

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

  defp ct_allowed(true, _clean?, _same?), do: [false]
  defp ct_allowed(false, true, _same?), do: [true]
  defp ct_allowed(false, false, true), do: [false, true]
  defp ct_allowed(false, false, false), do: [false]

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

  # ---- M3-3: arithmetic, against IEC's rules restated as Elixir --------------------------

  # What the arithmetic walk must be seen to do, at least once each.
  @ar_reach [
              :above,
              :below,
              :far_past,
              :div_by_zero,
              :mod_by_zero,
              :min_by_minus_one,
              :neg_min,
              :abs_min,
              :mod_negative,
              :cut,
              :de_energised,
              :block_fault,
              :block_frozen,
              :event_fault,
              :edit_kept,
              :restarted,
              :negative_literal,
              :widened
            ] ++ for(type <- @width_types, do: {:wrapped, type})

  # Since M5-4 every tag of a program is of a width drawn from `@widths`, each width's
  # range from IEC's footnotes, restated above and never read from Logex.Declarations, and
  # an instruction's sources only of a width Figure 11 widens into its destination's, the
  # type it computes in (decision 147): the oracle wraps there (decision 146).

  # Values near a width's limits and near 0, which a source, a literal or an input takes:
  # the limits, one inside each, small values of each sign, and 2^(N/2), whose square passes
  # the top.
  defp ar_pool(type) do
    first..last//1 = width_range(type)
    {_kind, n} = Map.fetch!(@widths, type)
    root = Integer.pow(2, div(n, 2))

    Enum.filter(
      [0, 0, 1, -1, 2, -2, 3, -3, 7, -7, root, -root, last, first, last - 1, first + 1],
      &(&1 in first..last//1)
    )
  end

  @ar_ops [:add, :sub, :mul, :div, :mod, :neg, :abs]

  # Since M5-4 every tag is of a width drawn from the eight, and the reach adds a source
  # widened and a wrap in each width: at 150 specs it holds at this seed and, in its
  # place, at each of {n, 10, 333}, n from 1 to 30, the rarest atom a width's minimum
  # divided by -1, which a dividend and a divisor drawn for it make likely.
  test "arithmetic runs as IEC's rules restated at every width: every scan's results, " <>
         "power out and faults agree with an oracle that knows nothing of logex, alone, in a " <>
         "block, in a resource and across an edit" do
    :rand.seed(:exsss, {2026, 10, 333})

    for _ <- 1..150 do
      spec = ar_spec()
      program = ar_program(spec)
      ar_lone(spec, program, 24)
      ar_resource(spec, program, 8)
    end

    assert Process.get(:ar_reach, MapSet.new()) == MapSet.new(@ar_reach)
  end

  defp ar_reached(name), do: reached(:ar_reach, name)

  # The types a spec's tags take: the block's one width, if it has a block, and each
  # program tag's; `x0` and `x1`, which its `cal` gives the block's var_inputs, of a width
  # that widens into the block's (decision 159), and `yb`, which it fills, the block's.
  defp ar_types do
    block = pick(@width_types)
    into = Enum.filter(@width_types, &(&1 == block or block in Map.fetch!(@figure_11, &1)))

    Map.new(~w(x2 x3 v0 v1 v2 y0 y1), &{&1, pick(@width_types)})
    |> Map.merge(%{"x0" => pick(into), "x1" => pick(into), "yb" => block, "block" => block})
  end

  # A program's rungs over four inputs, three vars and two outputs, each rung an optional
  # contact on `g`, one to three arithmetic instructions and an optional coil, and now and
  # then a block `c1` of the same kind, run by a `cal` on `gb`. Each var starts at a value
  # drawn near a limit of its type.
  defp ar_spec(types \\ ar_types(), inits \\ nil, block \\ :draw) do
    inits = inits || for(i <- 0..2, do: pick(ar_pool(types["v#{i}"])))
    block_types = Map.new(~w(a b w r), &{&1, types["block"]})

    %{
      types: types,
      inits: inits,
      rungs:
        for(
          _ <- 1..Enum.random(2..6),
          do:
            ar_rung(
              types,
              ~w(x0 x1 x2 x3 v0 v1 v2 y0 y1),
              ~w(v0 v1 v2 y0 y1),
              ~w(ok0 ok1 ok2),
              "g"
            )
        ),
      block: ar_block(block, block_types)
    }
  end

  defp ar_block(:draw, types) do
    if(:rand.uniform(3) == 1,
      do: nil,
      else: %{
        init: pick(ar_pool(types["w"])),
        rungs:
          for(_ <- 1..Enum.random(1..3), do: ar_rung(types, ~w(a b w r), ~w(w r), ~w(ok), "go"))
      }
    )
  end

  defp ar_block(block, _types), do: block

  defp ar_rung(types, sources, destinations, coils, contact) do
    {pick([nil, nil, {:xic, contact}, {:xio, contact}]),
     for(
       _ <- 1..Enum.random(1..3),
       do: ar_instruction(pick(@ar_ops), types, sources, pick(destinations))
     ), pick([nil | coils])}
  end

  # The sources an instruction into `destination` may read: the tags of a width Figure 11
  # widens into its type, its own among them; and a `neg` into an unsigned destination,
  # which is refused (decision 145), is an `abs` instead.
  defp ar_instruction(op, types, sources, destination) do
    into = types[destination]
    widening = Enum.filter(sources, &(types[&1] == into or into in @figure_11[types[&1]]))
    ar_instruction_of(ar_op(op, Map.fetch!(@widths, into)), {into, widening}, destination)
  end

  defp ar_op(:neg, {:unsigned, _}), do: :abs
  defp ar_op(op, _width), do: op

  defp ar_instruction_of(op, sources, destination) when op in [:neg, :abs],
    do: {op, [ar_source(sources)], destination}

  defp ar_instruction_of(op, sources, destination) when op in [:div, :mod],
    do: {op, [ar_dividend(op, sources), ar_divisor(sources)], destination}

  defp ar_instruction_of(op, sources, destination),
    do: {op, [ar_source(sources), ar_source(sources)], destination}

  defp ar_source({into, tags}),
    do: if(:rand.uniform(3) == 1, do: {:lit, pick(ar_pool(into))}, else: {:tag, pick(tags)})

  # Since M5-4 one dividend of a `div` in four is its type's least value, and one divisor
  # in four into a signed type is -1, so that the minimum of each width is divided by -1
  # often enough for the reach, eight widths sharing what one dint had.
  defp ar_dividend(:div, {into, _tags} = sources),
    do: ar_dividend(pick([:drawn, :drawn, :drawn, :least]), width_range(into), sources)

  defp ar_dividend(_mod, sources), do: ar_source(sources)

  defp ar_dividend(:least, first.._last//1, _sources), do: {:lit, first}
  defp ar_dividend(_drawn, _range, sources), do: ar_source(sources)

  # A literal zero divisor is refused when the program compiles (decision 78): a divisor is
  # a tag, which may be 0, or a literal that is not.
  defp ar_divisor({into, _tags} = sources),
    do: ar_divisor(pick([:drawn, :drawn, :drawn, :minus_one]), Map.fetch!(@widths, into), sources)

  defp ar_divisor(:minus_one, {:signed, _n}, _sources), do: {:lit, -1}

  defp ar_divisor(_drawn, _width, {into, _tags} = sources) do
    case ar_source(sources) do
      {:lit, 0} -> {:lit, pick(Enum.reject(ar_pool(into), &(&1 == 0)))}
      source -> source
    end
  end

  defp ar_block_source(spec),
    do:
      Enum.join(
        [
          "function_block calc",
          "var_input a #{spec.types["block"]}",
          "var_input b #{spec.types["block"]}",
          "var_input go bool",
          "var_output r #{spec.types["block"]}",
          "var_output ok bool",
          "var w #{spec.types["block"]} #{spec.block.init}"
        ] ++ Enum.map(spec.block.rungs, &ar_text/1),
        "\n"
      )

  defp ar_declarations(spec),
    do:
      ["var_input g bool", "var_input gb bool"] ++
        for(x <- ~w(x0 x1 x2 x3), do: "var_input #{x} #{spec.types[x]}") ++
        for(
          {init, i} <- Enum.with_index(spec.inits),
          do: "var v#{i} #{spec.types["v#{i}"]} #{init}"
        ) ++
        for(y <- ~w(y0 y1 yb), do: "var_output #{y} #{spec.types[y]}") ++
        for(ok <- ~w(ok0 ok1 ok2 okb), do: "var_output #{ok} bool") ++
        if(spec.block, do: ["var c1 calc"], else: [])

  defp ar_source_text(spec),
    do:
      Enum.join(
        ar_declarations(spec) ++ Enum.map(spec.rungs, &ar_text/1) ++ ar_cal_text(spec.block),
        "\n"
      )

  defp ar_cal_text(nil), do: []
  defp ar_cal_text(_block), do: ["xic gb cal c1 x0 x1 g yb okb"]

  defp ar_text({contact, instructions, coil}) do
    Enum.join(
      ar_contact_text(contact) ++
        Enum.map(instructions, fn {op, sources, destination} ->
          Enum.join(["#{op}" | Enum.map(sources, &ar_operand_text/1)] ++ [destination], " ")
        end) ++ if(coil, do: ["ote #{coil}"], else: []),
      " "
    )
  end

  defp ar_contact_text(nil), do: []
  defp ar_contact_text({c, tag}), do: ["#{c} #{tag}"]

  defp ar_operand_text({:lit, n}), do: "#{n}"
  defp ar_operand_text({:tag, tag}), do: tag

  defp ar_program(spec) do
    types =
      case spec.block do
        nil ->
          []

        _block ->
          {:ok, calc} = Logex.compile(ar_block_source(spec), name: "calc")
          [calc]
      end

    {:ok, program} = Logex.compile(ar_source_text(spec), name: "ar", types: types)
    program
  end

  # ---- the oracle: IEC's rules, restated, over plain maps ------------------------------

  # The program's first rung's line, after its declarations, and the block's.
  defp ar_first_line(spec), do: length(ar_declarations(spec)) + 1
  defp ar_block_first_line, do: 8

  defp ar_initial(spec) do
    base =
      Map.new(~w(g gb x0 x1 x2 x3 y0 y1 yb ok0 ok1 ok2 okb), &{&1, 0})
      |> Map.merge(Map.new(Enum.with_index(spec.inits), fn {v, i} -> {"v#{i}", v} end))

    case spec.block do
      nil ->
        base

      block ->
        Map.put(base, "c1", %{
          "a" => 0,
          "b" => 0,
          "go" => 0,
          "r" => 0,
          "ok" => 0,
          "w" => block.init
        })
    end
  end

  # One scan: the program's rungs, then the `cal`, each fault `{op, line, path}`, in order.
  defp ar_scan(spec, env) do
    {env, faults} = ar_routine(spec, spec.rungs, env, {ar_first_line(spec), nil})
    {env, more} = ar_cal(spec, env)
    {env, faults ++ more}
  end

  # A routine's tags' types: the program's, or in the block, its one width for each of
  # `a b w r`.
  defp ar_types_in(spec, nil), do: spec.types
  defp ar_types_in(spec, "c1"), do: Map.new(~w(a b w r), &{&1, spec.types["block"]})

  defp ar_routine(spec, rungs, env, {first, path}) do
    types = ar_types_in(spec, path)

    {env, faults, _line} =
      Enum.reduce(rungs, {env, [], first}, fn rung, {env, faults, line} ->
        {env, more} = ar_rung_run(rung, env, {line, path, types})
        {env, faults ++ more, line + 1}
      end)

    {env, faults}
  end

  defp ar_rung_run({contact, instructions, coil}, env, at) do
    power = ar_contact(contact, env)
    reached_when(not power, :ar_reach, :de_energised)

    {powered, env, faults} =
      Enum.reduce(instructions, {power, env, []}, fn instruction, {now, env, faults} ->
        # A rung's power that an earlier instruction on it took away.
        reached_when(power and not now, :ar_reach, :cut)
        ar_instruction_run(instruction, now, env, at, faults)
      end)

    env = coil_written(coil, env, powered)
    {env, Enum.reverse(faults)}
  end

  defp ar_contact(nil, _env), do: true
  defp ar_contact({:xic, tag}, env), do: env[tag] == 1
  defp ar_contact({:xio, tag}, env), do: env[tag] != 1

  # De-energised, nothing; after an instruction that passed no power, so too.
  defp ar_instruction_run(_instruction, false, env, _at, faults) do
    {false, env, faults}
  end

  defp ar_instruction_run({op, sources, destination}, true, env, {line, path, types}, faults) do
    values = Enum.map(sources, &ar_value(&1, env))
    into = types[destination]
    first..last//1 = width_range(into)

    reached_when(
      Enum.any?(sources, &match?({:lit, n} when n < 0, &1)),
      :ar_reach,
      :negative_literal
    )

    reached_when(
      Enum.any?(sources, &match?({:tag, tag} when :erlang.map_get(tag, types) != into, &1)),
      :ar_reach,
      :widened
    )

    ar_notes(op, values, first)

    ar_computed(
      ar_exact(op, values),
      {op, destination, into, first..last//1},
      env,
      {line, path, faults}
    )
  end

  defp ar_computed(:zero_divisor, {op, destination, _into, _range}, env, {line, path, faults}) do
    ar_reached(ar_by_zero(op))
    reached_when(path != nil, :ar_reach, :block_fault)
    {false, Map.put(env, destination, 0), [{op, line, path} | faults]}
  end

  defp ar_computed(
         {:ok, exact},
         {_op, destination, into, _first..last//1},
         env,
         {_line, _path, faults}
       )
       when exact > last do
    ar_reached(:above)
    ar_reached({:wrapped, into})
    {false, Map.put(env, destination, ar_wrapped(into, exact)), faults}
  end

  defp ar_computed(
         {:ok, exact},
         {_op, destination, into, first.._last//1},
         env,
         {_line, _path, faults}
       )
       when exact < first do
    ar_reached(:below)
    ar_reached({:wrapped, into})
    {false, Map.put(env, destination, ar_wrapped(into, exact)), faults}
  end

  defp ar_computed({:ok, exact}, {_op, destination, _into, _range}, env, {_line, _path, faults}),
    do: {true, Map.put(env, destination, exact), faults}

  defp ar_by_zero(:div), do: :div_by_zero
  defp ar_by_zero(_mod), do: :mod_by_zero

  # Decision 146, restated: a result outside its destination's width keeps its remainder by
  # 2^N, taken back into the width's range, so that the stored value is the one of the
  # width's 2^N that the exact one is congruent to; one far past a limit, more than 2^N
  # out, is noted as well.
  defp ar_wrapped(type, exact) do
    {_kind, n} = Map.fetch!(@widths, type)
    span = Integer.pow(2, n)
    reached_when(abs(exact) >= span, :ar_reach, :far_past)
    ar_into(rem(exact, span), width_range(type), span)
  end

  defp ar_into(r, _first..last//1, span) when r > last, do: r - span
  defp ar_into(r, first.._last//1, span) when r < first, do: r + span
  defp ar_into(r, _range, _span), do: r

  defp ar_value({:lit, n}, _env), do: n
  defp ar_value({:tag, tag}, env), do: Map.fetch!(env, tag)

  # The signed destination's minimum, divided by -1, negated or made absolute: the one
  # value of each that leaves its width.
  defp ar_notes(:div, [min, -1], min), do: ar_reached(:min_by_minus_one)
  defp ar_notes(:neg, [min], min) when min < 0, do: ar_reached(:neg_min)
  defp ar_notes(:abs, [min], min) when min < 0, do: ar_reached(:abs_min)

  defp ar_notes(:mod, [a, b], _first) when a < 0 and b != 0 and rem(a, b) != 0,
    do: ar_reached(:mod_negative)

  defp ar_notes(_op, _values, _first), do: :ok

  # The exact result, on Elixir's integers: IEC's DIV truncates toward zero, restated from
  # the magnitudes alone, and MOD is IN1 - (IN1/IN2)*IN2 from it (Ed 3 Table 29 notes d, e).
  defp ar_exact(:add, [a, b]), do: {:ok, a + b}
  defp ar_exact(:sub, [a, b]), do: {:ok, a - b}
  defp ar_exact(:mul, [a, b]), do: {:ok, a * b}
  defp ar_exact(op, [_a, 0]) when op in [:div, :mod], do: :zero_divisor
  defp ar_exact(:div, [a, b]), do: {:ok, ar_truncated(a, b)}
  defp ar_exact(:mod, [a, b]), do: {:ok, a - ar_truncated(a, b) * b}
  defp ar_exact(:neg, [a]), do: {:ok, 0 - a}
  defp ar_exact(:abs, [a]) when a < 0, do: {:ok, 0 - a}
  defp ar_exact(:abs, [a]), do: {:ok, a}

  defp ar_truncated(a, b) do
    magnitude = Integer.floor_div(abs(a), abs(b))
    ar_signed(a < 0 != b < 0, magnitude)
  end

  defp ar_signed(true, magnitude), do: -magnitude
  defp ar_signed(false, magnitude), do: magnitude

  # The `cal` on `gb`: the block's inputs copied in, its body over its own map, its outputs
  # copied out; on a false `gb`, nothing at all (decision 12).
  defp ar_cal(%{block: nil}, env), do: {env, []}

  defp ar_cal(spec, env), do: ar_called(env["gb"] == 1, spec, env)

  defp ar_called(true, spec, env) do
    c1 = Map.merge(env["c1"], %{"a" => env["x0"], "b" => env["x1"], "go" => env["g"]})
    {c1, faults} = ar_routine(spec, spec.block.rungs, c1, {ar_block_first_line(), "c1"})
    {Map.merge(env, %{"c1" => c1, "yb" => c1["r"], "okb" => c1["ok"]}), faults}
  end

  defp ar_called(false, _spec, env) do
    ar_reached(:block_frozen)
    {env, []}
  end

  defp ar_inputs(spec) do
    Map.merge(
      %{"g" => pick([1, 1, 1, 0]), "gb" => pick([1, 1, 0])},
      Map.new(~w(x0 x1 x2 x3), &{&1, pick(ar_pool(spec.types[&1]))})
    )
  end

  defp ar_fault({op, line, path}, file),
    do: %Logex.Fault{
      severity: :minor,
      kind: :divide_by_zero,
      instruction: op,
      path: path,
      file: file,
      line: line
    }

  defp ar_outputs(env), do: Map.take(env, ~w(y0 y1 yb ok0 ok1 ok2 okb))

  # Every value a state holds is its tag's type's, or a bool's, at any depth.
  defp ar_fitting?(spec, env),
    do: Enum.all?(env, fn {k, v} -> ar_fits?(ar_types_in(spec, nil)[k], v, spec) end)

  defp ar_fits?(nil, %{} = c1, spec),
    do: Enum.all?(c1, fn {k, v} -> ar_fits?(ar_types_in(spec, "c1")[k], v, spec) end)

  defp ar_fits?(nil, v, _spec), do: v in [0, 1]
  defp ar_fits?(type, v, _spec), do: is_integer(v) and v in width_range(type)

  # ---- the walks ------------------------------------------------------------------------

  # A lone instance: every scan's outputs, state and faults the oracle's; halfway, an online
  # edit to another program of the same tags, whose every kept value stays as it was.
  defp ar_lone(spec, program, scans) do
    assert %Instance{faults: []} = Runtime.instance(program)

    {spec, program, state, model} =
      Enum.reduce(1..scans, {spec, program, Runtime.instance(program), ar_initial(spec)}, fn
        n, {spec, program, state, model} ->
          {state, model} = ar_maybe_restart(n == div(scans, 3), spec, program, state, model)

          {spec, program, state, model} =
            ar_maybe_edit(n == div(scans, 2), spec, program, state, model)

          inputs = ar_inputs(spec)
          {model, faults} = ar_scan(spec, Map.merge(model, inputs))

          {outputs, state} =
            Runtime.call(program, state, inputs, %Scan{now: state.now + 10, first: state.first})

          assert outputs == ar_outputs(model), ar_source_text(spec)
          assert state.env == model, ar_source_text(spec)
          assert state.faults == Enum.map(faults, &ar_fault(&1, nil)), ar_source_text(spec)
          assert ar_fitting?(spec, state.env)
          {spec, program, state, model}
      end)

    {spec, program, state, model}
  end

  # A restart, cold or warm, is no scan: it keeps the last scan's faults, and starts every
  # tag again but the var_inputs, which keep the host's values.
  defp ar_maybe_restart(false, _spec, _program, state, model), do: {state, model}

  defp ar_maybe_restart(true, spec, program, state, model) do
    restarted = Runtime.restart(program, state, pick([:cold, :warm]))
    model = Map.merge(ar_initial(spec), Map.take(model, ~w(g gb x0 x1 x2 x3)))
    assert restarted.faults == state.faults
    assert restarted.env == model
    ar_reached(:restarted)
    {restarted, model}
  end

  defp ar_maybe_edit(false, spec, program, state, model), do: {spec, program, state, model}

  defp ar_maybe_edit(true, spec, program, state, model) do
    candidate_spec = ar_spec(spec.types, spec.inits, spec.block)
    candidate = ar_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, switched, _report} = Edit.test(edit, state)
    {_program, switched, _report} = Edit.assemble(edit, switched)

    # Arithmetic keeps no state of its own: what it wrote is each tag's, kept by name, and
    # the last scan's faults stay until the next scan.
    assert switched.env == state.env
    assert switched.faults == state.faults
    ar_reached(:edit_kept)
    {candidate_spec, candidate, switched, model}
  end

  # A resource of two instances of the program, one on a task and one with none, their
  # inputs connected to input points: each cycle's events, `{:ran, ...}` and then each
  # fault's `{:fault, ...}`, the oracle's, and each instance's state too.
  defp ar_resource(spec, program, cycles) do
    inputs = ~w(g gb x0 x1 x2 x3)

    config =
      Logex.Configuration.new!(
        name: "plant",
        programs: [program],
        tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
        globals:
          for(
            {name, i} <- Enum.with_index(inputs),
            do: %Logex.Configuration.Global{
              name: name,
              type: Map.get(spec.types, name, :bool),
              at: "panel.i.#{i}"
            }
          ),
        instances: [
          %Logex.Configuration.Instance{name: "m1", type: "ar", task: "fast"},
          %Logex.Configuration.Instance{name: "m2", type: "ar"}
        ],
        connections:
          for(
            instance <- ~w(m1 m2),
            input <- inputs,
            do: %Logex.Configuration.Connection{instance: instance, member: input, to: input}
          )
      )

    Enum.reduce(1..cycles, {Runtime.start(config), ar_initial(spec), ar_initial(spec), 0}, fn
      _, {rt, m1, m2, now} ->
        sample = ar_inputs(spec)
        {m1, f1} = ar_scan(spec, Map.merge(m1, sample))
        {m2, f2} = ar_scan(spec, Map.merge(m2, sample))
        {rt, _outputs, events} = Runtime.cycle(rt, cycle_elapsed(now), sample)
        now = cycle_now(now)
        at = now - 10

        assert events ==
                 [{:ran, "fast", "m1", at}] ++
                   Enum.map(f1, &{:fault, "fast", "m1", ar_fault(&1, nil)}) ++
                   [{:ran, :none, "m2", at}] ++
                   Enum.map(f2, &{:fault, :none, "m2", ar_fault(&1, nil)})

        reached_when(f1 != [], :ar_reach, :event_fault)
        %Runtime{instances: %{"m1" => s1, "m2" => s2}} = rt
        assert {s1.env, s1.faults, s2.env, s2.faults} == {m1, [], m2, []}
        assert ar_fitting?(spec, s1.env) and ar_fitting?(spec, s2.env)
        {rt, m1, m2, now}
    end)
  end

  # ---- M5-10: the reals, against IEEE 754 and IEC's rules restated ---------------------

  # What the real walk must be seen to do, at least once each.
  @re_reach [
    :single_rounded,
    :saturated_real,
    :saturated_lreal,
    :flushed_real,
    :flushed_lreal,
    :negative_zero,
    :div_by_zero,
    :negative_sqrt,
    :widened_int,
    :rounded_tie,
    :conversion_wrapped,
    :truncation_wrapped,
    :narrowed,
    :de_energised,
    :restarted,
    :edit_kept,
    :event_fault
  ]

  # A single's largest finite value and its smallest normal one, a double's, and the least
  # magnitude a single rounds to infinity from, 2^128 - 2^103, half a step past its
  # largest: IEEE 754's binary32 and binary64, restated, never read from Logex.Real.
  @re_single_max 3.4028234663852886e38
  @re_single_min 1.1754943508222875e-38
  @re_single_past 3.4028235677973366e38
  @re_double_max 1.7976931348623157e308
  @re_double_min 2.2250738585072014e-308

  # The tags: two real inputs and two integer ones, two vars, two real outputs, two integer
  # outputs and two coils. A real is held to a single, an lreal to a double.
  @re_types %{
    "x0" => :real,
    "x1" => :lreal,
    "i0" => :int,
    "d0" => :dint,
    "v0" => :real,
    "v1" => :lreal,
    "y0" => :real,
    "y1" => :lreal,
    "k0" => :int,
    "k1" => :dint
  }

  @re_inputs ~w(g x0 x1 i0 d0)

  # Values near each type's limits, at 0, at ties, at subnormals and past an integer's
  # range, which an input and a var take.
  @re_pool %{
    real: [
      0.0,
      1.0,
      -1.0,
      0.1,
      2.5,
      -2.5,
      0.5,
      -1.5,
      32767.5,
      40000.7,
      -32768.4,
      1.0e20,
      -1.0e20,
      1.0e-20,
      3.0e38,
      -3.0e38,
      @re_single_max,
      1.2e-38,
      16_777_217.0
    ],
    lreal: [
      0.0,
      1.0,
      -0.5,
      0.1,
      2.5,
      3.5,
      2_147_483_648.5,
      -2_147_483_649.5,
      1.0e300,
      -1.0e300,
      @re_double_max,
      2.3e-308,
      1.0e-160,
      3.5e38,
      -3.5e38,
      1.0e-40
    ],
    int: [0, 1, -1, 7, -4, 32_767, -32_768],
    dint: [0, -7, 9, 2_147_483_647, -2_147_483_648, 16_777_217]
  }

  # Literals by the real type they are written for: each of its type's range, a real one
  # spelled by Float.to_string/1, which the lexer reads back as written.
  @re_literals %{
    real: [0.0, 1.5, -2.5, 0.1, 3.0e38, 1.0e-30, 16_777_216, 7, -3, 0.5, 1.2e-38],
    lreal: [0.0, 0.1, 1.0e308, -1.0e308, 1.0e-300, 2.5, 7, -3, 9_007_199_254_740_992]
  }

  @re_ops [:add, :sub, :mul, :div, :neg, :abs, :sqrt, :conv, :conv]

  # Each conversion and truncation the walk draws, its source tag and its destination.
  @re_conversions [
    {:real_to_int, "v0", "k0"},
    {:real_to_dint, "x0", "k1"},
    {:lreal_to_int, "x1", "k0"},
    {:lreal_to_dint, "v1", "k1"},
    {:real_trunc_int, "x0", "k0"},
    {:lreal_trunc_dint, "x1", "k1"},
    {:real_to_lreal, "x0", "y1"},
    {:lreal_to_real, "x1", "y0"},
    {:lreal_to_real, "v1", "v0"}
  ]

  test "real arithmetic and conversions run as IEEE 754 and IEC's rules restated: every " <>
         "scan's results, power out and faults agree with an oracle that knows nothing of " <>
         "logex, alone, across a restart and an edit, and in a resource" do
    :rand.seed(:exsss, {2026, 10, 510})

    for _ <- 1..120 do
      spec = re_spec()
      program = re_program(spec)
      re_lone(spec, program, 16)
      re_resource(spec, program, 6)
    end

    assert Process.get(:re_reach, MapSet.new()) == MapSet.new(@re_reach)
  end

  defp re_reached(name), do: reached(:re_reach, name)

  defp re_spec do
    %{
      inits: %{"v0" => pick(@re_literals.real), "v1" => pick(@re_literals.lreal)},
      rungs: for(_ <- 1..Enum.random(2..6), do: re_rung())
    }
  end

  defp re_rung do
    {pick([nil, nil, {:xic, "g"}, {:xio, "g"}]),
     for(_ <- 1..Enum.random(1..3), do: re_instruction(pick(@re_ops))), pick([nil, "ok0", "ok1"])}
  end

  # The sources an instruction into a real destination may read: the tags of a type
  # Figure 11 widens into it, an int into either real and a dint into an lreal alone, and
  # literals of its range; a literal zero divisor and a literal negative root are refused
  # (decisions 150 and 167), so neither is drawn.
  defp re_sources(:real), do: ~w(x0 v0 y0 i0)
  defp re_sources(:lreal), do: ~w(x0 x1 v0 v1 y0 y1 i0 d0)

  defp re_instruction(:conv), do: pick(@re_conversions)

  defp re_instruction(op) do
    destination = pick(~w(v0 v1 y0 y1))
    into = @re_types[destination]
    {op, re_operands(op, into), destination}
  end

  defp re_operands(op, into) when op in [:neg, :abs], do: [re_source(into)]
  defp re_operands(:sqrt, into), do: [re_nonnegative(re_source(into))]
  defp re_operands(:div, into), do: [re_source(into), re_nonzero(re_source(into))]
  defp re_operands(_op, into), do: [re_source(into), re_source(into)]

  defp re_source(into) do
    if :rand.uniform(3) == 1,
      do: {:lit, pick(@re_literals[into])},
      else: {:tag, pick(re_sources(into))}
  end

  defp re_nonzero({:lit, n}) when n == 0, do: {:lit, 0.5}
  defp re_nonzero(source), do: source
  defp re_nonnegative({:lit, n}) when n < 0, do: {:lit, -n}
  defp re_nonnegative(source), do: source

  defp re_text({contact, instructions, coil}) do
    Enum.join(
      re_contact(contact) ++
        Enum.map(instructions, &re_instruction_text/1) ++ if(coil, do: ["ote #{coil}"], else: []),
      " "
    )
  end

  defp re_contact(nil), do: []
  defp re_contact({c, tag}), do: ["#{c} #{tag}"]

  defp re_instruction_text({op, sources, destination}) when is_list(sources),
    do: Enum.join(["#{op}" | Enum.map(sources, &re_operand_text/1)] ++ [destination], " ")

  defp re_instruction_text({op, source, destination}), do: "#{op} #{source} #{destination}"

  defp re_operand_text({:lit, n}) when is_float(n), do: Float.to_string(n)
  defp re_operand_text({:lit, n}), do: Integer.to_string(n)
  defp re_operand_text({:tag, tag}), do: tag

  defp re_declarations(spec),
    do: [
      "var_input g bool",
      "var_input x0 real",
      "var_input x1 lreal",
      "var_input i0 int",
      "var_input d0 dint",
      "var v0 real #{re_operand_text({:lit, spec.inits["v0"]})}",
      "var v1 lreal #{re_operand_text({:lit, spec.inits["v1"]})}",
      "var_output y0 real",
      "var_output y1 lreal",
      "var_output k0 int",
      "var_output k1 dint",
      "var_output ok0 bool",
      "var_output ok1 bool"
    ]

  defp re_source_text(spec),
    do: Enum.join(re_declarations(spec) ++ Enum.map(spec.rungs, &re_text/1), "\n")

  defp re_program(spec) do
    {:ok, program} = Logex.compile(re_source_text(spec), name: "re")
    program
  end

  # ---- the oracle: IEEE 754's rounding and IEC's rules, restated -----------------------

  # A single: the nearest binary32 value to a double, by the BEAM's own 32-bit encoding,
  # which rounds to even, below the least magnitude that rounds to infinity.
  defp re_single(x) do
    <<y::float-32>> = <<x::float-32>>
    y
  end

  # A value stored into a real type, with its power: past the type's largest finite value
  # saturated there, the sign kept, with no power; −0.0 and a magnitude below the smallest
  # normal value 0.0, with power (decision 150); a `real` rounded to its single.
  defp re_store(:real, x) when abs(x) >= @re_single_past do
    re_reached(:saturated_real)
    {false, re_saturated(x)}
  end

  defp re_store(:real, x) do
    y = re_single(x * 1.0)
    reached_when(y != x, :re_reach, :single_rounded)
    {true, re_flushed(y, @re_single_min, :flushed_real)}
  end

  defp re_store(:lreal, {:overflow, sign}) do
    re_reached(:saturated_lreal)
    {false, sign * @re_double_max}
  end

  defp re_store(:lreal, x), do: {true, re_flushed(x * 1.0, @re_double_min, :flushed_lreal)}

  defp re_flushed(y, _min, _flush) when y === -0.0 do
    re_reached(:negative_zero)
    0.0
  end

  defp re_flushed(y, min, flush) when y != 0 and abs(y) < min do
    re_reached(flush)
    0.0
  end

  defp re_flushed(y, _min, _flush), do: y

  # An lreal's result past a double's range, which the BEAM raises on, by its sign.
  defp re_computed(fun, sign) do
    fun.()
  rescue
    ArithmeticError -> {:overflow, sign}
  end

  defp re_sign(x) when x < 0, do: -1
  defp re_sign(_x), do: 1

  defp re_initial(spec) do
    Map.merge(
      %{
        "g" => 0,
        "x0" => 0.0,
        "x1" => 0.0,
        "i0" => 0,
        "d0" => 0,
        "y0" => 0.0,
        "y1" => 0.0,
        "k0" => 0,
        "k1" => 0,
        "ok0" => 0,
        "ok1" => 0
      },
      %{
        "v0" => elem(re_store(:real, spec.inits["v0"]), 1),
        "v1" => elem(re_store(:lreal, spec.inits["v1"]), 1)
      }
    )
  end

  defp re_scan(spec, env) do
    {env, faults, _line} =
      Enum.reduce(spec.rungs, {env, [], length(re_declarations(spec)) + 1}, fn rung,
                                                                               {env, faults, line} ->
        {env, more} = re_rung_run(rung, env, line)
        {env, faults ++ more, line + 1}
      end)

    {env, faults}
  end

  defp re_rung_run({contact, instructions, coil}, env, line) do
    power = re_powered(contact, env)
    reached_when(not power, :re_reach, :de_energised)

    {powered, env, faults} =
      Enum.reduce(instructions, {power, env, []}, fn instruction, {now, env, faults} ->
        re_run(instruction, now, env, line, faults)
      end)

    env = coil_written(coil, env, powered)
    {env, Enum.reverse(faults)}
  end

  defp re_powered(nil, _env), do: true
  defp re_powered({:xic, tag}, env), do: env[tag] == 1
  defp re_powered({:xio, tag}, env), do: env[tag] != 1

  defp re_run(_instruction, false, env, _line, faults), do: {false, env, faults}

  defp re_run({op, source, destination}, true, env, _line, faults) when is_binary(source) do
    {power, value} = re_converted(op, env[source])
    {power, Map.put(env, destination, value), faults}
  end

  defp re_run({op, sources, destination}, true, env, line, faults) do
    into = @re_types[destination]
    values = Enum.map(sources, &re_value(&1, env, into))

    reached_when(
      Enum.any?(sources, &match?({:tag, tag} when tag in ["i0", "d0"], &1)),
      :re_reach,
      :widened_int
    )

    re_arithmetic(op, values, {into, destination, line}, env, faults)
  end

  # A real literal is a value of the real its instruction computes in, its destination's
  # (M5-10's review, provisional): a `real`'s 0.1 the single nearest it, and an integer
  # literal the integer it spells; one a write would flush to 0.0 is refused (decision
  # 216), so none is drawn, and 1.2e-38, just above a single's smallest normal, is drawn.
  defp re_value({:lit, n}, _env, into) when is_float(n), do: re_literal(into, n)
  defp re_value({:lit, n}, _env, _into), do: n
  defp re_value({:tag, tag}, env, _into), do: Map.fetch!(env, tag)

  defp re_literal(:real, x), do: re_normal(re_single(x), @re_single_min)
  defp re_literal(:lreal, x), do: re_normal(x, @re_double_min)

  defp re_normal(x, min) when abs(x) < min, do: 0.0
  defp re_normal(x, _min), do: x

  # A zero divisor writes 0.0 with no power and the minor fault (decision 150); a negative
  # root 0.0 with no power and `:negative_sqrt`, reading the source (decision 164).
  defp re_arithmetic(:div, [_a, b], {_into, destination, line}, env, faults) when b == 0 do
    re_reached(:div_by_zero)
    {false, Map.put(env, destination, 0.0), [{:divide_by_zero, :div, line, nil} | faults]}
  end

  defp re_arithmetic(:sqrt, [a], {_into, destination, line}, env, faults) when a < 0 do
    re_reached(:negative_sqrt)
    {false, Map.put(env, destination, 0.0), [{:negative_sqrt, :sqrt, line, a} | faults]}
  end

  defp re_arithmetic(op, values, {into, destination, _line}, env, faults) do
    {power, value} = re_store(into, re_exact(op, values, into))
    {power, Map.put(env, destination, value), faults}
  end

  # Each operation on the doubles the sources widen to, an integer's exactly where it is
  # one, computed once and rounded once into its destination's type; an lreal's past the
  # double's range an overflow of its sign.
  # An overflow of a sum or a difference comes only of two values of one sign, the first's.
  defp re_exact(:add, [a, b], into), do: re_in(into, fn -> a + b end, re_sign(a))
  defp re_exact(:sub, [a, b], into), do: re_in(into, fn -> a - b end, re_sign(a))
  defp re_exact(:mul, [a, b], into), do: re_in(into, fn -> a * b end, re_sign(a) * re_sign(b))
  defp re_exact(:div, [a, b], into), do: re_in(into, fn -> a / b end, re_sign(a) * re_sign(b))
  defp re_exact(:neg, [a], _into), do: -a
  defp re_exact(:abs, [a], _into), do: abs(a)
  defp re_exact(:sqrt, [a], _into), do: :math.sqrt(a)

  # A `real`'s sources are singles and small integers, whose results a double holds.
  defp re_in(:lreal, fun, sign), do: re_computed(fun, sign)
  defp re_in(:real, fun, _sign), do: fun.()

  # IEC's conversions, restated: into an integer, the nearest, a tie to the even
  # neighbour, wrapped into the target by its remainder 2^N, with no power where it did not
  # fit (decisions 148 and 161); a truncation toward zero, wrapped so too (decision 162);
  # and between the reals, the nearest value of the target (decision 150).
  defp re_converted(op, value),
    do: re_converted_as(Atom.to_string(op) |> String.split(["_to_", "_trunc_"]), op, value)

  defp re_converted_as([_from, "lreal"], _op, value), do: re_store(:lreal, value)
  defp re_converted_as([_from, "real"], _op, value), do: re_narrowed(value)

  defp re_converted_as([from, to], op, value),
    do: re_integer(op, from, value, String.to_atom(to))

  defp re_narrowed(value) do
    re_reached(:narrowed)
    re_store(:real, value)
  end

  defp re_integer(op, _from, value, to) do
    truncating = String.contains?(Atom.to_string(op), "_trunc_")
    whole = re_whole(truncating, value)
    {bits, low, high} = re_range(to)
    re_fitted(whole in low..high//1, whole, {truncating, bits, low})
  end

  defp re_whole(true, value), do: trunc(value)
  defp re_whole(false, value), do: re_even(value)

  defp re_fitted(true, whole, _range), do: {true, whole}

  defp re_fitted(false, whole, {truncating, bits, low}) do
    re_reached(re_wrap_reach(truncating))
    span = Integer.pow(2, bits)
    r = Integer.mod(whole - low, span) + low
    {false, r}
  end

  defp re_wrap_reach(true), do: :truncation_wrapped
  defp re_wrap_reach(false), do: :conversion_wrapped

  defp re_range(:int), do: {16, -32_768, 32_767}
  defp re_range(:dint), do: {32, -2_147_483_648, 2_147_483_647}

  # The nearest integer, a tie to the even one, from the floor and the fraction left.
  defp re_even(value) do
    floor = floor(value)
    re_rounded(value - floor, floor)
  end

  defp re_rounded(fraction, floor) when fraction > 0.5, do: floor + 1
  defp re_rounded(fraction, floor) when fraction < 0.5, do: floor

  defp re_rounded(_tie, floor) do
    re_reached(:rounded_tie)
    re_tie(rem(floor, 2), floor)
  end

  defp re_tie(0, floor), do: floor
  defp re_tie(_odd, floor), do: floor + 1

  defp re_saturated(x) when x > 0, do: @re_single_max
  defp re_saturated(_x), do: -@re_single_max

  defp re_fault({kind, instruction, line, read}),
    do: %Logex.Fault{
      severity: :minor,
      kind: kind,
      instruction: instruction,
      path: nil,
      file: nil,
      line: line,
      read: read
    }

  defp re_outputs(env), do: Map.take(env, ~w(y0 y1 k0 k1 ok0 ok1))

  # A host's input: a real's drawn from its pool, an integer's from its type's, each stored
  # by the scan as its type's nearest value.
  defp re_inputs do
    %{
      "g" => pick([1, 1, 1, 0]),
      "x0" => pick(@re_pool.real),
      "x1" => pick(@re_pool.lreal),
      "i0" => pick(@re_pool.int),
      "d0" => pick(@re_pool.dint)
    }
  end

  defp re_taken(inputs),
    do: %{
      inputs
      | "x0" => elem(re_store(:real, inputs["x0"]), 1),
        "x1" => elem(re_store(:lreal, inputs["x1"]), 1)
    }

  # Every real a state holds is one of its type's values: a float, never −0.0, an
  # infinity or a subnormal, a `real`'s a single.
  defp re_held?(env),
    do:
      Enum.all?(@re_types, fn
        {name, :real} ->
          re_value?(env[name], @re_single_min) and re_single(env[name]) === env[name]

        {name, :lreal} ->
          re_value?(env[name], @re_double_min)

        {name, _integer} ->
          is_integer(env[name])
      end)

  defp re_value?(x, min), do: is_float(x) and x !== -0.0 and (x === 0.0 or abs(x) >= min)

  # ---- the walks ------------------------------------------------------------------------

  defp re_lone(spec, program, scans) do
    Enum.reduce(1..scans, {spec, program, Runtime.instance(program), re_initial(spec)}, fn
      n, {spec, program, state, model} ->
        {state, model} = re_maybe_restart(n == div(scans, 3), spec, program, state, model)
        {spec, program, state} = re_maybe_edit(n == div(scans, 2), spec, program, state)
        inputs = re_inputs()
        {model, faults} = re_scan(spec, Map.merge(model, re_taken(inputs)))

        {outputs, state} =
          Runtime.call(program, state, inputs, %Scan{now: state.now + 10, first: state.first})

        assert outputs === re_outputs(model), re_source_text(spec) <> "\n" <> inspect(inputs)
        assert state.env === model, re_source_text(spec) <> "\n" <> inspect(inputs)
        assert state.faults == Enum.map(faults, &re_fault/1), re_source_text(spec)
        assert re_held?(state.env)
        {spec, program, state, model}
    end)
  end

  defp re_maybe_restart(false, _spec, _program, state, model), do: {state, model}

  defp re_maybe_restart(true, spec, program, state, model) do
    restarted = Runtime.restart(program, state, pick([:cold, :warm]))
    model = Map.merge(re_initial(spec), Map.take(model, @re_inputs))
    assert restarted.env === model
    re_reached(:restarted)
    {restarted, model}
  end

  defp re_maybe_edit(false, spec, program, state), do: {spec, program, state}

  # An edit to another program of the same tags and initial values keeps every value as it
  # was, each compared exactly.
  defp re_maybe_edit(true, spec, program, state) do
    candidate_spec = %{re_spec() | inits: spec.inits}
    candidate = re_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, switched, report} = Edit.test(edit, state)
    {_program, switched, _report} = Edit.assemble(edit, switched)
    refute Enum.any?(report, &match?({:initial_changed, _, _}, &1))
    assert switched.env === state.env
    re_reached(:edit_kept)
    {candidate_spec, candidate, switched}
  end

  # A resource whose instance's real inputs come from real and lreal input points, each
  # stored as its nearest value, and whose faults are events.
  defp re_resource(spec, program, cycles) do
    config =
      Logex.Configuration.new!(
        name: "plant",
        programs: [program],
        tasks: [%Logex.Configuration.Task{name: "fast", interval: 10, priority: 1}],
        globals:
          for(
            {name, i} <- Enum.with_index(@re_inputs),
            do: %Logex.Configuration.Global{
              name: name,
              type: Map.get(@re_types, name, :bool),
              at: "panel.i.#{i}"
            }
          ),
        instances: [%Logex.Configuration.Instance{name: "m1", type: "re", task: "fast"}],
        connections:
          for(
            input <- @re_inputs,
            do: %Logex.Configuration.Connection{instance: "m1", member: input, to: input}
          )
      )

    Enum.reduce(1..cycles, {Runtime.start(config), re_initial(spec), 0}, fn
      _, {rt, m1, now} ->
        sample = re_inputs()
        {m1, faults} = re_scan(spec, Map.merge(m1, re_taken(sample)))
        {rt, _outputs, events} = Runtime.cycle(rt, cycle_elapsed(now), sample)
        at = now
        now = cycle_now(now)

        assert events ==
                 [{:ran, "fast", "m1", at}] ++
                   Enum.map(faults, &{:fault, "fast", "m1", re_fault(&1)})

        reached_when(faults != [], :re_reach, :event_fault)
        %Runtime{instances: %{"m1" => s1}} = rt
        assert s1.env === m1
        for input <- ~w(x0 x1), do: assert(Runtime.get!(rt, input) === m1[input])
        {rt, m1, now}
    end)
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

  # ---- M5-11: arrays of one, two and three dimensions, literal subscripts ---------------

  # PLAN M5-11: a program of arrays drawn at one, two and three dimensions, of an integer
  # type and of bools, each element read and written by literal subscripts, `move` and
  # `add` between elements, a var_input array the host sets whole as a list, a var_output
  # array given as one, a one-shot on an element, over scans, restarts, host mistakes and
  # online edits of an initial list, and in a resource connected whole and element by
  # element, against an oracle that knows nothing of logex: each array a map of its
  # elements by their subscripts, the rightmost varying fastest (1756-PM004L p.35), and
  # each value wrapped into its type's width.
  @ay_reach [
    :one_dimension,
    :two_dimensions,
    :three_dimensions,
    :element_read,
    :element_written,
    :wrapped,
    :one_shot_fired,
    :host_list,
    :host_refused,
    :restarted,
    :initial_changed,
    :resource_element,
    :resource_whole,
    # The maintainer's answers of 2026-10-23: a bit of an element read and written
    # (decision 221), a host's element key (decision 222) and an element of a global
    # array at a connection's far end (decision 223).
    :element_bit_read,
    :element_bit_written,
    :host_element,
    :resource_far_element
  ]

  @ay_types %{int: {16, :signed}, dint: {32, :signed}, usint: {8, :unsigned}}

  test "arrays of one, two and three dimensions run as their text says, element by element, " <>
         "alone, across a restart, a host mistake and an edit, and in a resource" do
    :rand.seed(:exsss, {2026, 10, 511})

    for _ <- 1..150 do
      spec = ay_spec()
      program = ay_program(spec)
      ay_lone(spec, program, 12)
      ay_resource(spec, program, 4)
    end

    assert Process.get(:ay_reach, MapSet.new()) == MapSet.new(@ay_reach)
  end

  defp ay_reached(name), do: reached(:ay_reach, name)

  defp ay_dims, do: for(_ <- 1..Enum.random(1..3), do: Enum.random(1..3))

  defp ay_spec do
    type = pick(Map.keys(@ay_types) |> Enum.sort())
    dims = %{"a" => ay_dims(), "i" => ay_dims(), "o" => ay_dims(), "b" => [Enum.random(1..3)]}

    for {_name, d} <- dims do
      ay_reached(Enum.at([:one_dimension, :two_dimensions, :three_dimensions], length(d) - 1))
    end

    initial = for _ <- ay_indexes(dims["a"]), do: ay_value(type)

    %{
      type: type,
      dims: dims,
      initial: initial,
      rungs: for(at <- 0..Enum.random(0..4), do: ay_rung(type, dims, at))
    }
  end

  # Every index of an array of `dims`, the rightmost subscript fastest, restated.
  defp ay_indexes([n]), do: for(i <- 0..(n - 1), do: [i])
  defp ay_indexes([n | dims]), do: for(i <- 0..(n - 1), rest <- ay_indexes(dims), do: [i | rest])

  defp ay_value(type) do
    {bits, sign} = @ay_types[type]

    case sign do
      :signed -> Enum.random(-Bitwise.bsl(1, bits - 1)..(Bitwise.bsl(1, bits - 1) - 1))
      :unsigned -> Enum.random(0..(Bitwise.bsl(1, bits) - 1))
    end
  end

  defp ay_wrap(type, value) do
    {bits, sign} = @ay_types[type]
    low = Integer.mod(value, Bitwise.bsl(1, bits))
    ay_signed(sign == :signed and low >= Bitwise.bsl(1, bits - 1), low, bits)
  end

  defp ay_signed(true, low, bits), do: low - Bitwise.bsl(1, bits)
  defp ay_signed(false, low, _bits), do: low

  defp ay_element(dims, array), do: {array, pick(ay_indexes(dims[array]))}

  defp ay_source(type, dims) do
    case :rand.uniform(4) do
      1 -> {:lit, ay_value(type)}
      _ -> {:el, ay_element(dims, pick(["a", "i", "o"]))}
    end
  end

  defp ay_rung(type, dims, at) do
    contact =
      pick([
        nil,
        {:go},
        {:bit, ay_element(dims, "b")},
        {:ebit, ay_element(dims, pick(["a", "i", "o"])), ay_bit(type)}
      ])

    case :rand.uniform(6) do
      1 ->
        {:ons, contact, at, ay_element(dims, "b")}

      2 ->
        {:coil, contact, ay_element(dims, pick(["a", "o"])), ay_bit(type)}

      _ ->
        instructions =
          for _ <- 1..Enum.random(1..2) do
            destination = ay_element(dims, pick(["a", "o"]))

            case :rand.uniform(2) do
              1 -> {:move, [ay_source(type, dims)], destination}
              2 -> {:add, [ay_source(type, dims), ay_source(type, dims)], destination}
            end
          end

        {:run, contact, instructions}
    end
  end

  defp ay_name({array, index}), do: "#{array}[#{Enum.join(index, ",")}]"

  defp ay_bit(type), do: Enum.random(0..(elem(@ay_types[type], 0) - 1))

  # Bit n of a value in its type's width, two's complement where signed, restated.
  defp ay_bit_of(type, value, n),
    do:
      rem(div(Integer.mod(value, Bitwise.bsl(1, elem(@ay_types[type], 0))), Bitwise.bsl(1, n)), 2)

  defp ay_with_bit(type, value, n, b),
    do:
      ay_wrap(type, value - ay_bit_of(type, value, n) * Bitwise.bsl(1, n) + b * Bitwise.bsl(1, n))

  defp ay_operand({:lit, n}), do: Integer.to_string(n)
  defp ay_operand({:el, element}), do: ay_name(element)

  defp ay_contact(nil), do: []
  defp ay_contact({:go}), do: ["xic go"]
  defp ay_contact({:bit, element}), do: ["xic #{ay_name(element)}"]
  defp ay_contact({:ebit, element, n}), do: ["xic #{ay_name(element)}.#{n}"]

  defp ay_text({:ons, contact, at, bit}),
    do: Enum.join(ay_contact(contact) ++ ["ons edges[#{at}]", "ote #{ay_name(bit)}"], " ")

  defp ay_text({:coil, contact, element, n}),
    do: Enum.join(ay_contact(contact) ++ ["ote #{ay_name(element)}.#{n}"], " ")

  defp ay_text({:run, contact, instructions}),
    do:
      Enum.join(
        ay_contact(contact) ++
          Enum.map(instructions, fn {op, sources, destination} ->
            Enum.join(["#{op}" | Enum.map(sources, &ay_operand/1)] ++ [ay_name(destination)], " ")
          end),
        " "
      )

  defp ay_word(type, dims), do: "#{type}[#{Enum.join(dims, ",")}]"

  defp ay_source_text(spec) do
    declarations = [
      "var_input go bool",
      "var_input i #{ay_word(spec.type, spec.dims["i"])}",
      "var a #{ay_word(spec.type, spec.dims["a"])} #{Enum.join(spec.initial, " ")}",
      "var b #{ay_word(:bool, spec.dims["b"])}",
      "var edges bool[5]",
      "var_output o #{ay_word(spec.type, spec.dims["o"])}"
    ]

    Enum.join(declarations ++ Enum.map(spec.rungs, &ay_text/1), "\n")
  end

  defp ay_program(spec) do
    {:ok, program} = Logex.compile(ay_source_text(spec), name: "ay")
    program
  end

  # The oracle's state: each array a map of its elements by index, restated.
  defp ay_start(spec, inputs) do
    zeros = fn dims -> Map.new(ay_indexes(dims), &{&1, 0}) end

    %{
      "a" => Map.new(Enum.zip(ay_indexes(spec.dims["a"]), spec.initial)),
      "i" => inputs,
      "o" => zeros.(spec.dims["o"]),
      "b" => zeros.(spec.dims["b"]),
      "edges" => zeros.([5]),
      "go" => 0,
      type: spec.type
    }
  end

  defp ay_read(_model, {:lit, n}), do: n

  defp ay_read(model, {:el, {array, index}}) do
    ay_reached(:element_read)
    Map.fetch!(model[array], index)
  end

  defp ay_write(model, {array, index}, value) do
    ay_reached(:element_written)
    put_in(model, [array, index], value)
  end

  defp ay_power(_model, nil), do: true
  defp ay_power(model, {:go}), do: model["go"] == 1
  defp ay_power(model, {:bit, {array, index}}), do: Map.fetch!(model[array], index) == 1

  defp ay_power(model, {:ebit, {array, index}, n}) do
    ay_reached(:element_bit_read)
    ay_bit_of(model.type, Map.fetch!(model[array], index), n) == 1
  end

  defp ay_scan(spec, model, first) do
    Enum.reduce(spec.rungs, model, fn
      {:coil, contact, {array, index}, n}, model ->
        ay_reached(:element_bit_written)
        b = bit(ay_power(model, contact))

        put_in(
          model,
          [array, index],
          ay_with_bit(spec.type, Map.fetch!(model[array], index), n, b)
        )

      {:ons, contact, at, bit}, model ->
        power = ay_power(model, contact)
        stored = model["edges"][[at]] == 1
        pulse = power and not stored and not first
        reached_when(pulse, :ay_reach, :one_shot_fired)
        model = put_in(model, ["edges", [at]], bit(power))
        ay_write(model, bit, bit(pulse))

      {:run, contact, instructions}, model ->
        {_power, model} =
          Enum.reduce(instructions, {ay_power(model, contact), model}, fn
            _instruction, {false, model} ->
              {false, model}

            {:move, [source], destination}, {true, model} ->
              {true, ay_write(model, destination, ay_read(model, source))}

            {:add, [x, y], destination}, {true, model} ->
              sum = ay_read(model, x) + ay_read(model, y)
              wrapped = ay_wrap(spec.type, sum)
              reached_when(wrapped != sum, :ay_reach, :wrapped)
              {wrapped == sum, ay_write(model, destination, wrapped)}
          end)

        model
    end)
  end

  # A map of an array's elements as a host is given it, a list of lists, restated.
  defp ay_listed(elements, [_n]), do: elements |> Enum.sort() |> Enum.map(&elem(&1, 1))

  defp ay_listed(elements, [n | dims]),
    do:
      for(
        row <- 0..(n - 1),
        do:
          ay_listed(
            for({[^row | rest], v} <- elements, into: %{}, do: {rest, v}),
            dims
          )
      )

  defp ay_input(spec) do
    Map.new(ay_indexes(spec.dims["i"]), &{&1, ay_value(spec.type)})
  end

  defp ay_lone(spec, program, scans) do
    # The instance's input image starts at its zeros, which a host's element key keeps
    # but for the element it names (decision 222).
    state = Runtime.instance(program)
    model = ay_start(spec, Map.new(ay_indexes(spec.dims["i"]), &{&1, 0}))
    now = 0

    Enum.reduce(1..scans, {state, model, now, true}, fn _scan, acc ->
      ay_lone_step(:rand.uniform(8), acc, {spec, program})
    end)
  end

  # A host's list of the wrong length or shape is refused, the state unchanged.
  defp ay_lone_step(1, {state, model, now, first}, {spec, program}) do
    ay_reached(:host_refused)

    wrong =
      pick([
        [],
        :x,
        ay_listed(model["i"], spec.dims["i"]) ++ [0],
        [ay_listed(model["i"], spec.dims["i"])]
      ])

    assert_raise ArgumentError, ~r/^input `i/, fn ->
      Runtime.call(program, state, %{"i" => wrong}, %Scan{now: now, first: first})
    end

    {state, model, now, first}
  end

  defp ay_lone_step(2, {state, model, now, _first}, {spec, program}) do
    ay_reached(:restarted)
    state = Runtime.restart(program, state, :cold)
    {state, ay_start(spec, model["i"]), now, true}
  end

  # An edit that changes the initial list of `a` reports each element changed.
  defp ay_lone_step(3, {state, model, now, first}, {spec, program}) do
    changed = for v <- spec.initial, do: pick([v, ay_value(spec.type)])
    candidate = ay_program(%{spec | initial: changed})
    {:ok, edit, forecast} = Logex.Edit.accept(program, candidate, state)

    expected =
      for {index, old, new} <- Enum.zip([ay_indexes(spec.dims["a"]), spec.initial, changed]),
          old != new,
          do: {:initial_changed, ay_name({"a", index}), {old, new}}

    reached_when(expected != [], :ay_reach, :initial_changed)
    assert Enum.filter(forecast, &match?({:initial_changed, _, _}, &1)) == expected
    assert Logex.Edit.stage(edit) == :accepted
    {state, model, now, first}
  end

  defp ay_lone_step(_scan, {state, model, now, first}, {spec, program}) do
    go = :rand.uniform(2) - 1
    {inputs, host} = ay_host(:rand.uniform(4), go, model, spec)

    {outputs, state} =
      Runtime.call(program, state, host, %Scan{now: now + 10, first: first})

    model = ay_scan(spec, %{model | "go" => go, "i" => inputs}, first)
    assert outputs == %{"o" => ay_listed(model["o"], spec.dims["o"])}, ay_source_text(spec)

    for array <- ["a", "b", "o"] do
      assert ay_tupled(ay_listed(model[array], spec.dims[array])) == state.env[array]
    end

    {state, model, now + 10, false}
  end

  # Decision 222: one element set by its name, every other kept.
  defp ay_host(1, go, model, spec) do
    ay_reached(:host_element)
    index = pick(ay_indexes(spec.dims["i"]))
    value = ay_value(spec.type)
    {Map.put(model["i"], index, value), %{"go" => go, ay_name({"i", index}) => value}}
  end

  defp ay_host(_list, go, model, spec) do
    ay_reached(:host_list)
    inputs = ay_host_list(:rand.uniform(3), spec, model)
    {inputs, %{"go" => go, "i" => ay_listed(inputs, spec.dims["i"])}}
  end

  defp ay_host_list(1, spec, _model), do: ay_input(spec)
  defp ay_host_list(_kept, _spec, model), do: model["i"]

  defp ay_tupled(list) when is_list(list), do: list |> Enum.map(&ay_tupled/1) |> List.to_tuple()
  defp ay_tupled(value), do: value

  # In a resource: `i` connected whole to a global array, or element by element, half the
  # time each, and `o` whole to another, `get/2` reading each by its path.
  defp ay_connected(1, {_spec, _inputs, word, listed}) do
    ay_reached(:resource_whole)
    {"m1.i gi\n", "var_global gi #{word} #{listed}\n"}
  end

  defp ay_connected(2, {spec, inputs, _word, _listed}) do
    ay_reached(:resource_element)

    {Enum.map_join(ay_indexes(spec.dims["i"]), &"#{ay_name({"m1.i", &1})} #{inputs[&1]}\n"), ""}
  end

  # Decision 223: each element from an element of a global array, the global's elements in
  # reverse order.
  defp ay_connected(3, {spec, inputs, word, _listed}) do
    ay_reached(:resource_far_element)
    indexes = ay_indexes(spec.dims["i"])
    reversed = Enum.join(Enum.map(Enum.reverse(indexes), &inputs[&1]), " ")

    {Enum.map_join(Enum.zip(indexes, Enum.reverse(indexes)), fn {index, far} ->
       "#{ay_name({"m1.i", index})} #{ay_name({"gi", far})}\n"
     end), "var_global gi #{word} #{reversed}\n"}
  end

  defp ay_resource(spec, program, cycles) do
    inputs = ay_input(spec)
    word = ay_word(spec.type, spec.dims["i"])
    listed = Enum.join(Enum.map(ay_indexes(spec.dims["i"]), &inputs[&1]), " ")

    {connection, globals} = ay_connected(:rand.uniform(3), {spec, inputs, word, listed})

    text =
      "var_global go bool\n" <>
        globals <>
        "var_global go_out #{ay_word(spec.type, spec.dims["o"])}\n" <>
        "program m1 ay\nm1.go go\nm1.o go_out\n" <> connection

    {:ok, config} = Logex.Configuration.compile("c", text, %{"ay" => program})
    runtime = Runtime.start(config)

    Enum.reduce(1..cycles, {runtime, ay_start(spec, inputs), true}, fn _,
                                                                       {runtime, model, first} ->
      {runtime, _outputs, _events} = Runtime.cycle(runtime, 10, %{})
      model = ay_scan(spec, model, first)
      assert Runtime.get!(runtime, "go_out") == ay_listed(model["o"], spec.dims["o"])
      assert Runtime.get!(runtime, "m1.a") == ay_listed(model["a"], spec.dims["a"])
      {index, value} = pick(Enum.to_list(model["a"]))
      assert Runtime.get!(runtime, ay_name({"m1.a", index})) == value
      {runtime, model, false}
    end)
  end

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

  # ---- M5-12: tag subscripts and the index fault -----------------------------------------

  # PLAN M5-12: a program of arrays of one, two and three dimensions whose elements are read
  # and written through subscripts held in tags of a width drawn from four, beside literal
  # ones, each tag's value drawn now and then outside its dimension, below 0 too: `move`
  # and `add` between elements and literals, coils `ote`, `otl` and `otu` on a bool array's
  # element and contacts on one, over scans and restarts, alone and in a resource, against
  # an oracle restated from the text that knows nothing of logex: each array a map of its
  # elements, an element whose subscript is outside its dimension the instruction's major
  # fault, with every subscript read, the instruction doing nothing and passing no power,
  # a de-energised `otl` or `otu` checking nothing and a de-energised `ote` checking as it
  # writes its 0 (decision 153; 1756-RM018A pp.86-87, p.884).
  @ts_reach [
    :one_dimension,
    :two_dimensions,
    :three_dimensions,
    :read,
    :written,
    :mixed,
    :read_fault,
    :write_fault,
    :negative,
    :contact_fault,
    :ote_false_fault,
    :latch_false_unchecked,
    :restarted,
    :resource_fault
  ]

  test "elements subscripted by tags run as their text says, a subscript out of range the " <>
         "instruction's major fault, alone, across a restart and in a resource" do
    :rand.seed(:exsss, {2026, 10, 512})

    for _ <- 1..80 do
      spec = ts_spec()
      program = ts_program(spec)
      ts_lone(spec, program, 10)
      ts_resource(spec, program, 3)
    end

    assert Process.get(:ts_reach, MapSet.new()) == MapSet.new(@ts_reach)
  end

  defp ts_reached(name), do: reached(:ts_reach, name)

  defp ts_spec do
    dims = for _ <- 1..Enum.random(1..3), do: Enum.random(1..3)
    ts_reached(Enum.at([:one_dimension, :two_dimensions, :three_dimensions], length(dims) - 1))
    bools = [Enum.random(1..4)]
    spec = %{index: pick([:sint, :int, :usint, :dint]), dims: %{"a" => dims, "b" => bools}}
    Map.put(spec, :rungs, for(_ <- 1..Enum.random(1..5), do: ts_rung(spec)))
  end

  # A subscript: a literal within its dimension, or one of the three tags.
  defp ts_subscripts(dims),
    do:
      for(
        {count, at} <- Enum.with_index(dims),
        do: pick([{:lit, Enum.random(0..(count - 1))}, {:tag, "s#{at}"}, {:tag, "s#{at}"}])
      )

  # An element with at least one tag subscript, half the time, or literal ones alone.
  defp ts_element(spec, array) do
    subscripts = ts_subscripts(spec.dims[array])
    {array, subscripts}
  end

  defp ts_rung(spec) do
    contact = pick([nil, :go, {:b, ts_element(spec, "b")}])

    case :rand.uniform(4) do
      1 ->
        {:coil, contact, pick([:ote, :otl, :otu]), ts_element(spec, "b")}

      2 ->
        {:add, contact, ts_source(spec), ts_source(spec), ts_element(spec, "a")}

      _ ->
        {:move, contact, ts_source(spec), ts_element(spec, "a")}
    end
  end

  defp ts_source(spec), do: pick([{:lit, Enum.random(-9..9)}, {:el, ts_element(spec, "a")}])

  defp ts_name({array, subscripts}),
    do:
      "#{array}[#{Enum.map_join(subscripts, ",", fn
        {:lit, n} -> Integer.to_string(n)
        {:tag, name} -> name
      end)}]"

  defp ts_operand({:lit, n}), do: Integer.to_string(n)
  defp ts_operand({:el, element}), do: ts_name(element)

  defp ts_contact(nil), do: []
  defp ts_contact(:go), do: ["xic go"]
  defp ts_contact({:b, element}), do: ["xic #{ts_name(element)}"]

  defp ts_text({:coil, contact, coil, element}),
    do: Enum.join(ts_contact(contact) ++ ["#{coil} #{ts_name(element)}"], " ")

  defp ts_text({:add, contact, x, y, element}),
    do:
      Enum.join(
        ts_contact(contact) ++ ["add #{ts_operand(x)} #{ts_operand(y)} #{ts_name(element)}"],
        " "
      )

  defp ts_text({:move, contact, x, element}),
    do: Enum.join(ts_contact(contact) ++ ["move #{ts_operand(x)} #{ts_name(element)}"], " ")

  @ts_head 6

  defp ts_source_text(spec) do
    a = Enum.join(spec.dims["a"], ",")
    b = Enum.join(spec.dims["b"], ",")

    Enum.join(
      [
        "var_input go bool",
        "var_input s0 #{spec.index}",
        "var_input s1 #{spec.index}",
        "var_input s2 #{spec.index}",
        "var a dint[#{a}]",
        "var b bool[#{b}]"
      ] ++ Enum.map(spec.rungs, &ts_text/1),
      "\n"
    )
  end

  defp ts_program(spec) do
    {:ok, program} = Logex.compile(ts_source_text(spec), name: "ts")
    program
  end

  # Restated: every index of an array of `dims`, the rightmost subscript fastest.
  defp ts_indexes([n]), do: for(i <- 0..(n - 1), do: [i])
  defp ts_indexes([n | dims]), do: for(i <- 0..(n - 1), rest <- ts_indexes(dims), do: [i | rest])

  defp ts_zeros(spec),
    do:
      Map.new(["a", "b"], fn array -> {array, Map.new(ts_indexes(spec.dims[array]), &{&1, 0})} end)

  # An element's index as the scan reads it, and whether every subscript is inside its
  # dimension.
  defp ts_index({array, subscripts}, model, spec) do
    read = for subscript <- subscripts, do: ts_subscript(subscript, model)

    reached_when(
      Enum.any?(subscripts, &match?({:lit, _}, &1)) and
        Enum.any?(subscripts, &match?({:tag, _}, &1)),
      :ts_reach,
      :mixed
    )

    inside =
      Enum.zip(read, spec.dims[array]) |> Enum.all?(fn {i, count} -> i >= 0 and i < count end)

    reached_when(Enum.any?(read, &(&1 < 0)), :ts_reach, :negative)
    {read, inside}
  end

  defp ts_subscript({:lit, n}, _model), do: n
  defp ts_subscript({:tag, name}, model), do: model.inputs[name]

  # One instruction's run: `{power, model}` or a throw of its fault's subscripts.
  defp ts_get(_model, {:lit, n}, _spec), do: n

  defp ts_get(model, {:el, element}, spec),
    do: ts_got(ts_index(element, model, spec), model, element)

  defp ts_got({read, true}, model, element) do
    ts_reached(:read)
    model.arrays[elem(element, 0)][read]
  end

  defp ts_got({read, false}, _model, _element) do
    ts_reached(:read_fault)
    throw({:ts_fault, read})
  end

  defp ts_put(model, element, value, spec),
    do: ts_written(ts_index(element, model, spec), model, element, value)

  defp ts_written({read, true}, model, element, value) do
    ts_reached(:written)
    put_in(model, [:arrays, elem(element, 0), read], value)
  end

  defp ts_written({read, false}, _model, _element, _value) do
    ts_reached(:write_fault)
    throw({:ts_fault, read})
  end

  defp ts_fault(symbol, line, read),
    do: %Logex.Fault{
      severity: :major,
      kind: :index_out_of_range,
      instruction: symbol,
      path: nil,
      file: nil,
      line: line,
      read: List.to_tuple(read)
    }

  # A rung: its contact, then its instruction, each a fault recorded where its element's
  # subscript is outside its dimension, the instruction then passing no power.
  defp ts_scan(spec, model) do
    spec.rungs
    |> Enum.with_index(@ts_head + 1)
    |> Enum.reduce(%{model | faults: []}, fn {rung, line}, model ->
      {power, model} = ts_contact_power(elem(rung, 1), model, spec, line)
      ts_instruction(rung, power, model, spec, line)
    end)
    |> then(&%{&1 | faults: Enum.reverse(&1.faults)})
  end

  defp ts_run(model, symbol, line, run) do
    run.()
  catch
    {:ts_fault, read} -> {false, %{model | faults: [ts_fault(symbol, line, read) | model.faults]}}
  end

  defp ts_contact_power(nil, model, _spec, _line), do: {true, model}
  defp ts_contact_power(:go, model, _spec, _line), do: {model.inputs["go"] == 1, model}

  defp ts_contact_power({:b, element}, model, spec, line) do
    {power, model} =
      ts_run(model, :xic, line, fn -> {ts_get(model, {:el, element}, spec) == 1, model} end)

    reached_when(model.faults != [] and hd(model.faults).line == line, :ts_reach, :contact_fault)
    {power, model}
  end

  defp ts_instruction({:coil, _, :ote, element}, power, model, spec, line) do
    value = bit(power)
    before = length(model.faults)

    {_power, model} =
      ts_run(model, :ote, line, fn -> {power, ts_put(model, element, value, spec)} end)

    reached_when(not power and length(model.faults) > before, :ts_reach, :ote_false_fault)
    model
  end

  defp ts_instruction({:coil, _, coil, element}, power, model, spec, line) do
    reached_when(
      not power and elem(ts_index(element, model, spec), 1) == false,
      :ts_reach,
      :latch_false_unchecked
    )

    ts_latched(power, coil, model, {element, spec, line})
  end

  defp ts_instruction({:move, _, x, element}, true, model, spec, line),
    do:
      elem(
        ts_run(model, :move, line, fn ->
          {true, ts_put(model, element, ts_get(model, x, spec), spec)}
        end),
        1
      )

  defp ts_instruction({:add, _, x, y, element}, true, model, spec, line),
    do:
      elem(
        ts_run(model, :add, line, fn ->
          sum = ts_get(model, x, spec) + ts_get(model, y, spec)
          {true, ts_put(model, element, sum, spec)}
        end),
        1
      )

  defp ts_instruction(_instruction, false, model, _spec, _line), do: model

  defp ts_inputs(spec) do
    counts = spec.dims["a"] ++ spec.dims["b"]
    top = Enum.max(counts)
    low = if spec.index == :usint, do: 0, else: -2

    %{
      "go" => Enum.random(0..1),
      "s0" => Enum.random(low..(top + 1)),
      "s1" => Enum.random(low..(top + 1)),
      "s2" => Enum.random(low..(top + 1))
    }
  end

  defp ts_tupled(elements, dims), do: ay_tupled(ay_listed(elements, dims))

  defp ts_lone(spec, program, scans) do
    model = %{arrays: ts_zeros(spec), inputs: %{}, faults: []}

    Enum.reduce(1..scans, {Runtime.instance(program), model, 0}, fn _, acc ->
      ts_lone_step(:rand.uniform(8), acc, {spec, program})
    end)
  end

  defp ts_lone_step(1, {state, model, now}, {spec, program}) do
    ts_reached(:restarted)
    {Runtime.restart(program, state, :cold), %{model | arrays: ts_zeros(spec)}, now}
  end

  defp ts_lone_step(_scan, {state, model, now}, {spec, program}) do
    inputs = ts_inputs(spec)

    {_outputs, state} =
      Runtime.call(program, state, inputs, %Scan{now: now + 10, first: state.first})

    model = ts_scan(spec, %{model | inputs: inputs})
    source = ts_source_text(spec)
    assert state.faults == model.faults, source

    for array <- ["a", "b"],
        do:
          assert(
            state.env[array] == ts_tupled(model.arrays[array], spec.dims[array]),
            source
          )

    {state, model, now + 10}
  end

  defp ts_latched(false, _coil, model, _at), do: model

  defp ts_latched(true, coil, model, {element, spec, line}) do
    value = ts_latch_value(coil)
    elem(ts_run(model, coil, line, fn -> {true, ts_put(model, element, value, spec)} end), 1)
  end

  defp ts_latch_value(:otl), do: 1
  defp ts_latch_value(_otu), do: 0

  # In a resource, the subscripts and `go` connected to constants: each fault an event of
  # its cycle just after its scan's `{:ran, ...}`.
  defp ts_resource(spec, program, cycles) do
    inputs = ts_inputs(spec)

    text =
      "task fast interval 10 priority 1\nprogram m1 ts with fast\n" <>
        Enum.map_join(inputs, "\n", fn {name, value} -> "m1.#{name} #{value}" end)

    {:ok, config} = Logex.Configuration.compile("c", text, %{"ts" => program})
    model = %{arrays: ts_zeros(spec), inputs: inputs, faults: []}

    Enum.reduce(1..cycles, {Runtime.start(config), model, 0}, fn _, {runtime, model, elapsed} ->
      {runtime, _outputs, events} = Runtime.cycle(runtime, elapsed, %{})
      model = ts_scan(spec, model)
      [{:ran, "fast", "m1", _} | faults] = events
      reached_when(faults != [], :ts_reach, :resource_fault)
      assert faults == Enum.map(model.faults, &{:fault, "fast", "m1", &1})
      assert Runtime.get!(runtime, "m1.a") == ay_listed(model.arrays["a"], spec.dims["a"])
      {runtime, model, 10}
    end)
  end

  # ---- M5-14: arrays of instances ----------------------------------------------------------

  # PLAN M5-14: a program of an array of timers, `lt ton[...]`, of one or two dimensions, an
  # array of counters, `lc ctu[n]` or `lc ctud[n]`, and an array of a user block's
  # instances, `lb gate[n]`, each element run by literal subscripts by a rung of its own on
  # a drawn input, a ctud's element by its two sides; members read and written through a
  # tag subscript, `xic tm[k].dn`, `move cn[k].cv v` and `move 2 cn[k].pv`, and a counter's
  # reset by a literal one, `ote cn[1].r`; over scans of drawn times, restarts, host
  # mistakes and online edits that move an element's preset or change a counter's rung, and
  # in a resource read through `get/2`, against an oracle that knows nothing of logex: each
  # element a scalar instance of its type, IEC's TON, CTU and CTUD and the gate's one-shot
  # restated from the text, and a subscript outside its dimension the instruction's major
  # fault, with the subscript read (decisions 153 and 154).
  @ia_reach [
    :blocked_beside,
    :two_dimensions,
    :timed,
    :done,
    :counted,
    :counted_down,
    :reset,
    :pulsed,
    :read_through_tag,
    :written_through_tag,
    :read_fault,
    :write_fault,
    :restarted,
    :state_refused,
    :preset_moved,
    :edge_blocked,
    :resource_read
  ]

  test "arrays of instances run each element as a scalar instance of its type, alone, across a " <>
         "restart, a host mistake and an edit, and in a resource" do
    :rand.seed(:exsss, {2026, 10, 154})

    for _ <- 1..120 do
      spec = ia_spec()
      program = ia_program(spec)
      ia_lone(spec, program, 14)
      ia_resource(spec, program, 4)
    end

    # Since M6-6's review, 80 more drawn toward a counter edit, a ctud's and no timer's, so
    # that an up side blocked in the scan its down side counts comes up (`:blocked_beside`).
    for _ <- 1..80 do
      spec = %{ia_spec() | t_runs: [], c_kind: "ctud"}
      ia_lone(spec, ia_program(spec), 14)
    end

    assert Process.get(:ia_reach, MapSet.new()) == MapSet.new(@ia_reach)
  end

  defp ia_reached(name), do: reached(:ia_reach, name)

  @ia_gate """
  function_block gate
  var_input  s bool
  var_output q bool
  var e bool
  xic s ons e ote q
  """

  defp ia_gate do
    {:ok, gate} = Logex.compile(@ia_gate, name: "gate")
    gate
  end

  defp ia_spec do
    t_dims = pick([[Enum.random(1..3)], [2, 2]])
    if length(t_dims) == 2, do: ia_reached(:two_dimensions)
    n_c = Enum.random(1..3)
    n_b = Enum.random(1..2)

    t_runs =
      for index <- ts_indexes(t_dims),
          :rand.uniform(3) > 1,
          do: {index, pick(~w(e1 e2 e3)), pick([0, 20, 30, 50])}

    c_kind = pick(["ctu", "ctud"])

    c_runs =
      for i <- 0..(n_c - 1),
          :rand.uniform(3) > 1,
          do: {i, pick(~w(e1 e2 e3)), pick(~w(e1 e2 e3)), pick([1, 2, 3])}

    b_runs = for i <- 0..(n_b - 1), :rand.uniform(4) > 1, do: {i, pick(~w(e1 e2 e3))}

    %{
      t_dims: t_dims,
      n_c: n_c,
      n_b: n_b,
      c_kind: c_kind,
      t_runs: t_runs,
      c_runs: c_runs,
      b_runs: b_runs,
      reads: Enum.take_random([:dn, :acc, :cv, :pv, :reset], Enum.random(1..5))
    }
  end

  defp ia_name(array, index), do: "#{array}[#{Enum.join(index, ",")}]"

  defp ia_tagged(%{t_dims: [_]}), do: "tm[k]"
  defp ia_tagged(%{t_dims: [_, _]}), do: "tm[k,k]"

  # The rungs, in order, each with what it does, its line from 1 after the declarations.
  defp ia_rungs(spec) do
    t =
      for {index, input, pre} <- spec.t_runs,
          do: {{:ton, index, input, pre}, "xic #{input} ton #{ia_name("tm", index)} #{pre}"}

    c =
      Enum.flat_map(spec.c_runs, fn {i, up, down, pre} ->
        [{{:ctu, i, up, pre}, "xic #{up} ctu cn[#{i}] #{pre}"}] ++
          if spec.c_kind == "ctud",
            do: [{{:ctd, i, down, pre}, "xic #{down} ctd cn[#{i}] #{pre}"}],
            else: []
      end)

    b = for {i, input} <- spec.b_runs, do: {{:cal, i, input}, "cal gb[#{i}] #{input} q[#{i}]"}

    reads =
      for read <- spec.reads do
        case read do
          :dn -> {{:read_dn}, "xic #{ia_tagged(spec)}.dn ote r"}
          :acc -> {{:read_acc}, "move #{ia_tagged(spec)}.acc v"}
          :cv -> {{:read_cv}, "move cn[k].cv w"}
          :pv -> {{:write_pv}, "xic e2 move 2 cn[k].pv"}
          :reset -> {{:reset, 0}, "xic e3 ote cn[0].r"}
        end
      end

    t ++ c ++ b ++ reads
  end

  @ia_head 13

  defp ia_text(spec) do
    Enum.join(
      [
        "var_input e1 bool",
        "var_input e2 bool",
        "var_input e3 bool",
        "var_input k dint",
        "var_output r bool",
        "var_output v dint",
        "var_output w dint",
        "var_output z bool",
        "var tm ton[#{Enum.join(spec.t_dims, ",")}]",
        "var cn #{spec.c_kind}[#{spec.n_c}]",
        "var gb gate[#{spec.n_b}]",
        "var q bool[#{spec.n_b}]",
        "xic z ote z"
      ] ++ Enum.map(ia_rungs(spec), &elem(&1, 1)),
      "\n"
    )
  end

  defp ia_program(spec) do
    {:ok, program} = Logex.compile(ia_text(spec), name: "ia", types: [ia_gate()])
    program
  end

  # The oracle's state: each element a map of its members as a scalar instance of its type
  # starts, restated, a preset where an instruction runs it.
  defp ia_start(spec) do
    presets = Map.new(spec.t_runs, fn {index, _, pre} -> {index, pre} end)
    counts = Map.new(spec.c_runs, fn {i, _, _, pre} -> {i, pre} end)

    timer = fn pre ->
      %{"pre" => pre, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => 0}
    end

    counter = &ia_counter(spec.c_kind, &1)

    %{
      lt: Map.new(ts_indexes(spec.t_dims), &{&1, timer.(Map.get(presets, &1, 0))}),
      lc: Map.new(0..(spec.n_c - 1), &{[&1], counter.(Map.get(counts, &1, 0))}),
      lb: Map.new(0..(spec.n_b - 1), &{[&1], %{"s" => 0, "q" => 0, "e" => 0}}),
      q: Map.new(0..(spec.n_b - 1), &{[&1], 0}),
      out: %{"r" => 0, "v" => 0, "w" => 0, "z" => 0},
      faults: []
    }
  end

  defp ia_bit(true), do: 1
  defp ia_bit(false), do: 0

  # IEC's TON with logex's members, restated (docs/naming.md, `ton`).
  defp ia_ton(timer, true, now) do
    limit = max(timer["pre"], 0)
    elapsed = since_enabled(timer["en"], now, timer["last"])
    acc = min(max(timer["acc"], 0) + elapsed, limit)
    reached_when(elapsed > 0, :ia_reach, :timed)
    reached_when(acc == limit, :ia_reach, :done)

    %{
      timer
      | "acc" => acc,
        "dn" => ia_bit(acc == limit),
        "tt" => ia_bit(acc != limit),
        "en" => 1,
        "last" => now
    }
  end

  defp ia_ton(timer, false, now),
    do: %{timer | "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => now}

  # IEC's CTU and CTUD, restated: R before LD before a rising edge, never on a first scan.
  defp ia_count(counter, side, power, first) do
    memory = ct_memory(side)
    edge = power and not first and counter[memory] == 0
    cv = ia_counted(counter, edge, side)
    ia_qualified(%{counter | "cv" => cv, memory => ia_bit(power)})
  end

  # IEC's CTU and CTUD: R, then LD, then an edge.
  defp ia_counted(%{"r" => 1}, _edge, _side) do
    ia_reached(:reset)
    0
  end

  defp ia_counted(%{"ld" => 1} = counter, _edge, _side), do: counter["pv"]

  defp ia_counted(counter, true, :up) do
    ia_reached(:counted)
    counter["cv"] + 1
  end

  defp ia_counted(counter, true, :down) do
    ia_reached(:counted_down)
    counter["cv"] - 1
  end

  defp ia_counted(counter, _edge, _side), do: counter["cv"]

  # A counter's outputs from its count: a ctud's `qu` and `qd`, a ctu's `q`.
  defp ia_qualified(%{"qu" => _} = counter),
    do: %{
      counter
      | "qu" => ia_bit(counter["cv"] >= counter["pv"]),
        "qd" => ia_bit(counter["cv"] <= 0)
    }

  defp ia_qualified(counter), do: %{counter | "q" => ia_bit(counter["cv"] >= counter["pv"])}

  defp ia_counter("ctu", pv),
    do: %{"cu" => 0, "r" => 0, "pv" => pv, "q" => 0, "cv" => 0, "ov" => 0}

  defp ia_counter("ctud", pv),
    do: %{
      "cu" => 0,
      "cd" => 0,
      "r" => 0,
      "ld" => 0,
      "pv" => pv,
      "qu" => 0,
      "qd" => 0,
      "cv" => 0,
      "ov" => 0,
      "un" => 0
    }

  defp ia_fault(symbol, line, read),
    do: %Logex.Fault{
      severity: :major,
      kind: :index_out_of_range,
      instruction: symbol,
      path: nil,
      file: nil,
      line: line,
      read: List.to_tuple(read)
    }

  # A tag-subscripted element's index, `k` once a dimension, and whether it is inside.
  defp ia_at(dims, k) do
    read = for _ <- dims, do: k
    {read, Enum.all?(Enum.zip(read, dims), fn {i, n} -> i >= 0 and i < n end)}
  end

  defp ia_scan(spec, model, inputs, now, first) do
    on = fn input -> inputs[input] == 1 end
    model = %{model | faults: []}

    model =
      ia_rungs(spec)
      |> Enum.with_index(@ia_head + 1)
      |> Enum.reduce(model, fn {{what, _text}, line}, model ->
        ia_rung(what, line, model, {spec, on, inputs, now, first})
      end)

    %{model | faults: Enum.reverse(model.faults)}
  end

  defp ia_rung({:ton, index, input, _pre}, _line, model, {_spec, on, _inputs, now, _first}),
    do: update_in(model, [:lt, index], &ia_ton(&1, on.(input), now))

  defp ia_rung({side, i, input, _pre}, _line, model, {_spec, on, _inputs, _now, first})
       when side in [:ctu, :ctd],
       do:
         update_in(
           model,
           [:lc, [i]],
           &ia_count(&1, ia_side(side), on.(input), first)
         )

  defp ia_rung({:cal, i, input}, _line, model, {_spec, on, _inputs, _now, first}) do
    s = ia_bit(on.(input))
    gate = model.lb[[i]]
    pulse = s == 1 and gate["e"] == 0 and not first
    reached_when(pulse, :ia_reach, :pulsed)
    gate = %{gate | "s" => s, "e" => s, "q" => ia_bit(pulse)}
    model |> put_in([:lb, [i]], gate) |> put_in([:q, [i]], gate["q"])
  end

  defp ia_rung({:read_dn}, line, model, {spec, _on, inputs, _now, _first}),
    do: ia_read_dn(ia_at(spec.t_dims, inputs["k"]), line, model)

  defp ia_rung({:read_acc}, line, model, {spec, _on, inputs, _now, _first}),
    do: ia_read_acc(ia_at(spec.t_dims, inputs["k"]), line, model)

  defp ia_rung({:read_cv}, line, model, {spec, _on, inputs, _now, _first}),
    do: ia_read_cv(ia_at([spec.n_c], inputs["k"]), line, model)

  defp ia_rung({:write_pv}, line, model, {spec, on, inputs, _now, _first}),
    do: ia_write_pv({on.("e2"), ia_at([spec.n_c], inputs["k"])}, line, model)

  defp ia_rung({:reset, i}, _line, model, {_spec, on, _inputs, _now, _first}),
    do: put_in(model, [:lc, [i], "r"], ia_bit(on.("e3")))

  defp ia_side(:ctu), do: :up
  defp ia_side(_ctd), do: :down

  defp ia_read_dn({read, true}, _line, model) do
    ia_reached(:read_through_tag)
    put_in(model, [:out, "r"], model.lt[read]["dn"])
  end

  defp ia_read_dn({read, false}, line, model) do
    ia_reached(:read_fault)
    %{put_in(model, [:out, "r"], 0) | faults: [ia_fault(:xic, line, read) | model.faults]}
  end

  defp ia_read_acc({read, true}, _line, model),
    do: put_in(model, [:out, "v"], model.lt[read]["acc"])

  defp ia_read_acc({read, false}, line, model),
    do: %{model | faults: [ia_fault(:move, line, read) | model.faults]}

  defp ia_read_cv({read, true}, _line, model),
    do: put_in(model, [:out, "w"], model.lc[read]["cv"])

  defp ia_read_cv({read, false}, line, model),
    do: %{model | faults: [ia_fault(:move, line, read) | model.faults]}

  defp ia_write_pv({false, _at}, _line, model), do: model

  defp ia_write_pv({true, {read, true}}, _line, model) do
    ia_reached(:written_through_tag)
    put_in(model, [:lc, read, "pv"], 2)
  end

  defp ia_write_pv({true, {read, false}}, line, model) do
    ia_reached(:write_fault)
    %{model | faults: [ia_fault(:move, line, read) | model.faults]}
  end

  defp ia_tupled(elements, dims), do: ay_tupled(ay_listed(elements, dims))

  defp ia_assert(spec, model, state, outputs) do
    text = ia_text(spec)
    assert state.env["tm"] == ia_tupled(model.lt, spec.t_dims), text
    assert state.env["cn"] == ia_tupled(model.lc, [spec.n_c]), text
    assert state.env["gb"] == ia_tupled(model.lb, [spec.n_b]), text
    assert state.faults == model.faults, text
    assert outputs == model.out, text
  end

  defp ia_inputs(spec) do
    top = Enum.max(spec.t_dims ++ [spec.n_c])

    %{
      "e1" => Enum.random(0..1),
      "e2" => Enum.random(0..1),
      "e3" => pick([0, 0, 1]),
      "k" => Enum.random(-1..top)
    }
  end

  defp ia_lone(spec, program, scans) do
    Enum.reduce(1..scans, {program, Runtime.instance(program), ia_start(spec), spec, 0}, fn _,
                                                                                            acc ->
      ia_lone_step(:rand.uniform(9), acc)
    end)
  end

  defp ia_lone_step(1, {program, state, _model, spec, now}) do
    ia_reached(:restarted)
    {program, Runtime.restart(program, state, :cold), ia_start(spec), spec, now}
  end

  # A state holding an element outside its type is refused, and the state unchanged.
  defp ia_lone_step(2, {program, state, model, spec, now}) do
    ia_reached(:state_refused)
    i = Enum.random(0..(spec.n_c - 1))

    bad = %{
      state
      | env:
          Map.put(
            state.env,
            "cn",
            put_elem(state.env["cn"], i, %{elem(state.env["cn"], i) | "cv" => 5_000_000_000})
          )
    }

    assert_raise ArgumentError, ~r/^state.env holds `cn\[#{i}\].cv` outside its type/, fn ->
      Runtime.call(program, bad, %{}, %Scan{now: now, first: state.first})
    end

    {program, state, model, spec, now}
  end

  defp ia_lone_step(3, {program, state, model, spec, now}),
    do: ia_edit(program, state, model, spec, now)

  defp ia_lone_step(_scan, {program, state, model, spec, now}) do
    dt = pick([1, 5, 10, 20])
    inputs = ia_inputs(spec)

    {outputs, state2} =
      Runtime.call(program, state, inputs, %Scan{now: now + dt, first: state.first})

    model = ia_scan(spec, model, inputs, now + dt, state.first)
    ia_assert(spec, model, state2, outputs)
    {program, state2, model, spec, now + dt}
  end

  # An edit of one element's preset, which a test moves by its path, or of a counter's rung,
  # whose edge memory it blocks by its path; then assembled, the oracle's element updated
  # as the report says.
  defp ia_edit(program, state, model, spec, now),
    do: ia_edited({spec.t_runs, spec.c_runs}, {program, state, model, spec, now})

  defp ia_edited({[{index, input, pre} | rest], _}, {program, state, model, spec, now}) do
    moved = ia_other_preset(pre)
    candidate_spec = %{spec | t_runs: [{index, input, moved} | rest]}
    candidate = ia_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, state, report} = Edit.test(edit, state)
    name = ia_name("tm", index)
    {target, model} = ia_moved(report, name, model, index)
    assert target in [pre, moved, model.lt[index]["pre"]]
    {^candidate, state, _} = Edit.assemble(edit, state)
    {candidate, state, model, candidate_spec, now}
  end

  defp ia_edited({[], [{i, up, down, pre} | rest]}, {program, state, model, spec, now}) do
    changed = ia_other_input(up)
    candidate_spec = %{spec | c_runs: [{i, changed, down, pre} | rest]}
    candidate = ia_program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, state, report} = Edit.test(edit, state)
    assert {:ons_blocked, "cn[#{i}].cu", model.lc[[i]]["cu"]} in report
    ia_reached(:edge_blocked)
    {^candidate, state, _} = Edit.assemble(edit, state)
    # The blocked memory counts no edge at its next run: restated as a first scan's.
    {candidate, state, model, candidate_spec, now}
    |> ia_blocked_scan(i)
  end

  defp ia_edited({[], []}, at), do: at

  defp ia_other_preset(50), do: 20
  defp ia_other_preset(_pre), do: 50

  defp ia_other_input("e1"), do: "e2"
  defp ia_other_input(_up), do: "e1"

  defp ia_moved(report, name, model, index),
    do: ia_preset_moved(for({:preset, ^name, {from, to}} <- report, do: {from, to}), model, index)

  defp ia_preset_moved([{_from, to}], model, index) do
    ia_reached(:preset_moved)
    {to, put_in(model, [:lt, index, "pre"], to)}
  end

  defp ia_preset_moved([], model, index), do: {model.lt[index]["pre"], model}

  # The scan right after a switch that blocked a counter's memory: the counter counts no
  # edge, and every other rung runs as the oracle says; the block dropped by the scan.
  # The block restated as IEC's edge memory already high: the blocked side sees no rising
  # edge at its next run, whatever the other side of a ctud counts in the same scan.
  # (Until M6-6's review it took the counter's net change and undid it where it rose, which
  # missed an up side blocked while the down side counted: `cv` -2 run, -1 restated.)
  defp ia_blocked_scan({program, state, model, spec, now}, i) do
    inputs = ia_inputs(spec)

    {outputs, state2} =
      Runtime.call(program, state, inputs, %Scan{now: now + 10, first: state.first})

    blocked = ia_scan(spec, put_in(model, [:lc, [i], "cu"], 1), inputs, now + 10, state.first)
    free = ia_unreached(fn -> ia_scan(spec, model, inputs, now + 10, state.first) end)
    ia_beside(Enum.map([model, free, blocked], & &1.lc[[i]]["cv"]))
    ia_assert(spec, blocked, state2, outputs)
    assert state2.ons_blocked == []
    {program, state2, blocked, spec, now + 10}
  end

  # Reached where the blocked up side would have counted while the counter's net change
  # unblocked is none or down, its down side counting in the same scan: the case a reading
  # of the net change misses.
  defp ia_beside([before, free, blocked]) when free > blocked and free <= before,
    do: ia_reached(:blocked_beside)

  defp ia_beside(_counts), do: :ok

  # The scan as it would have run unblocked, which no run made: what it reaches is no reach.
  defp ia_unreached(scan) do
    reach = Process.get(:ia_reach, MapSet.new())
    model = scan.()
    Process.put(:ia_reach, reach)
    model
  end

  # In a resource, the inputs connected to constants and each member read by its path.
  defp ia_resource(spec, program, cycles) do
    inputs = ia_inputs(spec)

    text =
      "task fast interval 10 priority 1\nprogram m1 ia with fast\n" <>
        Enum.map_join(inputs, "\n", fn {name, value} -> "m1.#{name} #{value}" end)

    {:ok, config} = Logex.Configuration.compile("c", text, %{"ia" => program})

    Enum.reduce(0..(cycles - 1), {Runtime.start(config), ia_start(spec), true}, fn n,
                                                                                   {runtime,
                                                                                    model, first} ->
      {runtime, _outputs, events} = Runtime.cycle(runtime, min(n, 1) * 10, %{})
      model = ia_scan(spec, model, inputs, n * 10, first)

      assert [{:ran, "fast", "m1", n * 10} | Enum.map(model.faults, &{:fault, "fast", "m1", &1})] ==
               events

      ia_reached(:resource_read)

      for {index, timer} <- model.lt do
        assert Runtime.get!(runtime, "m1.#{ia_name("tm", index)}.acc") == timer["acc"]
      end

      for {[i], counter} <- model.lc do
        assert Runtime.get!(runtime, "m1.cn[#{i}].cv") == counter["cv"]
      end

      for {[i], gate} <- model.lb do
        assert Runtime.get!(runtime, "m1.gb[#{i}].q") == gate["q"]
      end

      {runtime, model, false}
    end)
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
    # reading at a round's end, once its writes are made (`Logex.Runner`'s delivered/5 on
    # its stack), answers no time, and every reading after it, `{test, :bad_time}`.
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
      Enum.any?(frames, &match?({Logex.Runner, :delivered, 5, _at}, &1))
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
  # both, the way out once, at line 2 (provisional, `PLAN.md`'s RV-29). RV-29's review:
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

    crash_under_test(
      checked(consumed(reconfigured(put_in(w.draws.running, running), config))),
      step
    )
  end

  defp edited(w, step, {config, rt, report}, reply) do
    assert reply == {:ok, report}
    reach(step, true)
    running = stepped_to(step == :assemble, w.draws)
    w = %{w | edit: nil, rt: rt, expect: [{:edit, step, report}]}
    checked(consumed(reconfigured(put_in(w.draws.running, running), config)))
  end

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

  # Its time limit 300 s, as the runner walk's (M6-8's review).
  @tag :tmp_dir
  @tag timeout: 300_000
  test "the runner's store across every end and start: each warm start the last write, a " <>
         "cold one none, a failed write none, and a changed configuration's drops",
       %{tmp_dir: dir} do
    Logex.ApiContractTest.RunnerWalk.life_walks(dir)
  end
end

defmodule Logex.ApiContractTest.CrossTypeWalk do
  @moduledoc """
  M5-15: the walks' cross-type reach (PLAN.md "M5-15 · The contract walk's cross-type
  reach", `docs/organisation.md` §4.12). Each item of Milestone 5 extended the walks with
  its own type's rules; this module draws the types together, a module of its own so that
  it runs beside the others.

  - Every ordered pair of the fifteen elementary types through `move`, each meeting by
    Ed 3 Figure 11 or refused naming its conversion; every one of the 182 conversions and
    truncations given a source of each type and a destination of each type, taking exactly
    the sources Figure 11 widens into its `from` type and its own destination, each refusal
    in its words; `add` and `and` over every pair, taking exactly their class; and a
    connection of each type into a var_input and out of a var_output of each other type,
    widening by Figure 11 or refused naming its conversion (decision 159).
  - Programs that mix every type: two to four types drawn from the fifteen, each a
    var_input, a var_output and an array of one or two dimensions, an initial value or list
    now and then, a var_input array of another type, a typed counter's array and a long
    timer's array, and a block whose var_input and var_output widen; their rungs move,
    convert, truncate, add and mask across the types, each operand a tag, an element by
    literal or tag subscripts, a member of an element of an instance array, a bit by a
    literal or a tag number, or a literal; over scans, a host's mistakes, restarts and
    edits that keep every value, report a changed initial value, or change a type, which
    accept refuses; and in a resource whose globals are each of a type Figure 11 widens
    into the program's or from it (decision 159), located, a real array among them. Each
    input is given its type's values either side of its edges, and junk, `1.0` a real's
    value and junk for every other type, each judged by the host's rule restated.

  The oracles know nothing of logex: each type's range, Figure 11, the wrap, the binary
  transfer, IEEE 754's rounding, IEC's CTU and CTD and TON in nanoseconds, the index and
  bit faults and the host's rule for each type's input, restated here. The walk repeats
  exactly from a fresh process, and asserts its reach: every type read, written, held in
  an element, given by a host and refused from one, and at a point; every family of
  conversion; and each fault, edit and host refusal.
  """
  use ExUnit.Case, async: true

  # Decision 264: the draws, the functions that draw a program, an input, a step or a
  # fault at random, or write a drawn program as text, which alone may hold a `case`,
  # `cond`, `if`, `unless`, `with` or `&&`; every other function, each oracle and the
  # harness that compares it with logex, is clauses (`clauses_test.exs`).
  @draws ~w(
    added conversion host initial_change inputs points program rung shifted step
    type_change
  )a

  @doc false
  def draws, do: @draws

  alias Logex.{Edit, Runtime, Scan}
  alias Logex.Configuration.Edit, as: ConfigEdit

  @types ~w(bool sint int dint lint usint uint udint ulint byte word dword lword real lreal)a

  # IEC's widths (Ed 3 Table 10), restated.
  @signed %{sint: 8, int: 16, dint: 32, lint: 64}
  @unsigned %{usint: 8, uint: 16, udint: 32, ulint: 64}
  @bit_strings %{byte: 8, word: 16, dword: 32, lword: 64}
  @reals [:real, :lreal]

  # Ed 3 Figure 11's "i" cells, restated as its edges; a type widens into every type its
  # edges reach.
  @figure_11 %{
    bool: [:byte],
    byte: [:word],
    word: [:dword],
    dword: [:lword],
    lword: [],
    sint: [:int],
    int: [:dint, :real],
    dint: [:lint, :lreal],
    lint: [],
    usint: [:uint, :int],
    uint: [:udint, :dint, :real],
    udint: [:ulint, :lint, :lreal],
    ulint: [],
    real: [:lreal],
    lreal: []
  }

  # IEEE 754's binary32 and binary64 limits, restated: a single's largest finite value and
  # its smallest normal one, the least magnitude that rounds to a single's infinity, and a
  # double's largest and smallest normal.
  @single_max 3.4028234663852886e38
  @single_min 1.1754943508222875e-38
  @single_past 3.4028235677973366e38
  @double_max 1.7976931348623157e308
  @double_min 2.2250738585072014e-308

  defp pick(list), do: Enum.at(list, :rand.uniform(length(list)) - 1)

  defp reached(name),
    do: Process.put(:xt_reach, MapSet.put(Process.get(:xt_reach, MapSet.new()), name))

  # The oracle's clauses, never conditionals (M5-15's review): a reach where it holds.
  defp reached_when(true, name), do: reached(name)
  defp reached_when(false, _name), do: :ok

  # ---- the types, restated ---------------------------------------------------------------

  defp family(:bool), do: :bool
  defp family(type) when is_map_key(@signed, type), do: :integer
  defp family(type) when is_map_key(@unsigned, type), do: :integer
  defp family(type) when is_map_key(@bit_strings, type), do: :bit_string
  defp family(type) when type in @reals, do: :real

  defp width(:bool), do: 1
  defp width(type) when is_map_key(@signed, type), do: @signed[type]
  defp width(type) when is_map_key(@unsigned, type), do: @unsigned[type]
  defp width(type) when is_map_key(@bit_strings, type), do: @bit_strings[type]

  defp low(type) when is_map_key(@signed, type), do: -Integer.pow(2, @signed[type] - 1)
  defp low(_type), do: 0

  defp high(type) when is_map_key(@signed, type), do: Integer.pow(2, @signed[type] - 1) - 1
  defp high(type), do: Integer.pow(2, width(type)) - 1

  defp in_range?(type, value), do: value >= low(type) and value <= high(type)

  defp zero(type) when type in @reals, do: 0.0
  defp zero(_type), do: 0

  defp wider(type), do: closure([type], [type])

  defp closure([], seen), do: Enum.filter(@types, &(&1 in seen))

  defp closure([type | rest], seen) do
    new = Enum.reject(@figure_11[type], &(&1 in seen))
    closure(new ++ rest, seen ++ new)
  end

  defp widens?(from, to), do: to in wider(from)

  defp article(type) when type in [:sint, :int, :lint, :lword, :lreal], do: "an"
  defp article(_type), do: "a"

  defp a(type), do: "#{article(type)} #{type}"

  # The conversions IEC and logex name: between two integers or bit strings, between a
  # real and an integer or the other real, and the truncations of a real into an integer.
  defp conversion?(from, to) when from == to, do: false
  defp conversion?(from, to), do: convertible?(family(from), family(to))

  defp convertible?(f, t) when f in [:integer, :bit_string] and t in [:integer, :bit_string],
    do: true

  defp convertible?(:real, t) when t in [:integer, :real], do: true
  defp convertible?(:integer, :real), do: true
  defp convertible?(_f, _t), do: false

  defp conversions,
    do:
      for(
        from <- @types,
        to <- @types,
        conversion?(from, to),
        do: {"#{from}_to_#{to}", from, to, false}
      ) ++
        for(
          from <- @reals,
          to <- @types,
          family(to) == :integer,
          do: {"#{from}_trunc_#{to}", from, to, true}
        )

  # ---- every pair, from source -----------------------------------------------------------

  defp compiled(source), do: diagnosed(Logex.compile(source, name: "p"))

  defp diagnosed({:ok, _compiled}), do: :ok
  defp diagnosed({:error, diagnostics}), do: Enum.map(diagnostics, &{&1.line, &1.message})

  # M5-15's review: a user block's member, which logic outside its block only reads, is a
  # source of `not` and the shifts in its own type, for every pair Figure 11 widens, an
  # integer into an integer and a bool or a bit string into a bit string, restated by
  # decisions 214 and 165, where until then it computed in the destination's.
  test "a user block's member is inverted, shifted and rotated in its own width, every pair" do
    for from <- @types,
        to <- @types,
        from != to,
        widens?(from, to),
        family(to) in [:integer, :bit_string],
        family(from) in mask_class(family(to)) do
      {:ok, block} =
        Logex.compile(
          "function_block mb\nvar_input i #{from}\nvar_output o #{from}\nmove i o",
          name: "mb"
        )

      {:ok, program} =
        Logex.compile(
          "var b mb\nvar_input x #{from}\nvar_output z #{from}\nvar_output n #{to}\n" <>
            "var_output l #{to}\nvar_output r #{to}\nvar_output q #{to}\ncal b x z\n" <>
            "not b.o n\nshl b.o 1 l\nrol b.o 1 r\nshr b.o #{width(from)} q",
          name: "p",
          types: [block]
        )

      for x <- Enum.uniq([low(from), high(from), 1]) do
        {outputs, _state} =
          Runtime.call(program, Runtime.instance(program), %{"x" => x}, %Scan{now: 1, first: true})

        assert outputs == %{
                 "z" => x,
                 "n" => valued(from, ones(from) - pattern(from, x)),
                 "l" => elem(shift(:shl, from, x, 1), 1),
                 "r" => elem(shift(:rol, from, x, 1), 1),
                 "q" => 0
               },
               "#{from} into #{to}, #{x}"
      end
    end
  end

  test "every pair of types meets by Figure 11 or is refused naming its conversion: " <>
         "a move, each conversion's two slots, add's and and's class, and a connection" do
    for from <- @types, to <- @types, from != to do
      assert compiled("var_input x #{from}\nvar_output y #{to}\nmove x y") == moved(from, to)
    end

    assert length(conversions()) == 182

    for {word, from, to, truncates} <- conversions(), type <- @types do
      assert compiled("var_input x #{type}\nvar_output y #{to}\n#{word} x y") ==
               read_by(word, from, to, truncates, type)

      assert compiled("var_input x #{from}\nvar_output y #{type}\n#{word} x y") ==
               written_by(word, from, to, truncates, type)
    end

    for from <- @types, to <- @types do
      assert compiled("var_input x #{from}\nvar_output y #{to}\nadd x 1 y") == :ok ==
               added?(family(from), family(to), widens?(from, to))

      assert compiled("var_input x #{from}\nvar_output y #{to}\nand x 1 y") == :ok ==
               masked?(family(from), family(to), widens?(from, to))
    end

    # Decision 159: a connection widens by Figure 11, into a var_input from its global and
    # out of a var_output into its global, and converts nothing.
    for type <- @types do
      {:ok, program} =
        Logex.compile("var_input x #{type}\nvar_output y #{type}\nmove x y", name: "q")

      for global <- @types, global != type do
        assert connected(program, global, "  m1.x gx") ==
                 connection(widens?(global, type), {"m1.x", type}, global)

        assert connected(program, global, "  m1.x 0\n  m1.y gx") ==
                 connection(widens?(type, global), {"m1.y", type}, {global, :out})
      end
    end
  end

  defp connected(program, global, lines) do
    text =
      "task fast interval 10 priority 1\nvar_global gx #{global}\nprogram m1 q with fast\n#{lines}\n"

    diagnosed(Logex.Configuration.compile("c", text, %{"q" => program}))
  end

  defp connection(true, _member, _global), do: :ok

  defp connection(false, {member, type}, {global, :out}),
    do: [
      {5,
       "`#{member}` is #{a(type)}, but `gx` is #{a(global)} (line 2)" <>
         connection_hint(conversion?(type, global), type, global)}
    ]

  defp connection(false, {member, type}, global),
    do: [
      {4,
       "`#{member}` is #{a(type)}, but `gx` is #{a(global)} (line 2)" <>
         connection_hint(conversion?(global, type), global, type)}
    ]

  defp connection_hint(true, from, to),
    do:
      ": #{a(from)} does not widen into #{a(to)}, and a connection converts nothing: convert it inside the program, with `#{from}_to_#{to}`"

  defp connection_hint(false, _from, _to), do: ""

  defp moved(from, to), do: moved(widens?(from, to), from, to)

  defp moved(true, _from, _to), do: :ok

  defp moved(false, from, to),
    do: [
      {3,
       "`move` writes `x`, #{a(from)}, into `y`, #{a(to)}: #{a(from)} does not widen into " <>
         "#{a(to)}, " <> moved_hint(conversion?(from, to), from, to)}
    ]

  defp moved_hint(true, from, to), do: "so convert it with `#{from}_to_#{to}`"
  defp moved_hint(false, _from, _to), do: "and logex has no conversion between them"

  defp read_by(word, from, to, truncates, type),
    do: read_by(widens?(type, from), {word, from, to, truncates, type})

  defp read_by(true, _conversion), do: :ok

  defp read_by(false, {word, from, to, truncates, type}),
    do: [
      {3,
       "`#{word}` reads #{a(from)}, but `x` is #{a(type)} (declared on line 1)" <>
         read_hint(truncates, type, to)}
    ]

  # A truncation's source of the other real is told the truncation that does the whole
  # job, and any other source the conversion from it, or `move` where it is the type the
  # instruction writes (decision 148).
  defp read_hint(true, type, to) when type in @reals, do: ": use `#{type}_trunc_#{to}`"
  defp read_hint(_truncates, type, to), do: hint(conversion?(type, to), type, to)

  defp written_by(_word, _from, to, _truncates, to), do: :ok

  defp written_by(word, from, to, truncates, type),
    do: [
      {3,
       "`#{word}` writes #{a(to)}, but `y` is #{a(type)} (declared on line 2)" <>
         written_hint({truncates, to}, from, type)}
    ]

  # A truncation's destination of another integer type is told the truncation into it, and
  # since decision 260 one of a real type that a truncation writes an integer: to declare
  # it the type the truncation writes, or to keep the real with `move`, or where the
  # truncation's real does not widen into it the conversion that does.
  defp written_hint({true, to}, from, type) when type in @reals,
    do:
      ": a truncation writes an integer, so declare `y` #{a(to)}, or use " <>
        "`#{kept_real(widens?(from, type), from, type)}` to keep the real"

  defp written_hint({true, _to}, from, type) when type != :bool,
    do: written_truncation(family(type), from, type)

  defp written_hint({true, _to}, _from, _type), do: ""
  defp written_hint({false, _to}, from, type), do: hint(conversion?(from, type), from, type)

  defp kept_real(true, _from, _type), do: "move"
  defp kept_real(false, from, type), do: "#{from}_to_#{type}"

  defp written_truncation(:integer, from, type), do: ": use `#{from}_trunc_#{type}`"
  defp written_truncation(_bits, from, type), do: hint(conversion?(from, type), from, type)

  defp hint(true, from, to), do: ": use `#{from}_to_#{to}`"
  defp hint(false, same, same), do: ": use `move`"
  defp hint(false, _from, _to), do: ""

  # `add` computes in a number's type, its sources widening into it; `and` in a bool's, a
  # bit string's or an integer's, its sources of that class widening into it.
  defp added?(f, t, widens) when f in [:integer, :real] and t in [:integer, :real], do: widens
  defp added?(_f, _t, _widens), do: false

  defp masked?(f, t, widens) when f in [:bool, :bit_string] and t in [:bool, :bit_string],
    do: widens

  defp masked?(:integer, :integer, widens), do: widens
  defp masked?(_f, _t, _widens), do: false

  # ---- the programs ----------------------------------------------------------------------

  # What the walk must be seen to do, at least once each.
  @reach for(
           type <- @types,
           what <- [:read, :written, :element, :host_taken, :host_refused, :point, :edge],
           do: {what, type}
         ) ++
           for(
             pair <- [
               {:integer, :integer},
               {:integer, :bit_string},
               {:bit_string, :integer},
               {:bit_string, :bit_string},
               {:integer, :real},
               {:real, :integer},
               {:real, :real},
               :truncated
             ],
             do: {:conversion, pair}
           ) ++
           [
             :wrapped,
             :saturated,
             :rounded,
             :widened_move,
             :tag_subscript,
             :two_dimensions,
             :element_bit,
             :tag_bit,
             :member_through_tag,
             :index_fault,
             :bit_fault,
             :contact_fault,
             :ote_false_fault,
             :counted,
             :counter_limit,
             :loaded,
             :long_timed,
             :long_done,
             :called,
             :restarted,
             :edit_kept,
             :edit_initial,
             {:edit_refused, :scalar},
             {:edit_refused, :array},
             {:edit_refused, :instances},
             {:edit_refused, :global},
             :global_initial,
             :host_array_shape,
             :host_element_key,
             :host_element_outside,
             :host_whole_and_element,
             :host_not_input,
             :resource_widened,
             :resource_event,
             :repeated,
             # M5-15's review: the rules its first draws met only by chance or never.
             :rounded_into_real,
             :tie_rounded_up,
             :not_wider,
             :shift_wider,
             :rotated,
             :negative_count,
             :member_high_bit,
             :block_member_bit,
             :element_out_into_real,
             :elements_out
           ]

  @counters ~w(ctd_int ctd_udint ctu_int ctu_udint)

  # A long timer's presets, in ns, some with bits set above 31, 2^32 and 2^40 ms among
  # them, and the largest whole number of milliseconds a lint holds (M5-15's review).
  @timer_presets [
    0,
    2_000_000,
    5_000_000,
    1_500_000,
    4_294_967_296_000_000,
    1_099_511_627_776_000_000,
    9_223_372_036_854_000_000
  ]

  defp counted_type("ctd_int"), do: :int
  defp counted_type("ctu_int"), do: :int
  defp counted_type(_udint), do: :udint

  defp counter_side("ctd" <> _), do: :down
  defp counter_side("ctu" <> _), do: :up

  # At 400 programs every atom is reached at this seed and at each of {n, 10, 515}, n from 1
  # to 10, in about 2 s; the rarest, a saturation, given a sum near a real's top now and
  # then (`near_top/1`), is met some 15 times a run.
  test "programs that mix every type run as each type's rules restated: every scan's " <>
         "outputs, instances and faults exact, alone, across a host's mistakes, restarts " <>
         "and edits, and in a resource whose globals widen, repeating from a fresh process" do
    log = walks({2026, 10, 515}, 400)

    fresh = Task.async(fn -> walks({2026, 10, 515}, 12) end) |> Task.await(120_000)
    assert fresh == Enum.take(log, 12)
    reached(:repeated)

    assert MapSet.difference(MapSet.new(@reach), Process.get(:xt_reach, MapSet.new())) ==
             MapSet.new()

    assert MapSet.subset?(Process.get(:xt_reach), MapSet.new(@reach))
  end

  defp walks(seed, n) do
    :rand.seed(:exsss, seed)

    for _ <- 1..n do
      spec = spec()
      program = program(spec)
      lone = lone(spec, program, 12)
      lone ++ resource(spec, program, 4)
    end
  end

  # ---- a draw ----------------------------------------------------------------------------

  defp spec do
    types = Enum.take_random(@types, Enum.random(2..4))
    ks = Enum.to_list(0..(length(types) - 1))
    dims = Map.new(ks, &{&1, pick([[2], [3], [2, 2]])})
    block_in = pick(@types -- [:bool])

    spec = %{
      types: Map.new(Enum.with_index(types), fn {type, k} -> {k, type} end),
      ks: ks,
      dims: dims,
      y_init: Map.new(ks, &{&1, pick([nil, nil, :drawn])}),
      a_init: Map.new(ks, &{&1, pick([nil, nil, :drawn])}),
      xa: {pick(@types), pick([2, 3])},
      counter: pick(@counters),
      c_pre: pick([1, 2, 3]),
      timer: "ton_ltime",
      t_pre: pick(@timer_presets),
      block: {block_in, pick(wider(block_in))}
    }

    spec = %{
      spec
      | y_init: Map.new(spec.y_init, fn {k, i} -> {k, initial_drawn(i, spec.types[k])} end),
        a_init:
          Map.new(spec.a_init, fn {k, i} ->
            {k, initial_list(i, spec.types[k], Enum.product(dims[k]))}
          end)
    }

    Map.put(spec, :rungs, rungs(spec, Enum.random(3..8)))
  end

  # One `cal` runs an instance, so a draw keeps the first.
  defp rungs(spec, n) do
    {calls, others} =
      for(_ <- 1..n, do: rung(spec))
      |> Enum.with_index()
      |> Enum.split_with(&match?({{nil, {:cal, _, _}, nil}, _}, &1))

    (Enum.take(calls, 1) ++ others) |> Enum.sort_by(&elem(&1, 1)) |> Enum.map(&elem(&1, 0))
  end

  defp initial_drawn(nil, _type), do: nil
  defp initial_drawn(:drawn, type), do: literal(type)

  defp initial_list(nil, _type, _n), do: nil
  defp initial_list(:drawn, type, n), do: for(_ <- 1..n, do: literal(type))

  # A literal of a type, with its spelling: a nonnegative integer now and then based, a
  # real one as Float.to_string/1 writes it, which the lexer reads back as written.
  @real_literals %{
    real: [0.0, 1.5, -2.5, 0.1, 3.0e38, -3.0e38, 1.0e-30, 16_777_216, 7, -3, 0.5, 1.2e-38],
    lreal: [0.0, 0.1, 1.0e308, -1.0e308, 1.0e-300, 2.5, 7, -3, 9_007_199_254_740_992]
  }

  defp literal(type) when type in @reals, do: spelled(pick(@real_literals[type]))

  defp literal(type),
    do: spelled(pick(Enum.uniq([0, 1, low(type), high(type), div(high(type), 3)])))

  defp spelled(value) when is_float(value), do: {:lit, value, Float.to_string(value)}

  defp spelled(value) when value > 1,
    do: {:lit, value, pick([Integer.to_string(value), "16##{Integer.to_string(value, 16)}"])}

  defp spelled(value), do: {:lit, value, Integer.to_string(value)}

  # An element's subscripts: each a literal within its dimension or the tag `s`.
  defp subscripts(dims),
    do: for(n <- dims, do: pick([{:lit, Enum.random(0..(n - 1))}, {:tag, "s"}]))

  defp member(instance), do: pick([{:lit, 0}, {:lit, 1}, {:tag, "s"}]) |> then(&{instance, &1})

  # The operands a rung may read, each with its type, drawn afresh: the inputs, the
  # outputs, their arrays' elements, the var_input array's, the instances' members, the
  # bits of each integer or bit string among them, by a literal or a tag number.
  defp readables(spec) do
    scalars =
      Enum.flat_map(spec.ks, fn k ->
        type = spec.types[k]

        [
          {{:tag, "x#{k}"}, type},
          {{:tag, "y#{k}"}, type},
          {{:el, "a#{k}", subscripts(spec.dims[k])}, type}
        ]
      end) ++
        [
          {{:el, "xa", subscripts([elem(spec.xa, 1)])}, elem(spec.xa, 0)},
          {{:tag, "g"}, :bool},
          {{:tag, "s"}, :sint},
          {mem(member("c"), "cv"), counted_type(spec.counter)},
          {mem(member("c"), "q"), :bool},
          {mem(member("t"), "acc"), :lint},
          {mem(member("t"), "pre"), :lint},
          {mem(member("t"), "dn"), :bool},
          {{:smem, "b", "o"}, elem(spec.block, 1)},
          {{:smem, "b", "w"}, :lword}
        ]

    scalars ++ bits(scalars) ++ high_bits()
  end

  # A bit above 31 of a long timer's preset and of the block's `w`, drawn every time.
  defp high_bits,
    do: [
      {{:bit, mem(member("t"), "pre"), {:lit, Enum.random(32..63)}}, :bool},
      {{:bit, {:smem, "b", "w"}, {:lit, Enum.random(32..63)}}, :bool}
    ]

  defp mem({instance, sub}, name), do: {:mem, instance, sub, name}

  defp bits(operands),
    do:
      for(
        {operand, type} <- operands,
        family(type) in [:integer, :bit_string],
        :rand.uniform(3) == 1,
        do:
          {{:bit, operand, pick([{:lit, Enum.random(0..(width(type) - 1))}, {:tag, "s"}])}, :bool}
      )

  # The operands a rung may write: the outputs, their arrays' elements, a counter's preset,
  # the flags, and the bits of each integer or bit string among them.
  defp writables(spec) do
    whole =
      Enum.flat_map(spec.ks, fn k ->
        type = spec.types[k]
        [{{:tag, "y#{k}"}, type}, {{:el, "a#{k}", subscripts(spec.dims[k])}, type}]
      end) ++
        [{mem(member("c"), "pv"), counted_type(spec.counter)}] ++
        for(i <- 0..2, do: {{:tag, "ok#{i}"}, :bool})

    whole ++ bits(Enum.reject(whole, &match?({{:mem, _, _, _}, _}, &1)))
  end

  defp rung(spec) do
    contact = pick([nil, nil, {:xic, {:tag, "g"}}, {:xio, {:tag, "g"}}, :bool])
    contact = contact(contact, spec)

    case :rand.uniform(8) do
      1 -> {contact, nil, coil(spec)}
      2 -> {contact, conversion(spec), flag()}
      3 -> {contact, conversion(spec), flag()}
      4 -> {contact, added(spec), flag()}
      5 -> {contact, masked(spec), flag()}
      6 -> {nil, called(spec), nil}
      7 -> {contact, shifted(spec), flag()}
      _ -> {contact, moved_drawn(spec), flag()}
    end
  end

  defp contact(:bool, spec) do
    {operand, :bool} = pick(for {_operand, :bool} = r <- readables(spec), do: r)
    {pick([:xic, :xio]), operand}
  end

  defp contact(contact, _spec), do: contact

  defp flag, do: pick([nil, {:ote, {:tag, "ok#{Enum.random(0..2)}"}}])

  defp coil(spec) do
    {operand, :bool} = pick(for {_operand, :bool} = w <- writables(spec), do: w)
    {pick([:ote, :ote, :otl, :otu]), operand}
  end

  defp sources(spec, into, rule) do
    tags = for {operand, type} <- readables(spec), rule.(type), do: operand
    [literal(into) | tags]
  end

  defp moved_drawn(spec) do
    {to, type} = pick(writables(spec))
    {:move, pick(sources(spec, type, &widens?(&1, type))), to}
  end

  defp conversion(spec) do
    sources = for {_o, t} = r <- readables(spec), t != :bool, do: r
    inputs = Enum.filter(sources, &input?/1)
    {from, source} = pick(sources ++ inputs ++ inputs)
    into = Enum.uniq(for {_o, t} <- writables(spec), do: t)

    case for({_w, f, t, _tr} = c <- conversions(), widens?(source, f), t in into, do: c) do
      [] ->
        moved_drawn(spec)

      candidates ->
        {word, f, t, truncates} = pick(candidates)
        {to, ^t} = pick(for {_o, ^t} = w <- writables(spec), do: w)
        {:conv, word, {f, t, truncates}, from, to}
    end
  end

  defp added(spec) do
    case for {_o, t} = w <- writables(spec), family(t) in [:integer, :real], do: w do
      [] ->
        moved_drawn(spec)

      numbers ->
        {to, type} = pick(numbers)
        rule = &(family(&1) in [:integer, :real] and widens?(&1, type))
        sources = sources(spec, type, rule) ++ near_top(type) ++ near_top(type) ++ near_top(type)
        {:add, pick(sources), pick(sources), to}
    end
  end

  # A sum into a real now and then near its type's largest magnitude, so that it saturates.
  defp near_top(:real), do: [spelled(pick([3.0e38, -3.0e38]))]
  defp near_top(:lreal), do: [spelled(pick([1.0e308, -1.0e308]))]
  defp near_top(_integer), do: []

  defp masked(spec) do
    {to, type} = pick(for {_o, t} = w <- writables(spec), t not in @reals, do: w)
    class = mask_class(family(type))
    rule = &(family(&1) in class and widens?(&1, type))
    op = pick([:and, :or, :xor])
    {op, pick(sources(spec, type, rule)), pick(sources(spec, type, rule)), to}
  end

  defp mask_class(:integer), do: [:integer]
  defp mask_class(_bits), do: [:bool, :bit_string]

  # `not` or a shift into an integer or a bit string, its source of that class widening
  # into it, now and then narrower (decision 214), and a shift's count a literal about the
  # source's width or an integer tag, `s` among them, which may be negative (decision 165).
  defp shifted(spec) do
    {to, type} =
      pick(for {_o, t} = w <- writables(spec), family(t) in [:integer, :bit_string], do: w)

    class = mask_class(family(type))
    narrower = for {o, t} <- readables(spec), family(t) in class, widens?(t, type), do: o
    wider = Enum.filter(narrower, &narrower?(&1, type, spec))
    members = Enum.filter(wider, &match?({:smem, _, _}, &1))
    from = pick([literal(type) | narrower ++ wider ++ members ++ members ++ members])

    case pick([:not, :shl, :shr, :rol, :ror]) do
      :not ->
        {:not, from, to}

      op ->
        w = width(type_of(from, spec) || type)

        counts =
          for(n <- Enum.uniq([0, 1, 3, w - 1, w, w + 1]), do: {:lit, n, Integer.to_string(n)}) ++
            for {o, t} <- readables(spec), family(t) == :integer, do: o

        {op, from, pick(counts), to}
    end
  end

  defp narrower?(operand, type, spec), do: type_of(operand, spec) not in [nil, type]

  # An input, which every scan draws afresh, a tie or an integer no single holds among its
  # values: so a conversion reads one three times as often as any other source.
  defp input?({{:tag, "x" <> _}, _type}), do: true
  defp input?({{:el, "xa", _}, _type}), do: true
  defp input?(_source), do: false

  # A `cal` of the block, its var_input from a tag that widens into it and its var_output
  # into one it widens into, each a scalar or an element by literal subscripts.
  defp called(spec) do
    {i, o} = spec.block

    from =
      pick([
        literal(i)
        | for({operand, type} <- readables(spec), formal?(operand), widens?(type, i), do: operand)
      ])

    to =
      pick([
        {:tag, "zo"}
        | for({operand, type} <- writables(spec), formal?(operand), widens?(o, type), do: operand)
      ])

    {:cal, from, to}
  end

  defp formal?({:el, _array, subs}), do: Enum.all?(subs, &match?({:lit, _}, &1))
  defp formal?({:tag, _tag}), do: true
  defp formal?(_member_or_bit), do: false

  # ---- the text --------------------------------------------------------------------------

  # The block's `w`, an lword of bits set above 31 and below, which a rung reads by bit as a
  # scalar instance's member (M5-15's review).
  @block_w 0xF0F0_F0F0_0F0F_0F0F

  defp block_text({i, o}),
    do:
      "function_block mixb\nvar_input i #{i}\nvar_output o #{o}#{block_o_text(o)}\n" <>
        "var_output w lword 16#f0f0_f0f0_0f0f_0f0f\nmove i o"

  # The block's `o` starts at its type's largest value, an integer's or a bit string's, so
  # that a rung that shifts it before any `cal` shifts bits out (M5-15's review).
  defp block_o_text(o) when o in @reals, do: ""
  defp block_o_text(o), do: " #{high(o)}"

  defp block_o(o) when o in @reals, do: zero(o)
  defp block_o(o), do: high(o)

  defp declarations(spec) do
    {xa_type, xa_n} = spec.xa

    ["var_input g bool", "var_input h bool", "var_input s sint"] ++
      for(k <- spec.ks, do: "var_input x#{k} #{spec.types[k]}") ++
      ["var_input xa #{xa_type}[#{xa_n}]"] ++
      for(k <- spec.ks, do: "var_output y#{k} #{spec.types[k]}#{init_text(spec.y_init[k])}") ++
      for(
        k <- spec.ks,
        do:
          "var_output a#{k} #{spec.types[k]}[#{Enum.join(spec.dims[k], ",")}]" <>
            list_text(spec.a_init[k])
      ) ++
      for(i <- 0..2, do: "var_output ok#{i} bool") ++
      ["var_output zo #{elem(spec.block, 1)}", "var_output zw lword"] ++
      ["var c #{spec.counter}[2]", "var t #{spec.timer}[2]", "var b mixb"]
  end

  defp init_text(nil), do: ""
  defp init_text({:lit, _value, text}), do: " " <> text

  defp list_text(nil), do: ""
  defp list_text(list), do: Enum.map_join(list, "", &init_text/1)

  defp fixed(spec) do
    input = %{down: "ld", up: "r"}[counter_side(spec.counter)]

    [
      "xic h ote c[0].#{input}",
      "xic g #{%{down: "ctd", up: "ctu"}[counter_side(spec.counter)]} c[0] #{spec.c_pre}",
      "xic g ton t[1] #{timer_preset(spec)}"
    ]
  end

  defp timer_preset(%{timer: "ton_ltime", t_pre: pre}), do: pre
  defp timer_preset(%{timer: "ton", t_pre: pre}), do: min(div(pre, 1_000_000), 2_147_483_647)

  defp head(spec), do: length(declarations(spec)) + length(fixed(spec))

  defp text(spec),
    do: Enum.join(declarations(spec) ++ fixed(spec) ++ Enum.map(spec.rungs, &rung_text/1), "\n")

  defp rung_text({contact, instruction, coil}),
    do:
      Enum.join(
        contact_text(contact) ++ instruction_text(instruction) ++ contact_text(coil),
        " "
      )

  defp contact_text(nil), do: []
  defp contact_text({op, operand}), do: ["#{op} #{name(operand)}"]

  defp instruction_text(nil), do: []
  defp instruction_text({:move, from, to}), do: ["move #{name(from)} #{name(to)}"]
  defp instruction_text({:conv, word, _rule, from, to}), do: ["#{word} #{name(from)} #{name(to)}"]
  defp instruction_text({:cal, from, to}), do: ["cal b #{name(from)} #{name(to)} zw"]
  defp instruction_text({:not, from, to}), do: ["not #{name(from)} #{name(to)}"]

  defp instruction_text({op, x, y, to}),
    do: ["#{op} #{name(x)} #{name(y)} #{name(to)}"]

  defp name({:lit, _value, text}), do: text
  defp name({:tag, tag}), do: tag
  defp name({:el, array, subs}), do: "#{array}[#{Enum.map_join(subs, ",", &sub_text/1)}]"
  defp name({:mem, instance, sub, member}), do: "#{instance}[#{sub_text(sub)}].#{member}"
  defp name({:smem, instance, member}), do: "#{instance}.#{member}"
  defp name({:bit, container, {:lit, n}}), do: "#{name(container)}.#{n}"
  defp name({:bit, container, {:tag, tag}}), do: "#{name(container)}.[#{tag}]"

  defp sub_text({:lit, n}), do: Integer.to_string(n)
  defp sub_text({:tag, tag}), do: tag

  defp block(spec) do
    {:ok, block} = Logex.compile(block_text(spec.block), name: "mixb")
    block
  end

  defp program(spec) do
    case Logex.compile(text(spec), name: "xt", types: [block(spec)]) do
      {:ok, program} -> program
      {:error, diagnostics} -> flunk(text(spec) <> "\n" <> inspect(diagnostics))
    end
  end

  # ---- the oracle: each type's rules, restated -------------------------------------------

  defp bit(true), do: 1
  defp bit(false), do: 0

  # A single: the nearest binary32 value to a double, by the BEAM's 32-bit encoding, below
  # the least magnitude that rounds to infinity.
  defp single(x) do
    <<y::float-32>> = <<x::float-32>>
    y
  end

  # A value stored into a real type, with its power: past a single's range saturated at its
  # largest, the sign kept, with no power; an lreal's overflow so too; −0.0 and a magnitude
  # below the smallest normal value 0.0 (decision 150).
  defp stored(:real, x) when abs(x) >= @single_past do
    reached(:saturated)
    {false, sign(x) * @single_max}
  end

  defp stored(:real, x), do: {true, flushed(single(x), @single_min)}

  defp stored(:lreal, {:overflow, s}) do
    reached(:saturated)
    {false, s * @double_max}
  end

  defp stored(:lreal, x), do: {true, flushed(x, @double_min)}

  defp flushed(y, _min) when y === -0.0, do: 0.0
  defp flushed(y, min) when y != 0 and abs(y) < min, do: 0.0
  defp flushed(y, _min), do: y

  defp sign(x) when x < 0, do: -1
  defp sign(_x), do: 1

  # A value written into a type it fits, a real's as its nearest value.
  defp held(type, value) when type in @reals, do: elem(stored(type, value * 1.0), 1)
  defp held(_type, value), do: value

  # A literal as the slot computing in `into` reads it: a real one the nearest value of
  # that real (M5-10's review), an integer the integer it spells.
  defp literal_value(into, value) when into in @reals and is_float(value), do: held(into, value)
  defp literal_value(_into, value), do: value

  defp pattern(type, value), do: Integer.mod(value, Integer.pow(2, width(type)))

  defp valued(type, p) when is_map_key(@signed, type),
    do: signed(p, Integer.pow(2, width(type) - 1))

  defp valued(_type, p), do: p

  defp signed(p, half) when p >= half, do: p - 2 * half
  defp signed(p, _half), do: p

  defp wrapped(type, value),
    do: low(type) + Integer.mod(value - low(type), high(type) - low(type) + 1)

  defp bit_at(type, value, n), do: rem(div(pattern(type, value), Integer.pow(2, n)), 2)

  defp with_bit(type, value, n, b) do
    p = pattern(type, value)
    valued(type, p + (b - bit_at(type, value, n)) * Integer.pow(2, n))
  end

  # The nearest real to an integer, a tie to even, rounded once from the integer: a real's
  # 24 bits of significand, an lreal's 53.
  defp nearest(type, value) when value < 0, do: -nearest(type, -value)
  defp nearest(type, value), do: rounded_to(value, %{real: 24, lreal: 53}[type]) * 1.0

  defp rounded_to(value, bits) do
    drop = max(length(Integer.digits(value, 2)) - bits, 0)
    unit = Integer.pow(2, drop)
    {q, r} = {div(value, unit), rem(value, unit)}
    (q + up(r * 2, unit, q)) * unit
  end

  defp up(twice, unit, _q) when twice > unit, do: 1

  defp up(twice, unit, q) when twice == unit and rem(q, 2) == 1 do
    reached(:tie_rounded_up)
    1
  end

  defp up(twice, unit, _q) when twice == unit, do: 0
  defp up(_twice, _unit, _q), do: 0

  # The nearest integer to a real, a tie to the even one.
  defp even(x) do
    f = floor(x)
    tie(x - f, f)
  end

  defp tie(fraction, f) when fraction > 0.5, do: f + 1
  defp tie(fraction, f) when fraction < 0.5, do: f

  defp tie(_half, f) do
    reached(:rounded)
    f + rem(abs(f), 2)
  end

  # IEC's conversions (decisions 148, 161, 162 and 204): between two integers the value
  # where it fits, with power, and its wrap without; with a bit string on either side the
  # source's pattern in its `from` type, kept to the destination's width and read as its
  # type, always with power; an integer into a real its nearest; a real into an integer
  # rounded, a tie to even, or truncated, then wrapped, with no power where it did not fit;
  # and between the reals the target's nearest value.
  defp converted(from, to, truncates, value) do
    reached({:conversion, conversion_family(family(from), family(to), truncates)})
    convert(family(from), family(to), {from, to, truncates}, value)
  end

  defp conversion_family(_f, _t, true), do: :truncated
  defp conversion_family(f, t, false), do: {f, t}

  defp convert(:integer, :integer, {_from, to, _}, value) do
    reached_when(not in_range?(to, value), :wrapped)
    {in_range?(to, value), wrapped(to, value)}
  end

  defp convert(f, t, {from, to, _}, value)
       when f in [:integer, :bit_string] and t in [:integer, :bit_string],
       do: {true, valued(to, Integer.mod(pattern(from, value), Integer.pow(2, width(to))))}

  defp convert(:integer, :real, {_from, to, _}, value) do
    into_real(to, value * 1.0, nearest(to, value))
    {true, nearest(to, value)}
  end

  defp convert(:real, :integer, {_from, to, truncates}, value) do
    whole = whole(truncates, value)
    reached_when(not in_range?(to, whole), :wrapped)
    {in_range?(to, whole), wrapped(to, whole)}
  end

  defp convert(:real, :real, {_from, to, _}, value) do
    {power, held} = stored(to, value)
    into_real(to, value, held)
    {power, held}
  end

  # A conversion into a real whose source no single holds, so that it is rounded.
  defp into_real(:real, value, held) when held != value, do: reached(:rounded_into_real)
  defp into_real(_to, _value, _held), do: :ok

  defp whole(true, value), do: trunc(value)
  defp whole(false, value), do: even(value)

  # ---- the model of a scan ---------------------------------------------------------------

  defp type_of({:tag, "x" <> k}, spec), do: spec.types[String.to_integer(k)]
  defp type_of({:tag, "y" <> k}, spec), do: spec.types[String.to_integer(k)]
  defp type_of({:tag, "s"}, _spec), do: :sint
  defp type_of({:tag, "zo"}, spec), do: elem(spec.block, 1)
  defp type_of({:tag, _bool}, _spec), do: :bool
  defp type_of({:el, "xa", _}, spec), do: elem(spec.xa, 0)
  defp type_of({:el, "a" <> k, _}, spec), do: spec.types[String.to_integer(k)]
  defp type_of({:mem, "c", _, m}, spec) when m in ["cv", "pv"], do: counted_type(spec.counter)
  defp type_of({:mem, "t", _, m}, _spec) when m in ["acc", "pre"], do: :lint
  defp type_of({:smem, "b", "o"}, spec), do: elem(spec.block, 1)
  defp type_of({:smem, "b", "w"}, _spec), do: :lword
  defp type_of({:mem, _, _, _}, _spec), do: :bool
  defp type_of({:bit, _, _}, _spec), do: :bool
  defp type_of({:lit, _, _}, _spec), do: nil

  defp dims("xa", spec), do: [elem(spec.xa, 1)]
  defp dims("a" <> k, spec), do: spec.dims[String.to_integer(k)]
  defp dims(_instances, _spec), do: [2]

  defp index(array, subs, env, spec) do
    read = Enum.map(subs, &sub_value(&1, env))
    reached_subs(subs, dims(array, spec))
    inside = Enum.zip(read, dims(array, spec)) |> Enum.all?(fn {i, n} -> i >= 0 and i < n end)
    indexed(inside, read)
  end

  defp reached_subs(subs, dims) do
    reached_when(Enum.any?(subs, &match?({:tag, _}, &1)), :tag_subscript)
    reached_when(length(dims) == 2, :two_dimensions)
  end

  defp indexed(true, read), do: {:ok, read}

  defp indexed(false, read) do
    reached(:index_fault)
    {:fault, {:index_out_of_range, List.to_tuple(read)}}
  end

  defp sub_value({:lit, n}, _env), do: n
  defp sub_value({:tag, tag}, env), do: env[tag]

  defp bit_number({:lit, n}, _type, _env), do: {:ok, n}

  defp bit_number({:tag, tag}, type, env) do
    reached(:tag_bit)
    n = env[tag]
    numbered(n >= 0 and n < width(type), n)
  end

  defp numbered(true, n), do: {:ok, n}

  defp numbered(false, n) do
    reached(:bit_fault)
    {:fault, {:bit_out_of_range, n}}
  end

  # The next step of a rung where the last gave a value, and its fault where it met one.
  defp then_ok({:ok, value}, next), do: next.(value)
  defp then_ok(fault, _next), do: fault

  defp read({:tag, tag}, env, _spec), do: {:ok, env[tag]}

  defp read({:el, array, subs}, env, spec) do
    then_ok(index(array, subs, env, spec), &{:ok, env[array][&1]})
  end

  defp read({:mem, instance, sub, m}, env, spec) do
    reached_when(match?({:tag, _}, sub), :member_through_tag)
    then_ok(index(instance, [sub], env, spec), &{:ok, env[instance][&1][m]})
  end

  defp read({:smem, instance, m}, env, _spec), do: {:ok, env[instance][m]}

  defp read({:bit, container, number}, env, spec) do
    type = type_of(container, spec)
    reached_when(match?({:el, _, _}, container), :element_bit)

    then_ok(read(container, env, spec), fn value ->
      then_ok(bit_number(number, type, env), fn n ->
        member_bit(container, n, bit_at(type, value, n))
        {:ok, bit_at(type, value, n)}
      end)
    end)
  end

  # A member's bit above 31 set, of an element's member and of a scalar instance's.
  defp member_bit({:mem, _, _, _}, n, 1) when n > 31, do: reached(:member_high_bit)
  defp member_bit({:smem, _, _}, n, 1) when n > 31, do: reached(:block_member_bit)
  defp member_bit(_container, _n, _bit), do: :ok

  defp source({:lit, value, _text}, into, _env, _spec), do: {:ok, literal_value(into, value)}

  defp source(operand, _into, env, spec) do
    type = type_of(operand, spec)
    reached({:read, type})
    reached_when(match?({:el, _, _}, operand), {:element, type})
    read(operand, env, spec)
  end

  defp write({:tag, tag}, value, env, _spec), do: {:ok, Map.put(env, tag, value)}

  defp write({:el, array, subs}, value, env, spec) do
    then_ok(index(array, subs, env, spec), &{:ok, put_in(env, [array, &1], value)})
  end

  defp write({:mem, instance, sub, m}, value, env, spec) do
    then_ok(index(instance, [sub], env, spec), &{:ok, put_in(env, [instance, &1, m], value)})
  end

  defp write({:bit, container, number}, value, env, spec) do
    type = type_of(container, spec)

    then_ok(read(container, env, spec), fn was ->
      then_ok(bit_number(number, type, env), fn n ->
        write(container, with_bit(type, was, n, value), env, spec)
      end)
    end)
  end

  defp written(operand, value, env, spec) do
    type = type_of(operand, spec)
    reached({:written, type})
    reached_when(match?({:el, _, _}, operand), {:element, type})
    write(operand, value, env, spec)
  end

  # A rung: its contact, its instruction and its coil, an operand out of range the
  # instruction's major fault, which then does nothing and passes no power (decisions 153
  # and 160).
  defp rung_run({contact, instruction, coil}, {env, faults}, line, spec) do
    {power, faults} = contact_run(contact, env, line, faults, spec)
    {power, env, faults} = instruction_run(instruction, power, env, {line, faults}, spec)
    coil_run(coil, power, env, {line, faults}, spec)
  end

  defp contact_run(nil, _env, _line, faults, _spec), do: {true, faults}

  defp contact_run({op, operand}, env, line, faults, spec),
    do: contacted(read(operand, env, spec), {op, line, faults})

  defp contacted({:ok, value}, {op, _line, faults}), do: {op == :xic == (value == 1), faults}

  defp contacted({:fault, {kind, read}}, {op, line, faults}) do
    reached(:contact_fault)
    {false, [{kind, op, line, read} | faults]}
  end

  defp instruction_run(nil, power, env, {_line, faults}, _spec), do: {power, env, faults}
  defp instruction_run(_instruction, false, env, {_line, faults}, _spec), do: {false, env, faults}

  defp instruction_run(instruction, true, env, {line, faults}, spec),
    do: instructed(run(instruction, env, spec), {instruction, env, line, faults})

  defp instructed({:ok, power, env}, {_instruction, _was, _line, faults}),
    do: {power, env, faults}

  defp instructed({:fault, {kind, read}}, {instruction, env, line, faults}),
    do: {false, env, [{kind, symbol(instruction), line, read} | faults]}

  defp symbol({:conv, word, _, _, _}), do: String.to_atom(word)
  defp symbol(instruction), do: elem(instruction, 0)

  defp run({:move, from, to}, env, spec) do
    type = type_of(to, spec)
    reached_when(type_of(from, spec) not in [nil, type], :widened_move)

    then_ok(source(from, type, env, spec), fn value ->
      then_ok(written(to, held(type, value), env, spec), &{:ok, true, &1})
    end)
  end

  defp run({:conv, _word, {from, to, truncates}, operand, destination}, env, spec) do
    then_ok(source(operand, from, env, spec), fn value ->
      {power, value} = converted(from, to, truncates, held(from, value))
      then_ok(written(destination, value, env, spec), &{:ok, power, &1})
    end)
  end

  defp run({:add, x, y, to}, env, spec) do
    type = type_of(to, spec)

    then_ok(source(x, type, env, spec), fn a ->
      then_ok(source(y, type, env, spec), fn b ->
        {power, value} = sum(type, a, b)
        then_ok(written(to, value, env, spec), &{:ok, power, &1})
      end)
    end)
  end

  defp run({:cal, from, to}, env, spec) do
    {i, o} = spec.block
    reached(:called)

    then_ok(source(from, i, env, spec), fn value ->
      inside = held(i, value)
      out = held(o, inside)

      env =
        Map.merge(env, %{"b" => %{"i" => inside, "o" => out, "w" => @block_w}, "zw" => @block_w})

      called_out(to, out, env, spec)
    end)
  end

  defp run({op, x, y, to}, env, spec) when op in [:and, :or, :xor] do
    type = type_of(to, spec)

    then_ok(source(x, type, env, spec), fn a ->
      then_ok(source(y, type, env, spec), fn b ->
        then_ok(written(to, masked_value(op, type, a, b), env, spec), &{:ok, true, &1})
      end)
    end)
  end

  # Decisions 214 and 165, restated: `not` and a shift in their source's own bits, a
  # literal's the destination's and a bit's a bool's, the result widened into the
  # destination by value; a shift of the width or more 0, a rotate by its count modulo the
  # width, and a negative count the source unshifted with no power.
  defp run({:not, x, to}, env, spec) do
    type = type_of(to, spec)
    from = type_of(x, spec) || type
    reached_when(from != type, :not_wider)

    then_ok(source(x, type, env, spec), fn a ->
      then_ok(
        written(to, valued(from, ones(from) - pattern(from, a)), env, spec),
        &{:ok, true, &1}
      )
    end)
  end

  defp run({op, x, n, to}, env, spec) when op in [:shl, :shr, :rol, :ror] do
    type = type_of(to, spec)
    from = type_of(x, spec) || type
    reached_when(from != type, :shift_wider)

    then_ok(source(x, type, env, spec), fn a ->
      then_ok(source(n, nil, env, spec), fn count ->
        {power, value} = shift(op, from, a, count)
        then_ok(written(to, value, env, spec), &{:ok, power, &1})
      end)
    end)
  end

  defp ones(type), do: Integer.pow(2, width(type)) - 1

  defp shift(_op, _type, a, count) when count < 0 do
    reached(:negative_count)
    {false, a}
  end

  defp shift(op, type, a, count),
    do: {true, valued(type, shift_pattern(op, pattern(type, a), count, width(type)))}

  defp shift_pattern(op, _p, n, w) when op in [:shl, :shr] and n >= w, do: 0
  defp shift_pattern(:shl, p, n, w), do: Integer.mod(p * Integer.pow(2, n), Integer.pow(2, w))
  defp shift_pattern(:shr, p, n, _w), do: div(p, Integer.pow(2, n))

  defp shift_pattern(:rol, p, n, w) do
    r = Integer.mod(n, w)
    reached_when(r != 0 and p != 0, :rotated)
    Integer.mod(p * Integer.pow(2, r) + div(p, Integer.pow(2, w - r)), Integer.pow(2, w))
  end

  defp shift_pattern(:ror, p, n, w) do
    r = Integer.mod(n, w)
    reached_when(r != 0 and p != 0, :rotated)
    div(p, Integer.pow(2, r)) + Integer.mod(p, Integer.pow(2, r)) * Integer.pow(2, w - r)
  end

  defp called_out(to, out, env, spec) do
    then_ok(written(to, held(type_of(to, spec), out), env, spec), &{:ok, true, &1})
  end

  # An integer sum wrapped into its type, with no power where it did not fit (decision
  # 146); a real one computed on floats and stored, an lreal's past a double's range an
  # overflow of its sign.
  defp sum(type, a, b) when type in @reals do
    reached({:written, type})
    stored(type, real_sum(type, a * 1.0, b * 1.0))
  end

  defp sum(type, a, b) do
    reached_when(not in_range?(type, a + b), :wrapped)
    {in_range?(type, a + b), wrapped(type, a + b)}
  end

  defp real_sum(:lreal, a, b) do
    a + b
  rescue
    ArithmeticError -> {:overflow, sign(a)}
  end

  defp real_sum(:real, a, b), do: a + b

  defp masked_value(op, type, a, b) do
    n = width(type)
    pairs = Enum.zip(digits(pattern(type, a), n), digits(pattern(type, b), n))
    bits = Enum.map(pairs, &one(op, &1))
    valued(type, Enum.sum(for {b, i} <- Enum.with_index(bits), do: b * Integer.pow(2, i)))
  end

  defp digits(p, n), do: for(i <- 0..(n - 1), do: rem(div(p, Integer.pow(2, i)), 2))

  defp one(:and, {a, b}), do: a * b
  defp one(:or, {a, b}), do: max(a, b)
  defp one(:xor, {a, b}), do: rem(a + b, 2)

  defp coil_run(nil, _power, env, {_line, faults}, _spec), do: {env, faults}

  defp coil_run({op, operand}, power, env, {line, faults}, spec),
    do: coil_wrote(coiled(op, power), {op, operand, power}, env, {line, faults, spec})

  defp coil_wrote(nil, _coil, env, {_line, faults, _spec}), do: {env, faults}

  defp coil_wrote(value, {op, operand, power}, env, {line, faults, spec}),
    do: coil_written(written(operand, value, env, spec), {op, power}, env, {line, faults})

  defp coil_written({:ok, env}, _coil, _was, {_line, faults}), do: {env, faults}

  defp coil_written({:fault, {kind, read}}, {op, power}, env, {line, faults}) do
    reached_when(not power, :ote_false_fault)
    {env, [{kind, op, line, read} | faults]}
  end

  defp coiled(:ote, power), do: bit(power)
  defp coiled(:otl, true), do: 1
  defp coiled(:otu, true), do: 0
  defp coiled(_latch, false), do: nil

  # IEC's CTD and CTU in the counter's own type, restated: a reset or a load before an
  # edge, never on a first scan, stopping at the type's limits with `un` or `ov` latched
  # until the load or the reset (decisions 69 to 71 and 158).
  defp counted(counter, :down, power, {first, type}) do
    edge = power and not first and counter["cd"] == 0
    counter = down(counter, edge, low(type))
    %{counter | "cd" => bit(power), "q" => bit(counter["cv"] <= 0)}
  end

  defp counted(counter, :up, power, {first, type}) do
    edge = power and not first and counter["cu"] == 0
    counter = up_counted(counter, edge, high(type))
    %{counter | "cu" => bit(power), "q" => bit(counter["cv"] >= counter["pv"])}
  end

  defp down(%{"ld" => 1} = counter, _edge, _low) do
    reached(:loaded)
    %{counter | "cv" => counter["pv"], "un" => 0}
  end

  defp down(%{"cv" => low} = counter, true, low) do
    reached(:counter_limit)
    %{counter | "un" => 1}
  end

  defp down(counter, true, _low) do
    reached(:counted)
    %{counter | "cv" => counter["cv"] - 1}
  end

  defp down(counter, false, _low), do: counter

  defp up_counted(%{"r" => 1} = counter, _edge, _high), do: %{counter | "cv" => 0, "ov" => 0}

  defp up_counted(%{"cv" => high} = counter, true, high) do
    reached(:counter_limit)
    %{counter | "ov" => 1}
  end

  defp up_counted(counter, true, _high) do
    reached(:counted)
    %{counter | "cv" => counter["cv"] + 1}
  end

  defp up_counted(counter, false, _high), do: counter

  # IEC's TON with a long timer's members in nanoseconds, each millisecond of the clock
  # adding 1,000,000 (decision 158).
  defp timed(timer, true, now) do
    limit = max(timer["pre"], 0)
    elapsed = elapsed(timer, now)
    acc = min(max(timer["acc"], 0) + elapsed, limit)
    reached_when(elapsed > 0, :long_timed)
    reached_when(acc == limit and limit > 0, :long_done)

    %{
      timer
      | "acc" => acc,
        "dn" => bit(acc == limit),
        "tt" => bit(acc != limit),
        "en" => 1,
        "last" => now
    }
  end

  defp timed(timer, false, now),
    do: %{timer | "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => now}

  defp elapsed(%{"en" => 1, "last" => last}, now), do: (now - last) * 1_000_000
  defp elapsed(_timer, _now), do: 0

  defp counter_start("ctd" <> _, pv),
    do: %{"cd" => 0, "ld" => 0, "pv" => pv, "q" => 0, "cv" => 0, "un" => 0}

  defp counter_start("ctu" <> _, pv),
    do: %{"cu" => 0, "r" => 0, "pv" => pv, "q" => 0, "cv" => 0, "ov" => 0}

  defp timer_start(pre),
    do: %{"pre" => pre, "acc" => 0, "dn" => 0, "tt" => 0, "en" => 0, "last" => 0}

  defp array_start(type, dims, nil), do: Map.new(indexes(dims), &{&1, zero(type)})

  defp array_start(type, dims, list),
    do: Map.new(Enum.zip(indexes(dims), list), fn {at, {:lit, v, _}} -> {at, held(type, v)} end)

  defp indexes([]), do: [[]]
  defp indexes([n | rest]), do: for(i <- 0..(n - 1), tail <- indexes(rest), do: [i | tail])

  defp initial(spec) do
    {xa_type, xa_n} = spec.xa
    {i, o} = spec.block

    Map.merge(
      %{
        "g" => 0,
        "h" => 0,
        "s" => 0,
        "xa" => array_start(xa_type, [xa_n], nil),
        "ok0" => 0,
        "ok1" => 0,
        "ok2" => 0,
        "c" => %{
          [0] => counter_start(spec.counter, spec.c_pre),
          [1] => counter_start(spec.counter, 0)
        },
        "t" => %{[0] => timer_start(0), [1] => timer_start(timer_preset(spec))},
        "b" => %{"i" => zero(i), "o" => block_o(o), "w" => @block_w},
        "zo" => zero(o),
        "zw" => 0
      },
      Map.new(
        Enum.flat_map(spec.ks, fn k ->
          type = spec.types[k]

          [
            {"x#{k}", zero(type)},
            {"y#{k}", y_start(type, spec.y_init[k])},
            {"a#{k}", array_start(type, spec.dims[k], spec.a_init[k])}
          ]
        end)
      )
    )
  end

  defp y_start(type, nil), do: zero(type)
  defp y_start(type, {:lit, value, _text}), do: held(type, value)

  defp inputs_of(spec), do: ["g", "h", "s", "xa"] ++ for(k <- spec.ks, do: "x#{k}")

  defp scan(spec, env, now, first) do
    side = counter_side(spec.counter)
    env = put_in(env, ["c", [0], %{down: "ld", up: "r"}[side]], env["h"])

    env =
      update_in(
        env,
        ["c", [0]],
        &counted(&1, side, env["g"] == 1, {first, counted_type(spec.counter)})
      )

    env = update_in(env, ["t", [1]], &timed(&1, env["g"] == 1, now))

    {env, faults} =
      spec.rungs
      |> Enum.with_index(head(spec) + 1)
      |> Enum.reduce({env, []}, fn {rung, line}, acc -> rung_run(rung, acc, line, spec) end)

    {env, Enum.reverse(faults)}
  end

  defp fault({kind, instruction, line, read}),
    do: %Logex.Fault{
      severity: :major,
      kind: kind,
      instruction: instruction,
      path: nil,
      file: nil,
      line: line,
      read: read
    }

  defp listed(map, [n]), do: for(i <- 0..(n - 1), do: map[[i]])
  defp listed(map, [n, m]), do: for(i <- 0..(n - 1), do: for(j <- 0..(m - 1), do: map[[i, j]]))

  defp outputs(spec, env),
    do:
      Map.new(
        Enum.flat_map(spec.ks, fn k ->
          [{"y#{k}", env["y#{k}"]}, {"a#{k}", listed(env["a#{k}"], spec.dims[k])}]
        end) ++
          for(i <- 0..2, do: {"ok#{i}", env["ok#{i}"]}) ++ [{"zo", env["zo"]}, {"zw", env["zw"]}]
      )

  defp instances(env),
    do: {{env["c"][[0]], env["c"][[1]]}, {env["t"][[0]], env["t"][[1]]}, env["b"]}

  # ---- a host's inputs, and its mistakes -------------------------------------------------

  # Integers a real's significand rounds as a tie, each up to the even one: 2^24 + 3 in a
  # real, 2^53 + 3 in an lreal, and the negative of the first, drawn for each integer type
  # that holds them beside its edges (M5-15's review).
  @ties [16_777_219, -16_777_219, 9_007_199_254_740_995]

  @real_pool %{
    real: [
      0.0,
      1.0,
      -1.0,
      0.1,
      2.5,
      -2.5,
      32767.5,
      40000.7,
      1.0e20,
      -1.0e20,
      3.0e38,
      @single_max,
      -3.0e38,
      -@single_max,
      1.2e-38,
      16_777_217.0,
      3
    ],
    lreal: [
      0.0,
      1.0,
      -0.5,
      0.1,
      2.5,
      2_147_483_648.5,
      1.0e300,
      -1.0e300,
      @double_max,
      2.3e-308,
      3.5e38,
      1.0e-40,
      -7,
      16_777_219.0,
      0.30000000000000004
    ]
  }

  defp value(type) when type in @reals, do: pick(@real_pool[type])
  defp value(:bool), do: pick([0, 1])

  defp value(type),
    do:
      pick(
        Enum.uniq([0, 1, low(type), high(type), div(high(type), 3), max(low(type), -1)]) ++
          Enum.filter(@ties ++ @ties, &in_range?(type, &1))
      )

  defp inputs(spec) do
    {xa_type, xa_n} = spec.xa

    xa =
      case :rand.uniform(2) do
        1 -> %{"xa" => for(_ <- 1..xa_n, do: value(xa_type))}
        2 -> %{"xa[#{Enum.random(0..(xa_n - 1))}]" => value(xa_type)}
      end

    %{"g" => pick([0, 1, 1]), "h" => pick([0, 0, 0, 1]), "s" => pick([0, 0, 1, 1, 2, -1, 5, 9])}
    |> Map.merge(Map.new(spec.ks, &{"x#{&1}", value(spec.types[&1])}))
    |> Map.merge(xa)
  end

  defp taken(type, value) when type in @reals, do: elem(stored(type, value * 1.0), 1)
  defp taken(_type, value), do: value

  defp take(spec, env, inputs) do
    {xa_type, _n} = spec.xa

    Enum.reduce(inputs, env, fn
      {"xa", list}, env ->
        put_in(
          env["xa"],
          Map.new(Enum.with_index(list), fn {v, i} -> {[i], taken(xa_type, v)} end)
        )

      {"xa[" <> i, v}, env ->
        put_in(env, ["xa", [String.to_integer(String.trim_trailing(i, "]"))]], taken(xa_type, v))

      {"x" <> k = name, v}, env ->
        Map.put(env, name, taken(spec.types[String.to_integer(k)], v))

      {name, v}, env ->
        Map.put(env, name, v)
    end)
  end

  # Each type's values either side of its edges, and junk: 1.0 a real's value and junk
  # for every other type.
  defp edges(:bool), do: [0, 1, 2, -1, 1.0, true, nil]

  defp edges(:real),
    do: [
      1.0,
      1,
      -2.5,
      @single_max,
      -@single_max,
      @single_past,
      -@single_past,
      Integer.pow(2, 128),
      nil,
      :x
    ]

  defp edges(:lreal), do: [1.0, -7, @double_max, -@double_max, Integer.pow(2, 1024), nil, "s"]
  defp edges(type), do: [low(type), high(type), low(type) - 1, high(type) + 1, 1.0, nil, "s"]

  # The host's rule for each type's input, restated: a bool 0 or 1, an integer or a bit
  # string an integer in its range, a real any number short of the least magnitude that
  # rounds to its infinity, an lreal any float and any integer short of 2^1024 - 2^970
  # (decision 166).
  defp fits?(:bool, value), do: value === 0 or value === 1
  defp fits?(:real, value) when is_float(value), do: abs(value) < @single_past

  defp fits?(:real, value) when is_integer(value),
    do: abs(value) < Integer.pow(2, 128) - Integer.pow(2, 103)

  defp fits?(:lreal, value) when is_float(value), do: true

  defp fits?(:lreal, value) when is_integer(value),
    do: abs(value) < Integer.pow(2, 1024) - Integer.pow(2, 970)

  defp fits?(type, _value) when type in @reals, do: false
  defp fits?(type, value), do: is_integer(value) and in_range?(type, value)

  defp edge?(type, value) when type in @reals, do: abs(value) == max_of(type)
  defp edge?(type, value), do: value == low(type) or value == high(type)

  defp max_of(:real), do: @single_max
  defp max_of(:lreal), do: @double_max

  # A host's call that may be a mistake, and whether it is, by the rule restated.
  defp host(spec) do
    {xa_type, xa_n} = spec.xa
    k = pick(spec.ks)
    type = spec.types[k]

    case :rand.uniform(7) do
      n when n <= 2 ->
        v = pick(edges(type))
        {%{"x#{k}" => v}, fits?(type, v), {type, v}}

      3 ->
        v = pick(edges(xa_type))
        {%{"xa[#{Enum.random(0..(xa_n - 1))}]" => v}, fits?(xa_type, v), {:element, xa_type, v}}

      4 ->
        list =
          for _ <- 1..pick([xa_n, xa_n, xa_n - 1, xa_n + 1]),
              do: pick([value(xa_type), pick(edges(xa_type))])

        {%{"xa" => list}, length(list) == xa_n and Enum.all?(list, &fits?(xa_type, &1)),
         {:list, xa_type, list}}

      5 ->
        {%{"xa[#{xa_n}]" => value(xa_type)}, false, :outside}

      6 ->
        {%{"xa" => for(_ <- 1..xa_n, do: value(xa_type)), "xa[0]" => value(xa_type)}, false,
         :both}

      7 ->
        {%{"y#{k}" => value(type)}, false, :not_input}
    end
  end

  defp host_reached({type, v}, ok) when is_atom(type) do
    reached({host_kind(ok), type})
    reached_when(ok and edge?(type, v), {:edge, type})
  end

  defp host_reached({:element, type, _v}, true) do
    reached(:host_element_key)
    reached({:host_taken, type})
  end

  defp host_reached({:element, type, _v}, false), do: reached({:host_refused, type})
  defp host_reached({:list, _type, _list}, false), do: reached(:host_array_shape)
  defp host_reached({:list, type, _list}, true), do: reached({:host_taken, type})
  defp host_reached(:outside, false), do: reached(:host_element_outside)
  defp host_reached(:both, false), do: reached(:host_whole_and_element)
  defp host_reached(:not_input, false), do: reached(:host_not_input)

  defp host_kind(true), do: :host_taken
  defp host_kind(false), do: :host_refused

  defp put(program, state, inputs) do
    {:ok, Runtime.put_inputs(program, state, inputs)}
  rescue
    error in ArgumentError ->
      assert error.message =~ ~r/^(input|inputs) /, error.message
      :refused
  end

  # ---- the walks -------------------------------------------------------------------------

  # Each input's values either side of its type's edges, each judged by the host's rule
  # restated, a call that changes nothing.
  defp edges_swept(spec, program, state) do
    for k <- spec.ks, v <- edges(spec.types[k]) do
      inputs = %{"x#{k}" => v}
      ok = fits?(spec.types[k], v)
      assert match?({:ok, _}, put(program, state, inputs)) == ok, inspect(inputs)
      host_reached({spec.types[k], v}, ok)
    end
  end

  defp lone(spec, program, scans) do
    edges_swept(spec, program, Runtime.instance(program))

    {_spec, _program, _state, _model, _now, log} =
      Enum.reduce(1..scans, {spec, program, Runtime.instance(program), initial(spec), 0, []}, fn
        n, {spec, program, state, model, now, log} ->
          step(n, scans, {spec, program, state, model, now, log})
      end)

    Enum.reverse(log)
  end

  defp step(n, scans, w) when n == div(scans, 2), do: edited(pick([:kept, :initial, :refused]), w)

  defp step(_n, _scans, w) do
    case :rand.uniform(12) do
      1 -> restarted(w)
      k when k <= 3 -> mistaken(w)
      _ -> scanned(w)
    end
  end

  defp scanned({spec, program, state, model, now, log}) do
    inputs = inputs(spec)
    dt = pick([1, 2, 5, 10])

    {outputs, later} =
      Runtime.call(program, state, inputs, %Scan{now: now + dt, first: state.first})

    {model, faults} = scan(spec, take(spec, model, inputs), now + dt, state.first)
    text = text(spec) <> "\n" <> inspect(inputs)
    assert outputs === outputs(spec, model), text
    assert {later.env["c"], later.env["t"], later.env["b"]} === instances(model), text
    assert later.faults == Enum.map(faults, &fault/1), text
    {spec, program, later, model, now + dt, [{outputs, later.faults} | log]}
  end

  defp restarted({spec, program, state, model, now, log}) do
    state = Runtime.restart(program, state, pick([:cold, :warm]))
    assert state.first
    reached(:restarted)
    model = Map.merge(initial(spec), Map.take(model, inputs_of(spec)))
    {spec, program, state, model, now, [:restarted | log]}
  end

  defp mistaken({spec, program, state, model, now, log}) do
    {inputs, ok, what} = host(spec)

    host_answered(
      put(program, state, inputs),
      {inputs, ok, what},
      {spec, program, state, model, now, log}
    )
  end

  defp host_answered({:ok, state}, {inputs, ok, what}, {spec, program, _was, model, now, log}) do
    assert ok, "a host's call without a mistake was refused: #{inspect(inputs)}"
    host_reached(what, true)
    {spec, program, state, take(spec, model, inputs), now, [{:taken, inputs} | log]}
  end

  defp host_answered(:refused, {inputs, ok, what}, {spec, program, state, model, now, log}) do
    refute ok, "a host's mistake was accepted: #{inspect(inputs)}"
    host_reached(what, false)
    {spec, program, state, model, now, [{:refused, inputs} | log]}
  end

  # An edit to the same tags with other rungs keeps every value; one that changes an
  # initial value reports it, by element in an array, and keeps the value running; one
  # that changes a type, a size or an instance's kind is refused, each tag at its line.
  defp edited(:kept, {spec, program, state, model, now, log}) do
    candidate_spec = %{spec | rungs: rungs(spec, Enum.random(2..6))}
    candidate = program(candidate_spec)
    switched = switched(program, candidate, state)
    reached(:edit_kept)
    {candidate_spec, candidate, switched, model, now, [:edited | log]}
  end

  defp edited(:initial, {spec, program, state, model, now, log}) do
    {candidate_spec, expected} = initial_change(spec)
    candidate = program(candidate_spec)
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, switched, report} = Edit.test(edit, state)
    {_candidate, switched, _report} = Edit.assemble(edit, switched)

    assert for({:initial_changed, _, _} = r <- report, do: r) == expected,
           text(candidate_spec) <> "\n" <> inspect({report, expected})

    assert switched.env === state.env
    reached(:edit_initial)
    {candidate_spec, candidate, switched, model, now, [{:initial, expected} | log]}
  end

  defp edited(:refused, {spec, program, state, model, now, log}) do
    {what, candidate_spec, names} = type_change(spec)
    candidate = program(candidate_spec)
    lines = declared_lines(candidate_spec)

    expected =
      for name <- names,
          do:
            {:edit, lines[name],
             "`#{name}` is #{a_tag(spec, name)} in the running program and #{a_tag(candidate_spec, name)} in the candidate: a tag's type changes only with a restart"}

    assert {:error, diagnostics} = Edit.accept(program, candidate, state)
    assert Enum.map(diagnostics, &{&1.stage, &1.line, &1.message}) == expected
    reached({:edit_refused, what})
    {spec, program, state, model, now, [{:refused, expected} | log]}
  end

  defp switched(program, candidate, state) do
    {:ok, edit, _forecast} = Edit.accept(program, candidate, state)
    {edit, switched, report} = Edit.test(edit, state)
    {_candidate, switched, _report} = Edit.assemble(edit, switched)
    refute Enum.any?(report, &match?({:initial_changed, _, _}, &1))
    assert switched.env === state.env
    switched
  end

  # The report gives each initial value as declared, a real's literal as written and none
  # its type's zero, compared exactly (decision 157); the running value is kept.
  defp initial_change(spec) do
    k = pick(spec.ks)
    type = spec.types[k]

    case :rand.uniform(2) do
      1 ->
        old = declared(type, spec.y_init[k])
        {:lit, new, _} = literal = other_literal(type, old)

        {%{spec | y_init: Map.put(spec.y_init, k, literal)},
         [{:initial_changed, "y#{k}", {old, new}}]}

      2 ->
        dims = spec.dims[k]
        list = spec.a_init[k] || for(_ <- indexes(dims), do: spelled(zero(type)))
        j = Enum.random(0..(length(list) - 1))
        old = declared(type, Enum.at(list, j))
        {:lit, new, _} = literal = other_literal(type, old)
        at = Enum.at(indexes(dims), j)

        {%{spec | a_init: Map.put(spec.a_init, k, List.replace_at(list, j, literal))},
         [{:initial_changed, "a#{k}[#{Enum.join(at, ",")}]", {old, new}}]}
    end
  end

  defp declared(type, nil), do: zero(type)
  defp declared(_type, {:lit, value, _text}), do: value

  defp other_literal(type, old), do: other_literal(literal(type), type, old)

  defp other_literal({:lit, v, _}, type, old) when v === old, do: other_literal(type, old)
  defp other_literal(literal, _type, _old), do: literal

  defp type_change(spec) do
    k = pick(spec.ks)

    case :rand.uniform(3) do
      1 ->
        type = pick(@types -- [spec.types[k]])

        {:scalar,
         %{
           spec
           | types: Map.put(spec.types, k, type),
             y_init: Map.put(spec.y_init, k, nil),
             a_init: Map.put(spec.a_init, k, nil),
             rungs: []
         }, ["x#{k}", "y#{k}", "a#{k}"]}

      2 ->
        dims = pick([[2], [3], [2, 2], [3, 2]] -- [spec.dims[k]])

        {:array,
         %{
           spec
           | dims: Map.put(spec.dims, k, dims),
             a_init: Map.put(spec.a_init, k, nil),
             rungs: []
         }, ["a#{k}"]}

      3 ->
        case :rand.uniform(2) do
          1 ->
            {:instances, %{spec | counter: pick(@counters -- [spec.counter]), rungs: []}, ["c"]}

          2 ->
            {:instances, %{spec | timer: "ton", rungs: []}, ["t"]}
        end
    end
  end

  defp declared_lines(spec),
    do:
      declarations(spec)
      |> Enum.with_index(1)
      |> Map.new(fn {line, n} -> {line |> String.split(" ") |> Enum.at(1), n} end)

  defp a_tag(spec, "c"), do: "an array of 2 #{spec.counter}s"
  defp a_tag(spec, "t"), do: "an array of 2 #{spec.timer}s"
  defp a_tag(spec, "x" <> k), do: a(spec.types[String.to_integer(k)])
  defp a_tag(spec, "y" <> k), do: a(spec.types[String.to_integer(k)])

  defp a_tag(spec, "a" <> k) do
    k = String.to_integer(k)
    "an array of #{Enum.join(spec.dims[k], " by ")} #{spec.types[k]}s"
  end

  # ---- in a resource ---------------------------------------------------------------------

  # The program's inputs connected to located globals of a type Figure 11 widens into
  # theirs, its var_input array to a located global array of its size, and its outputs and
  # arrays to globals of a type they widen into (decision 159).
  defp resource(spec, program, cycles) do
    {xa_type, xa_n} = spec.xa
    narrower = fn type -> for t <- @types, widens?(t, type), do: t end
    ins = Map.new(spec.ks, &{&1, pick(narrower.(spec.types[&1]))})
    xa_in = pick(narrower.(xa_type))
    outs = Map.new(spec.ks, &{&1, pick(wider(spec.types[&1]))})
    arrays = Map.new(spec.ks, &{&1, pick(wider(spec.types[&1]))})

    # M5-15's review: now and then an output into an element of a global array, `gv` of
    # two, and an output array element by element into its global's (decision 223), each
    # widening as a whole connection does.
    by = Map.new(spec.ks, &{&1, {pick([:whole, :element]), pick([:whole, :elements])}})

    text =
      Enum.join(
        [
          "task fast interval 10 priority 1",
          "var_global gg bool at panel.i.0",
          "var_global gh bool at panel.i.1",
          "var_global gs sint at panel.i.2"
        ] ++
          for(k <- spec.ks, do: "var_global gx#{k} #{ins[k]} at panel.i.#{3 + k}") ++
          ["var_global gxa #{xa_in}[#{xa_n}] at card.i.0"] ++
          for(k <- spec.ks, do: "var_global gy#{k} #{outs[k]}") ++
          for(k <- spec.ks, do: "var_global ga#{k} #{arrays[k]}[#{Enum.join(spec.dims[k], ",")}]") ++
          for(k <- spec.ks, do: "var_global gv#{k} #{outs[k]}[2]") ++
          ["program m1 xt with fast", "  m1.g gg", "  m1.h gh", "  m1.s gs", "  m1.xa gxa"] ++
          Enum.flat_map(
            spec.ks,
            &(["  m1.x#{&1} gx#{&1}", out_line(&1, by[&1])] ++ array_lines(&1, spec, by[&1]))
          ),
        "\n"
      ) <> "\n"

    {:ok, config} = Logex.Configuration.compile("plant", text, %{"xt" => program})

    reached_when(
      Enum.any?(spec.ks, &(ins[&1] != spec.types[&1] or outs[&1] != spec.types[&1])),
      :resource_widened
    )

    for type <- [xa_in | Map.values(ins)], do: reached({:point, type})

    {rt, _model, log} =
      Enum.reduce(0..(cycles - 1), {Runtime.start(config), initial(spec), []}, fn n,
                                                                                  {rt, model, log} ->
        sample = points(spec, ins, xa_in)
        {rt, _outputs, events} = Runtime.cycle(rt, min(n, 1) * 10, sample)
        model = take(spec, model, widened_points(spec, ins, xa_in, sample))
        {model, faults} = scan(spec, model, n * 10, n == 0)

        assert events == [
                 {:ran, "fast", "m1", n * 10}
                 | Enum.map(faults, &{:fault, "fast", "m1", fault(&1)})
               ],
               text

        reached_when(faults != [], :resource_event)

        for k <- spec.ks do
          out_held(rt, {k, by[k], outs[k], spec.types[k]}, model, text)
          held_array = Map.new(model["a#{k}"], fn {at, v} -> {at, held(arrays[k], v)} end)
          assert Runtime.get!(rt, "ga#{k}") === listed(held_array, spec.dims[k]), text
          elements_reached(by[k], {arrays[k], spec.types[k]})
        end

        assert Runtime.get!(rt, "m1.c[0].cv") === model["c"][[0]]["cv"]
        {rt, model, [events | log]}
      end)

    Enum.reverse(log) ++ [retyped(rt, {spec, program, ins, outs}, text)]
  end

  defp out_line(k, {:whole, _}), do: "  m1.y#{k} gy#{k}"
  defp out_line(k, {:element, _}), do: "  m1.y#{k} gv#{k}[1]"

  defp array_lines(k, _spec, {_, :whole}), do: ["  m1.a#{k} ga#{k}"]

  defp array_lines(k, spec, {_, :elements}) do
    for at <- indexes(spec.dims[k]),
        do: "  m1.a#{k}[#{Enum.join(at, ",")}] ga#{k}[#{Enum.join(at, ",")}]"
  end

  defp out_held(rt, {k, {:whole, _}, out, _type}, model, text),
    do: assert(Runtime.get!(rt, "gy#{k}") === held(out, model["y#{k}"]), text)

  defp out_held(rt, {k, {:element, _}, out, type}, model, text) do
    assert Runtime.get!(rt, "gy#{k}") === zero(out), text
    assert Runtime.get!(rt, "gv#{k}") === [zero(out), held(out, model["y#{k}"])], text
    reached_when(out in @reals and type not in @reals, :element_out_into_real)
  end

  defp elements_reached({_, :elements}, {array, type}) when array != type,
    do: reached(:elements_out)

  defp elements_reached(_by, _types), do: :ok

  # A configuration's edit that changes a global's type, to another that still widens into
  # the program's input, is refused at its line in its words; one that gives an output's
  # global an initial value reports it, as declared.
  defp retyped(rt, {spec, program, ins, outs}, text) do
    k = pick(spec.ks)
    narrower = for t <- @types, widens?(t, spec.types[k]), t != ins[k], do: t
    typed = retyped_global(narrower, {k, ins[k]}, text)
    {:ok, candidate} = Logex.Configuration.compile("plant", elem(typed, 0), %{"xt" => program})
    assert ConfigEdit.accept(rt, candidate) |> refused() == elem(typed, 1), elem(typed, 0)
    reached_when(elem(typed, 1) != :accepted, {:edit_refused, :global})

    {:lit, value, spelling} = other_literal(outs[k], zero(outs[k]))

    given =
      String.replace(
        text,
        "var_global gy#{k} #{outs[k]}\n",
        "var_global gy#{k} #{outs[k]} #{spelling}\n"
      )

    {:ok, candidate} = Logex.Configuration.compile("plant", given, %{"xt" => program})
    {:ok, _edit, forecast} = ConfigEdit.accept(rt, candidate)

    assert for({:initial_changed, _, _} = r <- forecast, do: r) == [
             {:initial_changed, "gy#{k}", {zero(outs[k]), global_declared(outs[k], value)}}
           ],
           given

    reached(:global_initial)
    {:retyped, elem(typed, 1), forecast}
  end

  # A global's real literal is held as its type's nearest value as the configuration is
  # read, an integer one as written: so a global's report gives it, where a tag's gives the
  # literal as declared (PLAN M5-15 question 2).
  defp global_declared(type, value) when type in @reals and is_float(value), do: held(type, value)
  defp global_declared(_type, value), do: value

  defp retyped_global([], _k_type, text), do: {text, :accepted}

  defp retyped_global(narrower, {k, was}, text) do
    type = pick(narrower)

    {String.replace(text, "var_global gx#{k} #{was} at", "var_global gx#{k} #{type} at"),
     [
       {5 + k,
        "`gx#{k}` is #{a(was)} global in the running configuration and #{a(type)} in the candidate: a global's type changes only with a restart"}
     ]}
  end

  defp refused({:error, diagnostics}), do: Enum.map(diagnostics, &{&1.line, &1.message})
  defp refused({:ok, _edit, _forecast}), do: :accepted

  defp points(spec, ins, xa_in) do
    {_xa_type, xa_n} = spec.xa

    xa =
      case :rand.uniform(2) do
        1 -> %{"gxa" => for(_ <- 1..xa_n, do: value(xa_in))}
        2 -> %{"gxa[#{Enum.random(0..(xa_n - 1))}]" => value(xa_in)}
      end

    %{"gg" => pick([0, 1, 1]), "gh" => pick([0, 0, 1]), "gs" => pick([0, 1, 1, 2, -1, 9])}
    |> Map.merge(Map.new(spec.ks, &{"gx#{&1}", value(ins[&1])}))
    |> Map.merge(xa)
  end

  # A point's value as its global holds it, then widened into the program's input by value.
  defp widened_points(spec, ins, xa_in, sample) do
    {xa_type, _n} = spec.xa

    Map.new(sample, fn
      {"gxa", list} ->
        {"xa", Enum.map(list, &held(xa_type, taken(xa_in, &1)))}

      {"gxa" <> at, v} ->
        {"xa" <> at, held(xa_type, taken(xa_in, v))}

      {"gx" <> k, v} ->
        {"x" <> k, held(spec.types[String.to_integer(k)], taken(ins[String.to_integer(k)], v))}

      {"g" <> name, v} ->
        {name, v}
    end)
  end
end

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
    instance has run since the last start or restart;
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
      restarted: false
    }

    Enum.reduce(1..steps, w, fn _, w -> act(step(w), w) end)
  end

  defp act(:cycle, w) do
    {rt, _outputs, _events} = Runtime.cycle(w.rt, 10, %{"pb" => pick([0, 1])})
    %{w | rt: rt, scanned: true}
  end

  defp act(mode, w) when mode in [:warm, :cold] do
    reach(:restart_in_edit, w.edit != nil)
    %{w | rt: Runtime.restart(w.rt, mode), scanned: false, restarted: w.edit != nil}
  end

  defp act(:accept, w) do
    running = running(w)
    spec = candidate(running.spec)
    accepted(config(spec), spec, %{w | spec: running.spec, config: running.config})
  end

  defp act(:test, w), do: switched(ConfigEdit.test(w.edit, w.rt), :testing, w.candidate, w)
  defp act(:untest, w), do: switched(ConfigEdit.untest(w.edit, w.rt), :untested, w.original, w)

  defp act(:assemble, w) do
    {_config, rt, report} = ConfigEdit.assemble(w.edit, w.rt)
    reach(:assembled, true)
    ended({checked(report, w.candidate, {w, rt}), true}, w.candidate, w)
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
    %{w | edit: edit, stage: stage, rt: rt, scanned: true}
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
        restarted: false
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

    for point <- frozen_points(started.spec),
        not held?(held, point),
        point not in added,
        w.scanned do
      reach(:frozen_kept, true)

      assert Runtime.get!(after_cycle, point) == Runtime.get!(w.rt, point),
             "#{point} moved unreported: #{inspect(report)}"
    end

    after_cycle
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
