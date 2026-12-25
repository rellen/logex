defmodule Logex.Runtime do
  @moduledoc """
  Runs a compiled program as instances, one scan at a time. Nothing here reads a clock:
  the host injects time.

  - `instance/1` makes an instance's state, every tag at its initial value.
  - `call/4` is one scan of one instance: copy the inputs in, run the rungs in order, give
    the outputs back. It is what a configuration's scheduler calls for each instance it runs.
    Since M3-5 a `jmp` whose rung is true skips the rungs after it up to the one its label
    heads, `lbl`, once its own rung is done: a skipped rung runs nothing, so all it holds is
    frozen, as in a function block whose `cal` is false, and a timer in it catches up when
    it next runs (decisions 81, 82 and 104).
  - `put_inputs/3`, `scan/2` and `scan/3` are the task-less sugar: the implicit
    configuration of one instance, whose var_inputs are the host's input image.
  - `restart/3` starts an instance again, keeping its clock and the inputs that fit their
    types.
  - `retained/2` and `retained/1` take a lone instance's or a resource's retained values
    out as plain data, the retained image, and `instance/2` and `start/2` start a new one
    from an image, giving what they dropped (M6-4, `docs/organisation.md` §4.13,
    decisions 273, 277 and 282).
  - `start/1`, `cycle/3`, `next_due_in/1`, `overlaps/1`, `get/2`, `get!/2` and `restart/2` run a
    configuration (`Logex.Configuration`) as one resource, `%Logex.Runtime{}`, below.
    Since M4-3 `cycle/3` is the composition of three internal steps, hidden as `edited/2`
    is, which `Logex.Runner` calls so that it can read its clock between a cycle's task
    runs (decision 118): the host contract does not change.

  **A configuration** (M2-1, `docs/organisation.md` §4.6). `start/1` makes the resource at
  time 0: every global at its initial value, every program instance as `instance/1` makes
  it, every task with an interval due at once, and every trigger's last sample 0. A
  *cycle* is one step of the resource, `cycle/3`, and a *scan* one execution of one
  instance, `call/4`. Each cycle, in order:

  1. `now` advances by `elapsed_ms`.
  2. `inputs`, keyed by input-point name, merge into the input points, which keep their
     values between cycles: a host sends only what changed, and every scan of the cycle
     sees the one sample. Since M5-13 an element of a located array is an input point of
     its own, keyed by its element's name, `%{"temps[3]" => 37.5}`, the rest of its array
     kept, since decision 384 by its subscripts' values however a host writes them,
     `%{"temps[03]" => 37.5}` setting `temps[3]`, two keys that name one point refused, and
     since decision 241 an array of input points named whole is a list of its
     shape, `%{"temps" => [...]}`, as a program's array var_input is (decision 222), set
     whole or by its elements in one call, never both; the outputs give each element of a
     located array of output points by its name, `"lamps[2]"` (decision 156).
  3. Each task's `single`, its trigger, if it has one (M2-6), is sampled once, after the
     merge and before any scan, so a trigger logic writes takes effect in the next cycle
     and a 1, 0, 1 inside one host step is not seen. A periodic task is due when its next
     due time has come. Every task's phase is anchored at 0, `start/1`'s `now`, so a first
     cycle that advances the clock reports the periods it spans. An event task is due when
     its trigger samples 1 and sampled 0 last, a trigger already 1 in the first cycle
     counting (decision 11), its due time the cycle's `now`. A task with both runs at most
     once a cycle: on an edge, or while its trigger samples 0 and a due time has come; a
     due time that comes while it samples 1 is skipped, not counted, the next on the same
     phase, so an edge run does not move the phase (decision 39); a late cycle is read by
     its sample alone, an edge cycle skipping the due times since the last (decision 51),
     a cycle that samples 0 running one that came while the image held 1 (decision 52).
     Due tasks run by priority, 0 first, then the earlier due time, then the order the
     configuration declares them; each runs its instances in the configuration's order,
     and the untimed instances run last, once each, in every cycle, in that order too:
     those with no task and, since M4-2, those of the configuration's continuous task,
     with `with` naming it or none, which means the same (decision 111). The continuous
     task is never due and never overlaps, and is listed at 0. A task's `watchdog` is the
     runner's to read (`Logex.Runner`): no cycle reads one, however long a run takes.
  4. A scan copies each connected var_input in, from its global or constant, and each
     var_external's global into the instance's state (M2-4), runs the instance through
     `call/4`, splits each var_external off again into its global, and then copies each
     connected var_output out to its global, so a connection's copy-out lands after a write
     through a var_external to the same global (decision 47). An instance sees what an
     earlier one wrote in the same cycle and never what a later one writes, through a
     connection and through a var_external alike.
  5. A task that ran periodically moves its next due time on by whole intervals past
     `now`, so its phase never drifts. Each period it missed, because the cycle came late,
     is counted, not run again: `{:overlap, task, missed}`, and `overlaps/1` gives each
     task's count. A task with a single alone never overlaps, and is listed at 0.
  6. The outputs are every output point, after every scan of the cycle.

  The events, in the order they happened, are `{:ran, task, instance, now}`, `task` being
  the continuous task's name for an untimed instance where the configuration declares one
  (M4-2, decision 111), and `:none` where it declares none, `{:overlap, task, missed}`, just before its task's
  scans, and since M3-3 `{:fault, task, instance, fault}`, a `%Logex.Fault{}`, each
  fault the scan met, just after its scan's `{:ran, ...}`, in the order they happened
  (decision 99): a minor one, a zero divisor or, since M5-10, a negative root (decision
  164), which the plant runs on through, and since M5-9 a major one, a bit whose number a tag holds out of its word's bits (decisions 153
  and 160), and since M5-12 an element whose subscript a tag holds outside its dimension
  (decision 153), whose instruction did nothing, the scan and the cycle running on: a cycle runs
  every due step whatever its events, so a host driving the resource itself sees the
  event and decides, where `Logex.Runner` trips at the end of the step that met the
  round's first. They are an open set: a host tolerates a
  kind it does not know; an event task's run is its `{:ran, ...}` events, with no kind of
  its own. `next_due_in/1` is when a
  periodic due time next comes, which a runner sleeps on: it counts periodic due times
  only, a task with a single and an interval's among them even while its trigger is held
  1, since task-less instances run in whatever cycle comes and an edge is seen only in a
  cycle the runner makes (decision 50), so a runner of only those paces its own cycles.
  `get/2` reads a global, any declared tag of a program instance, a `var` among them and a
  var_external, which it reads as its global, or a public member of a function block
  instance in one; never an internal member, an instance whole, a task or the
  configuration, and a path that names one of those is told which it names: `get/2` gives
  `{:ok, value}` or `{:error, reason}`, and `get!/2` the value, raising `ArgumentError`
  with that reason (decision 41). `restart/2` starts the resource again, as `start/1` left
  it but for its clock and its input image, which it keeps, as `restart/3` keeps an
  instance's var_inputs. A `%Logex.Runtime{}` is opaque, plain data: one built or edited
  by hand is outside this contract. A `%Logex.Configuration{}` is the data
  API, built by hand by design, so `start/1` checks it again.

  A cycle and `next_due_in/1` take time linear in the tasks declared, whatever is due, but
  for the sort of the tasks due, n log n in them, every trigger sampled once a cycle.
  A refusal lists the names a key could have been once, on the first line that needs
  them, so its message is linear in its problems; its time is not, since each unknown key
  is matched against every name for a did-you-mean, quadratic in the two, as the `.ld`
  compiler's refusals are. Only a host's own mistake pays it.

  **A host's loop.** Only the host reads a clock. A runner sleeps `next_due_in/1`
  milliseconds, or less when it paces task-less instances or watches for an input to
  change, then reads its devices into an input map, calls `cycle/3` with the time that
  really passed and that map, and writes the outputs it gets back to its devices:

      rt = Logex.Runtime.start(config)
      # loop: sleep, then
      {rt, outputs, events} = Logex.Runtime.cycle(rt, elapsed_ms, inputs)

  What it may rely on:

  1. The first cycle runs at once, after `start/1` and after `restart/2`, whatever
     `next_due_in/1` says (decision 50): it is 0 then only where a task has an interval,
     and an event task whose trigger is already 1 runs in that cycle. A first cycle a
     whole interval later reports the run it missed. A trigger that logic writes fires at
     the next cycle the runner makes, and one that nothing writes, an unlocated global,
     fires once a start if its initial value is 1 and never otherwise.
  2. Late is reported, never replayed: a task runs once however late, and keeps its phase.
  3. Inputs are a delta: only input points, each with a value that fits its type, merged
     into the image, every problem with one call in one raise, in key order. The image
     starts at 0, so a host's first cycle carries every input point it knows.
  4. Outputs are a snapshot: every output point, every cycle, whether or not anything ran.
  5. Events are a log and an open set.
  6. A cycle is a function of its arguments, so a host that records each cycle's
     `elapsed_ms` and inputs replays every output and event exactly.
  7. A mistake by the host raises `ArgumentError`, and nothing else escapes.

  **One rule for each piece of a resource's state** (`docs/organisation.md` §4.9), which
  `start/1` uses and `Logex.Configuration.Edit`, the edit of a running configuration
  (OE-2), uses for a piece it adds, with its exceptions:
  - the clock, `now`, is 0 at `start/1`, moves on by each cycle's `elapsed_ms`, and is
    kept by `restart/2` and by every step of an edit;
  - since RV-3's review the restart count, `restarts`, is 0 at `start/1` and `start/2`,
    moves on by one at each `restart/2`, warm or cold, and is kept by a cycle and by every
    step of an edit, which reads it: a configuration edit's switch gives back a hold of the
    last one only where no restart came since (decision 347), where the instance's `first`,
    which a cycle clears, stood for it;
  - a global starts by `Logex.Configuration.initial/1`: at `start/1`, at `restart/2` but
    for an input point, whose value is the host's from its first cycle on and is kept, and
    since M6-3 at a warm `restart/2` but for a global the configuration declares `retain`
    (decisions 268 and 271), whose value it keeps, a var_external of it reading the kept
    value, no located global being one (decision 272); at a cold one every such global too;
    since M6-4 at `start/2` but for a retained global its image holds of exactly its type,
    fitting it, whose value it takes (decision 277), an integer for a real at its nearest
    real (decision 311); and
    at the switch that first finds one the configuration started declares missing. A kept
    one whose initial value an edit changes keeps its running value until `restart/2`
    (decision 44); one only the configuration stopped declares is kept unused until
    assemble or cancel prunes it, or the first test of an edit that supersedes this one
    drops it (decision 66); and an output point nothing drives any more holds its
    value (decision 20); and since decision 315 every prune drops a kept instance's tag
    or member its running program does not declare, whatever left it there;
  - a program instance starts as `instance/1` makes it, every tag by
    `Logex.Program.initial_env/1`, whose doc lists the edit's exceptions, and `restart/2`
    restarts it through `restart/3`, its `now` the resource's since decision 382: since
    M6-2 a warm one keeps each path its program retains (`Logex.Program`'s `retained`,
    decisions 266 and 270), a retained timer's `last` set to the resource's `now`, so the
    time before the restart since the timer last ran is not counted (decision 273, decision
    188 holding), as at `start/2`, and since decision 385 a retained `tof` held on and not
    timing put at rest, and puts back every other, a cold one every path; an instance set
    aside is dropped either way (decision 65); and since M6-4 `start/2` starts one as
    `start/1` does and lays the image's values over it where decision 277's matching keeps
    them, a timer's or counter's preset the program's where an instruction gives it
    (decisions 308 and 378), each retained
    timer's `last` the start's `now`, 0 (decision 273), as `instance/2` does a lone one. A cycle reports the faults of its scan as events and
    keeps none (M3-3, decision 99), so its `faults` is `[]` between cycles, and a restart
    and an edit's switch find it so. An edit's switch moves a kept one by its program
    type's plan (`Logex.Edit`'s rules, by path), its `now` set to the resource's after fix
    F11's undo reads its own (decision 56); one only the configuration started runs starts
    as `start/1` starts one, or comes back from aside;
  - a var_external (M2-4) holds no state of its own in a resource: there is one copy of
    each global, the resource's. A cycle merges it into its instance's state for the one
    scan and splits it off after; `start/1` and `restart/2` drop the 0 that `instance/1`
    and `restart/3` give it, so between cycles no instance's state holds one. An edit's
    switch merges each by the var_externals of the program it stops before the instance's
    switch and splits each off by those of the program it starts after, with any of the
    first that the second does not declare (decision 45), so a tag both declare keeps its
    value whatever its section, a `var` made a var_external drops its own value for the
    global's (decision 55), and no switch writes a global;
  - a task is due at the clock, `now`, with no overlap counted: at 0 by `start/1`, at the
    kept clock by `restart/2`. No edit adds or removes a task while it runs (decision 19),
    so no edit starts one by this rule. A task an edit keeps keeps its overlap count and
    its due time, except that an interval the edit changes makes it next due at
    `min(next_due, now + new interval)`, at test and again at untest (decision 40);
    the continuous task (M4-2) is never due and keeps an overlap count of 0, and no edit
    adds or removes it, or makes a task continuous or timed (decision 129);
  - a task's trigger (M2-6), the last sample of its `single`, is 0 at `start/1` and by
    `restart/2`, so a trigger already 1 fires in the next cycle, but since decision 305 a
    warm `restart/2`'s for a `single` the configuration declares `retain` is kept, since
    decision 313 the last sample the resource took, not the value kept, so a trigger
    sampled at 1 fires on no rising edge (decision 274) and a rise logic wrote after the
    sample fires once, and since M6-4 `start/2`'s for a `single` the image put back, the
    sample the image holds for it (decision 313), a task's own by its name where the
    image holds one (since RV-3's review), every other 0; and a cycle
    samples it once, after the input merge and before any scan, the sample standing as
    its last at once, but since decision 350 a rise, which runs the task, only with the
    step that runs it (`cycle_step/2`), so a round the runner's trip stops before that
    step leaves it as it was, in the resource and in its retained image, and the task runs
    on the next cycle that samples the rise; a cycle, which runs every step, ends as it
    did. An edit's switch keeps it, so a
    switch fires no event, and its accept refuses a changed `single`, or an `interval`
    added to or removed from a task with one, while the plant runs (§4.9);
  - the generation (OE-2), the count of the configuration edits' steps taken on the
    resource, is 0 at `start/1` and kept by a cycle and by `restart/2`, so that a restart
    during an edit keeps the edit's stage. Every step of an edit but accept moves it on by
    one, cancel from accept included (decisions 60 and 64), so an edit that has ended can
    never step again;
  - the instances set aside (OE-2), `aside`, the state of each instance an edit's switch
    stops, by name, are none at `start/1`, kept by a cycle and never scanned, and dropped
    by `restart/2`, so the next switch starts each again (decision 65). A switch sets
    aside each instance only the configuration it stops runs, and the old state of one it
    retypes, and brings one back where the configuration it starts runs it again, its
    `now` the resource's and each timer that was timing resumed from the switch (decision
    57); assemble, and cancel after an untest, prune them, and an edit's first test drops
    those an edit it superseded left (decision 66).

  A program instance inside a resource is edited only with its configuration, through
  `Logex.Configuration.Edit`, whose steps take and return the resource and write it
  through this module alone (`edited/2`, internal), as its opacity requires; `Logex.Edit`
  takes one lone instance, which `instance/1` made. `restart/2` restarts the whole
  resource, during an edit too, keeping its stage; there is no restart of one instance
  inside it.

  A program run alone, through `instance/1`, `call/4` and `scan/2,3`, keeps a
  var_external as a tag of its own, at 0, which its host cannot set, as no input is but a
  var_input, and `restart/3` puts back at 0 (M2-4): exactly a one-instance configuration
  with, for each var_external, an unlocated global of no initial value that no other
  instance uses. So `scan/2` and a one-instance configuration give identical outputs for
  such a program too, given those globals.

  A user function block's instance (M2-5) is a map in the env, under its name, of its
  members, an instance it holds a map in that; `cal` runs it, rung power its EN, its body
  over that map with the scan narrowed to it (`Logex.Scan`), and on a false EN nothing at
  all (decision 12).

  A lone running instance takes a changed program through `Logex.Edit` (OE-1,
  `docs/organisation.md` §4.9): accept, test, untest, assemble or cancel, each between two
  scans, its state moved by name. An instance carries two fields for it
  (`Logex.Instance`): `ons_blocked`, the storage bits whose `ons` its next scan blocks,
  and since M3-1 the counters' edge memories whose `ctu` or `ctd` it blocks, and since M3-4
  the storage bits whose `osr` or `osf` it blocks,
  which an edit's switch sets and only the runtime fills into a scan (`Logex.Scan`), and a
  scan empties but for a bit inside an instance whose body it did not run (M2-5), and since
  M3-5 one on a rung a jump skipped (decision 106); and
  `switched`, which an edit's switch sets and a scan clears. Since M3-3 a third,
  `faults`, the faults of its last scan (decision 99), which each scan replaces and
  nothing else writes, is how a lone instance's host sees a zero divisor, and since M5-9 a
  bit number out of range, a major fault, and since M5-12 a subscript out of range, the
  scan run on: after `call/4`,
  `scan/2` or `scan/3`, `state.faults` is every `%Logex.Fault{}` that scan met, in order,
  `[]` for none.

  **The host contract.** A mistake by the host raises `ArgumentError` (a host bug, not a
  PLC event, `docs/organisation.md` §4.6); a mistake in the source is a diagnostic from
  `Logex.compile/2`. Only a declared `var_input` may be set, by its name as a string, with
  a value that fits its type exactly, by `Logex.Declarations.fits?/2`: a bool is 0 or 1, a
  dint an integer from -2147483648 to 2147483647, and since M5-3 each integer width an
  integer in its own range, a uint 0 to 65535, and since M5-10 a real any number within its
  range, stored as its nearest value, 16777217 in a `real` as 16777216.0, 2^128 refused
  (decision 166). Since M5-11 (decision 151) an array var_input is set whole, as a list of
  its first dimension's size, a list of lists for more dimensions, each element fitting its
  type, a misfit a line by the element's name, `w[1,2]`, and since decision 222 one element
  alone may be set by its name, `%{"steps[3]" => 5}`, every other kept, one subscript a
  dimension, each a number within it, and one call setting an array whole or by its
  elements, each once; and an array var_output is given as such a list. Every input
  problem in one call comes in one raise, a line each, in key order, each value through
  the one cut (decision 586), and since decision 610 the first hundred of them and then
  one line that counts the rest, `and 99900 more mistakes, not listed`, none of them made,
  an array's value one problem however many of its elements do not fit, its first ten
  misfits a line each and one that counts the rest (decision 634),
  so that 100,000 keys a bridge sends by mistake are told in a few kilobytes, where they
  were told in 9.6 MB, as every refusal of this module that tells a line a mistake tells
  them; and since decision 613 a key past 4,096 bytes is cut where a line quotes it, and
  told how long it was, `` `aaaa…` (1000000 bytes) ``. Inputs merge into the instance, so
  a host sends only what changed. Outputs are every `var_output`.
  Time never goes backwards for an instance, and a `%Logex.Scan{}` must agree with it about
  `first`; its `ons_blocked` is the runtime's, which `call/4` fills in with a map of the
  bits the instance's list names, so a host leaves it out. A state is matched to its program
  by name, and since decision 171 its values are checked wherever it is handed in, after
  its owner: an integer outside its tag's or member's type, 5000000000 in a dint or 5 in a
  bool, at any depth, is refused, every such value a line of one message, so that nothing
  outside its type ever reaches a scan; and since decision 173 a value that is no integer
  in a bool or an integer tag or member, 37.5, `nil` or `"x"`, is outside its type too,
  "it is a dint, and its value must be an integer, found 37.5", retiring M1-4's reading
  of one for a state handed in; so since decision 184 is an instance's tag that holds no
  map, "it is a ton, and its value must be a map of its members, found 5", and since
  decision 186 a timer's `last` that is no integer, and since decision 188 one later than the instance's `now`,
  and since M5-10 a real's value that is no value of its type, an integer, −0.0, a
  subnormal or, in a `real`, a float no single is, "it is a real, and 0.1 is no value of
  a real, whose nearest is 0.10000000149011612" (decision 150), and since M5-11 an array
  whose value is no tuple of its sizes, "its value must be a tuple of 2 tuples of 3
  elements", an element outside its type by the element's name, `w[0,2]`, and a state
  that lacks an array, which a state holds whole, so that a write of an element always
  finds its array. A resource's instance is checked as each scan takes it, and before it
  each global a connection copies into it against the global's own type, which may be
  narrower than the var_input it fills (decision 159): "runtime.globals holds `a`
  outside its type: it is a uint, and 70000 is outside 0 to 65535", and since M5-11 a
  global array a connection copies whole whose value is no tuple of its sizes of its
  elements' values. A resource's instance is restarted with its var_externals' globals in
  its state, as a scan takes it. A var_external's global that does not fit its own type,
  which only a host gives it, is told as the global's, `runtime.globals holds`, by a cycle
  and a restart alike, where it was told as the state's (since the review after Milestone
  6). The check is linear in the state, a guard a value, and since RV-6 builds no
  element's name but for a message (decision 352). Its env's keys are tag names: a scan
  keeps its own records in a routine's env under atoms no tag can be, `:faults`, `:jump`,
  `:ran` and since RV-6 `:open`, and takes each out before it ends, so an env holding one
  is refused, since it would change the run; a block instance's map holding one has it
  dropped before its body runs.

  **A large array** (RV-6, decision 352). A scan's write of an element of an array of more
  than 256 elements at every depth, or of any array once its routine has opened one, is
  kept in the routine's record of the arrays it has written, `:open`, every read of an
  element in that routine reading it there first, and the routine builds each such array
  again once as it ends, in one pass over each tuple a write reaches, where a write put
  the element into the array's tuple and so copied the whole array: a scan that runs each
  of n elements of an array of instances, or writes each of an array's, allocates words
  linear in n, `ton[16000]` scanned element by element in some 84 ms where it took 1.8 s,
  as many scalar timers in 56. Its time is not quite linear: `ton[n]` scans in 8, 37 and
  218 ms at 4,096, 16,384 and 65,536 in a fresh process, as many scalar timers in 7, 29
  and 133, and in 6, 66 and 401 ms in a process that holds the state between scans, as a
  runner does, its heap the larger (RV-6's review). An array of 256 elements or fewer is written into its tuple as
  before, so a program of small arrays scans as it did; one larger pays some 20
  reductions a written element for the record, whose copy, which reductions count as
  about one, it no longer makes. Nothing a host sees changes: a state between scans holds
  each array whole, as before.
  Scanning a recompile of
  the same name over a kept instance, a *plain swap*, stays in this contract: the instance
  keeps its values until `restart/3`, so a tag the recompile adds reads 0. A timer or a
  counter it adds is the exception: since decisions 654 and 690 a state that lacks one, or
  lacks a member of one, a counter's map left under what is now a timer among them, is
  refused by `call/4`, `put_inputs/3`, the scans and `Logex.Edit`'s steps, and
  `restart/3` takes it and starts a new one. So is an `rto`'s map under a `ton`, a `tof`
  or a `tp`, long ones too, told by its `r` (decision 699). Any other map that holds every
  member of its type is taken, a `ton`'s under a `tof` or a `tp`, whose members are its
  own. A tag whose type the recompile changes keeps its old value, refused at
  the next call where it is an integer outside its new type (decision 171), or a value
  that is no map under what is now an instance (decision 184), a timer's map
  reaching the outputs and the contacts, and a timer whose `ton` it gives back catches up
  all the time it was not run.
  `Logex.Edit` moves a state to a new program by rule instead: it starts what is added,
  restarts a value that does not fit its type, refuses a type change, moves a timer's
  `.pre` to a changed preset where logic left it alone, resumes a timer it gives back
  its `ton` from the switch, and blocks each one-shot and counter it adds or changes until a scan runs
  it, the next scan at the top level, or the next that does not skip its rung (decision
  106), where a plain swap's first scan can fire one whose condition was already true;
  inside a function block's instance it does each of these by the member's path (M2-5).
  `restart/3` starts every tag again but the `var_input`s whose values fit their types,
  and empties `ons_blocked`. A program whose arithmetic computes in a destination that
  has no integer type, its tag retyped or taken out of the table, which only a program
  edited by hand after it compiled holds, is refused a line each
  (`Logex.Program.edited_by_hand/1`, decision 182) where it is first handed in, since
  decision 190 once: `instance/1`, `start/1` through `Logex.Configuration.check/1`, and
  an edit's accept, since decision 200 for the program running as well as its candidate;
  and since decision 197 so is one whose `units`, each timer's unit, are not the ones its
  tags give (`Logex.Program.units/1`), and since M5-10, M5-11 and M6-1 one whose `reals`,
  `arrays` or `retained` are not, or whose bitwise instruction's destination has no type
  it can compute in; and since decision 616 one that holds a struct where a map is due, a
  `Date` or a `Time` as its tags, its blocks, its arrays, units or reals, a line each, where
  it raised Protocol.UndefinedError out of `instance/1`; and since decision 630 one whose
  table, or a held body's, holds a tag that is no `%Logex.Tag{}`, a `Date` as `total`'s, a
  line a tag, where it raised FunctionClauseError; and since decision 648 one whose table
  holds a key that is no name, `:total`, a line a key. Every other entry point checks
  only a program's shape, so a program swapped in by hand after that check is trusted, and
  a scan that
  reaches such a destination raises there. Otherwise a `%Logex.Program{}`,
  `%Logex.Instance{}` or `%Logex.Edit{}` built or edited by hand is outside this contract, and so is one that holds a block type whose body
  was edited by hand, which may raise: a body whose rungs are no IR does. Only a `cal` of
  an instance its table lacks, or whose type it names and does not hold, is defined: it
  runs nothing. A type given to `Logex.compile/2` or `Logex.Tag.new!/4` cannot be one: it
  is the one its source text compiles to (`Logex.FbType.user?/1`, decision 54).

  **During an edit of a running configuration** the host's loop is unchanged: it takes
  each step between two cycles, keeps the runtime each step returns, which `cycle/3` then
  runs, and tolerates a report kind it does not know. The input image is the resource's,
  kept across every step; each var_input is copied in from its connection; and a held
  output point is among every cycle's outputs at the value it holds. A step on an edit
  that has ended or that another has stepped past is refused by the generation; two
  resources started from one configuration cannot be told apart, so stepping an edit on
  the other is outside this contract (decision 60).

  **During an edit of a lone instance** the host scans, sets inputs and restarts through
  `Logex.Edit.running/1`; scanning the other program is outside this contract. The edit
  adds two duties (OE-1, fix F10):
  - under test, send only the var_inputs of `Logex.Edit.running(edit)`: one the candidate
    removed is refused as undeclared, like any other;
  - resend every input a step reports as `{:input, name, value}` before the next scan,
    since across a switch "a host sends only what changed" is no longer enough, and stop
    sending each one it reports as `{:unread, name, value}`.
  """

  alias Logex.{
    Configuration,
    Declarations,
    Diagnostic,
    Fault,
    FbType,
    Instance,
    Program,
    Scan,
    Tag,
    Walk
  }

  alias Logex.FbType.Member
  alias Logex.Image
  import Logex.Declarations, only: [is_elementary: 1, is_fitting: 2]
  import Logex.FbType, only: [is_resetless: 1]

  @comparisons [:eq, :ne, :lt, :gt, :le, :ge]

  # M3-3: the arithmetic of two sources whose result is wrapped into its destination's type
  # (decision 146; a dint until M5-4), the two that divide, whose divisor may be 0
  # (decision 78), and the two of one source.
  @sums [:add, :sub, :mul]
  @divisions [:div, :mod]
  @signs [:neg, :abs]

  # M5-8: the bitwise instructions of two sources (decision 155), and the shifts and
  # rotates, whose second operand is a count (decision 165).
  @bitwise [:and, :or, :xor]
  @shifts [:shl, :shr, :rol, :ror]

  # The dint's limits, from the one table of types (M5-1): a counter of no tag's.
  @dint Declarations.range(:dint)

  # M5-3 (decision 148): each integer conversion's symbol, `:dint_to_int`, to the type it
  # writes, every ordered pair of two integer types of the one table.
  @integers Declarations.integers()

  @conversions for from <- Declarations.integers(),
                   to <- Declarations.integers(),
                   word = Declarations.conversion(from, to),
                   into: %{},
                   do: {String.to_atom(word), to}

  # M5-8 (decisions 148 and 155): each conversion with a bit string at either end, to its
  # `from` type's width and its `to` type, a binary transfer (Ed 3 Tables 24 and 25).
  @bit_strings Declarations.bit_strings()
  # Decision 214: the types a bitwise instruction's source computes in, its own.
  @bitwise_types [:bool | @integers ++ @bit_strings]

  @transfers for from <- Declarations.convertible(),
                 to <- Declarations.convertible(),
                 from in @bit_strings or to in @bit_strings,
                 word = Declarations.conversion(from, to),
                 into: %{},
                 do: {String.to_atom(word), {Declarations.width(from), to}}

  # M5-10 (decisions 148, 150, 161 and 162): the reals, the 34 real conversions, each
  # symbol to the type it writes, and the 16 truncations, each to its integer type.
  @reals Declarations.reals()

  @real_conversions for from <- @integers ++ @reals,
                        to <- @integers ++ @reals,
                        from in @reals or to in @reals,
                        word = Declarations.conversion(from, to),
                        into: %{},
                        do: {String.to_atom(word), to}

  @truncations for from <- @reals,
                   to <- @integers,
                   into: %{},
                   do: {String.to_atom("#{from}_trunc_#{to}"), to}

  # The resource (M2-1): the configuration it runs; `now`, its clock; `globals`, one value
  # for each global, the input points' among them; `instances`, each program instance's
  # state by name; `tasks`, each task's next due time and overlap count by name; and
  # `wiring`, what `start/1` derives from the configuration once, never state of its own.
  # A task with a single holds its trigger's last sample there too (M2-6). OE-2:
  # `generation`, the count of the configuration edits' steps taken on it, and `aside`,
  # the state of each instance an edit's switch has set aside, by name, never scanned.
  @enforce_keys [
    :config,
    :now,
    :globals,
    :instances,
    :tasks,
    :wiring,
    :generation,
    :aside,
    :restarts
  ]
  defstruct [:config, :now, :globals, :instances, :tasks, :wiring, :generation, :aside, :restarts]

  # Decision 515 (c), RV-24: the host contract's types, each the value a host hands in or
  # gets back as the docs give it. A spec names what the host hands in; anything else is
  # the host's mistake, raised as its pinned `ArgumentError`.

  @typedoc """
  The resource (M2-1), a configuration running: opaque, plain data a host holds and hands
  back, which this module alone reads and writes (decision 514).
  """
  @opaque t :: %__MODULE__{}

  @typedoc """
  A value as a host sets and reads one: a bool `0` or `1` and every integer type an
  integer, a real a float, and an array a list, a list of lists for more dimensions
  (M5-11).
  """
  @type value :: integer | float | [value]

  @typedoc """
  Values by name: a lone instance's var_inputs or var_outputs, a resource's input or
  output points, an element by its name, `"steps[3]"`.
  """
  @type values :: %{optional(String.t()) => value}

  @typedoc "A restart's kind (M6-2)."
  @type mode :: :cold | :warm

  @typedoc """
  What a cycle reports, in the order it happened (the moduledoc): a task's run of an
  instance, a task's missed periods, and a fault a scan met. An open set: a host tolerates
  a kind it does not know.
  """
  @type event ::
          {:ran, task :: String.t() | :none, instance :: String.t(), now :: non_neg_integer}
          | {:overlap, task :: String.t(), missed :: pos_integer}
          | {:fault, task :: String.t() | :none, instance :: String.t(), Logex.Fault.t()}

  @typedoc "A stored value's type: an elementary type's atom, or an array of one."
  @type stored_type ::
          Logex.Declarations.elementary()
          | {:array, Logex.Declarations.elementary(), [pos_integer]}

  @typedoc """
  A lone instance's retained image (M6-4, `retained/2`), which `instance/2` takes: each
  retained leaf by its path to its type and value, and each instance on the way to one to
  its kind.
  """
  @type lone_image :: %{
          program: String.t() | nil,
          kinds: %{optional(String.t()) => String.t() | {:array, String.t(), [pos_integer]}},
          values: %{optional(String.t()) => {stored_type, value}}
        }

  @typedoc """
  A resource's retained image (M6-4, `retained/1`), which `start/2` takes: each retained
  global, each instance's lone image, and each retained trigger's last sample.
  """
  @type image :: %{
          configuration: String.t(),
          globals: %{optional(String.t()) => {stored_type, value}},
          instances: %{optional(String.t()) => lone_image},
          triggers: %{optional(String.t()) => 0 | 1}
        }

  @typedoc """
  Each value of an image a start did not keep, once, by its path, with its reason
  (`start/2`).
  """
  @type dropped :: [{String.t(), reason}]

  @typedoc """
  Why a start dropped a stored value (`start/2`): an instance, global, tag or member the
  configuration or program does not declare; a qualifier gone; a value that does not fit
  its type; a type or kind changed; an array's sizes changed; or a timer's or counter's
  stored preset the program's replaced (decisions 308 and 378).
  """
  @type reason ::
          :undeclared
          | :unretained
          | :misfit
          | {:retyped, stored :: term, now :: term}
          | {:resized, from :: [pos_integer], to :: [pos_integer]}
          | {:preset, stored :: integer, now :: integer}

  @typedoc false
  @type fields :: %{
          config: Configuration.t(),
          now: non_neg_integer,
          globals: %{optional(String.t()) => term},
          instances: %{optional(String.t()) => Instance.t()},
          tasks: %{optional(String.t()) => map},
          generation: non_neg_integer,
          aside: %{optional(String.t()) => Instance.t()},
          restarts: non_neg_integer
        }

  @typedoc false
  @type step ::
          {:timed, task :: String.t(), tuple}
          | {:untimed, task :: String.t() | :none, instances :: [String.t()]}

  # M2-5: the key under which a scan records which instances' bodies ran.
  @ran :ran

  # M3-3: the key under which a routine records the minor faults its scan met (decision
  # 99), an atom too, so no tag or member name can be it.
  @faults :faults
  # M5-9: what a read or write of a bit whose number is out of range throws, to its
  # instruction's element (element/3), never past it, with the fault's kind and what it
  # read; since M5-12 so does an element whose subscript is (decision 153).
  @out_of_range {__MODULE__, :out_of_range}

  # M3-5: the key under which an energised `jmp` records its label until its rung is done
  # (decision 104), an atom too; and the mark a skipped rung's edge memory gets in the record
  # under `@ran`, which keeps it on the block list (decision 106).
  @jump :jump
  @skipped :skipped

  # RV-6 (decision 352): the key under which a routine holds the elements it has written of
  # its large arrays, by array and then by index, a list of subscripts' values, until it is
  # done (opened/3, closed/1), an atom too; and the size at most of an array whose element
  # a write puts straight into its tuples, every larger one opened. A put into a tuple
  # copies it, so a routine that wrote each of n elements of an array copied the array n
  # times, quadratic in wall time though linear in reductions, which count a tuple's copy
  # as about one: `ton[16000]` scanned element by element in 1.8 s against 54 ms for as
  # many scalar timers (a2-compiler1-6, b4-edit-5). Opened, each write is a map's, and the
  # routine's end builds each array it wrote again once, in one pass over each tuple a
  # write reaches (Logex.Array.put_all/2). An array of 256 elements or fewer is put into as
  # before, so a program of small arrays scans as it did.
  @open :open
  @small 256

  # Decision 613: the longest text a refusal quotes whole, `Logex.Lexer.quoted_text/1`'s.
  @longest_text Logex.Lexer.longest_text()

  # The keys a routine's env holds its records under while it runs, which the routine that
  # ran it takes out when it is done, so that no state holds one between scans: an env a
  # host hands in holding one is refused (state!/2), and a block instance's map holding one
  # has it dropped before its body runs (members_of/1). A key the runtime adds joins them,
  # and the guard of state!/2's refusal, which names each, since a guard reads no list.
  @own_keys [@faults, @jump, @ran, @open]

  # RV-6 (decision 352): an array a write may put into straight, one of @small elements or
  # fewer at every depth: a tuple of scalars or of instances' maps, of tuples of them, or
  # of tuples of those, at most three dimensions (Logex.Array). A guard that raises is
  # false, so a value of no array's shape takes the opened path, which reads it as a write
  # into it always did. An element a tag subscripts carries its array's sizes, read by
  # is_small_dims/1, and a literal element of one dimension its array's own, `:erlang.size/1`
  # of its tuple, each a guard the clause's head reads at no cost.
  defguardp is_small(array)
            when is_tuple(array) and tuple_size(array) <= @small and
                   (not is_tuple(elem(array, 0)) or
                      (is_tuple(elem(array, 0)) and not is_tuple(elem(elem(array, 0), 0)) and
                         tuple_size(array) * tuple_size(elem(array, 0)) <= @small) or
                      (is_tuple(elem(array, 0)) and is_tuple(elem(elem(array, 0), 0)) and
                         tuple_size(array) * tuple_size(elem(array, 0)) *
                           tuple_size(elem(elem(array, 0), 0)) <= @small))

  defguardp is_small_dims(dims)
            when (length(dims) == 1 and hd(dims) <= @small) or
                   (length(dims) == 2 and hd(dims) * hd(tl(dims)) <= @small) or
                   (length(dims) == 3 and hd(dims) * hd(tl(dims)) * hd(tl(tl(dims))) <= @small)

  # A state or a scan with every key of its struct and no other (a5-data-model-7).
  defguardp is_whole_instance(state)
            when map_size(state) == 8 and is_map_key(state, :type) and is_map_key(state, :env) and
                   is_map_key(state, :now) and is_map_key(state, :first) and
                   is_map_key(state, :ons_blocked) and is_map_key(state, :switched) and
                   is_map_key(state, :faults)

  defguardp is_whole_scan(scan)
            when map_size(scan) == 8 and is_map_key(scan, :now) and is_map_key(scan, :first) and
                   is_map_key(scan, :ons_blocked) and is_map_key(scan, :tags) and
                   is_map_key(scan, :blocks) and is_map_key(scan, :units) and
                   is_map_key(scan, :reals)

  # M3-5: the instructions whose edge memory a skipped rung must mark to keep it blocked:
  # the one-shots, whose storage bits are leaves of the routine's own tree (Logex.Walk.
  # one_shots/0), and a counter's two sides, a `ctu`'s `cu` and a `ctd`'s `cd` (counted/4),
  # since a ctud's other side may run. A `tp`'s `en` needs no mark: one `tp` runs its
  # instance, so a skipped one leaves its instance out of the record, and kept/4 keeps all
  # its instance holds.
  @one_shots Walk.one_shots()
  @memories %{ctu: "cu", ctd: "cd"}

  @doc "A new instance of `program`: every tag at its initial value, before its first scan."
  @spec instance(Program.t()) :: Instance.t()
  def instance(program) do
    checked!(program)
    fresh(program)
  end

  @doc """
  A new instance of `program` started from a retained image, `{state, dropped}` (M6-4,
  `docs/organisation.md` §4.13, decisions 273, 277 and 282): the instance `instance/1`
  makes, each value of `image` laid over it where the program declares its path retained,
  of exactly the stored type, an array of the stored sizes, under instances of the stored
  kinds, and the value fits it as a state's does (decisions 171 to 188), a user block's
  instance matched member by member and an array of instances element by element; and
  `dropped`, every other value of the image, by its path, once, in path order, with its
  reason (see `start/2`). A path the program retains that the image does not hold starts
  by `Logex.Program.initial_env/1`, and a value whose initial value changed keeps the
  stored one, but a timer's or counter's preset, `.pre` or `.pv`, is the program's, the
  number on the instruction that runs it, a stored one that differs reported
  `{:preset, stored, now}` (decision 308); since decision 378 a preset no instruction of
  the program gives, a retained `ton t` the program declares and runs no `ton` on, is
  kept from the image as any member is, as a warm restart keeps it, and reported as
  nothing. A retained timer's `last` is never in an image,
  so each starts at the instance's `now`, 0, and the first scan is marked first, so no
  edge fires on it (decisions 273 and 274); and each retained `tof` the image holds held
  on and not timing is put at rest by the start itself, as `restart/3` puts it (decision
  385).

  `image` is what `retained/2` gives, `%{program: name, kinds: kinds, values: values}`. An
  element is named by its subscripts' values, a subscript with leading zeros, `tl[01]`,
  by its value, `tl[1]` (decision 312). An image that is not one, a path no logic could
  name, a subscript that is no digits, two paths that name one, an element of an array,
  an entry under an instance whose kind it does not hold, a timer's `last`, or an image
  of another program, is the host's mistake: one `ArgumentError`, a line each.
  """
  @spec instance(Program.t(), lone_image) :: {Instance.t(), dropped}
  def instance(program, image) do
    checked!(program)
    Image.lone!(image, program)
    %Instance{env: env} = state = fresh(program)
    {env, dropped, held_on} = Image.matched(program, env, image, "")
    {%{state | env: rested(held_on, program, env)}, dropped}
  end

  # Decision 385 (the maintainer, 2026-11-01): a start from an image puts each retained
  # `tof` held on and not timing at rest itself, as a warm restart does, by the warm
  # restart's own walk of the retained paths over the env the image laid, so that the rule
  # is one (`rebased_built_in/3`); each retained timer's `last` is the start's `now`, 0, as
  # the fresh instance had it. It walks only an instance where the image kept a `tof` held
  # on, `held_on` (`Logex.Image.matched/4`), so that a start of one that holds none pays
  # one clause.
  defp rested(false, _program, env), do: env

  # The guard tells the compiler the env is a map, as the warm restart's cold env is, so
  # that the walk's own writes cost what they did before it had a second caller.
  defp rested(true, %Program{retained: retained} = program, env) when is_map(env),
    do: warm(retained, env, env, {Program.typed_tags(program), 0})

  @doc """
  A lone instance's retained image (M6-4, decision 282): `%{program: name, kinds: kinds,
  values: values}`, every value the program retains by its path inside the instance, as
  logic names it, plain data that `instance/2` takes. `values` maps each retained leaf to
  `{type, value}`, `"boxes.cv"` to `{:dint, 41}`, its type an elementary type's atom or an
  array of one, `{:array, :int, [8]}`, its value as a state holds it, an array as a host
  gives one, a list, a list of lists for more dimensions; `kinds` maps each instance on
  the way to a leaf to its kind, `"boxes"` to `"ctu"`, a user block's by its name and an
  array of instances `{:array, "ton", [4]}`, its elements' members named by their
  subscripts' values, `"lane_t[2].acc"`. A timer's `last` is never in it (decision 273).
  A program that retains nothing gives empty maps. Its cost is the retained values' and
  the program's retained paths', besides the state's check. A retained path the state
  lacks, which a plain swap gives, is not in it, so `instance/2` starts it at its initial
  value, as a warm restart does; nor, since decision 690, is a timer or a counter that
  lacks a member, nor, since decision 699, another timer that holds an `rto`'s `r`.
  """
  @spec retained(Program.t(), Instance.t()) :: lone_image
  def retained(program, state) do
    program!(program)
    %Instance{env: env} = state!(state, program, :restarted)
    Image.of(program, env)
  end

  # Decision 190: a new instance of a program already checked where it was handed in, a
  # configuration's by `Logex.Configuration.check/1`, so that `start/1` and a
  # configuration edit's switch check each program once, not once an instance. Internal.
  @doc false
  @spec fresh(Program.t()) :: Instance.t()
  def fresh(program),
    do: %Instance{type: program.name, env: Program.initial_env(program), now: 0, first: true}

  @doc """
  One scan of one instance, at `scan.now`: `inputs` are copied in, the rungs run in order,
  a `jmp` whose rung is true skipping those after it up to the one its label heads (M3-5),
  and `{outputs, state}` comes back, the outputs being every `var_output`.
  """
  @spec call(Program.t(), Instance.t(), values, Scan.t()) :: {values, Instance.t()}
  def call(program, state, inputs, scan) do
    program!(program)
    state = state!(state, program, :needed)
    scan = scan!(scan, state)
    state |> merge!(program, inputs) |> run(program, scan)
  end

  @doc """
  Sets inputs in an instance's input image, checked as `call/4` checks them, for the next
  `scan/2` or `scan/3`.
  """
  @spec put_inputs(Program.t(), Instance.t(), values) :: Instance.t()
  def put_inputs(program, state, inputs) do
    program!(program)
    state!(state, program, :needed) |> merge!(program, inputs)
  end

  @doc """
  One scan of the implicit configuration: `elapsed_ms` after the last one (none for
  `scan/2`), with the inputs `put_inputs/3` set.
  """
  @spec scan(Program.t(), Instance.t()) :: {values, Instance.t()}
  @spec scan(Program.t(), Instance.t(), non_neg_integer) :: {values, Instance.t()}
  def scan(program, state, elapsed_ms \\ 0) do
    program!(program)
    %Instance{now: now, first: first} = state = state!(state, program, :needed)
    call(program, state, %{}, %Scan{now: now + elapsed!(elapsed_ms), first: first})
  end

  @doc """
  Starts an instance again: every tag back at its initial value except the `var_input`s,
  which keep their values, the next scan marked first, no one-shot blocked, and the clock
  kept, since time never goes backwards. A state that lacks a timer or a counter, or a
  member of one, which `call/4`, `put_inputs/3`, the scans and `Logex.Edit`'s steps refuse
  (decisions 654 and 690), is taken (decision 689), and the timer or counter is a new one,
  a retained one's too, as is a timer that holds an `rto`'s `r` (decision 699). A state whose `var_input` does not fit its type is
  refused first, as at every entry point that takes a state (decision 171), so each one
  kept fits; a `var_input` the state lacks, which a plain swap leaves, starts at its
  initial value (the review after Milestone 6 found the doc's "whose values fit" a rule no
  state handed in could meet otherwise). `switched` is kept too: a restart is not a
  scan, so it shows the host nothing.

  The `var_input`s are the host's input image, not the program's state: IEC leaves inputs
  "initialized in an implementation-dependent manner" (Ed 2 §2.4.2 rule 4), and keeping
  them is what makes `scan/2` agree with a configuration, whose copy-in refreshes them
  every scan.

  Since M6-2 (`docs/organisation.md` §4.13, decisions 266, 269, 271, 273 and 274) `:warm`
  keeps, besides, every path the program retains (`Logex.Program`'s `retained`, decision
  270), a tag or a member as it was and an instance whole, the hidden members of a
  built-in among it, a counter's edge memory and a `tp`'s `.en`, and puts back every other
  by `Logex.Program.initial_env/1`, so a program that marks nothing restarts warm exactly
  as cold, as before (decision 266): the rule beside `initial_env/1`, a retained path
  keeping its value, which a state handed in fits. Each retained timer's `last` is set to
  the instance's `now`, so the time before the restart since the timer last ran is not
  counted (decision 273), a frozen block's timer among them. Since decision 385 each
  retained `tof`, a `tof_ltime` among them, held on and not timing, `.en` 1 and `.tt` 0,
  is put at rest by the restart itself, `.dn`, `.tt` and `.en` 0 and `.acc` kept, wherever
  it sits, a block's member at any depth and an element of an array of them, so its first
  run with its rung false, on the first scan or on a later one where a jump skipped its
  rung or its block's `cal` was false, reads no falling edge and runs no off-delay; one in
  its delay, `.tt` 1, resumes it. The next scan is marked
  first, warm or cold, so no edge fires on it, a retained counter's among them (decision
  274), and no one-shot is blocked; there is no prescan (decision 279).

  A retained path the state lacks, a timer or a counter that lacks a member (decision
  690), or a timer that holds an `rto`'s `r` (decision 699), where a plain swap hands a state to a program that
  declares a tag, a timer that has not run, or a block's member the state never held, at
  any depth, in every element of an array of instances among it, keeps nothing: it starts
  at its initial value, as a cold restart starts it and as `instance/2` starts a path its
  image lacks, and the state is then one every entry point takes.
  """
  @spec restart(Program.t(), Instance.t(), mode) :: Instance.t()
  def restart(program, state, mode) do
    program!(program)
    %Instance{env: env, now: now} = state = state!(state, program, :restarted)
    mode!(mode)

    %{
      state
      | env: restarted(mode, program, env, now),
        first: true,
        ons_blocked: []
    }
  end

  defp restarted(:warm, %Program{retained: nil} = program, env, _now), do: cold(program, env)

  defp restarted(:warm, %Program{retained: retained} = program, env, now),
    do: warm(retained, cold(program, env), env, {Program.typed_tags(program), now})

  defp restarted(_cold, program, env, _now), do: cold(program, env)

  defp cold(program, env), do: Map.merge(Program.initial_env(program), inputs(program, env))

  # M6-2: each retained path's value taken from the state into the cold env, its timers'
  # `last` set to `now`. A path is its tag's name, then a member's at each instance, a
  # `[*]` reaching each element of an array of instances (Logex.Program.retained/2). A
  # program `instance/1` checked and the host then edited by hand is trusted, as decision
  # 194 has it, and a warm restart that reaches retained paths its tags do not give raises
  # a pinned ArgumentError there (M6-2's review).
  #
  # The review after Milestone 6 (c4-api-fuzz-1): a state a plain swap hands to a program
  # that declares a retained path the state lacks, a tag, a timer that has not run, a
  # member a block's new version adds, at any depth, an element's among them, keeps
  # nothing there: the path starts at its initial value, the cold env's, as `instance/2`
  # starts a path its image lacks, where until then it was taken as nil or raised.
  defp warm([path | paths], started, env, {tags, now} = at) when is_binary(path) do
    [name | members] = String.split(path, ".")
    {name, each} = each(name)
    kept = {Map.fetch(env, name), Map.get(started, name)}
    put = warm_tag(Map.fetch(tags, name), {each, members}, kept, {now, path})
    warm(paths, Map.put(started, name, put), env, at)
  end

  defp warm([], started, _env, _at), do: started

  defp warm([path | _paths], _started, _env, _at),
    do:
      raise(
        ArgumentError,
        "a warm restart keeps the retained path #{Logex.Lexer.inspected(path)}, which is no path: " <>
          by_hand()
      )

  defp warm(paths, _started, _env, _at),
    do:
      raise(
        ArgumentError,
        "a warm restart reads retained paths that are no list of paths, got: " <>
          "#{Logex.Lexer.inspected(paths)}: #{by_hand()}"
      )

  defp warm_tag({:ok, %Tag{type: type}}, path, kept, at), do: warm_kept(path, type, kept, at)
  defp warm_tag(:error, _path, _kept, {_now, path}), do: unretainable(path)

  # `gates[*]`: every element of an array of instances, the rest of the path in each.
  defp each(name), do: each_of(String.split(name, "[*]"), name)

  defp each_of([name, ""], _whole), do: {name, true}
  defp each_of(_parts, name), do: {name, false}

  defp warm_kept({false, []}, type, {{:ok, value}, started}, {now, _path}),
    do: rebased(type, value, started, now)

  defp warm_kept({true, members}, {:array, type, dims}, {{:ok, values}, started}, at),
    do:
      zipped(
        length(dims),
        values,
        started,
        &warm_kept({false, members}, type, {{:ok, &1}, &2}, at)
      )

  defp warm_kept({false, [member | rest]}, %FbType{} = type, {{:ok, _value}, _started} = kept, at) do
    {name, each} = each(member)
    warm_member(Enum.find(type.members, &(&1.name == name)), {type, {each, rest}}, kept, at)
  end

  defp warm_kept(members, type, {:error, started}, {_now, path}),
    do: lacked(retainable?(members, type), started, path)

  defp warm_kept(_members, _type, _kept, {_now, path}), do: unretainable(path)

  defp warm_member(%Member{name: name} = found, {type, rest}, {{:ok, value}, started}, at),
    do:
      Map.put(
        started,
        name,
        warm_kept(
          rest,
          FbType.type_of(type, found),
          {Map.fetch(value, name), Map.fetch!(started, name)},
          at
        )
      )

  defp warm_member(nil, _type, _kept, {_now, path}), do: unretainable(path)

  # A retained path the state lacks starts at its cold value, where the program's tags give
  # it; one they do not give is a hand edit's, refused as before.
  defp lacked(true, started, _path), do: started
  defp lacked(false, _started, path), do: unretainable(path)

  defp retainable?({false, []}, _type), do: true

  defp retainable?({true, members}, {:array, %FbType{} = type, _dims}),
    do: retainable?({false, members}, type)

  defp retainable?({false, [member | rest]}, %FbType{} = type) do
    {name, each} = each(member)
    member_retainable?(Enum.find(type.members, &(&1.name == name)), {each, rest}, type)
  end

  defp retainable?(_members, _type), do: false

  defp member_retainable?(nil, _rest, _type), do: false
  defp member_retainable?(found, rest, type), do: retainable?(rest, FbType.type_of(type, found))

  defp unretainable(path),
    do:
      raise(
        ArgumentError,
        "a warm restart keeps the retained path #{quoted(path)}, which the program's tags do not " <>
          "give: #{by_hand()}"
      )

  # Two arrays of one shape, element by element, a tuple of tuples for more dimensions.
  defp zipped(1, values, started, fun),
    do:
      values
      |> Tuple.to_list()
      |> Enum.zip_with(Tuple.to_list(started), fun)
      |> List.to_tuple()

  defp zipped(depth, values, started, fun),
    do:
      values
      |> Tuple.to_list()
      |> Enum.zip_with(Tuple.to_list(started), &zipped(depth - 1, &1, &2, fun))
      |> List.to_tuple()

  # Decision 273: a retained timer's `last` is the instance's `now`, at any depth. A member
  # the state lacks, one a block's new version adds that a plain swap's state never held,
  # starts at its cold value, `started`'s, as the review after Milestone 6 found
  # (c4-api-fuzz-1), where `Map.update!/3` raised.
  # Decision 690 (RV-36): one that lacks a member, which only a plain swap or a host's own
  # state gives, keeps nothing and starts at its cold value, where the rest of the state
  # kept it and every entry point then refused it.
  defp rebased(%FbType{body: nil, members: members} = type, value, started, now),
    do: rebased_whole(holds_all?(type, members, value), type, value, started, now)

  defp rebased(%FbType{} = type, value, started, now),
    do:
      Enum.reduce(type.members, value, fn member, value ->
        rebased_member(Map.fetch(value, member.name), {type, member}, {value, started}, now)
      end)

  defp rebased({:array, %FbType{} = type, dims}, values, started, now),
    do: zipped(length(dims), values, started, &rebased(type, &1, &2, now))

  defp rebased(_elementary, value, _started, _now), do: value

  defp rebased_whole(true, type, value, _started, now),
    do: rebased_built_in(FbType.rules(type), value, now)

  defp rebased_whole(false, _type, _value, started, _now), do: started

  defp holds_all?(type, members, value),
    do: Enum.all?(members, &is_map_key(value, &1.name)) and not FbType.rtos?(type, value)

  defp rebased_member({:ok, kept}, {type, member}, {value, started}, now),
    do:
      Map.put(
        value,
        member.name,
        rebased(FbType.type_of(type, member), kept, Map.fetch!(started, member.name), now)
      )

  defp rebased_member(:error, {_type, member}, {value, started}, _now),
    do: Map.put(value, member.name, Map.fetch!(started, member.name))

  # Decision 385 (the maintainer, 2026-11-01): a `tof`, a `tof_ltime` among them, held on
  # and not timing, `.en` 1 and `.tt` 0, is put at rest by the restart or the start itself,
  # `.dn`, `.tt` and `.en` 0 and `.acc` kept, as its de-energised run at rest leaves it, so
  # that no first run, whenever it comes, reads a falling edge from an `.en` the outage
  # kept; one in its delay, `.tt` 1, is rebased and resumes it (decision 273).
  defp rebased_built_in(%{family: "tof"}, %{"en" => 1, "tt" => 0} = value, now),
    do: Map.merge(value, %{"dn" => 0, "tt" => 0, "en" => 0, "last" => now})

  defp rebased_built_in(%{kind: :timer}, value, now), do: Map.put(value, "last", now)
  defp rebased_built_in(_counter, value, _now), do: value

  @doc """
  A resource running `config`, at time 0 before its first cycle: every global at its
  initial value, 0 where it has none; every program instance as `instance/1` makes it;
  every task with an interval due at once, every trigger's last sample 0, and no overlap
  counted. `config` is checked again
  (`Logex.Configuration.check/1`), and one with a problem raises `ArgumentError` listing
  every one.
  """
  @spec start(Configuration.t()) :: t
  def start(%Configuration{} = config) do
    configured!(Configuration.check(config))
    wiring = wiring(config)

    %__MODULE__{
      config: config,
      now: 0,
      globals: Map.new(config.globals, &{&1.name, started(&1)}),
      instances:
        Map.new(config.instances, fn %{name: name, type: type} ->
          {name, detached(fresh(Map.fetch!(config.programs, type)), wiring, name)}
        end),
      tasks: Map.new(config.tasks, &{&1.name, task_state(&1, 0)}),
      wiring: wiring,
      generation: 0,
      aside: %{},
      restarts: 0
    }
  end

  def start(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Configuration{} from Logex.Configuration.new!/1, got: #{Logex.Lexer.inspected(other)}"
      )

  @doc """
  A resource running `config` started from a retained image, `{runtime, dropped}` (M6-4,
  `docs/organisation.md` §4.13, decisions 273, 277, 282 and 305): the resource `start/1`
  makes, each retained global and each value an instance's program retains laid over it
  by decision 277's matching, and the rest dropped and reported. A stored value is kept
  only where the configuration has an instance of its name running the same program type,
  whose program declares the path retained, of exactly the stored type (a widened type, an
  array resized and an instance of another kind among what is not), under instances of the
  stored kinds, and the value fits it as a state's does (decisions 171 to 188); a global
  only where the configuration declares a global of its name, retained, of exactly its
  type, the value fitting, an integer stored for a real taken at its nearest real, as a
  host's input is (decision 311). A user block's instance is matched member by member, a
  member its new version adds starting at its initial value, and an array of instances
  element by element where its sizes are unchanged; a value whose initial value changed
  keeps the stored one, as decision 44 keeps a running one, but a timer's or counter's
  preset follows the program where an instruction of it gives one (decision 308), and one
  no instruction gives is kept as any member is, unreported (decision 378); and a path
  newly retained starts at its
  initial value, unreported. Each retained timer starts with `last` at the start's `now`,
  0, so the outage is not counted (decision 273), and each retained `tof` held on and not
  timing is put at rest by the start itself, as `restart/3` puts it (decision 385); every
  scan's first is marked first (decision 274); and a task's `single` that the image put back starts its trigger's last
  sample at the sample the image holds for it, the task's own by its name where it holds
  one beside a different one of its trigger, as `retained/1` keeps a task's own (since
  the review of RV-10, decision 425), and otherwise its trigger's, as a warm `restart/2`
  keeps it (decisions 305, 313 and 350), so a trigger sampled at 1 fires on no rising
  edge and a rise logic wrote after the sample fires once, every other at 0 as `start/1`
  has it; one the image holds no sample of its trigger for, which a host's own image or
  a single changed leaves, at the value put back, so nothing fires (decision 319). So a resource started from another's image cycles as that one does
  after a warm `restart/2`, given the same inputs, where the program writes no preset.

  `dropped` lists each value not kept once, in path order, `{path, reason}`, a path
  whole where everything under it went: `{"m1", :undeclared}` for an instance the
  configuration does not declare and `{"m1", {:retyped, "motor", "pump"}}` for one that
  runs another program type; `:undeclared` for a global, tag or member it does not
  declare; `{:retyped, stored, now}` for a type or kind changed, `{:resized, from, to}`
  for an array's or an array of instances' sizes; `:unretained` where the qualifier went;
  `:misfit` for a value of the right type that does not fit it; and `{:preset, stored,
  now}` for a timer's or counter's stored preset the program's replaced, the number on
  the instruction that runs it (decisions 308 and 378); and since decision 389 `{name,
  :undeclared}` for a stored trigger sample the start lays on no task: a task's own
  (decision 350), which a store written at a cut round keeps, of a task `config` declares
  with no single or not at all, a global of that name among them, or, since the review of
  RV-10, whose single's sample the image does not hold apart from it, so that it is of
  another trigger; and a global's sample whose global the start keeps and no task of
  `config` takes, every task on it taken out (decision 425).
  Every entry is a stored value the start did not keep, so the list keeps its name. A
  member every element of an array of instances drops for one reason is one entry,
  `"m1.gates[*].j"`, decision 259's path form, at any depth, `hs[*].ws[*].x`; elements
  that differ are each their own (decision 310).

  `image` is what `retained/1` gives, `%{configuration: name, globals: globals,
  instances: instances, triggers: triggers}`, each instance's a lone image (`retained/2`).
  One that is not, or whose parts are not, a sample that is no bool's value among them,
  or one of another configuration, which a line naming both tells, is the host's mistake:
  one `ArgumentError`, a line each, after `config`'s own check. A sample by a name
  `globals` does not hold is a task's (decision 350), since the image keeps a global's
  sample only with its global, whatever `config` declares by that name, and is dropped
  where no task of `config` takes it (decision 389), where until the review of RV-10 one
  by the name of a global `config` declares was refused.
  The matching forgives a changed program, never a broken image.
  """
  @spec start(Configuration.t(), image) :: {t, dropped}
  def start(config, image) do
    %__MODULE__{} = runtime = start(config)
    Image.resource!(image, config)

    {globals, dropped_globals, kept} =
      Image.matched_globals(config.globals, runtime.globals, image.globals)

    {instances, dropped_instances} =
      image.instances
      |> Enum.sort()
      |> Enum.reduce({runtime.instances, []}, &restored(&1, {config, runtime.wiring.types}, &2))

    tasks =
      Map.new(
        config.tasks,
        &{&1.name,
         put_back(Map.fetch!(runtime.tasks, &1.name), &1, {kept, globals, image.triggers})}
      )

    {%{runtime | globals: globals, instances: instances, tasks: tasks},
     Image.ordered(
       dropped_globals ++ dropped_instances ++ Image.dropped_triggers(image, config, kept)
     )}
  end

  # Each image instance's type by its name in the wiring, a map, where until the review
  # after Milestone 6 (b2-resource-5) a search of the configuration's instances made a
  # start quadratic in them.
  defp restored({name, image}, {config, types}, {instances, dropped}),
    do: restored_as(Map.get(types, name), {name, image}, config, {instances, dropped})

  defp restored_as(nil, {name, _image}, _config, {instances, dropped}),
    do: {instances, [{name, :undeclared} | dropped]}

  defp restored_as(type, {name, %{program: program}}, _config, {instances, dropped})
       when type != program,
       do: {instances, [{name, {:retyped, program, type}} | dropped]}

  defp restored_as(type, {name, image}, config, {instances, dropped}) do
    %Instance{env: env} = state = Map.fetch!(instances, name)
    program = Map.fetch!(config.programs, type)
    {env, more, held_on} = Image.matched(program, env, image, name <> ".")

    {Map.put(instances, name, %{state | env: rested(held_on, program, env)}),
     Enum.reverse(more, dropped)}
  end

  # Decision 313's rule at a start from an image (the maintainer, 2026-10-30, restating
  # decision 305): a `single` the image put back starts its trigger's last sample at the
  # sample the image holds for it, so that a rise logic made after that sample fires once
  # in the first cycle and one already seen does not; one the image holds no sample for,
  # which only a host's own image lacks, at the value put back, so nothing fires
  # (decision 319, confirmed by the maintainer, 2026-10-30). Since RV-3's review a task the
  # image holds a sample of by its own name, which a round cut short before its step
  # leaves (decision 350), starts at that one, and since the review of RV-10 only where the
  # image holds its single's sample apart from it, as a task's own of that trigger always
  # has beside it (`Logex.Image.laid_sample/3`, decision 425).
  defp put_back(
         %{last: _} = state,
         %Configuration.Task{single: single, name: name},
         {kept, globals, triggers}
       ),
       do:
         kept_sample(single in kept, state, Image.laid_sample(triggers, {name, single}, globals))

  defp put_back(state, _task, _kept), do: state

  @doc """
  A resource's retained image (M6-4, decision 282), plain data that `start/2` takes:
  `%{configuration: name, globals: globals, instances: instances}`, `globals` each global
  the configuration declares `retain` by name to `{type, value}`, an array's value a list,
  and `instances` each instance the resource runs whose program retains anything, by
  name, to its lone image (`retained/2`), its program type and each retained value by
  its path inside the instance; and since decision 313 `triggers`, each retained global
  that is a task's `single` by name to the last sample the resource took of it, 0 or 1,
  the first such task's in declaration order, and since RV-3's review each task whose
  last sample is not that one, by the task's name, which only a round a trip cut short
  between two tasks on one trigger leaves (decision 350), so that a start lays each back
  as a warm `restart/2` keeps it. An instance an edit set
  aside is not in it, and during an edit the program running is the one read (decision
  278). A timer's `last` is never in it (decision 273). Its cost is the retained values' and the paths', with one step for
  each global and instance declared, whatever else the resource holds.
  """
  @spec retained(t) :: image
  def retained(runtime), do: retained_image(retained_values(runtime))

  # Decision 488 (RV-18): what the runner's period hands its writer, the resource's retained
  # values picked out of it and nothing else, so that the hand-off, a copy into the
  # writer's process, costs what is retained, not the plant's size: each retained global's
  # type and value, each instance whose program retains anything with the tags its
  # retained paths start from, the program types those instances run as the walk of a
  # retained path reads them, their code left out (`Logex.Image.schema/1`), and the
  # triggers' samples; with one step for each global and instance declared. Where the
  # runner sent the whole resource, every program's code and every instance's state, 36 ms
  # of its own work a period for a program of 65,536 rungs that retains one bool, 91 ms
  # for ten instances of it (RV-6's review). retained_image/1 makes the image retained/1
  # gives from it, in the writer, within the write limit (decision 455).
  @doc false
  @spec retained_values(t) :: %{
          configuration: String.t(),
          globals: map,
          programs: map,
          instances: map,
          triggers: %{optional(String.t()) => 0 | 1}
        }
  def retained_values(runtime) do
    %__MODULE__{config: config, globals: globals, instances: instances} = runtime!(runtime)

    picked =
      for {name, %Instance{type: type, env: env}} <- instances,
          %Program{retained: [_ | _] = paths} <- [Map.fetch!(config.programs, type)],
          into: %{},
          do: {name, {type, Map.take(env, Image.heads(paths))}}

    %{
      configuration: config.name,
      globals: Image.retained_globals(config.globals, globals),
      programs:
        for(
          {_name, {type, _env}} <- picked,
          into: %{},
          do: {type, Image.schema(Map.fetch!(config.programs, type))}
        ),
      instances: picked,
      triggers: triggers(config, runtime.tasks)
    }
  end

  @doc false
  @spec retained_image(map) :: image
  def retained_image(%{configuration: name, programs: programs} = values) do
    %{
      configuration: name,
      globals: Image.globals(values.globals),
      instances:
        Map.new(values.instances, fn {instance, {type, env}} ->
          {instance, Image.of(Map.fetch!(programs, type), env)}
        end),
      triggers: values.triggers
    }
  end

  # Decision 313: each retained global that is a task's `single`, by name, to that task's
  # last sample of it, the first such task's in declaration order. Since decision 350 a
  # round a trip cut short leaves the sample of a task whose step it did not run as it was,
  # so tasks that share a trigger may hold two; since RV-3's review each task whose last
  # sample is not its trigger's entry is in the image by its own name too, which no global
  # can have, so a start from it runs the task the cut left and no other, where until then
  # it took the first task's for all and lost the rise or counted it twice.
  defp triggers(%Configuration{tasks: tasks, globals: globals}, states) do
    retained = for %Configuration.Global{retain: :retain, name: name} <- globals, do: name
    samples = Enum.flat_map(tasks, &trigger(&1, retained, states))
    firsts = samples |> Enum.reverse() |> Map.new(fn {single, _task, last} -> {single, last} end)

    Map.merge(
      firsts,
      for(
        {single, task, last} <- samples,
        Map.fetch!(firsts, single) != last,
        into: %{},
        do: {task, last}
      )
    )
  end

  defp trigger(%Configuration.Task{single: single, name: name}, retained, states)
       when is_binary(single),
       do: sample_of(single in retained, {single, name}, Map.fetch!(states, name))

  defp trigger(_task, _retained, _states), do: []

  defp sample_of(true, {single, task}, %{last: last}), do: [{single, task, last}]
  defp sample_of(false, _named, _state), do: []

  @doc """
  One cycle of the resource, `elapsed_ms` after the last: `{runtime, outputs, events}`,
  the outputs being every output point. See the moduledoc for its order.
  """
  @spec cycle(t, non_neg_integer, values) :: {t, values, [event]}
  def cycle(runtime, elapsed_ms, inputs) do
    {runtime, steps} = cycle_steps(runtime, elapsed_ms, inputs)

    {runtime, events} =
      Enum.reduce(steps, {runtime, []}, fn step, {runtime, events} ->
        {runtime, ran} = cycle_step(runtime, step)
        {runtime, Enum.reverse(ran, events)}
      end)

    {runtime, cycle_outputs(runtime), Enum.reverse(events)}
  end

  @doc false
  # M4-3, decision 118: the cycle in steps, internal as edited/2 is, so that the wall-clock
  # runner can read its clock between them and time each task's run; cycle/3 is exactly
  # their composition. cycle_steps/3 is a cycle's first three steps, the clock moved on, the
  # input image merged and every trigger sampled, and gives each run the cycle makes, in
  # the order it makes them: each due timed task, `{:timed, task, run}`, and then, where
  # any exists, the untimed instances, `{:untimed, task, run}`, under the continuous task's
  # name or `:none` (decision 111). Each step is a pure function of the resource, read by
  # no clock: cycle_step/2 runs one, giving its events in order, and cycle_outputs/1 is the
  # output points after the last.
  @spec cycle_steps(t, non_neg_integer, values) :: {t, [step]}
  def cycle_steps(runtime, elapsed_ms, inputs) do
    %__MODULE__{now: now} = runtime = runtime!(runtime)
    elapsed = elapsed!(elapsed_ms)
    runtime = %{runtime | now: now + elapsed, globals: image!(runtime, inputs)}
    {runtime, due} = due(runtime)

    {runtime, Enum.map(due, &timed_step/1) ++ untimed_step(runtime.wiring.untimed)}
  end

  # A due task's step, an edge's run carrying its trigger's sample (decision 350).
  defp timed_step({name, _trigger, _priority, _index, _instances} = task),
    do: {:timed, name, task}

  defp timed_step({name, _trigger, _priority, _index, _instances, _sample} = task),
    do: {:timed, name, task}

  defp untimed_step({_task, []}), do: []
  defp untimed_step({task, instances}), do: [{:untimed, task, instances}]

  @doc false
  # One step cycle_steps/3 gave, run: `{runtime, events}`, its events in the order they
  # happened.
  @spec cycle_step(t, step) :: {t, [event]}
  def cycle_step(%__MODULE__{} = runtime, {:timed, _name, task}) do
    {runtime, events} =
      try do
        run_task(task, {runtime, []})
      rescue
        refused in ArgumentError ->
          externals_told(misfit_externals(runtime, task_instances(task)), refused, __STACKTRACE__)
      catch
        {__MODULE__, :misread, lines} ->
          misread_told(misfit_externals(runtime, task_instances(task)) ++ lines)
      end

    {runtime, Enum.reverse(events)}
  end

  def cycle_step(%__MODULE__{} = runtime, {:untimed, task, instances}) do
    {runtime, events} =
      try do
        Enum.reduce(instances, {runtime, []}, &scanned(&1, task, &2))
      rescue
        refused in ArgumentError ->
          externals_told(misfit_externals(runtime, instances), refused, __STACKTRACE__)
      catch
        {__MODULE__, :misread, lines} ->
          misread_told(misfit_externals(runtime, instances) ++ lines)
      end

    {runtime, Enum.reverse(events)}
  end

  defp task_instances({_name, _trigger, _priority, _index, instances}), do: instances
  defp task_instances({_name, _trigger, _priority, _index, instances, _sample}), do: instances

  @doc false
  # The output points, every one, after a cycle's last step.
  @spec cycle_outputs(t) :: values
  def cycle_outputs(%__MODULE__{wiring: %{element_outputs: nil} = wiring, globals: globals}),
    do: Map.new(wiring.outputs, &{&1, Map.fetch!(globals, &1)})

  # M5-13 (decision 156): a located array's output points, each element by its name.
  def cycle_outputs(%__MODULE__{wiring: wiring, globals: globals}),
    do:
      Map.new(
        Enum.map(wiring.outputs, &{&1, Map.fetch!(globals, &1)}) ++
          Enum.map(wiring.element_outputs, fn {name, {array, index, _offset}} ->
            {name, Logex.Array.fetch(Map.fetch!(globals, array), index)}
          end)
      )

  @doc """
  The milliseconds until a periodic due time next comes, or `:infinity` when no task has
  an interval: an event task's edge is seen only in a cycle, so it counts none (decision
  50). It is 0 after `start/1` where a task has an interval, and more than 0 after every
  cycle, which moves each due time it runs or skips past `now`.
  """
  @spec next_due_in(t) :: non_neg_integer | :infinity
  def next_due_in(runtime) do
    %__MODULE__{now: now, tasks: tasks} = runtime!(runtime)

    for(%{next_due: next} <- Map.values(tasks), next != nil, do: next)
    |> Enum.min(fn -> nil end)
    |> due_in(now)
  end

  defp due_in(nil, _now), do: :infinity
  # RV-24's review (F2): a due time and `now` are whole milliseconds, which Dialyzer, reading
  # a task's due time untyped, takes for any number (`-Wmissing_return`).
  defp due_in(next, now) when is_integer(next) and is_integer(now), do: next - now

  @doc """
  Starts the resource again, `:cold` or, since M6-2, `:warm`, which keeps each path an
  instance's program retains as `restart/3` does (decisions 271 and 273), and since M6-3
  each global the configuration declares `retain`, `var_global retain total_boxes dint 0`,
  at the value the resource holds, which a var_external of it reads, every other global
  as a cold restart puts it (decision 268). It is then as
  `start/1` left it, but for its clock and its input image, which it keeps: every other
  global back at its initial value, each instance through `restart/3`, every task with an
  interval due at the next cycle, every trigger's last sample 0, so a trigger already 1
  fires in it, but at `:warm` a retained `single`'s, which is kept as the resource last
  took it, so a trigger sampled at 1 fires only on a real rising edge (decision 305,
  decision 274's rule) and a rise logic wrote after that sample fires once (decision
  313), and every
  overlap count 0. An instance a configuration edit set aside is
  dropped, and the edit's generation kept (OE-2). Keeping the input image is what keeps
  `scan/2` with `restart/3` and a one-instance configuration in agreement across a
  restart, with nothing for the host to send again (decision 38). There is no restart of
  one instance inside a resource.

  Since decision 382 (the maintainer, 2026-11-01) every instance is restarted at the
  resource's `now`, which becomes its own, so each retained timer's `last` is the
  resource's `now` (decision 273 at the resource's clock), every kind of timer at any
  depth, an element of an array of them and a block's member among them: the time from an
  instance's last scan to the restart, while the resource ran on and the instance's task
  was not yet due, is not counted, as `start/2` from the image counts none of it, so a
  fan's run-on in a slow task runs on the same after a warm restart as after a start from
  the store, where until then it counted from that instance's last scan and could stop up
  to one interval sooner (the review after Milestone 6, b2-resource-2).

  A retained global a connection drives from a var_output its program does not retain
  keeps its value only until that instance's first run, whose copy-out writes the
  var_output, back at its initial value, over it, which `Logex.Configuration.check/1`
  warns of (decision 306).
  """
  @spec restart(t, mode) :: t
  def restart(runtime, mode) do
    %__MODULE__{now: now, config: config} = runtime = runtime!(runtime)
    mode!(mode)
    globals = Map.new(config.globals, &{&1.name, restarted(&1, runtime, mode)})

    %{
      runtime
      | globals: globals,
        restarts: runtime.restarts + 1,
        instances:
          Map.new(runtime.instances, fn {name, state} ->
            restarted =
              restart(
                Map.fetch!(config.programs, state.type),
                at_now(attached(state, runtime, name), now),
                mode
              )

            {name, detached(restarted, runtime.wiring, name)}
          end),
        tasks:
          Map.new(
            config.tasks,
            &{&1.name, sampled(task_state(&1, now), &1, {mode, runtime.tasks, config})}
          ),
        aside: %{}
    }
  end

  # Decision 382 (the maintainer, 2026-11-01): an instance restarted at the resource's
  # clock, so that `restart/3` sets each retained timer's `last` to the resource's `now`, as
  # `start/2` starts every one at its `now`; the instance's `now` moves with it, since a
  # timer's `last` is never later than its instance's (decision 188, kept whole by
  # decision 420).
  defp at_now(%Instance{} = state, now), do: %{state | now: now}

  # Decision 305 (the maintainer, 2026-10-29), decision 274's rule for a task's trigger, as
  # decision 313 restates it (the maintainer, 2026-10-30): after a warm restart the last
  # sample of a `single` the configuration declares `retain` is the one the resource took
  # last, so a trigger kept at 1 that was sampled at 1 is no rising edge and its event task
  # waits for a real one, and a rise logic wrote after that sample fires once in the first
  # cycle. Every other trigger's last sample is 0, as after every cold restart, so an input
  # point already 1 still fires in the first cycle (decision 51).
  defp sampled(
         %{last: _} = state,
         %Configuration.Task{single: single, name: name},
         {:warm, tasks, config}
       ),
       do:
         kept_sample(
           retained_single?(config.globals, single),
           state,
           Map.fetch!(Map.fetch!(tasks, name), :last)
         )

  defp sampled(state, _task, _restart), do: state

  defp retained_single?(globals, single),
    do: Enum.any?(globals, &match?(%Configuration.Global{name: ^single, retain: :retain}, &1))

  defp kept_sample(true, state, value), do: %{state | last: value}
  defp kept_sample(false, state, _value), do: state

  # M6-3 (decisions 268 and 271): a warm restart keeps a retained global's value, which no
  # located global is; every other global as a cold restart puts it.
  defp restarted(%Configuration.Global{retain: :retain, name: name}, runtime, :warm),
    do: Map.fetch!(runtime.globals, name)

  defp restarted(%Configuration.Global{name: name} = global, %__MODULE__{} = runtime, _mode),
    do: input_kept(Map.has_key?(runtime.wiring.inputs, name), global, runtime)

  defp input_kept(true, global, runtime), do: Map.fetch!(runtime.globals, global.name)

  defp input_kept(false, global, %__MODULE__{wiring: %{located: nil}}),
    do: started(global)

  # M5-13: a located input array keeps its input image as an input point does.
  defp input_kept(
         false,
         %Configuration.Global{type: {:array, _, _}, name: name} = global,
         runtime
       ),
       do: array_kept(located_array(runtime.wiring.located, name), global, runtime)

  defp input_kept(false, global, _runtime), do: started(global)

  # `Logex.Configuration.initial/1`'s rule for a global `Logex.Configuration.check/1` has
  # passed, so with none of its host checks, the resource's own: its starts and restarts
  # read it, so that a restart costs what it did before the review after Milestone 6 gave
  # initial/1 its checks (`located_array_test.exs` pins that cost), and since RV-3's review
  # here, private, where it was `Logex.Configuration.started/1`, a public function no host
  # needs.
  defp started(%Configuration.Global{type: type, initial: nil}) when is_elementary(type),
    do: Declarations.zero(type)

  defp started(%Configuration.Global{type: {:array, _type, _dims} = array, initial: initial}),
    do: Logex.Array.started(array, initial)

  defp started(%Configuration.Global{type: type, initial: initial}) when type in @reals,
    do: Logex.Real.nearest(type, initial)

  defp started(%Configuration.Global{initial: initial}), do: initial

  defp located_array(nil, _name), do: nil
  defp located_array(located, name), do: Map.get(located, name)

  defp array_kept({"i", _first, _last}, global, runtime),
    do: Map.fetch!(runtime.globals, global.name)

  defp array_kept(_other, global, _runtime), do: started(global)

  # A task's state: its next periodic due time, nil for a task with no interval; its
  # overlap count; and, for a task with a single (M2-6), its trigger's last sample, 0 at
  # start/1 and by restart/2, so a trigger already 1 fires in the next cycle, a warm
  # restart's of a retained single the value it kept (sampled/3, decision 305). The
  # continuous task (M4-2) has no due time and never overlaps: overlaps/1 lists it at 0,
  # and next_due_in/1 counts it not.
  defp task_state(%Configuration.Task{continuous: true}, _due),
    do: %{next_due: nil, overlaps: 0}

  defp task_state(%Configuration.Task{single: nil}, due), do: %{next_due: due, overlaps: 0}

  defp task_state(%Configuration.Task{interval: nil}, _due),
    do: %{next_due: nil, overlaps: 0, last: 0}

  defp task_state(%Configuration.Task{}, due), do: %{next_due: due, overlaps: 0, last: 0}

  # M5-11: a state is restarted, and checked, with its var_externals' globals in it, as a
  # scan takes it, so that an array var_external, which a state holds whole, is there,
  # each global checked first against its own type, as a scan checks it.
  defp attached(%Instance{env: env} = state, %__MODULE__{wiring: wiring} = runtime, name) do
    externals = Map.fetch!(wiring.externals, name)
    read_fitted(externals_fit(externals, runtime.globals, wiring.globals, []))
    %{state | env: Map.merge(env, Map.take(runtime.globals, externals))}
  end

  # M2-4: one copy of each global. Between scans an instance's state holds none of its
  # var_externals, which instance/1 and restart/3 start at 0 as any tag: the resource's
  # global is the only copy (decision 49).
  defp detached(%Instance{env: env} = state, wiring, name),
    do: %{state | env: Map.drop(env, Map.fetch!(wiring.externals, name))}

  @doc false
  # OE-2: the one writer of a configuration edit's step into the resource, so that its
  # fields are written in this module alone (Logex.Configuration.Edit computes them).
  # `changes` holds what the step gives, among `config`, `globals`, `instances`, `aside`
  # and `tasks`, each whole: a switch gives all five, a prune the instances, globals and
  # what is set aside, and cancel from accept none. The wiring is derived again from the
  # configuration, and every step moves the generation on by one (decisions 60 and 64).
  @spec edited(t, map | keyword) :: t
  def edited(%__MODULE__{} = runtime, changes) do
    %__MODULE__{config: config, generation: generation} = runtime = struct!(runtime, changes)
    %{runtime | wiring: wiring(config), generation: generation + 1}
  end

  @doc false
  # Decision 515 (c), RV-24: the one reader of the resource for a configuration edit's
  # step, its fields as plain data, so that they are read in this module alone, as
  # edited/2 alone writes them, and Dialyzer holds every other module to the opacity of
  # `t()` (decision 553). The wiring is left out: an edit derives its
  # own from the configurations.
  @spec fields(t) :: fields
  def fields(%__MODULE__{} = runtime), do: Map.delete(Map.from_struct(runtime), :wiring)

  @doc "Each task's overlap count, by name: the periods it missed since `start/1` or `restart/2`."
  @spec overlaps(t) :: %{optional(String.t()) => non_neg_integer}
  def overlaps(runtime) do
    %__MODULE__{tasks: tasks} = runtime!(runtime)
    Map.new(tasks, fn {name, %{overlaps: overlaps}} -> {name, overlaps} end)
  end

  @doc """
  The value at an access path, the resource omitted (`docs/organisation.md` §4.7), as
  `{:ok, value}`: a global, `"estop"`; a program instance's tag, `"m1.fault"`, a
  var_external read as its global, `"m1.estop"` the value of `"estop"` (M2-4); or a member
  of a function block instance in it, `"m1.t1.acc"`, as logic names one; and since M5-11
  an array whole, global or tag, given as a host is given one, a list, a list of lists for
  more dimensions, or an element of one by literal subscripts, `"temps[3]"` or
  `"m1.grid[1,7]"`, a var_external's read in its global. A string that
  names no such value, an instance named whole, an internal member, a task, the
  configuration, a path that names nothing, or no path at all, gives `{:error, reason}`,
  `reason` the message `get!/2` raises (decision 41). Something other than a resource,
  or a path that is not a string, is the host's mistake and raises `ArgumentError`.
  """
  @spec get(t, String.t()) :: {:ok, value} | {:error, String.t()}
  def get(runtime, path) do
    looked_up(runtime!(runtime), string!(path))
  end

  defp looked_up(runtime, path) do
    {:ok, value!(runtime, path)}
  rescue
    error in ArgumentError -> {:error, Exception.message(error)}
  end

  @doc """
  The value at an access path, as `get/2` finds it, or `ArgumentError` with the reason
  `get/2` gives.
  """
  @spec get!(t, String.t()) :: value
  def get!(runtime, path), do: value!(runtime!(runtime), string!(path))

  defp value!(runtime, path) do
    [head | rest] = String.split(path!(path), ".")
    at_head(Logex.Name.element(head), {head, rest, path}, runtime)
  end

  defp at_head(nil, {head, _rest, _path} = at, runtime),
    do:
      at_path(
        Map.fetch(runtime.wiring.globals, head),
        Map.fetch(runtime.wiring.types, head),
        at,
        runtime
      )

  # M5-11 (§4.12): an element of a global array, `temps[3]`, by literal subscripts.
  defp at_head({array, subscripts}, at, runtime),
    do: global_element(Map.fetch(runtime.wiring.globals, array), {array, subscripts}, at, runtime)

  defp global_element({:ok, global}, {array, subscripts}, {head, [], _path}, runtime),
    do:
      element_at(
        global.type,
        subscripts,
        {head, array, Declarations.a_global(global.type)},
        Map.fetch!(runtime.globals, array)
      )

  defp global_element({:ok, _global}, _array, {head, _rest, path}, _runtime),
    do:
      raise(
        ArgumentError,
        "#{shown_path(path)} goes too deep: #{shown_path(head)} is an element, which has no members"
      )

  defp global_element(:error, {array, _subscripts}, {head, _rest, _path}, runtime),
    do:
      raise(
        ArgumentError,
        unknown_element_head(Map.fetch(runtime.wiring.types, array), array, head, runtime)
      )

  defp unknown_element_head({:ok, _type}, array, head, _runtime),
    do:
      "#{shown_path(head)} names an element of #{quoted(array)}, a program instance: an access path names " <>
        "an element of one of its tags, as in #{quoted("#{array}.temps[3]")}"

  defp unknown_element_head(:error, array, _head, runtime),
    do: unknown_head(kind(runtime, array), array, runtime)

  # An element of an array, by its subscripts as written, each a literal number in its
  # dimension, of a tag or a global `what` names.
  defp element_at({:array, _type, dims}, subscripts, {head, array, what}, value),
    do:
      Logex.Array.fetch(
        value,
        path_index(Enum.map(subscripts, &Logex.Name.subscript/1), dims, {head, array, what})
      )

  defp element_at(_type, _subscripts, {head, array, what}, _value),
    do:
      raise(
        ArgumentError,
        "#{shown_path(head)} names an element of #{quoted(array)}, but #{quoted(array)} is #{what}, no array"
      )

  defp path_index(subscripts, dims, {head, array, what}) do
    tags = for {:tag, name} <- subscripts, do: name
    index = for {:literal, n} <- subscripts, do: n
    indexed(tags, index, dims, {head, array, what})
  end

  defp indexed([name | _], _index, _dims, {head, array, _what}),
    do:
      raise(
        ArgumentError,
        "#{shown_path(head)}'s subscript #{quoted(name)} is a tag's name: an access path names an element by " <>
          "literal subscripts, as in #{quoted("#{array}[0]")}"
      )

  defp indexed([], index, dims, {head, array, what}) when length(index) != length(dims),
    do:
      raise(
        ArgumentError,
        "#{shown_path(head)} names an element of #{quoted(array)}, #{what}, by #{length(index)} " <>
          "subscript#{plural(length(index))}, where it takes #{length(dims)}, one a dimension"
      )

  defp indexed([], index, dims, {head, array, what}),
    do:
      index_in(
        Enum.find(Enum.zip(index, dims), fn {i, n} -> i < 0 or i >= n end),
        index,
        {head, array, what}
      )

  defp index_in(nil, index, _at), do: index

  defp index_in({i, n}, _index, {head, array, what}),
    do:
      raise(
        ArgumentError,
        "#{shown_path(head)}'s subscript #{quoted(i)} is outside 0 to #{n - 1}: #{quoted(array)} is #{what}"
      )

  defp plural(1), do: ""
  defp plural(_n), do: "s"

  # A var_input whose value does not fit its type, as after a recompile of the same name
  # that changed the type, starts again with the rest.
  defp inputs(%Program{tags: tags}, env),
    do:
      for(
        {name, %Tag{section: :var_input, type: type}} <- tags,
        {:ok, value} <- [Map.fetch(env, name)],
        kept_input?(type, value),
        into: %{},
        do: {name, value}
      )

  # M5-11: an array var_input is kept whole where its value is one, as a state holds it.
  # A state handed in is checked first (decision 171), so every value here fits; the test
  # is the rule's total form, for `restart/2`'s states, which `call/4` checked as it took
  # them, and kept (the review after Milestone 6, b2-resource-7).
  defp kept_input?({:array, type, dims}, value),
    do: Logex.Array.held?(value, dims, &element_fits?(type, &1))

  defp kept_input?(type, value), do: Declarations.fits?(type, value)

  defp mode!(mode) when mode in [:cold, :warm], do: :ok

  defp mode!(mode),
    do: raise(ArgumentError, "restart takes :cold or :warm, got: #{Logex.Lexer.inspected(mode)}")

  # The evaluator's scan is the host's `now` and `first` with the instance's block list,
  # which holds for this one scan (OE-1), made a tree once here so that each `ons` looks its
  # bit up: a walk of the list made the scan after a switch quadratic in the one-shots it
  # blocks. A bit inside a function block instance is named by its path, `s1.edge`, and the
  # tree holds it under its instance, so a `cal` hands its body only that instance's own
  # (M2-5); and the program's tag table, where a `cal` finds its instance's type, named,
  # with the program's one table of block types, where it finds the type (decision 53). A scan is what clears `switched`: the state then holds what this
  # program gave the host.
  #
  # M2-5: a bit is blocked until its `ons` runs. A bit of the program's own rungs runs on
  # this scan; one inside an instance runs only where a `cal` runs the instance's body, so
  # the bits of an instance whose `cal` was false, or that no `cal` runs, stay in the list
  # for the next scan, or the block would be used up unseen and the `ons` compare a changed
  # rung against the bit the old one wrote: the false pulse decision 21 prevents. M3-5
  # (decision 106): so too for a rung a jump skipped, in the program or in a body that ran,
  # whose one-shots, counters and pulse timers did not run either.
  defp run(
         %Instance{env: env, ons_blocked: blocked} = state,
         %Program{rungs: rungs, tags: tags, blocks: blocks, units: units, reals: reals} =
           program,
         %Scan{now: now, first: first}
       ) do
    tree = tree(blocked)

    scan = %Scan{
      now: now,
      first: first,
      ons_blocked: tree,
      tags: tags,
      blocks: blocks,
      units: units,
      reals: reals
    }

    {unrun, env} = unrun(tree, rungs(rungs, env, scan))
    {faults, env} = faulted(env, program)

    {outputs(program, env),
     %{
       state
       | env: env,
         now: now,
         first: false,
         ons_blocked: unrun,
         switched: false,
         faults: faults
     }}
  end

  # M3-3 (decision 99): the program's record of the faults its scan met, taken out of the
  # env, so no state keeps one, oldest first: each on its own rungs stamped with its file
  # and no path, each from a block already placed (`raised/4`).
  defp faulted(env, %Program{file: file}) do
    {faults, env} = Map.pop(env, @faults, [])
    {faults |> as_list() |> Enum.reverse() |> Enum.flat_map(&placed(&1, nil, file)), env}
  end

  # A fault met on a routine's own rungs, `{symbol, line}`, is placed in the routine: at
  # `path`, nil for the program's, in its file. One placed already, a block's, is kept by the
  # program, and is a level further down from any other routine that ran that block: its
  # path gains the instance's name.
  # What a program built by hand left under the key, writing a tag it names by the atom, is
  # no fault: no env a host hands in holds the key (state!/2), and no body runs over a map
  # that does (members_of/1).
  defp placed({symbol, line}, path, file) when is_atom(symbol) and is_integer(line),
    do: [
      %Fault{
        severity: :minor,
        kind: :divide_by_zero,
        instruction: symbol,
        path: path,
        file: file,
        line: line
      }
    ]

  # M5-9 (decisions 153 and 160): a bit whose number a tag holds, read out of its word's
  # bits, a major fault, with the number read; and since M5-12 an element a tag subscript
  # names outside its array, with the subscripts read, one a dimension (decision 153).
  defp placed({kind, symbol, line, read}, path, file)
       when kind in [:bit_out_of_range, :index_out_of_range] and is_atom(symbol) and
              is_integer(line),
       do: [
         %Fault{
           severity: :major,
           kind: kind,
           instruction: symbol,
           path: path,
           file: file,
           line: line,
           read: read
         }
       ]

  # M5-10 (decision 164): a negative source of `sqrt`, a minor fault, with the value read.
  defp placed({:negative_sqrt, {symbol, line}, read}, path, file)
       when is_atom(symbol) and is_integer(line),
       do: [
         %Fault{
           severity: :minor,
           kind: :negative_sqrt,
           instruction: symbol,
           path: path,
           file: file,
           line: line,
           read: read
         }
       ]

  defp placed(%Fault{} = fault, nil, _file), do: [fault]

  defp placed(%Fault{path: path} = fault, instance, _file),
    do: [%{fault | path: instance <> "." <> path}]

  defp placed(_junk, _path, _file), do: []

  defp as_list(list) when is_list(list), do: list
  defp as_list(_not_a_list), do: []

  # The bits of the tree whose `ons` did not run, by their paths, sorted: those inside an
  # instance whose body did not run, and since M3-5 those on a rung a jump skipped. Each
  # `cal` that runs an instance's body records it in the env of the routine that runs it,
  # under `@ran`, an atom, so no tag or member name can be it, and takes its body's record
  # out of the instance's map (`called/5`); a skipped rung marks each edge memory it holds
  # there too (held/3); this takes the program's out, so no state keeps one.
  defp unrun(tree, env) do
    {ran, env} = recorded(env)
    {Enum.sort(kept(tree, ran, "", [])), env}
  end

  # The record taken out of an env, a map whatever a program built by hand left under its
  # key: no env a host hands in holds it, and no body runs over a map that does.
  defp recorded(env) do
    {ran, env} = Map.pop(env, @ran, %{})
    {as_map(ran), env}
  end

  defp kept(tree, ran, prefix, acc),
    do:
      Enum.reduce(tree, acc, fn
        {bit, true}, acc -> leaf(Map.get(ran, bit), prefix <> bit, acc)
        {instance, inner}, acc -> within(Map.fetch(ran, instance), inner, prefix <> instance, acc)
      end)

  # A bit of a routine that ran, or an edge memory of a counter or pulse timer in one, is used
  # up, unless a jump skipped its rung (M3-5, decision 106).
  defp leaf(@skipped, path, acc), do: [path | acc]
  defp leaf(_ran, _path, acc), do: acc

  defp within({:ok, ran}, inner, path, acc), do: kept(inner, as_map(ran), path <> ".", acc)
  defp within(:error, inner, path, acc), do: paths(inner, path, acc)

  defp paths(true, path, acc), do: [path | acc]

  defp paths(inner, path, acc),
    do: Enum.reduce(inner, acc, fn {name, at}, acc -> paths(at, path <> "." <> name, acc) end)

  # A var_output a hand-built env leaves out reads 0, as a contact reads it (M1-4). Since
  # M5-11 an array var_output is given as a host is given an array, a list, a list of lists
  # for more dimensions, where the program holds one (`arrays`), and every output as it
  # was before arrays where it holds none.
  defp outputs(%Program{tags: tags, arrays: nil}, env),
    do:
      for(
        {name, %Tag{section: :var_output}} <- tags,
        into: %{},
        do: {name, Map.get(env, name, 0)}
      )

  defp outputs(%Program{tags: tags, arrays: arrays}, env),
    do:
      for(
        {name, %Tag{section: :var_output}} <- tags,
        into: %{},
        do: {name, given(Map.get(arrays, name), Map.get(env, name, 0))}
      )

  defp given({:array, _type, dims}, value), do: Logex.Array.to_list(value, dims)
  defp given(nil, value), do: value

  # The block list as a tree, each name split at its `.`s once: linear in the list. Since
  # M5-8 a bit of a tag, `status.3`, is one leaf, its last two parts, as the block list and
  # the scan name it (decision 155).
  defp tree(bits), do: Enum.reduce(bits, %{}, &plant(leafed(String.split(&1, ".")), &2))

  defp leafed(parts), do: leaf_of(Enum.reverse(parts))

  defp leaf_of([last, word | rest] = reversed),
    do: numbered(Integer.parse(last), {last, word, rest}, reversed)

  defp leaf_of(reversed), do: Enum.reverse(reversed)

  defp numbered({_n, ""}, {last, word, rest}, _reversed),
    do: Enum.reverse([word <> "." <> last | rest])

  defp numbered(_no_bit, _parts, reversed), do: Enum.reverse(reversed)

  defp plant([bit], tree), do: Map.put(tree, bit, true)

  defp plant([instance | path], tree),
    do: Map.put(tree, instance, plant(path, as_map(Map.get(tree, instance))))

  # The arguments, checked in order: program, state, the state's owner, scan, inputs.
  # Decision 182: a program whose arithmetic computes in a destination that has no integer
  # type, which only one edited by hand after it compiled holds, is refused a line each,
  # and since decision 197 one whose units its tags do not give
  # (`Logex.Program.edited_by_hand/1`), since decision 190 once, where the program is first
  # handed in, `instance/1` here: the other entry points take the program's shape alone,
  # so that a scan costs what it did before decision 182.
  defp checked!(program) do
    program!(program)
    computable!(Program.edited_by_hand(program))
  end

  defp program!(%Program{tags: tags, rungs: rungs}) when is_map(tags) and is_list(rungs),
    do: :ok

  # M2-5: what Logex.compile/2 gives for a function block's file, which a program runs.
  defp program!(%FbType{name: name} = type) when is_binary(name),
    do: raise(ArgumentError, "#{quoted(name)} is " <> Declarations.not_a_program(type))

  defp program!(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Program{} from Logex.compile/2, got: #{Logex.Lexer.inspected(other)}"
      )

  defp computable!([]), do: :ok
  defp computable!(lines), do: raise(ArgumentError, Declarations.told(lines))

  # The state a host hands in: its shape, then its values (decision 171). Decision 654
  # (RV-35), and decision 690 (RV-36): a state that lacks a timer or a counter, or a member
  # of one, is refused where it is run or written, `:needed`; `restart/3`, which starts
  # every tag again, and `retained/2`, which only reads, take it, `:restarted` (decision
  # 689).
  # The review after Milestone 6 (a5-data-model-7): a map that names the struct but lacks
  # one of its keys, as `Map.delete/2` makes one, or holds one more, is no state, refused
  # as anything else that is no state is, before any field is read, where until then a
  # field's absence escaped as a KeyError or a FunctionClauseError from inside.
  defp state!(%Instance{} = state, _program, _timers) when not is_whole_instance(state),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: #{Logex.Lexer.inspected(state)}"
      )

  defp state!(%Instance{type: type}, _program, _timers) when not is_binary(type) and type != nil,
    do:
      raise(
        ArgumentError,
        "state.type must be a program name, got: #{Logex.Lexer.inspected(type)}"
      )

  defp state!(%Instance{env: env}, _program, _timers) when not is_map(env) or is_struct(env),
    do:
      raise(
        ArgumentError,
        "state.env must be a map of tag names to values, got: #{Logex.Lexer.inspected(env)}"
      )

  # M3-5's review: a record of a scan's own, under a key no tag can be, would change the
  # run: a `:jump` skips rungs, a `:faults` entry is a fault no divisor met, and a `:ran`
  # mark keeps a memory blocked. No scan leaves one, so a host's env holding one is a
  # mistake, checked with the env's shape, before the clock and the owner.
  defp state!(%Instance{env: env}, _program, _timers)
       when is_map_key(env, @faults) or is_map_key(env, @jump) or is_map_key(env, @ran) or
              is_map_key(env, @open),
       do: raise(ArgumentError, own_keys(for key <- @own_keys, is_map_key(env, key), do: key))

  defp state!(%Instance{now: now}, _program, _timers) when not is_integer(now) or now < 0,
    do: raise(ArgumentError, "state.now must be #{ms()}, got: #{Logex.Lexer.inspected(now)}")

  defp state!(%Instance{first: first}, _program, _timers) when not is_boolean(first),
    do:
      raise(
        ArgumentError,
        "state.first must be true or false, got: #{Logex.Lexer.inspected(first)}"
      )

  defp state!(%Instance{switched: switched}, _program, _timers) when not is_boolean(switched),
    do:
      raise(
        ArgumentError,
        "state.switched must be true or false, got: #{Logex.Lexer.inspected(switched)}"
      )

  defp state!(%Instance{ons_blocked: blocked, faults: faults} = state, program, timers),
    do:
      values!(
        owner!(faults!(faults?(faults), blocked!(bits?(blocked), state)), program),
        program,
        timers
      )

  defp state!(other, _program, _timers),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Instance{} from Logex.Runtime.instance/1, got: #{Logex.Lexer.inspected(other)}"
      )

  # F8: a proper list of names, or `run/3`'s `Map.from_keys/2` raises an unpinned
  # ArgumentError for an improper one.
  defp bits?([]), do: true
  defp bits?([bit | bits]) when is_binary(bit), do: bits?(bits)
  defp bits?(_not_bits), do: false

  defp blocked!(true, state), do: state

  defp blocked!(false, %Instance{ons_blocked: blocked}),
    do:
      raise(
        ArgumentError,
        "state.ons_blocked must be a list of storage bit names, got: #{Logex.Lexer.inspected(blocked)}"
      )

  # M3-3 (decision 99): the faults of the last scan, a proper list of them, as a scan gives
  # it; a scan replaces it, so its values are not looked into.
  defp faults?([]), do: true
  defp faults?([%Fault{} | faults]), do: faults?(faults)
  defp faults?(_not_faults), do: false

  defp faults!(true, state), do: state

  defp faults!(false, %Instance{faults: faults}),
    do:
      raise(
        ArgumentError,
        "state.faults must be a list of %Logex.Fault{}, got: #{Logex.Lexer.inspected(faults)}"
      )

  defp own_keys([key]),
    do:
      "state.env holds #{Logex.Lexer.inspected(key)}, the runtime's own key for a record a scan keeps " <>
        "and takes out before it ends: an env is keyed by tag names"

  defp own_keys(keys),
    do:
      "state.env holds #{and_list(Enum.map(keys, &Logex.Lexer.inspected/1))}, the runtime's own keys for " <>
        "records a scan keeps and takes out before it ends: an env is keyed by tag names"

  defp owner!(%Instance{type: name} = state, %Program{name: name}), do: state

  defp owner!(%Instance{type: type}, %Program{name: name}),
    do: raise(ArgumentError, "this state is an instance of #{named(type)}, not of #{named(name)}")

  # A program's name is the host's, a program edited by hand may hold anything there, so
  # it is quoted through the cut: text whole up to 4,096 bytes and cut past them (decision
  # 613), anything else as `inspect/1` shows it, a long number cut (RV-32's review, F1).
  defp named(nil), do: "an unnamed program"
  defp named(name), do: Logex.Lexer.quoted_text(name)

  # Decision 171: no value outside its tag's type reaches a scan. An integer a state holds
  # for a tag, or for a member of an instance it holds, at any depth, must fit the tag's or
  # the member's type, as an input must (Logex.Declarations.fits?/2): 5000000000 in a dint
  # is the host's mistake, refused where the state is handed in, after its owner, every
  # value outside a line of one message in path order. Walked once, each tag of the
  # program's table looked up in the state, a member of an instance by its type's members,
  # a user block's type found in the program's one table of block types (decision 53), so
  # the check is linear in the state, a guard a value that fits; the lines are sorted only
  # when there are any. A value that is no integer, 37.5, nil or "x", is outside its type
  # too, since decision 173 retired M1-4's reading of one for a state handed in; so is
  # an instance's tag that holds no map, 5 or nil (decision 184), and a timer's `last` that
  # is no integer (decision 186), or later than the instance's `now` (decision 188).
  defp values!(%Instance{env: env, now: now} = state, %Program{} = program, timers) do
    %Program{tags: tags, blocks: blocks} = program
    fitted(misfits(env, tags, {as_map(blocks), now, timers}, [], []), state)
  end

  defp fitted([], state), do: state
  defp fitted(lines, _state), do: raise(ArgumentError, Declarations.told(Enum.sort(lines)))

  defp misfits(env, tags, blocks, path, acc),
    do: misfits(Map.to_list(tags), env, {path, blocks}, acc)

  # A tag whose value fits its type is passed by one guard, the common case; one the env
  # leaves out, or holds as anything else, is looked at.
  defp misfits([{name, %Tag{type: type}} | rest], env, at, acc)
       when is_fitting(type, :erlang.map_get(name, env)),
       do: misfits(rest, env, at, acc)

  # M5-11 (decision 151): an array is held whole, a tuple of its dimensions' sizes, so a
  # state that lacks one is refused too: a write of an element writes into its array.
  defp misfits([{name, %Tag{type: {:array, _, _} = type}} | rest], env, {path, blocks} = at, acc),
    do: misfits(rest, env, at, held(Map.fetch(env, name), type, [name | path], blocks, acc))

  defp misfits([{name, %Tag{type: type}} | rest], env, {path, blocks} = at, acc),
    do: misfits(rest, env, at, present(Map.fetch(env, name), type, [name | path], blocks, acc))

  defp misfits([_not_a_tag | rest], env, at, acc), do: misfits(rest, env, at, acc)
  defp misfits([], _env, _at, acc), do: acc

  defp present({:ok, value}, type, path, blocks, acc), do: of_type(type, value, path, blocks, acc)

  # A user block's instance the state lacks, which a plain swap leaves, reads each member as
  # one the state lacks: its scalars read 0 as a tag's do, and an array it holds, at any
  # depth, is refused by its path, `mm.gs`, as a tag's is, where until RV-3's review a
  # scan of its body raised a KeyError on the array.
  defp present(:error, %FbType{body: %Program{}} = type, path, blocks, acc),
    do: of_type(type, %{}, path, blocks, acc)

  defp present(:error, {:block, _name} = type, path, blocks, acc),
    do: of_type(type, %{}, path, blocks, acc)

  # Decision 654 (RV-35): a timer the state lacks is refused, where its preset read as 0
  # and a `ton` was done at once, and since decision 690 (RV-36) a counter too, which was
  # done at once the same way; at any depth, a block's instance the state lacks read
  # through as above.
  defp present(:error, %FbType{body: nil} = type, path, {_blocks, _now, :needed}, acc),
    do: lacking(FbType.rules(type), type, path, acc)

  defp present(:error, _type, _path, _blocks, acc), do: acc

  # A built-in type with no rules, which only a program built by hand gives, is no timer
  # and no counter, so nothing of it is judged.
  defp lacking(nil, _type, _path, acc), do: acc

  defp lacking(%{kind: kind}, type, path, acc),
    do: [
      "state.env lacks #{quoted(pathed(path))}: it is #{built_in(type, kind)}, which a " <>
        "state holds, as `Logex.Runtime.instance/1` makes it"
      | acc
    ]

  defp built_in(type, kind), do: "#{Declarations.instance_of(type)}, #{kind_words(kind)}"

  defp kind_words(:timer), do: "a timer"
  defp kind_words(:counter), do: "a counter"

  defp held({:ok, value}, type, path, blocks, acc), do: of_type(type, value, path, blocks, acc)

  defp held(:error, type, path, _blocks, acc),
    do: [
      "state.env lacks #{quoted(pathed(path))}: it is " <>
        "#{Declarations.a_type(type)}, which a state holds whole, as " <>
        "`Logex.Runtime.instance/1` makes it"
      | acc
    ]

  defp of_type(type, value, _path, _blocks, acc) when is_fitting(type, value), do: acc

  # M5-10 (decision 150): a real holds a float that is one of its values, a single's for a
  # `real`, never −0.0 and no subnormal, and never an integer: a real's zero is 0.0.
  defp of_type(type, value, path, _blocks, acc) when type in @reals,
    do: real_held(Logex.Real.value?(type, value), type, value, path, acc)

  defp of_type(type, value, path, _blocks, acc) when is_elementary(type),
    do: [outside(type, value, path) | acc]

  # M5-11: an array's value is a tuple of its first dimension's size, of tuples of the next
  # for more dimensions, each element of its elements' type, told by the element's name,
  # `temps[3]`; a guard an element where every one fits.
  defp of_type({:array, type, dims} = array, value, path, blocks, acc),
    do:
      fitted_array(
        all_fit?(value, dims, type),
        array,
        value,
        {path, blocks},
        acc
      )

  defp of_type(%FbType{body: nil, members: members} = type, %{} = map, path, blocks, acc),
    do: built_in_held(members, map, {type, path}, blocks, [], acc)

  defp of_type(%FbType{body: %Program{tags: tags}}, %{} = map, path, blocks, acc),
    do: misfits(map, tags, blocks, path, acc)

  defp of_type({:block, name}, %{} = map, path, {blocks, _now, _timers} = known, acc),
    do: held_block(Map.fetch(blocks, name), map, path, known, acc)

  # Decision 184: an instance's tag holds a map of its members, so one that holds anything
  # else, 5 or nil, is outside its type, told the instance's type in a message's words.
  defp of_type(%FbType{} = type, value, path, _blocks, acc),
    do: [outside_instance(type, value, path) | acc]

  defp of_type({:block, name}, value, path, {blocks, _now, _timers}, acc),
    do: not_a_map(Map.fetch(blocks, name), value, path, acc)

  # Decision 186: a built-in timer's `last`, a time on the scan's clock, unbounded below, is
  # an integer, as every other member's value is; and since decision 188 none later than
  # the instance's `now`, a time the timer cannot have run at yet.
  defp of_type(:clock, value, _path, {_blocks, now, _timers}, acc)
       when is_integer(value) and value <= now,
       do: acc

  defp of_type(:clock, value, path, {_blocks, now, _timers}, acc) when is_integer(value),
    do: [described(Declarations.a_type(:clock), later(value, now), path) | acc]

  defp of_type(:clock, value, path, _blocks, acc),
    do: [described(Declarations.a_type(:clock), unfitting(:clock, :clock, value), path) | acc]

  # A built-in instance's map, each member it holds judged by its type and those it lacks
  # kept, to be told once, in the type's order.
  defp built_in_held([%Member{name: name, type: type} | rest], map, at, blocks, lacked, acc)
       when is_map_key(map, name) do
    {_built_in, path} = at
    acc = of_type(type, :erlang.map_get(name, map), [name | path], blocks, acc)
    built_in_held(rest, map, at, blocks, lacked, acc)
  end

  defp built_in_held([%Member{name: name} | rest], map, at, blocks, lacked, acc),
    do: built_in_held(rest, map, at, blocks, [name | lacked], acc)

  defp built_in_held(
         [],
         %{"r" => _},
         {%FbType{name: name} = type, path},
         {_blocks, _now, :needed},
         [],
         acc
       )
       when is_resetless(name),
       do: rtos_reset(type, path, acc)

  defp built_in_held([], _map, _at, _blocks, [], acc), do: acc

  # Decision 690 (RV-36): a timer's or a counter's map that lacks a member, a counter's
  # held under a timer after a plain swap among them, where the timer was done at once.
  # One that holds every member of its type is taken, whatever else it holds, a `ton`'s
  # map under a `tof`, whose members are its own, among them, but an `rto`'s map under
  # another timer, told by its `r` (decision 699).
  defp built_in_held([], _map, {type, path}, {_blocks, _now, :needed}, lacked, acc),
    do: short(FbType.rules(type), type, {path, Enum.reverse(lacked)}, acc)

  defp built_in_held([], _map, _at, _restarted, _lacked, acc), do: acc

  defp short(nil, _type, _lacked, acc), do: acc

  defp short(%{kind: kind}, type, {path, lacked}, acc),
    do: [
      "state.env holds #{quoted(pathed(path))} without " <>
        "#{and_list(Enum.map(lacked, &Logex.Lexer.quoted_text/1))}: it is #{built_in(type, kind)}, whose " <>
        "every member a state holds, as `Logex.Runtime.instance/1` makes it"
      | acc
    ]

  # Decision 699 (RV-37): an rto's map under another timer, which was taken and finished
  # early.
  defp rtos_reset(type, path, acc),
    do: [
      "state.env holds #{quoted(pathed(path))} with `r`, a retentive timer's reset: it is " <>
        "#{built_in(type, :timer)}, which has none, so what it holds is another timer's"
      | acc
    ]

  defp later(value, now),
    do: later(Logex.Lexer.shown_number(value), Logex.Lexer.shown_number(now), value - now)

  # RV-32's review, F8: two long numbers whose cuts read alike are told apart by how far
  # (decision 614).
  defp later(same, same, by),
    do: "#{same} is later than the instance's now, #{same}, by #{Logex.Lexer.shown_number(by)}"

  defp later(value, now, _by), do: "#{value} is later than the instance's now, #{now}"

  # Its shape is looked at only where an element does not fit, so a state whose every
  # element fits is walked once (M5-11's review).
  defp fitted_array(true, _array, _value, _at, acc), do: acc

  defp fitted_array(false, {:array, _, dims} = array, value, {path, blocks}, acc),
    do:
      shaped(
        false,
        Logex.Array.held?(value, dims, fn _element -> true end),
        {array, value, path, blocks},
        acc
      )

  # Every element of an integer, bit-string or bool array is judged by one guard, with no
  # function called, and a real's by its rule (M5-11's review): a state's array is walked
  # once each time it is handed in, so this is the cost of holding one.
  defp all_fit?(value, [count], type)
       when type not in @reals and is_tuple(value) and tuple_size(value) == count,
       do: guarded(value, count, type)

  defp all_fit?(value, [count | [_ | _] = dims], type)
       when is_tuple(value) and tuple_size(value) == count,
       do: rows_fit?(value, count, {dims, type})

  defp all_fit?(value, dims, type), do: Logex.Array.held?(value, dims, &element_fits?(type, &1))

  defp guarded(_value, 0, _type), do: true

  defp guarded(value, i, type) when is_fitting(type, :erlang.element(i, value)),
    do: guarded(value, i - 1, type)

  defp guarded(_value, _i, _type), do: false

  defp rows_fit?(_value, 0, _row), do: true

  defp rows_fit?(value, i, {dims, type} = row),
    do: all_fit?(:erlang.element(i, value), dims, type) and rows_fit?(value, i - 1, row)

  defp element_fits?(type, value) when is_fitting(type, value), do: true
  defp element_fits?(type, value) when type in @reals, do: Logex.Real.value?(type, value)
  defp element_fits?(_type, _value), do: false

  defp shaped(false, true, {{:array, type, dims} = array, value, [name | path], blocks}, acc) do
    Enum.zip(Logex.Array.indexes(dims), Logex.Array.to_flat(value, dims))
    |> Enum.reduce([], fn {index, element}, lines ->
      of_type(type, element, [{name, index} | path], blocks, lines)
    end)
    |> Enum.reverse()
    |> Logex.Array.capped(&more_outside(array, [name | path], &1))
    |> Enum.reverse(acc)
  end

  defp shaped(false, false, {{:array, _, dims} = array, value, path, _blocks}, acc),
    do: [
      described(
        Declarations.a_type(array),
        "its value must be #{tuple_shape(dims)}, found #{shown_value(value)}",
        path
      )
      | acc
    ]

  defp more_outside(array, path, count),
    do:
      "state.env holds #{quoted(pathed(path))}, #{Declarations.a_type(array)}, " <>
        "with #{count} more #{elements(count)} outside its type, not listed"

  # A host's value as a message shows it, a list of integers as a list, never as the
  # charlist it may also be read as, `[72, 105]` and not `~c"Hi"`.
  defp shown_value(value), do: Logex.Lexer.inspected(value, charlists: :as_lists)

  defp tuple_shape(dims), do: "a tuple of " <> shape_of(dims, "tuple")

  defp shape_of(dims, kind), do: Logex.Array.shape(dims, kind)

  defp elements(1), do: "element"
  defp elements(_count), do: "elements"

  defp real_held(true, _type, _value, _path, acc), do: acc
  defp real_held(false, type, value, path, acc), do: [outside(type, value, path) | acc]

  defp held_block({:ok, %FbType{} = type}, map, path, blocks, acc),
    do: of_type(type, map, path, blocks, acc)

  defp held_block(_not_held, _map, _path, _blocks, acc), do: acc

  # A name the program's one table lacks, or holds as no type, which only a program built
  # by hand gives, is no type the check can read, and nothing runs for it (`called/5`).
  defp not_a_map({:ok, %FbType{} = type}, value, path, acc),
    do: [outside_instance(type, value, path) | acc]

  defp not_a_map(_not_held, _value, _path, acc), do: acc

  defp outside(type, value, path),
    do:
      described(
        Declarations.a_type(type),
        unfitting(Declarations.kind(type), type, value),
        path
      )

  defp outside_instance(type, value, path),
    do:
      described(
        Declarations.instance_of(type),
        "its value must be a map of its members, found #{shown_value(value)}",
        path
      )

  # RV-6 (decision 352): a path as a message names it, an element of an array on it kept as
  # its array's name and its index until a message needs its name, so that the check of a
  # state that fits, at every scan of a cycle (decision 174), builds no element's name.
  defp pathed(path), do: Enum.map_join(Enum.reverse(path), ".", &part/1)

  defp part({array, index}), do: Logex.Array.name(array, index)
  defp part(name), do: name

  defp described(a_type, told, path),
    do:
      "state.env holds #{quoted(pathed(path))} outside its type: it is " <>
        "#{a_type}, and " <> told

  # What a held value outside its type is told (decisions 171 and 173): an integer its
  # type's misfit, a bool's 2 among them; a value that is no integer, 37.5, nil or "x", in
  # a bool the same words, shown as the host gave it, and in an integer type the words an
  # input that is no integer is told.
  # M5-10: a real's value is a float, and one of its own: a float past a `real`'s range is
  # told its range, and any other float that is no value of the type the nearest that is.
  defp unfitting(:real, type, value) when is_float(value),
    do: unreal(Logex.Real.in_range?(type, value), type, value)

  defp unfitting(:real, _type, value),
    do: "its value must be a float, found #{shown_value(value)}"

  defp unfitting(_kind, type, value) when is_integer(value),
    do: Declarations.misfit(type, Logex.Lexer.shown_number(value))

  defp unfitting(:boolean, type, value),
    do: Declarations.misfit(type, Logex.Lexer.inspected(value))

  defp unfitting(_integer, _type, value),
    do: "its value must be an integer, found #{shown_value(value)}"

  defp unreal(true, type, value),
    do:
      "#{Logex.Lexer.inspected(value)} is no value of #{Declarations.a_type(type)}, whose nearest is " <>
        Logex.Lexer.inspected(Logex.Real.nearest(type, value))

  defp unreal(false, type, value), do: Declarations.misfit(type, Logex.Lexer.inspected(value))

  # As a state is (a5-data-model-7, c4-api-fuzz-9): a scan that lacks one of its keys is
  # none.
  defp scan!(%Scan{} = scan, _state) when not is_whole_scan(scan),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Scan{}, got: #{Logex.Lexer.inspected(scan)}"
      )

  defp scan!(%Scan{now: now}, _state) when not is_integer(now) or now < 0,
    do: raise(ArgumentError, "scan.now must be #{ms()}, got: #{Logex.Lexer.inspected(now)}")

  defp scan!(%Scan{first: first}, _state) when not is_boolean(first),
    do:
      raise(
        ArgumentError,
        "scan.first must be true or false, got: #{Logex.Lexer.inspected(first)}"
      )

  defp scan!(%Scan{ons_blocked: blocked}, _state) when blocked != [],
    do:
      raise(
        ArgumentError,
        "scan.ons_blocked is the runtime's, taken from the instance: a host leaves it out, " <>
          "got: #{Logex.Lexer.inspected(blocked)}"
      )

  defp scan!(%Scan{tags: tags}, _state) when tags != nil,
    do:
      raise(
        ArgumentError,
        "scan.tags is the runtime's, taken from the program: a host leaves it out, " <>
          "got: #{Logex.Lexer.inspected(tags)}"
      )

  defp scan!(%Scan{units: units}, _state) when units != nil,
    do:
      raise(
        ArgumentError,
        "scan.units is the runtime's, taken from the program: a host leaves it out, " <>
          "got: #{Logex.Lexer.inspected(units)}"
      )

  defp scan!(%Scan{reals: reals}, _state) when reals != nil,
    do:
      raise(
        ArgumentError,
        "scan.reals is the runtime's, taken from the program: a host leaves it out, " <>
          "got: #{Logex.Lexer.inspected(reals)}"
      )

  defp scan!(%Scan{blocks: blocks}, _state) when blocks != nil,
    do:
      raise(
        ArgumentError,
        "scan.blocks is the runtime's, taken from the program: a host leaves it out, " <>
          "got: #{Logex.Lexer.inspected(blocks)}"
      )

  defp scan!(%Scan{now: now}, %Instance{now: last}) when now < last,
    do:
      raise(
        ArgumentError,
        backwards(Logex.Lexer.shown_number(now), Logex.Lexer.shown_number(last), last - now)
      )

  defp scan!(%Scan{first: first} = scan, %Instance{first: first}), do: scan

  defp scan!(%Scan{first: false}, _state),
    do:
      raise(
        ArgumentError,
        "scan.first is false, but this is the instance's first scan since it started or restarted"
      )

  defp scan!(%Scan{first: true}, _state),
    do:
      raise(
        ArgumentError,
        "scan.first is true, but the instance has been scanned since it started or restarted"
      )

  defp scan!(other, _state),
    do: raise(ArgumentError, "expected a %Logex.Scan{}, got: #{Logex.Lexer.inspected(other)}")

  # RV-32's review, F8: two long times whose cuts read alike are told apart by how far
  # (decision 614).
  defp backwards(same, same, by),
    do:
      "time went backwards: this scan is at #{same} ms, but the instance was last " <>
        "scanned at #{same} ms, #{Logex.Lexer.shown_number(by)} ms later"

  defp backwards(now, last, _by),
    do:
      "time went backwards: this scan is at #{now} ms, but the instance was last scanned " <>
        "at #{last} ms"

  defp elapsed!(ms) when is_integer(ms) and ms >= 0, do: ms

  defp elapsed!(other),
    do: raise(ArgumentError, "elapsed_ms must be #{ms()}, got: #{Logex.Lexer.inspected(other)}")

  defp ms, do: "a non-negative integer of milliseconds"

  # Every input problem, a line each in key order, or the inputs merged into the state.
  defp merge!(%Instance{env: env} = state, %Program{} = program, inputs)
       when is_map(inputs) and not is_struct(inputs) do
    problems =
      for {key, value} <- Enum.sort(inputs), problem = problem(key, value, program), do: problem

    merged(problems, state, {env, program}, inputs)
  end

  defp merge!(_state, _program, inputs),
    do:
      raise(
        ArgumentError,
        ~s|inputs must be a map of var_input names to values, as in %{"start" => 1}, | <>
          "got: #{Logex.Lexer.inspected(inputs)}"
      )

  # Decision 222 (provisional): one call sets an array whole or by its elements, never both,
  # and each element once, `"steps[3]"` and `"steps[03]"` naming one; a line an array, in
  # name order. A program of no array has none.
  defp clashes(%Program{tags: tags} = program, inputs) do
    inputs
    |> Map.keys()
    |> Enum.flat_map(&element_index(&1, program))
    |> Enum.group_by(&elem(&1, 0), &Tuple.delete_at(&1, 0))
    |> Enum.sort()
    |> Enum.flat_map(&clash(&1, Map.get(tags, elem(&1, 0)), inputs))
  end

  defp clash({array, keyed}, tag, inputs),
    do: clash(is_map_key(inputs, array), {array, keyed}, tag)

  defp clash(true, {array, keyed}, tag),
    do: [
      "inputs #{keyed_list([array | Enum.sort(for {_index, key} <- keyed, do: key)])} each set " <>
        "#{quoted(array)}, #{Declarations.a_type(tag.type)}#{on_line(tag)}: a call sets an array " <>
        "whole or by its elements, not both"
    ]

  defp clash(false, {array, keyed}, tag),
    do:
      for(
        {index, [_, _ | _] = keys} <- Enum.sort(Enum.group_by(keyed, &elem(&1, 0), &elem(&1, 1))),
        do:
          "inputs #{keyed_list(Enum.sort(keys))} each set #{quoted(Logex.Array.name(array, index))}, " <>
            "an element of #{quoted(array)}, #{Declarations.a_type(tag.type)}#{on_line(tag)}: a call " <>
            "sets each element once"
      )

  defp keyed_list(keys),
    do: Declarations.named(keys, &Logex.Lexer.quoted_text/1, " and ", " and ")

  # An element key's array and index, its subscripts' values, where it names an element of
  # an array var_input within its dimensions, and nothing for any other key.
  defp element_index(key, %Program{tags: tags})
       when is_binary(key) and not is_map_key(tags, key) and byte_size(key) > 0 and
              binary_part(key, byte_size(key) - 1, 1) == "]",
       do: indexed(Logex.Name.element(key), key, tags)

  defp element_index(_key, _program), do: []

  defp indexed({array, subscripts}, key, tags),
    do: of_input(Map.fetch(tags, array), Logex.Lexer.tokenize(key), {array, subscripts, key})

  defp indexed(nil, _key, _tags), do: []

  defp of_input(
         {:ok, %Tag{section: :var_input, type: {:array, _, dims}}},
         {:ok, [{:name, _, key}], _line},
         {array, subscripts, key}
       ),
       do: in_dims(Enum.map(subscripts, &Logex.Name.subscript/1), dims, {array, key})

  defp of_input(_not_an_input, _tokens, _key), do: []

  defp in_dims(subscripts, dims, {array, key}) when length(subscripts) == length(dims),
    do: indexed_within(Enum.zip(subscripts, dims), [], {array, key})

  defp in_dims(_subscripts, _dims, _key), do: []

  defp indexed_within([], index, {array, key}), do: [{array, Enum.reverse(index), key}]

  defp indexed_within([{{:literal, n}, dim} | rest], index, key) when n >= 0 and n < dim,
    do: indexed_within(rest, [n | index], key)

  defp indexed_within(_outside, _index, _key), do: []

  defp merged([], state, {env, %Program{reals: nil, arrays: nil}}, inputs),
    do: %{state | env: Map.merge(env, inputs)}

  # M5-11 (decision 151): an array var_input's value is a host's list, held as the tuple a
  # state holds, each element of a real its nearest value; and since decision 222 an
  # element's key sets that element in its array, the rest kept, once the keys are seen to
  # set no array twice (clashes/2).
  defp merged([], state, {env, %Program{arrays: arrays, tags: tags} = program}, inputs)
       when arrays != nil,
       do:
         by_element(
           untagged(:maps.keys(inputs), tags),
           state,
           {env, program},
           inputs
         )

  # M5-10 (decision 166): an input into a real is the real's nearest value, an integer's
  # precision lost silently, 16,777,217 into a `real` stored as 16777216.0.
  defp merged([], state, {env, %Program{reals: reals}}, inputs),
    do: %{state | env: Map.merge(env, Map.new(inputs, &as_input(&1, reals)))}

  defp merged(problems, _state, _env, _inputs),
    do: raise(ArgumentError, Declarations.told(problems, &once/1))

  # The keys that name no tag, an element's among them, in one recursion, a reduction a key.
  defp untagged([], _tags), do: []
  defp untagged([key | keys], tags) when is_map_key(tags, key), do: untagged(keys, tags)
  defp untagged([key | keys], tags), do: [key | untagged(keys, tags)]

  # No key names an element: the inputs are merged as M5-11 merged them.
  defp by_element([], state, {env, %Program{reals: reals, arrays: arrays}}, inputs),
    do: %{state | env: Map.merge(env, Map.new(inputs, &as_array_input(&1, reals, arrays)))}

  defp by_element(elements, state, {env, program}, inputs),
    do: elements_merged(clashes(program, inputs), {state, elements}, {env, program}, inputs)

  defp elements_merged([], {state, elements}, {env, %Program{} = program}, inputs) do
    wholes = Map.drop(inputs, elements)
    env = Map.merge(env, Map.new(wholes, &as_array_input(&1, program.reals, program.arrays)))

    %{
      state
      | env: Enum.reduce(Map.take(inputs, elements), env, &as_element_input(&1, &2, program))
    }
  end

  defp elements_merged(clashes, _state, _env, _inputs),
    do: raise(ArgumentError, Declarations.told(clashes))

  # A refusal lists the names a key could have been once, on the first line that needs
  # them: each line that does gives its key and a function that lists them, so that n
  # wrong keys against n names make a message of n lines, not n lines of n names each.
  defp once(problems), do: elem(Enum.map_reduce(problems, false, &listed_once/2), 0)

  defp listed_once({line, list}, false), do: {line <> list.(), true}
  defp listed_once({line, _list}, true), do: {line, true}
  defp listed_once(line, listed), do: {line, listed}

  # Decision 610: a line that quotes the key, or looks for a did-you-mean among the
  # var_inputs, is made only among the first hundred a refusal tells (Declarations.told/3).
  defp problem(key, _value, _program) when not is_binary(key),
    do: fn ->
      "input #{Logex.Lexer.inspected(key)} is not a tag name: inputs are keyed by tag name, as a string, " <>
        ~s|as in %{"start" => 1}|
    end

  defp problem(key, value, %Program{tags: tags} = program),
    do: declared(Map.fetch(tags, key), key, value, program)

  # Decision 222: a key naming an element of an array var_input, `"steps[3]"`, sets that
  # element, its value fitting the elements' type, the rest of the array kept.
  defp declared(:error, key, value, %Program{tags: tags} = program)
       when binary_part(key, byte_size(key) - 1, 1) == "]",
       do: element_key(Logex.Name.element(key), {key, value}, tags, program)

  # A key naming no tag is told what its first part is, an instance's type itself (tag_of/2).
  defp declared(:error, key, _value, %Program{tags: tags} = program) do
    [head | path] = String.split(key, ".")
    undeclared(tag_of(program, head), path, key, tags)
  end

  defp declared({:ok, %Tag{section: :var_input} = tag}, _key, value, _program),
    do: fit(tag, value)

  defp declared({:ok, %Tag{} = tag}, key, _value, _program),
    do:
      "input #{label(key)} is a #{tag.section}#{on_line(tag)}, not a var_input: " <>
        "only a var_input is set from outside"

  defp element_key({array, subscripts}, {key, value}, tags, program),
    do: element_input(Map.fetch(tags, array), {key, subscripts, value}, tags, program)

  defp element_key(nil, {key, value}, tags, program),
    do: element_input(:error, {key, [], value}, tags, program)

  # A key is an element's name only where the lexer reads it as one name, its subscripts
  # numbers a literal may spell, `"steps[16#3]"` the element `steps[3]` (decision 426), one a
  # dimension and each within it, as a rung's element is judged when the program compiles.
  defp element_input(
         {:ok, %Tag{section: :var_input, type: {:array, _, _}} = tag},
         {key, subscripts, value},
         tags,
         program
       ),
       do: one_name(Logex.Lexer.tokenize(key), {tag, key, subscripts, value}, {tags, program})

  defp element_input({:ok, %Tag{type: {:array, _, _}} = tag}, {key, _, _}, _tags, _program),
    do:
      "input #{Logex.Lexer.inspected(key)} names an element of #{quoted(tag.name)}, a #{tag.section}#{on_line(tag)}, " <>
        "not a var_input: only a var_input is set from outside"

  defp element_input(_not_an_array, {key, _, _}, tags, _program) do
    fn ->
      inputs = for {name, %Tag{section: :var_input}} <- tags, do: name
      hint("input #{Logex.Lexer.inspected(key)} is not declared", "", inputs)
    end
  end

  defp one_name({:ok, [{:name, _, key}], _line}, {tag, key, subscripts, value}, _world),
    do: subscripted_input(Enum.map(subscripts, &Logex.Name.subscript/1), {tag, key, value})

  defp one_name(_not_one_name, {_tag, key, _subscripts, _value}, {tags, program}),
    do: element_input(:error, {key, [], nil}, tags, program)

  defp subscripted_input(subscripts, {%Tag{type: {:array, type, dims}} = tag, key, value}) do
    count = length(subscripts)

    counted_input(
      Enum.find(subscripts, &match?({:tag, _}, &1)),
      count == length(dims),
      {tag, key, value},
      {subscripts, type, dims}
    )
  end

  defp counted_input({:tag, name}, _counted, {tag, key, _value}, {_subscripts, _type, dims}),
    do:
      "input #{Logex.Lexer.quoted_text(key)}'s subscript #{quoted(name)} is a tag's name: a host names an element by " <>
        "numbers, as in #{quoted("#{tag.name}[#{zeros(dims)}]")}"

  defp counted_input(nil, false, {tag, key, _value}, {subscripts, _type, dims}),
    do:
      "input #{Logex.Lexer.quoted_text(key)} names an element of #{quoted(tag.name)}, " <>
        "#{Declarations.a_type(tag.type)}#{on_line(tag)}, by #{length(subscripts)} " <>
        "#{subscripts_word(length(subscripts))}, where it takes #{length(dims)}, one a " <>
        "dimension, as in #{quoted("#{tag.name}[#{zeros(dims)}]")}"

  defp counted_input(nil, true, {tag, key, value}, {subscripts, type, dims}) do
    outside =
      subscripts
      |> Enum.zip(dims)
      |> Enum.with_index(1)
      |> Enum.find(fn {{{:literal, n}, dim}, _at} -> n < 0 or n >= dim end)

    within(outside, {tag, key, value}, {type, dims})
  end

  defp within(nil, {tag, key, value}, {type, _dims}),
    do: fit(%{tag | name: key, type: type}, value)

  defp within({{{:literal, n}, dim}, at}, {tag, key, _value}, {_type, dims}),
    do:
      "input #{Logex.Lexer.quoted_text(key)}'s subscript #{n} is outside #{dimension_word(length(dims), at)} " <>
        "of #{quoted(tag.name)}, 0 to #{dim - 1}: #{quoted(tag.name)} is " <>
        "#{Declarations.a_type(tag.type)}#{on_line(tag)}"

  defp zeros(dims), do: Enum.map_join(dims, ",", fn _ -> 0 end)

  defp subscripts_word(1), do: "subscript"
  defp subscripts_word(_count), do: "subscripts"

  defp dimension_word(1, _at), do: "the elements"
  defp dimension_word(_dims, 1), do: "the first dimension"
  defp dimension_word(_dims, 2), do: "the second dimension"
  defp dimension_word(_dims, 3), do: "the third dimension"

  # M1-6: the host never sets anything inside an instance. A key naming a declared tag was
  # found before this, so here a key found by its first part has a `.`, and it is called a
  # member only when the compiler would take it for one: `t1.dn`, never `t1.last`,
  # `t1.zz` or `t1.dn.x`, which reach into `t1` all the same.
  defp undeclared({:ok, %Tag{type: %FbType{} = type} = tag}, path, key, _tags),
    do:
      "input #{label(key)} #{reaches(member(type, path))} #{quoted(tag.name)}, " <>
        "#{Declarations.instance_of(type)}: " <>
        "only a var_input is set from outside"

  defp undeclared(_tag, _path, key, tags) do
    fn ->
      inputs = for {name, %Tag{section: :var_input}} <- tags, do: name

      hint("input #{label(key)} is not declared", Declarations.suggest(key, inputs), inputs)
    end
  end

  defp member(type, [name]), do: FbType.member(type, name)
  defp member(_type, _deeper), do: :error

  defp reaches({:ok, _member}), do: "names a member of"
  defp reaches(:error), do: "reaches into"

  defp hint(line, "", []), do: line <> ": this program has no var_input"

  defp hint(line, "", inputs),
    do:
      {line,
       fn ->
         ": the var_inputs are " <> Declarations.named(Enum.sort(inputs), &"#{quoted(&1)}", ", ")
       end}

  defp hint(line, suggestion, _inputs), do: line <> suggestion

  # M5-11 (decision 151): an array var_input's value is a list of its first dimension's
  # size, of lists of the next for more dimensions, its every element fitting the elements'
  # type, each misfit a line by the element's name, `w[3]`.
  defp fit(%Tag{type: {:array, type, dims} = array} = tag, value) do
    listed(
      Logex.Array.listed?(value, dims, fn _element -> true end),
      {tag, array},
      {value, dims, type}
    )
  end

  # An integer type's value must be an integer, which a bool's is told by its range (M5-1:
  # the kind, from the one table of types).
  defp fit(%Tag{type: type} = tag, value), do: fit(Declarations.kind(type), tag, value)

  defp fit(kind, tag, value)
       when kind in [:signed, :unsigned, :bit_string] and not is_integer(value),
       do:
         "input #{quoted(tag.name)} is #{Declarations.a_type(tag.type)}: its value must be an integer, " <>
           "found #{shown_value(value)}"

  # M5-10 (decision 166): a real's input is a number, an integer or a float, stored as the
  # real's nearest value, only one past its range refused.
  defp fit(:real, tag, value) when not is_number(value),
    do:
      "input #{quoted(tag.name)} is #{Declarations.a_type(tag.type)}: its value must be a number, " <>
        "found #{shown_value(value)}"

  defp fit(_kind, %Tag{type: type} = tag, value),
    do: fits(Declarations.fits?(type, value), tag, value)

  defp listed(true, {tag, array}, {value, dims, type}) do
    lines =
      for {index, element} <- Enum.zip(Logex.Array.indexes(dims), listed_flat(value, dims)),
          line = fit(%{tag | name: Logex.Array.name(tag.name, index), type: type}, element),
          do: line

    joined(Logex.Array.capped(lines, &more_unfit(tag, array, &1)))
  end

  defp listed(false, {tag, array}, {value, dims, _type}),
    do:
      "input #{quoted(tag.name)} is #{Declarations.a_type(array)}: its value must be " <>
        "#{list_shape(dims)}, found #{shown_value(value)}"

  defp more_unfit(tag, array, count),
    do:
      "input #{quoted(tag.name)} is #{Declarations.a_type(array)}, with #{count} more " <>
        "#{elements(count)} outside its type, not listed"

  defp listed_flat(value, [_count]), do: value
  defp listed_flat(value, [_count | dims]), do: Enum.flat_map(value, &listed_flat(&1, dims))

  defp joined([]), do: nil
  defp joined(lines), do: Enum.join(lines, "\n")

  defp list_shape(dims), do: "a list of " <> shape_of(dims, "list")

  defp fits(true, _tag, _value), do: nil

  defp fits(false, %Tag{type: type} = tag, value),
    do:
      "input #{quoted(tag.name)} is #{Declarations.a_type(type)}: " <>
        Declarations.misfit(type, shown(Declarations.kind(type), value))

  # A bool's misfit is shown as the host gave it, an integer's as a number.
  defp shown(:boolean, value), do: Logex.Lexer.inspected(value)
  defp shown(_kind, value), do: Logex.Lexer.shown_number(value)

  # A key is quoted as a name when the lexer reads it as one name, so `t1.dn` reads as
  # written, and since M5-13's review so does an element, `tb[9]`, as a misfit names it,
  # and anything else is shown as the host gave it, `"tb[1, 1]"`.
  # Decision 613: a key past 4,096 bytes is cut where a message quotes it, never lexed for
  # its quoting.
  defp label(key) when byte_size(key) > @longest_text, do: Logex.Lexer.quoted_text(key)
  defp label(key), do: labelled(Logex.Lexer.tokenize(key), key)

  defp labelled({:ok, [{:name, _at, key}], _lines}, key), do: "#{quoted(key)}"
  defp labelled(_tokens, key), do: Logex.Lexer.inspected(key)

  defp on_line(%Tag{line: nil}), do: ""

  # Decision 586 (RV-32): a line through the one cut, a long one's start and count, and
  # one a program edited by hand gives that is no integer as `inspect/1` shows it, where
  # a tuple raised `Protocol.UndefinedError` out of the refusal (decision 612).
  defp on_line(%Tag{line: line}), do: " (declared on line #{Logex.Lexer.inspected(line)})"

  # The configuration, checked again: check/1 raises the host's mistakes itself, and a
  # diagnostic raises as `Logex.Configuration.new!/1`'s do, formatted, a line each.
  defp configured!([]), do: :ok

  defp configured!(diagnostics),
    do: raise(ArgumentError, Declarations.told(Enum.map(diagnostics, &Diagnostic.format/1)))

  # What a cycle reads of the configuration, derived once: the timed tasks in declaration
  # order, each with its instances in theirs; the untimed instances, those with no task and,
  # since M4-2, those of the continuous task, in theirs, under the continuous task's name,
  # or `:none` where the configuration declares none (decision 111); each instance's type and
  # its connections in and out; the input points' types and the output points' names; the
  # globals by name; and each instance's var_externals, by name (M2-4).
  defp wiring(%Configuration{} = config) do
    {continuous, timed} = Enum.split_with(config.tasks, & &1.continuous)
    untimed = untimed(continuous)
    by_task = Enum.group_by(config.instances, &timed_task(&1.task, untimed), & &1.name)
    types = Map.new(config.instances, &{&1.name, &1.type})

    sections =
      Enum.group_by(
        config.connections,
        &section(config, types, &1),
        &{&1.instance, {&1.member, far_end(&1.to)}}
      )

    points = Enum.map(config.globals, &{&1, Configuration.location(&1.at)})
    {elements, arrays} = located_points(points)
    by_name = Map.new(config.globals, &{&1.name, &1})

    %{
      tasks:
        timed
        |> Enum.with_index()
        |> Enum.map(fn {task, index} ->
          {task.name, {task.single, task.interval}, task.priority, index,
           Map.get(by_task, task.name, [])}
        end),
      untimed: {untimed, Map.get(by_task, nil, [])},
      types: types,
      copy_in:
        grouped(
          config.instances,
          arrays_in(Map.get(sections, :var_input, []), config, types)
        ),
      copy_out:
        grouped(
          config.instances,
          Enum.map(Map.get(sections, :var_output, []), &widened_out(&1, config, {types, by_name}))
        ),
      inputs:
        Map.new(
          for(
            {%Configuration.Global{type: type} = global, {:ok, {_, "i", _}}}
            when is_atom(type) <- points,
            do: {global.name, type}
          ) ++
            for({"i", name, _element, type} <- elements, do: {name, type})
        ),
      reals:
        some(
          for(
            {global, {:ok, {_, "i", _}}} <- points,
            global.type in @reals,
            do: {global.name, global.type}
          ) ++
            for({"i", name, _element, type} <- elements, type in @reals, do: {name, type})
        ),
      outputs:
        for(
          {%Configuration.Global{type: type} = global, {:ok, {_, "q", _}}}
          when is_atom(type) <- points,
          do: global.name
        ),
      elements: some(for({"i", name, element, _type} <- elements, do: {name, element})),
      element_outputs: listed(for({"q", name, element, _type} <- elements, do: {name, element})),
      located: some(located_arrays(arrays)),
      globals: by_name,
      externals:
        Map.new(config.instances, &{&1.name, externals(Map.fetch!(config.programs, &1.type))})
    }
  end

  # Decision 223: a connection's far end that is an element of a global array, `speeds[1]`,
  # is `{:at, array, index}`, its subscripts' values, which check/1 took; any other is kept.
  defp far_end(to) when is_binary(to) and binary_part(to, byte_size(to) - 1, 1) == "]" do
    {array, subscripts} = Logex.Name.element(to)
    {:at, array, Enum.map(subscripts, &literal_subscript/1)}
  end

  defp far_end(to), do: to

  defp some([]), do: nil
  defp some(pairs), do: Map.new(pairs)

  defp listed([]), do: nil
  defp listed(pairs), do: pairs

  # Each element of a located array a point (M5-13, decision 156), `{"i" | "q", name,
  # {array, index}, type}`, `temps[3]` at the fourth address from the array's, and the
  # located arrays with their locations: a configuration of no located array finds none.
  defp located_points(points) do
    arrays =
      for {%Configuration.Global{type: {:array, _, _}}, {:ok, _}} = array <- points, do: array

    elements =
      for {%Configuration.Global{name: array, type: {:array, type, dims}}, {:ok, {_, io, fields}}} <-
            arrays,
          {{index, name, _address}, offset} <-
            Enum.with_index(Logex.Array.points(array, dims, fields)),
          do: {io, name, {array, index, offset}, type}

    {elements, arrays}
  end

  # Each located array by name with the range its elements occupy, for a message: its
  # direction, and its first and last elements with their locations.
  defp located_arrays(arrays) do
    for {%Configuration.Global{name: array, type: {:array, _type, dims}},
         {:ok, {device, io, fields}}} <-
          arrays,
        do: {array, ranged(io, device, Logex.Array.points(array, dims, fields))}
  end

  defp ranged(io, device, points) do
    {_, first, from} = hd(points)
    {_, last, to} = List.last(points)
    {io, {first, at_of(device, io, from)}, {last, at_of(device, io, to)}}
  end

  defp at_of(device, io, fields), do: Enum.join([device, io | fields], ".")

  # M5-10: a connection's copy-out of an integer into a real global, decision 159's widening,
  # which writes the real's nearest value, marked with the real's type; every other kept as
  # it was. M5-11: an array's whole, `{:array, member, to, dims, global}`, and an element's,
  # `{:element, array, index, to, global}`, `to` the real type it widens into or `:none`,
  # each read from the instance's state after its scan.
  defp widened_out({instance, {member, global}} = connection, config, {types, globals}) do
    program = Map.fetch!(config.programs, Map.fetch!(types, instance))
    out_of(connected_tag(program, member), connection, global_type(global, globals))
  end

  defp global_type({:at, array, _index}, globals) do
    %Configuration.Global{type: {:array, type, _dims}} = Map.fetch!(globals, array)
    type
  end

  defp global_type(global, globals), do: Map.fetch!(globals, global).type

  defp out_of(
         {:whole, %Tag{type: {:array, from, dims}}},
         {instance, {member, global}},
         {:array, to, _}
       ),
       do: {instance, {:array, member, real_widened(from, to), dims, global}}

  defp out_of({:element, array, index, from}, {instance, {_member, global}}, to),
    do: {instance, {:element, array, index, real_widened(from, to), global}}

  defp out_of({:whole, %Tag{type: from}}, connection, to),
    do: out_as(from in @integers and to in @reals, connection, to)

  defp real_widened(from, to) when from in @integers and to in @reals, do: to
  defp real_widened(_from, _to), do: :none

  # A connection's member: a tag whole, or an element of an array by its subscripts' values,
  # with the element's type.
  defp connected_tag(%Program{tags: tags}, member)
       when binary_part(member, byte_size(member) - 1, 1) == "]" do
    {array, subscripts} = Logex.Name.element(member)
    %Tag{type: {:array, type, _dims}} = Map.fetch!(tags, array)
    {:element, array, Enum.map(subscripts, &literal_subscript/1), type}
  end

  defp connected_tag(%Program{tags: tags}, member), do: {:whole, Map.fetch!(tags, member)}

  defp literal_subscript(text) do
    {:literal, n} = Logex.Name.subscript(text)
    n
  end

  # M5-11: the copy-in of an array var_input whole, from a global array, given as a host
  # gives one, `{member, {:array, dims, global}}`, and of one connected element by element,
  # every element connected, one entry for the array, `{array, {:elements, dims, ends}}`,
  # `ends` each element's global or constant in the elements' order; every other kept.
  defp arrays_in(connections, config, types) do
    {elements, plain} =
      Enum.reduce(connections, {%{}, []}, fn {instance, {member, _to}} = connection,
                                             {elements, plain} ->
        program = Map.fetch!(config.programs, Map.fetch!(types, instance))
        in_of(connected_tag(program, member), connection, {elements, plain}, program)
      end)

    Enum.reverse(plain) ++
      for {{instance, array}, ends} <- Enum.sort(elements) do
        %Tag{type: {:array, _type, dims}} =
          Map.fetch!(Map.fetch!(config.programs, Map.fetch!(types, instance)).tags, array)

        {instance,
         {array, {:elements, dims, Enum.map(Logex.Array.indexes(dims), &Map.fetch!(ends, &1))}}}
      end
  end

  defp in_of(
         {:whole, %Tag{type: {:array, _type, dims}}},
         {instance, {member, global}},
         {elements, plain},
         _program
       ),
       do: {elements, [{instance, {member, {:array, dims, global}}} | plain]}

  defp in_of(
         {:element, array, index, _type},
         {instance, {_member, to}},
         {elements, plain},
         _program
       ),
       do:
         {Map.update(elements, {instance, array}, %{index => to}, &Map.put(&1, index, to)), plain}

  defp in_of({:whole, _tag}, connection, {elements, plain}, _program),
    do: {elements, [connection | plain]}

  defp out_as(true, {instance, {member, global}}, to), do: {instance, {member, {to, global}}}
  defp out_as(false, connection, _to), do: connection

  defp externals(%Program{tags: tags}),
    do: for({name, %Tag{section: :var_external}} <- tags, do: name)

  # M4-2: the name the untimed instances run under, and an instance's timed task, nil for
  # one that runs with them: with no task, or `with` the continuous task, which means the
  # same (decision 111). The configuration declares one continuous task at most.
  defp untimed([]), do: :none
  defp untimed([%Configuration.Task{name: name}]), do: name

  defp timed_task(task, task), do: nil
  defp timed_task(task, _untimed), do: task

  defp section(config, types, connection) do
    program = Map.fetch!(config.programs, Map.fetch!(types, connection.instance))
    section_of(connected_tag(program, connection.member), program)
  end

  defp section_of({:whole, %Tag{section: section}}, _program), do: section

  defp section_of({:element, array, _index, _type}, %Program{tags: tags}),
    do: Map.fetch!(tags, array).section

  defp grouped(instances, connections) do
    by_instance = Enum.group_by(connections, &elem(&1, 0), &elem(&1, 1))
    Map.new(instances, &{&1.name, Map.get(by_instance, &1.name, [])})
  end

  defp runtime!(%__MODULE__{} = runtime), do: runtime

  defp runtime!(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Runtime{} from Logex.Runtime.start/1, got: #{Logex.Lexer.inspected(other)}"
      )

  # The input image: every problem with the inputs, a line each in key order, or the
  # inputs merged into the input points.
  defp image!(%__MODULE__{globals: globals} = runtime, inputs)
       when is_map(inputs) and not is_struct(inputs) do
    problems =
      for {key, value} <- Enum.sort(inputs),
          problem = point_problem(key, value, runtime),
          do: problem

    {problems, inputs, written} = by_values(problems, inputs, runtime.wiring)
    imaged(problems, {globals, runtime.wiring, written}, inputs)
  end

  defp image!(_runtime, inputs),
    do:
      raise(
        ArgumentError,
        ~s|inputs must be a map of input-point names to values, as in %{"pb_start_1" => 1}, | <>
          "got: #{Logex.Lexer.inspected(inputs)}"
      )

  # Decision 384 (the maintainer, 2026-11-01): an element of a located array of input
  # points a host names by numbers otherwise than as its subscripts' values, `temps[03]`,
  # is the point of their values, `temps[3]` (`Logex.Name.by_value/1`), as `put_inputs/3`
  # reads an array var_input's element, where until RV-10 it was no input point; each such
  # key is told by `point_problem/3` only where it names no point as written, so that a
  # cycle of points named as their values pays one clause for it, and is set under the
  # point's own name, two keys that name one point a line each, in key order
  # (decision 426).
  defp by_values([], inputs, _wiring), do: {[], inputs, %{}}

  defp by_values(problems, inputs, wiring) do
    {named, problems} = Enum.split_with(problems, &match?({:by_value, _, _}, &1))

    {problems ++ twice(named, inputs, wiring), renamed(named, inputs),
     Map.new(named, fn {:by_value, key, point} -> {point, key} end)}
  end

  defp renamed([], inputs), do: inputs

  defp renamed(named, inputs),
    do:
      Enum.reduce(named, inputs, fn {:by_value, key, point}, inputs ->
        Map.put(Map.delete(inputs, key), point, Map.fetch!(inputs, key))
      end)

  defp twice(named, inputs, wiring),
    do:
      for(
        {point, keys} <- Enum.sort(Enum.group_by(named, &elem(&1, 2), &elem(&1, 1))),
        keys = Enum.sort(keyed_by(is_map_key(inputs, point), point, keys)),
        length(keys) > 1,
        do:
          "inputs #{keyed_list(keys)} each set #{quoted(point)}, an input point of " <>
            "#{quoted(hd(:binary.split(point, "[")))}, #{located_type(point, wiring)}: a " <>
            "call sets each point once"
      )

  defp keyed_by(true, point, keys), do: [point | keys]
  defp keyed_by(false, _point, keys), do: keys

  defp located_type(point, wiring) do
    [array | _] = :binary.split(point, "[")
    global = Map.fetch!(wiring.globals, array)
    Declarations.a_type(global.type) <> global_line(global)
  end

  # Decision 241, as decision 229 has it for a program: one call sets a located array of
  # input points whole or by its elements, never both, a line an array, in name order,
  # looked at once every input is a point, and only where a located array is, so that a
  # configuration of none cycles in what it did.
  #
  # Since the review of RV-10 an element a key named by numbers otherwise than as its
  # subscripts' values (decision 384) is told by that key, as the host wrote it, `inputs
  # \`temps\` and \`temps[03]\``, where until then it was told by its point's name.
  defp whole_clashes(%{located: located, elements: elements, globals: globals}, inputs, written),
    do:
      for(
        {array, {"i", _first, _last}} <- Enum.sort(located),
        is_map_key(inputs, array),
        keys = for({key, {^array, _, _}} <- elements, is_map_key(inputs, key), do: key),
        keys != [],
        keys = Enum.sort(for(key <- keys, do: Map.get(written, key, key))),
        do:
          "inputs #{Declarations.named([array | keys], &"#{quoted(&1)}", " and ", " and ")} each set " <>
            "#{quoted(array)}, #{Declarations.a_type(Map.fetch!(globals, array).type)}" <>
            "#{global_line(Map.fetch!(globals, array))}: a call sets an array whole or by its " <>
            "elements, not both"
      )

  defp global_line(%Configuration.Global{line: nil}), do: ""

  # A global's line, an integer `start/1` checked, through the one cut; one clause, where a
  # third that wrote any other value raw was never reached (RV-32's review, F9).
  defp global_line(%Configuration.Global{line: line}),
    do: " (line #{Logex.Lexer.inspected(line)})"

  defp imaged([], {globals, %{reals: nil, elements: nil}, _written}, inputs),
    do: Map.merge(globals, inputs)

  # M5-10 (decision 166): a real input point's value is the real's nearest value.
  defp imaged([], {globals, %{reals: reals, elements: nil}, _written}, inputs),
    do: Map.merge(globals, Map.new(inputs, &as_input(&1, reals)))

  # M5-13 (decision 156): an element of a located array is a point of its own, set by its
  # name, `temps[3]`, into its array, the rest of the array kept: a few elements of an
  # array each written in place, and more, up to every element a device reports changed,
  # laid over the array's elements in one pass (`placed/4`).
  #
  # Since decision 241 a located array of input points may be set whole, a list of its
  # shape, `%{"zone_t" => [...]}`, as a host's array var_input is (decision 222), each
  # element stored as its point's value is.
  defp imaged([], {globals, %{reals: reals, elements: elements} = wiring, written}, inputs) do
    clashed!(whole_clashes(wiring, inputs, written))
    {placed, points} = Enum.split_with(inputs, fn {key, _value} -> is_map_key(elements, key) end)

    {wholes, points} =
      Enum.split_with(points, fn {key, _v} -> is_map_key(wiring.located, key) end)

    reals = as_map(reals)
    globals = Enum.reduce(wholes, globals, &whole_input(&1, &2, wiring))

    placed
    |> Enum.group_by(
      fn {key, _value} -> elem(Map.fetch!(elements, key), 0) end,
      fn {key, value} ->
        {_array, index, offset} = Map.fetch!(elements, key)
        {index, offset, elem(as_input({key, value}, reals), 1)}
      end
    )
    |> Enum.reduce(Map.merge(globals, Map.new(points, &as_input(&1, reals))), fn
      {array, set}, globals -> Map.update!(globals, array, &placed(&1, set, array, wiring))
    end)
  end

  defp imaged(problems, _globals, _inputs),
    do: raise(ArgumentError, Declarations.told(problems, &once/1))

  defp clashed!([]), do: :ok
  defp clashed!(lines), do: raise(ArgumentError, Declarations.told(lines))

  defp whole_input({array, list}, globals, wiring) do
    %Configuration.Global{type: {:array, type, dims}} = Map.fetch!(wiring.globals, array)
    %{globals | array => Logex.Array.from_list(list, dims, &as_real(real_type(type), &1))}
  end

  # A write in place copies the tuple of each dimension it passes through, the sum of the
  # array's sizes in words, all n of a one-dimensional array's, which the BEAM counts as
  # about one reduction; one pass builds the array again, some 3n reductions. So up to 16
  # elements are written in place, copying up to 16 times the array's words, and more are
  # laid over it in one pass: a cycle setting k of n elements costs at most about 16n words
  # copied in place, or one pass of n, and k more (M5-13's review, provisional, at 16).
  # Measured on an `int[65536]` in a process that drops each cycle's runtime, as a runner
  # does: one element 0.4 ms a cycle, 16 in place 4.1 ms and 17 in one pass 6.1 ms, so
  # that in place stays the cheaper up to about 24 elements; on an `int[256,256]`, whose
  # write copies 512 words, 16 in place 0.24 ms and 129 in one pass 9 ms (provisional).
  defp placed(value, set, _array, _wiring) when length(set) <= 16,
    do:
      Enum.reduce(set, value, fn {index, _offset, v}, value ->
        Logex.Array.put(value, index, v)
      end)

  defp placed(value, set, array, wiring) do
    %Configuration.Global{type: {:array, _type, dims}} = Map.fetch!(wiring.globals, array)

    value
    |> Logex.Array.to_flat(dims)
    |> overlaid(Enum.sort(for {_index, offset, v} <- set, do: {offset, v}), 0)
    |> Logex.Array.from_flat(dims)
  end

  defp overlaid(values, [], _i), do: values
  defp overlaid([_old | values], [{i, v} | set], i), do: [v | overlaid(values, set, i + 1)]
  defp overlaid([old | values], set, i), do: [old | overlaid(values, set, i + 1)]

  # Decision 610: as put_inputs/3's, a line that quotes the key, or looks for a
  # did-you-mean among the input points, made only among the first hundred.
  defp point_problem(key, _value, _runtime) when not is_binary(key),
    do: fn ->
      "input #{Logex.Lexer.inspected(key)} is not a point name: inputs are keyed by input-point name, " <>
        ~s|as a string, as in %{"pb_start_1" => 1}|
    end

  defp point_problem(key, value, %__MODULE__{wiring: wiring} = runtime),
    do: point(Map.fetch(wiring.inputs, key), Map.fetch(wiring.globals, key), key, value, runtime)

  # An input point's value fits its type as a var_input's does, with the same messages.
  defp point({:ok, type}, _global, key, value, _runtime),
    do: fit(%Tag{name: key, type: type, section: :var_input}, value)

  # M5-13 (decision 156): a located array is set element by element, each its own point.
  defp point(
         :error,
         {:ok, %Configuration.Global{type: {:array, _, _}} = global},
         key,
         value,
         runtime
       ),
       do: whole_array(located_array(runtime.wiring.located, key), global, key, value)

  defp point(:error, {:ok, global}, key, _value, _runtime),
    do:
      "input #{label(key)} is #{not_input(Configuration.location(global.at), global)}: " <>
        "only an input point is set from outside"

  defp point(:error, :error, key, value, runtime),
    do: by_value(Logex.Name.by_value(key), key, value, runtime)

  # Decision 384: a key naming no point as written, an element named by numbers otherwise
  # than as its subscripts' values, is the point of their values where there is one, its
  # value judged as that point's, under the host's own key.
  defp by_value(key, key, _value, runtime),
    do: unknown_point(String.split(key, "."), key, runtime)

  defp by_value(point, key, value, runtime),
    do: valued_point(Map.fetch(runtime.wiring.inputs, point), {point, key}, value, runtime)

  defp valued_point({:ok, type}, {point, key}, value, _runtime),
    do: fitted_point(fit(%Tag{name: key, type: type, section: :var_input}, value), point, key)

  defp valued_point(:error, {_point, key}, _value, runtime),
    do: unknown_point(String.split(key, "."), key, runtime)

  defp fitted_point(nil, point, key), do: {:by_value, key, point}
  defp fitted_point(problem, _point, _key), do: problem

  defp not_input({:ok, _output}, global),
    do: "an output point (at #{quoted(global.at)}), not an input point"

  defp not_input(:error, _global), do: "a global with no location, not an input point"

  defp unknown_point([head, _member | _], key, %__MODULE__{wiring: wiring}),
    do: reaching(Map.has_key?(wiring.types, head), head, key, wiring)

  defp unknown_point([name], key, runtime), do: named_point(kind(runtime, name), key, runtime)

  # A key naming a program instance whole, a task, or the configuration is told what that
  # name is: none of them is set from outside.
  defp named_point({:instance, type}, key, _runtime),
    do:
      "input #{label(key)} is a program instance of #{quoted(type)}, not an input point: " <>
        "only an input point is set from outside"

  defp named_point(:task, key, _runtime),
    do:
      "input #{label(key)} is a task, not an input point: only an input point is set from outside"

  defp named_point(:configuration, key, _runtime),
    do:
      "input #{label(key)} is the configuration's name, not an input point: " <>
        "only an input point is set from outside"

  defp named_point(:none, key, runtime), do: element_point(Logex.Name.word(key), key, runtime)

  # Decision 241: a located array of input points set whole is a list of its shape, each
  # element fitting its type, its misfits ten and then a count, in a host's array
  # var_input's words (decision 222), where until then it was refused, told its elements.
  defp whole_array({"i", _first, _last}, global, key, value),
    do: fit(%Tag{name: key, type: global.type, section: :var_input}, value)

  defp whole_array({"q", {_first, from}, {_last, to}}, _global, key, _value),
    do:
      "input #{label(key)} is an array of output points, #{quoted(from)} to #{quoted(to)}, not an " <>
        "input point: only an input point is set from outside"

  defp whole_array(nil, _global, key, _value),
    do:
      "input #{label(key)} is an array with no location, not an input point: only an input " <>
        "point is set from outside"

  # A name with subscripts, however they are written: an element of a located array of
  # output points, or of a global array with no location, is told what it is; any other is
  # no input point.
  defp element_point(array, key, %__MODULE__{wiring: wiring} = runtime) when is_binary(array),
    do: element_global(Map.fetch(wiring.globals, array), key, runtime)

  defp element_point(nil, key, runtime), do: no_point(key, runtime.wiring)

  defp element_global({:ok, %Configuration.Global{type: {:array, _, _}, at: nil}}, key, _runtime),
    do:
      "input #{label(key)} is an element of a global with no location, not an input point: " <>
        "only an input point is set from outside"

  defp element_global(
         {:ok, %Configuration.Global{type: {:array, _, _}, name: array}},
         key,
         runtime
       ),
       do:
         element_output(
           output_element(runtime.wiring.element_outputs, Logex.Name.by_value(key)),
           key,
           {array, runtime}
         )

  defp element_global(_other, key, runtime), do: no_point(key, runtime.wiring)

  defp output_element(nil, _key), do: nil
  defp output_element(outputs, key), do: List.keyfind(outputs, key, 0)

  # An element its array does not hold, as written, of a located array of input points.
  # Since the review of RV-10 an element of a located array of output points named by
  # numbers otherwise than as its subscripts' values, `lamps[02]`, is told it is that
  # output point, as `lamps[2]` is, and a name that is no point is offered the point
  # nearest its subscripts' values, `Temps[03]` `temps[3]`, each told by the host's own
  # key (decision 384), where until then they were told as no point and offered the
  # nearest text.
  defp element_output(nil, key, {array, runtime}),
    do: unheld(located_array(runtime.wiring.located, array), key, {array, runtime})

  defp element_output({_key, {array, index, _offset}}, key, {_array, runtime}) do
    %Configuration.Global{at: at} = Map.fetch!(runtime.wiring.globals, array)
    {:ok, {device, io, fields}} = Configuration.location(at)
    {:array, _type, dims} = Map.fetch!(runtime.wiring.globals, array).type

    {_, _, address} =
      List.keyfind(Logex.Array.points(array, dims, fields), index, 0)

    "input #{label(key)} is an output point (at #{quoted(at_of(device, io, address))}), not an " <>
      "input point: only an input point is set from outside"
  end

  defp reaching(true, head, key, _wiring),
    do:
      "input #{label(key)} reaches into the program instance #{quoted(head)}: " <>
        "only an input point is set from outside"

  defp reaching(false, _head, key, wiring), do: no_point(key, wiring)

  defp no_point(key, wiring) do
    fn ->
      points = Enum.sort(Map.keys(wiring.inputs))

      point_hint(
        "input #{label(key)} is not an input point",
        Declarations.suggest(Logex.Name.by_value(key), points, & &1, "names"),
        listed_points(wiring.elements, points, wiring.located)
      )
    end
  end

  defp unheld({"i", {first, _from}, {last, _to}}, key, {array, _runtime}),
    do:
      "input #{label(key)} is not an input point: #{quoted(array)} is an array of input points, " <>
        "each element set by its name as its subscripts' values, #{quoted(first)} to #{quoted(last)}"

  defp unheld(_output, key, {_array, runtime}), do: no_point(key, runtime.wiring)

  # The input points as a hint lists them, a located array's as the range of its
  # elements, `temps[0]` to `temps[7]`, in name order among the rest.
  # Each is quoted only where the hint tells it, among the first hundred (decision 629).
  defp listed_points(nil, points, _located), do: Enum.map(points, &{:point, &1})

  defp listed_points(elements, points, located),
    do:
      Enum.sort_by(
        for(point <- points, not is_map_key(elements, point), do: {point, {:point, point}}) ++
          for(
            {array, {"i", {first, _from}, {last, _to}}} <- located,
            do: {array, {:range, first, last}}
          ),
        &elem(&1, 0)
      )
      |> Enum.map(&elem(&1, 1))

  defp point_listed({:point, point}), do: "#{quoted(point)}"
  defp point_listed({:range, first, last}), do: "#{quoted(first)} to #{quoted(last)}"

  defp point_hint(line, "", []), do: line <> ": this configuration has no input point"

  defp point_hint(line, "", points),
    do: {line, fn -> ": the input points are " <> Declarations.named(points, &point_listed/1) end}

  defp point_hint(line, suggestion, _points), do: line <> suggestion

  # What a name that is no global is in the resource: a program instance or a task, which
  # share the globals' one namespace, else the configuration's own name, which a task's
  # may equal.
  defp kind(%__MODULE__{wiring: wiring, tasks: tasks, config: config}, name),
    do: kind_of(Map.fetch(wiring.types, name), Map.has_key?(tasks, name), config.name == name)

  defp kind_of({:ok, type}, _task, _configuration), do: {:instance, type}
  defp kind_of(:error, true, _configuration), do: :task
  defp kind_of(:error, false, true), do: :configuration
  defp kind_of(:error, false, false), do: :none

  # Step 3: each trigger sampled once, after the input image is merged and before any
  # scan, so a trigger logic writes takes effect in the next cycle (M2-6); and the due
  # tasks, in the order they run: priority, then the earlier due time, then the order the
  # configuration declares them. An event task's due time is the cycle's `now`, the edge
  # being seen in this cycle; a periodic run's is its due time. A task with both that
  # samples 1 skips the due times that have come, moving its next one past `now` on its
  # phase, and counts none of them (decisions 39 and 51).
  #
  # Decision 350 (the maintainer, 2026-11-01): a trigger's rising edge, the sample that
  # makes its task run, stands as its last sample only once the step that runs the task
  # has run, the step carrying it, so that a round a trip stops before that step leaves the
  # last sample as it was and the task runs on the next cycle that samples the rise, a warm
  # restart's first among them (decisions 305 and 313), where until then every sample stood
  # before any step ran. Every other sample stands at once, a fall's and a periodic run's
  # among them (decision 375 for a task with an interval too, whose periodic run while its
  # trigger samples 0 holds nothing back): holding a 0 back would lose the next rise.
  defp due(%__MODULE__{now: now, globals: globals, tasks: states, wiring: %{tasks: tasks}} = rt) do
    {due, states} =
      Enum.flat_map_reduce(tasks, states, fn {name, trigger, priority, index, _} = task, states ->
        {runs, state} =
          plan(trigger, sample(trigger, globals), Map.fetch!(states, name), now, task)

        {for(run <- runs, do: {{priority, elem(run, 0), index}, elem(run, 1)}),
         Map.put(states, name, state)}
      end)

    {%{rt | tasks: states}, due |> Enum.sort_by(&elem(&1, 0)) |> Enum.map(&elem(&1, 1))}
  end

  defp sample({nil, _interval}, _globals), do: nil
  defp sample({single, _interval}, globals), do: Map.fetch!(globals, single)

  # What a task does in this cycle: `{[{due time, run}], state}` when it runs, `{[],
  # state}` when not; an edge's run, a rise sampled where the last sample is 0, the task
  # with the sample its step stands, every other run the task as the wiring holds it.
  #
  # Decision 39: at most one run a cycle; on an edge, or while the trigger samples 0 and a
  # periodic due time has come. A due time that comes while it samples 1, an edge cycle's
  # among them, is skipped and not counted, the next on the same phase, so an edge run
  # does not move the phase; and one that came while the image held 1 runs in the cycle
  # that samples 0 (decision 52), since only the sample is known.
  defp plan({nil, _interval}, nil, %{next_due: next} = state, now, task) when next <= now,
    do: {[{next, task}], state}

  defp plan({nil, _interval}, nil, state, _now, _task), do: {[], state}

  defp plan({_single, nil}, 1, %{last: 0} = state, now, {name, trigger, priority, index, ins}),
    do: {[{now, {name, trigger, priority, index, ins, 1}}], state}

  defp plan({_single, nil}, sample, state, _now, _task), do: {[], %{state | last: sample}}

  defp plan(
         {_single, interval} = trigger,
         1,
         %{last: 0, next_due: next} = state,
         now,
         {name, trigger, priority, index, instances}
       ),
       do:
         {[{now, {name, trigger, priority, index, instances, 1}}],
          %{state | next_due: skipped(next, interval, now)}}

  defp plan({_single, interval}, 1, %{next_due: next} = state, now, _task),
    do: {[], %{state | last: 1, next_due: skipped(next, interval, now)}}

  defp plan({_single, _interval}, 0, %{next_due: next} = state, now, task) when next <= now,
    do: {[{next, task}], %{state | last: 0}}

  defp plan({_single, _interval}, 0, state, _now, _task), do: {[], %{state | last: 0}}

  defp skipped(next, interval, now) when next <= now,
    do: next + (div(now - next, interval) + 1) * interval

  defp skipped(next, _interval, _now), do: next

  # A due task runs once, however many periods have passed: the ones it missed are counted
  # and reported, and its next due time moves past `now` by whole intervals. A task with no
  # interval has none to move and never overlaps, and an edge run's was moved already.
  defp run_task({name, {_single, interval}, _priority, _index, instances}, {runtime, events}) do
    {missed, state} = periods(interval, Map.fetch!(runtime.tasks, name), runtime.now)
    runtime = %{runtime | tasks: Map.put(runtime.tasks, name, state)}
    Enum.reduce(instances, {runtime, overlap(missed, name) ++ events}, &scanned(&1, name, &2))
  end

  # Decision 350: an edge's run, whose sample stands with its step, which nothing in the
  # step reads: a round a trip stops before the step leaves it as it was.
  defp run_task(
         {name, {_single, interval}, _priority, _index, instances, sample},
         {runtime, events}
       ) do
    {missed, state} = periods(interval, Map.fetch!(runtime.tasks, name), runtime.now)
    runtime = %{runtime | tasks: Map.put(runtime.tasks, name, %{state | last: sample})}
    Enum.reduce(instances, {runtime, overlap(missed, name) ++ events}, &scanned(&1, name, &2))
  end

  defp periods(nil, state, _now), do: {0, state}

  defp periods(interval, %{next_due: next, overlaps: overlaps} = state, now) when next <= now do
    missed = div(now - next, interval)
    {missed, %{state | next_due: next + (missed + 1) * interval, overlaps: overlaps + missed}}
  end

  defp periods(_interval, state, _now), do: {0, state}

  defp overlap(0, _task), do: []
  defp overlap(missed, task), do: [{:overlap, task, missed}]

  # One scan of one instance: its var_inputs copied in, `call/4`, its var_outputs out. M2-4:
  # each var_external's global is merged into the state before `call/4` and split off
  # after, back into the global, before the copy-out: a write through a var_external is
  # made during the scan, and a connection's copy-out after it (decision 47).
  defp scanned(
         name,
         task,
         {%__MODULE__{now: now, globals: globals, wiring: wiring} = runtime, events}
       ) do
    program = Map.fetch!(runtime.config.programs, Map.fetch!(wiring.types, name))
    %Instance{first: first} = state = Map.fetch!(runtime.instances, name)

    copy_in = Map.fetch!(wiring.copy_in, name)
    read_in!(copy_in, globals, wiring.globals)
    inputs = Map.new(copy_in, fn {member, to} -> {member, value(to, globals)} end)

    externals = Map.fetch!(wiring.externals, name)
    state = %{state | env: Map.merge(state.env, Map.take(globals, externals))}

    {outputs, %Instance{faults: faults} = state} =
      call(program, state, inputs, %Scan{now: now, first: first})

    globals = Map.merge(globals, Map.take(state.env, externals))
    state = %{state | env: Map.drop(state.env, externals), faults: []}

    env = state.env

    globals =
      Enum.reduce(Map.fetch!(wiring.copy_out, name), globals, fn
        # Decision 223: into an element of a global array, the rest of it kept.
        {member, {:at, array, index}}, globals ->
          at_element(globals, {array, index}, Map.fetch!(outputs, member))

        {member, {to, {:at, array, index}}}, globals ->
          at_element(globals, {array, index}, as_real(to, Map.fetch!(outputs, member)))

        {:element, from, i, to, {:at, array, index}}, globals ->
          value = as_real(to, Logex.Array.fetch(Map.fetch!(env, from), i))
          at_element(globals, {array, index}, value)

        {member, {to, global}}, globals ->
          Map.put(globals, global, as_real(to, Map.fetch!(outputs, member)))

        {member, global}, globals when is_binary(member) ->
          Map.put(globals, global, Map.fetch!(outputs, member))

        {:array, member, to, dims, global}, globals ->
          Map.put(globals, global, array_out(to, Map.fetch!(env, member), dims))

        {:element, array, index, to, global}, globals ->
          Map.put(globals, global, as_real(to, Logex.Array.fetch(Map.fetch!(env, array), index)))
      end)

    {%{runtime | instances: Map.put(runtime.instances, name, state), globals: globals},
     Enum.reduce(faults, [{:ran, task, name, now} | events], &[{:fault, task, name, &1} | &2])}
  end

  defp at_element(globals, {array, index}, value),
    do: %{globals | array => Logex.Array.put(Map.fetch!(globals, array), index, value)}

  # The globals an instance's connections copy in, each checked against its own type
  # before the copy-in, whose var_input it may widen into (decision 159), so that a value a
  # host left in a runtime it built is refused where its global is narrower than the
  # var_input it fills, as it is where the two are one type (decision 171, M5-3's review):
  # a line each, in name order, a global read twice told once.
  #
  # Since RV-33's review (F4) its misfits are thrown to the step that runs the instance,
  # `cycle_step/2`, the one caller of `scanned/3`, which tells them with its
  # var_externals' misfits as one list; a restart's check of the var_externals alone
  # (attached/3) refuses its own itself (read_fitted/1).
  defp read_in!(copy_in, globals, declared),
    do: thrown(Enum.reduce(copy_in, [], &misread(&1, globals, declared, &2)))

  defp thrown([]), do: :ok
  defp thrown(lines), do: throw({__MODULE__, :misread, lines})

  # The review after Milestone 6 (b2-resource-6): a var_external's global, merged into its
  # instance's state, is checked with it inside call/4, where a misfit was told as the
  # state's, `state.env holds`, a place the host never wrote. A step refused is told
  # instead, where a var_external's global of an instance it runs does not fit its own
  # type, by that global, `runtime.globals holds`, with every line of a copy-in's refusal
  # (read!/3), and otherwise as it was refused. Read only where a step is refused, so that
  # a step pays nothing for it; only a host gives a global a misfit, never a scan, so the
  # runtime the step was given holds it. Decision 515 (c), RV-24: each clause of
  # externals_told/3 raises itself, called from the step's rescue, where a function between
  # them that only called it read to Dialyzer as one with no local return.
  defp misfit_externals(%__MODULE__{wiring: wiring, globals: globals}, instances),
    do:
      Enum.reduce(instances, [], fn name, acc ->
        externals_fit(Map.fetch!(wiring.externals, name), globals, wiring.globals, acc)
      end)

  defp externals_told([], refused, stacktrace), do: reraise(refused, stacktrace)

  # A refusal of another kind, a state's, gives none of its lines and none of its count.
  defp externals_told(lines, _refused, _stacktrace),
    do: raise(ArgumentError, globals_told(lines, 0))

  # RV-33's review (F4): a copy-in's misfits are thrown to the step whole, every line made
  # where its hundred were told, and told with the var_externals' as one list, each global
  # once, the first hundred and a count of the rest, where the step read back the count of
  # the copy-in's refusal from its text and counted a global past that hundred twice, once
  # in the count and once among the var_externals' lines.
  defp misread_told(lines), do: raise(ArgumentError, globals_told(lines, 0))

  defp externals_fit([], _globals, _declared, acc), do: acc

  defp externals_fit([global | externals], globals, declared, acc),
    do:
      externals_fit(
        externals,
        globals,
        declared,
        global_fit(Map.fetch!(declared, global), Map.fetch!(globals, global), acc)
      )

  defp misread({_member, global}, globals, declared, acc) when is_binary(global),
    do: global_fit(Map.fetch!(declared, global), Map.fetch!(globals, global), acc)

  # Decision 223: an element of a global array is checked as its array.
  defp misread({_member, {:at, array, _index}}, globals, declared, acc),
    do: global_fit(Map.fetch!(declared, array), Map.fetch!(globals, array), acc)

  defp misread({_member, {:array, _dims, global}}, globals, declared, acc),
    do: global_fit(Map.fetch!(declared, global), Map.fetch!(globals, global), acc)

  defp misread({_array, {:elements, _dims, ends}}, globals, declared, acc),
    do: Enum.reduce(ends, acc, &misread({nil, &1}, globals, declared, &2))

  defp misread(_constant, _globals, _declared, acc), do: acc

  defp global_fit(%Configuration.Global{type: type}, value, acc) when is_fitting(type, value),
    do: acc

  # M5-11: an array global holds a tuple of its sizes, a tuple of tuples for more
  # dimensions, its every element one of its elements' type's values.
  defp global_fit(%Configuration.Global{type: {:array, type, dims}} = global, value, acc),
    do: array_global(Logex.Array.held?(value, dims, &element_fits?(type, &1)), global, value, acc)

  defp global_fit(%Configuration.Global{type: type} = global, value, acc) when type in @reals,
    do: real_global(Logex.Real.value?(type, value), global, value, acc)

  defp global_fit(%Configuration.Global{name: name, type: type}, value, acc),
    do: [
      "runtime.globals holds #{quoted(name)} outside its type: it is " <>
        "#{Declarations.a_type(type)}, and " <> unfitting(Declarations.kind(type), type, value)
      | acc
    ]

  defp array_global(true, _global, _value, acc), do: acc

  defp array_global(false, %Configuration.Global{name: name, type: type}, value, acc),
    do: [
      "runtime.globals holds #{quoted(name)} outside its type: it is #{Declarations.a_type(type)}, " <>
        "and its value must be #{tuple_shape(elem(type, 2))} of #{Declarations.word(elem(type, 1))}s, " <>
        "found #{shown_value(value)}"
      | acc
    ]

  defp real_global(true, _global, _value, acc), do: acc

  defp real_global(false, %Configuration.Global{name: name, type: type}, value, acc),
    do: [
      "runtime.globals holds #{quoted(name)} outside its type: it is " <>
        "#{Declarations.a_type(type)}, and " <> unfitting(:real, type, value)
      | acc
    ]

  defp read_fitted([]), do: :ok
  defp read_fitted(lines), do: raise(ArgumentError, globals_told(lines, 0))

  defp globals_told(lines, more),
    do: lines |> Enum.sort() |> Enum.dedup() |> Declarations.told(& &1, more)

  defp value(global, globals) when is_binary(global), do: Map.fetch!(globals, global)

  defp value({:at, array, index}, globals),
    do: Logex.Array.fetch(Map.fetch!(globals, array), index)

  defp value({:array, dims, global}, globals),
    do: Logex.Array.to_list(Map.fetch!(globals, global), dims)

  defp value({:elements, dims, ends}, globals),
    do:
      Logex.Array.to_list(Logex.Array.from_flat(Enum.map(ends, &value(&1, globals)), dims), dims)

  defp value(constant, _globals), do: constant

  # M5-11: an array var_output's copy-out into a global array, each element widened into
  # the global's real where it is one.
  defp array_out(:none, value, _dims), do: value

  defp array_out(to, value, dims),
    do: Logex.Array.from_flat(Enum.map(Logex.Array.to_flat(value, dims), &as_real(to, &1)), dims)

  # An access path: one name token to the lexer, as `m1.t1.acc` is.
  # A path string!/1 has passed (decision 515 (c), RV-24: Dialyzer found the clause that
  # refused a path no string unreachable, every caller checking it first).
  defp path!(path), do: path_lexed(Logex.Lexer.tokenize(path), path)

  defp string!(path) when is_binary(path), do: path
  defp string!(path), do: raise(ArgumentError, not_a_path(path))

  defp path_lexed({:ok, [{:name, _, path}], _}, path), do: path
  defp path_lexed(_lexed, path), do: raise(ArgumentError, not_a_path(path))

  # Decision 613 (RV-33): an access path, or a part of one, as a refusal quotes it,
  # through the one cut, so that a path past 4,096 bytes is cut.
  defp shown_path(text), do: Logex.Lexer.quoted_text(text)

  defp not_a_path(path),
    do:
      "#{Logex.Lexer.inspected(path)} is not an access path: a global, or a program instance, its tag and " <>
        ~s|the members below it, joined by `.`, as in "m1.t1.acc"|

  defp at_path({:ok, global}, _instance, {head, [], _path}, runtime),
    do: given(array_of(global.type), Map.fetch!(runtime.globals, head))

  defp at_path({:ok, global}, _instance, {head, _rest, path}, _runtime),
    do:
      raise(
        ArgumentError,
        "#{shown_path(path)} goes too deep: #{shown_path(head)} is #{Declarations.a_global(global.type)}, which " <>
          "has no members"
      )

  defp at_path(:error, {:ok, type}, {head, [], _path}, runtime),
    do:
      raise(
        ArgumentError,
        "#{shown_path(head)} is a program instance of #{quoted(type)}: an access path names one of its tags" <>
          example_tag(Map.fetch!(runtime.config.programs, type), head)
      )

  defp at_path(:error, {:ok, type}, {head, [tag | members], path}, runtime) do
    program = Map.fetch!(runtime.config.programs, type)

    instance_part(
      bit_number(Logex.Name.bracketed(tag), tag),
      program,
      {head, tag, members, path},
      runtime
    )
  end

  defp at_path(:error, :error, {head, _rest, _path}, runtime),
    do: raise(ArgumentError, unknown_head(kind(runtime, head), head, runtime))

  # RV-3's review: a part that is a number, `m1.0`, is a bit number too, as the lexer reads
  # `status.3`, told as `m1.[0]` is, where until then the program was said to declare no
  # `0`.
  defp bit_number(nil, tag), do: numbered(Logex.Name.subscript(tag))
  defp bit_number(bit, _tag), do: bit

  defp numbered({:literal, _n} = bit), do: bit
  defp numbered({:tag, _name}), do: nil

  # The review after Milestone 6 (b2-resource-9): `m1.[0]`, which the lexer reads as a
  # bit of `m1`, a bit number in brackets (`Logex.Name.bracketed/1`), and since RV-3's
  # review `m1.0`, names no tag of the instance, which has no bits, where until then it was
  # told the program declares no ``, or since RV-2 no `[0]`, a tag of no name.
  defp instance_part(nil, program, {_head, tag, _members, _path} = at, runtime),
    do: tag_at(Logex.Name.element(tag), program, at, runtime)

  defp instance_part(_bit, program, {head, _tag, _members, path}, _runtime),
    do:
      raise(
        ArgumentError,
        "#{shown_path(path)} names a bit of #{shown_path(head)}, a program instance of #{quoted(program.name)}, which " <>
          "has no bits: an access path names one of its tags" <> example_tag(program, head)
      )

  defp unknown_head(:task, head, _runtime),
    do:
      "#{shown_path(head)} is a task, not a global or a program instance: an access path starts at " <>
        "one of those, and overlaps/1 reads a task's overlap count"

  defp unknown_head(:configuration, head, _runtime),
    do:
      "#{shown_path(head)} is the configuration's name, which an access path leaves out: it starts " <>
        "at a global or a program instance"

  defp unknown_head(:none, head, runtime) do
    names = Enum.sort(Map.keys(runtime.wiring.globals) ++ Map.keys(runtime.wiring.types))

    "#{shown_path(head)} is neither a global nor a program instance" <>
      Declarations.suggest(head, names, & &1, "names")
  end

  # The first of its tags by name, or none for a program that declares none.
  defp example_tag(%Program{tags: tags}, head), do: tag_example(Enum.sort(Map.keys(tags)), head)

  defp tag_example([first | _], head), do: ", as in #{shown_path(head <> "." <> first)}"
  defp tag_example([], _head), do: ", and it declares none"

  # A program's tag, with its instance's type itself: a program, and a block's compiled body,
  # which runs as a program too, name each type their `blocks` hold (decision 53).
  defp tag_of(%Program{tags: tags, blocks: blocks}, name),
    do: fetched(Map.fetch(tags, name), blocks)

  defp fetched({:ok, tag}, blocks), do: {:ok, typed(tag, blocks)}
  defp fetched(:error, _blocks), do: :error

  defp tag_at(nil, program, {_head, tag, _members, _path} = at, runtime),
    do: read_tag(tag_of(program, tag), at, program, runtime)

  # M5-11 (§4.12): an element of an instance's array, `m1.temps[3]`, a var_external's read
  # in its global, and nothing below it.
  defp tag_at({array, subscripts}, program, {head, tag, [], _path}, runtime),
    do: element_tag(tag_of(program, array), {array, subscripts}, {head, tag}, {program, runtime})

  # M5-14 (decision 154): a member of an element of an array of instances, `m1.lane_t[2].acc`,
  # as a member of an instance is named, by its public members, and nothing below the rest.
  defp tag_at({array, subscripts}, program, {head, tag, members, path}, runtime),
    do:
      element_members(
        tag_of(program, array),
        {array, subscripts},
        {head, tag, members, path},
        {program, runtime}
      )

  defp element_members(
         {:ok, %Tag{type: {:array, %FbType{} = type, _dims}} = found},
         {_array, subscripts},
         {head, tag, members, path},
         {_program, runtime}
       ),
       do:
         in_block(
           type,
           "#{head}.#{tag}",
           members,
           {[], path},
           element_at(
             found.type,
             subscripts,
             {"#{head}.#{tag}", "#{head}.#{found.name}", shown_type(found.type)},
             element_source(found, head, runtime)
           )
         )

  defp element_members(_found, _array, {head, tag, _members, path}, _at),
    do:
      raise(
        ArgumentError,
        "#{shown_path(path)} goes too deep: #{shown_path(head <> "." <> tag)} is an element, which has no members"
      )

  # Decision 515 (c), RV-24: the refusals of a name no tag is and of an instance named
  # whole raised here, in the words in_program/4 and in_block/5 give them, where this
  # called each only to raise (Dialyzer's "will never return").
  defp element_tag(:error, {array, _subscripts}, {head, _tag}, {program, _runtime}),
    do: raise(ArgumentError, undeclared(head, array, program))

  # M5-14: an element of an array of instances is named by a member, as an instance is.
  defp element_tag(
         {:ok, %Tag{type: {:array, %FbType{} = type, _dims}} = found},
         {_array, subscripts},
         {head, tag},
         {_program, runtime}
       ) do
    element_at(
      found.type,
      subscripts,
      {"#{head}.#{tag}", "#{head}.#{found.name}", shown_type(found.type)},
      element_source(found, head, runtime)
    )

    raise(ArgumentError, named_whole("#{head}.#{tag}", type))
  end

  defp element_tag({:ok, %Tag{} = found}, {array, subscripts}, {head, tag}, {_program, runtime}),
    do:
      element_at(
        found.type,
        subscripts,
        {"#{head}.#{tag}", "#{head}.#{array}", shown_type(found.type)},
        element_source(found, head, runtime)
      )

  defp element_source(%Tag{section: :var_external, name: name}, _head, runtime),
    do: Map.fetch!(runtime.globals, name)

  defp element_source(%Tag{name: name}, head, runtime),
    do: Map.fetch!(Map.fetch!(runtime.instances, head).env, name)

  defp shown_type(%FbType{} = type), do: Declarations.instance_of(type)
  defp shown_type(type), do: Declarations.a_type(type)

  defp array_of({:array, _type, _dims} = array), do: array
  defp array_of(_type), do: nil

  # M2-4: a var_external is read as its global, the one copy, directly; a path below one
  # goes too deep, as below any bool or integer.
  defp read_tag(
         {:ok, %Tag{section: :var_external, type: type}},
         {_head, tag, [], _path},
         _program,
         runtime
       ),
       do: given(array_of(type), Map.fetch!(runtime.globals, tag))

  defp read_tag(found, {head, _tag, _members, _path} = at, program, runtime),
    do: in_program(found, at, program, Map.fetch!(runtime.instances, head).env)

  defp in_program(:error, {head, tag, _members, _path}, program, _env),
    do: raise(ArgumentError, undeclared(head, tag, program))

  defp in_program({:ok, %Tag{type: %FbType{} = type}}, {head, tag, members, path}, _program, env),
    do: in_block(type, "#{head}.#{tag}", members, {[tag], path}, env)

  # M5-14 (decision 154): an array of instances is named by a member of one of its
  # elements, never whole.
  defp in_program(
         {:ok, %Tag{type: {:array, %FbType{} = type, dims} = array}},
         {head, tag, _members, _path},
         _program,
         _env
       ),
       do:
         raise(
           ArgumentError,
           "#{shown_path(head <> "." <> tag)} is #{Declarations.a_type(array)}: an access path names a member " <>
             "of one of its elements" <>
             example(
               "#{head}.#{Logex.Array.name(tag, Enum.map(dims, fn _ -> 0 end))}",
               FbType.public(type)
             )
         )

  defp in_program({:ok, %Tag{type: type}}, {_head, tag, [], _path}, _program, env),
    do: given(array_of(type), walk(env, [tag]))

  defp in_program({:ok, %Tag{type: type}}, {head, tag, _members, path}, _program, _env),
    do:
      raise(
        ArgumentError,
        "#{shown_path(path)} goes too deep: #{shown_path(head <> "." <> tag)} is #{Declarations.a_type(type)}, which has no members"
      )

  # A function block instance's public members, as logic names them: never an internal
  # one, and never the instance whole. The walk follows a member whose type is a block as
  # deep as the types go; which members are public, and so how deep a path reaches, is
  # FbType.public/1's.
  defp in_block(type, at, [], _walked, _env), do: raise(ArgumentError, named_whole(at, type))

  defp in_block(type, at, [member | deeper], {walked, path}, env),
    do: member_at(FbType.member(type, member), type, at, {member, deeper}, {walked, path}, env)

  defp undeclared(head, tag, program),
    do:
      "#{shown_path(head)} is a program instance of #{quoted(program.name)}, which declares no #{quoted(tag)}" <>
        Declarations.suggest(tag, Enum.sort(Map.keys(program.tags)))

  defp named_whole(at, type),
    do:
      "#{shown_path(at)} is #{Declarations.instance_of(type)}: an access path names one of its " <>
        "members" <> example(at, FbType.public(type))

  defp member_at(:error, type, at, {member, _deeper}, _walked, _env) do
    names = Enum.map(FbType.public(type), & &1.name)
    base = base_of(member)

    raise(
      ArgumentError,
      no_member(Enum.find(type.members, &(&1.name == base)), type, {at, member}, names)
    )
  end

  # The path walked so far is kept reversed, so a path of any depth is read in time linear
  # in its depth.
  defp member_at(
         {:ok, %FbType.Member{type: %FbType{} = nested}},
         _type,
         at,
         {member, deeper},
         {walked, path},
         env
       ),
       do: in_block(nested, "#{at}.#{member}", deeper, {[member | walked], path}, env)

  defp member_at({:ok, _member}, _type, _at, {member, []}, {walked, _path}, env),
    do: walk(env, Enum.reverse([member | walked]))

  defp member_at({:ok, found}, _type, at, {member, _deeper}, {_walked, path}, _env),
    do:
      raise(
        ArgumentError,
        "#{shown_path(path)} goes too deep: #{shown_path(at <> "." <> member)} is #{Declarations.a_type(found.type)}, which has no members"
      )

  # A member's name without an element's subscripts, `lane_t` of `lane_t[2]`, as a block's
  # own `var` holding an array is named (M5-14).
  defp base_of(member), do: hd(:binary.split(member, "["))

  # A name the type gives a member but FbType.member/2 does not is a hidden one's, and the
  # path is told which: a built-in block's internal member, or a user block's own `var`,
  # hidden outside it (decision 33). Any other is no member at all.
  defp no_member(%FbType.Member{role: :internal}, _type, {at, member}, names),
    do:
      "#{shown_path(at <> "." <> member)} is internal to #{shown_path(at)}: " <>
        public_only(names)

  defp no_member(%FbType.Member{role: :local, name: member}, type, {at, _named}, names),
    do:
      "#{shown_path(at <> "." <> member)} is a `var` of #{quoted(type.name)}, hidden outside it: " <>
        public_only(names)

  defp no_member(nil, type, {at, member}, names),
    do:
      "#{shown_path(at <> "." <> member)} is not a member of #{shown_path(at)}, #{Declarations.instance_of(type)}" <>
        block_hint(Declarations.suggest(member, names, &"#{at}.#{&1}", "members"), names)

  defp public_only([]), do: "an access path reads only its public members, and it has none"

  defp public_only(names),
    do:
      "an access path reads only its public members, " <>
        Declarations.named(names, &"#{quoted(&1)}")

  # The member a read of the instance would mean: the first value the block sets, else the
  # first it is given. A user block may have neither (M2-5).
  defp example(at, members), do: example_of(Enum.sort_by(members, &(&1.role != :output)), at)

  defp example_of([%FbType.Member{name: name} | _], at),
    do: ", as in #{shown_path(at <> "." <> name)}"

  defp example_of([], _at), do: ", and it has none an access path reads"

  defp block_hint("", []), do: ": it has none an access path reads"

  defp block_hint("", names),
    do: ": its members are " <> Declarations.named(names, &"#{quoted(&1)}")

  defp block_hint(suggestion, _names), do: suggestion

  defp and_list([one]), do: one
  defp and_list(items), do: Enum.join(Enum.drop(items, -1), ", ") <> " and " <> List.last(items)

  # The evaluator (B5): private, so no logic runs past the checks above. A routine's rungs,
  # a program's or one run of a block's body, run in order, each over the env the one before
  # it left: the one rung loop (M3-5). Each rung starts with power, and `{power_flow, env}`
  # threads through its elements in order. The scan is read-only and the same for every
  # instruction of every rung of one call (M1-6).
  defp rungs([], env, _scan), do: closed(env)

  defp rungs([{:rung, elements} | rest], env, scan) do
    {_power_flow, env} = series(elements, {true, env}, scan)
    jumped(env, rest, scan)
  end

  # M3-5 (decisions 81, 82 and 104): a rung whose `jmp` was energised has recorded its label,
  # and once the whole rung has run, as IEC's rule 3 has it, the rungs after it are skipped up
  # to the one its label heads, which runs. The compiler gives every `jmp` a label on a later
  # rung of its routine, so a skip always ends at one. A skipped rung runs nothing, so all it
  # holds is frozen, as in a block whose `cal` is false: its outputs, its counters and
  # one-shots, and its timers, which catch up when next run, since `last` is stamped only
  # where a timer runs. The record is taken out of the env at once, so no state keeps one.
  defp jumped(%{@jump => label} = env, rest, scan),
    do: skipped(rest, label, Map.delete(env, @jump), scan)

  defp jumped(env, rest, scan), do: rungs(rest, env, scan)

  defp skipped([{:rung, [{:lbl, _, [{:label, _, label}]} | _]} | _] = rest, label, env, scan),
    do: rungs(rest, env, scan)

  # Decision 106: where the block list holds a memory of this routine, a skipped rung marks
  # each it keeps, so that the scan keeps it listed until its instruction runs.
  defp skipped([rung | rest], label, env, %Scan{ons_blocked: blocked} = scan)
       when map_size(blocked) > 0,
       do: skipped(rest, label, held(rung, env), scan)

  defp skipped([_rung | rest], label, env, scan), do: skipped(rest, label, env, scan)

  # A label no rung after the jump heads, which only a program built by hand can hold: the
  # rest of the routine is skipped.
  defp skipped([], _label, env, _scan), do: closed(env)

  # RV-6 (decision 352): a routine done, each array it opened built again with the elements
  # it wrote, once, and the record taken out, so that no state keeps one and an array is a
  # tuple of its sizes again wherever a routine is not running (values!/2, Logex.Array).
  defp closed(%{@open => open} = env),
    do:
      Enum.reduce(open, Map.delete(env, @open), fn {array, written}, env ->
        %{env | array => Logex.Array.put_all(:erlang.map_get(array, env), written)}
      end)

  defp closed(env), do: env

  # M3-5 (decision 106): each edge memory a skipped rung's instructions keep, marked
  # `@skipped` in the routine's record under `@ran`, where the tree would hold it: a
  # one-shot's storage bit by its name, a counter side's memory under its instance's name.
  # A mark the tree holds no memory for is never read (kept/4). A `cal` or a `tp` on the
  # rung records no run, so all its instance holds is kept.
  defp held(rung, env), do: Enum.reduce(Walk.instructions([rung]), env, &hold/2)

  defp hold({symbol, _, [{:name, _, bit} | _]}, env) when symbol in @one_shots,
    do: mark(env, [bit])

  defp hold({symbol, _, [{:bit, _, [_], _, _, _} = bit | _]}, env) when symbol in @one_shots,
    do: mark(env, [Walk.bit_name(bit)])

  defp hold({symbol, _, [{:bit, _, {:element, _, _, _, _}, _, _, _} = bit | _]}, env)
       when symbol in @one_shots,
       do: mark(env, [Walk.bit_name(bit)])

  defp hold({symbol, _, [{:element, _, _, _, _} = bit | _]}, env) when symbol in @one_shots,
    do: mark(env, [Walk.bit_name(bit)])

  defp hold({symbol, _, [{:name, _, name} | _]}, env) when is_map_key(@memories, symbol),
    do: mark(env, [name, Map.fetch!(@memories, symbol)])

  # M5-14 (decision 154): an element of an array of counters under its own name, `lane_c[1]`.
  defp hold({symbol, _, [{:element, _, _, _, name} | _]}, env)
       when is_map_key(@memories, symbol),
       do: mark(env, [name, Map.fetch!(@memories, symbol)])

  defp hold(_instruction, env), do: env

  defp mark(env, path),
    do: Map.put(env, @ran, put_path(as_map(Map.get(env, @ran)), path, @skipped))

  defp series(elements, acc, scan), do: Enum.reduce(elements, acc, &element(&1, &2, scan))

  # Every leg runs, from the power flowing into the group, with the env threading through
  # the legs in order, so a leg sees what an earlier one wrote. The group passes power if
  # any leg does: branches do not short-circuit.
  defp element({:branches, legs}, {power, env}, scan) do
    {powers, env} =
      Enum.map_reduce(legs, env, fn leg, env -> series(leg, {power, env}, scan) end)

    {Enum.any?(powers), env}
  end

  # M5-9 (decisions 153 and 160): an instruction whose bit's number, held in a tag, is
  # outside its word's bits when it reads or writes the bit does nothing: it writes nothing
  # and passes no power, the rest of the rung running on that power, and the scan finishes.
  # The read or write that meets the number throws it (bit_mask/3), an instruction's clause
  # never seeing it, and the fault is recorded in the routine's env under `@faults`, as a
  # zero divisor is, major, and placed when the routine is done (faulted/2, raised/4). The
  # catch is the instruction's own, so a body's instruction is caught in the body, and a
  # `cal` whose operand is out of range does nothing, its body's run dropped, as Logix's
  # JSR whose parameter is out of bounds aborts (1756-PM014O p.9).
  #
  # A catch costs a reduction, so only an instruction that may throw has one: one with such
  # a bit among its first three operands, all any instruction but `cal` has, told from the
  # rest by its clause's head, and every `cal`, whose formals are any number. Any other
  # instruction runs as it did before M5-9.
  #
  # M5-12 (decision 153): so for an element a tag subscripts, `weights[slot]`, whose
  # subscript is outside its dimension where it is read or written, and a bit of one, its
  # element's subscripts checked first, an instruction with one among its first three
  # operands told by its clause's head too, so that a program with none runs as before.
  defp element({_, _, [{:bit_at, _, _, _, _, _} | _]} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element({_, _, [_, {:bit_at, _, _, _, _, _} | _]} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element({_, _, [_, _, {:bit_at, _, _, _, _, _} | _]} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element({_, _, [{:element_at, _, _, _, _, _} | _]} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element({_, _, [_, {:element_at, _, _, _, _, _} | _]} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element({_, _, [_, _, {:element_at, _, _, _, _, _} | _]} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [{:bit, _, {:element_at, _, _, _, _, _}, _, _, _} | _]} = instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [_, {:bit, _, {:element_at, _, _, _, _, _}, _, _, _} | _]} = instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [_, _, {:bit, _, {:element_at, _, _, _, _, _}, _, _, _} | _]} = instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  # M5-14 (decision 154): so for a member of an element a tag subscripts, `lane_t[slot].dn`,
  # and a bit of one, told by their clauses' heads.
  defp element(
         {_, _, [{:member, _, {:element_at, _, _, _, _, _}, _} | _]} = instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [_, {:member, _, {:element_at, _, _, _, _, _}, _} | _]} = instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [_, _, {:member, _, {:element_at, _, _, _, _, _}, _} | _]} = instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [{:bit, _, {:member, _, {:element_at, _, _, _, _, _}, _}, _, _, _} | _]} =
           instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [_, {:bit, _, {:member, _, {:element_at, _, _, _, _, _}, _}, _, _, _} | _]} =
           instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(
         {_, _, [_, _, {:bit, _, {:member, _, {:element_at, _, _, _, _, _}, _}, _, _, _} | _]} =
           instruction,
         acc,
         scan
       ) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element({:cal, _, _} = instruction, acc, scan) do
    evaluate(instruction, acc, scan)
  catch
    :throw, {@out_of_range, kind, read} -> out_of_range(instruction, acc, {kind, read})
  end

  defp element(instruction, acc, scan), do: evaluate(instruction, acc, scan)

  defp out_of_range({symbol, line, _operands}, {_power, env}, {kind, read}),
    do:
      {false,
       Map.put(env, @faults, [{kind, symbol, line, read} | as_list(Map.get(env, @faults))])}

  # One instruction: `(instruction, {power_flow, env}, %Scan{})` to `{power_flow, env}`, a
  # clause for an energised rung and one for a de-energised one (CLAUDE.md). An operand is
  # `{:name, _, tag}`, `{:int_lit, _, value}` or, since M1-6, `{:member, _, path}`, and since
  # decision 202 a literal with its spelling, `{:int_lit, _, value, spelling}`; read/2 takes
  # each and write/3 every tag, so no instruction clause cares which it got.
  defp evaluate({:xic, _, [operand]}, {true, env}, _scan) do
    {closed?(read(env, operand)), env}
  end

  defp evaluate({:xic, _, _}, {false, env}, _scan) do
    {false, env}
  end

  defp evaluate({:xio, _, [operand]}, {true, env}, _scan) do
    {not closed?(read(env, operand)), env}
  end

  defp evaluate({:xio, _, _}, {false, env}, _scan) do
    {false, env}
  end

  defp evaluate({:ote, _, [operand]}, {true, env}, _scan) do
    {true, write(env, operand, 1)}
  end

  defp evaluate({:ote, _, [operand]}, {false, env}, _scan) do
    {false, write(env, operand, 0)}
  end

  defp evaluate({:otl, _, [operand]}, {true, env}, _scan) do
    {true, write(env, operand, 1)}
  end

  defp evaluate({:otl, _, _}, {false, env}, _scan) do
    {false, env}
  end

  defp evaluate({:otu, _, [operand]}, {true, env}, _scan) do
    {true, write(env, operand, 0)}
  end

  defp evaluate({:otu, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # M5-10 (decision 150): a `move` into a real writes the real's nearest value, an integer
  # widened into it and a real literal rounded to a single, which a routine's `reals` names
  # (`Logex.Program`); a routine of no real, `reals` nil, matches the first clause and moves
  # as it did before reals.
  defp evaluate({:move, _, [source, destination]}, {true, env}, %Scan{reals: nil}) do
    {true, write(env, destination, read(env, source))}
  end

  defp evaluate({:move, _, [source, destination]}, {true, env}, %Scan{reals: reals}) do
    {true, write(env, destination, as_real(real_of(destination, reals), read(env, source)))}
  end

  defp evaluate({:move, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # The one-shot on the rung condition (docs/naming.md, `ons`): power for the one scan in
  # which the power reaching it rises. The storage bit holds the power it received last
  # scan, read as a contact reads a bit. On an instance's first scan it passes none,
  # whatever the storage bit holds: the conventional ONS's "set to true to prevent an
  # invalid trigger during the first scan", read from the scan rather than set by a
  # prescan (PLAN.md M1-6, decision 3). One whose bit is in `scan.ons_blocked` passes none
  # in the same way, on the scan after an online edit's switch that runs it (OE-1,
  # decision 32): it still writes its bit, which the edit never does, so no rung that
  # reads the bit sees a write that no logic made.
  defp evaluate({:ons, _, [storage]}, {true, env}, %Scan{first: first, ons_blocked: blocked}) do
    {not first and not blocked?(storage, blocked) and not closed?(read(env, storage)),
     write(env, storage, 1)}
  end

  defp evaluate({:ons, _, [storage]}, {false, env}, _scan) do
    {false, write(env, storage, 0)}
  end

  # M3-4: the pulse coils (docs/naming.md, `osr` and `osf`; decisions 80, 100 to 102), IEC's
  # transition-sensing coils in the conventional set's form: the storage bit holds the power
  # the coil received at its last run, read as a contact reads a bit, as an `ons`'s does,
  # and the pulse bit is set for the one run on which that power rises, for `osr`, or falls,
  # for `osf`, and cleared at every other, IEC's variable "ON from one evaluation of this
  # element to the next". Never on an instance's first scan, nor where an online edit's
  # block list holds the storage bit, as for `ons` (decisions 21 and 69). Each run writes
  # the pulse bit, then the storage bit, and passes on the power it received, IEC's "always
  # copied to the right link". `osf`'s edge is seen by its de-energised run.
  defp evaluate({:osr, _, [storage, pulse]}, {true, env}, %Scan{} = scan) do
    rose = edge?(storage, scan) and not closed?(read(env, storage))
    {true, env |> write(pulse, one(rose)) |> write(storage, 1)}
  end

  defp evaluate({:osr, _, [storage, pulse]}, {false, env}, _scan) do
    {false, env |> write(pulse, 0) |> write(storage, 0)}
  end

  defp evaluate({:osf, _, [storage, pulse]}, {true, env}, _scan) do
    {true, env |> write(pulse, 0) |> write(storage, 1)}
  end

  defp evaluate({:osf, _, [storage, pulse]}, {false, env}, %Scan{} = scan) do
    fell = edge?(storage, scan) and closed?(read(env, storage))
    {false, env |> write(pulse, one(fell)) |> write(storage, 0)}
  end

  # The six comparisons (docs/naming.md, `eq` to `ge`) are input instructions, as a contact
  # is: energised, power is the comparison of the first operand with the second, `lt a b`
  # reading a < b; de-energised, no power. Neither writes anything. The two may be of any
  # integer types, compared by value on Elixir's integers, so a signed -1 is less than an
  # unsigned 0 (decision 147), two bit strings compared as unsigned (decision 208), and
  # reals compared by value too, a float beside a float or beside an integer of a type that
  # widens into its real (decision 147).
  defp evaluate({op, _, [a, b]}, {true, env}, _scan) when op in @comparisons do
    {compare(op, read(env, a), read(env, b)), env}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when op in @comparisons do
    {false, env}
  end

  # M3-3: `add`, `sub` and `mul` (docs/naming.md; IEC's ADD, SUB and MUL; decisions 98 and
  # 146). Rung power is IEC's EN, and the power out its ENO. Energised, both sources are
  # read, the result computed exactly, on Elixir's integers, and wrapped into the
  # destination's type, its low bits kept, in two's complement for a signed type (M5-2,
  # superseding decision 77's saturation; since M5-4 every width, the type type_at/2 finds,
  # decision 147), then written: the power out is true, or false on the scan where the
  # result left the type, 2147483647 + 1 giving -2147483648 in a dint and 127 + 1 -128 in an
  # sint, with no fault, so no value outside its type ever reaches a state. The sources are read before the write, so the destination may be
  # one of them, `add total flow total`. De-energised, nothing is written and no
  # power passes, as `move`. No source a hand-built env holds outside its type reaches a
  # scan, nor since decision 173 one that is no integer: the state is refused where it is
  # handed in (decision 171), superseding M5-2's provisional reading, computed exactly and
  # then wrapped; nor since decision 184 an instance that is no map, nor since decision
  # 182 a program whose destination has no integer type.
  defp evaluate({op, line, [a, b, destination]}, {true, env}, scan) when op in @sums do
    {power, value} =
      wrapped(
        type_at({op, line}, destination, scan),
        sum(op, number(read(env, a)), number(read(env, b)))
      )

    {power, write(env, destination, value)}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when op in @sums do
    {false, env}
  end

  # M3-3: `div` and `mod` (docs/naming.md; IEC's DIV and MOD; decisions 78, 98 and 146).
  # Energised, `div` writes the quotient truncated toward zero, IEC's 7/3 = 2 and
  # (-7)/3 = -2, and `mod` the remainder, IEC's IN1 - (IN1/IN2)*IN2, whose sign is the
  # dividend's: Elixir's `div/2` and `rem/2`. A zero divisor writes 0 and passes no power
  # (decision 78). The one quotient outside its type, a signed type's minimum by -1,
  # -2147483648 / -1 in a dint, wraps to that minimum with no power and no fault, as
  # `add`'s sum does (decision 146); a remainder always fits. The power out is otherwise true. De-energised, nothing is
  # written and no power passes.
  defp evaluate({op, line, [a, b, destination]}, {true, env}, scan) when op in @divisions do
    divided({op, line}, number(read(env, a)), number(read(env, b)), {destination, scan}, env)
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when op in @divisions do
    {false, env}
  end

  # M3-3: `neg` and `abs` (docs/naming.md; the vendors' NEG and IEC's ABS; decisions 98 and
  # 146). Energised, `neg` writes 0 - a and `abs` a's absolute value, wrapped into the
  # destination's type: its minimum alone has no positive twin, so each gives that minimum
  # itself, -2147483648 in a dint, with no power on that scan; the power out is otherwise true. De-energised, nothing is
  # written and no power passes.
  defp evaluate({op, line, [a, destination]}, {true, env}, scan) when op in @signs do
    {power, value} =
      wrapped(type_at({op, line}, destination, scan), signed(op, number(read(env, a))))

    {power, write(env, destination, value)}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when op in @signs do
    {false, env}
  end

  # M5-3: the integer conversions, `dint_to_int src dst` and the rest (docs/naming.md's
  # family stanza; IEC's typed `<FROM>_TO_<TO>`; decisions 146 and 148). Rung power is IEC's
  # EN and the power out its ENO. Energised, the source is read and written into the
  # destination, the type the mnemonic names, where it fits, with power; where it does not,
  # its low bits are kept, two's complement for a signed type, `dint_to_sint` of 129 giving
  # -127, as an arithmetic result is wrapped, and on that scan no power passes, with no
  # fault. A source reaches it as arithmetic's does, inside its type (decisions 171 and 173).
  # De-energised, nothing is written and no power passes, as `move`.
  defp evaluate({op, _, [source, destination]}, {true, env}, _scan)
       when is_map_key(@conversions, op) do
    {power, value} = wrapped(:erlang.map_get(op, @conversions), integer(read(env, source)))
    {power, write(env, destination, value)}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when is_map_key(@conversions, op) do
    {false, env}
  end

  # M5-8: the 76 bit-string conversions, `byte_to_word`, `word_to_int`, `int_to_word` and
  # the rest (docs/naming.md's two family stanzas; IEC's Tables 24 and 25; decision 148),
  # each a binary transfer, never a sign extension: energised, the source's bits in its
  # `from` type's width, its two's-complement pattern for an integer, are stored into the
  # rightmost bits of the destination, 0 filling on the left where it is wider and the
  # rightmost bits kept where it is narrower, a signed destination reading its top bit as
  # the sign: `int_to_dword` of -1 is 16#0000ffff and `word_to_int` of 16#ffff -1. A binary
  # transfer is defined for every value, so its power out is its power in (provisional).
  # De-energised, nothing is written and no power passes, as `move`.
  defp evaluate({op, _, [source, destination]}, {true, env}, _scan)
       when is_map_key(@transfers, op) do
    {from, to} = :erlang.map_get(op, @transfers)
    pattern = low(:unsigned, from, integer(read(env, source)))
    {true, write(env, destination, transfer(to, pattern))}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when is_map_key(@transfers, op) do
    {false, env}
  end

  # M5-10: the 34 real conversions (docs/naming.md's `real_to_int` family stanza; IEC's
  # typed `<FROM>_TO_<TO>`, Ed 3 Tables 22 and 23; decisions 148, 150 and 161). Energised,
  # a real into an integer type is rounded to the nearest, a tie to the even neighbour, and
  # wrapped into the type where it does not fit, its low bits kept, with no power and no
  # fault: `real_to_int` of 2.5 is 2 and of 40000.7 -25535; anything into a real is the
  # real's nearest value, an integer rounded once, a real past a `real`'s range saturated
  # with no power. De-energised, nothing is written and no power passes.
  defp evaluate({op, _, [source, destination]}, {true, env}, _scan)
       when is_map_key(@real_conversions, op) do
    {power, value} = converted(:erlang.map_get(op, @real_conversions), number(read(env, source)))
    {power, write(env, destination, value)}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when is_map_key(@real_conversions, op) do
    {false, env}
  end

  # M5-10: the 16 truncations, `real_trunc_int` and the rest (docs/naming.md's
  # `real_trunc_int` family stanza; IEC's Table 22 feature 2b; decisions 161 and 162):
  # energised, the source's fraction dropped, toward zero, `real_trunc_int` of -1.6 giving
  # -1, and wrapped where the whole part does not fit, with no power and no fault, 40000.7
  # giving -25536. De-energised, nothing is written and no power passes.
  defp evaluate({op, _, [source, destination]}, {true, env}, _scan)
       when is_map_key(@truncations, op) do
    {power, value} = wrapped(:erlang.map_get(op, @truncations), trunc(number(read(env, source))))
    {power, write(env, destination, value)}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when is_map_key(@truncations, op) do
    {false, env}
  end

  # M5-10: `sqrt` (docs/naming.md; IEC's SQRT, Ed 3 Table 28; decisions 79 and 164).
  # Energised, the source is read, a number, and its root computed in the destination's
  # type, a real's, rounded to it, with power; a negative source writes 0.0, passes no power
  # and raises the minor fault `:negative_sqrt`, recorded in the routine's env as a zero
  # divisor is, with the value read, the source checked before the BEAM's root is called,
  # which would raise. `-0.0` is no value a state holds, so a source is never one.
  # De-energised, nothing is written and no power passes.
  defp evaluate({:sqrt, line, [source, destination]}, {true, env}, scan) do
    rooted({:sqrt, line}, number(read(env, source)), {destination, scan}, env)
  end

  defp evaluate({:sqrt, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # M5-8: `and`, `or` and `xor` (docs/naming.md; IEC's Table 31; decision 155), on bit
  # strings and integers alike. Energised, both sources are read, each a value of the
  # destination's type or of one Figure 11 widens into it (decision 147), and the bitwise
  # function of their two's-complement patterns is written in the destination's type,
  # `bits_at/3`'s, which keeps every bit the two sources have there; it cannot fail, so the
  # power out is the power in. De-energised, nothing is written and no power passes.
  defp evaluate({op, line, [a, b, destination]}, {true, env}, scan) when op in @bitwise do
    value = bitwise(op, integer(read(env, a)), integer(read(env, b)))
    {true, write(env, destination, transfer(bits_at({op, line}, destination, scan), value))}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when op in @bitwise do
    {false, env}
  end

  # M5-8: `not` (IEC's NOT): each bit of the source inverted, so `not` of a byte
  # 2#0000_1111 is 2#1111_0000 and of an int 0 is -1. Since decision 214 it computes in its
  # source's type, IEC's typing of NOT, whose result is its input's type, and the result is
  # then widened into the destination by Figure 11, by value: `not` of a bool 1 into a
  # `word` is 16#0000, of a byte 16#0f into a word 16#00f0, and of a usint 5 into an int
  # 250; a signed source, sign-extended, gives what the destination's width would.
  defp evaluate({:not, line, [source, destination]}, {true, env}, scan) do
    type = bits_at({:not, line}, destination, scan)
    value = Bitwise.bnot(integer(read(env, source)))
    {true, write(env, destination, widened(source_bits(source, type, scan), type, value))}
  end

  defp evaluate({:not, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # M5-8: `shl`, `shr`, `rol` and `ror` (IEC's Table 30; decision 165). Energised, the
  # source's bits in its own type's width, its two's-complement pattern for an integer,
  # are shifted by the count, 0 filling the end left empty, so `shr` of an int -2 by 1
  # gives 32767, or rotated, circular within the width, the count taken modulo the width;
  # a shift of the width or more gives 0. Since decision 214 the width is the source's,
  # IEC's typing, whose OUT is IN's type, and the result is then widened into the
  # destination by value, so `rol` of a byte into a word rotates within 8 bits; a literal
  # source, judged by its slot, shifts in the destination's width. Each passes its power
  # in, but for a count that is negative when the rung runs, which writes the source
  # unshifted and passes no power, with no fault. De-energised, nothing is written and no
  # power passes.
  defp evaluate({op, line, [source, count, destination]}, {true, env}, scan)
       when op in @shifts do
    type = bits_at({op, line}, destination, scan)
    from = source_bits(source, type, scan)
    width = Declarations.width(from)
    pattern = low(:unsigned, width, integer(read(env, source)))
    {power, value} = shifted(op, pattern, integer(read(env, count)), width)
    {power, write(env, destination, widened(from, type, value))}
  end

  defp evaluate({op, _, _}, {false, env}, _scan) when op in @shifts do
    {false, env}
  end

  # The on-delay timer (docs/naming.md, `ton`; docs/organisation.md §4.6). Rung power is
  # its IN. `last` is the time this `ton` last ran, energised or not (decision 5), and
  # energised, `.acc` gains `now - last`, unless `.en` shows it was not already enabled:
  # timing starts at the scan that first sees the rung true, which adds nothing. `.acc`
  # stays in 0..max(.pre, 0), so it never leaves a dint however long the gap, and `.dn` is
  # set when it gets there. De-energised, `.acc .dn .tt .en` go to 0. `last` changes only
  # here, so a timer that does not run (a frozen function block, M2-5) catches up when it
  # next does. Since M5-6 a long timer, a `ton_ltime`, gains 1,000,000 ns of `.acc` for each
  # millisecond, by its unit, and every timer below so too (unit/3, decision 197). The
  # preset operand is not read: it is the timer's starting `.pre`, and logic
  # may have written another. Nothing may follow a `ton` on its path (Logex.Compiler), so
  # the power each clause hands on is never read; which it should be is not settled.
  defp evaluate(
         {:ton, _, [timer, _preset]},
         {true, env},
         %Scan{now: now, units: nil}
       ) do
    {true, write(env, timer, timing(as_map(read(env, timer)), now, 1))}
  end

  defp evaluate({:ton, line, [timer, _preset]}, {true, env}, scan) do
    {true,
     write(
       env,
       timer,
       timing(as_map(read(env, timer)), scan.now, unit(timer, scan, {:ton, line}))
     )}
  end

  defp evaluate({:ton, _, [timer, _preset]}, {false, env}, %Scan{now: now}) do
    {false, write(env, timer, reset(as_map(read(env, timer)), now))}
  end

  # M3-2: the off-delay timer (docs/naming.md, `tof`; IEC's TOF). Rung power is its IN.
  # Energised, `.dn` and `.en` are set and `.acc` and `.tt` go to 0. De-energised, the run
  # after an energised one (`.en` 1) starts the delay, adding nothing, and each run while it
  # runs (`.tt` 1) adds `now - last`, as a `ton`'s energised run does, `.acc` staying in
  # 0..max(.pre, 0); at the limit `.dn` and `.tt` go to 0, so with a preset of 0 `.dn` drops
  # on the falling edge's own scan. Otherwise it is at rest: `.dn` and `.tt` 0, and `.acc`
  # where the delay left it. `.en` is 0 on every de-energised run, and `last` is stamped on
  # every run, so a `tof` a frozen block holds catches up when it next runs (decision 8).
  # Its falling edge is read from `.en`, and no first scan sees one (decisions 69 and 93):
  # a fresh instance and a cold restart put `.en` at 0, and since decision 385 (the
  # maintainer, 2026-11-01) a warm restart and a start from an image put every retained
  # `tof` held on and not timing, `.en` 1 and `.tt` 0, at rest themselves, `.dn`, `.tt` and
  # `.en` 0 and `.acc` kept, wherever it sits, on a rung a jump skips or in a block whose
  # `cal` is false among them (`rebased_built_in/3`), so a retained `tof` held on at the
  # outage stays off and no fan starts with nobody pressing anything, as a first scan's own
  # clauses had it since decision 349 for the `tof`s that scan ran; one already in its delay
  # at the outage, `.tt` 1, resumes it when it next runs, its `last` at the restart's `now`
  # (decision 273). A scan pays nothing for it: it reads no `first`. Nothing may follow it
  # on its path (decision 73).
  defp evaluate({:tof, _, [timer, _preset]}, {true, env}, %Scan{now: now}) do
    {true, write(env, timer, held_on(as_map(read(env, timer)), now))}
  end

  defp evaluate({:tof, _, [timer, _preset]}, {false, env}, %Scan{now: now, units: nil}) do
    {false, write(env, timer, off_delay(as_map(read(env, timer)), now, 1))}
  end

  defp evaluate({:tof, line, [timer, _preset]}, {false, env}, scan) do
    {false,
     write(
       env,
       timer,
       off_delay(as_map(read(env, timer)), scan.now, unit(timer, scan, {:tof, line}))
     )}
  end

  # M3-2: the pulse timer (docs/naming.md, `tp`; IEC's TP; decisions 74, 75 and 94). Rung
  # power is its IN. A rising edge, `.en` 0 from its last run, never on the instance's first
  # scan nor where the edit's block list holds `.en`, starts the pulse: `.tt` set and `.acc`
  # at 0, adding nothing. While `.tt` is set each run adds `now - last`, its rung true or
  # false, `.acc` staying in 0..max(.pre, 0), and an edge starts nothing; at the limit `.tt`
  # drops, and `.dn` is set where the rung is true, or `.dn` and `.acc` go to 0 where it is
  # false. Otherwise, energised it keeps `.dn` and `.acc`, so `.dn` holds while the rung does
  # after a pulse, and de-energised both go to 0. `.en` takes the rung's power and `last` is
  # stamped on every run. The run is recorded as a counter's is, so that the scan keeps no
  # block of a memory whose instruction ran (decision 87). Nothing may follow it on its path
  # (decision 73).
  defp evaluate(
         {:tp, _, [timer, _preset]},
         {true, env},
         %Scan{now: now, units: nil} = scan
       ) do
    {true, pulsed(env, timer, {true, now}, scan, 1)}
  end

  defp evaluate({:tp, line, [timer, _preset]}, {true, env}, scan) do
    {true, pulsed(env, timer, {true, scan.now}, scan, unit(timer, scan, {:tp, line}))}
  end

  defp evaluate(
         {:tp, _, [timer, _preset]},
         {false, env},
         %Scan{now: now, units: nil} = scan
       ) do
    {false, pulsed(env, timer, {false, now}, scan, 1)}
  end

  defp evaluate({:tp, line, [timer, _preset]}, {false, env}, scan) do
    {false, pulsed(env, timer, {false, scan.now}, scan, unit(timer, scan, {:tp, line}))}
  end

  # M3-2: the retentive timer (docs/naming.md, `rto`; the conventional RTO; decisions 76, 90
  # and 95). Rung power is its IN. Where its reset `r` is 1 when it runs, `.acc`, `.dn` and
  # `.tt` go to 0 and no time is added, whatever the rung, `.en` taking the rung's power.
  # Otherwise, energised, it runs as a `ton` does; de-energised, `.en` and `.tt` go to 0 and
  # `.acc` and `.dn` are kept, so its time adds up across the rung's drops. `last` is stamped
  # on every run, and `r` is kept as logic left it. A fresh instance and a cold restart put
  # it at 0, as they put every tag (decision 76); a warm restart, or a start from an image,
  # keeps a retained one's `.acc` and `.dn`, its `last` the instance's `now`, so the outage
  # adds no time (decisions 271, 273 and 277). Nothing may follow it on its path (decision
  # 73).
  defp evaluate(
         {:rto, _, [timer, _preset]},
         {true, env},
         %Scan{now: now, units: nil}
       ) do
    {true, write(env, timer, retained(as_map(read(env, timer)), true, now, 1))}
  end

  defp evaluate({:rto, line, [timer, _preset]}, {true, env}, scan) do
    {true,
     write(
       env,
       timer,
       retained(as_map(read(env, timer)), true, scan.now, unit(timer, scan, {:rto, line}))
     )}
  end

  defp evaluate(
         {:rto, _, [timer, _preset]},
         {false, env},
         %Scan{now: now, units: nil}
       ) do
    {false, write(env, timer, retained(as_map(read(env, timer)), false, now, 1))}
  end

  defp evaluate({:rto, line, [timer, _preset]}, {false, env}, scan) do
    {false,
     write(
       env,
       timer,
       retained(as_map(read(env, timer)), false, scan.now, unit(timer, scan, {:rto, line}))
     )}
  end

  # M3-1: IEC's counters (docs/naming.md, `ctu`, `ctd` and `ctud`; decisions 67 to 71 and
  # 84 to 86). Rung power is the count input of the side the mnemonic names, `cu` for a
  # `ctu` and `cd` for a `ctd`, and each run is IEC's body for that side, over the
  # instance's type, which the routine's tag table names: on a `ctu` or a `ctud`, `r` puts
  # `cv` to 0; else on a `ctd` or a `ctud`, `ld` puts it to `pv`; either clears the flags;
  # otherwise a rising edge of the side's input, its edge memory 0 from its last run,
  # counts, never on the instance's first scan nor where the edit's block list holds the
  # memory (decision 87), stopping at its type's limits, a dint's or since M5-5 a typed
  # counter's, `ctu_int`'s 32767 (decision 158), with `ov` or `un` set, which stays
  # until a reset or load. The memory then takes the rung's power, a reset or load keeping
  # it as IEC's R_TRIG does (decision 70), and the outputs are set from `cv`. The preset
  # operand is not read: it is the instance's starting `pv`. Nothing may follow a counter on
  # its path (decision 73), so the power each clause hands on is never read.
  defp evaluate({:ctu, _, [counter, _preset]}, {true, env}, scan) do
    {true, counted(env, counter, {:up, true}, scan)}
  end

  defp evaluate({:ctu, _, [counter, _preset]}, {false, env}, scan) do
    {false, counted(env, counter, {:up, false}, scan)}
  end

  defp evaluate({:ctd, _, [counter, _preset]}, {true, env}, scan) do
    {true, counted(env, counter, {:down, true}, scan)}
  end

  defp evaluate({:ctd, _, [counter, _preset]}, {false, env}, scan) do
    {false, counted(env, counter, {:down, false}, scan)}
  end

  # M3-5: the forward jump (docs/naming.md, `jmp`; IEC's jump, Ed 2 §4.1.4 Table 58;
  # decisions 81, 82 and 104). Energised, it records its label for the rung loop, which skips
  # the rungs after this one up to the one the label heads once this rung is done, IEC's rule
  # 3 (Ed 2 §4.1.3), and it passes on the power it receives, so anything may follow it.
  # De-energised, nothing, and no power passes. The compiler gives a rung one `jmp`, and every
  # `jmp` a label on a later rung of its routine (rungs/3).
  defp evaluate({:jmp, _, [{:label, _, label}]}, {true, env}, _scan) do
    {true, Map.put(env, @jump, label)}
  end

  defp evaluate({:jmp, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # M3-5: the label (docs/naming.md, `lbl`; IEC's network label, Ed 2 §4.1.2), first on the
  # rung it names, where a skip ends (rungs/3): it passes on what it receives, always its
  # rung's power, and does nothing else.
  defp evaluate({:lbl, _, _}, {true, env}, _scan) do
    {true, env}
  end

  defp evaluate({:lbl, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # M2-5: `cal` runs an instance of a user function block (docs/organisation.md §4.3).
  # Rung power is its EN, and its ENO is the power out. Energised, each var_input operand
  # is read into the instance, the block's body runs over the instance's own map, with the
  # scan narrowed to it (its type's tag table and its own tree of blocked one-shots, `now`,
  # `first` and the block types the program's), and each var_output is written to its
  # operand. An instance's tag names its type, `{:block, name}`, which the scan's `blocks`
  # holds: the program's one table, which holds every type at any depth (decision 53).
  # De-energised, nothing (decision 12): nothing is copied in, the body does not run and
  # nothing is written out, so the instance and every tag its outputs name keep their
  # values. A timer inside keeps its `.en` and `last` and catches up when the block next
  # runs (decision 8), and an `ons`, `osr` or `osf` inside keeps its storage bit, at its
  # declared value until the body first runs, so a block that first runs after the
  # program's first scan can fire one on its first run: an `ons` or an `osr` whose rung is
  # true there, and an `osf` whose storage bit is declared 1 on a false rung, a fall that
  # never happened (decision 102).
  defp evaluate(
         {:cal, _, [{:name, _, instance} | operands]},
         {true, env},
         %Scan{tags: tags, blocks: blocks} = scan
       ),
       do: {true, called(typed(Map.get(tags, instance), blocks), instance, operands, env, scan)}

  # M5-14 (decision 154): a `cal` of an element of an array of user blocks runs that element
  # alone, by its name, `lanes[2]`, as an instance of its array's elements' type: its body's
  # blocked one-shots are those under its name, its run is recorded under it and its faults
  # are placed at it.
  defp evaluate(
         {:cal, _, [{:element, _, array, _index, name} = element | operands]},
         {true, env},
         %Scan{tags: tags, blocks: blocks} = scan
       ),
       do:
         {true,
          called(
            typed(elements_of(Map.get(tags, array)), blocks),
            {name, element},
            operands,
            env,
            scan
          )}

  defp evaluate({:cal, _, _}, {false, env}, _scan) do
    {false, env}
  end

  # The block list names storage bits, and a storage bit is a declared bool of the routine
  # running, always a `{:name, _, bit}`: the compiler refuses an `ons`, an `osr` or an `osf`
  # on a member, a counter's `r` or `ld`, the only bool members logic may write (M3-1,
  # M3-4). One on a member, which only a program built by hand can hold, is never blocked.
  # A counter's edge memory is blocked by its own instruction (counted/4). A bit inside an
  # instance is in the tree under the instance's name, which a `cal` hands its body (M2-5);
  # a storage bit is never named as an instance of its routine is.
  defp blocked?({:name, _, bit}, blocked), do: is_map_key(blocked, bit)
  defp blocked?({:member, _, _path}, _blocked), do: false

  # M5-8: a bit of a tag, `status.3`, is a leaf of the tree under its path, as a bool is
  # under its name; with no block its name is never made.
  defp blocked?({:bit, _, [_], _, _, _}, blocked) when map_size(blocked) == 0, do: false

  defp blocked?({:bit, _, [_], _, _, _} = bit, blocked),
    do: is_map_key(blocked, Walk.bit_name(bit))

  # Decision 221: so is a bit of an element, `faults[2].3`, by its name.
  defp blocked?({:bit, _, {:element, _, _, _, _}, _, _, _}, blocked) when map_size(blocked) == 0,
    do: false

  defp blocked?({:bit, _, {:element, _, _, _, _}, _, _, _} = bit, blocked),
    do: is_map_key(blocked, Walk.bit_name(bit))

  defp blocked?({:bit, _, _member, _, _, _}, _blocked), do: false

  # M5-11 (decision 154): an element kept as a storage bit, `edge[2]`, a leaf of the tree by
  # its name, its subscripts by value; with no block its name is never made.
  defp blocked?({:element, _, _, _, _}, blocked) when map_size(blocked) == 0, do: false

  defp blocked?({:element, _, _, _, _} = bit, blocked),
    do: is_map_key(blocked, Walk.bit_name(bit))

  # M3-4: whether a pulse coil may see an edge on this scan: not on a first scan, nor where
  # its storage bit is blocked, as an `ons` passes no power then.
  defp edge?(storage, %Scan{first: first, ons_blocked: blocked}),
    do: not first and not blocked?(storage, blocked)

  # The type of an instance a `cal` runs: the one its tag names, or a tag's own in a program
  # built by hand. A name the program's blocks lack, which only a program built by hand can
  # give, is no type, and nothing runs.
  defp typed(%Tag{type: {:block, name}} = tag, %{} = blocks),
    do: %{tag | type: Map.get(blocks, name)}

  # M5-14: an array of instances of a user block so, `{:array, {:block, name}, dims}`.
  defp typed(%Tag{type: {:array, {:block, name}, dims}} = tag, %{} = blocks),
    do: %{tag | type: {:array, Map.get(blocks, name), dims}}

  defp typed(tag, _blocks), do: tag

  # M5-14: an element of an array of instances as a tag of its elements' type, `{:block,
  # name}` among them, or nil where its array is none.
  defp elements_of(%Tag{type: {:array, type, _dims}} = tag), do: %{tag | type: type}
  defp elements_of(_no_array), do: nil

  # A `cal` of an instance its routine's table holds as a user block's. A program built by
  # hand may name one its table lacks, or one of another type: nothing runs, as nothing runs
  # for a hand-built env a `ton` finds no timer in.
  # M5-14 (decision 154): an element of an array of user blocks, `{name, element}`, its
  # state read from its array and written back into it, every other element kept, as a
  # `cal` of an instance reads and writes its tag.
  defp called(
         %Tag{
           type:
             %FbType{
               body: %Program{rungs: rungs, tags: own, file: file, units: units, reals: own_reals}
             } = type
         },
         {instance, element},
         operands,
         env,
         %Scan{ons_blocked: blocked} = scan
       ) do
    [_instance | formals] = FbType.signature(type)
    slots = Enum.zip(formals, operands)
    state = Enum.reduce(slots, members_of(read(env, element)), &copy_in(&1, &2, env))
    inner = as_map(Map.get(blocked, instance))
    body = %{scan | tags: own, ons_blocked: inner, units: units, reals: own_reals}
    {state, env} = ran(instance, rungs(rungs, state, body), env)
    {state, env} = raised(Map.pop(state, @faults, []), instance, file, env)
    Enum.reduce(slots, write(env, element, state), &copy_out(&1, &2, state, scan.reals))
  end

  defp called(
         %Tag{
           type:
             %FbType{
               body: %Program{rungs: rungs, tags: own, file: file, units: units, reals: own_reals}
             } = type
         },
         instance,
         operands,
         env,
         %Scan{ons_blocked: blocked} = scan
       ) do
    [_instance | formals] = FbType.signature(type)
    slots = Enum.zip(formals, operands)
    state = Enum.reduce(slots, members_of(Map.get(env, instance)), &copy_in(&1, &2, env))
    inner = as_map(Map.get(blocked, instance))
    body = %{scan | tags: own, ons_blocked: inner, units: units, reals: own_reals}
    {state, env} = ran(instance, rungs(rungs, state, body), env)
    {state, env} = raised(Map.pop(state, @faults, []), instance, file, env)
    Enum.reduce(slots, Map.put(env, instance, state), &copy_out(&1, &2, state, scan.reals))
  end

  defp called(_not_a_block, _instance, _operands, env, _scan), do: env

  # The map a body runs over: its instance's members. One a hand-built env left holding a
  # record of the runtime's own, which no member can be, has it dropped, so the body runs
  # as its text says, every member
  # it holds inside its type (decisions 171 and 173), and a block's instance is a value
  # (M3-5's review).
  defp members_of(instance), do: Map.drop(as_map(instance), @own_keys)

  # M2-5: an instance records that its body ran, with what its own body's `cal`s recorded,
  # so that the scan keeps the blocked bits of those that did not.
  defp ran(instance, state, env) do
    {nested, state} = recorded(state)
    {state, Map.put(env, @ran, Map.put(as_map(Map.get(env, @ran)), instance, nested))}
  end

  # M3-3 (decision 99): the faults a body's scan met, taken out of its instance's map, so
  # no state keeps one, and onto the routine's that ran it, newest first, each placed a
  # level down, at the instance, in the body's file. A body that met none adds nothing.
  defp raised({[], state}, _instance, _file, env), do: {state, env}

  defp raised({faults, state}, instance, file, env) do
    placed = Enum.flat_map(as_list(faults), &placed(&1, instance, file))
    {state, Map.put(env, @faults, placed ++ as_list(Map.get(env, @faults)))}
  end

  # M2-5: a `cal`'s copy-in and copy-out, by the formal each operand fills.
  # M5-10 (decisions 150 and 159): a formal that is a real takes its operand's nearest value,
  # an integer widened into it, and an operand that is a real takes its formal's, by the
  # routine's `reals`, nil for a routine of none, which copies as it did before reals.
  defp copy_in({{{:value, type}, %Member{name: name}}, operand}, state, env)
       when type in @reals,
       do: Map.put(state, name, as_real(type, read(env, operand)))

  defp copy_in({{{:value, _}, %Member{name: name}}, operand}, state, env),
    do: Map.put(state, name, read(env, operand))

  defp copy_in(_output, state, _env), do: state

  defp copy_out({{{:write, _}, %Member{name: name}}, operand}, env, state, nil),
    do: write(env, operand, Map.get(state, name, 0))

  defp copy_out({{{:write, _}, %Member{name: name}}, operand}, env, state, reals),
    do: write(env, operand, as_real(real_of(operand, reals), Map.get(state, name, 0)))

  defp copy_out(_input, env, _state, _reals), do: env

  # M3-1: one run of a counter's side. Its kind is its tag's type in the routine's table;
  # an instance a program built by hand holds no tag for counts as the mnemonic's own. The
  # compiler names a counter only whole, `{:name, _, counter}`. Its
  # edge memory is blocked where the edit's block list names it, `boxes.cu` under the
  # counter's name in the tree, and the run is recorded as a `cal`'s is, so that the scan
  # keeps no block of a memory whose instruction ran (decision 87).
  defp counted(env, {:name, _, name} = counter, {side, power}, %Scan{} = scan) do
    kind = counter_of(Map.get(scan.tags, name), side)
    memory = memory(side)
    tree = as_map(Map.get(scan.ons_blocked, name))
    blocked = scan.first or Map.get(tree, memory) == true
    state = as_map(read(env, counter))
    edge = power and not blocked and not closed?(Map.get(state, memory))
    env = write(env, counter, count(kind, side, state, {power, edge}))
    unblocked(map_size(tree) > 0, env, name)
  end

  # M5-14 (decision 154): an element of an array of counters, `lane_c[1]`, counts as an
  # instance of its array's elements' type, its edge memory blocked by its path,
  # `lane_c[1].cu`, under its name in the tree, and its run recorded under its name.
  defp counted(env, {:element, _, array, _index, name} = counter, {side, power}, %Scan{} = scan) do
    kind = counter_of(elements_of(Map.get(scan.tags, array)), side)
    memory = memory(side)
    tree = as_map(Map.get(scan.ons_blocked, name))
    blocked = scan.first or Map.get(tree, memory) == true
    state = as_map(read(env, counter))
    edge = power and not blocked and not closed?(Map.get(state, memory))
    env = write(env, counter, count(kind, side, state, {power, edge}))
    unblocked(map_size(tree) > 0, env, name)
  end

  # M5-5: a counter's kind, a typed counter's its kind's, a `ctu_int` a `ctu`'s, and the
  # limits it stops at, its count's type's, decision 71 by width (decision 158), from its
  # type's rules; a counter of no such tag is the mnemonic's own, a dint's.
  defp counter_of(%Tag{type: %FbType{body: nil} = type}, side),
    do: counting(FbType.rules(type), side)

  defp counter_of(_no_tag, side), do: {own_kind(side), @dint}

  defp counting(%{kind: :counter, family: kind, counts: counts}, _side),
    do: {kind, Declarations.range(counts)}

  defp counting(_no_counter, side), do: {own_kind(side), @dint}

  defp own_kind(:up), do: "ctu"
  defp own_kind(:down), do: "ctd"

  defp memory(:up), do: "cu"
  defp memory(:down), do: "cd"

  # A run is recorded without dropping a mark a skipped rung of the same instance left, a
  # ctud's other side's (M3-5, decision 106).
  defp unblocked(true, env, name),
    do: Map.put(env, @ran, Map.update(as_map(Map.get(env, @ran)), name, %{}, &as_map/1))

  defp unblocked(false, env, _name), do: env

  # Whatever a hand-built env left out of a counter, a well-formed one comes back: a member
  # it left out reads 0, and a bit is read as a contact; every member it holds is inside its
  # type (decisions 171 and 173).
  defp count({kind, limits}, side, state, {power, edge}) do
    pv = integer(Map.get(state, "pv"))
    flags = {closed?(Map.get(state, "ov")), closed?(Map.get(state, "un"))}

    {cv, {ov, un}} =
      step({kind, limits}, side, state, {integer(Map.get(state, "cv")), pv, flags, edge})

    members(kind, state, %{"pv" => pv, "cv" => cv, "ov" => ov, "un" => un}, {side, power})
  end

  # IEC's priority, R before LD before a count (Ed 3 Table 45): a ctu has no `ld` and a
  # ctd no `r`.
  defp step({kind, limits}, side, state, {cv, pv, flags, edge}),
    do: step(limits, reset?(kind, state), load?(kind, state), side, {cv, pv, flags, edge})

  defp step(_limits, true, _load, _side, {_cv, _pv, _flags, _edge}), do: {0, {false, false}}
  defp step(_limits, false, true, _side, {_cv, pv, _flags, _edge}), do: {pv, {false, false}}
  defp step(_limits, false, false, _side, {cv, _pv, flags, false}), do: {cv, flags}

  defp step(_min..max//1, false, false, :up, {cv, _pv, {_ov, un}, true}) when cv >= max,
    do: {cv, {true, un}}

  defp step(_limits, false, false, :up, {cv, _pv, flags, true}), do: {cv + 1, flags}

  defp step(min.._max//1, false, false, :down, {cv, _pv, {ov, _un}, true}) when cv <= min,
    do: {cv, {ov, true}}

  defp step(_limits, false, false, :down, {cv, _pv, flags, true}), do: {cv - 1, flags}

  defp reset?("ctd", _state), do: false
  defp reset?(_kind, state), do: closed?(Map.get(state, "r"))

  defp load?("ctu", _state), do: false
  defp load?(_kind, state), do: closed?(Map.get(state, "ld"))

  # Each kind's members, the side's memory taking the rung's power and the other side's
  # kept.
  defp members("ctu", state, %{"pv" => pv, "cv" => cv, "ov" => ov}, {:up, power}),
    do: %{
      "cu" => one(power),
      "r" => bit(Map.get(state, "r")),
      "pv" => pv,
      "q" => one(cv >= pv),
      "cv" => cv,
      "ov" => one(ov)
    }

  defp members("ctd", state, %{"pv" => pv, "cv" => cv, "un" => un}, {:down, power}),
    do: %{
      "cd" => one(power),
      "ld" => bit(Map.get(state, "ld")),
      "pv" => pv,
      "q" => one(cv <= 0),
      "cv" => cv,
      "un" => one(un)
    }

  defp members("ctud", state, %{"pv" => pv, "cv" => cv, "ov" => ov, "un" => un}, {side, power}),
    do:
      Map.merge(
        %{
          "cu" => bit(Map.get(state, "cu")),
          "cd" => bit(Map.get(state, "cd")),
          "r" => bit(Map.get(state, "r")),
          "ld" => bit(Map.get(state, "ld")),
          "pv" => pv,
          "qu" => one(cv >= pv),
          "qd" => one(cv <= 0),
          "cv" => cv,
          "ov" => one(ov),
          "un" => one(un)
        },
        %{memory(side) => one(power)}
      )

  defp bit(value), do: one(closed?(value))

  # M3-3: the exact result of two sources, before it is wrapped into a dint.
  defp sum(:add, a, b) when is_integer(a) and is_integer(b), do: a + b
  defp sum(:sub, a, b) when is_integer(a) and is_integer(b), do: a - b
  defp sum(:mul, a, b) when is_integer(a) and is_integer(b), do: a * b

  # M5-10: a sum of reals, one past an `lreal`'s range an overflow of its sign.
  defp sum(:add, a, b), do: floated(fn -> a + b end, sign(a))
  defp sum(:sub, a, b), do: floated(fn -> a - b end, sign(a))
  defp sum(:mul, a, b), do: floated(fn -> a * b end, sign(a) * sign(b))

  defp sign(b) when b < 0, do: -1
  defp sign(_b), do: 1

  # M3-3: a division, by a divisor that is 0 or not. A zero divisor is a minor fault the
  # scan reports (decision 99), recorded in the routine's env as `{symbol, line}` until the
  # routine is done, which places it (`faulted/2`, `raised/4`).
  # M5-10 (decision 150): a real's zero divisor, 0.0 or an integer 0, writes 0.0, a real's
  # zero, which a routine of no real, `reals` nil, never meets.
  defp divided(at, _a, b, {destination, %Scan{reals: nil}}, env) when b == 0,
    do:
      {false, Map.put(write(env, destination, 0), @faults, [at | as_list(Map.get(env, @faults))])}

  defp divided(at, _a, b, {destination, %Scan{reals: reals}}, env) when b == 0,
    do:
      {false,
       Map.put(
         write(env, destination, zero_in(real_of(destination, reals))),
         @faults,
         [at | as_list(Map.get(env, @faults))]
       )}

  defp divided({op, _line} = at, a, b, {destination, scan}, env) do
    type = type_at(at, destination, scan)
    {power, value} = wrapped(type, quotient(type, op, a, b))
    {power, write(env, destination, value)}
  end

  # M5-10: `div` into a real is real division, its sources' integers too, `div i j r`
  # computing 7 / 2 as 3.5 in a real; one past an `lreal`'s range, which raises on the BEAM,
  # is an overflow the wrap saturates (decision 150).
  defp quotient(type, :div, a, b) when type in @reals,
    do: floated(fn -> a / b end, sign(a) * sign(b))

  defp quotient(_type, :div, a, b), do: div(a, b)
  defp quotient(_type, :mod, a, b), do: rem(a, b)

  defp zero_in(:none), do: 0
  defp zero_in(_real), do: 0.0

  # M5-10: a real result the BEAM cannot hold, an `lreal`'s past its range, which raises,
  # given as an overflow of the sign it would have had, the wrap saturating it (wrapped/2).
  defp floated(computed, sign) do
    computed.()
  rescue
    ArithmeticError -> {:overflow, sign}
  end

  defp rooted(at, value, {destination, _scan}, env) when value < 0,
    do:
      {false,
       Map.put(write(env, destination, 0.0), @faults, [
         {:negative_sqrt, at, value} | as_list(Map.get(env, @faults))
       ])}

  defp rooted(at, value, {destination, scan}, env) do
    {power, root} = wrapped(root_type(at, destination, scan), :math.sqrt(value))
    {power, write(env, destination, root)}
  end

  # A real conversion's result, rounded into an integer and wrapped, or the nearest value
  # of a real.
  defp converted(to, value) when to in @reals, do: Logex.Real.stored(to, value)
  defp converted(to, value), do: wrapped(to, rounded(value))

  defp rounded(value) when is_float(value), do: Logex.Real.round_even(value)
  defp rounded(value), do: value

  defp signed(:neg, a), do: -a
  defp signed(:abs, a), do: abs(a)

  # M5-8: the bitwise function of two values, on Elixir's integers, whose negatives are
  # two's complement of any width.
  defp bitwise(:and, a, b), do: Bitwise.band(a, b)
  defp bitwise(:or, a, b), do: Bitwise.bor(a, b)
  defp bitwise(:xor, a, b), do: Bitwise.bxor(a, b)

  # M5-8 (decision 165): a shift or rotate of an N-bit pattern, as `{power, pattern}`: a
  # negative count leaves it as it is with no power; a shift of N or more shifts every bit
  # out; a rotate by its count modulo N, a right one by N less that, as a left one.
  defp shifted(_op, pattern, count, _width) when count < 0, do: {false, pattern}

  defp shifted(op, _pattern, count, width) when op in [:shl, :shr] and count >= width,
    do: {true, 0}

  defp shifted(:shl, pattern, count, width),
    do: {true, Bitwise.band(Bitwise.bsl(pattern, count), mask(width))}

  defp shifted(:shr, pattern, count, _width), do: {true, Bitwise.bsr(pattern, count)}

  defp shifted(:rol, pattern, count, width),
    do: {true, rotated(pattern, rem(count, width), width)}

  defp shifted(:ror, pattern, count, width),
    do: {true, rotated(pattern, width - rem(count, width), width)}

  defp rotated(pattern, by, width),
    do:
      Bitwise.band(
        Bitwise.bor(Bitwise.bsl(pattern, by), Bitwise.bsr(pattern, width - by)),
        mask(width)
      )

  defp mask(width), do: Bitwise.bsl(1, width) - 1

  # M5-4 (decision 147): the type an arithmetic instruction computes in, its destination's,
  # a tag's in the routine's table or a member's of the built-in instance that holds it,
  # by the one rule `Logex.Program.destination/2`, which the entry point where a program is
  # first handed in has held to an integer type since decision 182, refusing a program
  # edited by hand whose destination has none. Since decision 190 a program edited by hand
  # after that check is trusted, not walked again; a scan that reaches such a destination
  # raises a pinned `ArgumentError` at it, so that nothing else escapes (provisional).
  # The lookup is the one rule's own reading, made here with no tuple, so that a scan costs
  # what it did before decision 182: a destination it does not take is handed to the rule,
  # which says what it is, or, were the two ever to differ, the type the rule finds.
  defp type_at(at, {:name, _, name} = destination, %Scan{tags: tags}),
    do: tag_type(Map.get(tags, name), {at, destination, tags})

  defp type_at(at, {:member, _, [instance, member]} = destination, %Scan{tags: tags}),
    do: member_type(Map.get(tags, instance), member, {at, destination, tags})

  # M5-11: an element computes in its array's elements' type.
  defp type_at(at, {:element, _, array, _index, _name} = destination, %Scan{tags: tags}),
    do: tag_type(element_tag(Map.get(tags, array)), {at, destination, tags})

  defp type_at(at, {:element_at, _, array, _, _, _} = destination, %Scan{tags: tags}),
    do: tag_type(element_tag(Map.get(tags, array)), {at, destination, tags})

  defp type_at(at, destination, %Scan{tags: tags}), do: refused_at({at, destination, tags})

  # An array's tag as the tag of one of its elements, of its elements' type, for the
  # destination rules above, which read a tag's type; anything else as none, which they
  # refuse, the one rule saying what it is (`Logex.Program.destination/3`).
  defp element_tag(%Tag{type: {:array, type, _dims}} = tag), do: %{tag | type: type}
  defp element_tag(_no_array), do: nil

  # M5-8: the type a bitwise instruction computes in, its destination's, an integer's or,
  # since decision 155, a bit string's, and since decision 206 a bool's, by the one rule
  # `Logex.Program.destination/3` reads as `:bitwise`, a bit's or a member's read there; a
  # destination it does not take raises as type_at/3's does.
  defp bits_at(at, {:name, _, name} = destination, %Scan{tags: tags}),
    do: bits_type(Map.get(tags, name), {at, destination, tags})

  defp bits_at(at, {:element, _, array, _index, _name} = destination, %Scan{tags: tags}),
    do: bits_type(element_tag(Map.get(tags, array)), {at, destination, tags})

  defp bits_at(at, {:element_at, _, array, _, _, _} = destination, %Scan{tags: tags}),
    do: bits_type(element_tag(Map.get(tags, array)), {at, destination, tags})

  defp bits_at(at, destination, %Scan{tags: tags}),
    do: bits_refused({at, destination, tags})

  defp bits_type(%Tag{type: type}, _met)
       when type in @integers or type in @bit_strings or type == :bool,
       do: type

  defp bits_type(_neither, met), do: bits_refused(met)

  defp bits_refused({at, destination, tags}),
    do: computes_in(Program.destination(destination, tags, :bitwise), at, destination)

  # Decision 214: the type a `not` or a shift computes in, its source's, IEC's typing: a
  # tag's in the routine's table, read by one guard, a bit's a
  # bool's, and a member's by the one rule, `Logex.Program.destination/3`; a literal, which
  # its slot judges, computes in the destination's type, `type`, as does a source the rule
  # finds no type for, which only a program edited by hand after its check holds.
  defp source_bits({:name, _, name}, type, %Scan{tags: tags}),
    do: own_bits(:maps.get(name, tags, nil), type)

  defp source_bits({:bit, _, _, _, _, _}, _type, _scan), do: :bool

  defp source_bits({:element, _, array, _index, _name}, type, %Scan{tags: tags}),
    do: own_bits(element_tag(:maps.get(array, tags, nil)), type)

  defp source_bits({:bit_at, _, _, _, _, _}, _type, _scan), do: :bool

  defp source_bits({:element_at, _, array, _, _, _}, type, %Scan{tags: tags}),
    do: own_bits(element_tag(:maps.get(array, tags, nil)), type)

  defp source_bits({:member, _, path} = source, type, %Scan{tags: tags} = scan),
    do: found_bits(Program.destination(source, tags, :bitwise), {List.last(path), type, scan})

  # M5-14: a member of an element of an array of built-in instances, by the one rule.
  defp source_bits({:member, _, _, [member]} = source, type, %Scan{tags: tags} = scan),
    do: found_bits(Program.destination(source, tags, :bitwise), {member, type, scan})

  defp source_bits(_literal, type, _scan), do: type

  defp own_bits(%Tag{type: from}, _type) when from in @bitwise_types, do: from
  defp own_bits(_neither, type), do: type

  defp found_bits({:ok, from}, _source), do: from

  # M5-15's review: a member of a user block's instance, or of an element of an array of
  # them, which logic outside the block only reads, so that no destination's rule types
  # it, in its own type, its block's in the program's one table (decision 53).
  defp found_bits({:error, {:instance, _instance, {:block, name}}}, {member, type, scan}),
    do: block_bits(:maps.get(name, scan.blocks, nil), member, type)

  defp found_bits({:error, _what}, {_member, type, _scan}), do: type

  defp block_bits(%FbType{} = block, member, type),
    do: member_bits(FbType.member(block, member), type)

  defp block_bits(nil, _member, type), do: type

  defp member_bits({:ok, %Member{type: from}}, _type) when from in @bitwise_types, do: from
  defp member_bits(_no_member, type), do: type

  # The result, a pattern of the source's type, kept to its width and read as its type,
  # into the destination's, which Figure 11 widens it into, keeping its value: read once in
  # the destination's type where the two are one, and otherwise read in the source's and
  # then brought into the destination, which leaves a value that fits as it is.
  defp widened(type, type, pattern), do: transfer(type, pattern)
  defp widened(from, type, pattern), do: transfer(type, transfer(from, pattern))

  defp tag_type(%Tag{type: type}, _met) when type in @integers, do: type
  # M5-10: a real, which the arithmetic computes in too (decision 147).
  defp tag_type(%Tag{type: type}, _met) when type in @reals, do: type
  defp tag_type(_no_integer, met), do: refused_at(met)

  # M5-10: the type `sqrt` computes in, its destination's, a real's, by the one rule
  # `Logex.Program.destination/3` reads as `:real`; a destination it does not take raises as
  # type_at/3's does.
  defp root_type(at, {:name, _, name} = destination, %Scan{tags: tags}),
    do: root_of(Map.get(tags, name), {at, destination, tags})

  defp root_type(at, {:element, _, array, _index, _name} = destination, %Scan{tags: tags}),
    do: root_of(element_tag(Map.get(tags, array)), {at, destination, tags})

  defp root_type(at, {:element_at, _, array, _, _, _} = destination, %Scan{tags: tags}),
    do: root_of(element_tag(Map.get(tags, array)), {at, destination, tags})

  defp root_type(at, destination, %Scan{tags: tags}), do: rooted_at({at, destination, tags})

  defp root_of(%Tag{type: type}, _met) when type in @reals, do: type
  defp root_of(_no_real, met), do: rooted_at(met)

  defp rooted_at({at, destination, tags}),
    do: computes_in(Program.destination(destination, tags, :real), at, destination)

  defp member_type(%Tag{type: %FbType{body: nil} = type}, member, met),
    do: member_of(FbType.member(type, member), met)

  defp member_type(_no_builtin, _member, met), do: refused_at(met)

  defp member_of({:ok, %Member{type: type}}, _met) when type in @integers, do: type
  defp member_of(_no_integer, met), do: refused_at(met)

  defp refused_at({at, destination, tags}),
    do: computes_in(Program.destination(destination, tags), at, destination)

  defp computes_in({:ok, type}, _at, _destination), do: type

  # An op's line through the one cut, a value of a program edited by hand however it was
  # edited (decisions 586 and 612).
  defp computes_in({:error, what}, {op, line}, destination),
    do:
      raise(
        ArgumentError,
        "a scan's #{quoted(op)} on line #{Logex.Lexer.inspected(line)} computes in the type of " <>
          Program.met(destination, what) <>
          ": the program was edited by hand after it was handed in and checked"
      )

  # M5-2: a result is brought into the dint by keeping its low 32 bits, read in two's
  # complement, and passes no power on the scan where that stored value is not the exact
  # one (decision 146, superseding decision 77's saturation); no fault is recorded for it.
  # A result inside the dint is itself and passes power. M5-3: so too into every integer
  # type, a conversion's, its width and kind the one table's, read unsigned for an
  # unsigned type; and since M5-4 an arithmetic result, into its destination's type.

  for %{type: type, kind: kind, width: width, range: range} <- Declarations.table(),
      kind in [:signed, :unsigned] do
    defp wrapped(unquote(type), value) when value in unquote(Macro.escape(range)),
      do: {true, value}

    defp wrapped(unquote(type), value), do: {false, low(unquote(kind), unquote(width), value)}
  end

  # M5-10 (decision 150): a real result is the real's nearest value, with power, or past its
  # range saturated at its largest finite value, the sign kept, with no power.
  defp wrapped(type, {:overflow, sign}) when type in @reals,
    do: {false, sign * Logex.Real.max(type)}

  defp wrapped(type, value) when type in @reals, do: Logex.Real.stored(type, value)

  # M5-8: a bit pattern into a type of the table, its low bits kept, read in two's
  # complement for a signed type and as unsigned for an unsigned type and a bit string (a
  # binary transfer, Ed 3 Tables 24 and 25), and since decision 206 for a bool, one bit,
  # which a bitwise instruction computes in.
  for %{type: type, kind: kind, width: width} <- Declarations.table(), kind != :real do
    defp transfer(unquote(type), pattern),
      do: low(unquote(Map.get(%{signed: :signed}, kind, :unsigned)), unquote(width), pattern)
  end

  defp low(:signed, width, value) do
    <<low::signed-size(^width)>> = <<value::size(width)>>
    low
  end

  defp low(:unsigned, width, value) do
    <<low::size(^width)>> = <<value::size(width)>>
    low
  end

  # `ne`, `ge` and `le` are the negations of `eq`, `lt` and `gt`, so each pair is
  # complementary by construction, as `xic` and `xio` are (M1-4). Each reads numbers, an
  # integer or, in a real, a float of its type: a state handed in holds no other value
  # (decision 173), and a tag it leaves out reads 0.
  defp compare(:eq, a, b), do: a == b
  defp compare(:ne, a, b), do: not compare(:eq, a, b)
  defp compare(:lt, a, b), do: a < b
  defp compare(:ge, a, b), do: not compare(:lt, a, b)
  defp compare(:gt, a, b), do: a > b
  defp compare(:le, a, b), do: not compare(:gt, a, b)

  # Whatever a hand-built env left in a timer, a well-formed one comes back: a member it
  # leaves out reads 0, `.en` is read as a contact, and a `last` the env leaves out adds
  # nothing; every `.pre`, `.acc` and bit it holds is inside its type (decisions 171 and
  # 173), and its `last` an integer (decision 186) no later than the instance's `now`
  # (decision 188), so never later than the scan's. A negative `.acc`, which logic may write,
  # counts from 0: it is floored before the time is added, not after.
  #
  # M5-6 (decision 158): a timer's clock is the scan's `now` with what each millisecond adds
  # to its `.acc`, its type's `per_ms` (Logex.FbType.rules/1): 1 for a timer counted in ms,
  # and 1,000,000 for a long timer, counted in ns, whose resolution is so a millisecond,
  # a preset that is no whole number of them reached at the next. `last` stays a time on
  # the scan's clock, in ms.
  #
  # Decision 197: each timer's unit is settled when logex compiles, carried in the
  # program's `units` and so in the scan's, the routine's own: each clause that reads a
  # clock first matches `units: nil`, a routine with no timer of another unit, and passes
  # 1 with no look-up, so a plain timer's run costs what it did before long timers; a
  # routine holding a long timer looks each of its timers up here, one it leaves out, or
  # a member, which only a program built by hand names, counting in ms. A unit that is no
  # positive whole number, or units that are no map, which only a program edited by hand
  # after its check holds, raise (decision 194). `now` and the unit are passed as two
  # arguments, not a tuple, whose allocation the garbage collector counts.
  defp unit({:name, _, name} = timer, %Scan{units: units}, at) when is_map_key(units, name),
    do: unit_of(:erlang.map_get(name, units), {at, timer})

  # M5-14 (decision 154): an element of an array of timers times in its array's unit, under
  # its array's name.
  defp unit({:element, _, array, _index, _name} = timer, %Scan{units: units}, at)
       when is_map_key(units, array),
       do: unit_of(:erlang.map_get(array, units), {at, timer})

  defp unit(_member, %Scan{units: units}, _at) when is_map(units), do: 1

  defp unit(timer, %Scan{units: units}, {op, line}),
    do:
      raise(
        ArgumentError,
        "a scan's #{quoted(op)} on line #{Logex.Lexer.inspected(line)} reads the unit of #{shown_timer(timer)} from units that " <>
          "are no map, got: #{Logex.Lexer.inspected(units)}: #{by_hand()}"
      )

  defp unit_of(per_ms, _at) when is_integer(per_ms) and per_ms > 0, do: per_ms

  defp unit_of(per_ms, {{op, line}, timer}),
    do:
      raise(
        ArgumentError,
        "a scan's #{quoted(op)} on line #{Logex.Lexer.inspected(line)} times #{shown_timer(timer)} in a unit of " <>
          "#{Logex.Lexer.inspected(per_ms)}, which is no positive whole number a millisecond: #{by_hand()}"
      )

  defp shown_timer({:name, _, name}), do: "#{quoted(name)}"
  defp shown_timer({:element, _, _array, _index, name}), do: "#{quoted(name)}"

  defp by_hand, do: "the program was edited by hand after it was handed in and checked"

  defp timing(timer, now, per_ms) do
    pre = integer(Map.get(timer, "pre"))
    limit = max(pre, 0)
    elapsed = elapsed(closed?(Map.get(timer, "en")), Map.get(timer, "last"), now, per_ms)
    acc = min(max(integer(Map.get(timer, "acc")), 0) + elapsed, limit)
    done = acc == limit

    %{
      "pre" => pre,
      "acc" => acc,
      "dn" => one(done),
      "tt" => one(not done),
      "en" => 1,
      "last" => now
    }
  end

  defp reset(timer, now),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => 0,
      "dn" => 0,
      "tt" => 0,
      "en" => 0,
      "last" => now
    }

  # M3-2: a `tof`'s runs, energised and not.
  defp held_on(timer, now),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => 0,
      "dn" => 1,
      "tt" => 0,
      "en" => 1,
      "last" => now
    }

  # A `tof` at rest, `.en` and `.tt` 0, as every one is after a restart's rest (decision
  # 385), is told by its match alone, so that its run reads neither member again.
  defp off_delay(%{"en" => 0, "tt" => 0} = timer, now, _per_ms),
    do: delayed(false, timer, now, 1)

  defp off_delay(timer, now, per_ms),
    do:
      delayed(
        closed?(Map.get(timer, "en")) or closed?(Map.get(timer, "tt")),
        timer,
        now,
        per_ms
      )

  defp delayed(true, timer, now, per_ms) do
    pre = integer(Map.get(timer, "pre"))
    limit = max(pre, 0)
    elapsed = elapsed(closed?(Map.get(timer, "tt")), Map.get(timer, "last"), now, per_ms)
    acc = min(max(integer(Map.get(timer, "acc")), 0) + elapsed, limit)
    running = acc != limit

    %{
      "pre" => pre,
      "acc" => acc,
      "dn" => one(running),
      "tt" => one(running),
      "en" => 0,
      "last" => now
    }
  end

  defp delayed(false, timer, now, _per_ms),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => integer(Map.get(timer, "acc")),
      "dn" => 0,
      "tt" => 0,
      "en" => 0,
      "last" => now
    }

  # M3-2: one run of an `rto`, its reset first.
  defp retained(timer, power, now, per_ms),
    do: retained(closed?(Map.get(timer, "r")), power, timer, now, per_ms)

  defp retained(true, power, timer, now, _per_ms),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => 0,
      "dn" => 0,
      "tt" => 0,
      "en" => one(power),
      "r" => 1,
      "last" => now
    }

  defp retained(false, true, timer, now, per_ms),
    do: Map.put(timing(timer, now, per_ms), "r", 0)

  defp retained(false, false, timer, now, _per_ms),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => integer(Map.get(timer, "acc")),
      "dn" => bit(Map.get(timer, "dn")),
      "tt" => 0,
      "en" => 0,
      "r" => 0,
      "last" => now
    }

  # M3-2: one run of a `tp`. The compiler names a timer only whole, `{:name, _, timer}`.
  # M5-14 (decision 154): an element of an array of pulse timers, its `.en` blocked by its
  # path, `horns[1].en`, under its name in the tree, as a `tp` instance's is.
  defp pulsed(env, {:element, _, _, _, name} = timer, at, scan, per_ms),
    do: pulsed_as(env, {name, timer}, at, {scan, per_ms})

  defp pulsed(env, {:name, _, name} = timer, {power, _now} = at, scan, per_ms) do
    tree = as_map(Map.get(scan.ons_blocked, name))
    blocked = scan.first or Map.get(tree, "en") == true
    state = as_map(read(env, timer))
    edge = power and not blocked and not closed?(Map.get(state, "en"))
    env = write(env, timer, pulse(closed?(Map.get(state, "tt")), edge, state, at, per_ms))
    unblocked(map_size(tree) > 0, env, name)
  end

  defp pulsed_as(env, {name, timer}, {power, _now} = at, {scan, per_ms}) do
    tree = as_map(Map.get(scan.ons_blocked, name))
    blocked = scan.first or Map.get(tree, "en") == true
    state = as_map(read(env, timer))
    edge = power and not blocked and not closed?(Map.get(state, "en"))
    env = write(env, timer, pulse(closed?(Map.get(state, "tt")), edge, state, at, per_ms))
    unblocked(map_size(tree) > 0, env, name)
  end

  # Pulsing: the time since its last run, whatever the rung or an edge.
  defp pulse(true, _edge, timer, {_power, now} = at, per_ms) do
    elapsed = elapsed(true, Map.get(timer, "last"), now, per_ms)
    pulsing(timer, max(integer(Map.get(timer, "acc")), 0) + elapsed, at)
  end

  # A rising edge starts the pulse from 0.
  defp pulse(false, true, timer, at, _per_ms), do: pulsing(timer, 0, at)

  # Neither: held true, `.dn` and `.acc` as they were; false, both 0.
  defp pulse(false, false, timer, {true, now}, _per_ms),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => integer(Map.get(timer, "acc")),
      "dn" => bit(Map.get(timer, "dn")),
      "tt" => 0,
      "en" => 1,
      "last" => now
    }

  defp pulse(false, false, timer, {false, now}, _per_ms),
    do: %{
      "pre" => integer(Map.get(timer, "pre")),
      "acc" => 0,
      "dn" => 0,
      "tt" => 0,
      "en" => 0,
      "last" => now
    }

  defp pulsing(timer, acc, {power, now}) do
    pre = integer(Map.get(timer, "pre"))
    limit = max(pre, 0)
    acc = min(acc, limit)
    timer = %{"pre" => pre, "acc" => acc, "en" => one(power), "last" => now}
    ended(acc == limit, power, timer)
  end

  defp ended(false, _power, timer), do: Map.merge(timer, %{"dn" => 0, "tt" => 1})
  defp ended(true, true, timer), do: Map.merge(timer, %{"dn" => 1, "tt" => 0})
  defp ended(true, false, timer), do: Map.merge(timer, %{"acc" => 0, "dn" => 0, "tt" => 0})

  defp elapsed(true, last, now, per_ms) when is_integer(last), do: max(now - last, 0) * per_ms
  defp elapsed(_enabled, _last, _now, _per_ms), do: 0

  defp integer(value) when is_integer(value), do: value
  defp integer(_not_an_integer), do: 0

  defp as_input({name, value}, reals), do: {name, as_real(:maps.get(name, reals, :none), value)}

  defp as_array_input({name, value}, reals, arrays),
    do: array_input(:maps.get(name, arrays, nil), {name, value}, as_map(reals))

  defp array_input({:array, type, dims}, {name, value}, _reals),
    do: {name, Logex.Array.from_list(value, dims, &as_real(real_type(type), &1))}

  defp array_input(nil, input, reals), do: as_input(input, reals)

  defp as_element_input({key, value}, env, program) do
    [{array, index, _key}] = element_index(key, program)
    {:array, type, _dims} = :maps.get(array, program.arrays)
    stored = as_real(real_type(type), value)
    %{env | array => Logex.Array.put(:erlang.map_get(array, env), index, stored)}
  end

  defp real_type(type) when type in @reals, do: type
  defp real_type(_type), do: :none

  # M5-10: an arithmetic source, an integer or a real.
  defp number(value) when is_number(value), do: value
  defp number(_not_a_number), do: 0

  # M5-10 (decision 150): a value written into a real, its nearest value, an integer widened
  # into it, or into nothing that is a real, as it is.
  defp real_of({:name, _, name}, reals), do: :maps.get(name, reals, :none)
  # M5-11: an element of an array of reals is its elements' real, by its array's name.
  defp real_of({:element, _, array, _index, _name}, reals), do: :maps.get(array, reals, :none)
  defp real_of({:element_at, _, array, _, _, _}, reals), do: :maps.get(array, reals, :none)
  defp real_of(_member, _reals), do: :none

  defp as_real(:none, value), do: value
  defp as_real(type, value), do: elem(Logex.Real.stored(type, value), 1)

  defp one(true), do: 1
  defp one(false), do: 0

  # An operand's value: a literal's own, a tag's, or a member's, reached by its path. A tag
  # or member the env leaves out, or one whose instance a hand-built env left as anything
  # but a map, reads as 0, as a missing tag always has, so `move` copies a 0, not a nil.
  defp read(_env, {:int_lit, _, value}), do: value
  defp read(env, {:name, _, name}), do: Map.get(env, name, 0)
  defp read(env, {:member, _, path}), do: walk(env, path)

  # M5-8 (decision 155): a bit of a tag or a member, 1 where its mask's bits are set in the
  # value, read in two's complement, a signed type's top bit its sign (Logex.Compiler).
  defp read(env, {:bit, _, [name], _n, mask, _name}), do: bit_set(Map.get(env, name, 0), mask)
  # Decision 221: a bit of an element, its element read first.
  defp read(env, {:bit, _, {:element, _, _, _, _} = element, _n, mask, _name}),
    do: bit_set(read(env, element), mask)

  # M5-12: a bit of an element a tag subscripts, its element read first.
  defp read(env, {:bit, _, {:element_at, _, _, _, _, _} = element, _n, mask, _name}),
    do: bit_set(read(env, element), mask)

  # M5-14: a bit of a member of an element, its member read first.
  defp read(env, {:bit, _, {:member, _, _, _} = member, _n, mask, _name}),
    do: bit_set(read(env, member), mask)

  defp read(env, {:bit_at, _, {:member, _, _, _} = member, index, {width, top}, _name}),
    do: bit_set(read(env, member), bit_mask(integer(read(env, index)), width, top))

  defp read(env, {:bit, _, path, _n, mask, _name}), do: bit_set(walk(env, path), mask)
  # M5-9 (decision 160): a bit whose number a tag holds, the number read first, as an
  # integer, and its mask computed from the width and top bit the compiler gave: one past
  # the word's bits, or below 0, is out of range, thrown to the instruction (element/3).
  defp read(env, {:bit_at, _, [name], index, {width, top}, _name}),
    do: bit_set(Map.get(env, name, 0), bit_mask(integer(read(env, index)), width, top))

  defp read(env, {:bit_at, _, {:element, _, _, _, _} = element, index, {width, top}, _name}),
    do: bit_set(read(env, element), bit_mask(integer(read(env, index)), width, top))

  defp read(env, {:bit_at, _, {:element_at, _, _, _, _, _} = element, index, {width, top}, _}),
    do: bit_set(read(env, element), bit_mask(integer(read(env, index)), width, top))

  defp read(env, {:bit_at, _, path, index, {width, top}, _name}),
    do: bit_set(walk(env, path), bit_mask(integer(read(env, index)), width, top))

  # Decision 202: a literal written other than as its plain decimal keeps its spelling,
  # which no scan reads.
  defp read(_env, {:int_lit, _, value, _spelling}), do: value

  # M5-10: a real literal's own value, its spelling unread.
  defp read(_env, {:real_lit, _, value}), do: value
  defp read(_env, {:real_lit, _, value, _spelling}), do: value

  # M5-11 (decision 151): an element of an array, its subscripts literal, which the
  # compiler checked against its dimensions: one `elem/2` a dimension of the tuple its
  # array holds, which every state handed in holds whole (values!/2).
  # RV-6 (decision 352): in a routine that has opened an array, every element is read
  # through the elements it wrote (opened/3); a routine that has opened none reads as it
  # did, its guard the one look.
  defp read(env, {:element, _, array, [i], _name}) when not is_map_key(env, @open),
    do: elem(:erlang.map_get(array, env), i)

  defp read(env, {:element, _, array, index, _name}) when not is_map_key(env, @open),
    do: Logex.Array.fetch(:erlang.map_get(array, env), index)

  defp read(env, {:element, _, array, index, _name}), do: opened(env, array, index)

  # M5-12 (decisions 152 and 153): an element a tag subscripts, each subscript a literal's
  # value or its tag's, read as an integer, and checked against its dimension as the element
  # is read: one outside it is thrown to the instruction (element/3), with every subscript
  # read, one a dimension.
  # One dimension and one tag, `weights[slot]`, read with no list built.
  defp read(env, {:element_at, _, array, [{:name, _, name}], [count], _name})
       when not is_map_key(env, @open),
       do: elem(:erlang.map_get(array, env), one_subscript(Map.get(env, name, 0), count))

  defp read(env, {:element_at, _, array, index, dims, _name}) when not is_map_key(env, @open),
    do: Logex.Array.fetch(:erlang.map_get(array, env), subscripts(env, index, dims))

  defp read(env, {:element_at, _, array, index, dims, _name}),
    do: opened(env, array, subscripts(env, index, dims))

  # M5-14 (decision 154): a member of an element of an array of instances, its element read
  # first, as an element is read, then its member, and a bit of one, its member first; an
  # element a tag subscripts is checked as it is read, one outside its dimension thrown.
  defp read(env, {:member, _, element, path}), do: walk(read(env, element), path)

  defp walk(value, []), do: value
  defp walk(%{} = map, [key | path]), do: walk(Map.get(map, key, 0), path)
  defp walk(_not_a_map, _path), do: 0

  # RV-6 (decision 352): an element of an array in a routine that has opened one: the
  # value it last wrote there, or the array's as the routine found it.
  defp opened(%{@open => open} = env, array, index),
    do:
      fetched(:maps.find(index, :maps.get(array, open, %{})), :erlang.map_get(array, env), index)

  defp opened(env, array, index), do: fetched(:error, :erlang.map_get(array, env), index)

  defp fetched({:ok, element}, _value, _index), do: element
  defp fetched(:error, value, [i]), do: elem(value, i)
  defp fetched(:error, value, index), do: Logex.Array.fetch(value, index)

  defp into(tuple, [i | index], {env, array}, value) when is_small(tuple),
    do: %{env | array => put_elem(tuple, i, Logex.Array.put(elem(tuple, i), index, value))}

  defp into(_tuple, index, {env, array}, value), do: opening(env, array, index, value)

  # RV-6 (decision 352): an element written into the routine's record of the arrays it has
  # opened, its array opened by its first, the array itself as the routine found it until
  # its end (closed/1). Its array must stand, as a put into it needs.
  defp opening(%{@open => open} = env, array, index, element),
    do: %{env | @open => :maps.put(array, :maps.put(index, element, opens(array, open)), open)}

  defp opening(env, array, index, element) do
    _array = :erlang.map_get(array, env)
    :maps.put(@open, %{array => %{index => element}}, env)
  end

  # An array's written elements, its first write making the array's record, which needs
  # the array to stand as a put into it would.
  defp opens(array, open) when is_map_key(open, array), do: :erlang.map_get(array, open)
  defp opens(_array, _open), do: %{}

  # A write to a member puts an instance back together where a hand-built env broke it:
  # what is not a map on the way becomes one.
  defp write(env, {:name, _, name}, value), do: Map.put(env, name, value)
  defp write(env, {:member, _, path}, value), do: put_path(env, path, value)

  # M5-14 (decision 154): a member of an element is written into the element, the rest of
  # its instance kept, and the element into its array; a bit of one into its member, the
  # rest of its word kept. Its subscripts and bit number are read before anything is
  # written, so one out of range writes nothing.
  # One a tag subscripts has its subscripts read and checked once, for the read of its
  # element and the write back alike.
  defp write(
         env,
         {:member, _, {:element_at, _, array, [{:name, _, name}], [count], _}, path},
         value
       )
       when count <= @small and not is_map_key(env, @open) do
    i = one_subscript(Map.get(env, name, 0), count)
    tuple = :erlang.map_get(array, env)
    %{env | array => put_elem(tuple, i, put_path(as_map(elem(tuple, i)), path, value))}
  end

  defp write(env, {:member, _, {:element_at, _, array, index, dims, _}, path}, value)
       when is_small_dims(dims) and not is_map_key(env, @open) do
    at = subscripts(env, index, dims)
    tuple = :erlang.map_get(array, env)

    %{
      env
      | array =>
          Logex.Array.put(tuple, at, put_path(as_map(Logex.Array.fetch(tuple, at)), path, value))
    }
  end

  # RV-6 (decision 352): a member of an element of a large array, or of any array in a
  # routine that has opened one, read and written through the routine's record, its
  # subscripts read and checked once.
  defp write(env, {:member, _, {:element_at, _, array, index, dims, _}, path}, value) do
    at = subscripts(env, index, dims)
    opening(env, array, at, put_path(as_map(opened(env, array, at)), path, value))
  end

  defp write(env, {:member, _, element, path}, value),
    do: write(env, element, put_path(as_map(read(env, element)), path, value))

  # M5-11: an element is written into its array, the tuple of each dimension it passes
  # through copied, every other element kept.
  defp write(env, {:element, _, array, [i], _name}, value)
       when :erlang.size(:erlang.map_get(array, env)) <= @small and
              not is_map_key(env, @open),
       do: %{env | array => put_elem(:erlang.map_get(array, env), i, value)}

  # RV-6 (decision 352): an element of more dimensions put into its array where it is small
  # (into/4), its first dimension's tuple put here, the rest by Logex.Array.put/3, a call a
  # dimension as before; an element of an array of more than 256 elements, or of any array
  # in a routine that has opened one, into the routine's record of the arrays it opened.
  defp write(env, {:element, _, array, [_, _ | _] = index, _name}, value)
       when not is_map_key(env, @open),
       do: into(:erlang.map_get(array, env), index, {env, array}, value)

  defp write(env, {:element, _, array, index, _name}, value),
    do: opening(env, array, index, value)

  # M5-12: an element a tag subscripts is written into its array once its subscripts are
  # read and checked, and a bit of one into its element, the rest of its word kept.
  defp write(env, {:element_at, _, array, [{:name, _, name}], [count], _name}, value)
       when count <= @small and not is_map_key(env, @open),
       do: %{
         env
         | array =>
             put_elem(
               :erlang.map_get(array, env),
               one_subscript(Map.get(env, name, 0), count),
               value
             )
       }

  defp write(env, {:element_at, _, array, index, dims, _name}, value)
       when is_small_dims(dims) and not is_map_key(env, @open),
       do: %{
         env
         | array =>
             Logex.Array.put(:erlang.map_get(array, env), subscripts(env, index, dims), value)
       }

  defp write(env, {:element_at, _, array, index, dims, _name}, value),
    do: opening(env, array, subscripts(env, index, dims), value)

  # M5-8: a bit is written into its word, the rest of the word kept: 1 sets the mask's bits
  # and 0 clears them, so a signed type's top bit, whose mask is every bit from it up, is
  # its sign, and the word stays inside its type.
  defp write(env, {:bit, _, [name], _n, mask, _name}, value),
    do: Map.put(env, name, with_bit(integer(Map.get(env, name, 0)), mask, value))

  # Decision 221: a bit of an element is written into the element, the rest of its word
  # kept, and the element into its array.
  defp write(env, {:bit, _, {:element, _, _, _, _} = element, _n, mask, _name}, value),
    do: write(env, element, with_bit(integer(read(env, element)), mask, value))

  # M5-12: a bit of an element a tag subscripts.
  defp write(env, {:bit, _, {:element_at, _, _, _, _, _} = element, _n, mask, _name}, value),
    do: write(env, element, with_bit(integer(read(env, element)), mask, value))

  # M5-14: a bit of a member of an element, into its member.
  defp write(env, {:bit, _, {:member, _, _, _} = member, _n, mask, _name}, value),
    do: write(env, member, with_bit(integer(read(env, member)), mask, value))

  defp write(env, {:bit_at, _, {:member, _, _, _} = member, index, {width, top}, _}, value) do
    word = integer(read(env, member))
    mask = bit_mask(integer(read(env, index)), width, top)
    write(env, member, with_bit(word, mask, value))
  end

  defp write(env, {:bit, _, path, _n, mask, _name}, value),
    do: put_path(env, path, with_bit(integer(walk(env, path)), mask, value))

  defp write(env, {:bit_at, _, [name], index, {width, top}, _name}, value) do
    mask = bit_mask(integer(read(env, index)), width, top)
    Map.put(env, name, with_bit(integer(Map.get(env, name, 0)), mask, value))
  end

  defp write(env, {:bit_at, _, {:element, _, _, _, _} = element, index, {width, top}, _}, value) do
    mask = bit_mask(integer(read(env, index)), width, top)
    write(env, element, with_bit(integer(read(env, element)), mask, value))
  end

  defp write(
         env,
         {:bit_at, _, {:element_at, _, _, _, _, _} = element, index, {width, top}, _},
         value
       ) do
    word = integer(read(env, element))
    mask = bit_mask(integer(read(env, index)), width, top)
    write(env, element, with_bit(word, mask, value))
  end

  defp write(env, {:bit_at, _, path, index, {width, top}, _name}, value) do
    mask = bit_mask(integer(read(env, index)), width, top)
    put_path(env, path, with_bit(integer(walk(env, path)), mask, value))
  end

  # The mask of bit n of a word `width` bits wide, its top bit `top`, a signed type's sign
  # (Logex.Compiler); a number outside 0 to width - 1 is thrown, with the number read.
  defp bit_mask(n, width, _top) when n >= 0 and n < width - 1, do: Bitwise.bsl(1, n)
  defp bit_mask(n, width, top) when n == width - 1, do: top
  defp bit_mask(n, _width, _top), do: throw({@out_of_range, :bit_out_of_range, n})

  # M5-12: each subscript's value, a literal's own or its tag's as an integer, and the whole
  # index checked against the array's dimensions: one outside its dimension is thrown with
  # every subscript read, since decision 233 as a tuple, `{1, 9}` or `{8}`, which no
  # `inspect/1` shows as a charlist.
  defp subscripts(env, index, dims), do: in_dimensions(read_subscripts(env, index), dims)

  defp one_subscript(i, count) when is_integer(i) and i >= 0 and i < count, do: i
  defp one_subscript(i, count) when is_integer(i), do: in_dimensions([i], [count])
  defp one_subscript(_not_an_integer, count), do: one_subscript(0, count)

  defp read_subscripts(_env, []), do: []
  defp read_subscripts(env, [i | index]) when is_integer(i), do: [i | read_subscripts(env, index)]

  defp read_subscripts(env, [{:name, _, name} | index]),
    do: [integer(Map.get(env, name, 0)) | read_subscripts(env, index)]

  defp in_dimensions(read, dims), do: in_bounds(read, dims, read)

  defp in_bounds([], [], read), do: read

  defp in_bounds([i | index], [count | dims], read) when i >= 0 and i < count,
    do: in_bounds(index, dims, read)

  defp in_bounds(_index, _dims, read),
    do: throw({@out_of_range, :index_out_of_range, List.to_tuple(read)})

  defp bit_set(value, mask) when is_integer(value), do: one(Bitwise.band(value, mask) != 0)
  defp bit_set(_not_an_integer, _mask), do: 0

  defp with_bit(word, mask, 0), do: Bitwise.band(word, Bitwise.bnot(mask))
  defp with_bit(word, mask, _one), do: Bitwise.bor(word, mask)

  defp put_path(map, [key], value), do: Map.put(map, key, value)

  defp put_path(map, [key | path], value),
    do: Map.put(map, key, put_path(as_map(Map.get(map, key)), path, value))

  defp as_map(%{} = map), do: map
  defp as_map(_not_a_map), do: %{}

  # M1-4: `xic` reads this and `xio` its negation, so the two are complementary by
  # construction, whatever the env holds. The compiler lets only a bool reach a contact,
  # and since decisions 171 and 173 a state handed in holds only a bool's 0 or 1 there, so
  # what reaches it is a 0, a 1, or a tag or member left out, which reads open. A number
  # is read by value, nonzero closed (PLAN.md §5), a boolean as itself, nil open and
  # anything else closed, M1-4's totality kept for what no check looks into. A member is
  # read the same way (M1-6).
  defp closed?(value) when is_number(value), do: value != 0
  defp closed?(value) when value in [nil, false], do: false
  defp closed?(_value), do: true
  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
