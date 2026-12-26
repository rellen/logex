defmodule Logex.Runner do
  @moduledoc """
  The wall-clock runner: a process that runs 1 configuration on a clock, through the devices
  that its points are bound to.

  The runner holds the resource of the configuration, a `%Logex.Runtime{}`, and runs its
  cycles. It is the only part of logex that reads a clock (`Logex.Runner.Clock`).
  `Logex.Runtime` reads no clock, so a cycle is a function of its arguments.

      {:ok, runner} =
        Logex.Runner.start_link(
          configuration: plant,
          io: %{"panel" => {Logex.IO.Sim, sim: panel}, "drive" => {Logex.IO.Sim, sim: drive}},
          clock: {Logex.Runner.Clock.Manual, clock}
        )

  ## Start a runner

  `start_link/1` takes these options. `configuration:` and `io:` are necessary.

  | Option | Value | Default |
  |---|---|---|
  | `configuration:` | The configuration that the runner runs | |
  | `io:` | Each device that the points are at, bound by name to its adapter, as `Logex.IO.bind!/2` takes them. `%{}` for a configuration with no point | |
  | `clock:` | `{module, clock}` | `Logex.Runner.Clock.Monotonic` |
  | `poll:` | The poll period of each device, in ms | 10 |
  | `overhead:` | The share of the time for the runner's own work, 10 to 90 percent | 20 |
  | `idle:` | The idle watchdog of the runner, in ms | 500 |
  | `write_limit:` | The limit of each file write and read, in ms of real time, 1 to 2147483647. It is separate from the heartbeat | 5000 |
  | `open:` | The limit of the opening of a device, in ms of real time: the adapter's `init/3` and first read | 5000 |
  | `forces:` | The path of the forces file | none |
  | `retain:` | The path of the store, the file that keeps the retained values across a crash | none |
  | `retain_period:` | How often the runner writes the store, 100 to 3,600,000 ms | 1000, also for `nil` |
  | `start:` | `:warm` or `:cold`: how a fresh start uses the store | `:warm` |
  | `name:` | A name that the runner registers, as `GenServer.start_link/3` takes one | none |

  These rules apply to the options:

  - `open:` is a whole number from 1 to 2147483647 for every device, or a map of device
    names to such numbers. Each device that the map names gets its own number, and each
    other device gets 5000. A name in the map that `io:` binds no adapter to is an error of
    the host.
  - A runner without `forces:` takes no force.
  - `retain_period:` or `start:` without `retain:` is an error of the host.
  - A `{:via, module, term}` name needs a module that is a registry: it exports
    `register_name/2`, `unregister_name/1`, `whereis_name/1` and `send/2`.

  `start_link/1` checks every option in the caller before anything starts. It checks the
  configuration as `Logex.Runtime.start/1` does, and the bindings as `Logex.IO.bind!/2`
  does. So a wrong option is an `ArgumentError` in the process of the host, and never a
  crash of the runner.

  The child spec of a runner has `restart: :temporary`. So a supervisor does not start
  again a runner that no person asked to start. Its `shutdown:` time is long enough for the
  close of every device and the write of the store, so that a supervisor does not kill the
  runner before that write. `child_spec/1` gives the time.

  ## Files

  ### The files that a runner holds

  A runner holds these files from its start until it stops, crashes or is killed:

  - its store, and the `.tmp` beside it that the store is written through
  - its forces file, and the `.tmp` of the forces file
  - each copy of the store, `<store>.dropped.<n>` with any number, and the `.tmp` that the
    copies are written through, `<store>.dropped.tmp`

  A start is an error of the host in these 2 cases:

  - Another runner of this VM holds a file that the start names. The start names it as its
    store, its forces file, the name of a copy of its store, or the `.tmp` of one of them.
  - Another runner holds a file at the name of a copy of this store.

  The error is 1 `ArgumentError`. It names the option, the path as the host spelled it,
  what the file is to the other runner and the pid of that runner. logex raises it before
  it reads the store or the forces file, and it writes and opens nothing. After the holder
  stops, crashes or is killed, the file is free, and the next start takes it. A start under
  a name that is already registered gives `{:error, {:already_started, pid}}` first, as OTP
  does, and claims nothing.

  The host must make sure that 2 VMs do not use 1 file, because a VM does not see another
  VM. logex also does not see that 2 paths through a linked directory lead to 1 file. It
  refuses a store or a forces file that is itself a symbolic link.

  logex resolves each path 1 time, at the start, against the working directory of that
  moment. It makes each read and write of the file through the resolved path. So a `File.cd`
  after the start moves neither file, and `./plant.retain`, `plant.retain` and the absolute
  path are 1 file to the check. `status/1` and each message give the path as the host
  spelled it. The claims are in a table that a process of logex keeps for the VM. The first
  runner starts this process, and it does nothing else.

  ### A file whose last write was cut

  A write that is cut at its write limit has its process killed. Its rename can still wait
  in the queue of the VM's file server, and it lands when the disk answers. So a runner
  that ends with its terminate callback gives up a file only after each write of it that the
  runner began has ended. This is true for every reason of the end: a stop, a shutdown, a
  crash or a start that fails.

  If the last write of a file was cut, a process of logex holds the file for the ended
  runner. It holds the 2 names of the forces file, or the 3 names of the store with the
  names of its copies. It holds them until the file server answers a call that logex made
  after the cut. The file server answers the calls of the cut write before that one. A start
  in this time is refused, and the message names the file, the runner that ended and the
  holder. A later write of the file that ends by itself frees the file at once, because the
  file server answered every call before it.

  A killed runner does not run its terminate callback, so it hands nothing on. Its writes
  are killed with it, and they can leave a rename in that queue too. A start can find a
  claim of a process that is not alive, a killed runner or a killed holder. It takes the
  file only after the file server answers a look that the start makes at that time, within
  its write limit. The file is then as the writes of the dead process left it. On a healthy
  disk, this is immediate. If the server does not answer in that time, the start is refused,
  and the message names the file and the process that left it.

  If the file server never answers, the file stays held. The holder ends only when its call
  is answered. If the host kills the holder, the same look at a later start protects the
  file, or the end of the VM does. logex sets no limit on this time.

  ### The write limit

  Every file write and read that the runner makes runs in a separate process. The limit is
  `write_limit:`, 5000 ms of real time unless set. It applies to these:

  - each write of the forces file and of the store, at every event and start
  - the write of the period
  - the copy of the store
  - the look at each file for a symbolic link

  The limit is separate from the heartbeat. So the sync of a healthy disk, on a machine
  whose cores are all busy, is within it. A disk that did not answer in that time is a
  stalled disk:

  - logex kills a write and reports `:timeout`. The result of the write is unknown until a
    later write lands or fails.
  - logex reports that a file cannot be read.

  The runner continues to answer.

  A start reads the working directory through the VM's file server to resolve a relative
  path. This also runs in a separate process, not in the caller. If the disk does not answer
  in time, the start has no file to hold, check or write. logex refuses the start and says
  that the store or the forces file "cannot be located". A forces file that cannot be read
  is different: a fresh start continues ("Forcing").

  A `force/3`, an `unforce/2` or an `unforce_all/1` writes the forces file off the runner's
  path, in a separate process with the same limit. The rounds continue while the write is
  out. The rounds and the waits refresh every device as usual. So the logic keeps the plant
  under control on a slow disk, and the time that the disk takes is not part of the runner's
  work on any request.

  ## Devices

  Each bound device runs in a separate process, linked to the runner. The process holds the
  state of the adapter and calls its callbacks. At a start, the runner opens the devices in
  the order of their names and reads each 1 time. Then it runs the first round at once. If a
  device cannot be opened, `start_link/1` returns `{:error, {:io_init, device, reason}}`,
  and logex closes every device that it opened before.

  A device that does not open within its `open:` limit is killed, and the reason is
  `:timeout`. The limit is separate from the idle watchdog. So a drive whose connect takes
  600 ms opens while the idle watchdog is 500 ms, and the heartbeat does not change. A card
  that hangs makes the start fail at the time that its limit gives.

  A restart gives a device that it opens again the same limit. A device that stayed up, and
  that the restart reads again, also gets its `open:` limit. So a gateway that stayed up and
  answers that read in 700 ms lets the restart continue. Every other call to a device has
  the limit of the idle watchdog plus 1 poll period, also the release of each device in a
  restart. The heartbeat stays the idle watchdog plus 1 poll period.

  The runner opens its devices before it handles anything that is sent to it. So a call or a
  stop by its name that comes first waits until the devices are open and the first round
  ran.

  ### Reads and reports

  - Each device reads its adapter every poll period on the runner's clock, from the time
    that the device was opened. The grid of the reads never drifts.
  - The device gives each other message that its process receives to the `report/2` of the
    adapter, if the adapter has one. So a device that reports passes on each change as it
    comes, between reads. A device that cannot report is read.

  A device keeps the newest reading of each point that the runner did not take. It passes on
  the part that changed since the runner last took a change of it. It does this by a call, 1
  change at a time, in order.

  - The runner refuses a change that holds a value that does not fit, or an address of no
    input point. This is an I/O fault ("Trips").
  - The runner takes nothing of a refused change. The device drops the reading of the refused
    point, so it passes that point on again at its next read that gives it. It passes on the
    other points with its next reading.
  - A restart reads every device whole. So a device that continues to give the wrong value
    makes each restart fail.

  From the release of a restart until the runner takes the device's read of that restart,
  the device passes nothing on:

  - The read is merged over every reading that the device holds and that the runner did not
    take. Such a reading can come between the release and the read. It can also be one that
    the device passed on before the release, and that the runner answered as stale.
  - So the read replaces such a reading for each point that the read gives. The runner
    checks the other points with the restart's read.
  - A reading that comes after the read is passed on against it.
  - The device can handle a report late, because it waited for the runner. If such a report
    came before the read, the device drops from it each point that the read gives.
  - If the restart is refused, the device passes on what it held, as it does for a change
    that is read while tripped.

  ### Changes and rounds

  The runner merges a change into the inputs of the next round. A change of the trigger of
  an event task makes a round at once. Such a trigger is an input point that is the `single`
  of a task. Each such change makes its own round, in the order of the addresses. The runner
  answers the device after those rounds ran and their outputs were written. So
  `Logex.IO.Sim.set/3` returns after them. While a device waits, it answers the runner's
  requests to it, so that neither waits for the other.

  ### Writes

  After each round, every device whose outputs changed gets every one of its output points,
  by address, in the order of the device names. The runner waits for the answer of the
  device, which comes after the adapter wrote them. Each write has the limit of the idle
  watchdog plus 1 poll period, from the start of its own write. The limit is on the runner's
  clock and as long in real time. So only the slowness of a device can cut its write. A slow
  device that was written before it, and that answered in time, does not cut it.

  The runner refreshes every device at these moments, and does not wait for an answer:

  - before each step of a round, with the deadline of that step: the watchdog of the task
    plus 1 poll period from the start of the step
  - before the writes, with the idle watchdog plus 1 poll period from that moment
  - again before the write of a device, if the clock moved since the last refresh

  So the device that the runner writes gets its own deadline. Every other device hears in
  time that the runner is well while the runner waits for a slow one. A refresh calls no
  adapter.

  At each poll, after its read, a device writes again the outputs that it wrote last. It
  does this also if no round wrote to it in the poll period. It does this only while the
  deadline of its last refresh did not pass. This is a fixed timer. So every device hears
  from the runner 1 time each poll period while the runner is well. The cost is 1 adapter
  write for each device in each poll period, in addition to the writes of the rounds. A poll
  writes nothing to a device that was never written, such as a device with no output point.

  ## Rounds

  A round takes the inputs, runs the steps of a cycle and writes the outputs. The steps are
  the due timed tasks and then the untimed programs: `Logex.Runtime.cycle/3`, cut into its
  steps.

  The runner keeps the anchor, the time on its clock from which it counts. It also keeps the
  `now` of the resource, the sum of the elapsed times that it passed. Each round passes the
  time since the last round: the clock less the anchor less `now`. So the rounding to whole
  milliseconds never adds up. The runner sleeps until absolute times on its clock, never for
  relative times, so the rounds keep their grid.

  - The first round runs at once after the start.
  - A program of the continuous task, or with no task, is an untimed program. While the
    configuration has one, the rounds run back to back, to the resolution of the clock. The
    next round is at the millisecond after the one in which the last round began. It is at
    once if the last round took 1 ms or more. Both are a wake on the clock. So at most 1 of
    these rounds runs in each millisecond of the clock. On the manual clock,
    `advance(clock, n)` runs n rounds if the rounds take no time. A change of a trigger adds
    rounds.
  - The due time of a periodic task is a wake of its own, at the next due time on the
    runner's clock (`Logex.Runtime.next_due_in/1`). The due tasks are the first steps of
    that round. A due time never preempts a round.
  - With no untimed program, a round comes only at the start, at a restart, at a due time,
    and at a change of a trigger.
  - A trigger that logic writes is the `single` of an event task that is no input point. If
    a round changes it, the next round is at the next millisecond of the clock. So 2 event
    tasks that write each other's trigger run 1 round each millisecond.
  - While the runner waits for a round that is more than 1 poll period away, it refreshes
    every device at least 1 time each poll period, with the deadline of the idle watchdog.

  ### The share for the runner's own work

  `overhead:` sets the share of the time for the runner's own work: the requests of the host
  that wait. The runner serves them in the slots of the conventional time-slice table. For a
  share of p percent, C = max(1, round((100 − p) / p)) and S = max(1, round(p / (100 − p))),
  both in ms:

  | `overhead:` | C | S |
  |---|---|---|
  | 10 | 9 | 1 |
  | 20 | 4 | 1 |
  | 50 | 1 | 1 |
  | 90 | 1 | 9 |

  The runner refreshes every device before it does its own work, in each of the cases that
  follow. A request of the host is served at once if no round is owed.

  With untimed programs, these rules apply:

  - After C ms of rounds, the runner serves the requests that waited, for up to S ms.
  - A round counts from its start to its end, at least 1 ms, without the runs of the timed
    tasks in it. So the runner's own work is never part of the count.
  - The slot comes at the end of the round that completes C ms. It serves its first request
    whatever the time, and each request whole. So it can be longer than S by 1 request.
  - A slot that finds no request queued stays open until a request takes it. A request that
    comes while a round is owed is then served at once, and the slot closes behind it. The
    count starts again at the slot in both cases. So the share still holds the requests to 1
    in each slot.
  - In the rest of a millisecond that a round did not fill, the runner serves its requests
    freely.

  With no untimed program, the share also holds the requests against a due periodic round:

  - A request that comes while a periodic round is due waits for that round, which runs
    first.
  - The requests that waited are served after it, each whole, while no round is due. So they
    use the time that no periodic round needs.
  - The share counts the rounds, each whole from its start to its end, at least 1 ms. The
    slot comes at the end of the round that completes C ms of them, with S ms as before. So a
    plant whose rounds are longer than their periods gives the host S ms of every C + S ms,
    never none and never more.
  - So a tight loop of `status/1` or `force/3` makes a due round wait for at most 1 request,
    or 1 slot.

  A slot serves the requests that are in the runner's queue when the round that brings it
  ends. A slot that finds none stays open, with untimed programs and without them. A caller
  can send its next request as the last one is answered. If that request is still in the
  mailbox when the round ends, the runner serves it at once as it comes, and it takes the
  open slot. So a single caller in a loop is served after every round that brings a slot. A
  step of an edit that adds the first untimed program, or removes the last one, starts the
  count again and closes an open slot.

  ### The manual clock

  The same rules apply on the manual clock. A round takes no time unless something passes
  time inside it, so a request is served before the next round. But a request that comes
  while a round is owed, after a round that passed time, waits for its slot. An open slot
  serves it at once. The slot comes in the `advance` that runs the round that completes C ms
  of rounds. With no untimed program, it comes in the `advance` that runs the due round after
  which no round is due. An `advance(clock, 0)` also counts. The slot comes no later than
  that. A request that finds an overdue periodic round does not run it.

  A test that calls from the process that moves the clock waits for ever. So call from
  another process, and move the clock until the call is answered:

      task = Task.async(fn -> Logex.Runner.get!(runner, "boxes.n") end)

      answered = fn answered ->
        case Task.yield(task, 10) do
          {:ok, value} -> value
          nil ->
            Logex.Runner.Clock.Manual.advance(clock, 0)
            answered.(answered)
        end
      end

      answered.(answered)

  Each `advance(clock, 0)` runs the 1 round that is owed, so at most C of them, 4 at 20
  percent, bring the slot.

  **A host's calls** go through the runner's mailbox, so each is served between two
  rounds. A mistake in one is the host's: the runner rescues the `ArgumentError`, replies
  with it, and the function raises it in the caller, the runner running on. A runner is
  given by its pid, or by the name it was started under; a call still waiting when the
  runner stops raises in its caller that the runner is not running, as a call to a
  runner already stopped does. Anything else sent to the runner changes nothing: a
  message or a cast is passed over, and a call that is none of its functions' is the
  caller's mistake, answered with the `ArgumentError` `Logex.Runner has no request ...`.

  - `get/2` and `get!/2` read the resource as `Logex.Runtime.get/2` and `get!/2` do, of the
    last round computed, a path that names nothing being `{:error, reason}` from the one
    and a raise from the other, and a path that is not a string a raise from both.
  - `status/1` gives the runner's state, its rounds, each task's overlaps and longest run
    against its watchdog, the latest wake and the longest wait between two refreshes.
  - `subscribe/2` sends the caller each event of the kinds it names, as `{Logex.Runner,
    runner, event}`: the resource's `{:overlap, task, missed}` and `{:fault, task,
    instance, fault}` and the runner's `{:trip, reason}` and `{:restart, mode}` by
    default, with `{:edit, step, report}`, and, only where named, the resource's `{:ran, task, instance, now}` and the runner's
    `{:round, now, outputs}`, each round's output points, since decision 474 those its
    writes reached where the round is cut once they have begun; and since M6-5, by default,
    `{:retain, {:error, reason}}`, a store write that failed, and since decision 528
    (RV-26) `{:retain, {:warning, message}}`, the fresh start's warning that its store was
    written by another program, sent to a subscription that takes `:retain` as it
    subscribes (below), and since decision 493
    (RV-19) `{:forces, {:error, reason}}`, the write of the runner's own set an orderly
    end made while the forces file stood unread (decision 472) that failed or was cut, a
    shutdown's, which answers no caller, among them (decision 507: a kind of its own, sent
    by default, and published by a stop as well as answered). A subscriber is monitored and
    dropped when it goes down. `unsubscribe/1` stops them.
  - `force/3`, `unforce/2` and `unforce_all/1` force an input point, below.
  - `stop/2` writes every output 0 once, through each device, and closes every device, in
    device-name order, before it returns (decision 116), and since M6-5 then writes the
    store, where one is named, answering `:ok` or `{:error, {:retain, reason}}` (decision
    275). It is served at once, whatever the share, a system message, so that a runner
    suspended is stopped too.
  - `restart/2` starts a tripped runner again (below); a runner that is running is the
    host's mistake (decision 133), judged as the restart arrives (decision 354): one asked
    while the runner runs, waiting in its mailbox while a round is under way or in its
    queue for the share's slot, is refused all the same where a trip comes before it is
    served, the trip refusing it.

  **Its store** (M6-5, `docs/organisation.md` §4.13; decisions 271, 275, 276, 284, 285,
  291 and 292). A runner given `retain:` keeps every value its configuration retains, the
  resource's retained image (`Logex.Runtime.retained/1`), in a file on the host's disk,
  which stands in for battery-backed memory:
  - *Its text* is a person's to read, and to edit by hand where a retained value tripped
    the plant (decision 284): `logex retain 4`, since decision 604 (RV-34), where it was
    `logex retain 3` since decision 530 (RV-26) and `logex retain 2` before;
    `configuration <name> written <time>`,
    the time of the write on the host's wall clock, in UTC to the second, read through
    the clock's `wall_ms/1` (`Logex.Runner.Clock`), for a person and for `status/1`, never
    for a timer; each retained global, `global total_boxes dint 41`; each retained
    `single`'s last sample, `trigger arm 0` (decision 313); each instance whose program
    retains anything, `instance m1 motor`, then its lines in path order, each instance on
    the way to a value with its kind, `m1.boxes ctu`, and each value with its type,
    `m1.boxes.cv dint 41`, an array's elements in the elements' order, `m1.weights int[8]
    0 0 12 14 0 0 0 0`, a real in the shortest text that reads back to it, and a timer's
    `last` never; since decision 517 (c) (RV-21), after the configuration's line, the
    program the runner ran as it wrote the store, `resource md5 <digest>`, the MD5 of the
    configuration's own lines, its tasks, globals, instances and connections as
    `Logex.Configuration.Text.print/1` prints them with no line of their own, and
    `program <type> md5 <digest>` a program type, in name order, the MD5 of its text, and
    of each user block's after it where it holds one, each digest after the word of its
    scheme since decision 641 (RV-34), `md5`, where a store of version 3 or 2 gives the
    digest alone, each since decision 527 (RV-26) as
    `Logex.Printer` prints it, one rung a line, one space between its elements and each
    literal by its value, a number in a name too, a subscript, a bit's number or an
    array's size (RV-26's review), and since decision 532 (RV-27) each word logex reads
    in any case lowercased and a literal bit number in brackets as the plain bit, so that
    a comment, an empty line, CRLF, spacing, a literal respelt, `16#3E8` for `1000` or
    `arr[02]` for `arr[2]`, or a keyword's case, `XIC` for `xic`, or `w.[4]` for `w.4`, in a
    `.ld` file changes nothing, where `md5sum` of the file gave it before, and a tag's
    case, a member's, a label's or a user block's name changed does; a
    `program` line with no `resource` line refused, and each read wherever it stands, as a
    global's line is (decision 531); since decision 530 the header `logex retain 3`, which
    a logex before RV-26 refuses at a warm start saying that it does not read the store's
    version, a `logex retain 2` store that names its program, RV-21's, compared by its
    types' bytes as it was written (decision 534), and one of `logex retain 3` or `logex
    retain 4` that names none, a hand edit's, refused at its first line (decision 537), as one that names it
    in part is (decision 535, RV-27), and since decision 539 (RV-28) one that
    names its resource and no program type, which no configuration gives, refused at its
    `resource` line (decision 543), where it was read and warned that each type
    was not in the store, each of the three told only once the store's count reads, since
    decision 544 (RV-29) decision 531's too, a store miscounted or cut short told its end
    line alone, and a naming line that does not read is told as itself; and
    since decision 604 (RV-34) the digest of its value lines, `digest md5 <digest>`, just
    before its end line, the MD5 of every line after the configuration's but the naming
    lines and itself, each ended by LF, so that a hand edit that does not mend it, a value
    changed, a line added or removed, its count mended or not, is refused at a fresh
    start, told what to write in its place, the scheme's word and the digest its lines
    give, and the way out, once every other line reads, and one of version 4 with none
    refused at its header, where an end line added to a store cut short or a value line
    removed with the count lowered read the lost values at their initial values
    unreported; a store of version 3, 2 or 1, which holds none, read as before
    (decisions 664 to 668 and 670); since decision 641 (RV-34) every digest of a store
    of version 4 names its scheme before it, so that the scheme can change one day and a
    store written before the change still be read: the schemes are one table, MD5 by
    `:erlang.md5/1` its one row, a scheme's word read in any case, each line naming its
    own, a line of version 4 that names none refused and told the form that names one,
    and a line whose scheme this logex does not read, a later logex's after a rollback,
    refused naming the scheme and those it reads, with the way out (decisions 677 to
    682), but since decision 684 a scheme's word a hand mistyped, its line the store's own,
    told as a line not in its form, with what to write and no way out; and since decision
    355 its end line,
    `end 12 lines`,
    its count of lines, the header and the end line among them (the words decision
    409's), so that a store
    cut short anywhere, at a line's end or inside a number, is refused at a fresh start,
    never read short. A store of `logex retain 2` and one of `logex retain 1`, which has no
    end line, are read as before. The runner writes each line ended by LF, and since decision 410 reads a line
    ended by LF, CRLF or a lone CR alike, as the source's and a configuration file's
    readers do, so that a store a hand edit saved with CRLF line ends starts, its lines
    counted however they end, where RV-5 refused it at its first carriage return; a
    comment, a tab and a byte no store holds are each told as what they are; and a
    refusal, the forces file's as the store's, names at most its first 50 problems and
    counts the rest, each text of the file it quotes at most 60 bytes and printable. A
    hand edit is made with the runner stopped (decision 284): a runner still running
    holds every retained value in memory, a warm restart starts from what it holds and a
    stop writes it over the edit. A store or a forces file that is a symbolic link is the
    host's mistake at start, every write being a new file renamed over the old, which
    would put a file in the link's place (decision 413).
  - *Its writes*: at every trip, of the resource as the trip left it, after every output
    is 0; at every `stop/2`, and since decisions 316 and 328 at every orderly exit, a
    parent's shutdown or `:normal`, after every output is 0 and every device closed; at every cold restart, of the
    resource as it restarts it, before any device is released or read (decision 291),
    and where a device then refuses it, of the resource as the runner still holds it,
    after the refusal's zeros (decision 317); since decision 705 at each step of an edit
    taken while tripped that changes the resource, `test/1`, `untest/1`, `assemble/1` and a
    `cancel/1` after an untest, of the resource as the step leaves it, before the step is
    answered, so that what it changed, a count it newly retains among it, survives a power
    cut, the step taken and answered `{:ok, report}` whether the write lands or not
    (provisional), and a `cancel/1` from the accept, which changes nothing, writing none
    (provisional); since decision 714 a step so taken that stops retaining a value, a
    `retain` taken away, a retained tag, global or instance taken out, or an instance made
    another program type, first keeps the store as it stands as the next of its numbered
    copies, by the copy rules of "A fresh start" below, so that one that cannot be made
    writes no store and stays owed, `status/1` naming the copy or the failure, a step
    while running keeping none; and at a fresh start with `start: :cold`, or with no store file,
    in the runner's own process once its name is registered and its files claimed, before
    any device is opened, so that a start refused, `{:already_started, pid}` or a file
    another runner holds, writes nothing (M11). Each is synchronous, written whole to
    `<path>.tmp` beside it, flushed and renamed over it, the forces file's rule, so that a
    crash at any moment leaves the old store or the new; since decision 353 each is made
    in a process of its own and limited to the write limit of real time, since decision
    400 `write_limit:`, where it was the idle watchdog and a poll period, as the period's
    write is where the runner waits on it, since decision 455 the retained image's
    take-out and the store's text made in that process within the limit too, as decision
    414 had the end's write make them, so that a store too big to make and write within
    the limit is cut off at it and reported, `:timeout`, and the runner answers on, where a
    trip's write of 131,072 retained timers kept it from every host call some 11 s making
    the text first (RV-13's question 7), one the disk has not
    finished by then killed and failed, `:timeout`, so that a stalled disk leaves the
    runner answering, its outputs 0 through the trip as ever, though one killed in its
    rename may land once the disk answers; since RV-4's review that process is linked to
    the runner, so that a runner killed while it writes takes the write down with it, the
    write doing nothing after the call of the file system it was in; and since M10 each write's `.tmp` is its own,
    made new and exclusively, whatever stands at `<path>.tmp` deleted, a FIFO, a link or
    a write's leftover, so that a write killed inside a call of the file system, which
    runs on to its end in the kernel, never writes into the next write's file: the store
    is the old or the new, never a mix (decision 392). A write
    that fails leaves the store as it was and is reported, `{:retain, {:error, reason}}`
    to the subscribers and `failed` in `status/1`'s `retain`: a trip stays a trip; a cold
    restart leaves the runner tripped as it was, every output still 0 and no device
    released or read, and answers `{:error, {:retain, reason}}`; a stop stops all the same
    and answers it; and a fresh start starts nothing and gives it. Since decision 391 a
    write past its limit, which may still land once the disk answers, is neither failed
    nor written: it is reported `{:retain, {:error, :timeout}}` as one that fails is, its
    caller answered `{:error, {:retain, :timeout}}` and a cold restart or a fresh start
    left as for a write that fails, and `status/1`'s `retain` names the file it may land
    in, `unknown: "plant.retain"`, the store or its copy as the host spelled it, `failed`
    nil and `written_at` the last write known made, until a later write lands or fails,
    and since decision 440 the key always there, nil where no write is unknown; a
    stop told `{:error, {:retain, :timeout}}` leaves the store so, the old or the new,
    the last write or the stop's. Since decision 317 a
    cold restart that a device then refuses writes the store back, after the refusal's
    zeros, with the values the runner still holds, the trip's, so that a refused restart
    changes nothing on disk or in memory, a write-back that fails reported as any failed
    write, the runner tripped either way. Since decision 316 an orderly shutdown from the
    runner's parent, a supervisor's `:shutdown` or a `{:shutdown, term}`, writes as
    `stop/2` does, after every output is 0 and every device closed, a failure reported to
    the subscribers; the runner tells a shutdown by its reason alone, so
    `GenServer.stop(runner, :shutdown)` from any other process writes as its parent's
    does, its caller given `:ok` and the failure only to the subscribers, where `stop/2`
    answers it (decision 327). Since decision 328 a `:normal` exit writes too, a parent's
    that ends `:normal` and a `GenServer.stop(runner)` from any process, after the same
    zeros and closes, so that every orderly exit writes. A runner that crashes or is
    killed, whose clock goes down, a shutdown of its own, `{:shutdown, {:clock, reason}}`,
    or that ends for any other reason, writes none (decision 292), so its next fresh start
    meets the last write, a period's or an event's; and one whose devices cannot be
    opened, whose `init/1` gives `{:error, {:io_init, device, reason}}` and so ends
    `:normal` with no `terminate/2`, writes none as it ends either: a warm start's store
    is as the caller left it, and a cold start's, `start: :cold`, or one with no store
    holds the initial values it wrote before it opened a device (decisions 271 and 291).
  - *Its period* (M6-6, decision 275): every `retain_period:` ms, 1000 unless set, on a
    grid from the runner's start on its clock, as a periodic task's due times are, a due
    time passed while the runner was busy skipped, never made up, and none while tripped,
    the trip's own write standing, a restart taking up the grid at its next due time
    (decision 707). The runner hands the resource as it stands to its writer between
    rounds, as its own work: with untimed programs first in the share's slot at or after
    the due time, out of its S ms and before the requests that waited, and with none at a
    wake of its own, or just after the round due with it or running then, so that the
    period never runs inside a round nor moves a round's due time (decisions 108, 122,
    352 and 712). A writer process of the runner's own, linked to it, takes the retained
    image out of it, makes the store's text and writes it by the same rule as every
    write, so that a slow write delays no round: while one is in progress the next waits,
    the newest replacing the one before, latest wins, so that a period shorter than a
    write is stretched to the write (decision 603, measured below). Since decision 455 the take-out and
    the text are the writer's, within the write limit from the hand-off, so that the
    runner's own work at a period is the hand-off, where it took the image out itself,
    0.9 s for 32,768 retained timers, and tripped a healthy plant at its first period
    (M7); and since decision 488 (RV-18) the hand-off is the retained values alone, picked
    out of the resource and copied into the writer, which makes the image of them, so that
    it follows what is retained, not the plant's size, where it copied the whole resource,
    every program's code and every instance's state: the least of nine runs, 1.5 ms for
    16,384 retained timers and 3.4 ms for 32,768, against 6.8 and 17.0 ms as the whole
    resource and 279 and 792 ms as the image taken out in the runner, and under 0.01 ms
    for a program of 65,536 rungs over `ton[65536]` that retains one bool, one instance or
    ten, against 37 and 73 ms as the whole resource (RV-18's measure). A period's image
    that waited for the writer is handed on once it answers, timed and named as the
    period's own (decision 352). A write made is the store's age in `status/1`'s
    `written_at`; one that fails leaves the store as it was and is reported,
    `{:retain, {:error, reason}}` and `failed`, the plant running on; since RV-4's review
    one the disk has not finished within the write limit of real time is reported
    `{:error, :timeout}` so, once, and left to finish, its answer taken when it comes
    (decision 401), since decision 391 named `unknown` meanwhile, neither failed nor
    written, its answer making it written or failed; a writer gone
    down is reported, `{:down, reason}`, and a new one writes the next (decision 275), one
    gone down while idle forgotten. Every
    write at an event waits first for the write in progress and drops the one pending,
    so that the event's is the last on disk: the trip's, the stop's, a shutdown's, a
    cold restart's and an edit step's while tripped (decision 705), a writer that has not answered by the write limit, in real time,
    killed, its write reported `:timeout`, and one already gone down taken
    as gone at once, `{:down, reason}` (decisions 275, 353 and 400). So a crash or a
    kill loses what changed since the last write made: at most a period and the write in
    progress while writes succeed and the writer keeps up, but everything since the last
    good write while they fail, a full disk's among them; while tripped, when no period
    runs, each step of an edit that changes the resource writes the store itself (decision
    705), where nothing took it until a restart.
  - *A fresh start* reads the store in the caller, after the forces file, warm unless
    `start: :cold`, since RV-5 raw and limited to the write limit of real time, as the
    forces file's read is, so that a FIFO or a stalled disk in its place refuses the start
    as a store that cannot be read (decision 415), and since RV-5's review so is the look
    at each file for a symbolic link before either is read, neither file looked at nor
    read in the caller itself: a store laid over the resource by decision 277's matching
    (`Logex.Runtime.start/2`), each value kept only where the configuration retains its
    path, of exactly its type, and it fits, the rest dropped and reported in `status/1`'s
    `retain`; since decision 603 (RV-34) the match, the store's text read back and its
    image laid over the configuration, made in a process of its own and limited to the
    write limit of real time too, as the read is, each its own limit, so that a store too
    large to match within it starts nothing, `{:error, {:retain, :timeout}}`, no device
    opened and the store as it was, where the caller waited on the match with no limit,
    a plant of the size below that matched in 9.9 s and ten times it in 171 s; a host
    whose store needs more gives `write_limit:` more, and a cold start's judge of the
    store (decision 417), the same match, past the limit takes the store as one to copy
    before it writes over it (decisions 660 to 663); and since decision 360 the store, as
    the start read it, copied before its first write over it, in the runner's own process
    once its files are claimed and before any device is opened, so that a mistaken deploy's
    drops can be taken back from the copy once the next write has made the store the new
    configuration's: since decision
    418 each copy is a name of its own, `<store>.dropped.<n>`, n one past the highest
    number standing beside the store, every file or directory named so counting, 1 where
    none does, and none is replaced, a copy staying until the host deletes it; an
    unnumbered `<store>.dropped` an earlier logex left is kept as it stands and counts for
    nothing (decision 450). The copy is written as every other write is, through the
    copies' one `.tmp`, `<store>.dropped.tmp`, limited the same, and renamed only where
    nothing stands at its name as it looks, raw, just before its rename, so that a file a
    host makes there while it is written, before that look, fails it, `:eexist`
    (decision 448); one made between the look and the rename, which goes through the VM's
    file server and on a stalled disk waits in its queue, is replaced (decision 449). A
    store's copies are its name read whole, so that `plant.dropped`'s are
    `plant.dropped.dropped.<n>`; and since decision 456 (RV-6) a start compares the store
    with the highest-numbered copy that stands before it copies, and where they hold the
    same bytes makes no new copy, `copy` naming that one, so that a start that fails
    after its copy and is started again, five times by a supervisor, leaves one copy where
    it left five, and so does a cold start (decision 417) and an owed copy made over one
    that landed late (decision 483): the comparison a raw read inside the copy's own
    process and its limit, of a regular file of the store's size alone, and a copy it
    cannot read, a directory or a FIFO a host put there among them, no match, the new
    copy made past it; the copy compared is the highest number's by the name logex gives
    it, `plant.dropped.<n>`, so that an entry spelled otherwise at that number,
    `plant.dropped.007`, counts for the number and is never compared, the copy made past
    it, and a host's own file at that name holding the same bytes is the copy `copy`
    names (RV-6's review, decision 487). A copy's
    failure is reported as a failed write's, `failed` in `status/1`, and the start goes
    on, the copy then owed (decision 416): since RV-5's review every write over the
    store, the period's, a trip's, a stop's, a shutdown's, a cold restart's and an edit
    step's while tripped, makes it
    first, under the next number then, and writes the store only once it is made, each
    while it cannot be made a write that fails, so that no write replaces the store
    before its copy is made; a start that drops
    nothing makes none, and `status/1`'s `retain` names the copy the start made, `copy`,
    `plant.retain.dropped.2`; a file that does not exist none, written at once; and one
    that cannot be read, that is no store, a line of no store's shape, an image
    `Logex.Runtime.start/2` refuses, a store of another configuration, which a renamed
    configuration's is, since decision 355 one of `logex retain 2` cut short, its last
    line no end line or its end line's count not its lines', or since decision 535 one of
    `logex retain 3` that names no program, and since decision 539 one that names its
    resource and no program type, the host's mistake, one
    `ArgumentError`, a line each, `<path>: line <n>: ...`, the runner not started and no
    device opened, a cut store's line and since decision 540 (RV-28) each refusal of the
    naming lines, decisions 531's, 535's and 539's, telling the way out, "start it with
    start: :cold to start over it, which copies it first to the next `.dropped.<n>`
    beside it and then writes a new store over it", and since decision 545 (RV-29) a
    store of another configuration's, where it ended "start it with start: :cold to start
    over it"; the way out told once a refusal, at the end of the first line that tells it,
    the lines after it ending at what they say is missing (decision 573), so that a naming
    refusal beside a renamed configuration's ends without it; and a refusal for what a
    hand can mend, a junk line, a digest mistyped or a miscount, telling none. Since
    decision 517 (c) (RV-21) a warm fresh start lays the program the
    store names as its writer beside the one it was given, and where they differ, the
    configuration's own lines or a program type's text as it prints, a type only the store
    has or only the start, warns of it in `status/1`'s `retain`, `warning`, one message
    naming the store as the host spelled it, each that differs and both causes, a deploy
    of changed files, or an edit tested or assembled online, which lives in the runner and
    its store and not in the files, that never reached the files the start was given
    (decision 527), and since decision 528 tells it to the subscribers, `{:retain,
    {:warning, message}}`: since none can exist before `start_link/1` returns (decision
    324), each subscription that takes `:retain`, by default or by name, is sent it as it
    subscribes, before `subscribe/2` answers, for as long as the warning stands, the
    runner's life, and once while the subscription takes `:retain`, subscribing again with
    `:retain` among the kinds sending nothing more, one that adds it hearing it, one that
    took it away by subscribing to other kinds among them, and one made after an
    unsubscribe a new one;
    a round, a trip, a restart, an edit's step, the store's next write and a stop send it
    to no one (decision 533); it
    changes nothing else, the image laid over the configuration by name and type as
    decision 277 has it, and a store written before RV-21, which names no program, warns
    of nothing and is read as before. A cold start, which lays nothing over, warns of
    nothing. `start: :cold` starts from none of it, a broken one among them, and
    writes a new store at once; since decision 417 it reads the store first, as a warm
    start does, and one that stands and that a warm start would refuse, cut short or
    refused by any line of it or its image, it copies first, under the next of its
    numbered copies, `status/1` naming the copy, and writes the new store only once the
    copy is made, so that the readable part of a store the refusal's remedy starts over is
    kept; a copy that cannot be made is judged as decision 291 judges a cold start whose
    first write fails, the runner not started, `{:error, {:retain, reason}}`, the store as
    it was, and so is a store that stands but cannot be read, a FIFO's read past the write
    limit or a directory in its place, which no copy can be made of (decision 453). A store
    that reads whole needs no copy and gets none. A cold `restart/2` reads no store,
    starting from the resource the runner holds, and copies none (decision 454): the store
    is its own last write, a hand edit made while the runner runs being lost anyway
    (decision 284).
  - A runner with no `retain:` keeps nothing across a crash; a warm `restart/2` still
    keeps retained values in memory, and `status/1`'s `retain` is nil. `start:` without
    `retain:` is the host's mistake (decision 323), as are `retain:` naming the forces
    file, after `Path.expand/1`, or the `.tmp` either is written through (decision 325),
    since decision 360 `forces:` naming the store's copy or the `.tmp` the copy is written
    through, since decision 418 any of its numbered copies' names, `<store>.dropped.<n>`,
    whatever the number's digits, the copies' `.tmp` and `<store>.dropped`, which is
    written through it, and a clock with no `wall_ms/1` (decision 322). The first round's
    `{:retain, ...}` news, the store's age and its drops, reaches no subscriber, since
    none can exist before `start_link/1` returns: `status/1`'s `retain` carries both
    (decision 324); its warning that the store was written by another program is sent to
    each subscription as it takes `:retain` (decision 528, above).

  **Forcing** (M4-5; decisions 117 and 127). `force(runner, point, value)` makes the
  runner read an input point, by its name, at `value`, whatever its device says: every
  force is merged over the devices' changes into each round's inputs, after the input
  latch (§5), from the next round until `unforce/2` or `unforce_all/1`, across a restart
  and, kept in the forces file, across a crash and a fresh start. The runner keeps each
  input point's last value from its device, the input image's until a device gives one,
  and `unforce/2` puts it back, the next round reading it. A force or an unforce that
  changes what an event task's trigger reads is a change of it, and makes its round at
  once, before the call returns (decisions 120 and 138), each trigger it changes, as
  `unforce_all/1` may change several, its own round, in device-name and then address
  order, as a device's changes are; one that changes nothing makes none, and a device's
  change of a forced trigger makes none. Since M5-13 an element of a located array is an
  input point of its own, forced, unforced and written in the forces file by its name,
  `temps[3] 37.5` (decision 156), and since decision 384 by its subscripts' values however
  a host or the file writes them, `temps[03]` and `temps[16#3]` naming `temps[3]`, under
  which it is kept, written and shown in `status/1`; and since decision 241 an array of input points named
  whole is forced to a list of its shape, each element then forced, every misfit told, ten
  and then a count, and unforced whole, each element reading its device's last value
  again; a forces file's line for it is its name and one value an element in the
  elements' order, `temps 20.0 21.5 …`, read as each element forced, the file written
  back element by element.
  `status/1` lists every force. The forces file is the host's to name, `forces:`,
  and each force and unforce writes the whole set to it before it returns:
  one force a line, `name value`, in name order, the empty file for none, written to
  `<path>.tmp` beside it, flushed to the disk and renamed over it, so that a crash at any
  moment leaves the old set or the new. Since decision 437 the rounds run on while the
  write is out, in a process of its own, and the force takes effect at the first round
  after the write lands, its caller answered then, a trigger it changes making its round
  first, so that the logic keeps the plant under control on a slow disk and no force is
  in effect before the file holds it (decision 117): meanwhile every round reads the
  forces as they were and `status/1` lists those in `forces`, the force not among them
  until its write lands, and since decision 466 names the set the write that is out
  holds, `forcing`, the runner's set as it will be once that write lands, nil where none
  is out, so that an HMI shows the force on its way. A force, an unforce or an
  unforce_all asked while a write is out, or while one asked so still waits, is served as
  it is asked, as every host's request is, so that since decision 473 a host's mistake in
  it is raised in its caller at once, whatever write is out, where it waited its turn
  behind the write; and its change waits behind the write, in the order asked, and since
  decision 465 every change that waited is joined into the next write, applied in the
  order asked, each on the set the one before it left, the last asked the last applied,
  one that waited for the share's slot among them, each caller answered when that write
  lands, or as it fails or is cut, the same answer to each, so that no two writes are out
  at once and ten asked together, by ten callers, on a disk that takes 3 s a write take
  two writes, where each was written in a write of its own and ten took 30 s; a force
  answers once its write lands, so one caller that forces ten points one after another
  waits for each and makes ten writes, as before (RV-18's review). A trigger forced and
  then unforced in one joined write makes no round: the write takes the set the last
  change leaves, which reads the trigger as it read, as the forces in effect change only
  as a write lands (decision 117), where asked one after another the force's write made
  the trigger's round and the unforce's another (decision 501, RV-18's review). A trip and
  an edit's step made meanwhile
  leave the write as it is, and the set the write holds, built on the forces the runner
  held as it was begun, becomes the runner's set as it lands, or not, as its answer says
  (decision 437). Since decision 468 a restart asked meanwhile, warm or cold, waits for
  the write, to its own limit, before it reads the file, so that it reads what the write
  leaves and the HMI never shows a force the write then takes away, where it read the
  file as it stood and the write landed after it; the requests behind the write are
  joined into the next once the restart is answered, and a write cut at its limit leaves
  what decisions 391 and 475 say, the restart reading the file as it then stands, and
  since decision 502 (RV-19) the set the cut write held still named unknown,
  `forces_unknown`, the write able to land after the read, until a later write of the
  file ends, where the restart's read named it no more. Since decision 500 (RV-19) the
  wait is off the runner's path: the restart is kept until the write has ended, landed,
  failed or cut, and the runner answers `status/1` and every other request meanwhile, the
  line shown tripped and the force on its way in `forcing`, the restart then made and its
  caller answered, where the runner waited inside the restart and answered nothing for up
  to the write's limit, an HMI's status frozen (decision 510). A force or an unforce
  asked during the wait joins the next write (decision 465), written after the restart,
  which reads the file the write it waited for left (decision 509); a second restart
  asked meanwhile is taken once the first is made, as when the wait was the runner's own,
  and so finds the runner running, refused (decision 133), or still tripped where the
  first was refused, and made, and since RV-19's review one the first's own first round
  trips before it is taken is refused by that trip, a restart asked before it, as
  decision 354 refuses any (`restart/2`; decision 508). A stop meanwhile answers the
  restart as one to a runner that is not running, as it answers every request behind the
  write (decision 467). An edit's step meanwhile is served at once, the restart made on
  the resource it leaves, as it would be had the operator pressed Restart a moment later;
  and a trip's notice meanwhile changes nothing, the runner tripped already (decision
  518). A stop
  waits for it to its own limit, after its zeros and its closes, and answers its callers
  as it ends, a force waiting behind it answered as to a runner that is not running
  (decision 467); one it cuts at that limit may still land once the disk answers, as any
  cut write may (below), and since decision 475 the stop gives the file up only once it
  has (above, "Its files"), so that no runner of the VM starts on the file meanwhile and
  takes, at a later restart, a force its operator was told had failed. A write
  that fails changes nothing and gives
  `{:error, {:forces, reason}}`, and since decision 353 one the disk has not finished
  within the write limit of real time, since decision 400 `write_limit:`, is killed and
  gives `{:error, {:forces, :timeout}}`, the force not taken and the runner answering on: a
  call the disk makes after the kill can still bring the file to the new set, the old or
  the new, which a restart, reading the file as every start does, then takes, and
  `status/1` lists; since decision 391 `status/1` names meanwhile the set the write
  held, `forces_unknown`, until a later write of the file lands or fails, and since
  decision 502 (RV-19) a restart's read of the file leaves it so, the cut write able to
  land after the read, where the read made it known, and since decision 440 the key
  always there; since decision 600 (RV-34) a second cut write's set leaves the first's
  named, `forces_unknown` a list of every set a cut write held, newest first and each
  once, `[]` where no such write stands, the file holding one of them or the runner's
  `forces`, where it was the newest set alone, or nil (decision 600).
  Every start reads it, `start_link/1` in
  the caller, after the configuration and the bindings, and `restart/2` before it
  releases anything,
  each raw, off the VM's file server, and limited to the write limit of real time
  (decisions 353 and 400), so that a runner killed while an input is forced, and started
  again from the same file, comes back with it forced and listed: a file that does not
  exist is no force; since decision 390 one that cannot be read, a read the disk has not
  finished within the write limit, a FIFO's among them, or one the file system refuses,
  a directory or a file the runner may not read in its place, starts a fresh start with
  no force and keeps at a restart the forces the runner holds, the start or the restart
  going on, the line coming back, and `status/1` names the file, `forces_unread: {path,
  reason}`, the path as the host spelled it and `reason` `:timeout` or the file system's
  own, until a force's or an unforce's write of the file lands, since decision 445 no
  restart reading it meanwhile, and since decision 440 the key always there, nil while the
  file reads; since decision 445, while `forces_unread` stands, a restart keeps the forces
  the runner holds and takes none from the file, which stays named, and the next write of
  the file, a force's or an unforce's, writes the runner's set over it, so that a fresh
  start that could not read the file, which started with no force, never takes at a later
  restart the forces the file held, ones no one forced since and `status/1` did not show,
  where RV-11's review found a restart that read the file once it read again took them;
  and since decision 472 an orderly stop, `stop/2` or a parent's shutdown, made while it
  stands writes the runner's own set over the file before it ends, within the write
  limit, so that the next fresh start, which reads the file, brings back nothing the HMI
  was not showing either, a stop whose write fails or is cut answering so, `{:error,
  {:forces, reason}}` (`stop/2`), since decision 493 (RV-19) beside the store's where
  both fail, `{:error, [forces: reason, retain: reason]}`, and every orderly end, a
  shutdown that answers no caller among them, publishing that failure to the subscribers,
  `{:forces, {:error, reason}}`, as it publishes the store's (decision 507: a kind of its
  own, by default, a stop's published as well as answered), and a crash writing nothing; a
  line that is no force, a point forced twice, and a force the configuration
  cannot take, on a point it does not have as an input point or of a value that does not
  fit, are the host's mistake, every one named in one `ArgumentError`, a line each,
  `<path>: line <n>: ...`, since decision 600 (RV-34) each problem of a line its own line,
  a point forced on an earlier line told so and then its value that does not fit or its
  name that names no input point, where the line forced already was told alone
  (decisions 658 and 659), the runner not started, or at a restart left tripped: the file
  is read exactly as the runner writes it, a last line with no line end read, and since
  decision 410 a line ended by LF, CRLF or a lone CR read alike, the runner writing LF, so
  that `hz 1.5` saved with CRLF line ends forces 1.5, where its carriage return was no
  force (M5-11's review), and an unforce of a point not forced is accepted, writing the
  set again (decision 140), but for a point's value, which since decision 218 for a real
  point and decision 226 for every other is any number the lexer reads as one literal and
  the
  point's type holds, `fan_hz 37.50`, `3.75e1` or `37`, `eye_1 01` or `level 16#ff`, held
  at the type's nearest value as `force/3` holds one, the next force or unforce writing
  the whole file again in the runner's spelling, `fan_hz 37.5` and `level 255`. A point a restart's file no longer forces reads its device's last value
  again. With no runner, the host clears every force by deleting the file. A runner
  started without `forces:` takes no force, an
  output point or a name that is no input point's is forced by no one, and a value that
  does not fit its point is refused, each the host's mistake. Output forcing waits for
  §5's forcing in `cycle/3`.

  **Edits** (M4-5, §4.11). Each step of a `Logex.Configuration.Edit` is a call to the
  runner, served between two rounds as any request is, and the runner holds the edit, one
  at a time: `accept/2` gives `{:ok, forecast}` or `{:error, diagnostics}`, a second
  accept superseding the first (decision 66), a refused one leaving the edit held as it
  was; `test/1`, `untest/1`, `assemble/1` and `cancel/1` each give `{:ok, report}`, the
  report the same step gives taken over the resource directly at the same time, and its
  next round runs the resource the step returns. Accept's work, which grows with the
  programs, is done in the caller's process, against the resource the runner hands it
  (decision 119), and done again where another step was taken meanwhile (decision 141).
  After each step the rounds read the configuration the resource runs: each task's
  watchdog (decision 129), and whether it has untimed programs, an instance an edit adds
  with no task rounding back to back and one it sets aside no more, and a step that
  leaves none followed by every request that waited for the share's slot, in order, as
  each is served from then on, at once while no periodic round is due (decision 396); and the next round is planned again from the
  last, so that a task whose interval changed is next due where decision 40 moves it,
  its `now` the step's time on the runner's clock, given to the switch as the time since
  the last round, 0 while tripped, so that with no untimed program a cut served long
  after the last round misses no period and adds no round (decision 139). Each step
  sends `{:edit, step, report}`, accept's its forecast, and `status/1` gives the stage. A step may be taken while tripped, so that a program can be fixed and
  then restarted, and a restart keeps the stage (decision 65). Since decision 705 a step
  taken while tripped that changes the resource writes the store, where one is named
  ("Its store", above). A step with no edit held,
  and one its stage refuses, are the host's mistakes, the latter in
  `Logex.Configuration.Edit`'s words, and so is each of accept's, raised in the caller.

  **Its trips** (M4-4; decisions 110, 111, 113 to 115, 125, 126, 128 and 133 to 137). A
  trip has one path, whatever caused it: scheduling stops, its wake cancelled; every
  output is written 0 once through each device that answers, in device-name order, which
  latches and writes nothing more, a round's write and a poll's write again among it,
  until a restart; `{:trip, reason}` goes to the subscribers and `status/1` gives
  `:tripped` and the reason; the host's requests that waited are answered, and every one
  after is served at once; a device's change is merged into the next round's inputs and
  makes no round; and the resource is kept as the last round computed it, for `get/2`,
  outputs the plant never received among them where the round tripped before its write. A
  runner tripped already keeps its first reason; the devices' notices that waited for it,
  a latch or a fault of their own, are taken together, in the order of the time each was
  raised, ties in device-name order, so that two devices that latch in one millisecond
  trip it for the same reason on every run, and each is acted on before the trip, so that
  a restart asked after it finds every device heard as late as they say. A notice
  carries the count of restarts its device had been released for, and one raised before
  the last restart's release, come in behind that restart, trips nothing. A restart is
  judged as it arrives (decision 354): one asked while the runner runs is refused,
  whatever comes before it is served, a trip that answers it among it, so that a trip
  stands until a restart asked after it. The reasons:
  - `{:watchdog, {:task, task, took_ms, limit_ms}}`: a timed task's run, from the start of
    its first instance's scan to the end of its last, longer than its task's watchdog,
    checked after its step and before the round's write (decision 110);
  - `{:watchdog, {:round, task, took_ms, limit_ms, steps}}`: a round of the continuous
    task, from the inputs taken to the end of its last program's scan, the timed tasks'
    runs in it included, longer than the continuous task's watchdog, `task` its name or
    `:none`, 500 ms, where none is declared, and `steps` each step the round ran, in
    order, `{task, ms}` (decisions 111 and 126);
  - `{:watchdog, {:idle, ms, work}}`: the runner's own work longer than the idle
    watchdog, the trip made once it is done (decision 128): a host's request served whole,
    from its start to its end, named by the function the host called, `:get`, `:get!`,
    `:status`, `:subscribe`, `:unsubscribe`, `:force`, `:unforce`, `:unforce_all` or
    `:accept`, an edit's step `{:edit, step}`, `{:edit, :test}` among them, and since RV-6
    the period's hand-off of the resource to its writer, `:period`, where it was
    `{:watchdog, {:idle, ms}}` and named nothing (decision 352; the names decision 482's); a
    force's write of the forces file none of it, made off the runner's path since
    decision 437, nor the store's take-out and text, its writer's since decision 455;
  - `{:watchdog, {:device, device, ms}}`: a device that heard nothing from the runner by
    the deadline its last refresh carried, `ms` from that refresh to it, the heartbeat it
    was given (decision 137), which writes every output 0 once and latches by itself and
    tells the runner, which trips when it next runs, before any round (decision 125).
    Every device is refreshed before each step with that step's deadline, its task's
    watchdog and a poll period from its start, and before the runner's own work, a write
    or a wait with the idle watchdog's and a poll period, so a runner that is well never
    misses one, and one stuck in the conveyor's 50 ms step leaves every device that
    answers at 0 within 50 ms and a poll period;
  - `{:watchdog, {:late, ms}}`: since decision 490 (RV-19), the runner's own lateness: a
    look for a device not heard that comes more than decision 484's cap, four times the
    idle watchdog and a poll period, after the runner's last look or the end of its last
    round, the runner itself late, and finds every device unheard past the cap, none
    heard within it, so that what was not heard the machine ran no more than the runner,
    `ms` the time since that look (decision 503: the gap the rule weighs against the cap,
    not the wake's own lateness, which `status/1`'s `latest_wake` shows, up to a poll
    period less); every output 0 through each device that answers, no device killed by
    the naming, a hung one killed by the trip's 0 it does not take, as any device that
    does not answer it, so that the operator goes to the computer and not to a healthy
    card, where it named the first device in name order, `{:io, device, :timeout}`, and
    killed it (decision 484, below). Where such a look finds a device heard within the
    cap, its polls run while the runner's were not, it names the device unheard past its
    limit, `{:io, device, :timeout}`, as at any other look (RV-19's review: a hung card
    beside healthy ones is named however late the look); and a look that finds no device
    unheard past its limit trips nothing, however late, so that one wake 201 ms late at
    idle 50 and a poll of 10, every card heard at the poll before it, trips nothing. The
    runner's own work past the idle watchdog, a host's request, an edit's step or the
    period's hand-off, which may make the look late, has tripped `{:watchdog, {:idle, ms,
    work}}` already, once that work was done (decision 482), and keeps that name, though
    it is no look, the gap counting across it; and a round's step, timed by its task's
    watchdog, is no lateness: the gap counts from the round's end (decision 504), so a
    device a long step left unheard past the cap is named (decision 486, below);
  - `{:io, device, cause}`: an I/O fault (decision 114). Every callback is called guarded
    in its device's process: an `{:error, reason, state}` it gives is `{:error, reason}`,
    a raise `{:raised, message}`, a throw `{:thrown, term}`, an exit `{:exited, term}`,
    and a result of no shape `Logex.IO` gives `{:raised, message}`, a message that says
    so; a read's or a report's value that does not fit its point is `{:bad_value, at,
    value}` and an address that is no input point's `{:unknown_address, at}`, `at` the
    address as the configuration writes it since decision 399, `"panel.i.7"`, a text,
    where an adapter gives a list of whole numbers, and as the adapter gave it otherwise,
    `:pump` or `[-1]`, which no configuration writes (decision 443); a device that does
    not answer a round's write within its own deadline, the
    idle watchdog and a poll period from the start of its own write (decision 348), in
    real time, is `:timeout`, and is killed, its outputs left to what it does on losing
    its master, and named, every device written before it having answered in time and
    each taking the trip's 0, as every device after it, not written, does; one that
    answers a round's write after its own deadline on the runner's clock is `:timeout`
    too, and is written its 0 by the trip, as every device that answers is; so is one
    hung inside its own read or report,
    which has not told the runner it is back from its adapter, after a read or a report,
    at a poll while it waits on the runner or by answering a round's write in time, within
    the idle watchdog and a poll period, seen as each round begins and at each wait's
    refresh, at the cost of a message to the runner a device a poll period (decision
    134), and since decision 461 (RV-6) judged by a runner on time: one that wakes late,
    its wake past its time by more than the idle watchdog, as a machine that did not run
    it, and so may not have run its devices either, sees it, judges no device for a poll
    period, each device's turn, its next poll, and takes a device's word that it is back,
    from then on, as heard no earlier than that wake, so that only a device still silent
    after its turn trips the line, a hung one at the first look once the runner is on
    time, and a device the machine starved beside the runner does not. The lateness is
    seen at the look itself, against the runner's wake still to come, whatever brought it
    there, a wake or a device's change, a force or an edit's round taken before its
    overdue wake (decision 485); a wake late by the idle watchdog or less judges at once.
    Each late look gives a turn of its own, and a wake that the runner's own long work
    made late, an edit's step or a host's request of nearly the idle watchdog, gives one
    too; and since decision 486 (RV-18) so does a round's step that runs past the idle
    watchdog, from the step's end (decision 492: from its end, not the next round's look),
    so that a healthy panel the host starved beside a long step is not judged at the next
    round's look. A turn spares only a device starved for less than a cap: since decision
    484 (RV-18) a device unheard for four times the idle watchdog and a poll period
    (decision 491: four idle watchdogs and one poll period, not four of both), counted from
    when it was last heard, trips the line whatever the runner's lateness, as a Logix
    connection times out once it hears nothing for its timeout, at least 100 ms and
    growing with the RPI (decision 134), where while every wake was
    late by more than the idle watchdog no device was judged and a hung input card tripped
    only at the first look on time; the trip by the cap reads as any silent device's,
    `{:io, device, :timeout}`, the device killed and named in `status/1`'s `unzeroed`
    (decision 489), at a look that comes within the cap of the runner's last, and since
    decision 490 (RV-19) one that comes more than the cap after it and finds every device
    unheard past the cap names the runner's lateness, `{:watchdog, {:late, ms}}` (above),
    so that a host late once by 211 ms at idle 50 and a poll of 10, every card healthy,
    trips the lateness where it tripped the first device in name order, a hung card
    beside healthy ones heard within the cap is named however late the look, and a hung
    card on a host late by 100 ms at every wake still trips naming it, at 220 ms unheard.
    A device's process that goes down, which the
    runner traps, is `{:down, reason}`. A device whose own read, report or write again
    fails tells the runner and
    latches, its 0 written where its adapter still takes it (decision 135); a round's
    write that fails trips at once, the devices after it not written;
  - `{:fault, task, instance, fault}`: since M5-9 (decisions 153 and 160), a major fault,
    a `%Logex.Fault{severity: :major}`, a bit whose number a tag holds outside its word's
    bits, `kind: :bit_out_of_range`, with its instance, file, line and the number read,
    or since M5-12 an element whose subscript a tag holds outside its dimension, `kind:
    :index_out_of_range`, with the subscripts read, a tuple, `{8}` (decision 233):
    the round's first, at the end of the step whose run met it, one task's run or the
    untimed programs', that run having scanned every instance it holds, and before the
    round's write; no later step of the round runs, so `get/2` reads each later task's
    instances as the round before left them. The fault's own event, `{:fault, ...}`, is
    published with the round's, then the trip. A minor fault, a zero divisor or a negative
    root (decision 164), trips nothing;
  - `{:clock, {:now_ms, answer}}` or `{:clock, {:wall_ms, answer}}`: since decision 394, the
    clock gave the runner, or a device, no time it can hold, once the runner runs, a round
    that read it so stopped there, since decision 441, nothing written after the reading
    (below);
  - `{:internal, message}`: an exception out of the core, which the host contract says
    cannot happen; tripping rather than crashing keeps the state for diagnosis. No host
    can cause it: a test reaches it through one hidden option of `start_link/1`, which
    stands a module of the test's in for `Logex.Runtime`'s steps.

  `restart(runner, :cold | :warm)`, `:warm` keeping what each program retains, since M6-2
  (`Logex.Runtime.restart/2`, decision 271), in memory, and `:cold`, since M6-5, writing
  the store first, where one is named, of the resource as it restarts it, before it
  releases or reads any device (decision 291), a write that fails leaving it tripped as it
  was, `{:error, {:retain, reason}}`; releases
  every latch, in device-name order, a device that does not answer within the idle
  watchdog and a poll period killed, as one that hung while the runner was tripped; reads
  every device once, in device-name order, as a start does (decision 142), opening again
  each device that went down, those among them, each read or opened within its own
  `open:` since decision 439, and checking each value read as a start's first reads are;
  `{:error, {:io_init, device, reason}}` for the first that cannot be
  opened or whose read fails, an error, a raise, a throw, an exit, a value that does not
  fit, an address that is no input point's, no answer in time (the device killed, and
  opened again at the next restart) or a process gone down, the runner left tripped with
  its first reason and every device that answers latched again, written 0 once more, as
  a restart that trips again is (decision 136), so that nothing switches on from a card
  still at fault; restarts the resource (`Logex.Runtime.restart/2`), which keeps its
  input image and puts every other global back to its initial value; sends `{:restart,
  mode}`; and runs the first round at once, on what the devices read, before it returns,
  the clock not counting the time it was stopped. A runner that crashes, is killed or loses its clock is gone (decision 115):
  each device traps its exit and writes every output 0 once, where it had not, and closes,
  and since RV-4 one hung inside its adapter, which cannot take the exit, is killed by a
  process of its own within the idle watchdog and a poll period of real time of its
  runner's death, its outputs left to what it does on losing its master and what it held
  free for the next start (c7-premortem-plant-3); its child spec is `restart: :temporary`,
  so nothing starts it again, and the host starts a new one. A clock that goes down, or
  whose callback raises or exits, stops it as a shutdown, `{:shutdown, {:clock, reason}}`,
  its devices zeroed and closed as at a stop. A clock that answers no time is the host's
  mistake where the start reads it (c2-runner-persist-6, c3-io-contract-9): a `now_ms/1`
  that gives no whole number of milliseconds, or since decision 394 one out of the range
  the runner holds a time in, a signed 64-bit integer, and a `wall_ms/1` whose answer no
  store's header holds, no whole number of milliseconds since the epoch from year 0 to
  year 9999. Once the runner runs, since decision 394 such an answer trips it, naming the
  clock, `{:clock, {:now_ms, answer}}` or `{:clock, {:wall_ms, answer}}`, every output 0,
  where a bad `now_ms/1` stopped it as a shutdown: since decision 441 a round whose
  reading of the runner's clock is found so, its start's, which gives the timers their
  `now`, a step's, a write's, its end's or, with no untimed program, the period's wall
  clock at its end, stops there, nothing written after the reading, published as far as
  it ran, its steps' runs kept in the resource, and trips at once, where the round ran on
  as if no time had passed and wrote its outputs first: a reading found wrong before the
  round's writes, as it begins, as a step is timed or as the writes are prepared, leaves
  every output unwritten, so that the trip's 0 is the first the devices are given after
  it; one found wrong at a device's write, before it or after it, leaves the devices
  written before it, and that device where its write came first, with the round's
  outputs, and the rest unwritten; and one found wrong at the round's end, or at the
  period's wall clock, comes once every device has the round's outputs, the trip's 0
  following (what such a round keeps, decision 469, and where its rule reaches,
  decision 470, each as built). Since decision 474 a round cut once its writes have begun,
  at a device's write, at its end or by a device's write that fails (decision 497, the
  failing write's), publishes its own event, `{:round, now, outputs}`, with the output
  points of every device its writes reached, in device-name order up to the cut, each
  written or holding them already, where it published none though the devices took its
  outputs, so that a log or an HMI that follows the rounds matches the plant; one cut
  before any device was reached publishes none, and the period's reading comes after the
  round's own event, published as ever; out of a round the runner's own read of `now_ms/1`
  tells it so, the work in hand finished with the last time it refreshed its devices at,
  and it trips as it next takes a message; a device's read of it takes the device down,
  every output 0 as it closes, and the runner trips naming the clock, however it finds the
  device gone, by its exit, by a round's write to it (RV-11's review) or, since decision
  441, as a round comes to its writes with the device's exit waiting, the round then
  writing no device, one that goes down while the round writes found so by its write and
  the devices after it not written; and a period's write whose `wall_ms/1` gives no time
  fails, reported as any failed write, and trips it so, a trip's, a stop's or a cold
  restart's write failing so as before. A restart while the clock still answers so is
  refused, `{:error, {:clock, cause}}`, the runner left tripped, the wall clock asked
  where a store is named, and once it is mended a restart brings the line back (decision
  441: the range and the restart's look at both clocks as built).

  **Its own work, and the plant it carries** (decision 352). Between rounds the runner
  serves its own work, a host's request, an edit's step, the period's hand-off to its
  writer, while every device waits on the idle watchdog and a poll period from the
  refresh before it; a round's scan is bounded by its task's watchdog, every device
  refreshed with that step's deadline. Since RV-6 the runner's own long work is cheaper:
  a scan of every element of a large array of instances allocates words linear in its
  elements (`Logex.Runtime`'s "A large array"), where each element's write copied the
  whole array, its time some 1.6 times that of as many scalar instances at 65,536 in a
  fresh process, and more in one that holds the state as the runner does (RV-6's
  review: `ton[n]` 8, 37 and 218 ms at 4,096, 16,384 and 65,536 against 7, 29 and 133
  ms scalar, and 6, 66 and 401 ms held); an edit's switch reads each element it moves
  once, and the period's take-out and every write's text are the writer's (decision
  455). Measured on the real clock with the defaults, `idle: 500`, `poll: 10` and
  `write_limit: 5000`, a 100 ms task, on a four-core machine that another workload kept
  busy, a load average of 9: an array of timers run element by element, `ton[n]` and a
  rung each, scans in 67 ms at 16,384, 166 ms at 32,768 and 367 ms at 65,536, a
  declaration's most (decision 403), within the 500 ms a task's watchdog is where none is
  set, the 100 ms task missing periods past some 30,000; not every kind fits a
  declaration's most, so the bound is some 32,768 elements a plant (RV-6's review, on a
  quiet machine): an array of counters, `ctu[n]`, in 218 ms at 32,768 and 487 ms at
  65,536, which tripped `{:watchdog, {:task, "t", 542, 500}}` in the review, and timers
  in two dimensions, `ton[128,256]`, in 255 ms at 32,768, `ton[128,512]` tripping at
  504 ms; a user block's instances, each called, in 119 ms at 10,922, 187 ms at 21,844
  and 348 ms at 32,768; an array of timers retained, with its period of 1000 ms, written
  every period at 32,768, the period's hand-off a copy of its retained values (above), and
  at 65,536 past the write limit, the store `unknown` and reported each period, its
  start's write 5.0 s; since decision 603 (RV-34), measured on that machine at a load
  average of 12 to 20, a store of 32,768 retained timers, 3.6 MB, is read back in 0.9 to
  1.5 s and matched in 7.7 to 9.4 s, a warm fresh start of it 7.2 s given the time, past
  the 5000 ms of the default `write_limit:`, which it then answers `{:error, {:retain,
  :timeout}}`, and one of 327,680, ten times it, 36 MB, is so answered in 5.6 s, where
  it was matched in the caller in 171 s, the read and the match each limited to
  `write_limit:` of its own, so that a warm start waits for its store up to twice the
  limit before it answers, its read of the forces file before them limited too (RV-34's
  second host lane's review); a period shorter than a write is stretched to
  the write, the next write begun only once the one in progress ends (latest wins,
  above), so that the 32,768 timers' store given a 1000 ms period was replaced every
  3.5 to 4.4 s; and an edit's test step over an array of timers in 150 ms at
  32,768 and 355 ms at 65,536, 384 to 412 ms on a quiet machine and once 536 ms, past the
  idle watchdog, under the review's load, and over a user block's instances, which moves
  each member, in 255 ms at 10,922 and 576 ms at 21,844, past the idle watchdog some
  20,000 on. A plant past the bound still trips, its outputs at 0, named by the work
  it was met in, `{:watchdog, {:idle, 644, {:edit, :test}}}` for an edit's test over
  32,768 instances of a block; a plant that needs more gives `idle:`, a task's
  `watchdog` or `write_limit:` more. Each figure is the machine's, and a soak on the
  target machine gives its own (`status/1`'s `runs`, `latest_wake` and `refresh_gap`).

  **What logex is not.** logex is not a safety controller, and must not implement a
  safety function: an emergency stop, a guard interlock, a light curtain, two-hand
  control, burner or pressure protection belong in hardwired circuits or a safety-rated
  controller designed and validated to the functional-safety standards that apply,
  against which logex makes no claim. An e-stop a program reads is a signal it records;
  the e-stop that cuts the power must be wired to work with logex stopped, crashed or never
  started. logex is not hard real-time, its watchdogs being a backstop, not a guarantee,
  and it is not certified for any industrial use.
  """

  use GenServer, restart: :temporary

  import Logex.Runner.Trip, only: [notice?: 5]

  alias Logex.{Configuration, Runtime}
  alias Logex.Configuration.Edit

  alias Logex.Runner.{
    Device,
    Devices,
    Forces,
    Options,
    Paths,
    Requests,
    Rounds,
    Schedule,
    Start,
    Stop,
    Store,
    Trip,
    Writer
  }

  # The events a subscriber may name, and those it gets unless it names them (§4.11).
  @kinds [:overlap, :fault, :trip, :restart, :edit, :retain, :forces, :ran, :round]
  @default_kinds [:overlap, :fault, :trip, :restart, :edit, :retain, :forces]

  # Decision 515 (c), RV-24: the host contract's types.

  @typedoc "A runner: its pid, or the name `start_link/1` registered it under (`name:`)."
  @type runner :: GenServer.server()

  @typedoc "A kind of event `subscribe/2` names."
  @type kind :: :overlap | :fault | :trip | :restart | :edit | :retain | :forces | :ran | :round

  @typedoc """
  What a subscriber is sent, as `{Logex.Runner, runner, event}` (`subscribe/2`): the
  resource's events, a trip, a restart, an edit's step, a store's or the forces file's
  failed write, a store's warning, and a round's outputs.
  """
  @type event ::
          Runtime.event()
          | {:trip, reason :: term}
          | {:restart, Runtime.mode()}
          | {:edit, :accept | :test | :untest | :assemble | :cancel, Edit.report()}
          | {:retain, {:error, reason :: term} | {:warning, message :: String.t()}}
          | {:forces, {:error, reason :: term}}
          | {:round, now :: non_neg_integer, outputs :: Runtime.values()}

  @typedoc "The runner's store, as `status/1` gives it, nil for a runner given no `retain:`."
  @type store :: %{
          path: String.t(),
          written_at: DateTime.t() | nil,
          failed: term,
          dropped: Runtime.dropped(),
          copy: String.t() | nil,
          unknown: String.t() | nil,
          warning: String.t() | nil,
          unchecked: boolean
        }

  @typedoc """
  Why a stop's writes failed (`stop/2`): the store's, the forces file's, or both, in the
  order they were written.
  """
  @type stop_error ::
          {:retain, reason :: term}
          | {:forces, reason :: term}
          | [forces: term, retain: term]

  @typedoc "The runner's status (`status/1`)."
  @type status :: %{
          status: :running | :tripped,
          now: non_neg_integer,
          rounds: non_neg_integer,
          trip: term,
          overlaps: %{optional(String.t()) => non_neg_integer},
          forces: %{optional(String.t()) => Runtime.value()},
          forces_unread: {String.t(), reason :: term} | nil,
          forces_unknown: [%{optional(String.t()) => Runtime.value()}],
          forcing: %{optional(String.t()) => Runtime.value()} | nil,
          edit: Edit.stage() | nil,
          runs: %{optional(String.t() | :none) => {non_neg_integer, pos_integer}},
          latest_wake: non_neg_integer,
          refresh_gap: non_neg_integer,
          unzeroed: [String.t()],
          retain: store | nil
        }

  @doc """
  Starts a runner linked to the caller, every option checked first in the caller (see the
  moduledoc), opens every device in device-name order, reads each once and runs the first
  round at once: `{:ok, pid}`, or `{:error, {:io_init, device, reason}}` for a device that
  cannot be opened, which is the plant's state, not a host mistake, every device opened
  before it closed again and the runner gone: `reason` init/3's own, or the cause of an
  init/3 or a first read that raised, threw, exited, gave no result `Logex.IO` gives or a
  value that does not fit, or `:timeout` for one that did not answer within its own
  opening limit, `open:` (decision 398), where every device call was limited to the idle
  watchdog and a poll period, as an I/O fault's (M4-4); `{:error, {:retain, reason}}` for
  a fresh start's write of its store that failed, `:timeout` among it, past the write
  limit (decisions 353 and 400);
  `{:error, {:already_started, pid}}` for a name another process holds, nothing written;
  and a raise of the host's mistake, in the caller, for a store or forces path another
  runner of this VM holds (decision 356).
  """
  @spec start_link(keyword) ::
          {:ok, pid}
          | {:error,
             {:io_init, device :: String.t(), reason :: term}
             | {:retain, reason :: term}
             | {:already_started, pid}}
  def start_link(opts) do
    {start, name} = Options.options!(opts)
    started(GenServer.start_link(__MODULE__, start, name))
  end

  # Decision 356: a file another runner of this VM holds is the host's mistake, found in
  # the runner's init/1, once its name is registered, and raised here, in the caller.
  defp started({:error, {:held, message}}), do: raise(ArgumentError, message)
  # RV-24's review (F2): init/1 never ignores, so a start is `{:ok, pid}` or
  # `{:error, reason}` alone, which GenServer.start_link/3's spec, naming `:ignore`, does
  # not say (Dialyzer's `-Wmissing_return`).
  defp started({:ok, _pid} = result), do: result
  defp started({:error, _reason} = result), do: result

  @doc """
  The child spec a supervisor starts a runner by, `restart: :temporary` (decision 115),
  and, since M6-6's review, a `shutdown:` long enough for the orderly shutdown decision 316
  writes the store at: every device's 0 and close, each bounded by the idle watchdog and a
  poll period in real time, the writer's write in progress, bounded the same, and the
  store's own write, given one more: `(devices + 2) * (idle + poll)` ms, and never less
  than the 5000 ms of any GenServer's spec, so a plant of a few devices keeps that
  (decision 326); since decision 400 the writer's write and the store's own each given
  the write limit, `devices * (idle + poll) + 2 * write_limit` ms, never less than 5000. `devices` is the number of devices `io:` binds; an option that is not
  yet the runner's, which `start_link/1` refuses, counts as its default. A host that
  gives its own `shutdown:`, by `Supervisor.child_spec/2`, takes its own. Since decision
  414 the deadline follows `write_limit:` whole: the shutdown's write, every orderly
  exit's, takes the retained image out and makes the store's text in the write's own
  process, within the write limit, where the runner made them first, with no limit, in
  proportion to the retained values (b3-store-image-4), so that a supervisor waits as long
  as the shutdown's write may take, and a store too big to make and write within the
  limit is cut off at it and reported as any write past its limit, `{:retain, {:error,
  :timeout}}`, the store keeping its last write (decision 391), where the supervisor
  killed the runner in its write and no one was told: a shutdown of two arrays of 65,536
  retained timers, some 15 s of work here, ends at the write limit, 5 s, reported, and
  with `write_limit: 30_000` writes its store. Since decision 455 every write of the store
  makes its text so, a trip's, a cold restart's, `start: :cold`'s, a fresh start's with no
  store file and the period's, the writer's, so that the runner answers on once the write
  limit has passed: a store too big for the limit is reported as any write cut off at
  it, the host raising `write_limit:`. Since decision 472 a runner given `forces:` is
  given two write limits more, the force's write that may be out, waited for to its own
  limit, and the write of the runner's set an orderly end makes while `forces_unread`
  stands, so that a supervisor waits for the store's write after both (decision 494: the
  record names no deadline), `devices * (idle + poll) + 4 * write_limit` ms.
  """
  @spec child_spec(keyword) :: Supervisor.child_spec()
  def child_spec(opts),
    do: Map.put(super(opts), :shutdown, Options.shutdown_ms(opts))

  @doc "The value at an access path, as `Logex.Runtime.get/2` gives it: `{:ok, value}` or `{:error, reason}`."
  @spec get(runner, String.t()) :: {:ok, Runtime.value()} | {:error, String.t()}
  def get(runner, path), do: call(runner, {:get, path})

  @doc "The value at an access path, as `Logex.Runtime.get!/2` gives it, raising `ArgumentError` with its reason."
  @spec get!(runner, String.t()) :: Runtime.value()
  def get!(runner, path), do: call(runner, {:get!, path})

  @doc """
  Stops the runner: every output written 0 once, through each device, and every device
  closed, in device-name order, before it returns (decision 116); a tripped runner's
  devices written no 0 again but, since decision 286, each whose trip's 0 its adapter has
  not taken, which `status/1` names, tried once more and closed whether or not the 0 is
  taken. A device whose 0 hangs, a running runner's or that last 0, is waited on until
  its deadline, the idle watchdog and a poll period in real time, and then killed, its
  adapter not closed, so a stop returns within that time a device. A reason other than
  `:normal`, `:shutdown` or `{:shutdown, term}` is an abnormal exit, as for any GenServer.
  Since RV-4 stops made at once each answer (c1-runner-rounds-10): the first's reason
  stops the runner, and each other that named itself to the runner in time is given its
  answer, one ended by another's orderly stop otherwise `:ok`; one that finds the runner
  gone already raises that it is not running, as a stop of a stopped runner does.

  Since M6-5 (decisions 116 and 275) a runner given `retain:` then writes its store, of
  the resource as the stop found it, the zeros and the closes first, so that no store
  write keeps an output on, and the stop answers `:ok`, or `{:error, {:retain, reason}}`
  where the write failed, the runner stopped all the same; one with no store answers
  `:ok` as before; since decision 391 a write past its limit, `{:error, {:retain,
  :timeout}}`, may still land once the disk answers, so that the store is then the old or
  the stop's own, unknown; and since decision 414 the stop's write makes the store's text
  within the write limit too, the retained image taken out and written in the write's own
  process, so that a store too big to make within the limit answers `{:error, {:retain,
  :timeout}}` at it, the store keeping its last write. The stop is still a system
  message, served when the runner reaches it, never held for a slot and served by a
  runner suspended too: its caller names itself to the runner first, and the runner
  answers it as it terminates, a call in effect only,
  since a call would wait on a suspended runner for ever (decision 321). A clock gone by
  the time the store is written names no time, so that write is none and the stop answers
  `{:error, {:retain, {:clock, reason}}}`, the runner stopped by the stop's reason all the
  same (c1-runner-rounds-5).

  A force's write of the forces file that is out is waited for to its own limit, after
  the zeros and the closes, its callers answered (decisions 437 and 467); since decision
  472 a stop made while `forces_unread` stands then writes the runner's own set of forces
  over the file, within the write limit, before the store, so that the next start brings
  back nothing the HMI was not showing, and answers `{:error, {:forces, reason}}` where
  that write fails, `:timeout` where it is cut at its limit, and the store's write did
  not fail; since decision 493 (RV-19) a stop whose two writes both fail or are cut
  answers both in one error, `{:error, [forces: reason, retain: reason]}`, in the order
  they were written (decision 506: the list and its order), where it answered the
  store's failure alone; and the forces file's failure is published to the subscribers,
  `{:forces, {:error, reason}}`, as the store's is, by a stop and by a parent's
  shutdown, which makes the same write and has no caller to answer, where it told its
  failure to no one (decision 507: a stop's published as well as answered). Since
  decision 475 a file whose last write the runner cut at its limit, the stop's own among
  them, is held for the stopped runner until that write has ended (the moduledoc's "Its
  files"), so that a start on it meanwhile is refused, naming it.
  """
  @spec stop(runner) :: :ok | {:error, stop_error}
  @spec stop(runner, term) :: :ok | {:error, stop_error}
  def stop(runner, reason \\ :normal) do
    pid = runner!(runner)
    ref = make_ref()
    send(pid, {__MODULE__, :stopping, self(), ref})
    stopped(stopping(pid, reason), ref, pid)
  end

  # c1-runner-rounds-10 (RV-4): a runner another stop/2, or anything else, ended while
  # this one asked, whose exit GenServer.stop/3 gives this caller as its own, is stopped.
  defp stopping(pid, reason) do
    GenServer.stop(pid, reason, :infinity)
  catch
    :exit, {ended, {GenServer, :stop, _args}} -> {:ended, ended}
  end

  # The stop's answer, which the runner sends as it terminates, after its zeros, its closes
  # and its store's write, to every stop that named itself to it by then; a runner that
  # went down by itself meanwhile sends none. One ended meanwhile by another's orderly stop
  # is `:ok`, that stop's answer its own; one gone for any other reason, a crash, a kill or
  # gone before this call reached it, is a runner that is not running. A runner that ends
  # while this stop's request waits in its mailbox ends the request with its own reason,
  # `{reason, {:sys, :terminate, args}}`, which is read for that reason (RV-4's review:
  # only the bare reason was, which no stop meets).
  defp stopped(:ok, ref, _pid), do: answer_of(ref, :ok)
  defp stopped({:ended, ended}, ref, pid), do: answer_of(ref, orderly(ended, pid))

  defp answer_of(ref, otherwise) do
    receive do
      {^ref, reply} -> reply
    after
      0 -> relayed(otherwise)
    end
  end

  defp orderly({ended, {:sys, :terminate, _args}}, pid), do: orderly(ended, pid)
  defp orderly(:normal, _pid), do: :ok
  defp orderly(:shutdown, _pid), do: :ok
  defp orderly({:shutdown, _term}, _pid), do: :ok
  defp orderly(_gone, pid), do: gone(pid)

  @doc """
  The runner's status, a map: `status`, `:running`, or `:tripped` from a trip until a
  restart; `now`, the resource's time; `rounds`, the rounds run, a round that tripped not
  among them; `trip`, the trip's reason, nil while running; `overlaps`, each task's
  (`Logex.Runtime.overlaps/1`); `forces`, every force, by its point's name, with its
  value; since decision 390 `forces_unread`, where the last start or restart could not
  read the forces file, `{path, reason}`, until a force's or an unforce's write of it
  lands, which since decision 445 no restart reads meanwhile, and since decision 440
  always there, nil where the file was read; since decision 391 `forces_unknown`, where a
  force's write ran past its limit and may yet land, the set it held, until a later write
  of the file lands or fails, a restart's read leaving it since decision 502 (the cut
  write may land after the read), and since decision 440 always there, and since
  decision 600 a list, every set such a write held, newest first and each once, `[]`
  where none stands, where it was the newest set alone, or nil; since decision 466
  `forcing`, the set the write of the
  forces file that is out holds, the forces as they will be once it lands, the requests
  joined into it among them (decision 465), always there as the other keys are, nil where
  no write is out, so that a force on its way shows before it is in effect; `edit`, the
  stage of the edit the runner holds, `:accepted`, `:testing` or `:untested`, nil for
  none; `runs`, each task's longest run against its watchdog, `{ms, watchdog_ms}`, a timed
  task's run and the continuous task's round, under its name or `:none`, a continuous task
  that runs no instance timing none and listed at 0; `latest_wake`, the most the runner
  found itself past its wake's time, in ms, since RV-6 at a refresh's look as a round's,
  so that the runner's own lateness shows (decision 461), where it was a round's wake's
  alone, and since RV-6's review at a round a device's change, a force or an edit's step
  made before an overdue wake (decision 485), and since decision 490 beside a trip the
  runner's own lateness made, `{:watchdog, {:late, ms}}`, whose `ms`, the time since the
  runner's last look, may be up to a poll period more; `refresh_gap`, the longest wait
  between two refreshes of the devices, in ms; and since decision 262 `unzeroed`, the
  names, in
  device-name order, of the devices whose outputs are not known to be 0 since the trip:
  one whose adapter did not take the trip's 0, which its poll writes again until one is
  taken, and one down, at the trip or, since decision 287, after it, though its 0 was
  taken, until a restart; `[]` while running; and since M6-5 `retain`, nil for a runner
  given no `retain:`, and otherwise its store, `%{path: path, written_at: at, failed:
  reason, dropped: dropped}`: `written_at` the time in the header of the store on disk,
  the last write's, since M6-6 a period's among them once its writer has made it, or,
  until a write, the one the fresh start read, a UTC `DateTime` to the second, the store's
  age; `failed` the reason the last write failed, nil where it did not; and `dropped` what
  the fresh start's matching dropped, `{path, reason}` in path order, as
  `Logex.Runtime.start/2` gives it (decisions 275 and 277); and since decision 360 `copy`,
  always there since decision 412: the copy of the store the fresh start made before its
  first write, since decision 418 `<store>.dropped.<n>`, its own number, as the host
  spelled the store, nil where the start dropped nothing, and nil while the copy is owed,
  its write having failed, its reason then `failed` as any failed write's, until a write
  over the store makes it first, `dropped` and `failed` telling the two nils apart, and
  since decision 714 the latest copy made, a tripped edit step's in place of the start's;
  since decision 391 `unknown`, where the last write over the store or its copy ran past
  its limit and may yet land, that file's path as the host spelled it, `failed` then nil,
  until a later write lands or fails, and since decision 440 always there, nil where no
  such write stands, as `copy` is since decision 412, so that a display that reads the
  three keys finds each on a healthy plant; and since decision 517 (c) (RV-21) `warning`,
  always there, nil but where a warm fresh start found its store written by another
  program than the one it was given, by a deploy of changed files or an edit tested or
  assembled online that never reached the files (decision 527), the message that says
  which differs (the moduledoc's "A fresh start"), for the runner's life, as `dropped` is,
  and since decision 528 sent to each subscription that takes `:retain` as it subscribes,
  `{:retain, {:warning, message}}` (`subscribe/2`); and since decision 669 (RV-35)
  `unchecked`, `true` where a warm fresh start read a store of version 3, 2 or 1, which
  holds no digest, so that no digest was checked, a store of version 4 relabelled by hand
  with its `digest` line taken out among them, and `false` otherwise, for the runner's
  life, as `dropped` is.
  """
  @spec status(runner) :: status
  def status(runner), do: call(runner, :status)

  @doc """
  Subscribes the caller to the runner's events of the kinds named, each sent as
  `{Logex.Runner, runner, event}`: `:overlap` and `:fault`, the resource's own, and
  `:trip`, `:restart`, `:edit` and `:retain`, `{:retain, {:error, reason}}`, a store write
  that failed, and since decision 528 (RV-26) `{:retain, {:warning, message}}`, the fresh
  start's warning that its store was written by another program than the one it was
  given (`status/1`'s `warning`), sent as the subscription takes `:retain`, before this
  answers, since no subscriber could exist when the start found it (decision 324), for
  as long as it stands, the runner's life, and once while the subscription takes
  `:retain`: subscribing again with `:retain` among the kinds sends it no more, one that
  takes `:retain` away by subscribing to other kinds and then takes it back hears it
  again, and one made after `unsubscribe/1` is a new one (decision 533), and since
  decision 493 `:forces`, `{:forces, {:error, reason}}`, the write
  of the runner's own set over a forces file it could not read (decision 472) that an
  orderly end made and that failed or was cut, a shutdown's among them, which answers no
  caller, so that an HMI or a log can warn that the next start may bring back an old
  force, by default (decision 507: a kind of its own, sent by default, and published by a
  stop as well as answered); `:ran`, the resource's `{:ran, task, instance, now}`, and
  `:round`, the runner's `{:round, now, outputs}` after each round, and since decision 474
  after a round cut once its writes have begun, with the outputs of the devices its writes
  reached, so that its outputs are what the devices took, only where named, since a live
  display's events come at thousands a second. A subscriber is monitored, and dropped when
  it goes down; subscribing again replaces the kinds. Events are sent, never awaited.
  """
  @spec subscribe(runner) :: :ok
  @spec subscribe(runner, [kind]) :: :ok
  def subscribe(runner, kinds \\ @default_kinds),
    do: call(runner, {:subscribe, self(), kinds!(kinds)})

  @doc "Stops sending the caller the runner's events."
  @spec unsubscribe(runner) :: :ok
  def unsubscribe(runner), do: call(runner, {:unsubscribe, self()})

  @doc """
  Forces an input point, by its name, to `value`, whatever its device says, from the
  first round after its write lands until it is unforced, across a restart and, kept in
  the forces file, across a crash and a fresh start (decisions 117 and 127): the whole
  set of forces is written to the file before it returns, `:ok`, or `{:error, {:forces,
  reason}}` where it cannot be, the force not taken, `{:error, {:forces, :timeout}}`
  where the disk has not finished the write within the write limit of real time,
  `write_limit:` (decisions 353 and 400), the rounds running on meanwhile on the forces
  as they were (decision 437), a force asked while another's write is out waiting behind
  it, in the order asked, joined with every request behind it into the next write and
  answered when that write is (decision 465), a mistake in it raised at once whatever
  write is out (decision 473). A
  force that changes what an event task's trigger reads is a change of it, and makes its
  round at once, before it returns (decisions 120 and 138). A runner started without
  `forces:`, an output point, a name that is no input point and a value that does not fit
  are the host's mistakes. Since decision 241 a located array of input points named whole,
  `"zone_t"`, is forced to a list of its shape in the elements' order, each element then
  forced as its own point, nothing forced where its shape or any element does not fit.
  """
  @spec force(runner, String.t(), Runtime.value()) :: :ok | {:error, {:forces, reason :: term}}
  def force(runner, point, value), do: call(runner, {:force, point, value})

  @doc """
  Takes the force off an input point, by its name, so that the next round reads its
  device's last value again (decision 117), the whole set of forces written to the file
  before it returns: `:ok`, or `{:error, {:forces, reason}}`, the force not taken off. A
  trigger that reads another value makes its round at once, as a force does. A located
  array of input points named whole unforces every element (decision 241).
  """
  @spec unforce(runner, String.t()) :: :ok | {:error, {:forces, reason :: term}}
  def unforce(runner, point), do: call(runner, {:unforce, point})

  @doc """
  Takes every force off, each input point back to its device's last value, and writes the
  forces file empty (decision 127): `:ok`, or `{:error, {:forces, reason}}`, no force
  taken off. Each trigger that reads another value makes its own round at once, in
  device-name and then address order, each round reading those before it at their new
  values and those after it as they were (decision 120).
  """
  @spec unforce_all(runner) :: :ok | {:error, {:forces, reason :: term}}
  def unforce_all(runner), do: call(runner, :unforce_all)

  @doc """
  Accepts `candidate` against the configuration the runner runs, as
  `Logex.Configuration.Edit.accept/3` does at the time the runner hands it, the time
  since its last round (decision 139): `{:ok, forecast}`, the runner then holding the
  edit, a second accept superseding the first, or `{:error, diagnostics}`, the edit it
  held kept. Accept's work, which grows with the programs, is done in the caller's
  process, against the resource the runner hands it, so that the runner's rounds wait on
  it no longer than on a request; where another step was taken meanwhile, it is done
  again against the resource as it is then (decision 141). `{:edit, :accept, forecast}` goes to the
  subscribers. Its host mistakes are `Logex.Configuration.Edit.accept/3`'s, raised in the
  caller.

  **Its cost** (decision 513) is `Logex.Configuration.Edit.accept/3`'s: a write through a
  tag subscript, `move x lane_t[i].pre`, counts as a write of every element the subscript
  may reach, so a sorter's `var lane_t ton[4096]` with 40 such rungs takes some 0.5 s to
  accept, and one of `ton[65536]` with 10 some 4.2 s (RV-20's figures, the least of three
  on one machine). The plant runs on meanwhile, the runner's rounds waiting on no accept;
  the HMI that asked waits.
  """
  @spec accept(runner, Configuration.t()) ::
          {:ok, Edit.report()} | {:error, [Logex.Diagnostic.t(), ...]}
  def accept(runner, candidate) do
    {edits, runtime, elapsed, stored} = call(runner, :resource)
    accepting(Edit.accept(runtime, candidate, elapsed), {edits, stored}, runner, candidate)
  end

  # RV-21's review: where the runner keeps a store, the candidate's program as the
  # store names it (`Logex.Retain.written_by/1`), made here, in the caller, once, with
  # accept's own work, and held with the edit, so that no step of it makes one in the
  # runner's process; nil where it keeps none.
  defp accepting({:ok, edit, forecast}, {edits, stored}, runner, candidate),
    do:
      held(
        call(runner, {:accept, edits, edit, forecast, named_by(stored, candidate)}),
        runner,
        candidate
      )

  defp accepting(refused, _edits, _runner, _candidate), do: refused

  defp named_by(true, candidate), do: Logex.Retain.written_by(candidate)
  defp named_by(false, _candidate), do: nil

  defp held(:stale, runner, candidate), do: accept(runner, candidate)
  defp held(reply, _runner, _candidate), do: reply

  @doc """
  Runs the candidate of the edit the runner holds, from accept or after an untest, as
  `Logex.Configuration.Edit.test/3` does, between two rounds, at the time since the last
  round (decision 139): `{:ok, report}`, the next round running the resource it
  switched. A runner that holds no edit, and a step its
  stage refuses, are the host's mistakes.
  """
  @spec test(runner) :: {:ok, Edit.report()}
  def test(runner), do: call(runner, {:edit, :test})

  @doc """
  Runs the original again, from test, as `Logex.Configuration.Edit.untest/3` does at the
  time since the last round, as `test/1` does: `{:ok, report}`.
  """
  @spec untest(runner) :: {:ok, Edit.report()}
  def untest(runner), do: call(runner, {:edit, :untest})

  @doc """
  Keeps the candidate, from test, and ends the edit, as
  `Logex.Configuration.Edit.assemble/2` does: `{:ok, report}`, the runner running the
  candidate from now on.
  """
  @spec assemble(runner) :: {:ok, Edit.report()}
  def assemble(runner), do: call(runner, {:edit, :assemble})

  @doc """
  Keeps the original and ends the edit, from accept or after an untest, as
  `Logex.Configuration.Edit.cancel/2` does: `{:ok, report}`.
  """
  @spec cancel(runner) :: {:ok, Edit.report()}
  def cancel(runner), do: call(runner, {:edit, :cancel})

  @doc """
  Starts a tripped runner again, `:cold` or `:warm`, `:warm` keeping what each program
  retains, in memory, since M6-2, a retained timer resuming from its instance's `now`,
  its last scan's, so the time it stood tripped is not counted, the clock not counting it
  either (decisions 113, 271 and 273): every device's latch released, every device read once, as a
  start reads it (decision 142), each device that went down, or does not answer its
  release, opened again, each read or opened within its own `open:` (decisions 398 and
  439), the resource restarted
  (`Logex.Runtime.restart/2`, which keeps the input image and puts every other global
  back to its initial value), `{:restart, mode}` sent to the subscribers, and the first
  round run at once, on what was read, before it returns, the clock not counting the time
  it was stopped, so that round's elapsed time is 0; and since RV-19's review every
  device is heard at the release, each having answered the restart's read, so that the
  first round's look finds none unheard by the time the runner stood tripped, nor counts
  that time as the runner's lateness (decisions 490 and 512). `:ok`, or
  `{:error, {:io_init, device, reason}}` for the first device, in device-name order, that
  cannot be opened or whose read fails, the runner left tripped with its first reason and
  every device that answers written 0 once more (decisions 136 and 142), and since
  decision 394 `{:error, {:clock, cause}}` while its clock still answers no time, the
  runner left tripped; a
  runner that is running is the host's mistake (decision 133), judged as the restart arrives, so that one asked while
  it runs is refused whatever comes before it is served, a trip among it, which refuses
  every restart that reached the runner before it, waiting in its mailbox or its queue,
  or, since RV-19's review, waiting for a write of the forces file (decision 500) behind
  a restart whose own first round meets it, and the trip stands until a restart asked
  after it (decision 354). It reads the forces
  file again first, as every start does (decision 127): a force it cannot take is raised
  here, the runner left tripped, and since decision 390 a read that fails, one the disk
  has not finished within the write limit of real time (decisions 353 and 400) or one the
  file system refuses, keeps the forces the runner holds and goes on, `status/1` naming
  the file, `forces_unread`, where it answered `{:error, {:forces, :timeout}}` and left
  the runner tripped; and since decision 445, while `forces_unread` stands, it keeps the
  forces the runner holds and reads none from the file, which a force's or an unforce's
  write then writes the runner's set over. Since decision 468 a restart asked while a
  force's write of the file is out waits for that write first, to its own limit, its
  callers answered, and then reads the file as the write left it, and since decision 502
  (RV-19) a write cut at its limit leaves the set it held named unknown,
  `forces_unknown`, through the restart's read, until a later write of the file ends;
  since decision 500 (RV-19) the wait is off the runner's path, the runner answering
  `status/1`, tripped, the force in `forcing`, and every other request meanwhile, and
  this call returning once the write has ended and the restart is made, where the runner
  answered nothing while it waited (the moduledoc's "Forcing" gives the readings the
  record leaves). A restart asked while the runner runs waits for nothing: it is raised
  at once. Since M6-5 a cold
  restart of a runner given `retain:` then writes its store, of the resource
  as it restarts it, before it releases or reads any device, so that a crash right after
  it brings back none of what it discarded (decisions 271 and 291): a write that fails
  answers `{:error, {:retain, reason}}`, the runner left tripped as it was, the store as
  it was, every output still 0 and no device released or read; and since decision 317 a
  cold restart a device then refuses writes the store back, after the refusal's zeros,
  with the values the runner still holds, so that the refusal changes nothing on disk or
  in memory, a write-back that fails reported as any failed write and the restart
  answered with the device's reason all the same. A warm restart writes none.
  """
  @spec restart(runner, Runtime.mode()) ::
          :ok
          | {:error,
             {:io_init, device :: String.t(), reason :: term}
             | {:retain, reason :: term}
             | {:clock, cause :: term}}
  def restart(runner, mode), do: call(runner, {:restart, mode!(mode)})

  defp mode!(mode) when mode in [:cold, :warm], do: mode

  defp mode!(other),
    do:
      raise(
        ArgumentError,
        "a runner restarts :cold or :warm, got: #{Logex.Lexer.inspected(other)}"
      )

  # A proper list of kinds, each one of the nine: an improper list is told as any other
  # that is not one, before a subtraction that cannot take it.
  defp kinds!(kinds) when is_list(kinds), do: proper_kinds!(List.improper?(kinds), kinds)
  defp kinds!(other), do: raise(ArgumentError, kinds_told(other))

  defp proper_kinds!(false, kinds), do: kinds!(kinds -- @kinds, kinds)
  defp proper_kinds!(true, kinds), do: raise(ArgumentError, kinds_told(kinds))

  defp kinds!([], kinds), do: kinds
  defp kinds!(_unknown, kinds), do: raise(ArgumentError, kinds_told(kinds))

  defp kinds_told(kinds),
    do:
      "a runner's events are subscribed by a list of their kinds, among :overlap, :fault, " <>
        ":trip, :restart, :edit, :retain, :forces, :ran and :round, got: #{Logex.Lexer.inspected(kinds)}"

  # A host's call, a mistake in it raised here, in the caller; and a runner that goes down
  # before it answers, stopped as its call waited for whatever reason the stop gave, or
  # gone before it, is one that is not running: the call never waits, so its exit can only
  # be the runner's going down.
  defp call(runner, request), do: relayed(asked(runner!(runner), request))

  defp asked(runner, request) do
    GenServer.call(runner, request, :infinity)
  catch
    :exit, {_reason, {GenServer, :call, _args}} -> gone(runner)
  end

  defp gone(runner), do: {:raise, ArgumentError.exception(not_running(runner))}

  defp not_running(runner), do: "the runner #{Logex.Lexer.inspected(runner)} is not running"

  defp relayed({:raise, exception}), do: raise(exception)
  defp relayed(reply), do: reply

  # The devices are opened, and the first round run, inside init/1, so that nothing a
  # host sends, a call or a stop by the runner's name, is handled before they are: it
  # waits in the mailbox until they are open. A device that cannot be opened is init/1's
  # {:error, reason}, which start_link/1 returns, the runner exiting normally, so that
  # its link does not kill the caller.
  @impl GenServer
  def init(start) do
    Process.flag(:trap_exit, true)
    Start.held(Paths.claim(start.files, self()), Map.put(start, :beat, Start.beat()))
  end

  # A device's changes, by address, from that device's own process: merged into the next
  # round's inputs, and each change of an event task's trigger its own round, in address
  # order, answered once each has run and its outputs are written (decisions 120 and
  # 124), whatever the share. A change read before the last restart, which may wait in
  # the mailbox behind the restart, is stale, answered `:stale` and taken as nothing: the
  # device gave its readings with the restart's own read, which supersedes them for the
  # points it gives, or passes them on again after a refused restart (decision 142).
  @impl GenServer
  def handle_call(
        {:changes, device, restarts, changes},
        {pid, _tag},
        %{pids: pids, restarts: restarts} = state
      )
      when :erlang.map_get(device, pids) == pid do
    vetted = Devices.vetted(device, changes, state)
    {:reply, took(vetted), Devices.changed(device, vetted, state)}
  end

  def handle_call({:changes, device, _stale, _changes}, {pid, _tag}, %{pids: pids} = state)
      when :erlang.map_get(device, pids) == pid,
      do: {:reply, :stale, state}

  # Decision 354: a restart is judged as it arrives, the runner's status then kept with it,
  # so that one asked while the runner runs is refused whatever comes before it is served,
  # a trip among it, and a trip stands until a restart asked after it.
  def handle_call({:restart, mode}, from, state) when mode in [:cold, :warm],
    do:
      {:noreply,
       Requests.requested(Schedule.owed(state), {from, {:restart, mode, state.status}}, state)}

  # A host's request is the runner's own work: served at once where no round is owed, and
  # otherwise queued for the share's slot (decision 122).
  def handle_call(request, from, state),
    do: {:noreply, Requests.requested(Schedule.owed(state), {from, request}, state)}

  # The device's answer: a change taken, or one refused, which the device passes on again
  # at its next read (decision 114), its other points with its next reading (decision
  # 143); a restart reads every device whole (decision 142).
  defp took({:ok, _changes}), do: :ok
  defp took({:fault, cause}), do: {:error, cause}

  @impl GenServer
  def handle_info({__MODULE__, :wake, token}, %{wake: {_timer, token, _at}} = state),
    do: {:noreply, Rounds.woken(state)}

  def handle_info({__MODULE__, :wake, _stale}, state), do: {:noreply, state}

  # A device's notice, from its own process: it has latched on its deadline (decision
  # 125), or its own callback failed (decision 114), which trips the runner. A notice from
  # a process that is no longer its device's is passed over, and so is one raised before
  # the device answered the last restart's release (see noticed/2).
  def handle_info({Device, pid, restarts, at, {kind, name, _}} = notice, state)
      when notice?(pid, restarts, at, kind, name),
      do: {:noreply, Trip.noticed([notice], state)}

  # A device's process gone down, which the runner traps: an I/O fault (decision 114), the
  # device opened again at the next restart. One it killed, or that stopped as it was
  # closed, is already none of its devices.
  def handle_info({:EXIT, pid, reason}, %{retain: %{period: %{writer: pid}}} = state),
    do: {:noreply, Store.writer_down(state, reason)}

  def handle_info({:EXIT, pid, reason}, state), do: {:noreply, Devices.exited(pid, reason, state)}

  # M6-6: the writer's answer to the period's write it was handed (decision 275).
  def handle_info({Writer, pid, at, result}, %{retain: %{period: %{writer: pid}}} = state),
    do: {:noreply, Store.period_written(state, at, result)}

  # Decision 353, since RV-4's review: the period's write not answered within its limit.
  def handle_info(
        {Writer, :late, token},
        %{retain: %{period: %{busy: true, late: {_timer, token}}}} = state
      ),
      do: {:noreply, Store.late_writer(state)}

  # Decision 394 (RV-11): the clock answered no time the runner can hold, the runner's own
  # read or a device's (exited/4): a trip naming it, one tripped already keeping its first
  # reason.
  def handle_info({__MODULE__, :clock, cause}, state),
    do: {:noreply, Trip.tripped(state, {:clock, cause})}

  # Decision 437 (RV-16): the force's write of the forces file answered, by its process's
  # exit, or cut at its limit; a timer of a write answered already is stale.
  def handle_info({:DOWN, ref, :process, pid, reason}, %{writing: %{write: {pid, ref}}} = state),
    do: {:noreply, Forces.forces_landed(Writer.ended({pid, ref}, reason), state)}

  def handle_info({Writer, :forces_late, ref}, %{writing: %{write: {_pid, ref} = write}} = state),
    do: {:noreply, Forces.forces_landed(Writer.cut(write), state)}

  def handle_info({Writer, :forces_late, _stale}, state), do: {:noreply, state}

  # M6-5: the caller of stop/2, named before its stop, answered as the runner terminates.
  def handle_info({__MODULE__, :stopping, pid, ref}, state),
    do: {:noreply, %{state | stoppers: [{pid, ref} | state.stoppers]}}

  def handle_info({:DOWN, _ref, :process, pid, _reason}, state),
    do: {:noreply, %{state | subscribers: Map.delete(state.subscribers, pid)}}

  # Anything else sent to the runner is no request of its, and changes nothing: a message
  # or a cast, and a call, which is answered as a host's mistake (see serve/2).
  def handle_info(_other, state), do: {:noreply, state}

  @impl GenServer
  def handle_cast(_other, state), do: {:noreply, state}

  # A stop: each host's request still waiting answered as one to a runner that is not
  # running, raised in its caller, and then every output written 0 once and every device
  # closed, in device-name order (decision 116), a latched device's 0 tried once more where
  # its adapter has not taken it (decision 286, in the device's close).
  # Since M6-5 a stop/2's then writes the store, where one is named, of the resource as the
  # stop found it, its outputs 0 and its devices closed first, so that no store write keeps
  # an output on, and answers its caller, `:ok` or `{:error, {:retain, reason}}` (decisions
  # 116 and 275); since decision 316 an orderly shutdown from the runner's parent, a
  # supervisor's `:shutdown` or a `{:shutdown, term}`, which the runner sees here as it
  # traps exits, writes it the same way, after the same zeros and closes, a failure
  # reported to the subscribers, and so, since decision 327, does one from any process,
  # and since decision 328 a `:normal` exit, its parent's or a `GenServer.stop/3`'s; a
  # runner that terminates for any other reason writes none, as one that crashes or is
  # killed (decision 292), its clock gone among them, the runner's own exit,
  # `{:shutdown, {:clock, reason}}`, told by its reason.
  # Since decision 472 (RV-18) an orderly one, the reasons that write the store, writes
  # the runner's own set of forces to the forces file first where the file stands unread
  # (`forces_unread`), after the write of it that is out, if any, has ended (decision
  # 437), so that the next start brings back no force the HMI was not showing, as
  # decision 445 has a restart: a stop/2 answers that write's failure, `{:error, {:forces,
  # reason}}`, where the store's write answered `:ok`, and since decision 493 (RV-19) both
  # in one error where both fail (stop_answer/2), and every orderly end publishes it to
  # the subscribers, `{:forces, {:error, reason}}`, as the store's is, so that a shutdown,
  # which no caller waits on, tells it (forces_told/1), where it told it to no one; a crash
  # writes nothing. And since decision 475 (RV-18) the files are
  # given up only where every write of them the runner began has ended: a file whose last
  # write was cut at its limit is handed to a holder of logex's own until that write's
  # call of the file system has ended (ended_files/2).
  @impl GenServer
  def terminate(reason, %{queue: queue, behind: behind} = state) do
    for {from, _request} <- :queue.to_list(queue) ++ :queue.to_list(behind) ++ state.restarting,
        do: GenServer.reply(from, gone(self()))

    state = Devices.each_live(state, &Device.close/2)
    state = Forces.forces_ended(state)
    {forced, state} = Stop.forces_kept(Stop.orderly?(reason), state)
    state = Stop.answered_stop(Stop.stoppers(state.stoppers), reason, forced, state)
    state = Store.writer_stopped(state)
    Stop.ended_files(state.files, Stop.cut_groups(state))
    :ok
  end

  # A runner is a process this module started, by its pid or the name it was started
  # under: one that is down, or is another kind of process, is the host's mistake.
  defp runner!(runner) when is_pid(runner),
    do: started!(Process.info(runner, :dictionary), runner)

  defp runner!(runner), do: named!(Options.where(runner), runner)

  defp named!(pid, _name) when is_pid(pid), do: runner!(pid)

  defp named!(nil, name),
    do: raise(ArgumentError, "no runner is running under the name #{Logex.Lexer.inspected(name)}")

  defp named!(_other, name), do: raise(ArgumentError, expected(name))

  defp started!({:dictionary, dictionary}, runner),
    do: ours!(List.keyfind(dictionary, :"$initial_call", 0), runner)

  defp started!(nil, runner), do: raise(ArgumentError, not_running(runner))

  defp ours!({_key, {__MODULE__, :init, 1}}, runner), do: runner
  defp ours!(_other, runner), do: raise(ArgumentError, expected(runner) <> ", another process")

  defp expected(other),
    do: "expected a runner from Logex.Runner.start_link/1, got: #{Logex.Lexer.inspected(other)}"
end
