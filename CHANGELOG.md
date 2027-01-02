# Changelog

What each release of logex carries, drawn from the decisions of
[`docs/organisation.md`](docs/organisation.md) §7, which hold every rule's reasons and
history (decision 515 (b)). The newest release comes first.

**How an entry reads.** A release's heading is `## X.Y.Z — YYYY-MM-DD`, its version the one
`mix.exs` gives at the commit its tag `vX.Y.Z` names, or `## Unreleased` above the newest
release while the next is made. Its first line, `Decisions: 1–14, 30, 41–54.`, names by
number every decision of §7 it carries, each once in the whole file, a range written with
an en dash; `scripts/changelog.exs` reads that line, and the suite and
`scripts/release.sh` hold every decision §7 records to it (`CONTRIBUTING.md`, "Releasing").
Under it, what a host who upgrades must know first, each item naming its decisions:

- **What changes a running program's outputs**: the rule before and after, a plant that
  shows it, and how to find a program it reaches. For example, had decision 146 come
  after a release, its entry would have read: "An integer result past its type's limit
  wraps, with no power out of the instruction, where a `dint` stopped at its limit before
  (decision 146, replacing 77). A box counter's `add boxes 1 boxes` at 2,147,483,647 gives
  −2,147,483,648 on the next box, where the count stayed at 2,147,483,647; the `add`
  passes no power on that scan in both. Look for: every arithmetic instruction whose
  destination can reach its type's limit, and every rung that reads that destination."
- **What no longer compiles, loads or starts**: a word newly reserved, which breaks a
  program with a tag of that name, a form newly refused, a store or forces file an older
  logex wrote and this one refuses, each with what to write instead.
- **The language**: a warning, a message or a refusal of a program's or a configuration's
  text changed or added, which a test or a tool that reads it whole meets.
- **The host's API**: a function, option, event or message changed or added.
- **Added**: what is new and changes nothing a running program did.

## Unreleased

Decisions: 1–727.

The first release, carrying every decision §7 records, taken from 2026-09-28 to 2026-11-15
(waiting under decision 541, no release planned: its number, and whether its tag is
pushed, are put to the maintainer when a release is planned, `PLAN.md`'s RV-22, questions
1 and 2). No release came
before it, but `mix.exs` has said 0.1.0 at every commit of `main`, so a host who ran one
upgrades from a logex that said the same number. For that host, "What changes a running
program's outputs" lists each rule §7 records as replacing one that had landed on `main`
and that changed what a running program, or the runner under it, writes, found by a pass
through §7, oldest first (waiting under decision 541: `PLAN.md`'s RV-22, question 4, its
reading (b), put to the maintainer when a release is planned); a
word newly reserved or a form newly refused is told by the compile's own diagnostic, and
the host's API is `guides/reference/host-contract.md`'s, so this first entry lists neither
apart, but for a call that changed after its last item was written, under "The host's
API".

### What changes a running program's outputs

- **Each device is written again at every poll** (decision 130, amended "fixed timer as
  Logix", decision 132 superseded), the outputs it last wrote, on its own poll grid,
  where once Milestone 4's runner wrote a device only when its outputs changed. A drive
  that turns its outputs off when it hears nothing from its master stopped a conveyor
  after an hour of steady outputs; it runs on now. Look for: an adapter whose write
  counts or acts on each write, not on a change.
- **An integer result past its type's limit wraps** (decision 146, replacing 77), with no
  power out of the instruction, where a `dint` stopped at its limit before. A box
  counter's `add boxes 1 boxes` at 2,147,483,647 gives −2,147,483,648 on the next box,
  where the count stayed at 2,147,483,647; the `add` passes no power on that scan in
  both. Look for: every arithmetic instruction whose destination can reach its type's
  limit, and every rung that reads that destination.
- **`not` and the shifts and rotates compute in their source's type** (decision 214,
  replacing decision 147's rule for them and decision 206's `not` of a bool), the result
  then widened into the destination, where they computed in the destination's type. A
  lamp panel's `not left mask`, `left` a made limit switch and `mask` a `word`, gives
  16#0000 where it gave 16#fffe; `rol b 1 r` of a `byte` 16#81 into a `word` gives
  16#0003. Look for: `not`, `shl`, `shr`, `rol` and `ror` whose destination is wider than
  their source.
- **A held output stays held at a configuration edit's switch** (decisions 347, 386 and
  387, with the refusals of 374, 388 and 428): a point a var_output no rung writes is
  wired to, wired anew or rewired, keeps its value until a rung writes the var_output,
  reported held, where the var_output's value was copied over it at the first cycle
  under test, a conveyor's contactor reported held coming on; and an edit that
  would hold a var_output a rung reads, one of another type than its point, or one
  wired to a second point, is refused at accept, where it was taken. Look for: every
  configuration edit that wires a global from a var_output its program does not write.
- **Every device that answers takes a trip's 0** (decision 348): each device's write has
  its own time limit from its own start, where every write of a round shared one
  deadline, so a panel written after a slow drive was killed in its write, never took the
  0 and was the one the trip named. Look for: plants of more than one device.
