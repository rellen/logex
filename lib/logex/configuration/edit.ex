defmodule Logex.Configuration.Edit do
  @moduledoc """
  A staged edit of a running configuration (OE-2, `docs/organisation.md` §4.9, "OE-2's
  design"): a candidate configuration is accepted against the resource that runs the
  original, `%Logex.Runtime{}`, tested in it, untested, and assembled or cancelled, with
  `Logex.Edit`'s steps and report over a whole plant (decision 59). Every step is taken
  between two cycles and returns a report.

      {:ok, edit, forecast}     = Logex.Configuration.Edit.accept(runtime, candidate)
      {edit, runtime, report}   = Logex.Configuration.Edit.test(edit, runtime)   # the candidate runs
      {edit, runtime, report}   = Logex.Configuration.Edit.untest(edit, runtime) # the original again
      {edit, runtime, report}   = Logex.Configuration.Edit.test(edit, runtime)
      {config, runtime, report} = Logex.Configuration.Edit.assemble(edit, runtime)

  | Step | Taken from | `Logex.Runtime.cycle/3` then runs | The resource |
  |---|---|---|---|
  | `accept/2` | — | the original | read for the forecast, unchanged |
  | `test/2` | accepted, untested | the candidate | switched to the candidate |
  | `untest/2` | testing | the original | switched back |
  | `assemble/2` | testing | the candidate; the edit ends | pruned to the candidate |
  | `cancel/2` | accepted | the original; the edit ends | unchanged but for its generation; the report is `[]` |
  | `cancel/2` | untested | the original; the edit ends | pruned to the original |

  The resource carries the configuration it runs, so the host chooses nothing to scan:
  `running/1` says what a cycle runs, and the host keeps the runtime each step returns. A
  `Logex.Runtime.restart/2` during an edit keeps its stage (decision 65).

  **Accept** reads the running configuration from the resource: `accept/2` checks the
  candidate against it and the resource, and changes nothing. Its forecast is the report a
  test taken now would give, the switch computed over the resource as it is and thrown
  away (decision 27); a test taken later reads the resource as it is then.

  It refuses, as `{:error, diagnostics}` at stage `:edit`, what may change only with a
  restart: a task added or removed, the continuous task's line among them; a task made
  continuous, or a continuous one made timed, keeping its name, which is that task's one
  refusal, so no instance that names it is told it moved (decision 129); a task's `single`
  added, removed or changed; an event task's interval added or removed; an instance both
  configurations run as one type moved to another task, or to or from none, an instance
  with no task and one `with` the continuous task being in one place, so that `with main`
  added or taken away moves nothing, and the continuous task named where it is declared; a global's type; located I/O, a located global
  added, removed or moved, or a location added to or taken from a global, a device being
  only its points' prefix, since M5-13 a located array's by the range its elements occupy,
  `card.i.0` to `card.i.7`, so that one grown or shrunk is refused for its range, and since
  decision 244 for its range alone, an unlocated array grown for its type (decision 157);
  and, in each program type an instance runs as that type in
  both, every type change `Logex.Edit` refuses, a member's by its path. The configuration's
  own refusals come first, each in the candidate's `file` at its element's line, in line
  order, an element only the running configuration has last, with no line, its line in the
  running configuration named in its text, its removed tasks before its removed located
  globals, each in its order there; then each program type's, in the order of its first
  such instance in the candidate, each in that type's own `file` (fix F15). A candidate's
  warnings stop nothing. Since RV-3's review it refuses too a connection that would hold a
  point from a var_output of another type than the point's (decision 347's hold, below,
  decision 374), and since decision 388 one that would hold a var_output a rung of its
  program reads, naming that rung's line, since the hold would change what the rung
  gives, and since the review of RV-10 one whose var_output the configuration started
  wires to another point too, naming that point, since the hold would move it
  (decision 428): a candidate's at its line, among the others, and one of the running
  configuration that an untest would hold after them, its line there named.

  **A switch**, `test/2` or `untest/2`, moves the resource from the configuration it stops
  to the one it starts, writes it in the resource, which then runs the latter, and prunes
  nothing but, at the first test, what an edit this one superseded left (decision 66):
  - at an edit's first test, the resource runs the original and holds nothing of this
    edit's, so an instance set aside, or a global the original does not declare, was left
    by an earlier edit, accepted over the same resource and never ended, under another
    candidate. It is dropped before the switch, as a prune drops it, `{:instance_pruned,
    name, type}` and `{:pruned, name, value}`, so that no instance comes back, and no
    global keeps a value, that this edit's programs never ran: a candidate that runs or
    declares it again starts it as `Logex.Runtime.start/1` would;
  - an instance both configurations run as one program type, a *kept* instance, moves
    through `Logex.Edit`'s per-instance switch, by one plan per program type and
    direction built at accept (fix F5), its reports named by its path, `m1.t1`. Each
    global is merged into its state by the var_externals of the program the switch stops,
    and each var_external of the program started is split off again after, with any of
    the program stopped's that the one started does not declare, so no instance's state
    holds one (decisions 45 and 49), and the plan knows them, so no start rule starts one
    and none is reported as a changed initial value. No switch writes a global: a
    var_external of the program started that the program stopped declares as its own tag,
    or not at all, has that own value dropped, `{:joined, path, {own, global}}`, `own` nil
    where it had none, and reads the shared global from its next scan (decision 55); one of
    the program stopped that the one started declares as its own tag keeps the global's
    value as its own, `{:left, path, value}` (decision 25). A timer resumes from the
    resource's clock, and the switch gives the instance that clock as its `now`, reading
    the instance's own `now` first (decision 56), by one rule (decisions 339 to 341,
    `Logex.Edit`'s rules): a timer's time runs only while a program that runs it holds
    the instance, and not while the instance is set aside. A switch with no scan of the
    instance and no time since this edit's last one only gives it back to the program
    that held it before, giving back what that switch moved (fix F11) and resuming
    nothing more; any other ends the hold of the program it stops, scanned or not,
    whoever scanned last, and a timer that program does not run and the one started
    does is resumed by that hold alone, the time before it caught up, so a timer comes
    back with exactly the time it had, by the resource's clock: a step's `elapsed_ms`
    moves no clock, so each switch is taken at the resource's `now`, its last cycle's,
    and the time from that cycle to the step goes to the program the step leaves holding
    the instance, a timer's `last` never past its instance's `now` (decisions 188 and
    343);
  - an instance only the configuration started runs, or one it runs as another program
    type (decision 43), which may run on another task (decision 61), comes back from
    aside where an earlier switch of this edit set it aside, as it was, its `now` the
    resource's and each timer that was timing resumed by the time it was aside alone,
    at any depth, an element of an array of timers or of a user block's instances among
    them, `c1.lube[1]` or `c1.oil[1].lube` (since decision 340's review), `:resumed` by
    its path, since the edit stopped it, not its logic (decision 57), and
    the time the program that held it before held it is the timer's (decision 340),
    `{:instance_back, name, type}`; or is started as `Logex.Runtime.instance/1` starts it,
    its var_externals dropped as `start/1` drops them, `{:instance_added, name, type}`;
  - an instance only the configuration stopped runs, or the old state of one retyped, is
    set aside, kept unused and never scanned, `{:instance_stopped, name, type}`;
  - a global only the configuration started declares starts at
    `Logex.Configuration.initial/1`, `{:added, name, value}`, at the switch that first
    finds it missing; one only the configuration stopped declares is kept unused, so an
    instance set aside that reads it finds it if it comes back; and a kept global whose
    initial value changed keeps its running value until `Logex.Runtime.restart/2`,
    `{:initial_changed, name, {old, new}}` (decision 44); and since decision 302 a kept
    global whose `retain` the edit adds or takes away keeps its value, nothing written,
    `{:retain_added, name, value}` or `{:retain_removed, name, value}`, the value it holds,
    which the next warm restart keeps or puts back (decision 278), `non_retain` and no
    qualifier one;
  - a task whose interval changed is next due at `min(next_due, now + new interval)`
    (decision 40), `{:interval, task, {old, new}}`, and `{:next_due, task, {from, to}}`
    where that moves it, `now` the step's time: the resource's, plus the `elapsed_ms`
    since its last cycle that `test/3` and `untest/3` take, and `accept/3` for its
    forecast, 0 unless given, so that a host whose clock has moved on since the last
    cycle, as `Logex.Runner`'s has, counts the new interval from the edit (decision 139);
    the step moves no clock, the resource's `now` and a resumed timer's staying the
    resource's; its trigger's last sample is kept, so no switch fires an event;
  - a task whose priority changed is reported, `{:priority, task, {old, new}}`: the next
    cycle's sort reads it, so it needs no state;
  - a task whose watchdog changed is reported, `{:watchdog, task, {old, new}}`, in ms, 500
    for none, so `watchdog 500` written where a line had none reports nothing: the runner
    reads it at each step it times, and the resource holds no state for it (M4-2,
    decision 129);
  - the order of the instances on each task, and of the tasks, is configuration, not
    state, so a reorder is allowed (decision 62) and reported where the names both
    configurations have there change their order among themselves: `{:order, task,
    names}`, `task` `:none` for the task-less instances, or the continuous task's name,
    under which they and the instances `with` it are one order (decision 129), and `:tasks`
    for the timed tasks, the continuous task's place among them no order, since it is
    never due and takes part in no tie (decision 129), `names` every name there in its
    new order;
  - the wiring is derived again from the configuration started, so a var_input's new
    connection is read at its instance's next scan.

  **Held outputs** (decisions 20 and 58). A global the configuration a step stops drives,
  where a connection copies out a var_output its program writes (`Logex.Walk.writes/1`) or
  a program writes it through a var_external, and the configuration it starts declares
  and does not drive, holds its value, and every step of that direction reports it,
  `{:held, global, value}`, its value in the resource, which is what the next cycle's
  outputs give for an output point. A connection whose var_output the program no longer
  writes copies out a frozen value, so its point holds too. Each kept instance's own
  var_outputs come by path beside it, as `Logex.Edit` reports them, so a held point is
  named both as the point the operator sees and as the output the programmer changed.
  Test, its forecast and assemble report what the original drives and the candidate
  does not; untest, and cancel after an untest, the reverse. Both are read from the two
  configurations alone, once at accept.

  **A held point stays held** (decision 347, the maintainer, 2026-11-01). A connection of
  the configuration a switch starts whose var_output no rung of its program writes copies
  that var_output's frozen value out at every cycle, so where it drives a global the
  switch holds, or an element of an array held whole, the var_output starts at the
  global's value, `{:holds, "m2.aux", 0}`, by the instance's path, and the point holds as
  the forecast and every report say until a rung writes it: one the candidate wires for
  the first time, in a kept instance (written before the plan's switch where the state
  holds it, so that the switch's own reports of it are of the value after, and after the
  plan's where only the program started declares it), in an instance it adds or retypes,
  and an element of an array var_output, `{:holds, "m2.o[1]", 0}`. Since RV-3's review an
  array var_output wired whole drives, in the configuration a switch starts, only the
  elements its program writes, unless it writes any through a tag subscript, so that
  each element it copies out frozen is held so too, `{:holds,
  "m1.o[2]", 0}`, where until then one element written drove the whole array; in the
  configuration a switch stops it drives the array whole, as decision 232 has it, but an
  element a kept instance copies out frozen through that same connection in both is held
  by neither, since nothing of it changes. Since decisions 386 and 387 (the maintainer,
  2026-11-01) a point the configuration a switch starts copies out frozen through a
  connection the one it stops does not make, or makes of an instance it runs as another
  type, holds too, and is reported `{:held, global, value}` as one decision 347 holds: a
  point rewired from one var_output no rung writes to another, `m1.aux k2` made `m1.aux2
  k2`, a point no connection drove that is newly wired from one, and a point an instance
  the edit retypes copies out through the same connection in both, whose new type's
  var_output is another (decision 423), a scalar, an element and each element of an
  array wired whole its program does not write, both ways, an untest's among them
  (decision 422), so that the point keeps its value until a rung writes the var_output,
  where until RV-10 it moved at the first cycle with an empty forecast. A var_output that
  holds the value already is not written. One of another type than its point's cannot
  hold every value the point may, so accept refuses its connection (decision 374), one
  decisions 386 and 387 hold among them, told as the one the candidate holds or an untest
  holds, but a kept instance's own connection that both configurations make, which copied
  the point's value out and so holds it from the instance's first run on; before that
  run, one whose type does not hold the point's value is left as it is (decision 374).
  And since decision 388 accept refuses a connection that would hold a var_output a rung
  of its program reads, `xic aux ote lamp`, its element `o[1]` or `o[i]`, any element
  through a tag subscript, or a bit of it, `w.3` (decision 424), and since the review of
  RV-10 a read in any slot that reads, a compare's, an add's or a move's value among
  them, and of the var_output as a tag subscript or a bit number in any slot, a write's
  among them, `xic a[idx]`, `ote o[idx]` or `xic w.[n]`, and of any element of an array
  var_output held whole, since the hold would turn the lamp off while the report said only
  that `aux` holds: `` `m1.aux` is a var_output no rung of `motor` writes and line 9 of
  `motor` reads, wired to `k2`, a global the candidate holds: ... ``. A kept instance's own
  connection both configurations make is excepted, since it holds the point's value from
  the instance's first run on; since the review of RV-10 accept refuses it where the
  var_output a rung reads holds another value than its point now, as only a start or a
  restart before that first run leaves it, `` ... and holds 0 where `k2` holds 1 until `m1`
  first runs after a start or a restart: ... ``, takes it once the instance has run, and
  no switch starts such a var_output at its point's value, so a restart after accept
  leaves it as it is, as decision 374 leaves its own (decision 424). And since the review of
  RV-10 accept refuses a connection whose var_output, or an element of one, the
  configuration started wires to another point too, `m1.aux` held at `k3`'s 0 and wired
  to `k2` at 1 as well, since the hold would move that other point while every report
  said only that the first held: `` `m1.aux` is a var_output no rung of `motor` writes,
  wired to `k3`, a global the candidate holds, and to `k2`: holding it would move `k2`, so
  a held point is wired to a var_output that drives another point only with a restart
  ``, an element wired alone and in its array wired whole among them, both ways, a kept
  instance's own connections both configurations make, which hold one value, the
  var_output's, excepted (decision 428). The next switch of the same edit
  first gives back each such write in an instance both configurations run as one type,
  where the var_output still holds what it wrote and no restart came since, `{:hold_undone,
  "m1.aux", 1}`, as fix F11 gives back a resume, so that a test and an untest with no
  cycle between leave the state as it was and no copy-out of the configuration it starts
  meets the other's hold; an instance the switch adds or brings back is set aside by the
  next one, and its hold taken again at the one after. A restart is read from the
  resource's restart count, which each `Logex.Runtime.restart/2` moves on by one, so that
  no cycle after it, and no switch before the instance's first scan, makes a give-back
  overwrite what the restart left, where until RV-3's review the instance's `first` stood
  for it. Assemble and cancel, which report each held point too, start each such
  var_output of the configuration they keep at its point's value again where it holds
  another, which only a restart since the last switch leaves, `{:holds, "m1.aux", 0}`, so
  that the point holds as they report, where until RV-3's review they wrote nothing and
  the point moved at the var_output's next copy-out.

  **Assemble** (from test) and **cancel** (after an untest) are not switches: each prunes
  the resource to the configuration it keeps, each kept instance by its type's plan, by
  path, as `Logex.Edit` prunes one; every instance set aside, `{:instance_pruned, name,
  type}`; and every global the kept configuration does not declare, `{:pruned, name,
  value}`. Since decision 315 each prune drops, besides, whatever a kept instance holds
  that its running program does not declare, at any depth, whatever left it there, a
  tag an edit this one superseded switched in among it, `{:pruned, "m1.spare", 4}`, by
  its path as `Logex.Edit`'s kind, where until then only the type's plan pruned it, so an
  instance the edit retyped kept such a tag until a restart. Cancel from accept changes
  nothing but the resource's generation, which it moves on by one (decision 64), and
  reports `[]`, so what a superseded edit left stays, unused, for the next edit's first
  test, its next prune, or a restart, to drop.

  **A restart during an edit** (decision 65) restarts the instances of the configuration
  the resource runs, drops those set aside and the globals only the other configuration
  declares, and keeps the generation and the edit's stage: the next switch starts again
  what it dropped, `:instance_added` and `:added`. It moves the resource's restart count
  on, so the next switch gives back none of the last one's holds, and the next assemble or
  cancel holds each held point again (decision 347, since RV-3's review).

  **The report** is a list of `{kind, name, detail}`, sorted, at most one entry per kind
  and name, the kinds an open set a host must tolerate. A global, task or instance is
  named by its own name, since they share one namespace, and anything inside an instance
  by its path. Each kept instance's switch and prune give `Logex.Edit`'s kinds, by path,
  `{:preset, "m1.t1", {5000, 6000}}`, as its moduledoc's table says, among them a member
  input no logic of the instance's program writes any more, `{:unwritten, "m1.lube.r", 1}`
  (decision 96), and since M6-7 a path of the instance whose retention the edit changes,
  `{:retain_added, "t1.boxes", %{...}}`, beside a global's by its name (decision 302).
  The configuration's:

  | Kind | Name | Detail | Given by |
  |---|---|---|---|
  | `:instance_added` | instance | its program type: started as `Logex.Runtime.instance/1` starts it, holding no var_external | a switch |
  | `:instance_stopped` | instance | its program type: set aside, its state kept unused | a switch |
  | `:instance_back` | instance | its program type: back from aside as it was set aside, its timers resumed | a switch |
  | `:instance_pruned` | instance | its program type: its state dropped | assemble, cancel; a first test, what a superseded edit set aside |
  | `:added` | global | the initial value it starts at | a switch |
  | `:initial_changed` | global | `{old, new}`: the running value is kept until a restart | a switch |
  | `:retain_added` | global | the value it holds, which a warm restart now keeps; nothing is written (decision 302) | a switch |
  | `:retain_removed` | global | the value it holds, which a warm restart no longer keeps; nothing is written (decision 302) | a switch |
  | `:pruned` | global | the value it had | assemble, cancel; a first test, what a superseded edit kept unused |
  | `:held` | global | its value, which nothing drives any more, an array's as a list | every step |
  | `:holds` | `instance.member` | the held global's value, which a var_output no rung writes, wired to it, starts at (decision 347) | a switch; assemble and cancel, where a restart since the switch left it another |
  | `:hold_undone` | `instance.member` | the value it had before the edit's last switch started it at a held global's (decision 347) | a switch |
  | `:interval` | task | `{old, new}`, in ms | a switch |
  | `:next_due` | task | `{from, to}`, in ms: decision 40's move | a switch |
  | `:priority` | task | `{old, new}` | a switch |
  | `:watchdog` | task | `{old, new}`, in ms, 500 for none: the runner's to read (decision 129) | a switch |
  | `:joined` | `instance.tag` | `{own, global}`: the own value dropped, nil for none, and the global it reads | a switch |
  | `:left` | `instance.tag` | the global's value, now the instance's own | a switch |
  | `:order` | task, `:none` or `:tasks` | the names there in their new order | a switch |

  The writes a report lists, applied to the resource before its step, give the resource
  after it: OE-1's by path, as `Logex.Edit`'s moduledoc lists them, and `:instance_added`,
  `:instance_stopped`, `:instance_back`, `:instance_pruned`, `:added`, `:pruned`,
  `:next_due`, `:joined`, `:left`, `:holds` and `:hold_undone`, with each kept instance's
  `switched` and block list as OE-1 states them, and the `now` of a kept instance and of
  one back from aside the resource's (decisions 56 and 57). A first test's
  `:instance_pruned` and `:pruned` are written before the rest, since what they drop is gone
  before the switch, which may start it again under the same name (decision 66), and an
  instance's `:hold_undone` and `:holds` in the report's order, after its `:added` and an
  added instance's `:instance_added`. The other kinds state facts. A value is given as a
  report gives one to a host, an array's, a global's among them, as a list.

  **Host mistakes** raise `ArgumentError`, each with a message a test pins. Accept checks
  the runtime, with `Logex.Runtime`'s own message, and since decision 200 each program
  type it runs, as `Logex.Configuration.check/1` checks a program edited by hand after it
  compiled (`Logex.Program.edited_by_hand/1`), in name order; then its `elapsed_ms`, a non-negative
  integer, in `Logex.Runtime.cycle/3`'s words; then the candidate, as
  `Logex.Runtime.start/1` checks a configuration, with its messages, a candidate that
  `Logex.Configuration.check/1` refuses among them (decision 63); then that the candidate
  keeps the running configuration's name. A step checks the edit, then the runtime, then
  a switch's `elapsed_ms`, as accept does, then that the edit is current, its generation and then the configuration the resource runs,
  then the stage, in OE-1's words. The generation (decision 60) is moved on by every step
  but accept, so a step on an edit that has ended, or one another edit has stepped past,
  is refused. Two resources started from one configuration are equal, plain data, so an
  edit accepted on one may be stepped on the other while their generations agree: that is
  outside the contract, as is an edit built or changed by hand.
  """

  alias Logex.{
    Compiler,
    Configuration,
    Declarations,
    Diagnostic,
    FbType,
    Instance,
    Program,
    Runtime,
    Tag
  }

  alias Logex.Walk
  alias Logex.Edit.Plan

  # `aside_at`, since decision 340: the time each instance this edit set aside was set
  # aside, by name, so that one brought back counts only that time as uncounted.
  # `holders`, since decision 347: for each direction, the connections of the
  # configuration it starts whose var_output no rung writes and which drive a global that
  # direction holds, read at accept from the two configurations alone, as `held` is; and
  # `holds`, the var_outputs the last switch started at a held global's value, by
  # `{instance, member}`, each `{old, new, restarts, slot}`, which the next switch gives
  # back where the var_output still holds `new` and the resource's restart count is still
  # `restarts`.
  @enforce_keys [:original, :candidate, :stage, :plans, :held, :records, :generation]
  defstruct [
    :original,
    :candidate,
    :stage,
    :plans,
    :held,
    :records,
    :generation,
    aside_at: %{},
    holders: %{test: [], untest: []},
    holds: %{}
  ]

  @typedoc """
  A staged edit of a running configuration (OE-2): opaque, the host's to hold between its
  steps and hand back to the next, with the resource each step returns.
  """
  @opaque t :: %__MODULE__{}

  @typedoc "Where an edit stands: accepted, under test, or untested."
  @type stage :: :accepted | :testing | :untested

  @typedoc """
  What a step did, sorted: each entry a kind of the moduledoc's table, `Logex.Edit`'s by
  path among them, what it names, an instance, a global, a task, a path, or `:none` or
  `:tasks` for an `:order`, and its detail. An open set: a host tolerates a kind it does
  not know.
  """
  @type report :: [{kind :: atom, name :: String.t() | :none | :tasks, detail :: term}]

  @doc """
  Accepts `candidate` against `runtime`, the resource that runs the original:
  `{:ok, edit, forecast}`, the forecast being the report a test taken `elapsed_ms` after
  the resource's last cycle would give (decision 139), or
  `{:error, diagnostics}` when the candidate changes what may change only with a restart.
  Nothing is changed.

  **Its cost** (decision 513). An accept plans each program type once, walking what both
  versions write, and counts a write through a tag subscript, `move x lane_t[i].pre`, as
  a write of every element the subscript may reach, so its cost grows as such writes
  times the array's elements: a sorter's `var lane_t ton[4096]` with 40 such rungs takes
  some 0.5 s to accept, and one of `ton[65536]` with 10 some 4.1 s (RV-20's figures, the
  least of three on one machine). The accept is the caller's work, the HMI's that asked.
  """
  @spec accept(Runtime.t(), Configuration.t()) ::
          {:ok, t, report} | {:error, [Logex.Diagnostic.t(), ...]}
  @spec accept(Runtime.t(), Configuration.t(), non_neg_integer) ::
          {:ok, t, report} | {:error, [Logex.Diagnostic.t(), ...]}
  def accept(runtime, candidate, elapsed_ms \\ 0) do
    %{config: original} = runtime = Runtime.fields(runtime!(runtime))
    edited!(original)
    at = at!(runtime, elapsed_ms)
    _ = candidate!(candidate)
    named!(original, candidate)
    stopped = %{test: drives(original, :stopped), untest: drives(candidate, :stopped)}

    held = %{
      test: held({original, stopped.test}, candidate),
      untest: held({candidate, stopped.untest}, original)
    }

    wires = %{test: held_wires(candidate, held.test), untest: held_wires(original, held.untest)}
    reads = %{test: type_reads(candidate, wires.test), untest: type_reads(original, wires.untest)}

    accepted(
      refused(original, candidate, misheld(original, candidate, {wires, stopped, reads}, runtime)) ++
        retyped(original, candidate),
      {runtime, at},
      {candidate, held, unread(original, candidate, {wires, reads})}
    )
  end

  defp accepted(
         [],
         {%{config: original, generation: generation} = runtime, at},
         {candidate, held, wires}
       ) do
    edit = %__MODULE__{
      original: original,
      candidate: candidate,
      stage: :accepted,
      plans: plans(original, candidate),
      held: held,
      holders: %{test: holders(wires.test), untest: holders(wires.untest)},
      records: %{},
      generation: generation
    }

    {_changes, _records, forecast} = switch(edit, {runtime, at}, :test)
    {:ok, edit, forecast}
  end

  defp accepted(diagnostics, _runtime, _candidate), do: {:error, diagnostics}

  @doc """
  Runs the candidate in the resource, from accept or after an untest, `elapsed_ms` after
  the resource's last cycle, the step's time for decision 139.
  """
  @spec test(t, Runtime.t()) :: {t, Runtime.t(), report}
  @spec test(t, Runtime.t(), non_neg_integer) :: {t, Runtime.t(), report}
  def test(edit, runtime, elapsed_ms \\ 0) do
    edit = edit!(edit)
    runtime = runtime!(runtime)
    at = at!(Runtime.fields(runtime), elapsed_ms)
    tested(edit, {current!(edit, runtime), at})
  end

  defp tested(%__MODULE__{stage: stage} = edit, timed) when stage in [:accepted, :untested],
    do: stepped(edit, timed, :test, :testing)

  defp tested(edit, _timed), do: stage!(edit, "test", "accepted or untested")

  @doc """
  Runs the original in the resource again, from test, `elapsed_ms` after the resource's
  last cycle, as `test/3` takes it.
  """
  @spec untest(t, Runtime.t()) :: {t, Runtime.t(), report}
  @spec untest(t, Runtime.t(), non_neg_integer) :: {t, Runtime.t(), report}
  def untest(edit, runtime, elapsed_ms \\ 0) do
    edit = edit!(edit)
    runtime = runtime!(runtime)
    at = at!(Runtime.fields(runtime), elapsed_ms)
    untested(edit, {current!(edit, runtime), at})
  end

  defp untested(%__MODULE__{stage: :testing} = edit, timed),
    do: stepped(edit, timed, :untest, :untested)

  defp untested(edit, _timed), do: stage!(edit, "untest", "under test")

  # A switch, written into the resource by Logex.Runtime.edited/2, which moves its
  # generation on; the edit expects the new one. The switch reads the resource's fields
  # (Logex.Runtime.fields/1), as every step's own reads do, so that the resource stays
  # opaque here (decision 515 (c), RV-24).
  defp stepped(edit, {runtime, at}, direction, stage) do
    {changes, {records, aside_at, holds}, report} =
      switch(edit, {Runtime.fields(runtime), at}, direction)

    runtime = Runtime.edited(runtime, changes)
    %{generation: generation} = Runtime.fields(runtime)

    {%{
       edit
       | stage: stage,
         records: records,
         aside_at: aside_at,
         holds: holds,
         generation: generation
     }, runtime, report}
  end

  @doc """
  Keeps the candidate, from test, and ends the edit: what only the original has is pruned.
  Returns the candidate, the configuration the resource runs from now on.
  """
  @spec assemble(t, Runtime.t()) :: {Configuration.t(), Runtime.t(), report}
  def assemble(edit, runtime) do
    edit = edit!(edit)
    assembled(edit, current!(edit, runtime!(runtime)))
  end

  defp assembled(%__MODULE__{stage: :testing} = edit, runtime) do
    {runtime, report} = prune(edit, runtime, :test)
    {edit.candidate, runtime, report}
  end

  defp assembled(edit, _runtime), do: stage!(edit, "assemble", "under test")

  @doc """
  Keeps the original and ends the edit: from accept, the resource unchanged but for its
  generation, and the report `[]`; after an untest, what only the candidate has pruned.
  Returns the original.
  """
  @spec cancel(t, Runtime.t()) :: {Configuration.t(), Runtime.t(), report}
  def cancel(edit, runtime) do
    edit = edit!(edit)
    cancelled(edit, current!(edit, runtime!(runtime)))
  end

  defp cancelled(%__MODULE__{stage: :accepted} = edit, runtime),
    do: {edit.original, Runtime.edited(runtime, %{}), []}

  defp cancelled(%__MODULE__{stage: :untested} = edit, runtime) do
    {runtime, report} = prune(edit, runtime, :untest)
    {edit.original, runtime, report}
  end

  defp cancelled(edit, _runtime), do: stage!(edit, "cancel", "accepted or untested")

  @doc "The configuration the resource runs now: the candidate under test, the original otherwise."
  @spec running(t) :: Configuration.t()
  def running(edit), do: run(edit!(edit))

  defp run(%__MODULE__{stage: :testing, candidate: candidate}), do: candidate
  defp run(%__MODULE__{original: original}), do: original

  @doc "Where the edit stands: `:accepted`, `:testing` or `:untested`."
  @spec stage(t) :: stage
  def stage(edit), do: edit!(edit).stage

  # ---- host mistakes ----------------------------------------------------------------------

  # The runtime's own checks, and so its messages: overlaps/1 checks the resource and
  # changes nothing.
  defp runtime!(runtime) do
    _ = Runtime.overlaps(runtime)
    runtime
  end

  # Decision 200: the program types the resource runs, each checked once again as
  # `Logex.Configuration.check/1` checked them where the resource started
  # (`Logex.Program.edited_by_hand/1`, decisions 182 and 197), in name order, so that one a
  # host changed by hand in a resource after its start is refused before an edit plans
  # from it, a line each in one message, in the words every entry point gives.
  defp edited!(%Configuration{programs: programs}) do
    lines = programs |> Enum.sort() |> Enum.flat_map(fn {_, p} -> Program.edited_by_hand(p) end)
    unedited!(lines)
  end

  defp unedited!([]), do: :ok
  defp unedited!(lines), do: raise(ArgumentError, Logex.Declarations.told(lines))

  # Decision 139: the step's time, `elapsed_ms` after the resource's last cycle, counted as
  # Logex.Runtime.cycle/3 counts it, in its words; 0, the resource's own time, by default.
  defp at!(%{now: now}, elapsed_ms) when is_integer(elapsed_ms) and elapsed_ms >= 0,
    do: now + elapsed_ms

  defp at!(_runtime, other),
    do:
      raise(
        ArgumentError,
        "elapsed_ms must be a non-negative integer of milliseconds, got: #{Logex.Lexer.inspected(other)}"
      )

  # Decision 63: one rule for handing a configuration to a running resource, start/1's, its
  # messages for something that is no configuration, for a host mistake check/1 raises, and
  # for every diagnostic check/1 gives.
  defp candidate!(candidate), do: Runtime.start(candidate)

  defp named!(%Configuration{name: name}, %Configuration{name: name}), do: :ok

  defp named!(%Configuration{name: running}, %Configuration{name: candidate}),
    do:
      raise(
        ArgumentError,
        "the candidate is #{quoted(candidate)}, but the running configuration is #{quoted(running)}: " <>
          "an edit keeps the configuration's name"
      )

  defp edit!(%__MODULE__{} = edit), do: edit

  defp edit!(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Configuration.Edit{} from Logex.Configuration.Edit.accept/2, " <>
          "got: #{Logex.Lexer.inspected(other)}"
      )

  # Decision 60: the generation the edit expects, then the configuration the resource runs.
  defp current!(edit, runtime), do: generation!(edit, Runtime.fields(runtime), runtime)

  defp generation!(
         %__MODULE__{generation: generation} = edit,
         %{generation: generation, config: config},
         runtime
       ),
       do: configured!(run(edit) == config, runtime)

  defp generation!(%__MODULE__{generation: expected}, %{generation: generation}, _runtime),
    do:
      raise(
        ArgumentError,
        "this edit expects the resource at generation #{Logex.Lexer.inspected(expected)}, but it " <>
          "is at generation #{Logex.Lexer.inspected(generation)}: the edit has ended, or another edit has stepped since"
      )

  defp configured!(true, runtime), do: runtime

  defp configured!(false, _runtime),
    do:
      raise(
        ArgumentError,
        "this edit is of another configuration than the one the resource runs: accept the " <>
          "candidate against this resource"
      )

  defp stage!(%__MODULE__{stage: stage}, step, wanted),
    do: raise(ArgumentError, "#{step} takes an edit #{wanted}, but this one is #{shown(stage)}")

  defp shown(:testing), do: "under test"
  defp shown(stage), do: Atom.to_string(stage)

  # ---- accept: what may change only with a restart (§4.9) ---------------------------------

  # The configuration's own refusals: each element of the candidate's in line order, then
  # each only the running configuration has, its tasks and then its located globals, each
  # in its order there, whatever their lines in its text. A configuration's lines
  # are all numbers, from text, or all nil, from Elixir (Logex.Configuration.check/1), and
  # the sort is stable, so one from Elixir keeps the candidate's order. Each in the
  # candidate's file.
  defp refused(
         %Configuration{} = original,
         %Configuration{file: file} = candidate,
         {misheld, unheld}
       ) do
    tasks = by_name(original.tasks)
    globals = by_name(original.globals)
    instances = by_name(original.instances)
    kept_tasks = by_name(candidate.tasks)
    kept_globals = by_name(candidate.globals)
    untimed = {untimed(original), untimed(candidate), rekinded(tasks, candidate.tasks)}

    lined =
      for(t <- candidate.tasks, m <- task(Map.get(tasks, t.name), t), do: {t.line, m}) ++
        for(g <- candidate.globals, m <- global(Map.get(globals, g.name), g), do: {g.line, m}) ++
        for(
          i <- candidate.instances,
          m <- moved(Map.get(instances, i.name), i, untimed),
          do: {i.line, m}
        ) ++ misheld

    gone =
      for(t <- original.tasks, not is_map_key(kept_tasks, t.name), do: removed_task(t)) ++
        for(
          g <- original.globals,
          g.at != nil,
          not is_map_key(kept_globals, g.name),
          do: removed_point(g)
        ) ++ unheld

    for {line, message} <-
          Enum.sort_by(lined, &elem(&1, 0)) ++ for(m <- gone, do: {nil, m}),
        do: %Diagnostic{stage: :edit, file: file, line: line, message: message}
  end

  defp by_name(elements), do: Map.new(elements, &{&1.name, &1})

  defp task(nil, %Configuration.Task{name: name}),
    do: ["task #{quoted(name)} is added: a task is added only with a restart"]

  # Decision 129: a task made continuous, or a continuous one made timed, is refused as one
  # change, its kind's, and its single and interval are then not compared.
  defp task(
         %Configuration.Task{continuous: same} = was,
         %Configuration.Task{continuous: same} = task
       ),
       do: single(was.single, task.single, task.name) ++ interval(was, task)

  defp task(was, task),
    do: [
      "task #{quoted(task.name)} is #{kind(was)} in the running configuration and #{kind(task)} " <>
        "in the candidate: a task's kind changes only with a restart"
    ]

  defp kind(%Configuration.Task{continuous: true}), do: "continuous"
  defp kind(%Configuration.Task{single: nil}), do: "periodic"
  defp kind(%Configuration.Task{}), do: "an event task"

  defp single(same, same, _name), do: []

  defp single(was, single, name),
    do: [
      "task #{quoted(name)}'s single changes from #{named(was)} to #{named(single)}: a task's " <>
        "single changes only with a restart"
    ]

  defp named(nil), do: "none"
  defp named(name), do: "#{quoted(name)}"

  # An event task, with the same single in both, whose interval is added or removed. A
  # periodic task always has an interval, so its own changes, decision 40's.
  defp interval(%{single: single, interval: nil}, %{single: single, interval: interval} = task)
       when single != nil and interval != nil,
       do: [event_interval(task.name, "added")]

  defp interval(%{single: single, interval: interval}, %{single: single, interval: nil} = task)
       when single != nil and interval != nil,
       do: [event_interval(task.name, "removed")]

  defp interval(_was, _task), do: []

  defp event_interval(name, how),
    do:
      "task #{quoted(name)} has a single, and its interval is #{how}: an event task's interval " <>
        "is added or removed only with a restart"

  defp removed_task(%Configuration.Task{name: name, line: line}),
    do:
      "task #{quoted(name)}#{running_line(line)} is removed: a task is removed only with a restart"

  defp running_line(nil), do: ""
  defp running_line(line), do: " (line #{line} of the running configuration)"

  defp global(nil, %Configuration.Global{at: nil}), do: []

  defp global(nil, %Configuration.Global{name: name} = global),
    do: ["#{quoted(name)} at #{span(global)} is added: #{located()}"]

  # Decision 244: a located array whose range changes, grown, shrunk, moved, made a scalar
  # or unlocated, `zone_t real[8]` to `real[10]` at `card.i.0`, is refused once, for the
  # range its elements take, where until then it was refused for its type too; the range's
  # refusal says it all, since a restart takes both. One whose range is kept is still told
  # its type, `real[8]` to `int[8]`, and an unlocated array grown is told its type alone
  # (decision 157).
  defp global(%Configuration.Global{} = was, %Configuration.Global{} = global),
    do: kept_global(span(was), span(global), {was, global})

  defp kept_global(same, same, {was, global}), do: typed(was.type, global.type, global.name)

  defp kept_global(was_at, at, {%{type: {:array, _, _}} = was, global}) when was.at != nil,
    do: located(was_at, at, global.name)

  defp kept_global(was_at, at, {_was, %{type: {:array, _, _}} = global})
       when global.at != nil,
       do: located(was_at, at, global.name)

  defp kept_global(was_at, at, {was, global}),
    do: typed(was.type, global.type, global.name) ++ located(was_at, at, global.name)

  defp typed(same, same, _name), do: []

  defp typed(was, type, name),
    do: [
      "#{quoted(name)} is #{Declarations.a_global(was)} in the running configuration and " <>
        "#{Declarations.a_type(type)} in the " <>
        "candidate: a global's type changes only with a restart"
    ]

  defp located(same, same, _name), do: []

  defp located(was, at, name),
    do: [
      "#{quoted(name)} #{where(was, at)} in the candidate: #{located()}"
    ]

  defp where(nil, at),
    do: "has no location in the running configuration and is at #{at}"

  defp where(was, nil),
    do: "is at #{was} in the running configuration and has no location"

  defp where(was, at), do: "is at #{was} in the running configuration and at #{at}"

  # Where a global is, as an edit's refusal names it: its location, or, for a located
  # array (M5-13, decision 156), the range its elements occupy, `card.i.0` to `card.i.7`,
  # so that an array grown or moved is told the points it would take; nil for none.
  defp span(%Configuration.Global{at: nil}), do: nil

  defp span(%Configuration.Global{at: at, type: {:array, _type, dims}}),
    do: ranged(Configuration.location(at), dims, at)

  defp span(%Configuration.Global{at: at}), do: "#{quoted(at)}"

  defp ranged({:ok, {device, io, fields}}, dims, _at) do
    points = Logex.Array.points("", dims, fields)
    {_, _, from} = hd(points)
    {_, _, to} = List.last(points)

    "#{quoted(Enum.join([device, io | from], "."))} to #{quoted(Enum.join([device, io | to], "."))}"
  end

  defp ranged(:error, _dims, at), do: "#{quoted(at)}"

  defp located, do: "located I/O changes only with a restart"

  defp removed_point(%Configuration.Global{name: name, line: line} = global),
    do: "#{quoted(name)} at #{span(global)}#{running_line(line)} is removed: #{located()}"

  # An instance both configurations run as one program type, on another task. One retyped
  # is a new instance, which may run on any task (decision 61). Decision 129: an instance
  # with no task and one `with` the continuous task run in one place, so each is compared
  # as it runs, `with main` added or taken away no move, and one moved to or from the
  # continuous task is told it by the continuous task's name.
  defp moved(
         %Configuration.Instance{type: type, task: was},
         %Configuration.Instance{type: type} = i,
         {was_untimed, untimed, rekinded}
       ),
       do:
         runs_on(
           MapSet.member?(rekinded, was) or MapSet.member?(rekinded, i.task),
           {runs(was, was_untimed), runs(i.task, untimed)},
           i
         )

  defp moved(_added_or_retyped, _instance, _untimed), do: []

  # The tasks made continuous or timed, whose own refusal is the one mistake: an instance
  # that names one is not told it moved as well.
  defp rekinded(was, tasks),
    do:
      MapSet.new(
        for %{name: name, continuous: continuous} <- tasks,
            match?(%{continuous: other} when other != continuous, Map.get(was, name)),
            do: name
      )

  defp runs_on(true, _places, _instance), do: []
  defp runs_on(false, {was, task}, instance), do: placed(was, task, instance)

  defp placed(same, same, _instance), do: []

  # With the untimed instances in both, whatever the continuous task is called: a change of
  # the continuous task's line is the task's own refusal, one mistake one message.
  defp placed({:untimed, _was}, {:untimed, _now}, _instance), do: []

  defp placed(was, task, i),
    do: [
      "#{quoted(i.name)} runs #{with_task(was)} in the running configuration and " <>
        "#{with_task(task)} in the candidate: an instance moves to another task only " <>
        "with a restart"
    ]

  # Where an instance runs: on its timed task, or with the untimed instances, under the
  # continuous task's name, or `:none` where none is declared.
  defp runs(nil, untimed), do: {:untimed, untimed}
  defp runs(untimed, untimed), do: {:untimed, untimed}
  defp runs(task, _untimed), do: task

  defp untimed(%Configuration{tasks: tasks}), do: Enum.find_value(tasks, :none, &continuous/1)

  defp continuous(%Configuration.Task{continuous: true, name: name}), do: name
  defp continuous(_timed), do: nil

  defp with_task({:untimed, :none}), do: "with no task"
  defp with_task({:untimed, task}), do: "with #{quoted(task)}"
  defp with_task(task), do: "with #{quoted(task)}"

  # Fix F5: each program type an instance runs as that type in both, once, in the order of
  # its first such instance in the candidate, refused by Logex.Edit's own rules in its own
  # file.
  defp retyped(original, candidate),
    do:
      Enum.flat_map(
        kept_types(original, candidate),
        &Plan.retyped(Map.fetch!(original.programs, &1), Map.fetch!(candidate.programs, &1))
      )

  defp kept_types(original, candidate) do
    types = Map.new(original.instances, &{&1.name, &1.type})

    Enum.uniq(for %{name: name, type: type} <- candidate.instances, types[name] == type, do: type)
  end

  # One plan per kept program type and direction, its var_externals the globals (fix F5).
  defp plans(original, candidate),
    do:
      Map.new(kept_types(original, candidate), fn type ->
        {type,
         Plan.plans(
           Map.fetch!(original.programs, type),
           Map.fetch!(candidate.programs, type),
           :globals
         )}
      end)

  # ---- held outputs (decision 20) ---------------------------------------------------------

  # The globals a configuration drives, which the configuration stopped drives and the one
  # started, which declares them, does not: each holds its value, and every step of that
  # direction reports it, beside each kept instance's own var_outputs by path (decision 58).
  # Read from the two configurations alone, once at accept, as a plan is.
  #
  # Since decision 232 an array the stopped configuration drives whole, where the started
  # one drives some of its elements, holds each element it no longer drives, each by its
  # name, `speeds[3]`, the report sorting them with its other rows; one it drives none of
  # holds whole, as before. Since RV-3's review an element a kept instance copies out
  # frozen through one whole connection in both, neither version of its program writing
  # it, is not held: the stopped configuration's whole reading counts it driven, but the
  # same frozen value goes on being copied out, and the edit changes nothing of it.
  #
  # Since decisions 386 and 387 (the maintainer, 2026-11-01) a global the configuration
  # started copies out frozen through a connection the stopped one does not make, from a
  # var_output no rung writes, holds too, an element by its name: one rewired from one
  # unwritten var_output to another, and one no connection drove that is newly wired from
  # one, each held at its value until a rung writes the var_output, as decision 347 holds
  # one, where until RV-10 such a point moved at the first cycle with an empty forecast.
  defp held({from, stopped}, to) do
    driven = drives(to, :started)
    keep = by_name(to.globals)

    held =
      for name <- Enum.sort(Map.keys(stopped)),
          [array | _] = :binary.split(name, "["),
          is_map_key(keep, array),
          not is_map_key(driven, name),
          not is_map_key(driven, array),
          held <- undriven(Map.fetch!(keep, array), name, driven),
          do: held

    held = joined(held, newly_frozen(from, to, {driven, keep}))
    unfrozen(Enum.any?(held, &element?/1), held, {from, to})
  end

  # The names held, each once: an element whose array is held whole is held with it. An
  # edit that holds nothing newly, nearly every one, pays one clause.
  defp joined(held, []), do: held

  defp joined(held, more) do
    whole = MapSet.new(held)

    Enum.sort(
      held ++
        for(
          name <- Enum.uniq(more),
          [array | _] = :binary.split(name, "["),
          not MapSet.member?(whole, name),
          not MapSet.member?(whole, array),
          do: name
        )
    )
  end

  # Decisions 386 and 387: what each connection of the configuration started copies out
  # frozen, a var_output's no rung of its program writes, a scalar's or an element's global
  # and, for an array wired whole, each element of its global the program does not write,
  # or the global whole where it writes none, but where the stopped configuration makes the
  # same connection of an instance both run as one type, whose frozen value goes on being
  # copied out, nothing of it changing, and but what another connection or a var_external
  # drives. One pass over the connections, each program type's writes read once.
  defp newly_frozen(from, to, {driven, keep}) do
    types = Map.new(to.instances, &{&1.name, &1.type})
    stopped = Map.new(from.instances, &{&1.name, &1.type})
    made = MapSet.new(from.connections, &{&1.instance, &1.member, &1.to})

    writes =
      Map.new(Enum.uniq(Map.values(types)), &{&1, type_writes(Map.fetch!(to.programs, &1))})

    for %Configuration.Connection{instance: instance, member: member, to: global} <-
          to.connections,
        is_binary(global),
        type = Map.fetch!(types, instance),
        not (MapSet.member?(made, {instance, member, global}) and
               Map.get(stopped, instance) == type),
        output?(connected(Map.fetch!(to.programs, type), member)),
        name <- frozen_names(member, global, Map.fetch!(writes, type), keep),
        [array | _] = :binary.split(name, "["),
        not is_map_key(driven, name),
        not is_map_key(driven, array),
        do: name
  end

  # The names a connection copies out frozen: none where its var_output is written, its
  # global's, an element's by its subscripts' values, where it is not; for an array wired
  # whole, the elements of its global the program does not write by literal subscripts,
  # every one where it writes none, which is the global whole, and none where a tag
  # subscript writes it.
  defp frozen_names(member, global, {_written, elements, arrays} = writes, keep) do
    whole = Logex.Name.element(member) == nil and is_map_key(arrays, member)
    frozen_of(whole, {member, global}, writes, {elements, keep})
  end

  defp frozen_of(true, {member, global}, {_written, elements, arrays}, {_elements, keep})
       when not is_map_key(elements, member) do
    %Configuration.Global{type: {:array, _type, dims}} = Map.fetch!(keep, global)
    written = MapSet.new(Map.fetch!(arrays, member))

    for index <- Logex.Array.indexes(dims),
        rest = after_word(Logex.Array.name(global, index), global),
        not MapSet.member?(written, rest),
        do: global <> rest
  end

  defp frozen_of(true, _wire, _writes, _keep), do: []

  defp frozen_of(false, {member, global}, writes, _keep),
    do: unwritten_name(member_written?(writes, member), global)

  defp unwritten_name(true, _global), do: []
  defp unwritten_name(false, global), do: [driven_name(global)]

  defp element?(name), do: Logex.Name.element(name) != nil

  # The names held but the elements copied out frozen in both, read only where an element
  # is held at all, so that an edit that holds none, nearly every one, pays nothing for it.
  defp unfrozen(false, held, _configs), do: held

  defp unfrozen(true, held, {from, to}) do
    same = same_sources(from, to)
    for name <- held, not frozen_in_both?(Logex.Name.element(name), name, same), do: name
  end

  # Each whole connection of a kept instance that both configurations make, by its global,
  # with its member and the writes of its program type's version the step stops, each read
  # once: an element held is one the started version does not write, so the stopped
  # version's writes alone tell whether it was copied out frozen there too.
  defp same_sources(from, to) do
    wired = MapSet.new(from.connections, &{&1.instance, &1.member, &1.to})
    {stopped, started} = {by_name(from.instances), by_name(to.instances)}

    wires =
      for %Configuration.Connection{instance: instance, member: member, to: global} <-
            to.connections,
          is_binary(global),
          Logex.Name.element(member) == nil,
          MapSet.member?(wired, {instance, member, global}),
          type <- kept_type(Map.get(stopped, instance), Map.fetch!(started, instance)),
          do: {global, member, type}

    writes =
      Map.new(
        Enum.uniq(for {_global, _member, type} <- wires, do: type),
        &{&1, type_writes(Map.fetch!(from.programs, &1))}
      )

    Map.new(wires, fn {global, member, type} -> {global, {member, Map.fetch!(writes, type)}} end)
  end

  defp kept_type(%{type: type}, %{type: type}), do: [type]
  defp kept_type(_stopped, _started), do: []

  defp frozen_in_both?(nil, _name, _same), do: false

  defp frozen_in_both?({array, _subscripts}, name, same),
    do: frozen_wire(Map.get(same, array), after_word(name, array))

  defp frozen_wire(nil, _rest), do: false

  defp frozen_wire({member, was}, rest), do: not member_written?(was, member <> rest)

  defp undriven(%Configuration.Global{name: name, type: {:array, _type, dims}}, name, driven) do
    elements = for index <- Logex.Array.indexes(dims), do: Logex.Array.name(name, index)
    some_driven(Enum.split_with(elements, &is_map_key(driven, &1)), name)
  end

  defp undriven(_global, name, _driven), do: [name]

  defp some_driven({[], _held}, name), do: [name]
  defp some_driven({_driven, held}, _name), do: held

  # A global is driven where a connection copies out a var_output its program writes
  # (Logex.Walk.writes/1), or a program writes it through a var_external. A connection whose
  # var_output the program no longer writes copies out a frozen value: the point holds. A
  # connection names a var_input or a var_output (Logex.Configuration.check/1), and no
  # logic writes a var_input (Logex.Compiler), so a member written is a var_output. Each
  # program type's writes are read once. Since decision 232 an element of an array
  # var_output at a connection's near end, `b.o[1]`, drives where its program writes that
  # element, or its array through a tag subscript (`Logex.Walk.element_writes/1`), where
  # until then no element member drove anything.
  #
  # An array var_output wired whole drives its global whole, in the configuration a step
  # stops, where its program writes any element of it, so that every element of it the
  # configuration started does not drive holds, as decision 232 has it, those it copied
  # out frozen among them, which nothing then moves. In the configuration a step starts,
  # since RV-3's review, it drives the global whole only where its program writes it
  # through a tag subscript, which may reach any element, and otherwise each element of
  # the global whose element it writes, `lamps[0]`, by its subscripts' values, every one
  # where it writes every one, so that the elements it copies out frozen are held as an
  # element connection's are,
  # each var_output element started at its point's value; until then an added or retyped
  # instance that writes `o[0]` alone copied its initial `o[1]` over a point the report
  # said nothing of. No logic writes an array whole (Logex.Compiler), so every write of one
  # is an element's.
  defp drives(
         %Configuration{programs: programs, instances: instances, connections: connections},
         side
       ) do
    types = Map.new(instances, &{&1.name, &1.type})

    writes =
      Map.new(Enum.uniq(Map.values(types)), &{&1, type_writes(Map.fetch!(programs, &1))})

    # One pass over the connections, each driven name put on the list, so that a connection
    # pays a clause, as a filter's, where a generator of its own names would cost one more.
    copied =
      Enum.reduce(connections, [], fn
        %Configuration.Connection{instance: instance, member: member, to: global}, names
        when is_binary(global) ->
          copied_to(
            side,
            Logex.Name.element(member),
            {member, global},
            Map.fetch!(writes, Map.fetch!(types, instance)),
            names
          )

        _constant, names ->
          names
      end)

    through =
      for {type, {written, _elements, _arrays}} <- writes,
          {name, %Tag{section: :var_external}} <- Map.fetch!(programs, type).tags,
          is_map_key(written, name),
          do: name

    Map.new(copied ++ through, &{&1, true})
  end

  # A program type's writes: each tag, each element by its subscripts' values or an array
  # through a tag subscript by its name (Logex.Walk.element_writes/1), and each array's
  # elements written by literal subscripts, by the array's name, each as the text after
  # it, `[1,2]`.
  defp type_writes(program) do
    elements = Map.new(Walk.element_writes(program))
    {Map.new(Walk.writes(program)), elements, by_array(elements)}
  end

  defp by_array(elements),
    do:
      Enum.reduce(elements, %{}, fn {name, _lines}, arrays ->
        literal(Logex.Name.element(name), name, arrays)
      end)

  defp literal(nil, _name, arrays), do: arrays

  defp literal({array, _subscripts}, name, arrays),
    do: Map.update(arrays, array, [after_word(name, array)], &[after_word(name, array) | &1])

  defp after_word(name, word),
    do: binary_part(name, byte_size(word), byte_size(name) - byte_size(word))

  # The names a connection drives: none where its var_output is not written; its global
  # where it is, but for an array var_output wired whole in the configuration a step
  # starts, which drives its global whole where a tag subscript writes it, and otherwise
  # each element of the global whose element is written.
  defp copied_to(:started, nil, {member, global}, {_written, elements, arrays}, names)
       when is_map_key(arrays, member) and not is_map_key(elements, member),
       do: Enum.reduce(Map.fetch!(arrays, member), names, &[global <> &1 | &2])

  defp copied_to(_side, split, {member, global}, {writes, elements, _arrays}, names),
    do: written_name(written_member(split, member, {writes, elements}), global, names)

  defp written_name(true, global, names), do: [driven_name(global) | names]
  defp written_name(false, _global, names), do: names

  defp member_written?({writes, elements, _arrays}, member),
    do: written_member(Logex.Name.element(member), member, {writes, elements})

  defp written_member(nil, member, {writes, _elements}), do: is_map_key(writes, member)

  defp written_member({array, _subscripts}, member, {_writes, elements}),
    do: is_map_key(elements, driven_name(member)) or is_map_key(elements, array)

  # Decision 223: a connection may drive an element of a global array, `speeds[1]`, named by
  # its subscripts' values, held and reported as that element.
  defp driven_name(global), do: element_name(Logex.Name.element(global), global)

  defp element_name(nil, global), do: global

  defp element_name({array, subscripts}, _global),
    do: Logex.Array.name(array, for(text <- subscripts, do: elem(Logex.Name.subscript(text), 1)))

  # Each held global with its value, an array's as a host is given one, a list
  # (b5-config-edit-2's fix: a report gives no array as the resource's tuple).
  defp holding(names, globals),
    do:
      for(
        name <- names,
        do: {:held, name, host(held_value(Logex.Name.element(name), name, globals))}
      )

  # Decision 347 (the maintainer, 2026-11-01): a connection the configuration a direction
  # starts makes, from a var_output no rung of its program writes, copies that
  # var_output's frozen value out at every cycle, so where it drives a global the
  # direction holds, or an element of one held whole, the var_output starts at the
  # global's value and the point holds as the report says, until a rung writes it. These
  # are read once at accept from the configuration started and the held names: each
  # `{instance, member, global}`, the global named by its subscripts' values, and since
  # RV-3's review each held element of a global an array var_output is wired to whole, by
  # the var_output's element of the same subscripts, `{"m1", "o[1]", "lamps[1]"}`.
  defp holders(wires),
    do: for({connection, member, name} <- wires, do: {connection.instance, member, name})

  # RV-3's review, decision 374 (the maintainer, 2026-11-01): a held point is held by starting
  # the var_output wired to it at its value, which one of another type than the point's
  # cannot hold for every value, `small int` wired to `level dint` held at 100000, so that
  # the point would move at the first cycle while every report said it held. Such a
  # connection is refused at accept, as a change only a restart makes, where until the
  # review it was left as it was: a candidate's at its line, and one of the running
  # configuration that an untest would hold after every other refusal of the running
  # configuration's, with its line there named. A kept instance's connection that both
  # configurations make is the point's own source, which copied it out, so it holds the
  # point's value already and is not refused; before the instance's first run since a
  # start or a restart it may hold another, and one its type does not hold is then left as
  # it is (decision 374).
  #
  # Since decisions 386 and 387 a point held because the configuration a direction starts
  # wires it anew from a var_output no rung writes, which the other drove from none or from
  # another such, is refused so too (decision 374), told as the one the direction holds.
  #
  # Decision 388 (the maintainer, 2026-11-01), RV-3's question 15: a hold sets the
  # var_output to its point's value, so one a rung of its program reads, `xic aux ote lamp`
  # with `aux` a var_output no rung writes, would change what that rung gives, the lamp
  # turning off while the report said only that `aux` holds; such a connection is refused
  # so too, naming the var_output and the line of the first rung that reads it, an element
  # by its own reads, `o[1]` and `o[i]`, a word's by its bits', `w.3`, where until RV-10 the
  # hold was taken. A kept instance's own connection that both configurations make is the
  # one exception, as for decision 374: it holds the point's value from its first run on, so
  # the rung reads what it read (decision 424). Since the review of RV-10 a read is any read
  # of the var_output's tag, a `:value` slot's and a tag subscript's or a bit number's in any
  # slot among them (`program_reads/1`), each program type read once; a kept instance's own
  # connection is refused where the var_output a rung reads holds another value than its
  # point at accept (`own_misread/4`); and a connection whose var_output another
  # connection of the configuration started wires to another point too is refused,
  # naming that point (`fanned_out/3`), decisions 424 and 428.
  defp misheld(original, candidate, {wires, driven, reads}, runtime),
    do:
      {for(
         {connection, message} <-
           misheld_in(
             {candidate, original},
             wires.test,
             {driven.test, :test},
             {reads.test, runtime}
           ),
         do: {connection.line, message}
       ),
       for(
         {_connection, message} <-
           misheld_in(
             {original, candidate},
             wires.untest,
             {driven.untest, :untest},
             {reads.untest, runtime}
           ),
         do: message
       )}

  # Each refusal of the wires of `config`, the configuration a direction starts, `other`
  # the one it stops, in the wires' order, with its connection; a direction that holds
  # nothing, nearly every one, paying one clause.
  defp misheld_in(_configs, [], _how, _context), do: []

  defp misheld_in({config, other}, wires, {driven, direction}, {reads, runtime}) do
    fans =
      Enum.group_by(
        for(%Configuration.Connection{to: to} = c <- config.connections, is_binary(to), do: c),
        & &1.instance
      )

    for {connection, _member, name} = wire <- wires,
        how = {wire_line(direction, connection.line), held_by(driven, name, direction)},
        message <-
          wire_refusals(
            own_source?(connection, other, config),
            config,
            wire,
            {how, reads, fans, runtime}
          ),
        do: {connection, message}
  end

  defp wire_line(:test, _line), do: ""
  defp wire_line(:untest, line), do: running_line(line)

  defp wire_refusals(false, config, wire, {how, reads, fans, _runtime}),
    do:
      mistyped(config, wire, how) ++
        misread(wire, how, reads) ++ fanned_out(wire, how, {fans, reads})

  defp wire_refusals(true, config, wire, {how, reads, _fans, runtime}),
    do: own_misread(config, wire, {how, reads}, runtime)

  # Decision 388: the first rung of the instance's program that reads the var_output a
  # wire holds, or the element it holds, refused.
  defp misread({connection, member, name}, {line, held}, reads) do
    {type, read} = Map.fetch!(reads, connection.instance)

    read_at(read_line(read, member), %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      type: type,
      name: name,
      held: held
    })
  end

  defp read_at(nil, _wire), do: []

  defp read_at(line, wire),
    do: [
      "#{wire.wire} is a var_output no rung of #{quoted(wire.type)} writes and line #{line} of " <>
        "#{quoted(wire.type)} reads, wired to #{quoted(wire.name)}, a global #{wire.held}: holding it " <>
        "would change what that rung gives, so a held point is wired to a var_output a rung " <>
        "reads only with a restart"
    ]

  # A kept instance's own connection both configurations make holds its point's value from
  # the instance's first run since a start or a restart on, which copied it out; before
  # that run the var_output may hold another, and where a rung reads it the hold would
  # change what that rung gives, so accept refuses it then, naming both values (the review
  # of RV-10, decision 424), and takes it once the instance has run.
  defp own_misread(config, {connection, member, name}, {{line, held}, reads}, runtime) do
    {type, read} = Map.fetch!(reads, connection.instance)

    own_read(read_line(read, member), {connection, member, name}, %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      type: type,
      held: held,
      program: Map.fetch!(config.programs, type),
      runtime: runtime
    })
  end

  defp own_read(nil, _wire, _context), do: []

  defp own_read(line, {connection, member, name}, context) do
    %Instance{env: env} = Map.fetch!(context.runtime.instances, connection.instance)
    was = slot_value(connected(context.program, member), env)
    value = held_value(Logex.Name.element(name), name, context.runtime.globals)
    unequal(was === value, {line, connection.instance, name, was, value}, context)
  end

  defp unequal(true, _read, _context), do: []

  defp unequal(false, {line, instance, name, was, value}, context),
    do: [
      "#{context.wire} is a var_output no rung of #{quoted(context.type)} writes and line #{line} " <>
        "of #{quoted(context.type)} reads, wired to #{quoted(name)}, a global #{context.held}, and holds " <>
        "#{Logex.Lexer.inspected(host(was))} where #{quoted(name)} holds #{Logex.Lexer.inspected(host(value))} until #{quoted(instance)} " <>
        "first runs after a start or a restart: holding it now would change what that rung " <>
        "gives, so the edit is accepted only once #{quoted(instance)} has run, or with a restart"
    ]

  # The fan-out (the review of RV-10, decision 428): a var_output, or an element of one,
  # that a held point's connection starts at the point's value and that the configuration
  # started wires to another point too copies that value out to the other point as well,
  # `m1.aux` wired to `k3`, held at 0, and to `k2` at 1, so that `k2` would go off while
  # every report said only that `k3` holds; and two held points wired from it cannot both
  # hold. Such a connection is refused as decision 374 refuses one, naming the first other
  # point, where until then the hold was taken and the other point moved.
  defp fanned_out({connection, member, name}, {line, held}, {fans, reads}) do
    {type, _read} = Map.fetch!(reads, connection.instance)

    others =
      for other <- Map.fetch!(fans, connection.instance),
          other != connection,
          point <- fanned(member, other),
          do: point

    fan_at(others, %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      type: type,
      name: name,
      held: held
    })
  end

  defp fan_at([], _wire), do: []

  defp fan_at([point | _], wire),
    do: [
      "#{wire.wire} is a var_output no rung of #{quoted(wire.type)} writes, wired to #{quoted(wire.name)}, " <>
        "a global #{wire.held}, and to #{quoted(point)}: holding it would move #{quoted(point)}, so a " <>
        "held point is wired to a var_output that drives another point only with a restart"
    ]

  # The point another connection of the instance drives from the holder's storage: the
  # holder's own var_output, scalar or whole, wired again; an element of the holder whole;
  # the holder's element of an array the other wires whole, that element of its global;
  # or the same element by its subscripts' values.
  defp fanned(holder, %Configuration.Connection{member: member, to: global}),
    do: fan(Logex.Name.element(holder), Logex.Name.element(member), {holder, member, global})

  defp fan(nil, nil, {same, same, global}), do: [driven_name(global)]
  defp fan(nil, {same, _subscripts}, {same, _member, global}), do: [driven_name(global)]

  defp fan({same, _subscripts}, nil, {holder, same, global}),
    do: [global <> after_word(driven_name(holder), same)]

  defp fan({same, _}, {same, _}, {holder, member, global}),
    do: one_element(driven_name(holder) == driven_name(member), global)

  defp fan(_holder, _other, _wire), do: []

  defp one_element(true, global), do: [driven_name(global)]
  defp one_element(false, _global), do: []

  # Decision 388: what each program type a held wire's instance runs reads, by instance,
  # `{type, reads}`, each type read once however many wires its instances hold, where
  # until the review of RV-10 each wire walked its program again; nothing is read where a
  # direction holds nothing.
  defp type_reads(_config, []), do: %{}

  defp type_reads(config, wires) do
    types = Map.new(config.instances, &{&1.name, &1.type})
    instances = Enum.uniq(for {connection, _member, _name} <- wires, do: connection.instance)

    read =
      Map.new(
        Enum.uniq(for instance <- instances, do: Map.fetch!(types, instance)),
        &{&1, program_reads(Map.fetch!(config.programs, &1))}
      )

    Map.new(instances, &{&1, {Map.fetch!(types, &1), Map.fetch!(read, Map.fetch!(types, &1))}})
  end

  # Every read of a program's rungs, each key with the line of the first rung that reads
  # it: `{:tag, name}`, each tag a `:read` or `:value` slot names, an array's for an
  # element of it and a word's for a bit of it, and, since the review of RV-10, each tag a
  # subscript or a bit number names in any slot, a write's among them, `ote o[idx]` reading
  # `idx` (`Logex.Walk.uses_of/2`); `{:named, name}`, a tag a read names whole;
  # `{:element, name}`, an element a read names by literal subscripts, by their values,
  # itself or a bit of it; and `{:any_element, array}`, an element a read names through a
  # tag subscript, which may be any.
  defp program_reads(%Program{rungs: rungs} = program) do
    tags = Program.typed_tags(program)

    rungs
    |> Walk.instructions()
    |> Enum.reduce(%{}, fn {_symbol, line, operands} = instruction, reads ->
      reads = Enum.reduce(Walk.uses_of(instruction, tags), reads, &use_read(&1, line, &2))

      instruction
      |> Compiler.signature(tags)
      |> Enum.zip(operands)
      |> Enum.reduce(reads, fn {{access, _type}, operand}, reads ->
        operand_read(access, operand, line, reads)
      end)
    end)
  end

  defp use_read({access, name, _line, _symbol}, line, reads) when access in [:read, :value],
    do: first_line({:tag, name}, line, reads)

  defp use_read(_use, _line, reads), do: reads

  defp operand_read(access, operand, line, reads) when access in [:read, :value],
    do: Enum.reduce(operand_keys(operand), reads, &first_line(&1, line, &2))

  defp operand_read(_access, _operand, _line, reads), do: reads

  defp first_line(key, line, reads), do: Map.update(reads, key, line, &min(&1, line))

  defp operand_keys({:name, _, name}), do: [{:named, name}]

  defp operand_keys({:element, _, array, index, _name}),
    do: [{:element, Logex.Array.name(array, index)}]

  defp operand_keys({:element_at, _, array, _index, _dims, _name}), do: [{:any_element, array}]

  defp operand_keys({:bit, _, inner, _n, _mask, _name}) when is_tuple(inner),
    do: operand_keys(inner)

  defp operand_keys({:bit_at, _, inner, _index, _width, _name}) when is_tuple(inner),
    do: operand_keys(inner)

  defp operand_keys(_operand), do: []

  # The line of the first rung that reads a holder's member: a scalar or a whole array by
  # any read of its tag; an element by its own name, any element a tag subscript names, or
  # its array named whole.
  defp read_line(reads, member), do: wanted_line(Logex.Name.element(member), member, reads)

  defp wanted_line(nil, member, reads), do: Map.get(reads, {:tag, member})

  defp wanted_line({array, _subscripts}, member, reads),
    do:
      earliest([
        Map.get(reads, {:element, driven_name(member)}),
        Map.get(reads, {:any_element, array}),
        Map.get(reads, {:named, array})
      ])

  defp earliest(lines), do: Enum.min(for(line <- lines, line != nil, do: line), fn -> nil end)

  # A kept instance's own connection whose var_output a rung reads is never started at its
  # point's value (the review of RV-10, decision 424): from the instance's first run since a
  # start or a restart on it holds that value, and before that run accept refuses it, so
  # only a restart after accept leaves it another, which a switch then leaves as it is, as
  # decision 374 leaves its own, the rung reading what the instance holds.
  defp unread(original, candidate, {wires, reads}),
    do: %{
      test: unread_in(wires.test, {candidate, original}, reads.test),
      untest: unread_in(wires.untest, {original, candidate}, reads.untest)
    }

  defp unread_in(wires, {config, other}, reads),
    do:
      for(
        {connection, member, _name} = wire <- wires,
        not own_read?(
          own_source?(connection, other, config),
          member,
          Map.fetch!(reads, connection.instance)
        ),
        do: wire
      )

  defp own_read?(false, _member, _reads), do: false
  defp own_read?(true, member, {_type, reads}), do: read_line(reads, member) != nil

  # How a refusal tells the hold: one the other configuration drove, decision 347's, by
  # who drives it, and one a frozen var_output's new connection holds by the step.
  defp held_by(driven, name, :test) when is_map_key(driven, name),
    do: "the candidate stops driving"

  defp held_by(driven, name, :untest) when is_map_key(driven, name),
    do: "only the candidate drives"

  defp held_by(driven, name, direction), do: held_whole(driven, name, direction)

  defp held_whole(driven, name, direction) do
    [array | _] = :binary.split(name, "[")
    held_array(is_map_key(driven, array), direction)
  end

  defp held_array(true, :test), do: "the candidate stops driving"
  defp held_array(true, :untest), do: "only the candidate drives"
  defp held_array(false, :test), do: "the candidate holds"
  defp held_array(false, :untest), do: "an untest holds"

  # A connection of `config` that `other` makes too, of an instance both run as one type.
  defp own_source?(%{instance: instance, member: member, to: global}, other, config),
    do:
      Enum.any?(
        other.connections,
        &match?(%{instance: ^instance, member: ^member, to: ^global}, &1)
      ) and
        kept_type(
          Enum.find(other.instances, &(&1.name == instance)),
          Enum.find(config.instances, &(&1.name == instance))
        ) != []

  defp mistyped(config, {connection, member, name}, {line, held}) do
    %{type: type} = Enum.find(config.instances, &(&1.name == connection.instance))
    {%Tag{type: tag_type}, _tag, index} = connected(Map.fetch!(config.programs, type), member)
    output = element_type(tag_type, index)
    point = global_type(Logex.Name.element(name), name, config.globals)

    other_type(output == point, %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      output: output,
      type: type,
      name: name,
      point: point,
      held: held
    })
  end

  defp other_type(true, _wire), do: []

  defp other_type(false, wire),
    do: [
      "#{wire.wire} is #{Declarations.a_type(wire.output)} var_output no rung of " <>
        "#{quoted(wire.type)} writes, wired to #{quoted(wire.name)}, #{Declarations.a_global(wire.point)} " <>
        "#{wire.held}: a held point is wired to a var_output of another type only with a " <>
        "restart"
    ]

  defp global_type(nil, name, globals), do: Enum.find(globals, &(&1.name == name)).type

  defp global_type({array, _subscripts}, _name, globals) do
    {:array, type, _dims} = Enum.find(globals, &(&1.name == array)).type
    type
  end

  defp held_wires(%Configuration{} = to, held) do
    elements = held_elements(held)
    held = Map.new(held, &{&1, true})
    types = Map.new(to.instances, &{&1.name, &1.type})

    writes =
      Map.new(Enum.uniq(Map.values(types)), &{&1, type_writes(Map.fetch!(to.programs, &1))})

    # One pass, a connection whose global holds nothing paying a clause, as in drives/2.
    to.connections
    |> Enum.reduce([], fn
      %Configuration.Connection{member: member, to: global} = connection, wires
      when is_binary(global) ->
        wired(
          held_slots(member, driven_name(global), {held, elements}),
          connection,
          {to, types, writes},
          wires
        )

      _constant, wires ->
        wires
    end)
    |> Enum.reverse()
  end

  defp wired([], _connection, _context, wires), do: wires

  defp wired(slots, %{instance: instance} = connection, {to, types, writes}, wires),
    do:
      Enum.reverse(
        for(
          {member, name} <- slots,
          output?(connected(Map.fetch!(to.programs, Map.fetch!(types, instance)), member)),
          not member_written?(Map.fetch!(writes, Map.fetch!(types, instance)), member),
          do: {connection, member, name}
        ),
        wires
      )

  # The held elements of each global array, by its name, each as the text after it, `[1]`.
  defp held_elements(held),
    do:
      Enum.reduce(held, %{}, fn name, arrays ->
        literal(Logex.Name.element(name), name, arrays)
      end)

  # A connection's member and the held name it holds: its global's, where the direction
  # holds it, or holds whole the array an element is of; and for a member wired whole to a
  # global array the direction holds element by element, each held element's, by the
  # member's element of the same subscripts.
  defp held_slots(member, name, {held, _elements}) when is_map_key(held, name),
    do: [{member, name}]

  defp held_slots(member, name, {_held, elements}) when is_map_key(elements, name),
    do: for(rest <- Map.fetch!(elements, name), do: {member <> rest, name <> rest})

  defp held_slots(member, name, {held, _elements}),
    do: in_held(Logex.Name.element(name), member, name, held)

  defp in_held({array, _subscripts}, member, name, held) when is_map_key(held, array),
    do: [{member, name}]

  defp in_held(_split, _member, _name, _held), do: []

  # A connection's member as the runtime's copy-out reads it: a tag whole, or an element of
  # an array var_output by its subscripts' values, with the tag and the element's type.
  defp connected(%Program{tags: tags}, member), do: slot(Logex.Name.element(member), member, tags)

  defp slot(nil, member, tags), do: {Map.fetch!(tags, member), member, nil}

  defp slot({array, subscripts}, _member, tags) do
    index = for text <- subscripts, do: elem(Logex.Name.subscript(text), 1)
    {Map.fetch!(tags, array), array, index}
  end

  defp output?({%Tag{section: :var_output}, _name, _index}), do: true
  defp output?(_slot), do: false

  # Decision 347 at a switch, for one instance of the configuration it starts: first, in an
  # instance both configurations run as one type, each var_output the last switch of this
  # edit started at a held global's value that still holds what it wrote, with no restart
  # since, given back the value it had, `{:hold_undone, path, old}`, as fix F11 gives back a
  # resume, so that a test and an untest with no cycle between leave it as it was and no
  # copy-out of the configuration started meets the other's write; then each holder of
  # this direction in the instance started at its global's value, where the var_output
  # holds another and its type holds that value exactly, `{:holds, path, value}`: accept
  # refuses a var_output of another type than its point's but a kept instance's own
  # source, which holds the point's value from its first run on (decision 374). A kept
  # instance's are written before its plan's switch where
  # its state holds the var_output, so that what the switch reports of it, its retention
  # among it, is of the value it holds after, and after the switch where only the program
  # started declares it. Each write is `{old, new, restarts, slot}` by `{instance,
  # member}`, `restarts` the resource's count then (`Logex.Runtime`'s one rule): a restart
  # since starts the var_output again, so what it holds after is the restart's, not the
  # hold's, whatever it holds and however many cycles came after, where until RV-3's review
  # the instance's `first`, which one cycle after the restart cleared again, said so.
  defp given_back(nil, state, _named), do: {state, []}

  defp given_back(last, state, named) do
    Enum.reduce(Enum.sort(last), {state, []}, fn {_key, wrote}, acc ->
      undone(wrote, named, acc)
    end)
  end

  defp undone(
         {old, new, restarts, slot},
         {name, restarts},
         {%Instance{env: env} = state, reports}
       )
       when is_map_key(env, elem(slot, 1)) do
    still(slot_value(slot, env) === new, {name, slot, old}, {state, reports})
  end

  defp undone(_wrote, _name, acc), do: acc

  defp still(false, _hold, acc), do: acc

  defp still(true, {name, slot, old}, {state, reports}),
    do:
      {%{state | env: slot_put(slot, state.env, old)},
       [{:hold_undone, path(name, slot), host(old)} | reports]}

  # The holders of `name` in this direction whose var_output's tag `present?` takes, each
  # started at its global's value; an instance with none, nearly every one, paying one
  # clause.
  defp held_in(nil, state, _named, _present?), do: {state, [], %{}}

  defp held_in(holders, state, {name, context, %Program{} = program}, present?) do
    for {_instance, member, global} <- holders,
        {%Tag{}, tag, _index} = slot = connected(program, member),
        present?.(tag),
        reduce: {state, [], %{}} do
      acc ->
        started_at(
          held_value(Logex.Name.element(global), global, context.globals),
          {name, member, slot, context.runtime.restarts},
          acc
        )
    end
  end

  defp all(_tag), do: true

  defp started_at(value, {name, member, {%Tag{type: type}, _tag, index} = slot, restarts}, acc) do
    {state, _reports, _writes} = acc
    was = slot_value(slot, state.env)

    holding_at(
      was !== value and fits?(element_type(type, index), value),
      {name, member, slot, was, value, restarts},
      acc
    )
  end

  defp holding_at(false, _hold, acc), do: acc

  defp holding_at(true, {name, member, slot, was, value, restarts}, {state, reports, writes}),
    do:
      {%{state | env: slot_put(slot, state.env, value)},
       [{:holds, path(name, slot), host(value)} | reports],
       Map.put(writes, {name, member}, {was, value, restarts, slot})}

  defp slot_value({_tag, name, nil}, env), do: Map.get(env, name)
  defp slot_value({_tag, name, index}, env), do: Logex.Array.fetch(Map.fetch!(env, name), index)

  defp slot_put({_tag, name, nil}, env, value), do: Map.put(env, name, value)

  defp slot_put({_tag, name, index}, env, value),
    do: Map.put(env, name, Logex.Array.put(Map.fetch!(env, name), index, value))

  defp path(instance, {_tag, name, nil}), do: instance <> "." <> name
  defp path(instance, {_tag, name, index}), do: instance <> "." <> Logex.Array.name(name, index)

  defp element_type({:array, type, _dims}, index) when is_list(index), do: type
  defp element_type(type, nil), do: type

  # A value exactly of a type, as a state holds it: an array's, a tuple of its sizes, each
  # element so.
  defp fits?({:array, type, dims}, value), do: Logex.Array.held?(value, dims, &fits?(type, &1))
  defp fits?(type, value), do: Logex.Image.taken(type, value) === {:ok, value}

  # A value as a report gives it to a host: an array's, the resource's tuple, as a list, a
  # list of lists for more dimensions; a map's members each so.
  defp host(value) when is_tuple(value), do: Enum.map(Tuple.to_list(value), &host/1)
  defp host(value) when is_map(value), do: Map.new(value, fn {k, v} -> {k, host(v)} end)
  defp host(value), do: value

  defp held_value(nil, name, globals), do: Map.fetch!(globals, name)

  defp held_value({array, subscripts}, _name, globals),
    do:
      Logex.Array.fetch(
        Map.fetch!(globals, array),
        for(text <- subscripts, do: elem(Logex.Name.subscript(text), 1))
      )

  # ---- a switch, between two cycles -------------------------------------------------------

  defp sides(edit, :test), do: {edit.original, edit.candidate}
  defp sides(edit, :untest), do: {edit.candidate, edit.original}

  # The switch from the configuration the direction stops, `from`, to the one it starts,
  # `to`, over the resource as it is: the pieces of the resource it gives, which
  # Logex.Runtime.edited/2 writes, each kept instance's record, and the report. Globals
  # first, so that a kept instance's merge sees every global the configuration started
  # declares.
  defp switch(edit, {%{} = runtime, at}, direction) do
    {from, to} = sides(edit, direction)
    first? = direction == :test and edit.stage == :accepted
    {left, aside, dropped} = superseded(first?, from, runtime)
    {globals, reports} = globals(from, to, left)

    context = %{
      first?: first?,
      direction: direction,
      edit: edit,
      runtime: runtime,
      aside: aside,
      globals: globals,
      holders: Enum.group_by(Map.fetch!(edit.holders, direction), &elem(&1, 0)),
      last: Enum.group_by(edit.holds, fn {{name, _member}, _wrote} -> name end)
    }

    froms = Map.new(from.instances, &{&1.name, &1.type})
    tos = Map.new(to.instances, &{&1.name, &1.type})

    stopped =
      for %{name: name, type: type} <- from.instances,
          Map.get(tos, name) != type,
          do: {name, Map.fetch!(runtime.instances, name)}

    {instances, records, started, holds} =
      Enum.reduce(to.instances, {%{}, edit.records, [], %{}}, fn instance, acc ->
        instance({instance, Map.get(froms, instance.name), from, to}, context, acc)
      end)

    started_names = for %{name: name, type: type} <- to.instances, froms[name] != type, do: name

    {tasks, timed} = tasks(from, to, runtime, at)

    changes = %{
      config: to,
      globals: globals,
      instances: instances,
      aside: Map.merge(Map.drop(aside, started_names), Map.new(stopped)),
      tasks: tasks
    }

    report =
      dropped ++
        reports ++
        started ++
        for({name, state} <- stopped, do: {:instance_stopped, name, state.type}) ++
        timed ++ holding(Map.fetch!(edit.held, direction), globals)

    aside_at = Map.merge(edit.aside_at, Map.new(stopped, fn {name, _} -> {name, runtime.now} end))
    {changes, {records, aside_at, holds}, Enum.sort(report)}
  end

  # Decision 66: at an edit's first switch the resource runs the original and holds nothing
  # of this edit's, so what it holds that the original does not declare, an instance set
  # aside or a global kept unused, was left by an edit this one superseded, under another
  # candidate: it is dropped before the switch, as assemble prunes it, `:instance_pruned` and
  # `:pruned`, so that nothing comes back, or starts over a value, that this edit's
  # programs never ran.
  defp superseded(false, _from, %{globals: globals, aside: aside}),
    do: {globals, aside, []}

  defp superseded(true, %Configuration{globals: declared}, %{} = runtime) do
    keep = by_name(declared)

    {globals, gone} =
      Map.split_with(runtime.globals, fn {name, _value} -> is_map_key(keep, name) end)

    {globals, %{},
     for({name, value} <- gone, do: {:pruned, name, host(value)}) ++
       for({name, state} <- runtime.aside, do: {:instance_pruned, name, state.type})}
  end

  # A kept instance, of one program type in both: decision 45's merge by the var_externals
  # of the program stopped, the type's plan, and the split by those of the program started,
  # with any of the program stopped's that the one started does not declare, so no copy of
  # a global stays in the state (decision 49). The switch resumes a timer from the
  # resource's clock, and gives the instance that clock (decision 56).
  #
  # An instance with no holder in this direction and nothing the last switch wrote to give
  # back, nearly every one, is told by its clause's guard, and switched as before decision
  # 347, so that a switch costs what it did.
  defp instance(
         {%{name: name, type: type}, type, from, to},
         %{holders: holders, last: last} = context,
         {instances, records, reports, holds}
       )
       when not is_map_key(holders, name) and not is_map_key(last, name) do
    stops = Map.fetch!(from.programs, type)
    starts = Map.fetch!(to.programs, type)

    merged =
      merged(Map.fetch!(context.runtime.instances, name), externals(stops), context.globals)

    plan = Map.fetch!(Map.fetch!(context.edit.plans, type), context.direction)
    record = Map.get(records, name, Plan.record())

    {state, record, report} =
      Plan.switch(plan, record, merged, context.first?, context.runtime.now)

    state = split(state, externals(starts) ++ undeclared(externals(stops), starts))
    shared = sections(stops, starts, merged.env, context.globals)

    {Map.put(instances, name, state), Map.put(records, name, record),
     for({kind, path, detail} <- report ++ shared, do: {kind, name <> "." <> path, detail}) ++
       reports, holds}
  end

  # Decision 347's give-back and holds come first where the state holds the var_output, and
  # after the plan's switch where only the program started declares it, each by its path
  # beside the plan's reports; only a kept instance's writes are given back by the next
  # switch, since one the configuration started adds or brings back is set aside by it.
  defp instance(
         {%{name: name, type: type}, type, from, to},
         context,
         {instances, records, reports, holds}
       ) do
    stops = Map.fetch!(from.programs, type)
    starts = Map.fetch!(to.programs, type)

    merged =
      merged(Map.fetch!(context.runtime.instances, name), externals(stops), context.globals)

    {merged, undone} =
      given_back(Map.get(context.last, name), merged, {name, context.runtime.restarts})

    before = merged.env
    holders = Map.get(context.holders, name)

    {merged, early, wrote} =
      held_in(holders, merged, {name, context, starts}, &is_map_key(before, &1))

    plan = Map.fetch!(Map.fetch!(context.edit.plans, type), context.direction)
    record = Map.get(records, name, Plan.record())

    {state, record, report} =
      Plan.switch(plan, record, merged, context.first?, context.runtime.now)

    {state, late, wrote_late} =
      held_in(holders, state, {name, context, starts}, &(not is_map_key(before, &1)))

    state = split(state, externals(starts) ++ undeclared(externals(stops), starts))
    shared = sections(stops, starts, merged.env, context.globals)

    {Map.put(instances, name, state), Map.put(records, name, record),
     undone ++
       early ++
       late ++
       for({kind, path, detail} <- report ++ shared, do: {kind, name <> "." <> path, detail}) ++
       reports, wrote(holds, wrote, wrote_late)}
  end

  # An instance the configuration started runs that the one stopped does not, as this
  # type: back from aside, where an earlier switch of this edit set it aside, or a new one,
  # started as Logex.Runtime.instance/1 starts it, holding no var_external, as start/1
  # starts one (decision 43).
  defp instance({%{name: name, type: type}, _other, _from, to}, context, acc),
    do:
      back(
        Map.fetch(context.aside, name),
        {name, Map.fetch!(to.programs, type)},
        context,
        acc
      )

  # The writes this switch made, none for nearly every instance, which then pays nothing.
  defp wrote(holds, wrote, wrote_late) when map_size(wrote) == 0 and map_size(wrote_late) == 0,
    do: holds

  defp wrote(holds, wrote, wrote_late), do: holds |> Map.merge(wrote) |> Map.merge(wrote_late)

  # Decision 55, and decision 45 the other way: a var_external of the program started that
  # the program stopped declares otherwise, or not at all, has its own value dropped at the
  # split, nil where it had none, and reads its global from the next scan, `:joined`; one
  # of the program stopped that the one started declares as its own tag keeps the global's
  # value, merged in, as its own, `:left`. No global is written.
  defp sections(stops, starts, env, globals) do
    {was, now} = {Map.new(externals(stops), &{&1, true}), Map.new(externals(starts), &{&1, true})}

    for(
      name <- Map.keys(now),
      not is_map_key(was, name),
      do: {:joined, name, {host(Map.get(env, name)), host(Map.fetch!(globals, name))}}
    ) ++
      for(
        name <- Map.keys(was),
        not is_map_key(now, name),
        is_map_key(starts.tags, name),
        do: {:left, name, host(Map.fetch!(globals, name))}
      )
  end

  # Decision 57: an instance set aside as one of this type comes back as it was set aside,
  # its `now` the resource's, as a switch gives a kept one (decision 56), and each timer
  # that was timing resumed, by its path: the edit stopped the instance, not its logic, so
  # the time set aside is not caught up; and since decision 340 only that time, from when
  # this edit set it aside, `last` moving on by `now - max(last, aside_at)`, so the time
  # the program that held it before it was set aside, which runs the timer, held it
  # unscanned is caught up, as a frozen timer's is (decision 82).
  defp back(
         {:ok, %Instance{type: type} = state},
         {name, %Program{name: type} = program},
         context,
         {instances, records, reports, holds}
       ) do
    %{now: now} = context.runtime
    aside_at = Map.get(context.edit.aside_at, name)
    {env, resumed} = resume(Program.typed_tags(program), state.env, {name, now, aside_at})

    {state, held, _wrote} =
      held_in(
        Map.get(context.holders, name),
        %{state | env: env, now: now},
        {name, context, program},
        &all/1
      )

    {Map.put(instances, name, state), records,
     [{:instance_back, name, type} | resumed ++ held ++ reports], holds}
  end

  defp back(
         _none,
         {name, %Program{name: type} = program},
         context,
         {instances, records, reports, holds}
       ) do
    state = split(Runtime.fresh(program), externals(program))

    {state, held, _wrote} =
      held_in(Map.get(context.holders, name), state, {name, context, program}, &all/1)

    {Map.put(instances, name, state), records, [{:instance_added, name, type} | held ++ reports],
     holds}
  end

  # Every timer a program's state holds, at any depth, by its path, resumed: each of its
  # tags whose type is a built-in timer, and inside each instance of a user block, each
  # member's in turn, read inside the program's one table of types (decision 53), with the
  # member whose 1 says it is timing (M3-2); and since decision 340's review each element
  # of an array of instances (M5-14), of timers or of a user block's instances, at any
  # depth, by its name, `lube[1]` or `oil[1].lube`, the array built again once, never an
  # element at a time. A tag the state does not hold, a var_external split off, holds no
  # timer. `at` is `{instance, now, aside_at}`; each step gives back the value and the
  # reports so far.
  defp resume(tags, env, at),
    do: Enum.reduce(tags, {env, []}, &resumed_tag(&1, &2, at))

  defp resumed_tag({name, %Tag{type: type}}, {env, reports}, at) when is_map_key(env, name) do
    {value, reports} = resumed(type, :erlang.map_get(name, env), name, {at, reports})
    {Map.put(env, name, value), reports}
  end

  defp resumed_tag(_tag, acc, _at), do: acc

  # M3-1: a built-in that keeps time (Logex.FbType.rules/1); one that keeps none, a
  # counter, has nothing to resume.
  defp resumed(%FbType{body: nil} = type, value, path, acc),
    do: timed(FbType.rules(type), value, path, acc)

  defp resumed(%FbType{members: members} = type, %{} = value, path, {at, reports}),
    do:
      Enum.reduce(members, {value, reports}, fn member, {value, reports} ->
        member_resumed(
          Map.fetch(value, member.name),
          FbType.type_of(type, member),
          {value, member.name},
          {path, at, reports}
        )
      end)

  defp resumed({:array, %FbType{body: nil} = type, dims}, value, path, acc),
    do: timed_elements(FbType.rules(type), {value, dims}, path, acc)

  defp resumed({:array, %FbType{} = type, dims}, value, path, acc) when is_tuple(value),
    do: elements(value, dims, {path, []}, &resumed(type, &1, &2, &3), acc)

  defp resumed(_holds_no_timer, value, _path, {_at, reports}), do: {value, reports}

  defp member_resumed({:ok, member}, type, {value, key}, {path, at, reports}) do
    {member, reports} = resumed(type, member, path <> "." <> key, {at, reports})
    {Map.put(value, key, member), reports}
  end

  defp member_resumed(:error, _type, {value, _key}, {_path, _at, reports}), do: {value, reports}

  defp timed_elements(%{kind: :timer} = rules, {value, dims}, path, acc) when is_tuple(value),
    do: elements(value, dims, {path, []}, &timed(rules, &1, &2, &3), acc)

  defp timed_elements(_keeps_no_time, {value, _dims}, _path, {_at, reports}), do: {value, reports}

  # Each element of an array, in the elements' order, by its name, its subscripts' values;
  # a row of a 2-D or 3-D array in turn, each tuple built once.
  defp elements(value, [_count], {path, index}, each, {at, reports}) when is_tuple(value) do
    {list, {reports, _i}} =
      Enum.map_reduce(Tuple.to_list(value), {reports, 0}, fn element, {reports, i} ->
        name = Logex.Array.name(path, Enum.reverse([i | index]))
        {element, reports} = each.(element, name, {at, reports})
        {element, {reports, i + 1}}
      end)

    {List.to_tuple(list), reports}
  end

  defp elements(value, [_count | dims], {path, index}, each, {at, reports})
       when is_tuple(value) do
    {list, {reports, _i}} =
      Enum.map_reduce(Tuple.to_list(value), {reports, 0}, fn row, {reports, i} ->
        {row, reports} = elements(row, dims, {path, [i | index]}, each, {at, reports})
        {row, {reports, i + 1}}
      end)

    {List.to_tuple(list), reports}
  end

  defp elements(value, _dims, _path, _each, {_at, reports}), do: {value, reports}

  defp timed(
         %{kind: :timer, times: times},
         %{"last" => last} = timer,
         path,
         {{_name, now, aside_at} = at, reports}
       )
       when :erlang.map_get(times, timer) == 1 and last < now,
       do: moved(now - max(last, aside_at || last), timer, path, {at, reports})

  defp timed(_rules, value, _path, {_at, reports}), do: {value, reports}

  defp moved(0, timer, _path, {_at, reports}), do: {timer, reports}

  defp moved(gap, %{"last" => last} = timer, path, {{name, _now, _aside_at}, reports}),
    do: {%{timer | "last" => last + gap}, [{:resumed, name <> "." <> path, gap} | reports]}

  defp merged(%{env: env} = state, externals, globals),
    do: %{state | env: Map.merge(env, Map.take(globals, externals))}

  defp split(%{env: env} = state, externals), do: %{state | env: Map.drop(env, externals)}

  defp undeclared(names, %Program{tags: tags}), do: Enum.reject(names, &is_map_key(tags, &1))

  defp externals(%Program{tags: tags}),
    do: for({name, %Tag{section: :var_external}} <- tags, do: name)

  # Decision 44, and a global's one rule: one the configuration started declares that the
  # resource lacks starts at Logex.Configuration.initial/1, and a kept one whose initial
  # value changed keeps its running value. One only the configuration stopped declares is
  # kept, unused, so an instance set aside finds it if it comes back.
  defp globals(from, to, values) do
    was = by_name(from.globals)

    Enum.reduce(to.globals, {values, []}, fn global, {values, reports} ->
      was = Map.get(was, global.name)

      Map.fetch(values, global.name)
      |> global_moved(was, global, {values, reports})
      |> requalified(was, global)
    end)
  end

  # Decision 302 (the maintainer, 2026-10-29), decision 278's report for a global: a kept
  # global whose qualifier the edit changes from no `retain` to `retain`, or back, is
  # reported by its name with the value it holds, which the next warm restart keeps or no
  # longer keeps, and nothing is written. `non_retain` and none are one, neither retained,
  # so a change between them reports nothing (decision 299: `non_retain` states the
  # default).
  defp requalified(acc, nil, _global), do: acc

  defp requalified(acc, %Configuration.Global{retain: :retain}, %Configuration.Global{
         retain: :retain
       }),
       do: acc

  defp requalified({values, reports}, %Configuration.Global{retain: :retain}, global),
    do: {values, [{:retain_removed, global.name, requalified_value(values, global)} | reports]}

  defp requalified({values, reports}, _was, %Configuration.Global{retain: :retain} = global),
    do: {values, [{:retain_added, global.name, requalified_value(values, global)} | reports]}

  defp requalified(acc, _was, _global), do: acc

  defp requalified_value(values, global),
    do: reported(global.type, Map.fetch!(values, global.name))

  defp global_moved(:error, _was, global, {values, reports}) do
    value = Configuration.initial(global)

    {Map.put(values, global.name, value),
     [{:added, global.name, reported(global.type, value)} | reports]}
  end

  # Decision 157 (M5-10): the declared initial values are compared exactly, as decision 44
  # takes for a global what decision 29 does for a tag, so that a real's `0` and `0.0` are
  # two values, the running value kept either way.
  # M5-11 (decision 157): an array global's initial list is compared element by element,
  # each element whose declared value changed reported by its name, `limits[2]`, in the
  # elements' order; its type, so its sizes, is the same here, a change refused at accept.
  defp global_moved(
         {:ok, _value},
         %Configuration.Global{type: {:array, _, dims} = type} = was,
         global,
         acc
       ),
       do:
         [
           Logex.Array.indexes(dims),
           Logex.Array.declared(type, was.initial),
           Logex.Array.declared(type, global.initial)
         ]
         |> Enum.zip()
         |> Enum.reduce(acc, fn {index, old, new}, acc ->
           initial_changed(old, new, %{global | name: Logex.Array.name(global.name, index)}, acc)
         end)

  defp global_moved({:ok, _value}, %Configuration.Global{} = was, global, acc),
    do: initial_changed(declared(was), declared(global), global, acc)

  defp global_moved({:ok, _value}, nil, _global, acc), do: acc

  # M5-11: an array global's value is reported as a host is given one, a list, a list of
  # lists for more dimensions.
  defp reported({:array, _type, dims}, value), do: Logex.Array.to_list(value, dims)
  defp reported(_type, value), do: value

  defp declared(%Configuration.Global{initial: nil} = global), do: Configuration.initial(global)
  defp declared(%Configuration.Global{initial: initial}), do: initial

  defp initial_changed(same, same, _global, acc), do: acc

  defp initial_changed(old, new, global, {values, reports}),
    do: {values, [{:initial_changed, global.name, {old, new}} | reports]}

  # Decision 40: a task whose interval changed is next due at min(next_due, now + new),
  # its trigger's last sample kept, so no switch fires an event, `now` the step's time,
  # the resource's own and `elapsed_ms` since, the wall clock's through the runner
  # (decision 139). No task is added or removed, and an event task keeps its interval or
  # its lack of one, both refused at accept, so each task is in both, and one with a
  # changed interval has one in both.
  defp tasks(from, to, %{tasks: states}, now) do
    was = by_name(from.tasks)

    {states, reports} =
      Enum.reduce(to.tasks, {states, []}, fn task, {states, reports} ->
        old = Map.fetch!(was, task.name)
        retimed(old, task, now, {states, priority(old, task) ++ watchdog(old, task) ++ reports})
      end)

    {states, reports ++ orders(from, to)}
  end

  # A priority is read at each cycle's sort, so a changed one needs no state, and is
  # reported.
  defp priority(%{priority: same}, %{priority: same}), do: []

  defp priority(%{priority: old}, %{name: name, priority: new}),
    do: [{:priority, name, {old, new}}]

  # Decision 129: a watchdog is read by the runner at each step of a round, with no state
  # in the resource, so a changed one needs no state, and is reported, in ms, 500 for none.
  defp watchdog(old, task),
    do: watchdog_moved(Configuration.watchdog(old), Configuration.watchdog(task), task.name)

  defp watchdog_moved(same, same, _name), do: []
  defp watchdog_moved(old, new, name), do: [{:watchdog, name, {old, new}}]

  # Decision 62: the order of the instances on each task, `:none` for the task-less ones,
  # is their execution order, and the order of the tasks breaks ties of priority and due
  # time (decision 11). Neither is state, so a reorder is allowed; one is reported wherever
  # the names both configurations have there change their order among themselves, with
  # every name there in its new order.
  defp orders(from, to) do
    {untimed_was, untimed_now} = {untimed(from), untimed(to)}
    was = Enum.group_by(from.instances, &ordered_on(&1.task, untimed_was), & &1.name)
    now = Enum.group_by(to.instances, &ordered_on(&1.task, untimed_now), & &1.name)

    ordered(:tasks, timed(from.tasks), timed(to.tasks)) ++
      Enum.flat_map(now, fn {task, names} -> ordered(task, Map.get(was, task, []), names) end)
  end

  # Decision 129: the continuous task is never due and takes part in no tie, so its
  # place among the task lines is no order; the tasks' order is the timed tasks'.
  defp timed(tasks),
    do: for(%Configuration.Task{continuous: false, name: name} <- tasks, do: name)

  # Decision 129: the untimed instances, with no task or `with` the continuous task, are
  # one order, under its name, or `:none` where none is declared.
  defp ordered_on(task, untimed), do: untimed_key(runs(task, untimed))

  defp untimed_key({:untimed, untimed}), do: untimed
  defp untimed_key(task), do: task

  defp ordered(name, was, now) do
    both = Map.new(was, &{&1, true})
    kept = Map.new(now, &{&1, true})

    reorder(
      Enum.filter(was, &is_map_key(kept, &1)) == Enum.filter(now, &is_map_key(both, &1)),
      name,
      now
    )
  end

  defp reorder(true, _name, _names), do: []
  defp reorder(false, name, names), do: [{:order, name, names}]

  defp retimed(%{interval: same}, %{interval: same}, _now, acc), do: acc

  defp retimed(%{interval: old}, %{name: name, interval: new}, now, {states, reports}) do
    %{next_due: next} = state = Map.fetch!(states, name)
    due = min(next, now + new)

    {Map.put(states, name, %{state | next_due: due}),
     [{:interval, name, {old, new}} | next_due(name, next, due)] ++ reports}
  end

  defp next_due(_name, same, same), do: []
  defp next_due(name, next, due), do: [{:next_due, name, {next, due}}]

  # ---- assemble and cancel: the prune -----------------------------------------------------

  # Assemble keeps the candidate, from test, and cancel after an untest the original, which
  # runs: each instance kept in both pruned by its type's plan for the direction that last
  # switched to it, by path; every instance set aside pruned whole; and every global the
  # configuration kept does not declare pruned. Nothing is switched, so no one-shot is
  # blocked and no `.pre` moves.
  #
  # Each holder is started again before the instances are pruned, so that what a prune
  # reports of its var_output, `{:held, "m1.aux", 0}`, is of the value the hold leaves, as
  # a switch reports it, where until the review of RV-10 assemble and cancel reported the
  # value a restart had left beside the `:holds` that moved it.
  defp prune(edit, runtime, direction) do
    {from, to} = sides(edit, direction)
    froms = Map.new(from.instances, &{&1.name, &1.type})
    keep = by_name(to.globals)
    resource = Runtime.fields(runtime)

    {globals, gone} =
      Map.split_with(resource.globals, fn {name, _value} -> is_map_key(keep, name) end)

    {instances, reports} =
      held_again(
        Map.fetch!(edit.holders, direction),
        to,
        {globals, resource},
        {resource.instances, []}
      )

    {instances, reports} =
      Enum.reduce(to.instances, {instances, reports}, fn instance, acc ->
        pruned(instance, Map.get(froms, instance.name), {edit, direction}, acc)
      end)

    {instances, reports} =
      Enum.reduce(
        to.instances,
        {instances, reports},
        &undeclared(&1, Map.get(froms, &1.name), to.programs, &2)
      )

    report =
      reports ++
        for({name, value} <- gone, do: {:pruned, name, host(value)}) ++
        for({name, state} <- resource.aside, do: {:instance_pruned, name, state.type}) ++
        holding(Map.fetch!(edit.held, direction), globals)

    {Runtime.edited(runtime, %{instances: instances, globals: globals, aside: %{}}),
     Enum.sort(report)}
  end

  # RV-3's review: assemble and cancel report each held point, `{:held, global, value}`,
  # so each holder of the configuration they keep is started at its global's value as a
  # switch starts it, `{:holds, path, value}`, where it holds another, which only a restart
  # since the edit's last switch leaves, that restart having started the var_output and
  # the global each at its own first value: until the review the point then moved to the
  # var_output's at its instance's next run, an event task's perhaps cycles later, while
  # the step said it held. With no holder, nearly every edit, it costs one clause.
  defp held_again([], _to, _resource, acc), do: acc

  defp held_again(holders, to, {globals, runtime}, {instances, reports}) do
    types = Map.new(to.instances, &{&1.name, &1.type})
    context = %{globals: globals, runtime: runtime}

    Enum.reduce(Enum.group_by(holders, &elem(&1, 0)), {instances, reports}, fn
      {name, holders}, {instances, reports} ->
        program = Map.fetch!(to.programs, Map.fetch!(types, name))

        {state, held, _writes} =
          held_in(holders, Map.fetch!(instances, name), {name, context, program}, &all/1)

        {Map.put(instances, name, state), held ++ reports}
    end)
  end

  defp pruned(%{name: name, type: type}, type, {edit, direction}, {instances, reports}) do
    plan = Map.fetch!(Map.fetch!(edit.plans, type), direction)
    record = Map.get(edit.records, name, Plan.record())
    {state, report} = Plan.prune(plan, record, Map.fetch!(instances, name))

    {Map.put(instances, name, state),
     for({kind, path, detail} <- report, do: {kind, name <> "." <> path, detail}) ++ reports}
  end

  defp pruned(_added, _other, _context, acc), do: acc

  # Decision 315 (the maintainer, 2026-10-30): every prune drops whatever a kept instance's
  # running program does not declare, at any depth, whatever left it there, an edit this
  # one superseded among them (decision 66), each reported `:pruned` by its path, as
  # Logex.Edit reports a tag a prune drops. An instance of one type in both configurations
  # the type's plan has pruned to exactly what its program declares, at any depth, so only
  # one the edit retyped or added is walked here, and a prune of an edit that retypes
  # nothing costs what it did.
  defp undeclared(%{type: type}, type, _programs, acc), do: acc

  defp undeclared(%{name: name, type: type}, _from, programs, {instances, reports}) do
    program = Map.fetch!(programs, type)
    %Instance{env: env} = state = Map.fetch!(instances, name)
    {env, gone} = declared_only(env, Program.typed_tags(program), name, reports)
    {Map.put(instances, name, %{state | env: env}), gone}
  end

  defp declared_only(env, tags, prefix, reports) do
    {kept, gone} = Map.split_with(env, fn {name, _value} -> is_map_key(tags, name) end)

    reports =
      Enum.reduce(gone, reports, fn {name, value}, acc ->
        [{:pruned, prefix <> "." <> name, host(value)} | acc]
      end)

    Enum.reduce(tags, {kept, reports}, fn {name, %Tag{type: type}}, acc ->
      inside(type, name, prefix, acc)
    end)
  end

  # Inside a user block's instance, or each element of an array of them, the members its
  # type declares; a built-in's members are fixed, and any other value holds none.
  defp inside(type, name, prefix, {env, reports}),
    do: inside_of(type, Map.get(env, name), {name, prefix}, {env, reports})

  defp inside_of(%FbType{body: %Program{}} = type, %{} = map, {name, prefix}, {env, reports}) do
    {map, reports} = members_only(map, type, prefix <> "." <> name, reports)
    {Map.put(env, name, map), reports}
  end

  defp inside_of(
         {:array, %FbType{body: %Program{}} = type, dims},
         values,
         {name, prefix},
         {env, reports}
       )
       when is_tuple(values) do
    {values, reports} = elements(values, dims, {type, prefix <> "." <> name, []}, reports)
    {Map.put(env, name, values), reports}
  end

  defp inside_of(_type, _value, _at, acc), do: acc

  defp members_only(map, %FbType{members: members} = type, path, reports) do
    names = Map.new(members, &{&1.name, FbType.type_of(type, &1)})
    {kept, gone} = Map.split_with(map, fn {name, _value} -> is_map_key(names, name) end)

    reports =
      Enum.reduce(gone, reports, fn {name, value}, acc ->
        [{:pruned, path <> "." <> name, host(value)} | acc]
      end)

    Enum.reduce(names, {kept, reports}, fn {name, type}, {map, reports} ->
      {map, reports} = inside(type, name, path, {map, reports})
      {map, reports}
    end)
  end

  defp elements(values, [count], {type, path, above}, reports) do
    {kept, reports} =
      Enum.map_reduce(0..(count - 1), reports, fn i, reports ->
        members_only(elem(values, i), type, Logex.Array.name(path, above ++ [i]), reports)
      end)

    {List.to_tuple(kept), reports}
  end

  defp elements(values, [count | dims], {type, path, above}, reports) do
    {kept, reports} =
      Enum.map_reduce(0..(count - 1), reports, fn i, reports ->
        elements(elem(values, i), dims, {type, path, above ++ [i]}, reports)
      end)

    {List.to_tuple(kept), reports}
  end

  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
