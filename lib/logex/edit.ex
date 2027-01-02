defmodule Logex.Edit do
  # Published text: OE-1, OE-2, M2-5, M3-1, M3-2, M3-4, M3-5, M5-11, M6-7 and RV-10;
  # docs/organisation.md §4.9; fixes F1 to F7, F11 and F15; decisions 8, 20 to 23, 25, 26, 29,
  # 31, 32, 60, 80, 82, 87, 88, 93 to 96, 101, 106, 151, 154, 157, 171, 173, 182, 197, 200, 202,
  # 254, 259, 270, 278, 302, 310, 329 to 336, 339 to 341, 344, 345, 381, 421 and 715, and the
  # review after Milestone 6.
  @moduledoc """
  Changes the program of 1 instance that runs, as a staged online edit.

  This module is part of the [host contract](host-contract.md).

  ## The steps

  You give a [candidate](glossary.md#candidate) program to take the place of the program that
  runs, the original. Each step of the edit runs between 2 scans and returns a
  [report](glossary.md#report):

  - [Accept](glossary.md#accept) checks the candidate.
  - [Test](glossary.md#test) runs the candidate over the state of the instance.
  - [Untest](glossary.md#untest) runs the original again.
  - [Assemble](glossary.md#assemble) keeps the candidate, and
    [cancel](glossary.md#cancel) keeps the original.

  The steps are those of the [online edit](glossary.md#online-edit) of a controller of the
  [conventional set](glossary.md#conventional-set).

  ```elixir
  {:ok, edit, forecast}    = Logex.Edit.accept(motor, candidate, state)
  {edit, state, report}    = Logex.Edit.test(edit, state)      # the candidate runs
  {edit, state, report}    = Logex.Edit.untest(edit, state)    # the original again
  {edit, state, report}    = Logex.Edit.test(edit, state)
  {program, state, report} = Logex.Edit.assemble(edit, state)  # the candidate stays
  ```

  | Step | Taken from | The host then scans | What the step does to the state |
  |---|---|---|---|
  | `accept/3` | no edit | the original | reads it for the forecast, and does not change it |
  | `test/2` | accepted, untested | the candidate | switches it to the candidate |
  | `untest/2` | testing | the original | switches it back |
  | `assemble/2` | testing | the candidate, and the edit ends | prunes it to the tags of the candidate |
  | `cancel/2` | accepted | the original, and the edit ends | does not change it, and the report is `[]` |
  | `cancel/2` | untested | the original, and the edit ends | prunes it to the tags of the original |

  ## The program that you scan

  `running/1` gives the program that you scan: the candidate under test, and the original in
  each other stage. Until the edit ends, give this program to `Logex.Runtime.call/4`,
  `Logex.Runtime.scan/2`, `Logex.Runtime.scan/3`, `Logex.Runtime.put_inputs/3` and
  `Logex.Runtime.restart/3`. After that, give them the program that `assemble/2` or
  `cancel/2` returned.

  A restart during an edit keeps the stage of the edit. The next switch starts again what
  the restart dropped. `Logex.Runtime` gives the duties of the host during an edit.

  ## Accept

  `accept/3` checks the 2 programs and the state, and changes nothing.

  It refuses a candidate that changes the type of a tag that both programs declare. Any
  inequality of the 2 `Logex.Tag` types is such a change, for example a `bool` and a `dint`,
  or a tag and a timer. For a user function block, the type is the name of the block and the kinds of its members,
  by the rules of [Function blocks](#module-function-blocks). A changed section or initial value is not a
  change of type. A warning in the candidate does not stop the accept.

  The refusal is `{:error, diagnostics}` at stage `:edit`, with every such change:

  - Each diagnostic is at the line where the candidate declares the tag.
  - The diagnostics are in the sequence of the lines.
  - Several members of 1 instance are on the 1 line of the instance, in the sequence of
    their paths.
  - A tag that you declared from Elixir has no line. Its diagnostic comes after those with a
    line.

  A diagnostic cites the file of the candidate, its `file`, which `Logex.compile_file/1`
  sets. For a candidate that you compiled from text, it cites no file.

  The [forecast](glossary.md#forecast) of the accept is the report that a test at that moment
  gives. A later test reads the state as it is at that later time.

  ## A switch

  A [switch](glossary.md#switch) is a `test/2` or an `untest/2`. It moves the state from the
  program that stops to the program that starts. It prunes nothing. It does not change `now`
  or `first`, so no switch makes a scan a first scan.

  These rules apply at a switch.

  - **A missing tag starts.** A tag that the program that starts declares, and that the state
    lacks, starts at its initial value (`Logex.Program.initial_env/1`). This is a tag that
    the candidate adds, or a tag that a restart during the edit dropped.
  - **The first test starts what the candidate adds.** At the first test only, every tag
    that the candidate adds starts at its initial value. This replaces the value that a plain
    swap left under its name.
  - **The first test restarts what does not fit.** At the first test only, a tag of the
    candidate whose value does not fit its declared type also starts.
    `Logex.Declarations.fits?/2` decides this. For a timer or a counter, the keys of its
    members decide it.
  - **Inputs.** The switch reports as `:input` each `var_input` of the program that starts
    that is not a `var_input` of the program that stops. This is a tag that the edit adds,
    gets back at an untest, or moves to that section. A `var_input` that one of the 3 rules
    before this one starts is also `:input`, because the host gives its value.

    A `var_input` of the program that stops that is not one of the program that starts is
    `:unread`. The edit removed it, or moved it to a different section. A change of section
    keeps the value.
  - **Held outputs.** See [Held outputs](#module-held-outputs).
  - **Initial values.** A tag keeps its value when both programs declare it with a different
    initial value. This rule is for each elementary type and for an array of one. An
    elementary type is a bool, an integer of any width, a bit string or a real. The new
    initial value applies when a restart next starts the tag.

    The switch reports an array element by element. It does not report a tag that a rule
    before this one started: `:added` or `:input` reports that. It also does not report a
    `var_input` of the program that starts, because a restart keeps its value.
  - **One-shots.** See [One-shots](#module-one-shots).
  - **Timers.** See [Timers](#module-timers).

  ## Timers

  A timer that a rule of the switch starts has its initial value. A timer that the switch
  keeps does not change, but its `.pre` and its `last` move by the rules of this section.
  The rules apply in the sequence in which this section gives them.

  ### The preset of a timer

  - **The last move is undone first.** Each switch records 2 values in the edit for each
    timer of one program or the other. They are the `.pre` that it left and the `.pre` that
    it found. The next switch of the edit first gives back the `.pre` that was found, if
    `.pre` is still equal to the `.pre` that was left. So an untest gives back exactly the
    `.pre` that its test found.

    If logic changed `.pre` after that switch, the next 2 rules apply instead. A new edit
    starts with an empty record. So it gives back no `.pre` that a switch of an earlier edit
    moved.
  - **Both programs run the instruction of the timer** (`ton`, `tof`, `tp` or `rto`). A
    `.pre` that is still at the preset of the program that stops moves to the preset of the
    program that starts. A `.pre` that logic changed stays.
  - **The instruction stops or comes back.** A timer on which the program that starts runs no
    instruction keeps its `.pre` frozen. A timer that the program that starts runs, and that
    the program that stops did not run, takes its preset. So if you remove an instruction and
    put it back with a new preset, `.pre` gets the value that a restart gives.

  ### The time of a timer

  The time of a timer runs only while a program that runs it holds the instance. It does not
  run while the instance is set aside (`Logex.Configuration.Edit`).

  The record of the edit keeps 2 times for the instance. One is the time from which the program
  that holds it holds it. The other is the time from which the other program held it before.

  Some switches only give the instance back. Such a switch occurs when no scan ran and no
  time passed since the last switch of this edit. It gives the instance back to the program
  that held it before, which holds it from the same time as before. It resumes no timer. For
  a lone instance, each switch with no scan since the last switch is such a switch, because
  only a scan moves its clock.

  Each other switch ends the hold of the program that stops, with or without a scan.

  ### A resume that a switch gives back

  A switch that only gives the instance back also gives back what the last switch of this edit
  did to `last`. That is a resume, or a resume that it gave back. This occurs if `last` still has the
  value which that switch left. Then `last` goes back to the value which that switch found. So a test and an untest with no scan between them leave the timers of the original as
  they were. The switch after such a give-back gives it back in turn.

  If time passed after the last switch, the program that it started held the instance, and
  the move stays. A switch does not give back a move that the last switch of an earlier edit
  made.

  ### A resume

  A timer resumes if all of these are true:

  - The program that starts runs it, and the program that stops does not.
  - Its `last` is before `now`.
  - It timed when it last ran. For a `ton` or an `rto`, `.en` is 1. For a `tof` in its delay
    or a `tp` in its pulse, `.tt` is 1.

  Its `last` moves on by the time that the program that stops held the instance, from the
  start of that hold to the switch. This is so with or without a scan, and whichever program
  scanned the instance last. The move is never more than the time since the timer last ran,
  `now - max(last, held)`, where `held` is the start of the hold.

  The time before that hold belongs to the other program, which runs the timer. The timer
  catches it up, as a frozen timer does. For example, a jump of the original froze a timer
  before a test. The timer keeps that frozen time across the scans of the candidate.

  If the hold of the program that stops started before the edit, `last` becomes `now`. Then
  the timer does not catch up the time since it last ran.

  A report names each move of `last` 1 time, by its net value: `:resumed` if `last` moves
  on, and `:resume_undone` if it moves back.

  ### The report of a preset

  Each move of `.pre` is reported as `:preset`. A `.pre` can stay, on a timer that the program
  that starts runs, and not be the preset of that program. It is then reported as
  `:preset_kept`.

  After a move of the `.pre` of a `ton` that the program that starts runs, the report can
  also forecast `.dn`:

  - `:dn_drops` means that `.dn` is 1, `.acc` is less than the new `.pre`, and `.dn` drops at
    the next scan with its rung true. It does not drop if at least `.pre` minus `.acc`, in
    the unit of the timer, passed by then since the timer last ran.
  - `:dn_rises` means that `.dn` is 0 while the timer times, and `.acc` is at or past the new
    `.pre`. `.dn` rises at that scan.

  The edit adds no latch: `.dn` is `.acc` compared with `.pre`, as `ton` counts them.

  A timer with `.en` 1 timed at its last run. At its next run, it catches up the time from
  that run to the switch. The forecast counts this time:

  - If `.acc` and this time together reach the new `.pre`, the forecast has no `:dn_drops`,
    because `.dn` cannot drop. This is the case for a timer that a jump or a false `cal`
    froze.
  - If `.dn` is 0, `.acc` is less than the new `.pre`, and `.acc` and this time together
    reach it, the forecast has `:dn_rises`. Its detail is `{acc, pre}`, with the `.acc` of
    the state. `.dn` rises at the next run of the timer with its rung true. So the forecast
    shows a lamp that only this catch-up lights at the first scan after the test.

  The same is true for an `rto`.

  ### The other timers

  Each of the `tof`, `tp` and `rto` timers follows every rule of timers, by its type. A change of the type of a timer, for example a `ton` that becomes a `tof`,
  needs a restart.

  A `tof`:

  - Its `.dn` changes with its `.pre` during its delay, when `.tt` is 1. If `.acc` is at or
    past the new `.pre` there, `:dn_drops` means that `.dn` drops at its next run. It does
    not drop if that run finds its rung true, which ends the delay with `.dn` set.
  - Its `.dn` also changes if its rung was true at its last run, `.en` 1, and `.pre` moves to
    0. The delay then ends on the scan of the falling edge. So `:dn_drops`, `{0, 0}`, forecasts
    the next run with its rung false. `.dn` drops at that run, after any number of runs with
    its rung true.
  - A `tof` blocks nothing. If an edit makes its rung false, its delay starts, and `.dn`
    stays set through the delay, as when the rung falls.

  A `tp`:

  - Its pulse changes with its `.pre` only while the pulse runs, when `.tt` is 1. If `.acc`
    is at or past the new `.pre` there, `:dn_rises` means that the pulse ends at its next
    run: `.tt` drops and `.dn` rises. If that run finds its rung false, `.dn` stays 0.
  - Its edge memory, `.en`, is blocked as the edge memory of a counter is, by its path, for
    example `horn_pulse.en`. So a `tp` that the edit adds while its rung is true, or whose
    rung it changes, starts no pulse at the switch.

  An `rto`:

  - It keeps `.dn` across a false rung. So its `.dn` changes with its `.pre` at its next run
    with its rung true.
  - `:dn_drops` means that `.dn` is 1 and `.acc` is less than the new `.pre`. `.dn` does not
    drop if at least `.pre` minus `.acc` of true rung passes by then.
  - `:dn_rises` means that `.dn` is 0, and that `.acc` is at or past the new `.pre`. It also
    applies if `.acc` reaches the new `.pre` with the time that the `rto` catches up. That
    is the case of an `rto` that timed at its last run.
  - `:dn_rises` is forecast with the rung true or false at the switch. `.dn` does not rise if
    the run that it forecasts finds its reset `r` set.
  - Its `r` is a member as the `r` of a counter is: a switch keeps it, and it is 0 in a new
    instance.

  ## Counters

  The `.pv` of a counter moves by the rules of the `.pre` of a timer. Each move is reported
  as `:preset` or `:preset_kept`. The counter keeps its count, `cv`, and its flags.

  After a move of the `.pv` of a counter that the program that starts runs, `:dn_drops` and
  `:dn_rises` forecast its done member. This is `q`, or `qu` for a `ctud`.

  At the switch, the member is `cv >= pv` against the old `.pv`. The forecast says what it
  becomes at the next run of the counter. Every run sets it, whatever its rung. The forecast does not hold if
  that run counts, resets or loads, which moves `cv` first. The `q` of a `ctd` is `cv <= 0`,
  which no `.pv` moves, so a `ctd` has no forecast.

  No counter is resumed, because a counter keeps no time.

  The edge memory of a counter, `cu` or `cd`, is blocked as the storage bit of a one-shot is,
  by its path, for example `boxes.cu`. Its `ctu` or `ctd` counts no edge at the next scan
  that runs it. So a counter that the edit adds while its rung is true counts nothing at the
  switch.

  - Each memory of an instruction is listed alone. So the 2 sides of a `ctud` are listed
    separately, and the rung of each side decides.
  - The switch compares the rungs without the preset of every counter and timer on them,
    because no power on a rung reads a preset. So a change of a preset alone loses no real
    edge.
  - No logic writes an edge memory. So it is listed only if its rung is not in the program
    that scanned last.
  - A counter inside an instance that a `cal` runs is blocked by its path, for example
    `s1.c.cu`, until a scan runs it.

  ## One-shots

  No switch writes a storage bit. A 1 that is written into a bit to arm it echoes into any
  rung that reads the bit. Instead, a switch lists bits in the `ons_blocked` of the
  instance.

  The next scan that runs the `ons` of a listed bit blocks it, as a first scan blocks every
  `ons` (`Logex.Instance`). The blocked `ons` passes no power, and it still writes its bit. At the top
  level, that is the next scan that does not skip its rung. Inside the instance of a function
  block, it is the next scan whose `cal` runs the body and does not skip its rung.

  A switch compares with the program that scanned last. It lists each `ons` of the program
  that starts in these cases:

  - The `ons` is not in an identical rung in that program. This is an `ons` that the edit
    adds, or whose rung it changes.
  - That program also writes its bit through a different instruction. Then the bit possibly
    does not hold the power that the `ons` received last.

  2 rungs are identical if they differ only in these:

  - their line numbers
  - the preset of each timer and counter on them
  - the spelling of a literal, because logex compares a literal by its value. So `16#ff` for
    `255` changes no rung.

  An `ons` that the edit does not touch is not listed, and it keeps a real edge on the scan
  of the switch. The same is true for an `ons` whose rung changes only in the preset of a
  `ton`, which no power on the rung reads.

  The `lbl` and the `jmp` of a rung are part of the rung:

  - An edit that labels the rung of a one-shot or of a pulse coil, or adds a `jmp` to it,
    blocks the one-shot 1 time. The cost is that a press that rises on the first scan after
    the switch is lost.
  - A label is a name. So a rung that moves leaves every jump as it was.
  - A `jmp` that an edit adds or removes freezes or frees its section from the switch. This
    blocks no one-shot whose rung it leaves unchanged.

  These rules say which program scanned last:

  - If a scan ran since the last switch, so that the `switched` of the `Logex.Instance` is
    false, it is the program that the switch stops.
  - If not, it is the program that this edit recorded at that switch.
  - If it is the program that the switch starts, its bits are as it left them. Then the
    switch lists none of the bits of that program. So a test and an untest with no scan
    between them lose no real edge.
  - If the last switch was a switch of an earlier edit, this edit does not know its programs.
    It takes the program that the switch stops as that program. A bit that is still listed
    stays listed if the program that starts has an `ons` on it. So a second edit before any
    scan cannot make a one-shot fire. At worst, a real edge is lost.

  Each listed bit is reported as `:ons_blocked`, with its value, which the switch does not
  change.

  ## Pulse coils

  The storage bit of a pulse coil follows every rule of a one-shot. The `osr` or `osf` of a
  listed coil sets no pulse at the next scan that runs it, and it still writes its 2 bits. The switch lists
  the coil in these cases:

  - The edit adds the coil.
  - The edit changes its rung. The kind of the coil, its pulse bit and its condition are part
    of the rung.
  - The program that scanned last also writes its storage bit in a different way.

  Its pulse bit is an ordinary `bool`. An output that an edit stops driving is held, as any
  output is (see [Held outputs](#module-held-outputs)). So if an edit removes a coil on the
  scan of its pulse, its pulse bit stays on.

  ## Held outputs

  A `var_output` of one program or the other is held if both of these are true:

  - The program that stops drove it. It wrote the tag through the write operand of an
    instruction, the storage bit of an `ons` included.
  - The program that starts does not drive it as a `var_output`. It removes the tag, moves
    it to a different section, or does not write it.

  An output that the program that starts drives only in part can have held parts. A held part
  is an element of an array, or a bit of a word or of an element, that the program that stops
  drove and the program that starts does not. The report names it by its path, such as
  `{:held, "o[1]", 1}` or `{:held, "w.1", 1}`. Its value is that of the state. The next scan
  gives the output whole, this part with it, so the host has no action to do for it.

  A write of a full word, a write through a tag subscript and a write of a bit that a tag
  numbers each count as a write of every part that they can reach.

  A held output keeps its value, as an output of a controller of the conventional set does,
  and the host holds its point. Every step reports it with a value, but a cancel from accept.
  The value is one of these:

  - The program that runs next shows the output: it is a `var_output` of that program that
    no logic of it writes. Then the value is the value of the state, which the
    next scan of that program gives the host. It can differ from the value that the point
    holds until that scan. This occurs after a restart, or if the program that stops wrote
    the tag as a `var`.
  - The program that runs next does not show the output. Then the value is the value that
    the point received last.

  The edit learns the value that a point received from the state, at a switch. The switch
  must stop the program that scanned last (`switched` is false), with no restart since
  (`first` is false). The edit keeps the value in its record of the instance. So it does not
  read the value again after a restart cleared it, or after logic that writes the tag as a
  `var` changed it. An output whose value the edit did not learn is not reported.

  A test, its forecast and an assemble report the outputs that the original drove and the
  candidate does not. An untest, and a cancel after an untest, report the reverse.

  ## A member input that logic stops writing

  A member input is a member of a built-in instance that logic can write. It is the `r`, `ld`
  or `pv` of a counter, the `r` of an `rto`, or the `.pre` of a timer. This rule applies to a
  member input, at any depth, of an instance that the program that starts declares. It
  applies if the program that stops writes the member through an instruction
  (`Logex.Walk.member_writes/1`), and the program that starts writes it through none.

  Such a member keeps its value, as a held output does. Each switch reports it by its path,
  with the value that it keeps, whatever that value is. For example,
  `{:unwritten, "lube.r", 1}` is a reset that stays set because the edit removed its rung. It
  holds the timer at 0 until a restart. The host has no action to do for it. The `.acc` of a
  timer is the output of the timer, and it is not reported.

  ## Retention

  An edit that only adds or takes away `retain` changes no value. A switch writes nothing for
  it. It reports each path whose retention the edit changes, as
  `{:retain_added, path, value}` or `{:retain_removed, path, value}`. The value is the value
  that the path holds. The next warm restart (`Logex.Runtime.restart/3`) of the program that
  runs after the switch keeps it, or does not. So does its next retained image
  (`Logex.Runtime.retained/2`).

  The retention of a path is the retention that each program gives it in its `retained`,
  where the nearest mark applies. So `non_retain` and no qualifier are the same. A mark that
  moves between an instance and its members reports only the paths whose retention it
  changes. It reports nothing if the same paths are kept.

  The paths are the leaves of the state that both programs declare:

  - A tag, an array of an elementary type and a built-in instance are 1 leaf each.
  - An instance of a user block is taken member by member, at any depth.
  - An array of instances of a user block is taken by `[*]`.

  A leaf whose retention differs is in the change. A leaf that only 1 program declares is not
  in the change: `:added` and `:pruned` report it.

  The report names the change as `retained` names a path:

  - It names a node whole if every leaf that the 2 programs together have under it is in the
    change. For example, `{:retain_added, "s1", %{...}}` is an instance whose every member is
    retained after the switch.
  - If not, it names each node under it that is whole in this way, such as `s1.count`.
  - `gates[*].count` is that member of every element of an array of instances. It is 1 entry
    for the array.

  The value is in the form in which a report gives a value to a host:

  - An array is a list.
  - The value of a `[*]` path is a list of the value of each element, in the sequence of the
    elements. A 2-D array is a list of its rows, as in
    `{:retain_added, "hs[*].ws[*].k", [[3, 3], [3, 3]]}`.
  - A value can hold an instance at any depth: an instance whole, an array of instances, or
    the elements of a `[*]` path. Such a value is exactly what the retained image
    (`Logex.Runtime.retained/2`) keeps of it. It is a map of the members that the type
    declares. It does not hold the `last` of any timer, or a member that the type does not
    declare. An example is
    `{:retain_added, "t1", %{"acc" => 20, "dn" => 0, "en" => 1, "pre" => 100, "tt" => 1}}`.

  These rules also apply:

  - A mark that moves inside an instance reports only the paths whose warm restart changes.
  - A member that only 1 version of a block declares is `:added` or `:pruned`. Then the other
    members of the instance are reported member by member, not the instance whole.
  - A tag that the candidate adds with `retain` is `:added` alone.
  - A qualifier that changes together with the type is refused for the type alone, as every
    change of type is. The message does not name the qualifier, and the accept reports
    nothing else.

  ## Assemble and cancel

  Assemble (from test) and cancel (after an untest) are not switches. Each prunes the state
  to the tags of the program that it keeps, and reports the held outputs.
  They block no one-shot. So a one-shot that the last switch blocked stays blocked until a
  scan runs it.

  A cancel from accept changes nothing and reports `[]`. Assemble and cancel report no
  `:retain_added` and no `:retain_removed`, because the switch reported them.

  ## The report

  A [report](glossary.md#report) is a sorted list of `{kind, name, detail}`, with at most 1
  [entry](glossary.md#entry) for each kind and name. The set of kinds is open: a host must
  accept a kind that it does not know.

  | Kind | Detail | Given by |
  |---|---|---|
  | `:added` | the initial value at which it started | a switch |
  | `:input` | the value that it reads. The host sends its real value before the next scan | a switch |
  | `:unread` | the value that it holds, 0 if the state lacks it. The host stops sending it | a switch |
  | `:initial_changed` | `{old, new}`, the 2 initial values. The running value stays | a switch |
  | `:preset` | `{from, to}`, the move of the `.pre` of a timer or the `.pv` of a counter | a switch |
  | `:preset_kept` | `{pre, preset}`: the `.pre` (`.pv`) stays, and is not the preset of the instruction that runs it | a switch |
  | `:dn_drops`, `:dn_rises` | `{acc, pre}`, as `ton` counts them, a negative `.acc` as 0. For a counter, `{cv, pv}` | a switch |
  | `:resumed` | the time in ms that is not caught up: `last` moves on by that many. It is the time that the program that stops, which does not run the timer, held the instance. Or a resume that was given back is given back in turn | a switch |
  | `:resume_undone` | the ms of the resume that the last switch of this edit made: `last` moves back by that many | a switch |
  | `:ons_blocked` | the value of the storage bit, unchanged. Its `ons` passes no power at the next scan that runs it, and its `osr` or `osf` sets no pulse. For an edge memory, its value. Its `ctu`, `ctd`, `ctud` or `tp` counts no edge at that scan | a switch |
  | `:held` | for an output that the next program shows, the value of the state, which its next scan gives. It can differ from the value that the point holds until that scan. If not, the value that the point received last. For a part of an output, such as `o[1]` or `w.1`, the value of the state | every step but a cancel from accept |
  | `:unwritten` | the value that it keeps: a member input that the program that stops writes and the program that starts does not | a switch |
  | `:pruned` | the value that it had | assemble, cancel |
  | `:retain_added` | the value that it holds, which a warm restart then keeps. An instance is as the retained image keeps it, without the `last` of a timer. Nothing is written | a switch |
  | `:retain_removed` | the value that it holds, which a warm restart then does not keep. An instance is as the retained image keeps it. Nothing is written | a switch |

  The writes that a report lists are `:added`, `:input`, `:preset`, `:resume_undone`,
  `:resumed` and `:pruned`. Apply them to the state before its step, and you get the state
  after it. The bits of its `:ons_blocked` entries, in their sequence, are then the block
  list that a switch leaves. A switch also sets `switched`. The other kinds give facts and
  forecasts.

  ## Arrays

  The type of an array is the type of its elements and its sizes. So an edit that changes one
  of the 2 is refused, as every change of type is. Examples are `int[8]` to `int[10]` or to
  `dint[8]`, `int[2,4]` to `int[8]`, and an array to a tag or a tag to an array:

  ```text
  line 1: `temps` is an array of 8 ints in the running program and an array of 10 ints in the candidate: a tag's type changes only with a restart
  ```

  An array that both programs declare moves whole, by its name. An array that only the
  candidate declares starts at its initial list, as any tag does.

  A changed initial list is reported element by element. Each element whose declared value
  differs is reported by its name, as in `{:initial_changed, "lim[1]", {20, 25}}`. An element
  that a list does not give has the initial value 0 of its type. An array of a block is reported by its
  path, as in `sh.buf[1]`. The running values stay.

  An element can be the storage bit of a one-shot or a bit of a pulse coil, as in
  `ons edge[2]`. It is on the block list by its name, with its subscripts by value,
  `edge[2]`, under every rule of a `bool`. A rung that only spells a subscript in a different
  way, `edge[16#2]`, is the same rung.

  A report gives the value of an array to the host as a list, or as a list of lists for more
  dimensions. An input of a host takes the same form. So the host can send an
  `{:input, "w", [0, 0]}` back as it is. An array inside the map of an instance that a switch
  starts is a list too.

  ## Function blocks

  An instance of a user function block keeps its type on 2 conditions. The block keeps its
  name, and each member that both versions declare keeps its kind, at any depth. So an edit can change the
  body of a block and the sequence and roles of its members. It can also add or drop members.

  logex refuses a member whose kind changes. It cites the member by its path, at the line of
  the instance that holds it:

  ```text
  line 4: `p.edge` is a bool in the running program and a dint in the candidate: a member's type changes only with a restart
  ```

  A block with a different name is a change of type of the instance:

  ```text
  … is an instance of `pulse` in the running program and an instance of `latch` in the candidate …
  ```

  A member whose kind changes in every element of an array of instances of a user block is
  refused 1 time, for the array. The refusal gives 1 path, with `[*]` for the subscripts of
  each array:

  ```text
  line 3: `ws[*].x` is a bool in the running program and a dint in the candidate, in every element: …
  ```

  For an array of blocks that hold such an array, the path is of the form `hs[*].ws[*].x`.

  Inside an instance that both programs declare, a switch moves each member as it moves a
  tag, by its path, such as `p.count`:

  - A member that the state lacks starts at its initial value.
  - At the first test, a member that the version of the candidate adds, or whose value does
    not fit, starts at its initial value too.
  - A kept member of any elementary type, or of an array of one, whose initial value changed
    keeps its value, and the switch reports it.
  - A timer follows the rules of timers.
  - An instance that the instance holds moves in the same way.

  For an array of instances inside a block:

  - An array of instances that the new version of a block adds starts whole, as an array tag
    does. So does an array of instances that the state holds none of, for example after a
    restart under a version that lacked it.
  - At the first test, an array of instances that the candidate adds starts whole over what a
    plain swap left.
  - Each such array is reported 1 time, by its path, with a list as its value, as in
    `{:added, "s1.lanes", [...]}`. No rule of its elements runs.
  - An array of instances that the state holds in other cases moves element by element.

  A member that only the version of the program that stops declares stays until assemble or
  cancel prunes it, by its path.

  ### A one-shot inside an instance

  An `ons` inside an instance that a `cal` runs is a one-shot of the program. Its bit is
  named by its path, such as `p.edge`. Its rung is a chain of rungs. The chain goes from the rung of the program that runs the
  outermost instance down to the rung of the body that holds the `ons`. A
  change to any rung of the chain blocks it, a change of the operands of a `cal` included. A
  change of the formals that the operands fill also blocks it, for example when you change
  the sequence of the inputs of the block.

  The bit stays blocked until a scan runs it. A scan in which the `cal` of its instance is
  false keeps it listed (`Logex.Instance`). A switch after such a scan lists it again if the
  program that starts has that `ons`. It does the same for a block that an earlier edit left
  pending.

  ### A timer inside an instance

  A timer inside an instance is resumed only if the program that starts runs it and the
  program that stops does not. logex reads this from the text of each program. It looks for a `cal` on a
  rung of the program, and of each block body, down to the instance. It also looks for the
  instruction of the timer in the body. It does not matter which program scanned the instance last.

  A timer that a `cal` of both programs runs is not resumed. If a false `cal` froze it, it
  catches up when its block runs next.

  A timer or an instance that only the program that stops declares stays. A `.pre` or a
  resume that the last switch of the edit moved is given back by its path.

  An output that a `cal` writes is driven by the program, as an output that any instruction
  writes is.

  ### The cost inside instances

  A bit inside an instance is named by its path. So the time of a switch, and of the scan
  right after it, grows linearly in the bytes of the block list. It does not grow linearly in
  the number of its one-shots. With a one-shot at every level of a chain of blocks, the time grows with the
  square of the depth. At the top level, where the name of a bit is 1 name, this cost does
  not occur.

  ## One edit per instance

  At accept, the edit builds 2 plans from the 2 programs alone, from the original to the
  candidate and back. So a plan cannot become stale. Each switch and each prune is a function
  of 1 plan, the record of the edit for 1 instance, and the state of that instance. The
  internal code of this is in `lib/logex/edit/plan.ex`. `Logex.Configuration.Edit`, the edit
  of a running configuration, builds the plans 1 time for each program type and calls them 1
  time for each instance. With this module, each instance takes a separate edit.

  A report names a tag by its name, and a member inside an instance by its path.

  ## Errors

  A wrong argument from the host raises `ArgumentError`, in these cases:

  - At accept, an argument that is not a program. The message is the message of the runtime.
  - A program that the host edited by hand after it compiled
    (`Logex.Program.edited_by_hand/1`). The accept checks the running program first and then
    the candidate, with the messages of the runtime.
  - A candidate whose name is not the name of the running program. 2 programs with no name
    count as 1 name.
  - An argument that is not an edit.
  - A state that is not of the running program. The runtime also refuses a state that does
    not fit the program that `running/1` gives, with its messages. For example, the state holds a value
    outside the type of its tag, or it lacks a timer.
  - A step at the wrong stage.

  A step checks the edit, then the state, then the stage.

  logex does not detect these cases, which are outside the host contract, because only the
  edit of a configuration carries a generation:

  - a scan of the program that the edit does not run
  - 2 edits of 1 instance at the same time
  - a step on an edit that ended or that a different edit superseded
  - an edit accepted against a program that the state does not run
  - an edit that you built or changed by hand

  The program that the state runs is set by the last of these:

  - `Logex.Runtime.instance/1` or `Logex.Runtime.instance/2`
  - `Logex.Runtime.restart/3`
  - a scan
  - `assemble/2` or `cancel/2` of this module

   A plain swap is a scan of the new program. So
  after it, the state runs the program that you swapped in.

  A test and an assemble between the same 2 scans leave the state with the candidate. So you
  can accept a new edit against the candidate before any scan, and no edit against the
  original.
  """

  alias Logex.{Declarations, FbType, Program, Runtime}
  alias Logex.Edit.Plan

  @enforce_keys [:original, :candidate, :stage, :plans, :record]
  defstruct [:original, :candidate, :stage, :plans, :record]

  # Published text: OE-1.
  @typedoc """
  A staged edit of a lone instance. It is opaque: the host holds it between the steps and
  gives it to the next step.
  """
  @opaque t :: %__MODULE__{}

  @typedoc "The stage of an edit: accepted, under test, or untested."
  @type stage :: :accepted | :testing | :untested

  @typedoc """
  What a step did, as a sorted list. Each entry has a kind of the table of
  [The report](#module-the-report), the path that it names and its detail, for example
  `{:preset, "t1", {5000, 6000}}`. The set of kinds is open: a host must accept a kind that
  it does not know.
  """
  @type report :: [{kind :: atom, path :: String.t(), detail :: term}]

  # Published text: decision 513, whose figures are RV-20's.
  @doc """
  Accepts `candidate` beside `running`, the program that `state` is an instance of. It returns
  `{:ok, edit, forecast}`, where the forecast is the report that a test at that moment gives.
  It returns `{:error, diagnostics}` if the candidate changes the type of a tag. Nothing is
  changed.

  **Its cost.** An accept walks what both programs write. It counts a write through a tag
  subscript, `move x lane_t[i].pre`, as a write of every element that the subscript can reach.
  So its cost grows as the number of such writes times the number of elements of the array.

  For example, a sorter's `var lane_t ton[4096]` with 40 such rungs takes about 0.5 s to
  accept. A sorter with `ton[65536]` and 10 such rungs takes about 4.8 s. Each figure is the
  least of 3 runs on 1 machine. The caller does the work of the accept. So the HMI that asked
  for it waits, and nothing else waits.
  """
  @spec accept(Program.t(), Program.t(), Logex.Instance.t()) ::
          {:ok, t, report} | {:error, [Logex.Diagnostic.t(), ...]}
  def accept(running, candidate, state) do
    checked!(running)
    checked!(candidate)
    named!(running, candidate)
    accepted(Plan.retyped(running, candidate), running, candidate, checked(running, state))
  end

  defp accepted([], running, candidate, state) do
    plans = Plan.plans(running, candidate)

    edit = %__MODULE__{
      original: running,
      candidate: candidate,
      stage: :accepted,
      plans: plans,
      record: Plan.record()
    }

    {_state, _record, forecast} = Plan.switch(plans.test, Plan.record(), state, true)
    {:ok, edit, forecast}
  end

  defp accepted(diagnostics, _running, _candidate, _state), do: {:error, diagnostics}

  @doc "Runs the candidate over the state, from accept or after an untest."
  @spec test(t, Logex.Instance.t()) :: {t, Logex.Instance.t(), report}
  def test(edit, state) do
    edit = edit!(edit)
    tested(edit, state!(edit, state))
  end

  defp tested(%__MODULE__{stage: stage} = edit, state) when stage in [:accepted, :untested] do
    {state, record, report} =
      Plan.switch(edit.plans.test, edit.record, state, first_test?(stage))

    {%{edit | stage: :testing, record: record}, state, report}
  end

  defp tested(edit, _state), do: stage!(edit, "test", "accepted or untested")

  defp first_test?(:accepted), do: true
  defp first_test?(:untested), do: false

  @doc "Runs the original again over the same state, from test."
  @spec untest(t, Logex.Instance.t()) :: {t, Logex.Instance.t(), report}
  def untest(edit, state) do
    edit = edit!(edit)
    untested(edit, state!(edit, state))
  end

  defp untested(%__MODULE__{stage: :testing} = edit, state) do
    {state, record, report} = Plan.switch(edit.plans.untest, edit.record, state, false)
    {%{edit | stage: :untested, record: record}, state, report}
  end

  defp untested(edit, _state), do: stage!(edit, "untest", "under test")

  @doc """
  Keeps the candidate, from test, and ends the edit. It prunes what only the original
  declares. It returns the candidate, the program that the host scans from then on.
  """
  @spec assemble(t, Logex.Instance.t()) :: {Program.t(), Logex.Instance.t(), report}
  def assemble(edit, state) do
    edit = edit!(edit)
    assembled(edit, state!(edit, state))
  end

  defp assembled(%__MODULE__{stage: :testing} = edit, state) do
    {state, report} = Plan.prune(edit.plans.test, edit.record, state)
    {edit.candidate, state, report}
  end

  defp assembled(edit, _state), do: stage!(edit, "assemble", "under test")

  @doc """
  Keeps the original and ends the edit. From accept, it changes nothing. After an untest, it
  prunes what only the candidate declares. It returns the original.
  """
  @spec cancel(t, Logex.Instance.t()) :: {Program.t(), Logex.Instance.t(), report}
  def cancel(edit, state) do
    edit = edit!(edit)
    cancelled(edit, state!(edit, state))
  end

  defp cancelled(%__MODULE__{stage: :accepted} = edit, state), do: {edit.original, state, []}

  defp cancelled(%__MODULE__{stage: :untested} = edit, state) do
    {state, report} = Plan.prune(edit.plans.untest, edit.record, state)
    {edit.original, state, report}
  end

  defp cancelled(edit, _state), do: stage!(edit, "cancel", "accepted or untested")

  @doc """
  The program that the host scans: the candidate under test, and the original in each other
  stage.
  """
  @spec running(t) :: Program.t()
  def running(edit), do: run(edit!(edit))

  defp run(%__MODULE__{stage: :testing, candidate: candidate}), do: candidate
  defp run(%__MODULE__{original: original}), do: original

  @doc "The stage of the edit: `:accepted`, `:testing` or `:untested`."
  @spec stage(t) :: stage
  def stage(edit), do: edit!(edit).stage

  # ---- host mistakes ----------------------------------------------------------------------

  # The runtime's own messages for a non-program, a function block type among them, and
  # for one edited by hand (`Logex.Program.edited_by_hand/1`, decisions 182 and 197),
  # checked once, where a program is first handed in (decision 190): here, the program
  # running as well as the candidate (decision 200), the program running first, so that
  # one swapped into the instance by hand after its check is refused before an edit
  # plans from it.
  defp checked!(program) do
    program!(program)
    computable!(Program.edited_by_hand(program))
  end

  defp program!(%Program{tags: tags, rungs: rungs}) when is_map(tags) and is_list(rungs),
    do: :ok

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

  defp named!(%Program{name: name}, %Program{name: name}), do: :ok

  defp named!(%Program{name: running}, %Program{name: candidate}),
    do:
      raise(
        ArgumentError,
        "the candidate is #{named(candidate)}, but the running program is #{named(running)}: " <>
          "an edit keeps the program's name"
      )

  # A program's name is the host's, a program edited by hand may hold anything there, so
  # it is quoted through the cut: text whole up to 4,096 bytes and cut past them (decision
  # 613), anything else as `inspect/1` shows it, a long number cut (RV-32's review, F1).
  defp named(nil), do: "an unnamed program"
  defp named(name), do: Logex.Lexer.quoted_text(name)

  defp edit!(%__MODULE__{} = edit), do: edit

  defp edit!(other),
    do:
      raise(
        ArgumentError,
        "expected a %Logex.Edit{} from Logex.Edit.accept/3, got: #{Logex.Lexer.inspected(other)}"
      )

  # The runtime's checks, and so its messages: put_inputs/3 with no inputs checks the
  # program and the state, and changes nothing.
  defp checked(program, state), do: Runtime.put_inputs(program, state, %{})

  defp state!(edit, state), do: checked(run(edit), state)

  defp stage!(%__MODULE__{stage: stage}, step, wanted),
    do: raise(ArgumentError, "#{step} takes an edit #{wanted}, but this one is #{shown(stage)}")

  defp shown(:testing), do: "under test"
  defp shown(stage), do: Atom.to_string(stage)
  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