- **A retained `tof` held on at an outage comes to rest at a warm restart or a start
  from the store** (decision 349, its means decision 385's), `.dn` 0, where its first run
  saw the rung false as a falling edge and ran its off-delay: a fan started by itself
  after a power failure; one already in its run-on resumes it, as before. Look for:
  every `tof` a `retain` reaches.
- **A trigger's rise that a trip cut off runs its event task on the next cycle**
  (decision 350), a warm restart's or a start from the store's first among them, where
  the task never ran: a box the event task counted was lost, and where the task alone
  cleared the bit, the bit never rose again. Look for: event tasks whose trigger is
  retained.
- **A restart asked while the runner runs is refused, whatever comes before it is
  served** (decision 354), where one that waited for its slot while a round was owed was
  served after a trip that round made, and cleared it: the line came back on after the
  trip with no restart asked after it. Look for: a host that calls `restart/2` without
  reading `status/1` first.
- **A retained timer's preset no instruction gives is kept at a start from the store**
  (decision 378), as a warm restart keeps it, where it started at 0, reported `{:preset,
  25, 0}`. Look for: retained timers and counters a program declares and runs on no
  instruction, and rungs that read their `.pre`.
- **A warm restart counts each timer from the restart** (decision 382), as a start from
  the store does, where it counted from the timer's last scan: a fan's run-on in a slow
  task stopped up to one interval sooner. Look for: retained timers in tasks of a long
  interval.
- **The rounds run on while a force is written to the forces file** (decision 437), the
  force taking effect at the first round after the write lands, where no round ran
  meanwhile, the outputs held where they were and a task's missed periods reported as
  overlaps: on a slow disk the conveyor's logic stopped for up to `write_limit:`. Look
  for: forces made while the plant runs.
- **A round whose clock reading is wrong writes no outputs** (decision 441, after 394),
  the trip's 0 the first thing the devices are given after it, where the round ran with
  no time passed and wrote its outputs before the trip. Look for: a host's own clock
  module.
- **A runner that wakes late, or whose step runs past the idle watchdog, lets its
  devices run before it judges them** (decisions 461, 484 and 486), so a device the
  machine's scheduler starved trips nothing, where it tripped the line as a hung one,
  every output 0, `{:io, "panel", :timeout}`; a device unheard for four idle watchdogs
  and a poll period trips the line whatever the runner's lateness. Look for: plants on a
  loaded or virtual machine.
- **An online edit's step while tripped writes the store** (decision 705), where nothing
  wrote it until a restart or a stop, so that a power cut lost what the edit changed: a box
  counter counting 5 boxes, made `retain` by an edit tested while the line stood tripped,
  came back at 0. A test, an untest, an assemble and a cancel after an untest write it, the
  step answering `{:ok, report}` as before, a write that fails or is cut reported as any
  other, and a step of a running plant writes none. A store a person edits by hand while
  the runner is tripped is written over at the step, as at a trip. Look for: a host that
  counts the store's writes, or takes a step's answer as quick on a stalled disk, where it
  now waits up to `write_limit:`. A step so taken that stops retaining a value, a `retain`
  taken away, a retained tag, global or instance taken out or an instance made another program
  type, first keeps the store as it stood as the next `<store>.dropped.<n>` (decision 714),
  by the copy rules of a fresh start: a copy that cannot be made writes no store, is
  reported in `status/1`'s `retain` and is made before the next write. Look for: a host
  that clears or counts the copies beside its store.
- **An online edit of a plant holds each point its report says it holds** (decisions 721,
  722 and 724). An edit accepted over one that added the same `var_output`, and was not
  cancelled, lost the hold of its point, which came on, or raised an error from its
  accept. A point of an array that a program wrote by element through a `var_external`
  went off, unreported, as a new connection took it over; each such element is now
  reported, `{:held, "lamps[0]", 1}`. And a test and an untest between which an instance does
  not run, an event task's, leave it as it was, with cycles between them or none, where the
  untest started its `var_output` at the 0 of its point, and the lamp never came on. Look for: a host that expects a
  `:held` entry of such an untest.
- **A runner that its store's period trips answers again** (decision 720): a hand-off of the
  store that took longer than `idle:` tripped the plant, every output 0, and then
  `Logex.Runner.restart/2` and `status/1` never returned; a request that waited for the
  continuous task's slot, an edit's `test/1` among them, ran twice. Look for: a plant with
  a large store and a small `idle:`.

### What no longer compiles, loads or starts

- **An online edit that leaves a held point to one of its two writers is refused where the
  hold cannot be kept** (decision 723). `m1.aux`, a `var_output` no rung writes, is wired
  to `k2` before and after the edit, and a second program writes `k2` through a
  `var_external`, which a configuration warns of. An edit that stops that write, or an
  untest of one that added it, is refused where `m1.aux` is wired to another point too, has
  another type than `k2`, or is read by a rung of its program. It was accepted, and the
  other point came on, or `k2` fell to 0, unreported. So is one that stops the rung of a
  `var_output` wired to two points that hold two values, its instance not run since an edit
  wired the second, until it runs. The bits of a word follow the same rules, decisions 374,
  388 and 428 among them (decision 725): a bit that the edit leaves undriven, or newly wires
  from a bit no rung writes, is refused where its `var_output` has another type, where a
  rung reads that bit, or where it drives a second point. Write instead: one writer of each
  point, the old connection dropped in the edit, or take the change with a restart.
- **A warm start whose store takes longer than `write_limit:` to match no longer
  starts** (decisions 603, 660, 662 and 663): `Logex.Runner.start_link/1` answers
  `{:error, {:retain, :timeout}}`, no device opened and the store as it was, where it
  matched in the caller with no limit and started. A plant of 32,768 retained timers, the
  size the runner's documentation states, took 7.2 to 9.9 s on a busy machine and so no
  longer starts with the default 5000 ms; the store's read and its match each have the
  limit, so a start waits up to twice it. Write instead: a `write_limit:` the plant's warm
  start fits in, with room for a busy machine.
- **A store of `logex retain 4` edited by hand without its digest mended no longer
  starts warm** (decisions 604, 641, 664 to 668 and 670): a value line changed, added or
  removed, its count mended or not, is refused at the `digest` line, told the digest the
  lines give; a digest line mistyped is told so and the same digest; and a store with no
  `digest` line, one cut short with an end line written after the cut among them, is
  refused at its header, told that the values after its last line may be lost, with no
  digest offered. Each is told the way out, `start: :cold`, which copies the store first.
  Each digest of version 4 stands after the word of its scheme, `digest md5 <digest>`, and
  a line that names none, or a scheme this logex does not read, is refused at that line
  (decision 641). Write instead: what the refusal gives, the scheme's word and the digest,
  in the `digest` line, where the edit is meant and each value known; else start cold. A
  store an older logex wrote, of version 3, 2 or 1, is read as before. The refusal of a
  line that names no scheme, or one this logex does not read, is decisions 679 and 680.
  Since decision 684 a scheme's word a hand mistyped is told as that, where logex can tell
  the line is the store's own, its digest the value lines' or its two words swapped,
  `digest mb5 <digest>` and `digest <digest> md5`: the line is no line of the store's
  form, with what to write and no way to start cold, where it was told that this logex
  does not read the scheme, a naming line's swapped words among them. Since decision 685 a
  `digest` line that reads after one that does not is told at once, naming what the first
  names, and the first alone, where the line the refusal gave, written in, left two.
  Since decision 701 one that reads after a `digest` line of a scheme logex does not read
  is told too, that the first is to be removed where its digest is the value lines'.

- **A state that lacks a timer or a counter, or a member of one, is refused** (decisions
  654 and 690), by `call/4`, `put_inputs/3`, `scan/2` and `scan/3` and `Logex.Edit`'s
  steps, an `ArgumentError` each: ``state.env lacks `t`: it is a ton, a timer, which a
  state holds, as `Logex.Runtime.instance/1` makes it``, and for a map that lacks members
  ``state.env holds `n` without `cv`: it is a ctu, a counter, whose every member a state
  holds, ...``, at any depth, in a block's instance and each element of an array, where a
  timer's preset and a counter's read as 0 and a conveyor's `ton t 5000` was done at
  once. A host meets it with a state it built or cut itself, or with a plain swap of a
  program that adds a timer or a counter, or declares a timer where a counter stood. A map
  that holds every member of its type is taken, a `ton`'s under a `tof` among them, but not an
  `rto`'s under a `ton`, a `tof` or a `tp`, which holds an `r` they have no member for (decision
  699): ``state.env holds `t` with `r`, a retentive timer's reset: it is a ton, ...``, where
  the `ton` finished early. Write
  instead: the state `instance/1` or a scan gave, or `restart/3`, which takes such a state
  and starts a new timer or counter, a retained one's too, or a `Logex.Edit`, which starts
  what a candidate adds. `retained/2` takes it and leaves that instance out of the image
  (decision 689).
