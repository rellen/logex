defmodule Logex.Runner do
  # Published text: docs/organisation.md §4.11 and §4.13; decisions 40, 65, 66, 108, 110,
  # 111, 112, 113, 114, 115, 116, 117, 118, 119, 120, 121, 122, 123, 124, 125, 126, 127,
  # 128, 129, 130, 131, 133, 134, 135, 136, 137, 138, 139, 140, 141, 142, 143, 153, 156,
  # 160, 164, 218, 226, 233, 241, 271, 275, 276, 277, 284, 285, 291, 292, 313, 316, 317,
  # 322, 323, 324, 325, 326, 327, 328, 348, 352, 353, 354, 355, 356, 360, 384, 390, 391,
  # 392, 394, 396, 398, 399, 400, 401, 403, 409, 410, 413, 414, 415, 416, 417, 418, 437,
  # 438, 439, 440, 441, 442, 443, 444, 445, 446, 448, 449, 450, 453, 454, 455, 456, 461,
  # 465, 466, 467, 468, 469, 470, 472, 473, 474, 475, 482, 483, 484, 485, 486, 487, 488,
  # 489, 490, 491, 492, 493, 495, 497, 500, 501, 502, 503, 504, 507, 508, 509, 510, 517,
  # 518, 527, 528, 530, 531, 532, 533, 534, 535, 537, 539, 540, 543, 544, 545, 573, 600,
  # 603, 604, 641, 658, 659, 660, 663, 664, 668, 670, 677, 682, 684, 705, 707, 712 and
  # 714.
  @moduledoc """
  The wall-clock runner: a process that runs 1 configuration on a clock, through the devices
  that its points are bound to.

  The runner holds the resource of the configuration, a `%Logex.Runtime{}`, and runs its
  cycles. It is the only part of logex that reads a clock (`Logex.Runner.Clock`).
  `Logex.Runtime` reads no clock, so a cycle is a function of its arguments.

  ```elixir
  {:ok, runner} =
    Logex.Runner.start_link(
      configuration: plant,
      io: %{"panel" => {Logex.IO.Sim, sim: panel}, "drive" => {Logex.IO.Sim, sim: drive}},
      clock: {Logex.Runner.Clock.Manual, clock}
    )
  ```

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

  The child spec of a runner has `restart: :temporary`. So a supervisor does not start again
  a runner that no person asked to start. Its `shutdown:` time is long enough for the close
  of every device and the write of the store. So a supervisor does not kill the runner before
  that write. `child_spec/1` gives the time.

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

  A write that is cut at its write limit has its process killed. Its rename can still wait in
  the queue of the VM's file server, and it takes effect when the disk answers. So a runner
  that ends with its terminate callback keeps a file until each write of it that the runner
  began is over. This is true for every reason of the end: a stop, a shutdown, a crash or a
  start that fails.

  If the last write of a file was cut, a process of logex holds the file for the ended
  runner. It holds the 2 names of the forces file, or the 3 names of the store with the names
  of its copies. It holds them until the file server answers a call that logex made after the
  cut. The file server answers the calls of the cut write before that one. A start in this
  time is refused, and the message names the file, the runner that ended and the holder. A
  later write of the file that ends by itself frees the file immediately, because the file
  server answered every call before it.

  A killed runner does not run its terminate callback, so it hands nothing on. Its writes are
  killed with it, and they can leave a rename in that queue too. A start can find a claim of
  a process that is not alive, a killed runner or a killed holder.

  The start then takes the file only after the file server answers a look that the start
  makes at that time, within its write limit. The file is then as the writes of the dead
  process left it. On a healthy disk, this is immediate. If the server does not answer in
  that time, the start is refused, and the message names the file and the process that left
  it.

  If the file server never answers, the file stays held. The holder ends only when its call
  is answered. If the host kills the holder, the same look at a later start applies to the
  file. The end of the VM also ends the hold. logex sets no limit on this time.

  ### The write limit

  Every file write and read that the runner makes runs in a separate process. The limit is
  `write_limit:`, 5000 ms of real time unless set. It applies to these:

  - each write of the forces file and of the store, at every event and start
  - the write of the period
  - each read of the forces file and of the store
  - the copy of the store
  - the look at each file for a symbolic link

  The limit is separate from the heartbeat. So the sync of a healthy disk, on a machine
  whose cores are all busy, is within it. A disk that did not answer in that time is a
  stalled disk:

  - logex kills a write and reports `:timeout`. The result of the write is unknown until a
    later write succeeds or fails.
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
  under control on a slow disk. The time that the disk takes is not part of the runner's work
  on any request.

  ## Devices

  Each bound device runs in a separate process, linked to the runner. The process holds the
  state of the adapter and calls its callbacks. At a start, the runner opens the devices in
  the order of their names and reads each 1 time. Then it runs the first round immediately.
  If a device cannot be opened, `start_link/1` returns `{:error, {:io_init, device,
  reason}}`, and logex closes every device that it opened before.

  A device that does not open within its `open:` limit is killed, and the reason is
  `:timeout`. The limit is separate from the idle watchdog. So a drive whose connect takes
  600 ms opens while the idle watchdog is 500 ms, and the heartbeat does not change. A card
  that hangs makes the start fail at the time that its limit gives.

  A restart gives a device that it opens again the same limit. A device that stayed up, and
  that the restart reads again, also gets its `open:` limit. So a gateway that stayed up and
  answers that read in 700 ms lets the restart continue. Every other call to a device has the
  limit of the idle watchdog plus 1 poll period. This includes the release of each device in
  a restart. The heartbeat stays the idle watchdog plus 1 poll period.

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
  - The runner takes no part of a refused change. The device drops the reading of the refused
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

  The runner merges a change into the inputs of the next round. A change of the trigger of an
  event task makes a round immediately. Such a trigger is an input point that is the `single`
  of a task. Each such change makes a separate round, in the order of the addresses.

  The runner answers the device after those rounds ran and their outputs were written. So
  `Logex.IO.Sim.set/3` returns after them. While a device waits, it answers the runner's
  requests to it, so that neither waits for the other.

  ### Writes

  After each round, every device whose outputs changed gets every one of its output points,
  by address, in the order of the device names. The runner waits for the answer of the
  device, which comes after the adapter wrote them. Each write has the limit of the idle
  watchdog plus 1 poll period, from the start of that write. The limit is on the runner's
  clock and as long in real time. So only the slowness of a device can cut its write. A slow
  device that was written before it, and that answered in time, does not cut it.

  The runner refreshes every device at these moments, and does not wait for an answer:

  - before each step of a round, with the deadline of that step. That is the watchdog of the
    task plus 1 poll period, from the start of the step
  - before the writes, with the idle watchdog plus 1 poll period from that moment
  - again before the write of a device, if the clock moved since the last refresh

  So the device that the runner writes gets its own deadline. Every other device hears in
  time that the runner is well while the runner waits for a slow one. A refresh calls no
  adapter.

  At each poll, after its read, a device writes again the outputs that it wrote last. It does
  this also if no round wrote to it in the poll period. It does this only while the deadline
  of its last refresh did not pass. This is a fixed timer.

  So every device hears from the runner 1 time each poll period while the runner is well. The
  cost is 1 adapter write for each device in each poll period, in addition to the writes of
  the rounds. A poll writes nothing to a device that was never written, such as a device with
  no output point.

  ## Rounds

  A round takes the inputs, runs the steps of a cycle and writes the outputs. The steps are
  the due timed tasks and then the untimed programs: `Logex.Runtime.cycle/3`, cut into its
  steps.

  The runner keeps the anchor, the time on its clock from which it counts. It also keeps the
  `now` of the resource, the sum of the elapsed times that it passed. Each round passes the
  time since the last round: the clock less the anchor less `now`. So the rounding to whole
  milliseconds never adds up. The runner sleeps until absolute times on its clock, never for
  relative times, so the rounds keep their grid.

  - The first round runs immediately after the start.
  - A program of the continuous task, or with no task, is an untimed program. While the
    configuration has one, the rounds run back to back, to the resolution of the clock.
  - The next round is then at the millisecond after the one in which the last round began. It
    is immediate if the last round took 1 ms or more. Both are a wake on the clock.
  - So at most 1 of these back-to-back rounds runs in each millisecond of the clock. On the
    manual clock, `advance(clock, n)` runs n rounds if the rounds take no time. A change of a
    trigger adds rounds.
  - The due time of a periodic task is a separate wake, at the next due time on the runner's
    clock (`Logex.Runtime.next_due_in/1`). The due tasks are the first steps of that round. A
    due time never preempts a round.
  - With no untimed program, a round comes only at the start, at a restart, at a due time,
    and at a change of a trigger.
  - A trigger that logic writes is the `single` of an event task that is no input point. If
    a round changes it, the next round is at the next millisecond of the clock. So 2 event
    tasks that write each other's trigger run 1 round each millisecond.
  - The runner can wait longer than a poll period for a round. It then refreshes every device
    in each poll period, 1 time or more. The refresh carries the idle watchdog's deadline.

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
  follow. A request of the host is served immediately if no round is owed.

  With untimed programs, these rules apply:

  - After C ms of rounds, the runner serves the requests that waited, for up to S ms.
  - A round counts from its start to its end, at least 1 ms, without the runs of the timed
    tasks in it. So the runner's own work is never part of the count.
  - The slot comes at the end of the round that completes C ms. It serves its first request
    whatever the time, and each request whole. So it can be longer than S by 1 request.
  - A slot that finds no request queued stays open until a request takes it. A request that
    comes while a round is owed is then served immediately, and the slot closes behind it.
    The count starts again at the slot in both cases. So the share still holds the requests
    to 1 in each slot.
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
  ends. A slot that finds none stays open, with untimed programs and without them.

  A caller can send its next request as the last one is answered. That request can still be
  in the mailbox when the round ends. The runner then serves it immediately as it comes, and
  it takes the open slot. So a single caller in a loop is served after every round that
  brings a slot. A step of an edit that adds the first untimed program, or removes the last
  one, starts the count again and closes an open slot.

  ### The manual clock

  The same rules apply on the manual clock. A round takes no time unless something passes
  time inside it, so a request is served before the next round. But a request that comes
  while a round is owed, after a round that passed time, waits for its slot. An open slot
  serves it immediately.

  The slot comes in the `advance` that runs the round that completes C ms of rounds. With no
  untimed program, it comes in the `advance` that runs the due round after which no round is
  due. An `advance(clock, 0)` also counts. The slot comes no later than that. A request that
  finds an overdue periodic round does not run it.

  If a call waits for its slot, a test that makes it from the process that moves the clock
  waits for ever. So call from another process, and move the clock until the call is
  answered:

  ```elixir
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
  ```

  Each `advance(clock, 0)` runs the 1 round that is owed, so at most C of them, 4 at 20
  percent, bring the slot.

  ## Calls from the host

  You give a runner by its pid, or by the name that it was started under. Each call goes
  through the runner's mailbox, so the runner serves it between 2 rounds.

  - For a wrong argument in a call, the runner catches the `ArgumentError` and replies with
    it. The function raises it in the caller, and the runner continues.
  - A call that still waits when the runner stops raises an error in its caller. The message
    says that the runner does not run, as for a call to a stopped runner.
  - Anything else that is sent to the runner changes nothing. The runner ignores a message
    or a cast. A call that is none of its functions is an error of the caller, answered with
    the `ArgumentError` `Logex.Runner has no request ...`.

  These are the functions:

  - `get/2` and `get!/2` read the resource as `Logex.Runtime.get/2` and `get!/2` do, from
    the last round that was computed. For a path that names nothing, `get/2` returns
    `{:error, reason}` and `get!/2` raises. For a path that is not a string, both raise.
  - `status/1` gives the state of the runner and its rounds. It gives the overlaps of each
    task and its longest run against its watchdog. It gives the latest wake and the longest
    wait between 2 refreshes.
  - `subscribe/2` sends the caller each event of the kinds that it names. `unsubscribe/1`
    stops them.
  - `force/3`, `unforce/2` and `unforce_all/1` force an input point ("Forcing").
  - `stop/2` writes 0 to every output 1 time, through each device, and closes every device,
    in the order of the device names, before it returns. Then, if a store is named, it writes
    the store and returns `:ok` or `{:error, {:retain, reason}}`. The runner serves a stop
    immediately, at any share. It is a system message, so a suspended runner stops too.
  - `restart/2` starts a tripped runner again ("Restart a tripped runner"). A restart of a
    runner that runs is an error of the host. logex decides this when the restart arrives. A
    restart asked while the runner runs can wait in the mailbox during a round, or in the
    queue for the slot of the share. If a trip comes before the runner serves it, the trip
    refuses it.

  ### Events

  A subscriber gets each event as `{Logex.Runner, runner, event}`.

  | `event` | Meaning | Sent by default |
  |---|---|---|
  | `{:overlap, task, missed}` | An event of the resource | yes |
  | `{:fault, task, instance, fault}` | An event of the resource | yes |
  | `{:trip, reason}` | The runner tripped | yes |
  | `{:restart, mode}` | The runner restarted | yes |
  | `{:edit, step, report}` | A step of an edit | yes |
  | `{:retain, {:error, reason}}` | A write of the store failed | yes |
  | `{:retain, {:warning, message}}` | The warning of a fresh start ("The warning") | yes |
  | `{:forces, {:error, reason}}` | The write of the forces file at an orderly end failed ("Forcing") | yes |
  | `{:ran, task, instance, now}` | An event of the resource | no, only if named |
  | `{:round, now, outputs}` | The output points of a round, or of a cut round those that its writes reached | no, only if named |

  The runner monitors each subscriber and drops it when it goes down.

  ## The store

  A runner given `retain:` keeps every value that its configuration retains in a file on the
  disk of the host. These values are the retained image of the resource
  (`Logex.Runtime.retained/1`). The file stands in for battery-backed memory.

  ### The text of the store

  A person can read the store. You can also edit it by hand, for example where a retained
  value made the plant trip. Stop the runner before you edit. A runner that runs holds every
  retained value in memory. A warm restart starts from what it holds, and a stop writes that
  over your edit.

  The lines of the store are these, in this order:

  1. The header: `logex retain 4`.
  2. `configuration <name> written <time>`. The time is that of the write on the host's wall
     clock, in UTC to the second. The clock's `wall_ms/1` gives it. It is for a person and
     for `status/1`, and never for a timer.
  3. The lines that name the program that wrote the store ("The program that the store
     names").
  4. The values.
  5. The digest line ("The digest of the values").
  6. The end line ("The end line").

  These are the lines of the values:

  | Line | Gives | Example |
  |---|---|---|
  | `global <name> <type> <value>` | Each retained global | `global total_boxes dint 41` |
  | `trigger <name> <sample>` | The last sample of each retained `single` | `trigger arm 0` |
  | `instance <name> <program type>` | Each instance whose program retains something | `instance m1 motor` |
  | `<path> <kind>` | Each instance on the way to a value, with its kind | `m1.boxes ctu` |
  | `<path> <type> <value>` | Each value, with its type | `m1.boxes.cv dint 41` |

  The lines of an instance follow its `instance` line, in the order of their paths. An array
  is 1 line with its values in the order of the elements. An example is `m1.weights int[8] 0
  0 12 14 0 0 0 0`. A real is the shortest text that reads back to the same value. The `last`
  of a timer is never written.

  ### The program that the store names

  Straight after the line of the configuration, the store names the program that the runner
  ran when it wrote the store:

  - `resource md5 <digest>`: the MD5 of the lines of the configuration. These are its tasks,
    globals, instances and connections as `Logex.Configuration.Text.print/1` prints them. The
    line numbers of the source file are not in them.
  - `program <type> md5 <digest>`, 1 line for each program type, in name order. It is the MD5
    of the text of the type, followed by the text of each user block that the type holds.

  Each digest has the word of its scheme before it, `md5`. A store of version 3 or 2 gives
  the digest alone.

  The digest covers the text as `Logex.Printer` prints it. That is 1 rung on each line, 1
  space between its elements, and each literal by its value. A number in a name is by its
  value too: a subscript, a bit number or the size of an array. Each word that logex reads in
  any case is lowercase. A literal bit number in brackets is the plain bit. So these changes
  of a `.ld` file change nothing:

  - a comment, an empty line, CRLF line ends or spacing
  - a literal written another way, as `16#3E8` for `1000`, or `arr[02]` for `arr[2]`
  - the case of a keyword, as `XIC` for `xic`
  - `w.[4]` for `w.4`

  A change of the case of a tag, a member or a label changes the digest. A change of the name
  of a user block changes it too.

  logex reads each of these lines wherever it stands, as it reads a `global` line. It
  refuses a `program` line in a store that has no `resource` line.

  ### Versions of the store

  The runner writes version 4. logex also reads versions 3, 2 and 1.

  - logex refuses a version that it does not read, and says that it does not read it. So an
    older logex refuses a newer store at a warm start.
  - A version 2 store that names its program is compared by the bytes of its types' texts,
    as it was written.
  - A store of version 3 or 4 that names no program, which a hand edit makes, is refused at
    its first line. A store that names it in part is refused too. A store that names its
    resource and no program type, which no configuration gives, is refused at its `resource`
    line.
  - logex reports these refusals of the lines that name the program only after the count of
    the store reads. A store with a wrong count, or cut short, gets only the message of its
    end line. A naming line that does not read is reported as itself.

  ### The digest of the values

  A store of version 4 holds `digest md5 <digest>` directly before its end line. It is the
  MD5 of every line after the line of the configuration, each ended by LF. It does not
  include the lines that name the program or the digest line itself.

  So a fresh start refuses a hand edit that does not mend the digest. Such an edit changes a
  value, or adds or removes a line, with the count mended or not. The message says what to
  write in place of the line: the word of the scheme and the digest that the lines give. It
  also gives the way out. logex reports this only after every other line reads.

  A store of version 4 with no digest line is refused at its header. This rule covers an end
  line added to a store that was cut short. The digest itself catches a value line removed
  with the count lowered. Without these checks, the lost values start at their initial values
  with no report. A store of version 3, 2 or 1 holds no digest, and logex reads it with no
  digest check.

  Every digest of a version 4 store names its scheme before it. So a later logex can change
  the scheme and still read an older store. There is 1 scheme: `md5`, computed with
  `:erlang.md5/1`. logex reads the word of a scheme in any case, and each line names its own
  scheme.

  - A line of a version 4 store that names no scheme is refused, and the message gives the
    form that names one.
  - A line whose scheme this logex does not read, for example from a later logex after a
    rollback, is refused. The message names the scheme, the schemes that this logex reads and
    the way out.
  - A hand can mistype the word of the scheme. If the line is still the store's own, the
    message says that the line is not in its form. It says what to write, and gives no way
    out.

  ### The end line

  The last line is `end <count> lines`, the count of the lines, the header and the end line
  among them. So a fresh start refuses a store that is cut short anywhere and never reads it
  short. This includes a cut at the end of a line or inside a number. logex also reads a
  store of version 2, and one of version 1, which has no end line.

  ### Line ends and refusals

  The runner ends each line with LF. It reads a line that ends with LF, CRLF or a lone CR the
  same way. The readers of a source file and of a configuration file do the same.

  So a store that a hand edit saved with CRLF starts, and its lines are counted whatever
  their ends. logex reports a comment, a tab and a byte that no store holds each as what they
  are. A refusal of a store, or of a forces file, names at most its first 50 problems and
  counts the rest. Each text of the file that it quotes is at most 60 bytes and printable.

  A store or a forces file that is a symbolic link is an error of the host at a start. Each
  write makes a new file and renames it over the old one. For a link, this puts a file in the
  place of the link.

  ### When the runner writes the store

  The runner writes the store at these moments:

  - At every trip, after every output is 0: the resource as the trip left it.
  - At every `stop/2`, and at every orderly exit, after every output is 0 and every device is
    closed ("Orderly exits").
  - At every cold restart, before it releases or reads any device: the resource as the
    restart makes it. If a device then refuses the restart, the runner writes the resource
    that it still holds, after the zeros of the refusal.
  - At each step of an edit that you take while tripped and that changes the resource. These
    are a `test/1`, an `untest/1`, an `assemble/1` and a `cancel/1` after an untest. The
    store holds the resource as the step leaves it, and the runner writes it before it
    answers the step.
  - At a fresh start with `start: :cold`, or with no store file. The runner writes it in its
    own process after its name is registered and its files are claimed, before it opens any
    device. So a start that is refused, `{:already_started, pid}` or a file that another
    runner holds, writes nothing.
  - Every period ("The period").

  So what an edit step changed while tripped, such as a count that it newly retains, survives
  a power cut. The step is taken and answered `{:ok, report}` also when the write fails or is
  cut off. A `cancel/1` from the accept changes nothing and writes nothing. These last 2
  rules are provisional.

  A step of an edit, taken while tripped, can stop retaining a value. This happens when it
  removes a `retain`, or a retained tag, global or instance. It also happens when an instance
  became another program type. The runner then first keeps the store as a numbered copy ("The
  copy of the store"). If it cannot make the copy, it writes no store, the copy stays owed,
  and `status/1` names the copy or the failure. A step while the runner runs keeps no copy.

  ### How a write is made

  A write at an event is synchronous. Every write is made the same way:

  - The whole text goes to `<path>.tmp` beside the file. logex flushes it and renames it over
    the file. So a crash at any moment leaves the old store or the new one.
  - The write runs in a separate process, and the write limit limits it, in real time. That
    process also takes the retained image out of the resource and makes the text, within the
    same limit. So a store that is too large to make and write within the limit is cut off at
    it and reported `:timeout`. The runner continues to answer.
  - A write at an event that the disk did not finish in time is killed and reported
    `:timeout`. So a stalled disk leaves the runner able to answer, with its outputs at 0
    after a trip as usual. But a write that is killed during its rename can still take effect
    when the disk answers.
  - The write process is linked to the runner. So a runner that is killed while it writes
    kills the write too. The write does nothing after the file system call that it was in.
  - Each write makes its own `.tmp`, new and exclusively. It deletes what stands at
    `<path>.tmp` first: a FIFO, a link or a leftover of a write. A write that was killed
    inside a file system call runs on in the kernel. It never writes into the file of the
    next write. The store is the old one or the new one, never a mix.

  ### A write that fails

  A write that fails leaves the store as it was. The runner reports it:
  `{:retain, {:error, reason}}` to the subscribers, and `failed` in the `retain` of
  `status/1`. These are the effects:

  - A trip stays a trip.
  - A cold restart leaves the runner tripped as it was, with every output 0 and no device
    released or read. It returns `{:error, {:retain, reason}}`.
  - A stop stops and returns the error.
  - A fresh start starts nothing and returns it.

  A write that goes past its limit can still take effect when the disk answers. So it is
  neither failed nor written:

  - The runner reports `{:retain, {:error, :timeout}}`, as for a failed write, and answers
    its caller `{:error, {:retain, :timeout}}`. A cold restart or a fresh start ends as it
    does for a failed write.
  - The `retain` of `status/1` names the file that the write can still change. An example is
    `unknown: "plant.retain"`. The file is the store or its copy, as the host spelled it.
    `failed` is `nil`, and `written_at` is the last write that is known to be made. This
    lasts until a later write succeeds or fails. The key `unknown` is always there, `nil`
    when no write is unknown.
  - A stop that returns `{:error, {:retain, :timeout}}` leaves the store unknown: the old one
    or the new one, the last write or the stop's own.

  If a device refuses a cold restart, the runner writes the store back after the zeros of the
  refusal. It writes the values that it still holds, those of the trip. So a refused restart
  changes nothing on disk or in memory. A write back that fails is reported as any failed
  write. The runner stays tripped in both cases.

  ### Orderly exits

  An orderly shutdown by the runner's parent (`:shutdown` or `{:shutdown, term}`) writes the
  store as `stop/2` does, after the zeros and the closes. A failure is reported to the
  subscribers.

  The runner knows a shutdown only by its reason. So `GenServer.stop(runner, :shutdown)` from
  any other process writes as the parent's shutdown does. Its caller gets `:ok`, and only the
  subscribers get the failure. `stop/2` returns the failure.

  A `:normal` exit writes too: a parent that ends `:normal`, or a `GenServer.stop(runner)`
  from any process, after the same zeros and closes. So every orderly exit writes the store.

  No other end writes the store:

  - A runner that crashes or is killed writes nothing. The same is true for a runner whose
    clock goes down. Its reason is then `{:shutdown, {:clock, reason}}`. It is also true for
    a runner that ends for any other reason. So its next fresh start finds the last write, of
    a period or of an event.
  - A runner whose devices cannot be opened writes nothing as it ends. Its `init/1` returns
    `{:error, {:io_init, device, reason}}`, and it ends `:normal` without `terminate/2`. A
    warm start leaves the store as the caller left it. A cold start, `start: :cold` or with no
    store, holds the initial values that it wrote before it opened a device.

  ### The period

  The runner writes the store every `retain_period:` ms, 1000 unless set. The periods are a
  grid from the start of the runner on its clock, as the due times of a periodic task are. A
  due time that passes while the runner is busy is skipped and never made up. No period runs
  while the runner is tripped: the write of the trip stands. A restart takes up the grid at
  its next due time.

  The runner hands the resource to its writer between rounds, as its own work:

  - With untimed programs, it does this first in the slot of the share at or after the due
    time. The handoff comes out of the S ms of the slot, before the requests that waited.
  - With no untimed program, it does this at a separate wake. A round can be due at the same
    time, or run at that time. It then does this directly after the round.

  So the period never runs inside a round, and it never moves the due time of a round.

  The writer is a separate process, linked to the runner. It takes the retained image out of
  what it gets, makes the text and writes it, by the rules of every write. So a slow write
  delays no round. While a write is in progress, the next one waits, and a newer one replaces
  the one that waits: the latest wins. So a period that is shorter than a write is stretched
  to the write.

  The writer takes the image out and makes the text within the write limit, counted from the
  moment the runner hands them over. So the runner's own work at a period is only the handoff.
  The handoff is the retained values alone, picked out of the resource and copied into the
  writer, which makes the image of them. So its cost follows what is retained, not the size
  of the plant. The least of 9 runs was 1.5 ms for 16,384 retained timers and 3.4 ms for
  32,768. It was under 0.01 ms for a program of 65,536 rungs over `ton[65536]` that retains 1
  bool, 1 instance or 10.

  A period's image that waited for the writer is handed to it after the writer answers. logex
  times that work and names it as the period's own.

  The result of a period's write changes `status/1`:

  - A write that is made sets `written_at`, the age of the store.
  - A write that fails leaves the store as it was and is reported, `{:retain, {:error,
    reason}}` and `failed`. The plant continues to run.
  - A write that the disk did not finish within the write limit is reported `{:error,
    :timeout}` 1 time and left to finish. Its answer is taken when it comes. Meanwhile
    `status/1` names the store in `unknown`: the write is neither failed nor written. The
    answer makes it written or failed.
  - A writer that goes down is reported, `{:down, reason}`, and a new writer writes the next
    one. A writer that goes down while it is idle is forgotten.

  The writes at an event are those of a trip, a stop, a shutdown, a cold restart and an edit
  step while tripped. Each one first waits for the write in progress and drops the one that
  waits. So the write of the event is the last one on disk. A writer that did not answer
  within the write limit is killed, and its write is reported `:timeout`. A writer that is
  already down is taken as down immediately, `{:down, reason}`.

  So a crash or a kill loses what changed since the last write that was made. While writes
  succeed and the writer keeps up, that is at most 1 period and the write in progress. While
  writes fail, for example on a full disk, that is everything since the last good write.
  While the runner is tripped, no period runs. Each step of an edit that changes the resource
  then writes the store itself.

  ### A fresh start

  `start_link/1` reads the store after the forces file. The start is warm unless `start:
  :cold`. The read is raw and limited to the write limit, as the read of the forces file is.
  So a FIFO or a stalled disk in the place of the store refuses the start: the store cannot
  be read. Before it reads the store or the forces file, logex looks at both files for a
  symbolic link, with the same limit. Each look and read runs in a separate process.

  A warm start lays the store over the resource by the matching of `Logex.Runtime.start/2`.
  It keeps a value only where the configuration retains its path, with exactly its type, and
  the value fits. It drops the rest and reports it in the `retain` of `status/1`.

  The match reads the text of the store and lays its image over the configuration. It runs in
  a separate process, also limited to the write limit. The read and the match have a separate
  limit each.

  So a store that is too large to match in that time starts nothing: `{:error, {:retain,
  :timeout}}`. No device is opened, and the store stays as it was. If your store needs more
  time, give `write_limit:` more. A cold start judges the store with the same match. Past the
  limit, it takes the store as one to copy before it writes over it.

  ### The copy of the store

  A warm start that drops something makes a copy of the store, as the start read it, before
  it first writes over it. A cold start over a store that a warm start refuses does the same.
  The runner makes the copy in its own process, after it claimed its files and before it
  opens any device. So you can take back from the copy what a wrong deploy dropped, after the
  next write makes the store that of the new configuration.

  The names of the copies follow these rules:

  - Each copy has its own name, `<store>.dropped.<n>`. n is 1 more than the highest number
    that stands beside the store. Every file or directory with such a name counts. With none,
    n is 1.
  - No copy replaces another. A copy stays until the host deletes it.
  - A file `<store>.dropped` with no number is left as it is and counts for nothing.
  - The names use the whole name of the store: the copies of `plant.dropped` are
    `plant.dropped.dropped.<n>`.

  logex writes a copy as it writes every file, through `<store>.dropped.tmp`, with the same
  limit. It renames it only if nothing stands at its name when it looks, directly before the
  rename. So a file that the host makes at that name while the copy is written, before that
  look, fails the copy with `:eexist`. A file made between the look and the rename is
  replaced. The rename goes through the VM's file server and, on a stalled disk, waits in its
  queue.

  Before it copies, logex compares the store with the copy of the highest number. If both
  hold the same bytes, it makes no new copy, and `copy` names that one. So a start that fails
  after its copy, and is started again 5 times by a supervisor, leaves 1 copy. The same
  applies to a cold start, and to an owed copy that logex makes over one that arrived late.

  The comparison is a raw read inside the process and the limit of the copy. It reads only a
  regular file of the size of the store. A copy that logex cannot read, such as a directory
  or a FIFO that a host put there, is no match. logex then makes the new copy after it.

  logex compares only the copy of the highest number that has the name that logex gives,
  `plant.dropped.<n>`. An entry with another spelling of that number, such as
  `plant.dropped.007`, counts for the number but is never compared. The new copy is made
  after it. A file of the host at the name of logex, with the same bytes, is the copy that
  `copy` names.

  In a warm start, a copy that fails is reported as a failed write is, in `failed` of
  `status/1`. The start continues, and the copy is then owed.

  While the copy is owed, every write over the store first makes it, under the next number at
  that time. These writes are those of a period, a trip, a stop, a shutdown, a cold restart
  and an edit step while tripped. Each writes the store only after the copy is made. While
  the copy cannot be made, the write fails. So no write replaces the store before its copy is
  made.

  A warm start that drops nothing makes no copy. A file that does not exist gives no copy,
  and logex writes the store immediately. The `retain` of `status/1` names the copy that the
  start made, such as `plant.retain.dropped.2`.

  ### A store that cannot be used

  A warm start refuses the store with 1 `ArgumentError`. Each problem of its text has its
  own line, `<path>: line <n>: ...`. The runner is not started, and no device is opened.
  These are the cases:

  - a file that cannot be read
  - a text that is no store, or a line in no shape of a store
  - an image that `Logex.Runtime.start/2` refuses
  - a store of another configuration, such as that of a renamed configuration
  - a store that is cut short, as "The end line" says
  - a store of version 3 or 4 that names no program
  - a store that names its resource and no program type
  - a store of a version that logex does not read
  - a store of version 4 whose digest does not hold, as "The digest of the values" says

  These refusals give the way out: a cut store, each refusal of the lines that name the
  program and a store of another configuration. A store with no digest line gives it, and so
  does a digest scheme that logex does not read. A digest line that does not match, or does
  not read, gives it when the store has no other problem. The way out reads:

  ```text
  start it with start: :cold to start over it, which copies it first to the next `.dropped.<n>` beside it and then writes a new store over it
  ```

  A refusal gives it 1 time, at the end of the first line that gives it. The later lines end
  at what they say is missing. So a refusal of the naming lines that stands beside a refusal
  for a renamed configuration ends without it. A refusal for something that a hand can mend
  gives no way out. Examples are a junk line, a mistyped scheme word, a mistyped digest on a
  naming line and a wrong count.

  ### The warning

  A warm fresh start compares the program that the store names with the program that it was
  given. They differ if the lines of the configuration differ, or the text of a program type
  as it prints. They also differ if only the store has a type, or only the start.

  The `retain` of `status/1` then holds a `warning`. It is 1 message that names the store as
  the host spelled it, each thing that differs and the 2 causes. One cause is a deploy of
  changed files. The other is an edit that you tested or assembled online. Such an edit lives
  in the runner and its store, and it never reached the files that the start was given.

  logex also sends the warning to the subscribers, `{:retain, {:warning, message}}`. No
  subscriber can exist before `start_link/1` returns. So a subscription gets it as it takes
  `:retain`, by default or by name, before `subscribe/2` answers, for as long as the warning
  stands. That is the life of the runner. A subscription gets it 1 time while it takes
  `:retain`:

  - A new `subscribe/2` with `:retain` among the kinds sends nothing more.
  - A subscription that adds `:retain` gets it, also one that removed it before with other
    kinds.
  - A subscription made after `unsubscribe/1` is a new one and gets it.

  A round, a trip, a restart, an edit step, the next write of the store and a stop send it to
  no one. The warning changes nothing else: logex lays the image over the configuration by
  name and type. A store of version 1 or 2 that names no program gets no warning and is read
  as before.

  ### A cold start

  A cold start lays nothing over the resource, and warns of nothing. With `start: :cold`, the
  runner starts with no value from the store, also from a broken one. It writes a new store
  immediately.

  It first reads the store, as a warm start does. A warm start can refuse a store that
  stands: a cut store, a store with a refused line or a store with a refused image. A cold
  start copies such a store first, under the next of its numbers, and `status/1` names the
  copy. It writes the new store only after the copy is made, so the readable part of the
  store is kept.

  - If the copy cannot be made, the runner does not start: `{:error, {:retain, reason}}`, and
    the store stays as it was.
  - The same is true for a store that stands but cannot be read. Examples are a FIFO read
    past the write limit and a directory in its place. No copy can be made of it.
  - A store that reads whole needs no copy.

  A cold `restart/2` reads no store and copies none. It starts from the resource that the
  runner holds. The store is the runner's own last write. A hand edit made while the runner
  runs is lost in any case.

  ### A runner with no store

  A runner with no `retain:` keeps nothing across a crash. A warm `restart/2` still keeps the
  retained values in memory. The `retain` of `status/1` is `nil`.

  These are errors of the host:

  - `start:` without `retain:`
  - `retain:` that names the forces file, after `Path.expand/1`, or the `.tmp` that one of
    them is written through
  - `forces:` that names a copy of the store (`<store>.dropped.<n>`, with any digits), the
    `.tmp` of the copies, or `<store>.dropped`, which is written through it
  - `retain:` with a clock that has no `wall_ms/1`

  The news of the store at the first round, its age and what it dropped, reaches no
  subscriber, because none can exist before `start_link/1` returns. The `retain` of
  `status/1` holds both.

  ## Forcing

  `force(runner, point, value)` makes the runner read an input point, by its name, at
  `value`, whatever its device says. The runner merges every force over the changes of the
  devices into the inputs of each round, after the input latch. A force applies from the next
  round until `unforce/2` or `unforce_all/1`, also across a restart. The forces file keeps it
  across a crash and a fresh start.

  The runner keeps the last value of each input point from its device. This is the value of
  the input image until a device gives one. `unforce/2` puts it back, and the next round
  reads it.

  ### Triggers

  A force or an unforce that changes what the trigger of an event task reads is a change of
  it. It makes its round immediately, before the call returns.

  Each trigger that it changes has a separate round, in the order of the device names and
  then of the addresses. The changes of devices have the same order. `unforce_all/1` can
  change several. A force that changes no trigger makes no round. A change of a forced
  trigger by its device makes none either.

  ### Arrays

  An element of a located array is a separate input point. You force it, unforce it and write
  it in the forces file by its name, such as `temps[3] 37.5`. logex reads its subscripts by
  their values, in any spelling that you or the file give them: `temps[03]` and `temps[16#3]`
  name `temps[3]`. logex keeps and writes it under `temps[3]`, and `status/1` shows it so.

  You can also force an array of input points that you name whole, to a list of its shape.
  logex then forces each element. It reports each element that does not fit, the first 10 and
  then a count. You can also unforce such an array whole. Each element then reads the last
  value of its device again.

  A line of the forces file for a whole array is its name and then 1 value for each element.
  The values are in the order of the elements: `temps 20.0 21.5 …`. logex reads each element
  as forced, and writes the file back element by element.

  ### The forces file

  `forces:` names the file. Each force and unforce writes the whole set of forces to it
  before it returns. The file has 1 force on each line, `name value`, in the order of the
  names. An empty file means no force, and `status/1` lists every force. logex writes the
  file to `<path>.tmp` beside it, flushes it to the disk and renames it over the file. So a
  crash at any moment leaves the old set or the new one.

  ### While a write is out

  A write of the forces file runs in a separate process, and the rounds continue while it is
  out. The force takes effect at the first round after the write succeeds, and the caller is
  answered at that time. A trigger that it changes makes its round first. So the logic keeps
  the plant under control on a slow disk, and no force is in effect before the file holds it.

  Until the write succeeds, every round reads the old forces. `forces` in `status/1` lists
  the old forces, without the new one. `forcing` names the set of the write that is out: the
  forces as they will be when that write succeeds. It is `nil` when no write is out. So an
  HMI can show a force that is on its way.

  A request can come while a write is out:

  - A `force/3`, an `unforce/2` or an `unforce_all/1` can come while a write is out, or while
    one that was asked then still waits. It is served when it comes, as every request of the
    host is. So a wrong argument in it is raised in its caller immediately, also while a
    write is out.
  - Its change waits behind the write, in the order of the requests. Every change that waits,
    also one that waited for the slot of the share, is joined into the next write. logex
    applies them in the order of the requests. Each applies to the set that the one before
    left, so the last one applies last. Each caller is answered when that write succeeds,
    fails or is cut off, and all get the same answer.
  - So at most 1 write is out at a time. For example, 10 callers that force at the same time
    on a disk that takes 3 s for a write need 2 writes.
  - A force is answered after its write succeeds. So 1 caller that forces 10 points one after
    another waits for each one and makes 10 writes.
  - A trigger that is forced and then unforced in 1 joined write makes no round. The write
    takes the set that the last change leaves, which reads the trigger as before. The forces
    in effect change only when a write succeeds. Requests that are asked one after another
    make 1 round for the force and 1 for the unforce.
  - A trip or a step of an edit in this time does not change the write. The set of the write
    was built on the forces that the runner held when the write began. It becomes the set of
    the runner if the write succeeds.

  A restart, warm or cold, can come while a write is out. It then waits for the write, up to
  the limit of that write, before it reads the file. So it reads what the write leaves, and
  an HMI never shows a force that the write then removes.

  After logex answers the restart, the requests behind the write are joined into the next
  one. If the write is cut at its limit, the restart reads the file as it then stands. The
  set of the cut write stays named in `forces_unknown`, through the read, until a later write
  of the file ends. This is because the cut write can still take effect after the read.

  The wait is off the runner's path. The runner keeps the restart until the write is over: it
  succeeded, failed or was cut off. Meanwhile it answers `status/1` and every other request:
  the status shows the line tripped and the force on its way in `forcing`. Then the runner
  makes the restart and answers its caller. While the restart waits, these rules apply:

  - A force or an unforce joins the next write, which is written after the restart. The
    restart reads the file as the write that it waited for left it.
  - A second restart is taken after the first one is made. It then finds the runner running
    and is refused. If the first one was refused, it finds the runner tripped and is made.
    The first round of the first restart can trip before the runner takes the second one.
    That trip then refuses the second one, as a trip refuses every restart asked before it.
  - A stop answers the restart with the error for a runner that does not run. It answers
    every request behind the write this way.
  - A step of an edit is served immediately. The restart is made on the resource that the
    step leaves, as if the operator pressed Restart a moment later.
  - A trip notice that comes in this time changes nothing, because the runner is tripped
    already.

  A stop waits for a write that is out, up to the limit of that write. It waits after its
  zeros and its closes, and answers the callers of the write as it ends. A force that waits
  behind the write gets the error for a runner that does not run.

  A write that a stop cuts at the limit can still take effect when the disk answers. The stop
  gives up the file only after the write is over. So no runner of the VM can start on the
  file meanwhile. None can take, at a later restart, a force that its operator saw as failed.

  ### A write that fails

  A write that fails changes nothing and returns `{:error, {:forces, reason}}`. A write that
  the disk did not finish within the write limit is killed and returns `{:error, {:forces,
  :timeout}}`. The force is not taken, and the runner continues to answer. A call that the
  disk makes after the kill can still bring the file to the new set. So the file holds the
  old set or the new one. A restart, which reads the file as every start does, then takes it,
  and `status/1` lists it.

  `forces_unknown` in `status/1` names the sets of the writes that were cut. It is a list of
  every set that a cut write held, newest first and each 1 time, `[]` when no such write
  stands. The file holds one of them, or the `forces` of the runner. This lasts until a later
  write of the file succeeds or fails. A restart's read of the file does not clear it,
  because a cut write can take effect after the read. The key is always there.

  ### The forces file at a start

  Every start reads the file: `start_link/1` in the caller, after the configuration and the
  bindings, and `restart/2` before it releases anything. Each read is raw, off the VM's file
  server, and limited to the write limit. So a runner that is killed while an input is
  forced, and started again with the same file, has the input forced and listed. These rules
  apply:

  - A file that does not exist means no force.
  - A file cannot be read if the disk did not read it within the write limit, such as a FIFO.
    It also cannot be read if the file system refuses it, such as a directory or a file that
    the runner cannot read. A fresh start then starts with no force. A restart keeps the
    forces that the runner holds. Both continue, and the line comes back.
  - `status/1` then names the file: `forces_unread: {path, reason}`, the path as the host
    spelled it and the reason `:timeout` or the error of the file system. It stands until a
    write of the file by a force or an unforce succeeds. The key is always there, `nil` while
    the file reads.
  - While `forces_unread` stands, no restart reads the file. A restart keeps the forces that
    the runner holds. The next write puts the set of the runner over the file. So suppose a
    fresh start did not read the file and started with no force. A later restart then never
    takes the forces that the file held. No one forced them since, and `status/1` did not
    show them.
  - An orderly stop is `stop/2` or a shutdown by the parent. If it comes while
    `forces_unread` stands, it writes the set of the runner over the file before it ends,
    within the write limit. So the next fresh start, which reads the file, does not bring
    back anything that the HMI did not show. A crash writes nothing.
  - If that write fails or is cut, `stop/2` returns `{:error, {:forces, reason}}`. If the
    write of the store fails too, it returns both in 1 error:
    `{:error, [forces: reason, retain: reason]}`.
  - Every orderly end publishes the failure to the subscribers, `{:forces, {:error, reason}}`,
    as it publishes a failure of the store. This includes a shutdown, which has no caller to
    answer.

  logex reads the file as the runner writes it. It reads a last line with no line end, and a
  line that ends with LF, CRLF or a lone CR the same way. The runner writes LF. So `hz 1.5`
  saved with CRLF line ends forces 1.5.

  A point's value is any number that the lexer reads as 1 literal and that the point's type
  holds. Examples are `fan_hz 37.50`, `3.75e1` or `37`, `eye_1 01` or `level 16#ff`. For a
  real point, logex keeps the value of its type that is nearest, as `force/3` does. The next
  force or unforce writes the whole file again in the runner's spelling, `fan_hz 37.5` and
  `level 255`.

  An `unforce/2` of a point that is not forced is accepted and writes the set again. A point
  that the file of a restart does not force, and that the runner forced before, reads the
  last value of its device again. With no runner, the host can delete the file to remove
  every force.

  ### A wrong line in the forces file

  These lines are errors of the host:

  - a line that is no force
  - a point that is forced 2 times
  - a force that the configuration cannot take, on a point that is no input point, or with a
    value that does not fit

  logex reports every one of them in 1 `ArgumentError`, a line each, `<path>: line <n>: ...`.
  Each problem of a line has its own line. For a point that was forced on an earlier line,
  the message says this first. Then it gives the value that does not fit, or the name that
  names no input point. The runner is not started, or at a restart it stays tripped.

  ### What cannot be forced

  A runner that is started without `forces:` takes no force. logex refuses a force on an
  output point or on a name that is no input point. It also refuses a value that does not fit
  its point. Each is an error of the host. logex has no forcing of outputs.

  ## Edits

  Each step of a `Logex.Configuration.Edit` is a call to the runner, served between 2 rounds
  as any request is. The runner holds the edit, 1 at a time:

  - `accept/2` returns `{:ok, forecast}` or `{:error, diagnostics}`. A second accept
    supersedes the first. A refused accept leaves the held edit as it was.
  - `test/1`, `untest/1`, `assemble/1` and `cancel/1` each return `{:ok, report}`. It is the
    report that the same step gives when you take it on the resource directly at the same
    time. The next round runs the resource that the step returns.

  The work of an accept grows with the programs. It runs in the caller's process, on the
  resource that the runner hands it. If another step was taken meanwhile, logex does the work
  again.

  After each step, the rounds read the configuration that the resource runs: the watchdog of
  each task and the presence of untimed programs. An instance that an edit adds with no task
  runs back to back, and one that it sets aside does not. A step can leave no untimed
  program. The runner then serves every request that waited for the slot of the share, in
  order. From then it serves each request immediately while no periodic round is due.

  The runner plans the next round again from the last one. So a task whose interval changed is
  next due where the switch puts it, as `Logex.Configuration.Edit` says. The switch gets the
  time of the step on the runner's clock, as the time since the last round, 0 while tripped. So
  with no untimed program, a cut of an interval that is served long after the last round
  misses no period and adds no round.

  Each step sends `{:edit, step, report}`, and accept sends its forecast. `status/1` gives the
  stage. A step can be taken while tripped, so that you can fix a program and then restart. A
  restart keeps the stage. A step taken while tripped that changes the resource writes the
  store, where one is named ("The store").

  A step with no edit held, and a step that its stage refuses, are errors of the host. The
  message of the second is that of `Logex.Configuration.Edit`, and so is each error of accept,
  which is raised in the caller.

  ## Trips

  A trip has 1 path, whatever the cause:

  1. The scheduling stops, and its wake is cancelled.
  2. logex writes 0 to every output 1 time, through each device that answers, in the order of
     the device names. Each device latches and writes nothing more until a restart. This
     includes the write of a round and the write again at a poll. But a device can have an
     adapter that did not take the 0. It writes the 0 again at each poll, until the adapter
     takes it.
  3. `{:trip, reason}` goes to the subscribers, and `status/1` gives `:tripped` and the
     reason.
  4. The requests of the host that waited are answered, and each later one is served
     immediately.
  5. A change of a device is merged into the inputs of the next round and makes no round.

  The resource stays as the last round computed it, for `get/2`. If the round tripped before
  its write, `get/2` gives outputs that the plant never got.

  A runner that is tripped keeps its first reason. The notices of devices that waited for it
  are taken together. A notice is a latch or a fault of a device. They are in the order of
  the time at which each was raised, with ties in the order of the device names.

  So 2 devices that latch in 1 millisecond trip it for the same reason on every run. logex
  acts on each of them before the trip. So a restart asked after it finds every device heard
  as late as its notice says. A notice carries the count of the restarts that its device was
  released for. A notice that was raised before the release of the last restart, and that
  comes in behind that restart, trips nothing.

  logex judges a restart when it arrives. A restart asked while the runner runs is refused,
  whatever is served before it, also a trip that answers it. So a trip stands until a restart
  that is asked after it.

  ### The reasons

  `{:watchdog, {:task, task, took_ms, limit_ms}}`: a run of a timed task was longer than the
  watchdog of the task. The run is from the start of the scan of its first instance to the end
  of the scan of its last. logex checks it after its step and before the write of the round.

  `{:watchdog, {:round, task, took_ms, limit_ms, steps}}`: a round of the continuous task was
  longer than the watchdog of that task. The round is from the inputs taken to the end of the
  scan of its last program. The runs of the timed tasks in it count. `task` is its name, or
  `:none` with a watchdog of 500 ms where none is declared. `steps` is each step that the
  round ran, in order, `{task, ms}`.

  `{:watchdog, {:idle, ms, work}}`: the runner's own work was longer than the idle watchdog.
  The trip is made after the work is done. The work is one of these:

  - a request of the host, served whole from its start to its end. The function that the host
    called names it: `:get`, `:get!`, `:status`, `:subscribe`, `:unsubscribe`, `:force`,
    `:unforce`, `:unforce_all` or `:accept`.
  - a step of an edit, `{:edit, step}`, such as `{:edit, :test}`
  - the handoff of the period to the writer, `:period`

  The write of a force is not part of it, because it runs off the runner's path. The image and
  the text of the store are not part of it either, because the writer makes them.

  `{:watchdog, {:device, device, ms}}`: a device heard nothing from the runner by the deadline
  that its last refresh carried. `ms` is the time from that refresh to the deadline, the
  heartbeat that the device was given. The device writes 0 to every output 1 time and latches
  by itself, and it tells the runner. The runner trips when it next runs, before any round.

  The runner refreshes every device before each step with the deadline of that step. The
  deadline is the watchdog of the task of the step plus 1 poll period from the start of the
  step. Before its own work, a write or a wait, it refreshes with the idle watchdog plus 1
  poll period. So a runner that is well never misses one. The runner can be stuck in a step
  of a task with a 50 ms watchdog. Every device that answers is then at 0 within 50 ms plus 1
  poll period.

  `{:watchdog, {:late, ms}}`: the runner was late. Let the cap be 4 times the idle watchdog
  plus 1 poll period. The runner looks for a device that it did not hear, and gives this reason
  when all of these are true:

  - The look comes more than the cap after the runner's last look, or after the end of its last
    round.
  - The look finds a device that is unheard past its limit.
  - It finds every device unheard past the cap, that is, none was heard within the cap.

  So the machine did not give more time to what was not heard than it gave to the runner.
  `ms` is the time since that look. It is the gap that the rule compares with the cap. It is
  not the lateness of the wake, which `latest_wake` in `status/1` shows and which can be up
  to 1 poll period less.

  logex writes 0 to every output through each device that answers. It kills no device for
  naming this reason. The 0 of the trip kills a device that hangs and does not take it, as it
  kills any device that does not answer it. So the operator goes to the computer and not to a
  healthy card.

  Such a look can find a device heard within the cap, because the polls of that device ran
  while those of the runner did not. The runner then names the device that is unheard past
  its limit, `{:io, device, :timeout}`, as at any other look. A look that finds no device
  unheard past its limit trips nothing, at any lateness. So 1 wake that is 201 ms late, at
  `idle: 50` and `poll: 10`, trips nothing if every card was heard at the poll before it.

  The runner's own work past the idle watchdog can make the look late. This work is a
  request, a step of an edit or the handoff of the period. Such work tripped `{:watchdog,
  {:idle, ms, work}}` when it was done, and the trip keeps that name. It is no look, so the
  gap counts across it. A step of a round is timed by the watchdog of its task and is no
  lateness. So the gap counts from the end of the round, and a device that a long step left
  unheard past the cap is named.

  `{:io, device, cause}`: an I/O fault. The process of the device calls every callback
  guarded. These are the causes:

  | What the adapter or the device does | `cause` |
  |---|---|
  | A callback gives `{:error, reason, state}` | `{:error, reason}` |
  | A callback raises | `{:raised, message}` |
  | A callback throws | `{:thrown, term}` |
  | A callback exits | `{:exited, term}` |
  | A callback gives a result of no shape that `Logex.IO` gives | `{:raised, message}`, where `message` states this |
  | A read or a report gives a value that does not fit its point | `{:bad_value, at, value}` |
  | A read or a report gives an address of no input point | `{:unknown_address, at}` |
  | A device is too slow, as the list after this table says | `:timeout` |
  | The process of the device goes down | `{:down, reason}` |

  `at` is the address as the configuration writes it, a text such as `"panel.i.7"`, where the
  adapter gives a list of whole numbers. Else it is as the adapter gave it, such as `:pump` or
  `[-1]`, which no configuration writes. A device is too slow in these cases:

  - It does not answer the write of a round within its deadline, in real time. The deadline
    is the idle watchdog plus 1 poll period from the start of that write. logex kills it and
    names it. Its outputs are left to what it does when it loses its master. Every device
    written before it answered in time and takes the 0 of the trip. So does every device
    after it, which was not written.
  - It answers the write of a round after its deadline on the runner's clock. The trip writes
    its 0, as to every device that answers.
  - It hangs inside its own read or report. It does not tell the runner that it is back from
    its adapter within the idle watchdog plus 1 poll period. It tells this after a read or a
    report, or at a poll while it waits for the runner. An answer to the write of a round in
    time also tells it. The runner looks for this as each round begins and at each refresh of
    a wait. This costs 1 message from each device to the runner in each poll period.

  A device whose own read, report or write again fails tells the runner and latches. It
  writes its 0 where its adapter still takes it. A write of a round that fails trips
  immediately, and the devices after it are not written.

  `{:fault, task, instance, fault}`: a major fault, a `%Logex.Fault{severity: :major}`. It is
  one of 2 kinds:

  - `kind: :bit_out_of_range`: a bit whose number a tag holds is outside the bits of its word.
    It has its instance, file, line and the number that was read.
  - `kind: :index_out_of_range`: an element whose subscript a tag holds is outside its
    dimension. It has the subscripts that were read, a tuple such as `{8}`.

  The fault is the first one of the round. The trip comes at the end of the step whose run
  met it. That is the run of 1 task, or of the untimed programs. The run scanned every
  instance that it holds.

  The trip comes before the write of the round. No later step of the round runs, so `get/2`
  reads the instances of each later task as the round before left them. logex publishes the
  event of the fault, `{:fault, ...}`, with the events of the round, and then the trip. A
  minor fault, such as a divisor of 0 or a negative root, trips nothing.

  `{:clock, {:now_ms, answer}}` or `{:clock, {:wall_ms, answer}}`: the clock gave the runner,
  or a device, a time that it cannot hold, while the runner runs. A round that read such a time
  stops there ("A wrong clock").

  `{:internal, message}`: an exception from the core, which the host contract says cannot
  happen. logex trips and does not crash, so that the state is kept for diagnosis. No host can
  cause it.

  ### A runner that wakes late

  The runner that judges a device must be on time.

  - A runner can wake more than the idle watchdog past its time. The machine did not run it,
    and so it possibly did not run its devices either. It then judges no device by its normal
    limit for 1 poll period. So each device has its turn, which is its next poll. Only the
    cap judges a device in that time.
  - From that wake on, it takes a device's word that it is back as heard no earlier than the
    wake. So only a device that is still silent after its turn trips the line. A hung one does
    so at the first look after the runner is on time. A device that the machine starved beside
    the runner does not.
  - The runner sees the lateness at the look itself, against its wake that is still to come.
    This applies for every cause of the look. The cause can be a wake, a change of a device
    or a round of a force or an edit. Such a round can be taken before an overdue wake. A
    wake that is late by the idle watchdog or less judges immediately.
  - Each late look gives its own turn. The runner's own long work can make a wake late, such
    as a step of an edit or a request of nearly the idle watchdog. Such a wake gives one too.
    So does a step of a round that runs past the idle watchdog, from the end of the step. So
    a healthy panel that the host starved beside a long step is not judged at the look of the
    next round.
  - A turn spares only a device that was starved for less than the cap. The cap is 4 idle
    watchdogs plus 1 poll period. A device that is unheard for the cap, counted from when it
    was last heard, trips the line at any lateness of the runner. This trip is `{:io, device,
    :timeout}`, as for any silent device. logex kills the device, and `unzeroed` in
    `status/1` names it. This is so at a look that comes within the cap of the runner's last
    look.
  - A look that comes more than the cap after the last one, and finds every device unheard
    past the cap, gives `{:watchdog, {:late, ms}}`.

  For example, at `idle: 50` and `poll: 10`, a host that is late 1 time by 211 ms with every
  card healthy trips the lateness. A hung card beside healthy ones that were heard within the
  cap is named at any lateness of the look. A hung card on a host that is late by 100 ms at
  every wake still trips. It names the card, at 220 ms unheard.

  ## Restart a tripped runner

  `restart(runner, :cold | :warm)` starts a tripped runner again. `:warm` keeps what each
  program retains, in memory (`Logex.Runtime.restart/2`). `:cold` first writes the store,
  where one is named, with the resource as the restart makes it, before it releases or reads
  any device. If that write fails, the runner stays tripped, and `restart/2` returns
  `{:error, {:retain, reason}}`. The restart then does these steps:

  1. It releases every latch, in the order of the device names. It kills a device that does
     not answer within the idle watchdog plus 1 poll period. logex treats it as a device that
     hung while the runner was tripped.
  2. It reads every device 1 time, in the order of the names, as a start does. It opens again
     each device that went down, also one that step 1 killed. Each device is read or opened
     within its own `open:` limit. It checks each value as the first reads of a start are
     checked.
  3. A device can fail to open or its read can fail. For the first such device, it returns
     `{:error, {:io_init, device, reason}}`. The cause can be an error, a raise, a throw or
     an exit. Other causes are a value that does not fit and an address of no input point.
     Others are no answer in time and a process that goes down.

     A device that gives no answer in time is killed and opened again at the next restart.
     The runner stays tripped with its first reason. logex latches again every device that
     answers. It writes 0 to it 1 more time, as a restart that trips again does. So nothing
     switches on from a card that still has a fault.
  4. It restarts the resource with `Logex.Runtime.restart/2`. This keeps the input image and
     puts every other global back to its initial value. A warm restart also keeps the retained
     globals.
  5. It sends `{:restart, mode}`.
  6. It runs the first round immediately, on what the devices read, before it returns. The
     clock does not count the time during which the runner was stopped.

  ## A runner that ends

  A runner that crashes, is killed or loses its clock does not run again. Each device traps
  its exit, writes 0 to every output 1 time, where it did not already, and closes.

  A device that hangs inside its adapter cannot take the exit. A separate process kills it
  within the idle watchdog plus 1 poll period of real time after the death of its runner. Its
  outputs are left to what it does when it loses its master, and what it held is free for the
  next start.

  The child spec is `restart: :temporary`, so nothing starts the runner again. The host
  starts a new one.

  A clock that goes down, or whose callback raises or exits, stops the runner as a shutdown,
  `{:shutdown, {:clock, reason}}`. Its devices are zeroed and closed, as at a stop.

  ## A wrong clock

  A clock that answers no time is an error of the host where the start reads it:

  - a `now_ms/1` that gives no whole number of milliseconds, or a number outside a signed
    64-bit integer
  - a `wall_ms/1` whose answer no header of a store can hold. A header holds a whole number
    of milliseconds since the Unix epoch, from year 0 to year 9999

  While the runner runs, such an answer trips it with `{:clock, ...}`, with every output at 0.

  A round whose reading of the runner's clock is wrong stops there. A round reads the clock
  at its start (which gives the timers their `now`), at a step, at a write and at its end.
  With no untimed program, it also reads the wall clock for the period at its end. Nothing is
  written after the wrong reading. The round is published as far as it ran, the runs of its
  steps stay in the resource, and the runner trips immediately. What the devices got depends
  on the place of the wrong reading:

  - Before the writes of the round, every output is left unwritten. So the 0 of the trip is
    the first thing that the devices get after it. This is a wrong reading at the start, as a
    step is timed or as the writes are prepared.
  - At the write of a device, before or after it, the devices written before it have the
    outputs of the round. So does that device, if its write came first. The rest are not
    written.
  - At the end of the round, or at the period's read of the wall clock, every device already
    has the outputs of the round. The 0 of the trip follows.

  A round that is cut after its writes began publishes its own `{:round, now, outputs}`. The
  cut can be at a write of a device, at the end of the round, or by a write of a device that
  fails.

  `outputs` holds the output points of every device that its writes reached, in the order of
  the names up to the cut. Each of them was written, or held the values already. So a log or
  an HMI that follows the rounds matches the plant. A round that is cut before its writes
  reached any device publishes no `:round` event. The read of the wall clock for the period
  comes after the event of the round, which is published as usual.

  Outside a round, these rules apply:

  - The runner's own read of `now_ms/1` can be wrong. The work in hand then ends with the
    last time at which the runner refreshed its devices. The runner trips at the next message
    that it takes.
  - A wrong read of the clock by a device takes the device down, and it writes 0 to every
    output as it closes. The runner trips and names the clock in every way that it finds the
    device down. It can find this by the exit of the device or by the write of a round to it.
    It can also find it as a round comes to its writes while the exit waits. In the last
    case, the round writes no device. A device that goes down while the round writes is found
    by its write, and the devices after it are not written.
  - A period's write whose `wall_ms/1` gives no time fails. logex reports it as any failed
    write, and it trips the runner. The write of a trip, a stop or a cold restart fails the
    same way.

  A restart while the clock still answers this way is refused, `{:error, {:clock, cause}}`, and
  the runner stays tripped. It asks the wall clock too, where a store is named. After the clock
  is mended, a restart brings the line back.

  ## The runner's own work and the size of the plant

  Between rounds, the runner does its own work: a request of the host, a step of an edit or the
  handoff of the period. Meanwhile, every device waits on the idle watchdog plus 1 poll period
  from the refresh before. The watchdog of its task bounds a scan of a round, and every device
  is refreshed with the deadline of that step.

  A scan of every element of a large array of instances allocates words linear in its
  elements (`Logex.Runtime`, "A large array"). The switch of an edit reads each element that it
  moves 1 time. The writer takes the image of the store and makes the text of every write.

  The figures that follow come from a measurement on the real clock. The settings were the
  defaults (`idle: 500`, `poll: 10`, `write_limit: 5000`) and a task of 100 ms. The machine
  had 4 cores and another workload kept it busy, at a load average of 9. Each figure is that
  of its machine. A soak on the target machine gives your own figures (`runs`, `latest_wake`
  and `refresh_gap` in `status/1`).

  The size of an array of instances is bounded by its scan:

  - An array of timers run element by element is `ton[n]` with a rung each. It scans in 67 ms
    at 16,384, 166 ms at 32,768 and 367 ms at 65,536. 65,536 is the most that a declaration
    takes. This is within the 500 ms of a watchdog where none is set. The task of 100 ms
    misses periods past about 30,000.
  - Not every kind fits the most of a declaration, so the bound is about 32,768 elements in a
    plant. The figures of these 2 kinds are from a quiet machine. An array of counters,
    `ctu[n]`, scans in 218 ms at 32,768 and 487 ms at 65,536, where 1 run tripped
    `{:watchdog, {:task, "t", 542, 500}}`. Timers in 2 dimensions, `ton[128,256]`, scan in
    255 ms at 32,768, and `ton[128,512]` trips at 504 ms.
  - The instances of a user block, each called, scan in 119 ms at 10,922. They scan in 187 ms
    at 21,844 and 348 ms at 32,768.

  A retained array is bounded by its store:

  - An array of timers that is retained, with a period of 1000 ms, is written every period at
    32,768. At 65,536 it is past the write limit: the store is `unknown` and reported each
    period, and its start's write takes 5.0 s.
  - A store of 32,768 retained timers is 3.6 MB. It is read back in 0.9 to 1.5 s and matched
    in 7.7 to 9.4 s, at a load average of 12 to 20. This is past the 5000 ms of the default
    `write_limit:`. A warm fresh start then returns `{:error, {:retain, :timeout}}`. A store
    of 327,680 of them, 36 MB, gets the same answer in 5.6 s.
  - The read and the match each have their own `write_limit:`. So a warm start waits for its
    store up to 2 times the limit before it answers. Its read of the forces file before them is
    limited too.
  - A period that is shorter than a write is stretched to the write. The store of 32,768 timers
    with a period of 1000 ms was replaced every 3.5 to 4.4 s.

  A step of an edit is bounded by the idle watchdog:

  - A test step over an array of timers takes 150 ms at 32,768 and 355 ms at 65,536. At
    65,536 it took 384 to 412 ms on a quiet machine. Under load, 1 run took 536 ms, past the
    idle watchdog.
  - Over the instances of a user block, which moves each member, it takes 255 ms at 10,922 and
    576 ms at 21,844. It goes past the idle watchdog from about 20,000.

  A plant past the bound still trips, with its outputs at 0, and the reason names the work in
  which it was met. For example, a test of an edit over 32,768 instances of a block gives
  `{:watchdog, {:idle, 644, {:edit, :test}}}`. A plant that needs more gives more in `idle:`,
  in the `watchdog` of a task or in `write_limit:`.

  ## What logex is not

  > #### Warning {: .warning}
  >
  > Do not use logex for a safety function: logex is not a safety controller. An emergency
  > stop, a guard interlock, a light curtain, a 2-hand control, and burner or pressure
  > protection belong in hardwired circuits or a safety-rated controller. Such a controller is
  > designed and validated to the functional-safety standards that apply. logex makes no
  > claim against them.

  An e-stop that a program reads is a signal that it records. The e-stop that cuts the power
  must be wired to work with logex stopped, crashed or never started. logex is not hard
  real-time: its watchdogs are a backstop, not a guarantee. It is not certified for any
  industrial use.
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

  @typedoc "A runner: its pid, or the name that `start_link/1` registered it under (`name:`)."
  @type runner :: GenServer.server()

  @typedoc "A kind of event that `subscribe/2` names."
  @type kind :: :overlap | :fault | :trip | :restart | :edit | :retain | :forces | :ran | :round

  @typedoc """
  What a subscriber gets, as `{Logex.Runner, runner, event}` (`subscribe/2`). It can be an
  event of the resource, a trip, a restart or a step of an edit. It can also be a failed
  write of the store or the forces file, a warning of the store or the outputs of a round.
  """
  @type event ::
          Runtime.event()
          | {:trip, reason :: term}
          | {:restart, Runtime.mode()}
          | {:edit, :accept | :test | :untest | :assemble | :cancel, Edit.report()}
          | {:retain, {:error, reason :: term} | {:warning, message :: String.t()}}
          | {:forces, {:error, reason :: term}}
          | {:round, now :: non_neg_integer, outputs :: Runtime.values()}

  @typedoc """
  The store of the runner, as `status/1` gives it. It gives `nil` for a runner with no
  `retain:`.
  """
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
  Why a write of a stop failed (`stop/2`): the store's, the forces file's or both, in the order
  in which they were made.
  """
  @type stop_error ::
          {:retain, reason :: term}
          | {:forces, reason :: term}
          | [forces: term, retain: term]

  @typedoc "The status of the runner (`status/1`)."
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

  # Published text: decisions 353, 356, 398 and 400.
  @doc """
  Starts a runner that is linked to the caller. It checks every option in the caller first
  (the moduledoc gives the options). Then it opens every device in the order of the device
  names, reads each 1 time and runs the first round immediately. It returns one of these:

  - `{:ok, pid}`.
  - `{:error, {:io_init, device, reason}}` for a device that cannot be opened. This is the
    state of the plant, not an error of the host. Every device that was opened before is
    closed again, and the runner stops.
  - `{:error, {:retain, reason}}` when the store of a fresh start fails in one of these ways.
    Its write can fail, or go past the write limit (`:timeout`). A cold start can fail to
    make its copy of the store. A warm start can fail to match the store within the write
    limit.
  - `{:error, {:already_started, pid}}` for a name that another process holds. Nothing is
    written.

  `reason` in `:io_init` is one of these:

  - the reason of the adapter's `init/3`
  - the cause of an `init/3` or a first read that raised, threw, exited or gave no result that
    `Logex.IO` gives
  - `{:error, reason}` of a first read that gave one
  - a value that does not fit, or an address of no input point
  - `:timeout` for a device that did not answer within its `open:` limit
  - `{:down, reason}` for a device whose process went down meanwhile

  It raises an `ArgumentError`, an error of the host, in the caller for a wrong option. It
  does the same for a store or a forces file that it cannot use. It also does so for a path
  that another runner of this VM holds.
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

  # Published text: decisions 115, 316, 326, 391, 400, 414, 455, 472 and 494.
  @doc """
  The child spec that a supervisor uses to start a runner. It has `restart: :temporary`, and a
  `shutdown:` that is long enough for the orderly shutdown, at which the runner writes the
  store. The time in milliseconds is this:

  ```text
  devices * (idle + poll) + 2 * write_limit
  ```

  A runner that is given `forces:` gets 2 write limits more, 4 in all. The time is never less
  than 5000 ms, the shutdown of any `GenServer`, so a plant of a few devices keeps that. It is
  never more than 4294967295 ms, the longest that a supervisor waits. `devices` is the number
  of devices that `io:` binds. An `idle:`, a `poll:` or a `write_limit:` that `start_link/1`
  refuses counts as its default. A host that gives its own `shutdown:`, with
  `Supervisor.child_spec/2`, takes its own.

  The time covers these:

  - the 0 and the close of each device, each limited to the idle watchdog plus 1 poll period in
    real time
  - the writer's write in progress, and the write of the store, which have the write limit
    each
  - with `forces:`, the write of a force that is out, waited for up to its limit
  - with `forces:`, the write of the runner's set of forces that an orderly end makes while
    `forces_unread` stands (`stop/2`)

  The shutdown's write takes the retained image out and makes the text of the store in the
  process of the write, within the write limit. So the supervisor waits as long as that write
  can take. A store that is too large to make and write within the limit is cut off at it. It
  is reported as any write past its limit, `{:retain, {:error, :timeout}}`, and the store
  keeps its last write.

  Every write of the store makes its text this way. These include the writes of a trip, a cold
  restart, `start: :cold`, a fresh start with no store file and the period (by the writer).
  So the runner answers again after the write limit.

  Give `write_limit:` more for such a store. For example, 2 arrays of 65,536 retained timers
  took about 15 s on the machine that measured them. With the default limit, a shutdown ends
  at 5 s and reports it. With `write_limit: 30_000`, it writes the store.
  """
  @spec child_spec(keyword) :: Supervisor.child_spec()
  def child_spec(opts),
    do: Map.put(super(opts), :shutdown, Options.shutdown_ms(opts))

  @doc """
  The value at an access path, as `Logex.Runtime.get/2` gives it: `{:ok, value}` or
  `{:error, reason}`.
  """
  @spec get(runner, String.t()) :: {:ok, Runtime.value()} | {:error, String.t()}
  def get(runner, path), do: call(runner, {:get, path})

  @doc """
  The value at an access path, as `Logex.Runtime.get!/2` gives it. It raises an
  `ArgumentError` with the reason.
  """
  @spec get!(runner, String.t()) :: Runtime.value()
  def get!(runner, path), do: call(runner, {:get!, path})

  # Published text: decisions 116, 275, 286, 321, 391, 414, 437, 467, 472, 475, 493, 506
  # and 507.
  @doc """
  Stops the runner. It writes 0 to every output 1 time, through each device, and closes every
  device, in the order of the device names, before it returns. A tripped runner writes no 0
  again. The exception is a device whose adapter did not take the 0 of the trip. `status/1`
  names it. The stop tries it 1 more time and closes it, also if it does not take it.

  The 0 of a device can hang: the 0 of a running runner, or that last 0. The stop then waits
  for the device until its deadline, the idle watchdog plus 1 poll period in real time. Then
  it kills the device, without a close. So a stop returns within that time for each device.

  A `reason` other than `:normal`, `:shutdown` or `{:shutdown, term}` is an abnormal exit, as
  for any `GenServer`.

  Stops that are made at the same time are each answered. The first reason stops the runner.
  Each other stop that named itself to the runner in time gets the runner's answer. A stop
  that another orderly stop ended without that answer gets `:ok`. A stop can find that the
  runner stopped before. It then raises the error for a runner that does not run, as a stop
  of a stopped runner does.

  ## The store

  A runner that is given `retain:` then writes its store, with the resource as the stop found
  it. The zeros and the closes come first, so that no write of the store keeps an output on.
  The stop returns `:ok`, or `{:error, {:retain, reason}}` when the write fails. The runner
  stops in both cases. A runner with no store returns `:ok`.

  A write past its limit, `{:error, {:retain, :timeout}}`, can still take effect when the
  disk answers. So the store is then the old one or the stop's own, unknown. The stop's write
  makes the text of the store within the write limit too. So a store that is too large to
  make within the limit returns `{:error, {:retain, :timeout}}`, and keeps its last write.

  ## The forces file

  The stop waits for a force's write of the forces file that is out, up to the limit of that
  write. It waits after the zeros and the closes, and it answers the callers of that write. A
  stop that comes while `forces_unread` stands then writes the runner's set of forces over
  the file, within the write limit, before the store. So the next start does not bring back
  anything that the HMI did not show. When the write of the forces file fails, the stop
  returns one of these:

  - `{:error, {:forces, reason}}` when that write fails, `:timeout` where it is cut off at its
    limit, and the write of the store did not fail
  - `{:error, [forces: reason, retain: reason]}` when both writes fail or are cut off, in the
    order in which they were made

  The failure of the forces file is also published to the subscribers,
  `{:forces, {:error, reason}}`, as the failure of the store is. A stop publishes it, and so
  does a shutdown by the parent, which makes the same write and has no caller to answer.

  The runner can cut off the last write of a file at its limit, also the write of the stop.
  That file is then held for the stopped runner until that write ends ("A file whose last
  write was cut" in the moduledoc). So a start on the file meanwhile is refused and names it.

  ## A system message

  A stop is a system message. The runner serves it when it reaches it: it never waits for a
  slot, and a suspended runner serves it too. Its caller names itself to the runner first,
  and the runner answers it as it stops. It is a call only in effect, because a call waits on
  a suspended runner for ever. If the clock is down when the store is written, it names no
  time. Then there is no write, the stop returns `{:error, {:retain, {:clock, reason}}}`, and
  the runner stops with the reason of the stop.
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

  # Published text: decisions 262, 275, 277, 287, 360, 390, 391, 412, 418, 440, 445, 461,
  # 465, 466, 485, 490, 502, 517, 527, 528, 600, 669 and 714.
  @doc """
  The status of the runner, a map. Every key is always there.

  - `status`: `:running`, or `:tripped` from a trip until a restart.
  - `now`: the time of the resource.
  - `rounds`: the number of rounds that ran. A round that tripped is not counted.
  - `trip`: the reason of the trip, `nil` while running.
  - `overlaps`: the overlaps of each task (`Logex.Runtime.overlaps/1`).
  - `forces`: every force, by the name of its point, with its value.
  - `forces_unread`: `{path, reason}` where the last start or restart did not read the forces
    file, until a force's or an unforce's write of the file succeeds. No restart reads the
    file meanwhile. It is `nil` where the file was read.
  - `forces_unknown`: the sets that cut writes of the forces file held, which can still take
    effect. They are newest first and each 1 time. It is `[]` where none stands. A later
    write of the file that succeeds or fails clears it. A restart's read of the file does
    not, because a cut write can take effect after the read.
  - `forcing`: the set that the write of the forces file that is out holds. These are the
    forces as they will be when the write succeeds, with the requests that are joined into
    it. It is `nil` when no write is out. So a force that is on its way shows before it is in
    effect.
  - `edit`: the stage of the edit that the runner holds, `:accepted`, `:testing` or
    `:untested`, `nil` for none.
  - `runs`: the longest run of each task against its watchdog, `{ms, watchdog_ms}`, under the
    name of the task or `:none`. It is a run of a timed task, or a round of the continuous
    task. A continuous task that runs no instance times none and is listed at 0.
  - `latest_wake`: the most milliseconds that the runner found itself past the time of its
    wake. The runner takes it at the look of a refresh as at the look of a round, so that its
    own lateness shows. It also takes it at a round made before an overdue wake. A change of
    a device, a force or a step of an edit makes such a round. Beside a trip `{:watchdog,
    {:late, ms}}`, the `ms` of the trip, the time since the runner's last look, can be up to
    1 poll period more.
  - `refresh_gap`: the longest wait between 2 refreshes of the devices, in ms.
  - `unzeroed`: the names, in the order of the device names, of the devices whose outputs are
    not known to be 0 since the trip. It can be a device whose adapter did not take the 0 of
    the trip. Its poll writes the 0 again until the adapter takes one. It can also be a
    device that is down, at the trip or after it, also where it took its 0, until a restart.
    It is `[]` while running.
  - `retain`: `nil` for a runner with no `retain:`. Else it is the store, a map with the keys
    that follow.

  The keys of `retain` are these:

  - `path`: the path of the store, as the host spelled it.
  - `written_at`: the time in the header of the store on disk, so the age of the store. It is
    that of the last write, also a period's after the writer made it. Before a write, it is that
    of the store that the fresh start read. It is a UTC `DateTime` to the second.
  - `failed`: the reason why the last write failed, `nil` where it did not.
  - `dropped`: what the matching of the fresh start dropped, `{path, reason}` in the order of
    the paths, as `Logex.Runtime.start/2` gives it.
  - `copy`: the copy of the store that the fresh start made before its first write,
    `<store>.dropped.<n>`, as the host spelled the store. It is `nil` where the start made no
    copy. A warm start makes one only where it drops something.

    It is also `nil` while the copy is owed: its write failed, and `failed` holds the reason.
    This lasts until a write over the store makes the copy first. `dropped` and `failed` tell
    these 2 `nil` cases apart. After a step of an edit taken while tripped, it is the latest
    copy that was made.
  - `unknown`: the path of the file, as the host spelled it. It is set where the last write
    over the store or its copy ran past its limit and can still take effect. `failed` is then
    `nil`. It stays until a later write succeeds or fails. It is `nil` where no such write
    stands.
  - `warning`: `nil`, except where a warm fresh start found its store written by another
    program than the one that it was given. The cause is a deploy of changed files, or an
    edit tested or assembled online that never reached the files. It is then the message that
    says what differs ("The warning" in the moduledoc). It stays for the life of the runner,
    as `dropped` does, and the runner sends it to each subscription that takes `:retain`
    (`subscribe/2`).
  - `unchecked`: `true` where a warm fresh start read a store of version 3, 2 or 1. Such a
    store holds no digest, so no digest was checked. A store of version 4 that a hand
    relabelled, with its `digest` line taken out, is one of these. Else it is `false`. It
    stays for the life of the runner.
  """
  @spec status(runner) :: status
  def status(runner), do: call(runner, :status)

  # Published text: decisions 324, 472, 474, 493, 507, 528 and 533.
  @doc """
  Subscribes the caller to the events of the runner of the kinds that you name. The runner
  sends each event as `{Logex.Runner, runner, event}`.

  | Kind | Event | Meaning |
  |---|---|---|
  | `:overlap` | `{:overlap, task, missed}` | An event of the resource |
  | `:fault` | `{:fault, task, instance, fault}` | An event of the resource |
  | `:trip` | `{:trip, reason}` | The runner tripped |
  | `:restart` | `{:restart, mode}` | The runner restarted |
  | `:edit` | `{:edit, step, report}` | A step of an edit |
  | `:retain` | `{:retain, {:error, reason}}` | A write of the store failed |
  | `:retain` | `{:retain, {:warning, message}}` | The warning of a fresh start |
  | `:forces` | `{:forces, {:error, reason}}` | A write of the forces file at an orderly end failed |
  | `:ran` | `{:ran, task, instance, now}` | An event of the resource |
  | `:round` | `{:round, now, outputs}` | The output points of a round |

  The default kinds are `:overlap`, `:fault`, `:trip`, `:restart`, `:edit`, `:retain` and
  `:forces`. The runner sends `:ran` and `:round` only where you name them, because a live
  view gets events at thousands a second.

  - A `:round` event follows each round. It also follows a round that was cut after its writes
    began, with the outputs of the devices that its writes reached. So its outputs are what
    the devices took.
  - The warning says that the store was written by another program than the one that the start
    was given (`warning` of `status/1`). No subscriber can exist when the start finds it, so
    the runner sends it as the subscription takes `:retain`, before this function returns. It
    does so for as long as the warning stands, the life of the runner, and 1 time while the
    subscription takes `:retain`. A new `subscribe/2` with `:retain` sends it no more. A
    subscription that removes `:retain` with other kinds and then takes it back gets it again.
    A subscription after `unsubscribe/1` is a new one.
  - The `:forces` event reports a failed or cut write at an orderly end. It is the write of
    the runner's set over a forces file that the runner did not read. This includes a
    shutdown, which has no caller to answer. So an HMI or a log can warn that the next start
    can bring back an old force.

  The runner monitors the subscriber and drops it when it goes down. A new `subscribe/2`
  replaces the kinds. The runner sends the events and never waits for an answer.
  """
  @spec subscribe(runner) :: :ok
  @spec subscribe(runner, [kind]) :: :ok
  def subscribe(runner, kinds \\ @default_kinds),
    do: call(runner, {:subscribe, self(), kinds!(kinds)})

  @doc """
  Stops the events of the runner to the caller.
  """
  @spec unsubscribe(runner) :: :ok
  def unsubscribe(runner), do: call(runner, {:unsubscribe, self()})

  # Published text: decisions 117, 120, 127, 138, 241, 353, 400, 437, 465 and 473.
  @doc """
  Forces an input point, by its name, to `value`, whatever its device says. The force applies
  from the first round after its write succeeds until you unforce it. It stays across a
  restart and, in the forces file, across a crash and a fresh start.

  The runner writes the whole set of forces to the file before `force/3` returns. It returns
  one of these:

  - `:ok`.
  - `{:error, {:forces, reason}}` when the file cannot be written. The force is not taken.
  - `{:error, {:forces, :timeout}}` when the disk did not finish the write within the write
    limit of real time, `write_limit:`.

  The rounds continue meanwhile on the forces as they were. A force that you ask while the
  write of another is out waits behind it, in the order of the requests. logex joins it with
  every request behind it into the next write, and answers it when that write is answered. A
  wrong argument in it is raised immediately, also while a write is out.

  A force that changes what the trigger of an event task reads is a change of it. It makes
  its round immediately, before the function returns.

  These are errors of the host:

  - a runner that is started without `forces:`
  - an output point, or a name that is no input point
  - a value that does not fit

  You can force a located array of input points that you name whole, such as `"zone_t"`. Give
  a list of its shape, in the order of the elements. logex then forces each element as its
  own point. If the shape or any element does not fit, nothing is forced.
  """
  @spec force(runner, String.t(), Runtime.value()) :: :ok | {:error, {:forces, reason :: term}}
  def force(runner, point, value), do: call(runner, {:force, point, value})

  # Published text: decisions 117 and 241.
  @doc """
  Removes the force from an input point, by its name, so that the next round reads the last
  value of its device again. The runner writes the whole set of forces to the file before the
  function returns: `:ok`, or `{:error, {:forces, reason}}`, and then the force is not
  removed. A trigger that reads another value makes its round immediately, as a force does. A
  located array of input points that you name whole unforces every element.
  """
  @spec unforce(runner, String.t()) :: :ok | {:error, {:forces, reason :: term}}
  def unforce(runner, point), do: call(runner, {:unforce, point})

  # Published text: decisions 120 and 127.
  @doc """
  Removes every force, so that each input point goes back to the last value of its device,
  and writes the forces file empty. It returns `:ok`, or `{:error, {:forces, reason}}`, and
  then no force is removed. Each trigger that reads another value makes a separate round
  immediately, in the order of the device names and then of the addresses. Each of these
  rounds reads the triggers before it at their new values and those after it as they were.
  """
  @spec unforce_all(runner) :: :ok | {:error, {:forces, reason :: term}}
  def unforce_all(runner), do: call(runner, :unforce_all)

  # Published text: decisions 139, 141 and 513.
  @doc """
  Accepts `candidate` against the configuration that the runner runs, as
  `Logex.Configuration.Edit.accept/3` does. The time of the accept is the time that the
  runner hands it, the time since its last round. It returns `{:ok, forecast}`, and the
  runner then holds the edit. A second accept supersedes the first. Or it returns `{:error,
  diagnostics}`, and the runner keeps the edit that it held.

  The work of an accept grows with the programs. It runs in the caller's process, on the
  resource that the runner hands it. So the rounds of the runner wait for it only as long as
  for a request. If another step was taken meanwhile, logex does the work again on the
  resource as it is then. `{:edit, :accept, forecast}` goes to the subscribers. Its errors of
  the host are those of `Logex.Configuration.Edit.accept/3`, raised in the caller.

  **Its cost.** It is the cost of `Logex.Configuration.Edit.accept/3`. A write through a tag
  subscript, `move x lane_t[i].pre`, counts as a write of every element that the subscript
  can reach. So a sorter's `var lane_t ton[4096]` with 40 such rungs takes about 0.5 s to
  accept. One of `ton[65536]` with 10 such rungs takes about 4.1 s.

  Each figure is the least of 3 runs on 1 machine. The plant runs on meanwhile, because the
  rounds of the runner wait for no accept. The HMI that asked waits.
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

  # Published text: decision 139.
  @doc """
  Runs the candidate of the edit that the runner holds, from accept or after an untest, as
  `Logex.Configuration.Edit.test/3` does. It runs between 2 rounds, at the time since the
  last round. It returns `{:ok, report}`, and the next round runs the resource that it
  switched. A runner that holds no edit, and a step that its stage refuses, are errors of the
  host.
  """
  @spec test(runner) :: {:ok, Edit.report()}
  def test(runner), do: call(runner, {:edit, :test})

  @doc """
  Runs the original again, from test, as `Logex.Configuration.Edit.untest/3` does, at the time
  since the last round, as `test/1` does. It returns `{:ok, report}`.
  """
  @spec untest(runner) :: {:ok, Edit.report()}
  def untest(runner), do: call(runner, {:edit, :untest})

  @doc """
  Keeps the candidate, from test, and ends the edit, as `Logex.Configuration.Edit.assemble/2`
  does. It returns `{:ok, report}`, and from then the runner runs the candidate.
  """
  @spec assemble(runner) :: {:ok, Edit.report()}
  def assemble(runner), do: call(runner, {:edit, :assemble})

  @doc """
  Keeps the original and ends the edit, from accept or after an untest, as
  `Logex.Configuration.Edit.cancel/2` does. It returns `{:ok, report}`.
  """
  @spec cancel(runner) :: {:ok, Edit.report()}
  def cancel(runner), do: call(runner, {:edit, :cancel})

  # Published text: decisions 113, 127, 133, 136, 142, 271, 273, 291, 317, 353, 354, 390,
  # 394, 398, 400, 439, 445, 468, 490, 500, 502 and 512.
  @doc """
  Starts a tripped runner again, `:cold` or `:warm`. A warm restart keeps what each program
  retains, in memory. A retained timer goes on from its value. The time between its last scan
  and the restart does not count, so the time that the runner stood tripped does not count
  (`Logex.Runtime.restart/2`).

  A restart does these things:

  - It releases every device's latch and reads every device 1 time, as a start reads it. It
    opens again each device that went down or does not answer its release. Each device is read
    or opened within its `open:` limit.
  - It restarts the resource (`Logex.Runtime.restart/2`), which keeps the input image and puts
    every other global back to its initial value. A warm restart also keeps the retained
    globals.
  - It sends `{:restart, mode}` to the subscribers.
  - It runs the first round immediately, on what was read, before it returns. The clock does
    not count the time during which the runner was stopped, so the elapsed time of that round
    is 0. Every device is heard at the release, because each answered the restart's read. So
    the look of the first round finds none unheard for the time that the runner stood
    tripped. It does not count that time as the runner's lateness.

  It returns one of these:

  - `:ok`.
  - `{:error, {:io_init, device, reason}}` for the first device, in the order of the device
    names, that cannot be opened or whose read fails. The runner stays tripped with its first
    reason, and every device that answers is written 0 again.
  - `{:error, {:clock, cause}}` while the clock of the runner still answers no time. The runner
    stays tripped.
  - `{:error, {:retain, reason}}` when the write of a cold restart fails ("The store").

  A restart of a runner that runs is an error of the host. logex decides this when the
  restart arrives. So a restart that is asked while the runner runs is refused, also when a
  trip is served before it.

  A trip refuses every restart that reached the runner before it. Such a restart can wait in
  the mailbox or in the queue. It can also wait for a write of the forces file, behind a
  restart whose first round meets the trip. The trip stands until a restart that is asked
  after it. A restart asked while the runner runs waits for no write of the forces file: it
  is raised immediately.

  ## The forces file

  The restart reads the forces file again first, as every start does. A force that it cannot
  take is raised here, and the runner stays tripped.

  A read can fail: the disk did not finish it within the write limit, or the file system
  refuses it. Then the runner keeps the forces that it holds, and the restart continues.
  `status/1` names the file in `forces_unread`. While `forces_unread` stands, a restart keeps
  the forces that the runner holds and reads none from the file. A force's or an unforce's
  write then writes the runner's set over the file.

  A restart can come while a force's write of the file is out. It then waits for that write
  first, up to its limit, and the callers of the write are answered. Then it reads the file
  as the write left it.

  A write that was cut at its limit leaves the set that it held named in `forces_unknown`.
  This stays through the read of the restart, until a later write of the file ends. The
  runner is not held up while the restart waits: it answers `status/1`, tripped with the force
  in `forcing`, and every other request. This function returns after the write ends and the
  restart is made ("While a write is out" in the moduledoc).

  ## The store

  A cold restart of a runner given `retain:` then writes its store, with the resource as it
  restarts it. It does this before it releases or reads any device. So a crash directly after
  it brings back nothing that it discarded.

  - A write that fails returns `{:error, {:retain, reason}}`. The runner stays tripped as it
    was, the store stays as it was, every output is still 0 and no device is released or read.
  - A cold restart that a device then refuses writes the store back. It writes after the
    zeros of the refusal, with the values that the runner still holds. So the refusal changes
    nothing on disk or in memory. A write back that fails is reported as any failed write,
    and the restart returns the device's reason.

  A warm restart writes no store.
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
