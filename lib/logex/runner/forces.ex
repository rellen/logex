defmodule Logex.Runner.Forces do
  @moduledoc false

  # Decision 515 (d), RV-25: the forces file. Internal.
  # A force's write made off the runner's path, joined with those asked behind it, and
  # taken as it lands or is cut (decisions 437 and 465); and the file read, line by line,
  # at a start and a restart (decisions 127 and 390).

  alias Logex.{Declarations, Runtime}
  alias Logex.Runner.{Files, Forcing, Requests, Writer}

  def forces_at_restart(%{file: nil}), do: {%{}, nil}

  # Decision 445 (RV-16): while `forces_unread` stands, the file not the runner's set since
  # a start or a restart could not read it, a restart keeps the forces the runner holds and
  # takes none from the file, the file named still, so that no force comes back that the
  # HMI was not showing; the next write of the file, a force's or an unforce's, writes the
  # runner's set over it (taken/4) and names it no more. Where a fresh start could not read
  # the file and started with none, the file's forces stay its own, never the runner's.
  def forces_at_restart(%{forces_unread: {_path, _reason} = unread} = state),
    do: {state.forces, unread}

  def forces_at_restart(%{forces_at: path} = state),
    do:
      forces_text(
        Writer.within(fn -> :file.read_file(path, [:raw]) end, state.write_limit),
        state
      )

  # The forces a restart takes and the file it could not read, nil where it read it or
  # found none: a read made, the file's forces; a file that does not exist, none; and a
  # read that failed, the forces the runner holds (decision 390). A read made takes the
  # file's whatever the runner held, the file being what is forced at each start
  # (decision 127); since decision 445 a restart reads it only where the last start or
  # restart read it, `forces_unread` nil, so that after a fresh start that could not read
  # it no restart takes the forces the file held then, which RV-11's review found.
  defp forces_text({:ok, _text} = read, state), do: {forces_read(read, state.file, state), nil}
  defp forces_text({:error, :enoent}, _state), do: {%{}, nil}
  defp forces_text({:error, reason}, state), do: {state.forces, {state.file, reason}}

  # Each change applied to the set, and the input points whose reading it may change,
  # every one forced before an unforce_all's among them.
  defp changed({:put, forces}, set), do: {Map.merge(set, forces), Map.keys(forces)}
  defp changed({:drop, names}, set), do: {Map.drop(set, names), names}
  defp changed(:clear, set), do: {%{}, Map.keys(set)}

  # The forces file, written whole: one force a line, `name value`, in name order, to a file
  # beside it, flushed to the disk and renamed over it, so that a crash at any moment leaves
  # the old set or the new (decision 127); a write that fails leaves the file as it was, and
  # since decision 353 one not made within the runner's write limit of real time, since
  # decision 400 `write_limit:`, fails, `:timeout`, the runner answering on. Decision 437
  # (RV-16): the write begun in a process of its own (`Logex.Runner.Writer.begun/2`),
  # and the rounds run on while it is
  # out, so that the logic keeps the plant under control on a slow disk, every force read
  # as it was until the write lands: the runner takes its answer as a message, or cuts it
  # at the write limit of real time, counted from before its process is made as every
  # write's is (decision 414), its end the millisecond at or after it, so that the write
  # is given its whole limit, a timer of the VM's own, never the runner's clock, and the
  # caller waits for it as it did while the runner waited (forces_landed/2). Every device
  # is refreshed by the rounds and the waits as ever meanwhile, so that the write needs
  # none of decision 400's renewals, and no time of the disk's is any request's.
  # RV-18's review, finding 8: each change's points gathered in a list of lists, flattened
  # once, so that joining n changes costs in proportion to n, where each change's points
  # were appended to every point before them, a cost in n squared.
  def writing(asked, %{forces_at: path, types: types} = state) do
    {forces, names} =
      Enum.reduce(asked, {state.forces, []}, fn {_from, change}, {set, names} ->
        {set, more} = changed(change, set)
        {set, [more | names]}
      end)

    names = names |> List.flatten() |> Enum.uniq()
    text = file_text(forces, types)

    until = div(System.monotonic_time(:microsecond) + 1000 * state.write_limit + 999, 1000)
    {_pid, ref} = write = Writer.begun(path, text)
    timer = Process.send_after(self(), {Writer, :forces_late, ref}, until, abs: true)

    %{
      state
      | writing: %{
          write: write,
          timer: timer,
          until: until,
          froms: for({from, _change} <- asked, do: from),
          forces: forces,
          names: names
        }
    }
  end

  # The forces file's text: one force a line, `name value`, in name order (decision 140).
  def file_text(forces, types),
    do:
      IO.iodata_to_binary(
        for(
          {name, value} <- Enum.sort(forces),
          do: [name, ?\s, spelled_force(Map.fetch!(types, name), value), ?\n]
        )
      )

  # Decision 437 (RV-16): the write's answer taken, or the write cut at its limit, and the
  # force taken or not as the answer says (taken/4), its caller answered, the triggers it
  # changed each making its round first (kicked/1), so that a force is in effect from the
  # first round after its write lands and in none before, the file holding it first
  # (decision 117); and since decision 465 (RV-18) every request that waited behind it
  # joined into the next write. A trip and an edit's step made while it was out leave it
  # as it was: the set it wrote, built on the forces the runner held as it was begun,
  # becomes the runner's set as it lands, or not, as its answer says, so that the file and
  # the forces in effect agree; and since decision 468 (RV-18) a restart waits for it
  # before it reads the file, where the write then landed over what the restart had read,
  # since decision 500 (RV-19) off the runner's path, the restarts that waited made once
  # its answer is taken and before the requests behind it are joined (restarts_made/1).
  def forces_landed(result, state),
    do: forces_joined(restarts_made(forces_taken(result, state)))

  defp forces_taken(result, %{writing: writing} = state) do
    _ = Process.cancel_timer(writing.timer)
    {reply, state} = taken(result, writing.forces, writing.names, %{state | writing: nil})
    state = Requests.kicked(state)
    for from <- writing.froms, do: GenServer.reply(from, reply)
    state
  end

  # Decision 468 (RV-18): a restart asked while a write of the forces file is out waits
  # for that write, to its own limit, which began before the restart, before it reads the
  # file, so that the HMI never shows a force the restart read that the write then takes
  # away, nor misses one the write was landing: the write's answer taken as any, its
  # callers answered, and the restart reads the file the write left. A write cut at its
  # limit leaves what decisions 391 and 475 say: its set unknown, which since decision 502
  # (RV-19) the restart's read of the file leaves so, and the file held by the runner
  # until the cut write's call has ended. Since decision 500 (RV-19) the wait is off the
  # runner's path: each restart that waited, in the order asked, is taken once the write's
  # answer has been, as the runner took it from its mailbox when the wait was its own, and
  # judged then (decision 508): the first, the runner tripped, made, its forces file or
  # its clock refusing it as any, and one after it that finds the runner running refused
  # as any restart of a running runner is (decision 133), one that finds it still tripped,
  # the restart before it refused, made in turn; the requests that waited behind the
  # write, one asked during the wait among them, are joined into the next write once
  # every restart is answered, on the set they leave (decision 509: the restart reads the
  # file the write it waited for left, the requests behind it written after). Each
  # restart still waiting stays in `restarting` while the one before it is made, so that
  # a trip that restart's first round meets refuses it, a restart asked before that trip,
  # as decision 354 refuses one in the mailbox (refused_waiting/1), where judged after it
  # it found the runner tripped again and cleared a trip it was asked before (RV-19's
  # review, finding 1). A trip meanwhile leaves the write as it is, as ever; an edit's
  # step meanwhile is served at once, the restart made on the resource it leaves, and a
  # trip's notice changes nothing, the runner tripped already (decision 518); and a
  # stop meanwhile answers each restart as one to a runner that is not running, as the
  # requests behind the write are (decision 467).
  defp restarts_made(%{restarting: []} = state), do: state

  defp restarts_made(%{restarting: [{from, mode} | waiting]} = state) do
    {reply, state} =
      Requests.served({:restart, mode, state.status}, %{state | restarting: waiting})

    GenServer.reply(from, reply)
    restarts_made(state)
  end

  # Decision 465 (RV-18): every request that waited behind the write, joined into the
  # next, begun on the set the write left, each caller answered when that write is, the
  # same answer to each; one a forced trigger's round served as the write landed among
  # them, behind the ones that came first. A write begun meanwhile, where none waited,
  # holds the requests behind it in turn.
  def forces_joined(%{writing: nil} = state), do: joined(:queue.to_list(state.behind), state)
  def forces_joined(state), do: state

  defp joined([], state), do: state
  defp joined(asked, state), do: writing(asked, %{state | behind: :queue.new()})

  # Decision 437 (RV-16): a runner that stops while a force's write is out waits for it to
  # its own limit, which began before the stop, and answers its caller as the write ends,
  # so that no write it answered as landed or failed is still out as it gives the file up
  # (decision 356); one it cuts at the limit may still land once the disk answers, as any
  # cut write may (decision 391), and since decision 475 (RV-18) the runner's claim on the
  # file is held until that write's call of the file system has ended (ended_files/2),
  # where the file was given up with the write still out and the next runner on it knew
  # nothing of it. The forces' requests that waited behind it are answered as to a runner
  # that is not running, as the requests waiting for the share's slot are (decision 467).
  def forces_ended(%{writing: nil} = state), do: state

  def forces_ended(%{writing: writing} = state) do
    result = Writer.awaited(writing.write, writing.until)
    {reply, state} = taken(result, writing.forces, writing.names, %{state | writing: nil})
    for from <- writing.froms, do: GenServer.reply(from, reply)
    state
  end

  # Decision 391 (RV-11): a force's write past its limit may yet land once the disk
  # answers, the file the old set or the new: `status/1` names the set it held,
  # `forces_unknown`, the force not taken, until a later write of the file lands or fails,
  # since decision 502 (RV-19) a restart's read leaving it so; one that failed changed
  # nothing, and is known.
  # Decision 475 (RV-18): a write cut at its limit, its process killed, leaves the file's
  # claim to be held at the runner's end until its calls have ended (`forces_cut`); a
  # later write that ends by itself, landed or failed, has had every call of the file
  # system made before its own answered, the cut one's among them, and clears it.
  # Decision 600 (RV-34): every cut write's set is one the file may hold, so each is named,
  # `forces_unknown` the list of them, newest first and each once, where a second cut
  # write's set took the place of the first's, which the disk could still land.
  def taken({:error, :timeout}, forces, _names, state),
    do:
      {{:error, {:forces, :timeout}},
       %{
         state
         | forces_unknown: [forces | List.delete(state.forces_unknown, forces)],
           forces_cut: true
       }}

  def taken({:error, reason}, _forces, _names, state),
    do: {{:error, {:forces, reason}}, %{state | forces_unknown: [], forces_cut: false}}

  def taken(:ok, forces, names, state) do
    before = Enum.map(names, &seen(&1, state))
    unforced = Enum.reject(names, &Map.has_key?(forces, &1))

    # Decisions 390 and 391: the file written whole, the runner's set, reported unread or
    # unknown no more.
    state = %{
      state
      | forces: forces,
        forces_unread: nil,
        forces_unknown: [],
        forces_cut: false,
        pending: Enum.into(Map.take(state.values, unforced), state.pending)
    }

    after_ = Enum.map(names, &seen(&1, state))

    kick =
      for(
        {name, was, is} <- Enum.zip([names, before, after_]),
        was != is and MapSet.member?(state.triggers, name),
        do: name
      )
      |> Enum.sort_by(&Map.fetch!(state.places, &1))

    # Each trigger to be kicked read at its new value only from its own round on.
    {:ok, %{state | kick: kick, pending: Map.drop(state.pending, kick)}}
  end

  # What the next round reads at an input point: its force, else its device's change not
  # yet taken, else the input image.
  defp seen(name, %{forces: forces, pending: pending, runtime: runtime}),
    do:
      Map.get_lazy(forces, name, fn ->
        Map.get_lazy(pending, name, fn -> Runtime.get!(runtime, name) end)
      end)

  # The forces file read at a start, `start_link/1`'s in the caller and `restart/2`'s
  # (decision 127): a file that does not exist is no force; a line that is no force, a
  # point forced twice, and a force the configuration cannot take are the host's
  # mistakes, every one named, a line each, the runner not started or left tripped. Since
  # RV-4's review the start's read is raw and limited as the restart's is (decision 353),
  # so that a FIFO or a stalled disk in its place holds neither the caller for ever nor,
  # through the VM's file server, every other process's file calls. Decision 390 (RV-11):
  # a read that fails, one not made within the write limit (decision 400) or one the
  # file system refuses, a directory or a file it may not read in the file's place,
  # starts the runner with no force, the file it could not read reported in `status/1`,
  # `forces_unread`, where the start was refused as the host's mistake; and so does a
  # look at it for a link that the disk does not answer in time, its read then not made.
  # A link it is stays the host's mistake (RV-5).
  def forces_looked(nil, nil, _ms), do: :ok

  def forces_looked(given, at, ms),
    do: looked(Writer.read(fn -> :file.read_link_info(at, [:raw]) end, ms), given)

  defp looked({:error, :timeout}, _given), do: {:unread, :timeout}
  defp looked(info, given), do: Files.link!(info, given, :forces)

  def read_forces(_looked, nil, nil, _points, _ms), do: {%{}, nil}
  def read_forces({:unread, reason}, path, _at, _points, _ms), do: {%{}, {path, reason}}

  def read_forces(:ok, path, at, points, ms),
    do: start_forces(Writer.read(fn -> :file.read_file(at, [:raw]) end, ms), path, points)

  defp start_forces({:ok, _text} = read, path, points), do: {forces_read(read, path, points), nil}
  defp start_forces({:error, :enoent}, _path, _points), do: {%{}, nil}
  defp start_forces({:error, reason}, path, _points), do: {%{}, {path, reason}}

  # A read past its limit told with the limit, for its refusal's words (decision 400).
  def timed_out({:error, :timeout}, ms), do: {:error, {:timeout, ms}}
  def timed_out(read, _ms), do: read

  # Since RV-5 the refusal bounded and printable as the store's is (`Logex.Refusal`,
  # b3-store-image-11): its first 50 problems and then their count, each text of the file
  # it quotes at most 60 bytes and printable.
  defp forces_read({:ok, text}, path, points) do
    {forces, _lines, problems} =
      text
      |> forces_lines()
      |> unended()
      |> Enum.with_index(1)
      |> Enum.reduce({%{}, %{}, []}, &force_line(&1, &2, points))

    forces_taken(Enum.reverse(problems), path, forces)
  end

  # Decision 410 (RV-13): the file's lines end with LF, CRLF or a lone CR alike, as B8 has
  # the source's and a configuration file's readers read them and as the store's are
  # (`Logex.Retain`), so that `hz 1.5` saved with CRLF line ends forces 1.5, where M5-11's
  # review read the carriage return after its value as no force; the runner writes LF.
  defp forces_lines(text), do: String.split(text, ["\r\n", "\r", "\n"])

  # The text after the last line end, empty in a file the runner wrote, is no line.
  defp unended(lines), do: unended(List.last(lines), lines)
  defp unended("", lines), do: Enum.drop(lines, -1)
  defp unended(_last, lines), do: lines

  # A line holding a byte no forces file holds, a tab, any other control byte or one past
  # ASCII, is no force (RV-5), told before its name is read, so that a refusal quotes no
  # such byte raw; a tab after a value was no force before (M5-11's review), quoted as it
  # is. A carriage return ends a line since decision 410, so no line holds one.
  defp force_line({text, line}, acc, points),
    do: force_text(Logex.Refusal.unprintable(text), {text, line}, acc, points)

  defp force_text(:nomatch, {text, line}, acc, points),
    do: force_read(parsed(String.split(text, " ")), text, line, acc, points)

  defp force_text(_byte, {text, line}, acc, _points), do: force_read(:error, text, line, acc, nil)

  # M5-10 (decision 156): a value is one number, and since decision 218 any number the
  # lexer reads as one literal, decision 149's forms among them, `37.50`, `3.75e1`, `16#ff`
  # or `1_000`, for a real point and since decision 226 for every point.
  # The value is the number's text and nothing else, so a comment or a tab the lexer would
  # pass over, `1//c` or `1\t`, is no force, as before decision 218 (M5-11's review). Since
  # decision 241 a located array of input points is forced whole on one line, its name and
  # then one value an element in the elements' order, each separated by one space,
  # `zone_t 20.0 21.5 …`, which the runner keeps, and writes back, element by element.
  defp parsed([name, value]), do: one_value(value(value), name)
  defp parsed([name, _, _ | _] = parts), do: values(Enum.map(tl(parts), &value/1), name, [])
  defp parsed(_parts), do: :error

  defp one_value({:ok, number}, name), do: {:ok, name, number}
  defp one_value(:error, _name), do: :error

  defp values([], name, numbers), do: {:ok, name, {:list, Enum.reverse(numbers)}}
  defp values([{:ok, number} | rest], name, numbers), do: values(rest, name, [number | numbers])
  defp values([:error | _rest], _name, _numbers), do: :error

  defp value(text), do: Logex.Retain.number(text)

  defp no_force,
    do: "is no force: a line holds an input point's name and its value, as `eye_1 1`"

  defp force_read(:error, text, line, {forces, lines, problems}, _points),
    do: {forces, lines, [{line, Logex.Refusal.quoted(text) <> " " <> no_force()} | problems]}

  # A line of several values naming no located array is no force, as before decision 241,
  # and an array of output points is told what it is.
  defp force_read({:ok, name, {:list, _}}, text, line, {forces, lines, problems}, points)
       when not is_map_key(points.located, name),
       do: {forces, lines, [{line, Logex.Refusal.quoted(text) <> " " <> no_force()} | problems]}

  defp force_read({:ok, name, value}, text, line, acc, points) do
    name = Forcing.by_value(name, points)

    read_point(
      Forcing.input(name, Logex.Refusal.shown(name), points),
      {name, value, text},
      line,
      acc
    )
  end

  # A line's point: an input point's, or, since decision 241, each element of a located
  # array of input points named whole; a line with more than one value names such an array.
  defp read_point({:ok, _type}, {_name, {:list, _}, text}, line, {forces, lines, problems}),
    do: {forces, lines, [{line, Logex.Refusal.quoted(text) <> " " <> no_force()} | problems]}

  # Since the review of RV-10 a point forced twice is told by its name as the later line
  # writes it, `temps[003]`, where until then by its point's (decision 384).
  defp read_point({:ok, _type} = point, {name, value, text}, line, acc),
    do:
      once(
        as_written(first_line([name], acc), text),
        [name],
        line,
        acc,
        force_problem(point, name, value, written(text))
      )

  defp read_point({:array, {_type, _dims, names}} = point, {name, value, text}, line, acc),
    do:
      once(
        first_line(names, acc),
        names,
        line,
        acc,
        force_problem(point, name, value, written(text))
      )

  # A name that is no input point is told so alone, and forces nothing that a later line
  # could be told it forces again: since RV-34's second host lane's review a second
  # `nope 1` is told that `nope` is no input point and not that it is forced on line 1
  # already, which forced nothing, where both were told since decision 600, and that
  # alone before it (decision 659).
  defp read_point({:error, message}, _point, line, {forces, lines, problems}),
    do: {forces, lines, [{line, message} | problems]}

  # M5-14's review: each value as the line writes it, after its name, which a misfit
  # quotes as decision 202 quotes a literal, `2#10` and `1.0e-400` as written, and since
  # decision 255 beside the value read where that differs.
  defp written(text), do: tl(String.split(text, " "))

  # A point forced on an earlier line, the first of the line's points that is.
  defp first_line(names, {_forces, lines, _problems}),
    do: Enum.find_value(names, &forced_on(&1, Map.fetch(lines, &1)))

  defp forced_on(name, {:ok, line}), do: {name, line}
  defp forced_on(_name, :error), do: nil

  defp as_written(nil, _text), do: nil
  defp as_written({_name, first}, text), do: {hd(String.split(text, " ")), first}

  # Decision 600 (RV-34): each problem of a line told, a point forced on an earlier line
  # first and then what its value or its name has against it, `zone_t[4] 1.0e39` after
  # `zone_t 1 2 3` told that `zone_t[4]` is forced on line 1 already and that 1.0e39 does
  # not fit, where the line forced already was told alone; a line that names several
  # points forced earlier names the first of them, as before (decision 658).
  defp once({name, first}, _names, line, {forces, lines, problems}, problem),
    do:
      {forces, lines,
       also_told(problem, line, [
         {line, "#{quoted(Logex.Refusal.shown(name))} is forced on line #{first} already"}
         | problems
       ])}

  defp once(nil, names, line, {forces, lines, problems}, problem),
    do:
      taken_from_file(
        problem,
        line,
        {forces, Enum.reduce(names, lines, &Map.put_new(&2, &1, line)), problems}
      )

  # Decision 218: a real point's line holds any number that is a value of its type, held
  # at its nearest, as `force/3` holds one, `fan_hz 37.50` as 37.5 and `big 3` as 3.0, the
  # next force or unforce writing the file again in the runner's spelling; and since
  # decision 226 so does an integer or bool point's, any integer the lexer reads as one
  # literal, `eye_1 01` as 1 and `level 16#ff` as 255, held to its type, one outside it
  # refused and a real told it does not fit, the next force writing it in plain decimal.
  defp force_problem({:ok, type}, name, value, [spelling]) when type in [:real, :lreal],
    do: real_force(Declarations.fits?(type, value), name, type, {value, spelling})

  defp force_problem({:ok, type}, name, value, [spelling]),
    do: fitting_force(Declarations.fits?(type, value), name, type, {value, spelling})

  # Decision 241: a whole array's line holds one value an element, each judged as its
  # point's, every misfit a line, ten and then a count.
  defp force_problem({:array, {type, dims, names}}, name, {:list, values}, spellings)
       when length(values) == length(names) do
    misfits =
      [names, values, spellings]
      |> Enum.zip()
      |> Enum.reject(fn {_element, v, _spelling} -> Declarations.fits?(type, v) end)
      |> Enum.map(fn {element, v, spelling} -> misfit_read(element, type, {v, spelling}) end)
      |> Logex.Array.capped(
        &Forcing.more_misfits(Logex.Refusal.shown(name), {:array, type, dims}, &1)
      )

    whole_force(misfits, names, Enum.map(values, &Forcing.forced(type, &1)))
  end

  defp force_problem({:array, {type, dims, names}}, name, value, _spellings),
    do: [
      "#{quoted(Logex.Refusal.shown(name))} is #{Declarations.a_type({:array, type, dims})}, " <>
        "forced whole on one line, " <>
        "its name and then #{length(names)} values in the elements' order: the line holds " <>
        "#{count_of(value)}"
    ]

  defp whole_force([], names, values), do: {:take, Enum.zip(names, values)}
  defp whole_force(misfits, _names, _values), do: misfits

  defp count_of({:list, values}), do: "#{length(values)}"
  defp count_of(_one), do: "1"

  defp real_force(true, name, type, {value, _}),
    do: {:take, [{name, Forcing.forced(type, value)}]}

  defp real_force(false, name, type, read), do: [misfit_read(name, type, read)]

  defp fitting_force(true, name, _type, {value, _}), do: {:take, [{name, value}]}

  defp fitting_force(false, name, type, read), do: [misfit_read(name, type, read)]

  # Decision 255: a forces file's misfit quoted as its line writes it and as it is read,
  # "got: 16#ffffffff, which is 4294967295", once where the two are one text, `37.5` at an
  # int point, as a line that holds no number is quoted as written, "is no force".
  # Since RV-5's review the name, the spelling and the value read each told as the file's
  # text is, at most 60 bytes (`Logex.Refusal.shown/1`), where a long one was told whole.
  defp misfit_read(name, type, {value, spelling}),
    do:
      Forcing.misfit_written(
        Logex.Refusal.shown(name),
        type,
        written_and_read(spelling, Logex.Lexer.inspected(value))
      )

  defp written_and_read(same, same), do: Logex.Refusal.shown(same)

  defp written_and_read(spelling, read),
    do: "#{Logex.Refusal.shown(spelling)}, which is #{Logex.Refusal.shown(read)}"

  defp also_told({:take, _taken}, _line, problems), do: problems
  defp also_told(more, line, problems), do: Enum.reduce(more, problems, &[{line, &1} | &2])

  defp taken_from_file({:take, taken}, _line, {forces, lines, problems}),
    do: {Enum.into(taken, forces), lines, problems}

  defp taken_from_file(misfits, line, {forces, lines, problems}),
    do: {forces, lines, Enum.reduce(misfits, problems, &[{line, &1} | &2])}

  defp forces_taken([], _path, forces), do: forces

  defp forces_taken(problems, path, _forces),
    do: raise(ArgumentError, Logex.Refusal.of(problems, path))

  # M5-10 (decision 156): a real's value in the shortest text that reads back to it, a
  # single's for a `real`, `0.1` and never `0.10000000149011612`.
  defp spelled_force(type, value) when type in [:real, :lreal],
    do: Logex.Real.spelled(type, value)

  defp spelled_force(_type, value), do: Integer.to_string(value)

  # RV-33's review (F2): a word a refusal writes in backquotes itself, through the cut
  # (decision 613, `Logex.Lexer.quoted/1`).
  defp quoted(word), do: Logex.Lexer.quoted(word)
end