- **A program built by hand with a key of its tag table that is no name is refused**
  (decision 648), a line a key, ``"`box`'s tag key :total is no name: `box` was edited by
  hand after it compiled"``, at every check of decision 630 below, where `:total` was
  taken into the env. A name is a letter or `_`, then letters, digits or `_`
  (decision 693). Look for: a host that puts its own keys into
  `program.tags`.

### The language

- **A one-shot's storage bit written through a bit a tag numbers is warned as may be**
  (decision 715), `ote w.[n]` beside `ons w.3`: ``"`ote` may write `w.3`, the storage bit
  of the `ons` ..."``, where it said that the `ote` writes it, which it does only where `n`
  is 3. So is one written through a tag subscript (decision 719), `ote w[i]` beside
  `ons w[0]`, a `cal`'s output among them. Look for: code that reads that warning whole.
- **A write beside a coil is warned as a second coil is** (decisions 626, 645 and 673),
  "the last one in the scan decides it", where it compiled unwarned: a `cal`'s output and
  an `ote` on one tag, `cal s1 a b belt` beside `xic a ote belt`, two `cal`s' outputs on
  one tag, and any write but a latch's of a bool an `ote` or a pulse coil writes,
  `xic a move 1 belt` beside `xic a ote belt`, by literals or through the very tags,
  `move 0 lamps[slot]` beside `ote lamps[slot]` among them, where decision 246 had left it
  quiet, so a bool array's element is told as a word's bit is beside its word. A write
  after the coil is told ``already has an `ote` on line 5``, the coil after it ``is
  already written by the `move` on line 5``. A `cal`'s output on a bool is its coil in
  every rule of two coils: `cal s1 b w.3` beside `move 0 w`, `cal s1 b fl[1].3` beside
  `move 0 fl[1]`, `cal s1 b w.3` beside `ote w.[i]` and `cal s1 b lamps[i]` beside
  `move 0 lamps[j]` are warned as with `ote`, each the `cal` told ``is already written by
  the `cal` on line 5``. A `cal` and a `move` on one bool are warned too (decision 645);
  an `otl` and an `otu` beside an `ote`, and two `move`s, stay quiet. Look for: a test or
  a tool that reads a program's warnings whole.
- **A real literal a conversion writes into a long timer's `.pre` or `.acc` is warned of
  its nanoseconds** (decision 637), as an integer literal is since decision 196, by the
  integer the conversion gives: `lreal_to_lint 1.5e6 cure.pre` on a `ton_ltime` is told
  `1500000 ns is no whole number of milliseconds`, where it was told only that it reads a
  literal. A literal past a lint's range is told the value the lint keeps, its low 64
  bits, as a scan writes it: `lreal_to_lint 1.0e30 cure.pre` is told of
  5076964154930102272 ns, and `lreal_to_lint 1.8446744073709552e19 cure.pre`, which
  writes 0, of nothing. Look for: a test or a tool that reads such a program's warnings
  whole.
- **Four messages made true** (decision 597): `not` and the shifts are told they compute
  in their source's type, `` `not` computes in `w`'s type, a word (declared on line 1),
  and writes its result into `d`, a byte `` (decision 214), where they were told the
  destination's; a coil on a bit a tag numbers is told it writes one bit, ``the `otl` on
  line 6 writes one bit of it, `out.[sel]`, which a tag numbers``, where it was told it
  writes `out` whole, and a whole write after a coil on a bit of the word, `move 0
  faults[1]` after `ote faults[1].0`, `` `faults[1]` is written whole by the `move`, and
  its bit `faults[1].0` already has an `ote` on line 3 ``; a `var_output` nothing writes
  is told the value it holds, `it stays at 16777216.0`, not its spelling; and an
  unconnected `var_input` is offered ``a global or a constant``, no point. Look for: a
  test or a tool that reads these messages whole.
- **Four warnings given rightly** (decisions 598, 674 and 676): under an event task with
  an interval the one-shot, counter and `tp` warnings no longer say the trigger "is true
  at every run and never pulses", which a run at the due time disproves; a real's limit
  compare, `ge speed -3.4028235e38`, is warned as an integer's is; a block's warnings
  travel with its type, given through `types:` after the program's own in its table's
  order, and by `Logex.compile_files/1` to every program that holds it, where only the
  first to load it held them; and a configuration's real initial list is told ten rounded
  literals and a count of the rest, as a program's is. Look for: code that counts
  warnings, or reads a program's as its own alone.
- **A diagnostic that lists names tells the first hundred and a count** (decisions 636,
  642 and 649),
  as a refusal of the host contract's does since decision 629: a block's "its members
  are", a `cal`'s formals, the function blocks given, a configuration's "its var_inputs
  and var_outputs are", the types given and the files a type's mistakes are cited in, each
  `` ..., `i00100` and 9901 more, not listed ``; and an instance that leaves more than a
  hundred var_inputs unconnected is told the count first, `` `f1` leaves 10000 var_inputs
  unconnected, `i00001`, ... and 9900 more, not listed: connect each ... ``. Each name the
  list shows is quoted whole (decision 633). So is the chain of a block that would hold
  itself, `` `b2000` cannot hold an instance of `b1` (b2000 → b1 → … → b99 and 1901
  more, not listed) ``, from files or among the types given. Look for: a test or a tool
  that reads such a list whole.
- **Three refusals that help more** (decisions 599 and 675): an unknown instruction is
  offered the nearest mnemonic, ``unknown instruction `otee` — did you mean `ote`?``, by
  the bounded search a tag's name has (decision 520), compared in lowercase; a type word
  the loader found no file for names the file, ``unknown type `nofile`: there is no
  `nofile.ld` beside `prog.ld`, and logex has ...``; and a configuration whose program
  type does not compile still tells its instances' connections whose far end is wrong,
  ``no global `pbb` — did you mean `pb`?``, beside the compile's mistakes. Look for: a
  test or a tool that reads these messages whole, or counts a configuration's diagnostics.

- **A conversion logex lacks, and a mnemonic of three letters, are told more** (decisions
  643 and 644): an unknown word shaped as a conversion, `<from>_to_<to>` or
  `<from>_trunc_<to>` with `<from>` a type, is told the conversions from that type,
  ``unknown instruction `int_to_bool` — the conversions from `int` are `int_to_sint`,
  ...``, where it was offered the nearest mnemonic, `int_to_lword`; a `bool`'s is told
  nothing more, `bool` having none. A word of three letters for which the search offers
  none is offered the mnemonic one letter changed, left out or added, a coil first,
  ``unknown instruction `otx` — did you mean `ote`?``, where it was offered nothing; a
  suggestion the search gives stands. A `bool`'s conversion
  told nothing more is decision 687.
