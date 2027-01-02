defmodule Logex.Configuration.Edit do
  # Published text: OE-1, OE-2, M4-2, M5-13, M6-7, RV-3 and RV-10; docs/organisation.md §4.9;
  # fixes F5, F11 and F15; decisions 20, 25, 27, 40, 43 to 45, 49, 55 to 66, 96, 129, 139, 157,
  # 188, 200, 232, 244, 278, 302, 315, 339 to 341, 343, 347, 374, 386 to 388, 422 to 424,
  # 428 and 721 to 725, and the review after Milestone 6.
  @moduledoc """
  Changes a configuration that runs, as a staged online edit of the whole plant.

  This module is part of the [host contract](host-contract.md).

  ## The steps

  You give a [candidate](glossary.md#candidate) configuration to take the place of the
  original, the configuration that a resource (`%Logex.Runtime{}`) runs. You accept the
  candidate against that resource, test it in the resource, untest it, and assemble or cancel
  the edit. The steps and the [report](glossary.md#report) are those of `Logex.Edit`, over a
  whole plant. Each step runs between 2 cycles and returns a report.

  ```elixir
  {:ok, edit, forecast}     = Logex.Configuration.Edit.accept(runtime, candidate)
  {edit, runtime, report}   = Logex.Configuration.Edit.test(edit, runtime)   # the candidate runs
  {edit, runtime, report}   = Logex.Configuration.Edit.untest(edit, runtime) # the original again
  {edit, runtime, report}   = Logex.Configuration.Edit.test(edit, runtime)
  {config, runtime, report} = Logex.Configuration.Edit.assemble(edit, runtime)
  ```

  | Step | Taken from | `Logex.Runtime.cycle/3` then runs | What the step does to the resource |
  |---|---|---|---|
  | `accept/2` | no edit | the original | reads it for the forecast, and does not change it |
  | `test/2` | accepted, untested | the candidate | switches it to the candidate |
  | `untest/2` | testing | the original | switches it back |
  | `assemble/2` | testing | the candidate, and the edit ends | prunes it to the candidate |
  | `cancel/2` | accepted | the original, and the edit ends | changes only its generation, and the report is `[]` |
  | `cancel/2` | untested | the original, and the edit ends | prunes it to the original |

  The resource carries the configuration that it runs, so the host chooses nothing to scan.
  `running/1` gives the configuration that a cycle runs, and the host keeps the runtime that
  each step returns. A `Logex.Runtime.restart/2` during an edit keeps the stage of the edit.

  ## Accept

  `accept/2` reads the running configuration from the resource. It checks the candidate
  against that configuration and the resource, and changes nothing.

  Its [forecast](glossary.md#forecast) is the report that a test at that moment gives. logex
  computes the switch over the resource as it is, and discards the result. A later test reads
  the resource as it is at that later time.

  ### What accept refuses

  The accept returns `{:error, diagnostics}` at stage `:edit` for what can change only with a
  restart:

  - A task that is added or removed, the line of the continuous task included.
  - A task that becomes continuous, or a continuous task that becomes timed, with the same
    name. This is the only refusal for that task, so no instance that names it is reported as
    moved.
  - A task whose `single` is added, removed or changed.
  - An event task whose interval is added or removed.
  - An instance that both configurations run as 1 type, and that moves to a different task,
    or to or from no task.
  - A global whose type changes.
  - A change of located I/O.
  - In each program type that an instance runs as that type in both configurations, every
    change of type that `Logex.Edit` refuses. A member is named by its path.

  For the move of an instance, an instance with no task and an instance `with` the continuous
  task are in 1 place. So you can add or remove `with main` on such an instance, and it does
  not move. A refusal names the continuous task where the configuration declares it.

  For located I/O, a located global that is added, removed or moved is refused. So is a
  global that gets a location, or loses it. A device is only the prefix of the names of its
  points.

  A located array is compared by the range that its elements occupy, `card.i.0` to
  `card.i.7`. So an array that grows or shrinks is refused for its range, and only for its
  range. An unlocated array that grows is refused for its type.

  ### The sequence of the refusals

  - The refusals of the configuration come first. They are in the `file` of the candidate, in
    the sequence of the lines of their elements.
  - An element that only the running configuration has comes last, with no line. Its message
    names its line in the running configuration. The removed tasks come before the removed
    located globals, both in the sequence of that configuration.
  - Then come the refusals of the program types. The types are in the sequence of their first
    such instance in the candidate. The refusals of a type are in its `file`.

  A warning in the candidate does not stop the accept.

  The accept also refuses some connections with a held point, as
  [A held point stays held](#module-a-held-point-stays-held) says. These are the cases, for
  the `var_output` that a switch sets to hold the point:

  - Its type is not the type of the point.
  - A rung of its program reads it.
  - The configuration that starts also wires it to a different point.

  A refusal of a connection of the candidate is at its line, among the other refusals. A
  refusal of a connection of the running configuration that an untest holds comes after the
  other refusals of the configuration. The refusals of the program types come after it. Its
  message names the line of the connection in the running configuration.

  ## A switch

  A [switch](glossary.md#switch) is a `test/2` or an `untest/2`. It moves the resource from
  the configuration that stops to the configuration that starts, and writes that
  configuration into the resource, which then runs it. It prunes nothing, with 1
  exception: see [The first test](#module-the-first-test).

  ### The first test

  At the first test of an edit, the resource runs the original, and it holds no data of this
  edit. So an instance that is set aside, or a global that the original does not declare, is
  from an earlier edit. That edit was accepted over the same resource with a different
  candidate, and it never ended.

  The switch drops these before it starts anything, as a prune does:
  `{:instance_pruned, name, type}` and `{:pruned, name, value}`. So no instance comes back,
  and no global keeps a value, that the programs of this edit never ran. A candidate that
  runs or declares it again starts it as `Logex.Runtime.start/1` does.

  ### A kept instance

  A kept instance is an instance that both configurations run as 1 program type. It moves by
  the switch of `Logex.Edit` for 1 instance, with 1 plan for each program type and direction,
  built at accept. Its reports are named by its path, as in `m1.t1`.

  - The switch merges each global into the state of the instance by the `var_external` tags
    of the program that stops.
  - After the switch, it splits off each `var_external` of the program that starts. It also
    splits off each `var_external` of the program that stops that the other program does not
    declare. So the state of no instance holds a global.
  - The plan knows the `var_external` tags. So no start rule starts one, and no
    `:initial_changed` names one.

  No switch writes a global:

  - A `var_external` of the program that starts can be an ordinary tag of the program that
    stops, or a tag that it does not declare. The switch drops that value of the instance, as
    `{:joined, path, {own, global}}`, where `own` is nil if it had none. The instance reads
    the shared global from its next scan.
  - A `var_external` of the program that stops can be an ordinary tag of the program that
    starts. That tag then keeps the value of the global, as `{:left, path, value}`.

  ### The timers of a kept instance

  A timer resumes from the clock of the resource. The switch gives the instance that clock as
  its `now`, and it reads the `now` of the instance first. The rules are those of
  `Logex.Edit`. The time of a timer runs only while a program that runs it holds the
  instance. It does not run while the instance is set aside.

  - A switch with no scan of the instance and no time since the last switch of this edit only
    gives the instance back. It goes back to the program that held it before. The switch
    gives back what the last switch moved, and resumes nothing more.
  - Each other switch ends the hold of the program that stops, with or without a scan,
    whichever program scanned last. A timer can be one that the program that stops does not
    run and the program that starts runs. That hold alone resumes it, and the time before the
    hold is caught up. So a timer comes back with exactly the time that it had, by the clock of the
    resource.
  - The `elapsed_ms` of a step moves no clock. So each switch occurs at the `now` of the
    resource, which is the time of its last cycle. The time from that cycle to the step goes
    to the program that holds the instance after the step. The `last` of a timer is never
    past the `now` of its instance.

  ### An instance that a switch adds or brings back

  This rule is for an instance that only the configuration that starts runs. It is also for
  an instance that the started configuration runs as a different program type, which can run
  on a different task.

  - If an earlier switch of this edit set the instance aside, it comes back as it was, as
    `{:instance_back, name, type}`. Its `now` is that of the resource.
  - If not, logex starts it as `Logex.Runtime.instance/1` does, and drops its `var_external`
    tags as `Logex.Runtime.start/1` does, as `{:instance_added, name, type}`.

  In an instance that comes back, a timer that timed when the instance was set aside resumes.
  It resumes by the time for which the instance was aside, and only by that time. The report
  gives `:resumed` by the path of the timer, because the edit stopped the instance, not its
  logic.

  This is so at any depth. It is so for an element of an array of timers or of instances of a
  user block too, such as `c1.lube[1]` or `c1.oil[1].lube`. The program that held the
  instance before it was set aside held it for a time. The timer catches up that time.

  ### What a switch sets aside

  An instance that only the configuration that stops runs is set aside, as is the old state
  of a retyped instance. It stays unused and is never scanned:
  `{:instance_stopped, name, type}`.

  ### Globals

  - A global that only the configuration that starts declares starts at
    `Logex.Configuration.initial/1`, as `{:added, name, value}`. This occurs at the switch
    that first finds it missing.
  - A global that only the configuration that stops declares stays unused. So an instance
    that is set aside and reads it finds it if it comes back.
  - A kept global whose initial value changed keeps its value until a restart
    (`Logex.Runtime.restart/2`) starts it. The report is
    `{:initial_changed, name, {old, new}}`.
  - A kept global can get `retain`, or lose it, by the edit. It keeps its value, and nothing
    is written. The report is `{:retain_added, name, value}` or
    `{:retain_removed, name, value}`, with the value that it holds. The next warm restart
    keeps that value, or puts back the initial value. `non_retain` and no qualifier are the
    same.

  ### Tasks

  A task whose interval changed is next due at `min(next_due, now + new interval)`, as
  `{:interval, task, {old, new}}`. The report also gives `{:next_due, task, {from, to}}` if
  this moves it. Here, `now` is the time of the step:

  - It is the `now` of the resource plus the `elapsed_ms` since its last cycle. `test/3` and
    `untest/3` take `elapsed_ms`, and `accept/3` takes it for its forecast. It is 0 if you do
    not give it.
  - So a host whose clock moved on since the last cycle, as that of `Logex.Runner` does,
    counts the new interval from the edit.
  - The step moves no clock. The `now` of the resource and that of a resumed timer stay the
    time of the resource.
  - The last sample of the trigger stays, so no switch fires an event.

  A task whose priority changed is reported as `{:priority, task, {old, new}}`. The sort of
  the next cycle reads it, so it needs no state.

  A task whose watchdog changed is reported as `{:watchdog, task, {old, new}}`, in ms, with
  500 for no watchdog. So a line that had none and that gets `watchdog 500` reports nothing.
  The runner reads the watchdog at each step that it times, and the resource holds no state
  for it.

  ### The sequence of the instances and the tasks

  The sequence of the instances on each task, and of the tasks, is configuration, not state.
  So you can change it. A change is reported if the names that both configurations have there
  change their sequence among themselves: `{:order, task, names}`.

  - For the instances of a timed task, `task` is the name of that task.
  - For the instances with no task, `task` is `:none`, or the name of the continuous task if
    one is declared. Under that name, those instances and the instances `with` it are 1
    sequence.
  - `:tasks` is the sequence of the timed tasks. The place of the continuous task among them
    is no sequence, because it is never due and takes part in no tie.
  - `names` is every name there, in its new sequence.

  The switch derives the wiring again from the configuration that starts. So an instance
  reads a new connection of a `var_input` at its next scan.

  ## Held outputs

  A configuration drives a global if a connection copies out a `var_output` that its program
  writes (`Logex.Walk.writes/1`). It also drives it if a program writes it through a
  `var_external`. A program that writes an array by its elements drives only these elements.
  A write through a tag subscript drives the array whole.

  A step can stop a configuration that drives a global, and start one that declares it and
  does not drive it. The global then holds its value. Every step of that direction reports
  it: `{:held, global, value}`. The value is its value in the resource. For an output point,
  the outputs of the next cycle give it.

  A program that stops can write a `var_output` that the program that starts does not. A
  connection can copy it out, and it then copies out a frozen value. So its point holds too.

  Each held `var_output` of a kept instance is also reported by its path, as
  `Logex.Edit` reports it. So a held point is named 2 times: as the point that the operator
  sees, and as the output that the programmer changed. A held element is reported only as the
  element of its global.

  A word can be driven only in part. Each bit that the configuration that starts does not
  drive is reported by the name of the global, as in `{:held, "l.1", 1}` or
  `{:held, "g[2].3", 1}`. A bit that a connection copies out of a `var_output` is held too, by
  the rules of the next sections: `{:holds, "m1.w.1", 1}`. If the program of the instance
  drove the bit, the report has its path also, `{:held, "m1.w.1", 1}`.

  A test, its forecast and an assemble report what the original drives and the candidate does
  not. An untest, and a cancel after an untest, report the reverse. logex reads both from the
  2 configurations alone, 1 time at accept.

  ## A held point stays held

  A connection can copy out a `var_output` that no rung of its program writes. It copies its
  frozen value out at every cycle. Such a connection of the configuration that a switch
  starts can drive a held global, or an element of an array held whole. Then the `var_output`
  starts at the value of the global, as `{:holds, "m2.aux", 0}`, by the path of the instance.
  So the point holds, as the forecast and every report say, until a rung writes the
  `var_output`.

  These include:

  - A `var_output` that the candidate wires for the first time, in a kept instance.
  - A `var_output` in an instance that the switch adds or retypes.
  - An element of an array `var_output`, as in `{:holds, "m2.o[1]", 0}`.

  In a kept instance, logex writes the `var_output` before the switch of the plan if the state
  holds it. Then the reports of the switch are of the value after the write. If only the
  program that starts declares it, logex writes it after the switch of the plan.

  A `var_output` that already holds the value is not written.

  ### An array wired whole

  In the configuration that a switch starts, an array `var_output` wired whole drives only
  the elements that its program writes. If the program writes any element through a tag
  subscript, it drives the whole array. So each element that it copies out frozen is held, as
  in `{:holds, "m1.o[2]", 0}`.

  In the configuration that a switch stops, it drives the array whole if its program writes
  any element of it. But take an element that a kept instance copies out frozen through the
  same connection in both configurations. Neither direction holds it, because it does not
  change.

  ### A point that a new connection copies out

  A point also holds in this case. The configuration that a switch starts copies it out
  frozen and does not otherwise drive it, and one of these is true:

  - The configuration that stops does not make that connection.
  - It makes the connection, but of an instance that it runs as a different type.

  The report is `{:held, global, value}`, as for other held points. These are examples:

  - A point rewired from a `var_output` that no rung writes to a different one: `m1.aux k2`
    becomes `m1.aux2 k2`.
  - A point that no connection drove, newly wired from such a `var_output`.
  - A point that a retyped instance copies out through the same connection in both, where the
    `var_output` of the new type is a different one.

  This applies to a scalar, to an element, and to each element of an array wired whole that
  its program does not write. It applies in both directions, an untest included. So the point
  keeps its value until a rung writes the `var_output`.

  ### A `var_output` of a different type

  A `var_output` whose type is not the type of its point cannot hold every value of the
  point. So accept refuses a connection where a hold must set such a `var_output`. This
  includes a connection of a point of the
  [previous kind](#module-a-point-that-a-new-connection-copies-out). The message says that
  the candidate holds the global, or that an untest holds it.

  A connection of a kept instance that both configurations make is excepted. It copied the
  value of the point out, so it holds that value from the first run of the instance on.
  The exception does not apply if a program of the configuration that stops also writes the
  point through a `var_external`. Then the point has 2 writers, and the `var_output` can hold
  a different value. This is also so for the exceptions of the next 2 sections.

  Before that run, a `var_output` whose type does not hold the value of the point stays as it
  is.

  ### A `var_output` that a rung reads

  The accept refuses a connection for which a hold sets a `var_output` that a rung of its
  program reads, as in `xic aux ote lamp`. These are reads of the `var_output`:

  - A read of the tag in any slot that reads, for example by a compare, an add or a move.
  - For an element of an array: a read of `o[1]`, of `o[i]`, or of any element through a tag
    subscript.
  - A read of a bit of the `var_output`, such as `w.3`.
  - A read of the tag as a tag subscript or a bit number in any slot, a slot that writes
    included: `xic a[idx]`, `ote o[idx]` or `xic w.[n]`.
  - For an array `var_output` held whole: a read of any element of it.

  The reason is that the hold turns the lamp off, and the report says only that `aux` holds:

  ```text
  `m1.aux` is a var_output no rung of `motor` writes and line 9 of `motor` reads, wired to `k2`, a global the candidate holds: ...
  ```

  A connection of a kept instance that both configurations make is excepted. It holds the
  value of the point from the first run of the instance on.

  - The accept still refuses it if the `var_output` that a rung reads holds a value that is
    not the value of its point. Only a start or a restart before that first run leaves such a
    value.
  - The accept takes it after the instance ran.
  - No switch starts such a `var_output` at the value of its point. So a restart after accept
    leaves it as it is.

  The message of the first of these is like this:

  ```text
  ... and holds 0 where `k2` holds 1 until `m1` first runs after a start or a restart: ...
  ```

  ### A `var_output` wired to 2 points

  A connection can hold a point while the configuration that starts also wires its
  `var_output`, or an element of it, to a different point. The accept refuses such a
  connection. For example, `m1.aux` is held at the 0 of `k3` and wired to `k2` at 1. Such a hold moves `k2` while every report says only that `k3`
  holds, so the accept refuses it:

  ```text
  `m1.aux` is a var_output no rung of `motor` writes, wired to `k3`, a global the candidate holds, and to `k2`: holding it would move `k2`, so a held point is wired to a var_output that drives another point only with a restart
  ```

  This includes an element that is wired alone and also in its array wired whole, in both
  directions. The connections of a kept instance that both configurations make are excepted,
  because they hold 1 value, that of the `var_output`.

  This is so only after the first run of the instance. Before it, 2 points that an assembled
  edit wired to 1 `var_output` can hold 2 values. Then accept refuses the edit, and accepts it
  after the instance ran.

  ### An untest of an instance that did not run

  An instance that did not run can have a `var_output` and a point of 2 different values.
  For example, an instance on an event task has a `var_output` that starts at 1, and its
  point is at 0. The first run of the instance then copies the value to the point.

  If the instance did not run after the test, the untest leaves such a `var_output` as the
  test found it. It gives no `:holds` for it and no `:held` for its point. Cycles that ran
  only other instances do not change this. A cancel after this untest does the same. So the
  original continues as if there was no edit.

  The untest holds the point, as it holds each other held point, in these cases:

  - The instance ran after the test.
  - A restart occurred after the test.
  - The candidate changed the value of the point.

  ### The next switch gives holds back

  The next switch of the same edit first gives back each write of a hold, in an instance that
  both configurations run as 1 type. It does so only where the `var_output` still holds what
  the hold wrote, with no restart since. The report is `{:hold_undone, "m1.aux", 1}`, as a
  resume is given back. So a test and an untest with no cycle between them leave the state as
  it was. No copy-out of the configuration that starts meets the hold of the other.

  The next switch sets aside an instance that this switch adds or brings back. The switch
  after that takes its hold again.

  logex reads a restart from the restart count of the resource. Each
  `Logex.Runtime.restart/2` increases that count by 1. So no cycle after the restart, and no switch before the
  first scan of the instance, makes a give-back overwrite what the restart left.

  Assemble and cancel report each held point too, but not a point that an
  [untest of an instance that did not run](#module-an-untest-of-an-instance-that-did-not-run)
  left. They start each such `var_output` of the configuration that they keep at the value of its point again, if it holds a different
  value. Only a restart since the last switch leaves a different value. The report is
  `{:holds, "m1.aux", 0}`, so the point holds as they report.

  ## Assemble and cancel

  Assemble (from test) and cancel (after an untest) are not switches. Each prunes the
  resource to the configuration that it keeps:

  - Each kept instance is pruned by the plan of its type, by path, as `Logex.Edit` prunes an
    instance.
  - Every instance that is set aside is pruned: `{:instance_pruned, name, type}`.
  - Every global that the kept configuration does not declare is pruned:
    `{:pruned, name, value}`.

  Each prune also drops whatever an instance of the kept configuration holds that its running
  program does not declare. This is so at any depth, and whatever put it there, for example a
  tag that a superseded edit switched in: `{:pruned, "m1.spare", 4}`. The report names it by
  its path, with the kind of `Logex.Edit`.

  A cancel from accept changes only the generation of the resource, which it increases by 1,
  and reports `[]`. So what a superseded edit left stays, unused. The first test of the next
  edit, its next prune or a restart drops it.

  ## A restart during an edit

  A restart restarts the instances of the configuration that the resource runs. It drops the
  instances that are set aside, and the globals that only the other configuration declares.
  It keeps the generation and the stage of the edit. The next switch starts again what the
  restart dropped, with `:instance_added` and `:added`.

  The restart increases the restart count of the resource. So the next switch gives back none
  of the holds of the last switch. The next assemble or cancel holds each held point again.

  ## The report

  A report is a sorted list of `{kind, name, detail}`, with at most 1
  [entry](glossary.md#entry) for each kind and name. The set of kinds is open: a host must
  accept a kind that it does not know. A global, a task or an instance is named by its name,
  because they share 1 namespace. Anything inside an instance is named by its path.

  The switch and the prune of each kept instance give the kinds of `Logex.Edit`, by path, as
  in `{:preset, "m1.t1", {5000, 6000}}`. The table of that module gives them, for example:

  - A member input that no logic of the program of the instance writes after the edit:
    `{:unwritten, "m1.lube.r", 1}`.
  - A path of the instance whose retention the edit changes:
    `{:retain_added, "t1.boxes", %{...}}`. A global whose retention changes is reported by
    its name.

  The configuration gives these kinds:

  | Kind | Name | Detail | Given by |
  |---|---|---|---|
  | `:instance_added` | instance | its program type: started as `Logex.Runtime.instance/1` starts it, with no `var_external` | a switch |
  | `:instance_stopped` | instance | its program type: set aside, its state kept unused | a switch |
  | `:instance_back` | instance | its program type: back from aside as it was set aside, its timers resumed | a switch |
  | `:instance_pruned` | instance | its program type: its state dropped | assemble, cancel, and a first test for what a superseded edit set aside |
  | `:added` | global | the initial value at which it starts | a switch |
  | `:initial_changed` | global | `{old, new}`: the running value stays until a restart, and a warm restart keeps a retained global | a switch |
  | `:retain_added` | global | the value that it holds, which a warm restart then keeps. Nothing is written | a switch |
  | `:retain_removed` | global | the value that it holds, which a warm restart then does not keep. Nothing is written | a switch |
  | `:pruned` | global | the value that it had | assemble, cancel, and a first test for what a superseded edit kept unused |
  | `:held` | global | its value, which nothing drives, an array's as a list | every step but a cancel from accept |
  | `:holds` | `instance.member` | the value of the held global, at which a `var_output` that no rung writes, wired to it, starts | a switch, and assemble and cancel where a restart since the switch left it a different value |
  | `:hold_undone` | `instance.member` | the value that it had before the last switch of the edit started it at the value of a held global | a switch |
  | `:interval` | task | `{old, new}`, in ms | a switch |
  | `:next_due` | task | `{from, to}`, in ms: the move of the next due time | a switch |
  | `:priority` | task | `{old, new}` | a switch |
  | `:watchdog` | task | `{old, new}`, in ms, 500 for none, which the runner reads | a switch |
  | `:joined` | `instance.tag` | `{own, global}`: the value of the instance that is dropped, nil for none, and the global that it reads | a switch |
  | `:left` | `instance.tag` | the value of the global, which the instance then has as its value | a switch |
  | `:order` | task, `:none` or `:tasks` | the names there in their new sequence | a switch |

  Apply the writes that a report lists to the resource before its step, and you get the
  resource after it. These are the writes:

  - those of `Logex.Edit`, by path, as its moduledoc lists them
  - `:instance_added`, `:instance_stopped`, `:instance_back` and `:instance_pruned`
  - `:added`, `:pruned`, `:next_due`, `:joined`, `:left`, `:holds` and `:hold_undone`
  - the `switched` and the block list of each kept instance, as `Logex.Edit` states them
  - the `now` of a kept instance, and of an instance back from aside, which is that of the
    resource

  Apply the `:instance_pruned` and `:pruned` of a first test before the rest. The switch
  removes what they name before it starts anything, and it can start it again with the same
  name. Apply the `:hold_undone` and `:holds` of an instance in the sequence of the report,
  after its `:added` and after the `:instance_added` of an added instance.

  The other kinds give facts. A report gives a value to a host in one form: an array, the
  array of a global included, is a list.

  ## Errors

  A wrong argument from the host raises `ArgumentError`. The accept checks these, in this
  sequence:

  1. The runtime, with the message of `Logex.Runtime`.
  2. Each program type that the resource runs, in the sequence of their names. The check is
     that of `Logex.Configuration.check/1` for a program that was edited by hand after it
     compiled (`Logex.Program.edited_by_hand/1`).
  3. Its `elapsed_ms`, a non-negative integer, with the words of `Logex.Runtime.cycle/3`.
  4. The candidate, as `Logex.Runtime.start/1` checks a configuration, with its messages.
  5. The name of the candidate, which must be the name of the running configuration.

  The check of the candidate includes a candidate that `Logex.Configuration.check/1` refuses.

  A step checks these, in this sequence:

  1. The edit.
  2. The runtime.
  3. For a switch, its `elapsed_ms`, as the accept does.
  4. That the edit is current: its generation, then the configuration that the resource runs.
  5. The stage, in the words of `Logex.Edit`.

  Every step but accept increases the generation. So logex refuses a step on an edit that
  ended, or that another edit stepped past.

  2 resources that started from 1 configuration are equal, plain data. So you can do a step
  of an edit on 1 resource after you accepted it on the other, while their generations agree.
  This is outside the host contract, as is an edit that you built or changed by hand.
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

  # `aside_at`: the time each instance this edit set aside was set aside, by name, so
  # that one brought back counts only that time as uncounted (decision 340). `holders`:
  # for each direction, the connections of the configuration it starts whose var_output
  # no rung writes and which drive a global that direction holds, read at accept from
  # the two configurations alone, as `held` is; and `holds`, the var_outputs the last
  # switch started at a held global's value, by `{instance, member}`, each `{old, new,
  # restarts, slot}`, which the next switch gives back where the var_output still holds
  # `new` and the resource's restart count is still `restarts` (decision 347). `unmet`:
  # the resource as the last test left it, with each var_output an untest would start at
  # its point's value where the test found the two differing, nil for none; and `left`,
  # those the last untest left as they were, by `{instance, member}`, each with its point
  # (decision 724).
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
    holds: %{},
    unmet: nil,
    left: %{}
  ]

  # Published text: OE-2.
  @typedoc """
  A staged edit of a running configuration. It is opaque: the host holds it between the steps,
  and gives it to the next step with the resource that each step returns.
  """
  @opaque t :: %__MODULE__{}

  @typedoc "The stage of an edit: accepted, under test, or untested."
  @type stage :: :accepted | :testing | :untested

  @typedoc """
  What a step did, as a sorted list. Each entry has a kind of the table of
  [The report](#module-the-report), with those of `Logex.Edit` by path among them. Then it
  has what it names: an instance, a global, a task or a path, or `:none` or `:tasks` for an
  `:order`. Then it has its detail. The set of kinds is open: a host must accept a kind that
  it does not know.
  """
  @type report :: [{kind :: atom, name :: String.t() | :none | :tasks, detail :: term}]

  # Published text: decisions 139 and 513, whose figures are RV-20's.
  @doc """
  Accepts `candidate` against `runtime`, the resource that runs the original. It returns
  `{:ok, edit, forecast}`, where the forecast is the report that a test `elapsed_ms` after
  the last cycle of the resource gives. It returns `{:error, diagnostics}` if the candidate
  changes what can change only with a restart. Nothing is changed.

  **Its cost.** An accept plans each program type 1 time, and walks what both versions write.
  It counts a write through a tag subscript, `move x lane_t[i].pre`, as a write of every
  element that the subscript can reach. So its cost grows as the number of such writes times
  the number of elements of the array.

  For example, a sorter's `var lane_t ton[4096]` with 40 such rungs takes about 0.5 s to
  accept. A sorter with `ton[65536]` and 10 such rungs takes about 4.1 s. Each figure is the
  least of 3 runs on 1 machine. The caller does the work of the accept, for example the HMI
  that asked for it.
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
    parts = {driven_parts(original), driven_parts(candidate)}
    {test, tested} = holding_of(original, candidate, parts)
    {untest, untested} = holding_of(candidate, original, {elem(parts, 1), elem(parts, 0)})
    held = %{test: test, untest: untest}
    stopped = %{test: tested, untest: untested}
    wires = %{test: held_wires(candidate, held.test), untest: held_wires(original, held.untest)}
    reads = %{test: type_reads(candidate, wires.test), untest: type_reads(original, wires.untest)}

    own = %{
      test: own(original, candidate, wires.test),
      untest: own(candidate, original, wires.untest)
    }

    accepted(
      refused(
        original,
        candidate,
        misheld(original, candidate, {wires, stopped, {reads, own}}, runtime)
      ) ++
        retyped(original, candidate),
      {runtime, at},
      {candidate, held, unread({wires, reads, own})}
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

  # Published text: decision 139.
  @doc """
  Runs the candidate in the resource, from accept or after an untest. The time of the step is
  `elapsed_ms` after the last cycle of the resource. A new interval of a task counts from
  that time.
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
  Runs the original in the resource again, from test. It takes `elapsed_ms` as `test/3` does.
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
    fields = Runtime.fields(runtime)
    edit = %{edit | left: left(direction, edit.unmet, fields)}
    {changes, {records, aside_at, holds}, report} = switch(edit, {fields, at}, direction)

    runtime = Runtime.edited(runtime, changes)
    %{generation: generation} = switched = Runtime.fields(runtime)

    {%{
       edit
       | stage: stage,
         records: records,
         aside_at: aside_at,
         holds: holds,
         unmet: unmet(direction, edit, fields, switched),
         generation: generation
     }, runtime, report}
  end

  # Decision 724, which bounds decision 387: an untest gives the original back, so where an
  # instance of it has not run since the test, and no restart came, it leaves each
  # var_output and its point as the test found them, two values only until the instance
  # first runs and copies one to the other. To start the var_output at the point's value
  # then would change the original itself, for good. A test that finds such a pair notes
  # it, an array's wired whole by its elements, with the point's value and the instance as
  # the test leaves it, which a run changes, its `switched` among it; an untest leaves the
  # pairs whose point still holds that value and whose instance is as it was. An instance
  # the candidate does not run, as that type, cannot have run.
  defp unmet(:untest, _edit, _found, _left), do: nil

  defp unmet(:test, %{original: original, holders: %{untest: holders}}, found, left) do
    types = Map.new(original.instances, &{&1.name, &1.type})

    pairs =
      for {instance, member, name} <- holders,
          type = Map.fetch!(types, instance),
          {%Tag{type: whole}, _tag, index} =
            slot = connected(Map.fetch!(original.programs, type), member),
          %Instance{env: env} = Map.fetch!(found.instances, instance),
          value = held_value(name, found.globals),
          slot_value(slot, env) !== value,
          rest <- rests(whole, index),
          do:
            {{instance, member <> rest}, name <> rest, held_value(name <> rest, found.globals),
             {type, kept_state(left, instance, type)}}

    noted(pairs, left.restarts)
  end

  defp noted([], _restarts), do: nil
  defp noted(pairs, restarts), do: {restarts, pairs}

  # The elements of a var_output held whole, each as the text after its name, and "" for
  # one that is no array or an element or a bit already.
  defp rests({:array, _type, dims}, nil),
    do: for(index <- Logex.Array.indexes(dims), do: Logex.Array.name("", index))

  defp rests(_type, _index), do: [""]

  defp kept_state(%{instances: instances}, name, type),
    do: of_type(Map.get(instances, name), type)

  defp of_type(%Instance{type: type} = state, type), do: state
  defp of_type(_none_or_other, _type), do: nil

  defp left(:untest, {restarts, pairs}, %{restarts: restarts} = runtime),
    do:
      for(
        {{instance, _member} = key, name, value, {type, state}} <- pairs,
        kept_state(runtime, instance, type) === state,
        held_value(name, runtime.globals) === value,
        into: %{},
        do: {key, name}
      )

  defp left(_direction, _unmet, _runtime), do: %{}

  # The holders of a direction but those an untest left, and the names it holds but their
  # points', an array held whole by its other elements.
  defp holders_of(%{holders: holders, left: left}, direction, _config) when map_size(left) == 0,
    do: Map.fetch!(holders, direction)

  defp holders_of(%{holders: holders, left: left}, direction, config) do
    types = Map.new(config.instances, &{&1.name, &1.type})

    for {instance, member, name} <- Map.fetch!(holders, direction),
        program = Map.fetch!(config.programs, Map.fetch!(types, instance)),
        {%Tag{type: type}, _tag, index} = connected(program, member),
        rest <- but_left(rests(type, index), {instance, member}, left),
        do: {instance, member <> rest, name <> rest}
  end

  defp but_left(rests, {instance, member}, left),
    do: whole_or(Enum.reject(rests, &is_map_key(left, {instance, member <> &1})), rests)

  # A holder none of whose elements was left stays whole.
  defp whole_or(rests, rests), do: [""]
  defp whole_or(others, _rests), do: others

  defp held_names(%{held: held, left: left}, direction, _config) when map_size(left) == 0,
    do: Map.fetch!(held, direction)

  defp held_names(%{held: held, left: left}, direction, config) do
    points = MapSet.new(Map.values(left))
    keep = by_name(config.globals)

    for name <- Map.fetch!(held, direction),
        point <- apart(Enum.any?(points, &element_of?(&1, name)), name, keep),
        not MapSet.member?(points, point),
        do: point
  end

  defp element_of?(point, name), do: element?(point) and array_of(point) == name

  defp apart(false, name, _keep), do: [name]

  defp apart(true, name, keep) do
    %Configuration.Global{type: {:array, _type, dims}} = Map.fetch!(keep, name)
    for index <- Logex.Array.indexes(dims), do: Logex.Array.name(name, index)
  end

  @doc """
  Keeps the candidate, from test, and ends the edit. It prunes what only the original has. It
  returns the candidate, the configuration that the resource runs from then on.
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
  Keeps the original and ends the edit. From accept, it changes only the generation of the
  resource, and the report is `[]`. After an untest, it prunes what only the candidate has.
  It returns the original.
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

  @doc """
  The configuration that the resource runs: the candidate under test, and the original in
  each other stage.
  """
  @spec running(t) :: Configuration.t()
  def running(edit), do: run(edit!(edit))

  defp run(%__MODULE__{stage: :testing, candidate: candidate}), do: candidate
  defp run(%__MODULE__{original: original}), do: original

  @doc "The stage of the edit: `:accepted`, `:testing` or `:untested`."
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

  # The globals a configuration drives, which the configuration stopped drives and the
  # one started, which declares them, does not: each holds its value, and every step of
  # that direction reports it, beside each kept instance's own var_outputs by path
  # (decision 58). Read from the two configurations alone, once at accept, as a plan is.
  #
  # An array the stopped configuration drives whole, where the started one drives some
  # of its elements, holds each element it no longer drives, each by its name,
  # `speeds[3]`; one it drives none of holds whole (decision 232). An element a kept
  # instance copies out frozen through one whole connection in both, neither version of
  # its program writing it, is not held: the same frozen value goes on being copied out,
  # and the edit changes nothing of it.
  #
  # A global the configuration started copies out frozen through a connection the
  # stopped one does not make, from a var_output no rung writes, holds too, an element
  # by its name: one rewired from one unwritten var_output to another, and one no
  # connection drove that is newly wired from one, each held at its value until a rung
  # writes the var_output (decisions 386 and 387).
  defp held({from, stopped}, to) do
    driven = drives(to, :started)
    keep = by_name(to.globals)

    held =
      for name <- Enum.sort(Map.keys(stopped)),
          array = array_of(name),
          is_map_key(keep, array),
          not is_map_key(driven, name),
          not is_map_key(driven, array),
          held <- among(stopped[name], undriven(Map.fetch!(keep, array), name, driven), name),
          do: held

    held = joined(held, newly_frozen(from, to, {driven, keep}))
    unfrozen(Enum.any?(held, &element?/1), held, {from, to})
  end

  # What a direction holds, and what the configuration it stops drives: each global and
  # element, then each bit of a word the configuration started still drives in part
  # (decision 725), `l.1` and `l[2].3`, by its global's name.
  defp holding_of(from, to, parts) do
    stopped = drives(from, :stopped)
    {lost, frozen} = held_bits(from, to, parts)

    {Enum.sort(held({from, stopped}, to) ++ Enum.uniq(lost ++ frozen)),
     Enum.reduce(lost, stopped, &Map.put(&2, &1, true))}
  end

  # The bits `from` drives and `to`, which drives others of the same word, does not; and, as
  # newly_frozen/3 has it of a name whole, those a connection `to` makes and `from` does
  # not copies out frozen, each held at its value until a rung writes it.
  defp held_bits(from, to, {was, now}) do
    keep = by_name(to.globals)

    lost =
      for {name, parts} <- now,
          bit <- bits(Map.fetch!(keep, name).type, Map.get(was, name, []), parts),
          do: name <> bit

    {lost,
     new_bits(
       Enum.filter(now, fn {_name, parts} -> Enum.any?(parts, &bit?/1) end),
       {from, to},
       keep
     )}
  end

  defp bits(type, was, now), do: Enum.filter(Plan.lost(type, was, now), &(bit_split(&1) != nil))

  defp bit?({_index, :all}), do: false
  defp bit?({_index, _bit}), do: true

  # Nothing to read where `to` writes no word by its bits, as nearly every configuration.
  defp new_bits([], _configs, _keep), do: []

  defp new_bits(by_bits, {from, to}, keep) do
    now = Map.new(by_bits)

    for %Configuration.Connection{member: member, to: global} = connection <-
          new_wires(from, to),
        {name, index} = indexed(global),
        is_map_key(now, name),
        output?(connected(program_of(to, connection.instance), member)),
        bit <- bits(Map.fetch!(keep, name).type, [{covered(index, member), :all}], now[name]),
        do: name <> bit
  end

  # What a connection reaches of its global: an element, a scalar, or an array whole, from
  # a var_output wired whole.
  defp covered(nil, _member), do: :any
  defp covered(index, _member), do: index

  defp new_wires(from, to) do
    made = MapSet.new(from.connections, &{&1.instance, &1.member, &1.to})
    {stopped, started} = {by_name(from.instances), by_name(to.instances)}

    for %Configuration.Connection{instance: instance, member: member, to: global} = connection <-
          to.connections,
        is_binary(global),
        not (MapSet.member?(made, {instance, member, global}) and
               kept_type(Map.get(stopped, instance), Map.fetch!(started, instance)) != []),
        do: connection
  end

  defp program_of(config, instance) do
    %{type: type} = Enum.find(config.instances, &(&1.name == instance))
    Map.fetch!(config.programs, type)
  end

  # The parts of each global a configuration drives (Logex.Edit.Plan.part_writes/1), through a
  # var_external and through a connection that copies a var_output out, a write of `o[1].3`
  # wired from `o[1]` to `w` being one of `w.3`.
  defp driven_parts(%Configuration{instances: instances, connections: connections} = config) do
    types = Map.new(instances, &{&1.name, &1.type})
    writes = type_parts(config)

    copied =
      for %Configuration.Connection{instance: instance, member: member, to: global} <-
            connections,
          is_binary(global),
          {tag, from} = indexed(member),
          parts = Map.get(Map.fetch!(writes, Map.fetch!(types, instance)), tag),
          parts != nil,
          {name, to} = indexed(global),
          part <- moved_parts(parts, from, to),
          do: {name, part}

    Enum.group_by(
      Enum.uniq(copied ++ shared_parts(config, writes)),
      &elem(&1, 0),
      &elem(&1, 1)
    )
  end

  defp type_parts(config),
    do:
      Map.new(
        Enum.uniq(for %{type: type} <- config.instances, do: type),
        &{&1, Plan.part_writes(Map.fetch!(config.programs, &1))}
      )

  defp shared_parts(config, writes),
    do:
      for(
        {type, parts} <- writes,
        {name, %Tag{section: :var_external}} <- Map.fetch!(config.programs, type).tags,
        part <- Map.get(parts, name, []),
        do: {name, part}
      )

  # A connection's parts as its global's: of an element's connection those that reach it.
  defp moved_parts(parts, nil, nil), do: parts

  defp moved_parts(parts, from, to),
    do: for({index, bit} <- parts, index == from or index == :any, do: {to, bit})

  defp indexed(name), do: index_of(Logex.Name.element(name), name)

  defp index_of(nil, name), do: {name, nil}

  defp index_of({array, subscripts}, _name),
    do: {array, for(text <- subscripts, do: elem(Logex.Name.subscript(text), 1))}

  # A bit's name, or the text after a name, and its number; nil for no bit.
  defp bit_split(name), do: numbered(:binary.split(name, "."))

  defp numbered([_name]), do: nil
  defp numbered([name, n]), do: {name, String.to_integer(n)}

  # The global a held name is of: `lamps` of `lamps[1]`, and `l` of `l.1`.
  defp array_of(name), do: hd(:binary.split(name, ["[", "."]))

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
        frozen <- frozen_names(member, global, Map.fetch!(writes, type), keep),
        array = array_of(frozen),
        not is_map_key(driven, frozen),
        not is_map_key(driven, array),
        # An array wired whole from one no rung writes, where another program writes some of
        # its elements, holds the others.
        name <- undriven(Map.fetch!(keep, array), frozen, driven),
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
  # is held at all, so that an edit that holds none, nearly every one, pays nothing for it;
  # and but one a program of the configuration stopped wrote through a var_external, whose
  # point held that write (decision 723).
  defp unfrozen(false, held, _configs), do: held

  defp unfrozen(true, held, {from, to}) do
    same = same_sources(from, to)
    shared = type_through(from)

    for name <- held,
        not frozen_in_both?(Logex.Name.element(name), name, same) or
          written_through?(Map.get(shared, array_of(name)), name),
        do: name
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

  # Decision 722: of an array's undriven names, those the stopped configuration drove: the
  # array whole where the started one drives none of it, and otherwise the elements its
  # programs wrote through a var_external, never one no program wrote.
  defp among(true, names, _name), do: names
  defp among(_elements, [name], name), do: [name]
  defp among(elements, names, _name), do: for(held <- names, held in elements, do: held)

  defp undriven(%Configuration.Global{name: name, type: {:array, _type, dims}}, name, driven) do
    elements = for index <- Logex.Array.indexes(dims), do: Logex.Array.name(name, index)
    some_driven(Enum.split_with(elements, &is_map_key(driven, &1)), name)
  end

  defp undriven(_global, name, _driven), do: [name]

  defp some_driven({[], _held}, name), do: [name]
  defp some_driven({_driven, held}, _name), do: held

  # A global is driven where a connection copies out a var_output its program writes
  # (Logex.Walk.writes/1), or a program writes it through a var_external. A connection
  # whose var_output the program no longer writes copies out a frozen value: the point
  # holds. A connection names a var_input or a var_output (Logex.Configuration.check/1),
  # and no logic writes a var_input (Logex.Compiler), so a member written is a
  # var_output. Each program type's writes are read once. An element of an array
  # var_output at a connection's near end, `b.o[1]`, drives where its program writes
  # that element, or its array through a tag subscript (`Logex.Walk.element_writes/1`,
  # decision 232).
  #
  # An array var_output wired whole drives its global whole, in the configuration a step
  # stops, where its program writes any element of it, so that every element of it the
  # configuration started does not drive holds, those it copied out frozen among them.
  # In the configuration a step starts it drives the global whole only where its program
  # writes it through a tag subscript, which may reach any element, and otherwise each
  # element of the global whose element it writes, `lamps[0]`, by its subscripts'
  # values, so that the elements it copies out frozen are held as an element
  # connection's are, each var_output element started at its point's value. No logic
  # writes an array whole (Logex.Compiler), so every write of one is an element's.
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

    written_through(side, through(programs, writes), Map.new(copied, &{&1, true}))
  end

  # Decision 722: what a configuration's programs write through a var_external, by the
  # global's name: `true` for a scalar, and for an array a tag subscript writes, which may
  # reach any element, and otherwise the elements written, `["lamps[0]"]`, of every
  # program that writes one.
  defp through(programs, writes) do
    for {type, {written, elements, arrays}} <- writes,
        {name, %Tag{section: :var_external}} <- Map.fetch!(programs, type).tags,
        is_map_key(written, name),
        part = written_part(is_map_key(elements, name), name, Map.get(arrays, name)),
        reduce: %{} do
      names -> Map.update(names, name, part, &both_parts(&1, part))
    end
  end

  defp written_part(false, name, [_ | _] = rests), do: for(rest <- rests, do: name <> rest)
  defp written_part(_by_tag, _name, _rests), do: true

  defp both_parts(one, other) when is_list(one) and is_list(other), do: one ++ other
  defp both_parts(_one, _other), do: true

  # Beside what the connections drive: in the configuration a step starts, each element
  # its programs write; in the one it stops, the array with the elements it drives, so
  # that held/2 reports the array whole where the started one drives none of it.
  defp written_through(:started, through, driven),
    do:
      Enum.reduce(through, driven, fn
        {name, true}, driven -> Map.put(driven, name, true)
        {_name, elements}, driven -> Enum.reduce(elements, driven, &Map.put(&2, &1, true))
      end)

  defp written_through(:stopped, through, driven),
    do: Map.merge(driven, through, fn _name, one, other -> both_parts(one, other) end)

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
        do: {:held, name, host(held_value(name, globals))}
      )

  # A connection the configuration a direction starts makes, from a var_output no rung
  # of its program writes, copies that var_output's frozen value out at every cycle, so
  # where it drives a global the direction holds, or an element of one held whole, the
  # var_output starts at the global's value and the point holds as the report says,
  # until a rung writes it (decision 347). These are read once at accept from the
  # configuration started and the held names: each `{instance, member, global}`, the
  # global named by its subscripts' values, and each held element of a global an array
  # var_output is wired to whole, by the var_output's element of the same subscripts,
  # `{"m1", "o[1]", "lamps[1]"}`.
  defp holders(wires),
    do: for({connection, member, name} <- wires, do: {connection.instance, member, name})

  # A held point is held by starting the var_output wired to it at its value. A
  # connection that cannot hold it so is refused at accept, as a change only a restart
  # makes: a candidate's at its line, and one of the running configuration that an
  # untest would hold after every other refusal of the running configuration's, with its
  # line there named. So is refused:
  #
  # - one of another type than the point's, which cannot hold every value of it, `small
  #   int` wired to `level dint` held at 100000 (decision 374), a point held because the
  #   configuration a direction starts wires it anew among them (decisions 386 and 387);
  # - one whose var_output a rung of its program reads, `xic aux ote lamp` with `aux` a
  #   var_output no rung writes, since the hold would change what that rung gives,
  #   naming the var_output and the line of the first rung that reads it, an element by
  #   its own reads, `o[1]` and `o[i]`, a word's by its bits', `w.3` (decision 388): any
  #   read of the var_output's tag, a `:value` slot's and a tag subscript's or a bit
  #   number's in any slot among them (`program_reads/1`), each program type read once;
  # - one whose var_output another connection of the configuration started wires to
  #   another point too, naming that point (`fanned_out/3`, decision 428).
  #
  # A kept instance's connection that both configurations make is the exception to the
  # first two: it is the point's own source, which copied it out, so it holds the
  # point's value from its first run since a start or a restart on. Before that run it
  # may hold another: one its type does not hold is then left as it is (decision 374),
  # and one a rung reads is refused at accept (`own_misread/4`, decision 424).
  defp misheld(original, candidate, {wires, driven, {reads, own}}, runtime),
    do:
      {for(
         {connection, message} <-
           misheld_in(
             candidate,
             {wires.test, own.test},
             {driven.test, :test},
             {reads.test, runtime}
           ),
         do: {connection.line, message}
       ),
       for(
         {_connection, message} <-
           misheld_in(
             original,
             {wires.untest, own.untest},
             {driven.untest, :untest},
             {reads.untest, runtime}
           ),
         do: message
       )}

  # Each refusal of the wires of `config`, the configuration a direction starts, in the
  # wires' order, with its connection; a direction that holds nothing, nearly every one,
  # paying one clause.
  defp misheld_in(_config, {[], _own}, _how, _context), do: []

  defp misheld_in(config, {wires, own}, {driven, direction}, {reads, runtime}) do
    fans =
      Enum.group_by(
        for(%Configuration.Connection{to: to} = c <- config.connections, is_binary(to), do: c),
        & &1.instance
      )

    for {connection, _member, name} = wire <- wires,
        how = {wire_line(direction, connection.line), held_by(driven, name, direction)},
        message <-
          wire_refusals(
            is_map_key(own, wire),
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

  defp wire_refusals(true, config, wire, {how, reads, fans, runtime}),
    do:
      own_misread(config, wire, {how, reads}, runtime) ++
        own_fanned(config, wire, {how, reads, fans}, runtime)

  # Decision 388: the first rung of the instance's program that reads the var_output a
  # wire holds, or the element it holds, refused.
  defp misread({connection, member, name}, {line, held}, reads) do
    {type, read} = Map.fetch!(reads, connection.instance)

    read_at(read_line(read, member), %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      what: what(member),
      type: type,
      name: name,
      held: held
    })
  end

  defp what(member), do: what_of(bit_split(member))
  defp what_of(nil), do: "a var_output"
  defp what_of(_bit), do: "a bit of a var_output"

  defp read_at(nil, _wire), do: []

  defp read_at(line, wire),
    do: [
      "#{wire.wire} is #{wire.what} no rung of #{quoted(wire.type)} writes and line #{line} of " <>
        "#{quoted(wire.type)} reads, wired to #{quoted(wire.name)}, a global #{wire.held}: holding it " <>
        "would change what that rung gives, so a held point is wired to a var_output a rung " <>
        "reads only with a restart"
    ]

  # A kept instance's own connection both configurations make holds its point's value
  # from the instance's first run since a start or a restart on, which copied it out;
  # before that run the var_output may hold another, and where a rung reads it the hold
  # would change what that rung gives, so accept refuses it then, naming both values,
  # and takes it once the instance has run (decision 424).
  defp own_misread(config, {connection, member, name}, {{line, held}, reads}, runtime) do
    {type, read} = Map.fetch!(reads, connection.instance)

    own_read(read_line(read, member), {connection, member, name}, %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      what: what(member),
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
    value = held_value(name, context.runtime.globals)
    unequal(was === value, {line, connection.instance, name, was, value}, context)
  end

  defp unequal(true, _read, _context), do: []

  defp unequal(false, {line, instance, name, was, value}, context),
    do: [
      "#{context.wire} is #{context.what} no rung of #{quoted(context.type)} writes and line #{line} " <>
        "of #{quoted(context.type)} reads, wired to #{quoted(name)}, a global #{context.held}, and holds " <>
        "#{Logex.Lexer.inspected(host(was))} where #{quoted(name)} holds #{Logex.Lexer.inspected(host(value))} until #{quoted(instance)} " <>
        "first runs after a start or a restart: holding it now would change what that rung " <>
        "gives, so the edit is accepted only once #{quoted(instance)} has run, or with a restart"
    ]

  # The fan-out (decision 428): a var_output, or an element of one, that a held point's
  # connection starts at the point's value and that the configuration started wires to
  # another point too copies that value out to the other point as well, `m1.aux` wired
  # to `k3`, held at 0, and to `k2` at 1, so that `k2` would go off while every report
  # said only that `k3` holds; and two held points wired from it cannot both hold. Such
  # a connection is refused, naming the first other point.
  defp fanned_out({connection, _member, _name} = wire, how, {fans, reads}),
    do:
      fan_at(
        other_points(wire, fans),
        fan_wire(wire, how, Map.fetch!(reads, connection.instance))
      )

  defp fan_wire({connection, member, name}, {line, held}, {type, _read}),
    do: %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      what: what(member),
      type: type,
      name: name,
      held: held
    }

  defp other_points(wire, fans), do: for({point, _member} <- others(wire, fans), do: point)

  # Each other point the var_output is wired to, with the member wired to it.
  defp others({connection, member, _name}, fans),
    do:
      for(
        other <- Map.fetch!(fans, connection.instance),
        other != connection,
        point <- fanned_part(bit_split(member), member, other),
        do: {point, other.member}
      )

  defp fanned_part(nil, member, other), do: fanned(member, other)

  defp fanned_part({word, n}, _member, other),
    do: for(point <- fanned(word, other), do: point <> "." <> Integer.to_string(n))

  # A kept connection both configurations make holds its point's value from its instance's
  # first run on, and so does every other point the var_output is wired to. Before that
  # run another point, newly wired by an edit since assembled, may hold another value, and
  # the var_output cannot hold both, so accept refuses it then, as it does one a rung reads
  # (decisions 424 and 723). It is asked of a test alone: an untest leaves an instance
  # that has not run since as it was (decision 724).
  defp own_fanned(
         config,
         {connection, member, name} = wire,
         {{"", _held} = how, reads, fans},
         runtime
       ) do
    {type, _read} = read = Map.fetch!(reads, connection.instance)
    %Instance{env: env} = Map.fetch!(runtime.instances, connection.instance)
    value = held_value(name, runtime.globals)
    same? = slot_value(connected(Map.fetch!(config.programs, type), member), env) === value

    apart =
      for {point, wired} <- others(wire, fans),
          due = due(value, indexed(wired)),
          other = held_value(point, runtime.globals),
          other !== due,
          do: {point, other}

    fans_apart(same?, apart, {fan_wire(wire, how, read), connection.instance, value})
  end

  defp own_fanned(_config, _wire, _how, _runtime), do: []

  # What the hold would give a point wired from one element of an array held whole.
  defp due(value, {_tag, index}) when is_tuple(value) and is_list(index),
    do: Logex.Array.fetch(value, index)

  defp due(value, _wired), do: value

  defp fans_apart(true, _others, _wire), do: []
  defp fans_apart(false, [], _wire), do: []

  defp fans_apart(false, [{point, other} | _], {wire, instance, value}),
    do: [
      "#{wire.wire} is #{wire.what} no rung of #{quoted(wire.type)} writes, wired to #{quoted(wire.name)}, " <>
        "a global #{wire.held}, and to #{quoted(point)}, which hold #{Logex.Lexer.inspected(host(value))} and " <>
        "#{Logex.Lexer.inspected(host(other))} until #{quoted(instance)} first runs after a start, a restart or " <>
        "an edit: one var_output cannot hold both, so the edit is accepted only once " <>
        "#{quoted(instance)} has run, or with a restart"
    ]

  defp fan_at([], _wire), do: []

  defp fan_at([point | _], wire),
    do: [
      "#{wire.wire} is #{wire.what} no rung of #{quoted(wire.type)} writes, wired to #{quoted(wire.name)}, " <>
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

  # What each program type a held wire's instance runs reads, by instance, `{type,
  # reads}`, each type read once however many wires its instances hold (decision 388);
  # nothing is read where a direction holds nothing.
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
  # element of it and a word's for a bit of it, and each tag a subscript or a bit number
  # names in any slot, a write's among them, `ote o[idx]` reading `idx`
  # (`Logex.Walk.uses_of/2`); `{:named, name}`, a tag a read names whole; `{:element,
  # name}`, an element a read names by literal subscripts, by their values, itself or a
  # bit of it; and `{:any_element, array}`, an element a read names through a tag
  # subscript, which may be any.
  defp program_reads(%Program{rungs: rungs} = program) do
    tags = Program.typed_tags(program)

    rungs
    |> Walk.instructions()
    |> Enum.reduce(%{}, fn {_symbol, line, operands} = instruction, reads ->
      uses = Walk.uses_of(instruction, tags)
      reads = Enum.reduce(uses, reads, &use_read(&1, line, &2))
      slots = instruction |> Compiler.signature(tags) |> Enum.zip(operands)

      # A tag read otherwise than by one of its bits, `move w v` beside `xic w.3`: what is
      # left of its uses without those of the bits.
      reads =
        Enum.reduce(reads_of(uses) -- bit_reads(slots), reads, &first_line({:full, &1}, line, &2))

      Enum.reduce(slots, reads, fn {{access, _type}, operand}, reads ->
        operand_read(access, operand, line, reads)
      end)
    end)
  end

  defp reads_of(uses),
    do: for({access, name, _, _} when access in [:read, :value] <- uses, do: name)

  defp bit_reads(slots),
    do:
      for(
        {{access, _type}, {:bit, _, inner, _n, _mask, _name}} when access in [:read, :value] <-
          slots,
        tag <- bit_word(inner),
        do: tag
      )

  defp bit_word([tag]), do: [tag]
  defp bit_word({:element, _, array, _index, _name}), do: [array]
  defp bit_word({:element_at, _, array, _index, _dims, _name}), do: [array]
  defp bit_word(_member), do: []

  defp use_read({access, name, _line, _symbol}, line, reads) when access in [:read, :value],
    do: first_line({:tag, name}, line, reads)

  defp use_read(_use, _line, reads), do: reads

  defp operand_read(access, operand, line, reads) when access in [:read, :value],
    do: Enum.reduce(operand_keys(operand) ++ bit_keys(operand), reads, &first_line(&1, line, &2))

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

  # What a read of an element, or of a bit, may reach of a word's bits: `{:bit, word, n}`,
  # one bit of `w`, of `g[1]` or of `{:any, "g"}`; and `{:bits, word}`, every one. A
  # scalar word's own read is its tag's `{:full, tag}`.
  defp bit_keys({:element, _, array, index, _name}), do: [{:bits, Logex.Array.name(array, index)}]
  defp bit_keys({:element_at, _, array, _index, _dims, _name}), do: [{:bits, {:any, array}}]
  defp bit_keys({:bit, _, [word], n, _mask, _name}), do: [{:bit, word, n}]

  defp bit_keys({:bit, _, inner, n, _mask, _name}) when is_tuple(inner),
    do: for({:bits, word} <- bit_keys(inner), do: {:bit, word, n})

  defp bit_keys({:bit_at, _, inner, _index, _width, _name}) when is_tuple(inner),
    do: bit_keys(inner)

  defp bit_keys(_operand), do: []

  # The line of the first rung that reads a holder's member: a scalar or a whole array by
  # any read of its tag; an element by its own name, any element a tag subscript names, or
  # its array named whole.
  # A bit is read by its own number and by a read of its word or element whole, and by no
  # read of another bit.
  defp read_line(reads, member), do: read_part(bit_split(member), member, reads)

  defp read_part(nil, member, reads), do: wanted_line(Logex.Name.element(member), member, reads)

  defp read_part({word, n}, _member, reads),
    do: earliest(Enum.map(word_keys(indexed(word), n), &Map.get(reads, &1)))

  defp word_keys({tag, nil}, n), do: [{:bit, tag, n}, {:full, tag}]

  defp word_keys({array, index}, n) do
    words = [Logex.Array.name(array, index), {:any, array}]
    [{:named, array} | for(word <- words, key <- [{:bit, word, n}, {:bits, word}], do: key)]
  end

  defp wanted_line(nil, member, reads), do: Map.get(reads, {:tag, member})

  defp wanted_line({array, _subscripts}, member, reads),
    do:
      earliest([
        Map.get(reads, {:element, driven_name(member)}),
        Map.get(reads, {:any_element, array}),
        Map.get(reads, {:named, array})
      ])

  defp earliest(lines), do: Enum.min(for(line <- lines, line != nil, do: line), fn -> nil end)

  # A kept instance's own connection whose var_output a rung reads is never started at
  # its point's value (decision 424): from the instance's first run since a start or a
  # restart on it holds that value, and before that run accept refuses it, so only a
  # restart after accept leaves it another, which a switch then leaves as it is, the
  # rung reading what the instance holds.
  defp unread({wires, reads, own}),
    do: %{
      test: unread_in(wires.test, own.test, reads.test),
      untest: unread_in(wires.untest, own.untest, reads.untest)
    }

  defp unread_in(wires, own, reads),
    do:
      for(
        {connection, member, _name} = wire <- wires,
        not own_read?(is_map_key(own, wire), member, Map.fetch!(reads, connection.instance)),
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
    held_array(part_driven?(Map.get(driven, array), name), direction)
  end

  defp part_driven?(nil, _name), do: false
  defp part_driven?(true, _name), do: true
  defp part_driven?(elements, name), do: name in elements

  defp held_array(true, :test), do: "the candidate stops driving"
  defp held_array(true, :untest), do: "only the candidate drives"
  defp held_array(false, :test), do: "the candidate holds"
  defp held_array(false, :untest), do: "an untest holds"

  # The wires of a direction that are their point's own source: a connection of `config`,
  # the configuration it starts, that `other`, the one it stops, makes too, of an instance
  # both run as one type, where no program of `other` writes the point through a
  # var_external. Such a program is a second writer, after which the var_output and its
  # point hold two values however often the instance has run, so its wire is refused as any
  # other's is (decision 723). A direction that holds nothing pays one clause.
  defp own(_other, _config, []), do: %{}

  defp own(%Configuration{} = other, config, wires) do
    made = MapSet.new(other.connections, &{&1.instance, &1.member, &1.to})
    {stopped, started} = {by_name(other.instances), by_name(config.instances)}
    through = type_through(other)
    shared = Enum.group_by(shared_parts(other, type_parts(other)), &elem(&1, 0), &elem(&1, 1))

    for {%{instance: instance} = connection, _member, name} = wire <- wires,
        MapSet.member?(made, {instance, connection.member, connection.to}),
        kept_type(Map.get(stopped, instance), Map.get(started, instance)) != [],
        not shared?(bit_split(name), name, {through, shared}),
        into: %{},
        do: {wire, true}
  end

  defp type_through(config) do
    types = Enum.uniq(for %{type: type} <- config.instances, do: type)
    through(config.programs, Map.new(types, &{&1, type_writes(Map.fetch!(config.programs, &1))}))
  end

  defp shared?(nil, name, {through, _shared}),
    do: written_through?(Map.get(through, array_of(name)), name)

  defp shared?({word, n}, _name, {_through, shared}) do
    {name, index} = indexed(word)

    Enum.any?(Map.get(shared, name, []), fn {at, bit} ->
      at in [index, :any] and bit in [n, :all]
    end)
  end

  # Whether a program writes the point through a var_external, or any element of an array
  # held whole.
  defp written_through?(nil, _name), do: false
  defp written_through?(true, _name), do: true
  defp written_through?(elements, name), do: name in elements or not element?(name)

  defp mistyped(config, {connection, member, name}, {line, held}) do
    %{type: type} = Enum.find(config.instances, &(&1.name == connection.instance))
    program = Map.fetch!(config.programs, type)
    {bit, output} = output_type(connected(program, member))
    point = global_type(indexed(word_of(bit_split(name), name)), config.globals)

    other_type(output == point, %{
      wire: "#{quoted("#{connection.instance}.#{member}")}#{line}",
      output: bit <> Declarations.a_type(output),
      type: type,
      name: name,
      point: point,
      held: held
    })
  end

  # A bit is held where its word's type is the point's word's.
  defp output_type({%Tag{type: type}, _tag, {:bit, index, _n}}),
    do: {"a bit of ", element_type(type, index)}

  defp output_type({%Tag{type: type}, _tag, index}), do: {"", element_type(type, index)}

  defp word_of(nil, name), do: name
  defp word_of({word, _n}, _name), do: word

  defp other_type(true, _wire), do: []

  defp other_type(false, wire),
    do: [
      "#{wire.wire} is #{wire.output} var_output no rung of " <>
        "#{quoted(wire.type)} writes, wired to #{quoted(wire.name)}, #{Declarations.a_global(wire.point)} " <>
        "#{wire.held}: a held point is wired to a var_output of another type only with a " <>
        "restart"
    ]

  defp global_type({name, index}, globals),
    do: element_type(Enum.find(globals, &(&1.name == name)).type, index)

  # The wires of each held name, and of each held bit, which are those of its word by that
  # bit: the word's program may write others of its bits, and not this one, or the bit
  # would not be held.
  defp held_wires(%Configuration{} = to, held) do
    {bits, names} = Enum.split_with(held, &(bit_split(&1) != nil))
    name_wires(to, names, false) ++ bit_wires(to, Enum.map(bits, &bit_split/1))
  end

  defp bit_wires(_to, []), do: []

  defp bit_wires(to, bits) do
    bits = Enum.group_by(bits, &elem(&1, 0), &Integer.to_string(elem(&1, 1)))

    for {connection, member, word} <- name_wires(to, Map.keys(bits), true),
        n <- Map.fetch!(bits, word),
        do: {connection, member <> "." <> n, word <> "." <> n}
  end

  defp name_wires(_to, [], _written?), do: []

  defp name_wires(%Configuration{} = to, held, written?) do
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
          {to, types, writes, written?},
          wires
        )

      _constant, wires ->
        wires
    end)
    |> Enum.reverse()
  end

  defp wired([], _connection, _context, wires), do: wires

  defp wired(slots, %{instance: instance} = connection, {to, types, writes, written?}, wires),
    do:
      Enum.reverse(
        for(
          {member, name} <- slots,
          output?(connected(Map.fetch!(to.programs, Map.fetch!(types, instance)), member)),
          written? or not member_written?(Map.fetch!(writes, Map.fetch!(types, instance)), member),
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
  # A bit of either, `w.1` and `g[2].3`, has its number with that place, `{:bit, index, n}`.
  defp connected(%Program{} = program, member), do: in_word(bit_split(member), member, program)

  defp in_word(nil, member, %{tags: tags}), do: slot(Logex.Name.element(member), member, tags)

  defp in_word({word, n}, _member, program) do
    {tag, name, index} = connected(program, word)
    {tag, name, {:bit, index, n}}
  end

  defp slot(nil, member, tags), do: {Map.fetch!(tags, member), member, nil}

  defp slot({array, subscripts}, _member, tags) do
    index = for text <- subscripts, do: elem(Logex.Name.subscript(text), 1)
    {Map.fetch!(tags, array), array, index}
  end

  defp output?({%Tag{section: :var_output}, _name, _index}), do: true
  defp output?(_slot), do: false

  # Decision 347 at a switch, for one instance of the configuration it starts: first, in
  # an instance both configurations run as one type, each var_output the last switch of
  # this edit started at a held global's value that still holds what it wrote, with no
  # restart since, given back the value it had, `{:hold_undone, path, old}`, as fix F11
  # gives back a resume, so that a test and an untest with no cycle between leave it as
  # it was and no copy-out of the configuration started meets the other's write; then
  # each holder of this direction in the instance started at its global's value, where
  # the var_output holds another and its type holds that value exactly, `{:holds, path,
  # value}`. A kept instance's are written before its plan's switch where its state
  # holds the var_output, so that what the switch reports of it, its retention among it,
  # is of the value it holds after, and after the switch where only the program started
  # declares it. Each write is `{old, new, restarts, slot}` by `{instance, member}`,
  # `restarts` the resource's count then: a restart since starts the var_output again,
  # so what it holds after is the restart's, not the hold's, whatever it holds and
  # however many cycles came after.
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
          held_value(global, context.globals),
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

  defp slot_value({tag, name, {:bit, index, n}}, env),
    do: bit(slot_value({tag, name, index}, env), n)

  defp slot_value({_tag, name, index}, env), do: Logex.Array.fetch(Map.fetch!(env, name), index)

  # Bit 15 of an `int` is its sign.
  defp signed(:signed), do: :signed
  defp signed(_kind), do: :unsigned

  defp slot_put({_tag, name, nil}, env, value), do: Map.put(env, name, value)

  defp slot_put({%Tag{type: type} = tag, name, {:bit, index, n}}, env, value) do
    was = slot_value({tag, name, index}, env)
    cleared = Bitwise.band(was, Bitwise.bnot(Bitwise.bsl(1, n)))

    word_type = element_type(type, index)
    set = Bitwise.bor(cleared, Bitwise.bsl(value, n))

    word =
      Logex.Wrap.low(signed(Declarations.kind(word_type)), Declarations.width(word_type), set)

    slot_put({tag, name, index}, env, word)
  end

  defp slot_put({_tag, name, index}, env, value),
    do: Map.put(env, name, Logex.Array.put(Map.fetch!(env, name), index, value))

  defp path(instance, {_tag, name, nil}), do: instance <> "." <> name

  defp path(instance, {tag, name, {:bit, index, n}}),
    do: path(instance, {tag, name, index}) <> "." <> Integer.to_string(n)

  defp path(instance, {_tag, name, index}), do: instance <> "." <> Logex.Array.name(name, index)

  defp element_type(_type, {:bit, _index, _n}), do: :bool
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

  defp held_value(name, globals), do: bit_or_whole(bit_split(name), name, globals)

  defp bit_or_whole(nil, name, globals), do: whole_value(indexed(name), globals)
  defp bit_or_whole({word, n}, _name, globals), do: bit(whole_value(indexed(word), globals), n)

  defp whole_value({name, nil}, globals), do: Map.fetch!(globals, name)

  defp whole_value({name, index}, globals),
    do: Logex.Array.fetch(Map.fetch!(globals, name), index)

  defp bit(word, n), do: word |> Bitwise.bsr(n) |> Bitwise.band(1)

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
      holders: Enum.group_by(holders_of(edit, direction, to), &elem(&1, 0)),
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
        timed ++ holding(held_names(edit, direction, to), globals)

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
  # At the first test the state holds it only where the program stopped declares it: a tag
  # a superseded edit left under its name the plan starts again, over a write made before
  # it, and it may be of another shape, an array's element written into a scalar
  # (decision 721).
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

    early? = &(is_map_key(before, &1) and (not context.first? or is_map_key(stops.tags, &1)))

    {merged, early, wrote} =
      held_in(holders, merged, {name, context, starts}, early?)

    plan = Map.fetch!(Map.fetch!(context.edit.plans, type), context.direction)
    record = Map.get(records, name, Plan.record())

    {state, record, report} =
      Plan.switch(plan, record, merged, context.first?, context.runtime.now)

    {state, late, wrote_late} =
      held_in(holders, state, {name, context, starts}, &(not early?.(&1)))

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
  # member's in turn, read inside the program's one table of types (decision 53), with
  # the member whose 1 says it is timing; and each element of an array of instances, of
  # timers or of a user block's instances, at any depth, by its name, `lube[1]` or
  # `oil[1].lube`, the array built again once, never an element at a time. A tag the
  # state does not hold, a var_external split off, holds no timer. `at` is `{instance,
  # now, aside_at}`; each step gives back the value and the reports so far.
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

  # A kept global whose qualifier the edit changes from no `retain` to `retain`, or
  # back, is reported by its name with the value it holds, which the next warm restart
  # keeps or no longer keeps, and nothing is written (decisions 278 and 302).
  # `non_retain` and none are one, neither retained, so a change between them reports
  # nothing (decision 299).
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

  # Assemble keeps the candidate, from test, and cancel after an untest the original,
  # which runs: each instance kept in both pruned by its type's plan for the direction
  # that last switched to it, by path; every instance set aside pruned whole; and every
  # global the configuration kept does not declare pruned. Nothing is switched, so no
  # one-shot is blocked and no `.pre` moves. Each holder is started again before the
  # instances are pruned, so that what a prune reports of its var_output, `{:held,
  # "m1.aux", 0}`, is of the value the hold leaves, as a switch reports it.
  defp prune(edit, runtime, direction) do
    {from, to} = sides(edit, direction)
    froms = Map.new(from.instances, &{&1.name, &1.type})
    keep = by_name(to.globals)
    resource = Runtime.fields(runtime)

    {globals, gone} =
      Map.split_with(resource.globals, fn {name, _value} -> is_map_key(keep, name) end)

    {instances, reports} =
      held_again(
        holders_of(edit, direction, to),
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
        holding(held_names(edit, direction, to), globals)

    {Runtime.edited(runtime, %{instances: instances, globals: globals, aside: %{}}),
     Enum.sort(report)}
  end

  # Assemble and cancel report each held point, `{:held, global, value}`, so each holder
  # of the configuration they keep is started at its global's value as a switch starts
  # it, `{:holds, path, value}`, where it holds another, which only a restart since the
  # edit's last switch leaves, that restart having started the var_output and the global
  # each at its own first value: else the point would move to the var_output's at its
  # instance's next run while the step said it held. With no holder, nearly every edit,
  # it costs one clause.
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