- **A conversion mistyped is offered the nearest, and two letters swapped count as one
  edit** (decisions 686 and 688): ``unknown instruction `int_to_dnt` — did you mean
  `int_to_dint`? The conversions from `int` are ...``, where it was told the list alone, a
  conversion between two types logex lacks, `int_to_bool`, told the list as before; and
  ``unknown instruction `oet` — did you mean `ote`?``, where it was offered nothing, every
  suggestion given before standing. `out`, the coil of other vendors' ladder, is told
  `ote` and not the unlatch `otu` (decision 695). Look for: a test or a tool that reads
  these messages whole.

### The host's API

- **`restart/3` takes a state that lacks an added array of timers, counters or function
  blocks** (decision 716), at any depth, and starts each element, as it takes one that
  lacks one added timer; `retained/2` takes it too and leaves the array out of the image.
  Both refused it. An array of an elementary type the state lacks, and an array of blocks
  that hold one, are refused as before.
- **`Logex.Configuration.Text.entries!/1` and `print/1` refuse two entries whose line
  `read/1` refuses** (decision 717), a connection whose instance names an element, `k1[1]`,
  and an integer of more than 10,000 characters, an `ArgumentError` that names the entry:
  ``not an entry a configuration file can say: a connection's instance is named whole,
  never by one of its elements, got: ...``. `print/1` wrote a line for each. `-0.0` is
  still written as `0.0`. They also refuse a `nil` in an array's initial list, for which
  `print/1` wrote nothing, so that `[1, nil, 2]` read back as `[1, 2]`.
- **An online edit's `:held` report names a part of an output** (decision 725): the element
  or the bit whose only rung an edit removes, where it keeps a rung of another,
  `{:held, "o[1]", 1}` and `{:held, "w.1", 1}`, which stayed on with no entry. The output
  is still in each scan's outputs, whole. A plant's edit names the bit of a global so,
  `{:held, "l.1", 1}`, whichever program or connection drove it, and a word newly wired from
  a `var_output` whose program writes some of its bits holds the others. Look for: a host
  that takes each `:held` name for an output's.
- **An online edit's `:added` report gives every array as a list** (decision 715), a new
  array tag of a block's, and an array inside the map of an instance the switch starts,
  in `Logex.Edit` and `Logex.Configuration.Edit`, where each was the state's tuple,
  `{:added, "s1.limits", {3, 4}}`. Look for: a host that reads a tuple there.
- **`Logex.Program.edited_by_hand/1` refuses a real written where no real is**, so that
  `Logex.Runtime.instance/1` and every call that checks a program so refuse it with an
  `ArgumentError`: a `sqrt` into an integer, a `move`, arithmetic, `neg`, `abs`, a
  conversion to a real or a `cal` that writes a real into a tag that is none, a `mod` that
  computes in a real, and a `cal` that copies a real into an integer var_input, each
  possible only in a program changed by hand after it compiled, where the check passed it
  and a scan raised Erlang's "construction of binary failed" or `ArithmeticError`.
  `Logex.Program.destination/3` with `:real` gives `{:error, {:real, type}}` for an
  integer type, where it gave `{:ok, type}`. Look for: a host that builds or changes a
  `%Logex.Program{}` by hand.
- **`Logex.Program.edited_by_hand/1` refuses a value of another kind than its
  destination**, as it refuses a real written where no real is: an integer, a bit string or
  a bool written into a real by a conversion, a truncation, a coil, `ons`, `osr` or `osf`, or
  by a `move` or a `cal` into a member; an integer or a bit string written into a bool; a
  value written into a whole instance or array, into a bit of a value that has none or into
  an element of a tag that is no array, or into a member of a tag or an element that is no
  instance; a whole instance or array that a `move` or a `cal`
  copies; and a `cal` that copies an integer or a bit string into a bool var_input. For
  example: `` `p`'s `real_to_int` on line 3 writes an integer into `d`, a real, which is no
  integer or bit-string type: `p` was edited by hand after it compiled ``. Each is possible
  only in a program changed by hand after it compiled, where the check passed it, and the
  next scan refused the state as outside its type, or the scan raised Erlang's error. Look
  for: a host that builds or changes a `%Logex.Program{}` by hand.
- **`Logex.compile/2` takes `declared:`** (decision 607), the tags `Logex.Tag.new!/5`
  builds, entered in the table before the source's declarations as
  `Logex.Compiler.instructionize/3` takes them: `Logex.compile(source, name: "belt",
  declared: [Logex.Tag.new!("start", :bool, :var_input)])`, where it refused the option.
  The options come in any order, each once; a tag the source declares too is a diagnostic
  at the source's line, and a `declared:` that is no list of tags raises in
  `instructionize/3`'s words. The refusal of other options names `declared:` too, "...
  their types, and tags declared from Elixir, each once in any order, as in ...". Look for:
  code that matches that message whole.
- **`Logex.Configuration.Text.print/1` prints every configuration `new!/1` accepts**
  (decision 601): a real global's initial value that is no value of its type, `initial:
  0.1` on a `real`, is printed as the shortest text that reads back to the value the
  global holds, `var_global sp real 0.1`, where `print/1` raised that it is "not an entry
  a configuration file can say"; `compile/3` reads it back holding that value, its
  `initial` the nearest real, `0.10000000149011612`. `Text.entries!/1` takes any float the
  type holds, and refuses one past its range or one written as 0.0 in the words "one its
  type holds, within its range and not written as 0.0". Look for: code that rescues
  `print/1`'s `ArgumentError`, or matches the old words.
- **A configuration's `warnings` hold its program types' warnings** (decision 638), after
  its own, each program type's once, in the order its instances first name them, each
  message naming its type, ``program type `conveyor`: `belt` already has an `ote` on line
  4: ...``, its line and file its program's, from `Logex.Configuration.new!/1`,
  `compile/3` and `compile_file/1`, where they were only in each program type's own
  struct; each program keeps its own as it was. Look for: code that reads a
  configuration's `warnings` as its own alone, or counts them.

- **`Logex.Configuration.Global.new!/3` refuses an initial value no global of its type
  holds, at once** (decision 555), an `ArgumentError`, where it kept any value and
  `Logex.Configuration.new!/1` or `check/1` refused it later, a line of the
  configuration's refusal. A host that builds a fan's run lamp with `Global.new!("fan_on",
  :bool, initial: true)` is told there, ``the initial value of global `fan_on` must be an
  integer, found true``, and `initial: 300` for an `:sint` is `` `trim` is an sint: `300`
  is outside -128 to 127 ``: each the line `check/1` gives of the same value in a global
  with no location, a value that is no number, a number outside the type, -0.0 in a
  real, and an array's list of another length or with an element its type does not hold
  among them. A value the type holds is as it was; a struct built by hand, or changed
  after, is refused where it was, by `check/1` and `new!/1`. The name, the type and the
  location are judged there too since decisions 576 and 577, below, and nothing but an
  `ArgumentError` comes out of `new!/3` whatever it is given. Look for: a `rescue`
  around `Logex.Configuration.new!/1` or a read of `check/1`'s diagnostics that expected
  a global's wrong initial value there, where the global came from `Global.new!/3`.
- **`Logex.Configuration.Global.new!/2,3` refuses every mistake of the one global at
  once** (decisions 576 and 577), each in the lines `check/1` gives of the same struct
  built by hand, where it judged the value alone and kept the rest for `check/1` and
  `new!/1` to refuse, a line of the configuration's refusal: a name that is not one name
  token, `new!("conveyor speed", :dint)`, ``"conveyor speed" cannot name a global: a
  name is a letter or `_`, then letters, digits or `_` ``, or a configuration file's
  keyword, `` `task` is a keyword and cannot name a global ``; a type that is none,
  `new!("speed", :float, initial: 5)`, ``global `speed` has type :float: a global is
  :bool, …``, or an array of a bad size; a location that is none, `new!("speed", :dint,
  at: 5)`, or not in its one spelling; `retain: true` on a located global; and any
  initial value on a located global, a box counter's photo-eye `new!("eye_1", :bool,
  initial: 1, at: "panel.i.0")` told `` `eye_1` is an input point: its value comes from
  the input image, so it takes no initial value `` where it was kept, and with
  `initial: 2` told that line where it was told the type's, a bool holding 0 or 1, and
  then refused again by `check/1` once the number was mended. A location not in its one
  spelling, `at: "panel.I.0"` or `"panel.i.00"`, is the point it names for these lines,
  so the photo-eye's call is told the point's line beside the spelling's, by `new!/3`
  and `check/1` alike, a configuration file's line among them, where it was told the
  spelling's alone, or the type's beside it, and the point's once the spelling was
  mended; a location that is none, `panel.x.0`, names no point, its value judged against
  the type as before. Several mistakes are one
  `ArgumentError`, a line each, in `check/1`'s order; every struct `new!/2,3` gives is
  a `Logex.Configuration.Global.t()`. Two globals of one name, or two on one point,
  stay `check/1`'s. Look for: a `Global.new!/2,3` call whose name, type or location a
  later step corrects, or that sets an initial value or `retain: true` on a located
  global, which now raises where the global is built.
- **A long number is quoted cut in a host's refusal** (decision 583): `Logex.Tag.new!/5`,
  `Logex.Configuration.Global.new!/3` and `Logex.Configuration.check/1`, and so the
  lines `Logex.Configuration.new!/1` raises from `check/1`, quote a number past 10,000
  characters by its first 24 and how many it has, as a compile quotes a long literal,
  where they quoted it whole: a
  totaliser's `Global.new!("total_boxes", :dint, initial: 10 ** 100_000)` raises
  `` `total_boxes` is a dint: `100000000000000000000000…` (100001 characters) is outside
  -2147483648 to 2147483647 ``, some 100 bytes where it was a hundred thousand digits,
  and in milliseconds where the whole text took time growing with the square of its
  digits, a second for 320,000. A number of 10,000 characters or fewer is quoted whole,
  as before; one inside a value that is no number, a list's, is cut the same way. A
  connection of an array var_input to a long constant is told the element to connect,
  `` the first `m.limits[0]` ``, where its example line held the constant. Since decision
  586 so does every other refusal of the host contract, `new!/1`'s own lines among them
  (below). Look for: code that reads a number back out of such a message.
- **Every refusal of the host contract quotes a long number cut** (decisions 586, 612,
  614 and 615), as
  decision 583's three do: `Logex.compile/2`'s and its loaders', `Logex.Runtime`'s of a
  state, a scan, inputs, a program edited by hand, a resource or a retained image,
  `Logex.Edit`'s and `Logex.Configuration.Edit`'s, `Logex.IO.bind!/2`'s and
  `points/1`'s, `Logex.Runner`'s of its options, its clock's answers, a force and a
  request, `Logex.IO.Sim`'s, the runner's clocks', and `Logex.Configuration`'s own,
  `new!/1`'s of what is no keyword list and of an element brought with a line,
  `compile/3`'s and `compile_file/1`'s of an argument that is no text, `initial/1`'s and
  `watchdog/1`'s. Each quotes the value the host gave as `inspect/1` shows it, with its
  limits, a number past 10,000 characters by its first 24 and how many it has, where it
  quoted the number whole: `Logex.Configuration.new!(10 ** 100_000)` raises
  "Logex.Configuration.new!/1 takes a keyword list of name:, programs:, tasks:,
  globals:, instances: and connections:, got: 100000000000000000000000… (100001
  characters)", 168 bytes where it was a hundred thousand digits, and a global brought
  with `line: 10 ** 1_000_000` is told in milliseconds where its line took 9 s and a
  megabyte. The integers a refusal wrote out itself are cut too: a timer's `last` later
  than the instance's `now`, a scan's time that went backwards, an input or a held value
  outside its type, a clock's time out of range, an edit's generation and the line of a
  program or configuration edited by hand. A value of 10,000 characters or fewer is
  quoted as before. A line of a program edited by hand that is no integer is quoted as
  `inspect/1` shows it, `"7"` with its quotes where it was written bare, and a tuple is
  told in the refusal where `Logex.Runtime.put_inputs/3`, `call/4` and `instance/1`
  raised `Protocol.UndefinedError`. So is a program's name a refusal quotes, where a
  number was written whole and a tuple raised `Protocol.UndefinedError` out of
  `put_inputs/3`, `call/4`, `restart/3` and `Logex.Edit.accept/3`, and a sim's own count
  of inputs, which `inputs:` gave. A struct that writes itself out, a `Date`, a `Time` or
  a `Version`, holding a long number is shown field by field, `%Date{year:
  100000000000000000000000… (100001 characters), month: 1, ...}`, where its own text
  wrote the number whole, 8 s and a megabyte at a million digits, and a `Time` raised
  `Inspect.Error` inside the message. Where two long numbers a refusal compares cut
  alike, a timer's `last` and the instance's `now`, a scan's time and the instance's,
  the refusal says by how much they differ. A name, a location, a device, a program's
  name or a path that is no UTF-8 text is quoted as `inspect/1` shows it, `<<97, 98,
  255, 99>>`, where its bytes were written raw and the message was no text. Look for:
  code that reads a number back out of such a message, or matches a name in backquotes
  in one.
- **A refusal of many mistakes tells the first hundred and how many more** (decisions 610,
  627, 634 and 635),
  where it told one line a mistake however many: `Logex.Runtime.put_inputs/3`'s and
  `cycle/3`'s inputs, a state's values outside their types, a program, a candidate or a
  resource's program type edited by hand, a retained image's lines,
  `Logex.Runtime.start/1`'s and `Logex.IO.bind!/2`'s, `Logex.Configuration.new!/1`'s and
  `check/1`'s mistakes, and the options of `Logex.Configuration.Global.new!/3` and
  `Logex.Tag.new!/5`. After the hundredth, one line counts the rest, `and 99900 more
  mistakes, not listed`, in the order the lines came, none of them made: a box counter's
  bridge that keys 100,000 inputs by register number is told in 9 KB, where it was told
  in 9.6 MB and some 0.4 s, and 100,000 devices keyed by number in 4 KB, where it was
  4.5 MB. The unit is the mistake: an array input's value is one, told in up to eleven
  lines, its first ten elements that do not fit and a count of the rest, as before. A
  step of `cycle/3` refused for its globals tells its copy-in's and its var_externals'
  as one list, each global once. A refusal of a hundred mistakes or fewer is as it was;
  the runner's start, which tells a store's image in 50 lines and a count, counts those
  the start's refusal did not list. Look for: code that counts or parses the lines of
  such a message.
- **A line of a refusal that lists names tells the first hundred and how many more**
  (decisions 629 and 649), where it gave every name: `Logex.Runtime.put_inputs/3`'s "the
  var_inputs are", `cycle/3`'s "the input points are", an access path's "its members are"
  and "its public members", given to `get/2` and `get!/2`, `Logex.IO.bind!/2`'s points of
  a device no adapter is bound to, `Logex.Configuration.new!/1`'s and `check/1`'s "the
  types given are", the keys of `put_inputs/3` and `cycle/3` that each set one element or
  an array whole and by its elements, and a retained image's paths that name one path.
  After the hundredth name the line ends `and 9900 more, not listed`,
  `and 1 more, not listed` for one, each name past the hundred never quoted: a fan
  controller's 10,000 var_inputs and one key no tag has are told in 1 KB, where the line
  was 100,047 bytes, and the points of a panel of 10,000 inputs no adapter is bound to in
  2 KB, where they were 259 KB. A line of a hundred names or fewer is as it was. Look for:
  code that reads the names back out of such a line.
- **A name or a location past 4,096 bytes is cut where a refusal quotes it** (decisions
  613, amending 585, 628, 631, 632 and 633), at a character's boundary, and told how long
  it was, where it was quoted whole: a bridge's megabyte of a key to `put_inputs/3` is told ``input
  `aaaa…` (1000000 bytes) is not declared``, a line of some 4 KB in a few milliseconds,
  where it was a megabyte after some 1.6 s; so are `cycle/3`'s keys, `get/2`'s and
  `get!/2`'s paths, `IO.bind!/2`'s device names, a configuration's names and locations,
  `Global.new!/3`'s among them, and every name a refusal writes in backquotes itself:
  `Logex.Tag.new!/5`'s name with `.` parts or a subscript, `get!/2`'s tag an instance does
  not declare, a task's or an instance's name in a path, and every diagnostic of a
  configuration, which `check/1` gives and `new!/1` and `Logex.Runtime.start/1` raise, a
  task declared twice among them, where one was 5 MB, and of an online edit's, which
  `Logex.Edit.accept/3` and `Logex.Configuration.Edit.accept/2` give; a line to copy that would hold such
  a name holds its cut start, or none is given. A name past 4,096 bytes is offered no
  did-you-mean, and never is one, where `Logex.Tag.new!/5` of a megabyte's type text took
  13 s to look for one and `new!/1` 0.9 s to look past a megabyte's program type. A text
  past 4,096 bytes is judged text by them, as `inspect/1` judges one; a byte among them
  that starts no character shows it as `inspect/1` shows a binary. A name that holds a
  control character, a newline among them, is quoted as `inspect/1` shows it, escaped, so
  that no name writes a line of a refusal. A text of 4,096 bytes or fewer with none is as
  it was; a text a refusal shows as a value, a type's text among them, is cut as
  `inspect/1` cuts it, as before; a compile's diagnostics quote a name whole, as before.
  Look for: code that reads a name back out of such a message.
- **`Logex.Runtime.instance/1` refuses a program edited by hand that holds a struct where a
  map is due** (decision 616), a `Date` or a `Time` as its tags or its blocks, a line
  each in its `ArgumentError`, ``"`p`'s tags are no map of its tags by name, got:
  ~D[2026-11-24]: `p` was edited by hand after it compiled"``, where it raised
  `Protocol.UndefinedError`, Elixir's message, 100 KB with a long year; so are a
  struct as its arrays, units or reals, where it was told each of the struct's fields as
  a name. `Logex.Configuration.check/1`, `Logex.Edit.accept/3` and
  `Logex.Configuration.Edit.accept/2`, which check a program so, refuse it the same, and
  so do `Logex.Configuration.new!/1` and `Logex.Runtime.start/1`, where a configuration's
  check sorted a struct as the tags and raised; so is a held block's body whose table of
  block types is a struct or no map, whose tags are no map or whose rungs no list, a
  block type whose members are no list of members, and an entry of the rungs that is no
  rung, where they raised or were taken and a scan raised `FunctionClauseError`.
  `put_inputs/3` and `call/4` check a program's shape alone, as before. Look for: a
  `rescue` of `Protocol.UndefinedError` or `FunctionClauseError` around `instance/1` or
  `new!/1`.
- **A program edited by hand whose table holds a tag that is no `%Logex.Tag{}` is
  refused** (decisions 630 and 639), a line a tag, by name: a box counter's host that
  puts a `Date` where `total`'s tag goes, `%{p | tags: %{p.tags | "total" => ~D[2026-11-24]}}`, is told
  ``"`p`'s tag `total` is no %Logex.Tag{}, got: ~D[2026-11-24]: `p` was edited by hand
  after it compiled"`` by `Logex.Runtime.instance/1` and `instance/2`,
  `Logex.Configuration.check/1` and `new!/1`, `Logex.Runtime.start/1`,
  `Logex.Edit.accept/3` and `Logex.Configuration.Edit.accept/2`, where each raised
  `FunctionClauseError` out of `Logex.Program.tag_destination/2`; so is a tag of a held
  block's body, which was taken. So is a map that names `Logex.Tag` but lacks one of its
  keys or holds one more, `%{__struct__: Logex.Tag}` or `Map.delete(tag, :type)`, which
  passed for a tag. Look for: a `rescue` of `FunctionClauseError` around those calls.

- **`Logex.Runner.status/1`'s `retain` tells where no digest was checked** (decision
  669), a new key, `unchecked`, `true` where a warm fresh start read a store of version 3,
  2 or 1, a lamp panel's store of version 4 relabelled `logex retain 3` with its `digest`
  line taken out among them, and `false` otherwise. The key, and that versions 2 and 1
  count, are decisions 691 and 692. Look for: code that
  compares the whole map of `retain`.
- **`Logex.Runner.status/1`'s `forces_unknown` is a list of every set a cut write of the
  forces file held** (decision 600), newest first and each once, `[]` where none stands,
  where it was the newest set alone, or `nil`: an operator's panel whose writes of `eye`
  and then `estop` are both cut shows both sets, where `forces_unknown` named the
  second's alone and the disk then landed the first's, `eye` forced in the file and
  named nowhere. A write that lands or fails empties the list; a restart keeps it.
  Look for: code that reads `forces_unknown` as a map or
  matches it against `nil`.
- **A refusal of the forces file tells each problem of a line** (decisions 600 and 657 to
  659), a line
  each: a point forced on an earlier line, and then its value that does not fit or its
  name that names no input point, where the line forced already was told alone: an oven's
  file of `zone_t 1 2 3` and then `zone_t[4] 1.0e39` is told that `zone_t[4]`
  is forced on line 1 already and that 1.0e39 does not fit a real. A line with one
  problem is told as before; the refusal still tells its first 50 problems and a count.
  A name that is no input point, `nope`, is told so alone on each line that names it,
  where a second line naming it was told that `nope` is forced on line 1 already, which
  forced nothing (RV-34's second host lane's review). Look for: code that counts the
  lines of such a refusal.
- **A trip names the reason a linked helper took its device down with** (decision 600),
  `{:io, device, {:down, reason}}` as `Logex.IO` documents it, where a round's write that
  found the device gone before the runner took its exit, a helper of `init/3`'s that
  ended as `init/3` ran among them, tripped `{:io, device, {:down, :noproc}}`. Look for:
  code that matches `{:down, :noproc}` in a trip.

- **A warm fresh start matches its store within the write limit** (decisions 603, 660,
  661 and 663), the
  store's text read back and its values laid over the resource in a process of its own,
  limited to `write_limit:` of real time as the read before it is, so that
  `Logex.Runner.start_link/1` over a store too large to match in it answers `{:error,
  {:retain, :timeout}}`, no device opened and the store as it was, where it matched in
  the caller with no limit: a plant of 32,768 retained timers, the size the runner's
  documentation states, took 9.9 s on a busy machine, and 327,680 took 171 s, the caller
  held throughout. A cold start's judge of the store, the same match, past the limit
  copies the store before it writes over it. Look for: a
  plant whose store's warm start takes near 5000 ms, which needs `write_limit:` more.
- **The store holds the digest of its value lines, as `logex retain 4`** (decisions 604,
  641, 664 to 668 and 670 to 672), a line `digest md5 <digest>` before the end line, the
  MD5 of every line after the configuration's but the naming lines, the digest's and the
  end line, so that a fresh start refuses a store whose value lines a hand changed, added
  or removed without mending it, told the digest the lines give and the way out, once
  every other line of it reads: a box counter's `t1.boxes.cv dint 4` edited to `dint 7`,
  or a line removed and the count lowered, where it was read and its tag given its initial
  value unreported. A digest line mistyped is told the digest the lines give and the way
  out too. A store of version 4 with no digest line, one cut short and an end line written
  after the cut among them, is refused at its header, told that the values after its last
  line may be lost and the way out alone, no digest offered, so that no cut store is read
  with its lost values at their initial values; a store of version 3, 2 or 1 is read as
  before, and the next write makes it version 4. Every digest of version 4 names its
  scheme before it, `resource md5 <digest>`, `program <type> md5 <digest>` and `digest md5
  <digest>`, so that the scheme can change one day and a store written before the change
  still be read: the schemes are one table, MD5 its one row, a line that names no scheme
  is refused and told the form that names one, and a scheme this logex does not read is
  refused by its name, with the way out (decision 641). An older logex refuses
  version 4 and starts it only cold. The table of schemes, and a line that names no scheme
  or one this logex does not read, are decisions 677, 679 and 680. Look for: a script
  that edits the store, which now writes the digest and each scheme's word, and code that
  matches the header `logex retain 3`, the count of the end line or a naming line's two or
  three words.

- **An online edit that adds an array of instances to a function block is taken**, where
  `Logex.Edit.accept/3`, `Logex.Configuration.Edit.accept/2` and the steps after them
  raised `KeyError`: a conveyor's `lane` block given `var ta ton[2]`, `ctu[2]` or `gate[4]`.
  So was an untest after a restart under a candidate that had removed such an array. The
  array starts whole, each switch that starts one reporting it once by its path,
  `{:added, "s1.ta", [...]}`, its value a list; that shape of report is provisional
  (`PLAN.md`'s RV-35, question 10). A member input logic no longer writes in an element
  of a block's array, `ta[1].pre`, is now reported `:unwritten` (decision 96), where no
  step told of it. Look for: a `rescue` of `KeyError` around an edit's calls.

### What it carries, by the work that built it

- **Program organisation and the first online edit** (decisions 1–29). The direction
  taken on 2026-09-28, decisions 1–14: a program compiled to a named, stateless value run
  as instances, and Milestone 2's order (1); Milestone 1's changes, a named program
  (`Logex.compile/2`), `call/4`, one diagnostic type carrying the file and line, the
  evaluator's read-only scan and declared, nested timer instances (2); a
  configuration in a file of its own (3) and a function block's file headed
  `function_block <name>` (4); a connection written `m1.start pb_start_1` (5) and an I/O
  point `at panel.q.0` (6); every `var_input` connected (7); each timer timed from its own
  last scan (8); an instance's state as nested maps on its block type's schema, a timer's
  `.pre` and `.acc` alone written from outside it (9); words reserved by the kind of file
  (10); the scheduling policies, a priority on every task, a tie to the earlier due time,
  missed periods coalesced and counted, a `single` already true at start firing (11); a
  `cal` whose EN is false writing nothing (12); elapsed time given in integer
  milliseconds (13); and a watchdog fault stopping the scan, writing every output 0 once
  and waiting for a restart (14). Then decisions 15–29: a controller declared from Elixir
  as plain data (15), the Elixir compiler never on the path that changes a running
  program (16), Spark kept out of logex (17); and the online edit of a lone instance,
  staged from the start (`Logex.Edit`, 18), a task's interval and priority changed while
  running and nothing else of it (19), an output an edit leaves undriven holding its last
  value (20), and decisions 21–29 its rules across a switch.
- **Configurations, tasks and function blocks**, Milestone 2 (decisions 30–54): a
  configuration of program instances on periodic and event tasks, wired to I/O points,
  sharing globals through `var_external` (`Logex.Configuration`), written as a `.logex`
  file or built from Elixir data; function blocks of a user's own, one a file, run with
  `cal`.
- **A configured plant's online edit**, OE-2 (decisions 55–66): `Logex.Configuration.Edit`,
  the same steps over a running resource.
- **Counters, timers, arithmetic, pulse coils and the forward jump**, Milestone 3
  (decisions 67–107).
- **The wall-clock runner**, Milestone 4 (decisions 108–143): `Logex.Runner` on a clock
  through device adapters, a watchdog on every task, a trip that switches every output
  off once, forcing kept in a file across a crash, and online edits while it runs.
- **Data types**, Milestone 5 (decisions 144–265 and 286–290): IEC's integer widths, signed
  and unsigned, a result past its width wrapping with no power; based literals; the typed
  counters and the long timers; the bit strings and their instructions, a bit whose number
  a tag holds; `real` and `lreal`; arrays of up to three dimensions, by literal subscripts
  or a subscript held in a tag, located at I/O points, and of timers, counters and blocks;
  and the typed conversions between them.
- **Retained values and a true warm restart**, Milestone 6 (decisions 266–285 and
  291–346): `retain` and `non_retain`, a warm restart keeping what is marked, the retained
  image as plain data, and the store a runner keeps on the host's disk.
- **The review of the whole codebase after Milestone 6** (decisions 347–545): every source
  text compiling or told why, a rung that writes nothing refused; held outputs that hold;
  each device's write and every file write limited in time; a store cut short refused and a
  fresh start that drops anything keeping a numbered copy; the suite's cost pins bounds
  measured within the run; the host contract named; a long refusal bounded and a compile
  run in a process of its own; a store written by another program warned of; the
  simulator taking the configuration's addresses; README's examples as files under
  `examples/`; CI naming a red run's failed tests, and this release step; typespecs on the
  host contract, which OTP's Dialyzer reads in CI, red on any warning its flags give, and
  the suite holds to every value a function gives (RV-24); RV-26's,
  decisions 527, 528 and 530, a program's text read canonically before the store compares
  it, the stale store's warning sent to the subscribers too and the store written as
  `logex retain 3`; RV-27's, decisions 532, 535 and 536, the words logex reads in any case
  and a bit's number in brackets read as logex reads them before the store compares a
  program's text, a version 3 store that names no program refused, and an end line under
  any header that takes none told as one; RV-28's, decisions 539 and 540, a version 3
  store that names its resource and no program refused, and each refusal of the lines
  that name a store's program ending with the way to start cold; and RV-29's, decisions
  544 and 545, a store that names a program type and no resource, its count not mended or
  the store cut short too, told its count or its cut alone and the missing resource once
  the count is mended, as a store that names no program or its resource alone is, and a
  store of a renamed configuration told the full way to start cold, which copies the
  store first, where it said nothing of the copy, that way out told once a refusal and a
  store refused for what a hand can mend told none, and the configuration's own name
  quoted in that refusal as any text a refusal quotes, at most 60 bytes, so that a long
  name no longer cuts the way out off (RV-29's review).
- **The documentation as a site**, DOC-1's first step (decisions 546 and 548): added, and
  nothing a program or a host's call did is changed. `mix docs` builds a site of README,
  the pages under `guides/` and each module's text, with ExDoc, a dependency of the `docs`
  environment alone, so a host that depends on logex still fetches nothing with it; the
  first page beside README is the tutorial "Your first program". A page's examples are run
  by the suite as README's are, its writing checked by `scripts/prose.exs` and its
  pictures drawn by `scripts/draw.exs`; a workflow builds the site on every push and
  publishes it from `main`.
- **The pages under the answers to DOC-1's close**, DOC-1's third step (decisions
  589–595, and 617–623 and 625, which take its readings as built): nothing a program or a
  host's call did is changed. A page that is not a reference has 2,000 words at most,
  `scripts/prose.exs` refusing a longer one, a reference page none (589 and 618), and each
  decision record's runs and long tables are on a contributor page it links, the pages
  listed in the contributors' map (589 and 619); "test" on the user's pages is the online
  edit's step alone, a test of the suite an "ExUnit test", and the contributors' words on
  one page (590 and 623); a reference page and a how-to guide use the host contract alone,
  a reference page showing the refusal of a type renamed by hand and a tutorial following
  its template (591, 621 and 622); every claim about Logix gives its source, or says "Not
  recorded" on the page of the differences from Logix alone, a decision record's among
  them (592 and 620); a picture shrinks to a phone's column and a wide table scrolls
  (593); README names four uses of logex, kept as drafted, links the GitHub issues for a
  defect and keeps its 154 lines (594, 617 and 625); and a record is edited in place while
  its choice holds (595). The site no longer links a Hex package that logex does not
  publish.
- **The text of the modules rewritten**, DOC-2 (decision 546 (a), the wording of decision
  596 with it): nothing a program or a host's call did is changed. The `@moduledoc`, `@doc`
  and `@typedoc` text of every documented module, which the site shows as the reference of
  the API, is written by the documentation's style guide, in plain technical English. Where
  the old text said what the code does not do, or left out a limit or a case that it has,
  the text says what the code does; the sentence that each module outside the host contract
  ends with is reworded, its meaning kept.
- **The answers to RV-23's questions** (decisions 705–713): each takes what was built,
  its mark made its number, but for one built with them, the store written by an edit's
  step while tripped (705), above; the others are a block's array input or output
  (706), the period's grid and its take-out's place (707, 712), `status/1`'s store (708),
  `retain_period:`'s limits (709), the simulated device's writes (710), a folder reached
  through a link (711) and nine readings (713).
- **Six readings of an edit's step while tripped and of a program edited by hand**
  (decision 718): each keeps what decisions 705 and 714 and RV-42 built.
- **The answers to RV-34's questions** (decisions 642–676): each takes what RV-34 built,
  so that nothing a program or a host's call did is changed by their record, but for seven
  that RV-35 built: a did-you-mean for a conversion logex lacks (643) and for a mnemonic
  of three letters (644), the golden record's rule widened (646), a key of the tag table
  that is no name (648), a host's state with no timer in it (654), `with` and `&&` in the
  clauses check (655), and a store relabelled `logex retain 3` told by `status/1` (669).
  The others are a list's ten and a count (642), a `cal`
  beside a `move` (645), a ring of block files (647), the count's words (649), a retained
  array with an element out of range (650), the store's copies and digests (651, 652),
  `child_spec/1` (653), the parser's `case`s (656), the forces file's refusal (657–659),
  the store's limit, version and digest (660–668, 670–672) and a program's and a block's
  warnings (673–676).
- **The answers to RV-24's questions**, RV-30 (decisions 549–555): `scripts/gate.sh` runs
  OTP's Dialyzer as its fifth step, after the suite, so a spec the code breaks is seen
  before the commit (549); a call whose answer is thrown away is red,
  `-Wunmatched_returns`, each of the 24 sites that drop one on purpose written `_ = ...`,
  none a defect and no behaviour changed (550); `Global.new!/3` refuses a wrong initial
  value at once, above (555); and as built, a warning that is no defect cleared by code
  that says what it does (551), a spec on every public function of the host contract
  (552), the resource read inside logex through one internal reader (553), and each
  value held to its spec by the suite (554).
- **Two more laws and a test** (decision 726): nothing a program or a host's call did is
  changed. `laws/` proves that an integer is rounded to its nearest real and that a task's
  next due time stays on its phase, and the suite holds many writes to a large array.
- **The laws on the latest Lynx** (decision 727): `laws/` alone is changed, its Lynx now
  commit `8a608be`.
