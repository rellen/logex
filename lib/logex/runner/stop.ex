defmodule Logex.Runner.Stop do
  @moduledoc false

  # Decision 515 (d), RV-25: a runner's end, as `Logex.Runner.terminate/2` makes it.
  # Internal.
  # An orderly end writes the forces file where it stands unread and the store, tells the
  # callers of `stop/2` how the writes went, and gives the files up only where every write
  # of them has ended (decisions 116, 275, 472 and 475).

  alias Logex.Runner.{Events, Forces, Paths, Store, Writer}

  # Decisions 316, 327 and 328: the reasons that write the store, and since decision 472
  # the forces file where it stands unread; the clock gone and every other reason, a
  # crash's, write none (decision 292).
  def orderly?({:shutdown, {:clock, _reason}}), do: false
  def orderly?(:normal), do: true
  def orderly?(:shutdown), do: true
  def orderly?({:shutdown, _term}), do: true
  def orderly?(_crash), do: false

  # Decision 472 (RV-18): an orderly end while `forces_unread` stands writes the runner's
  # own set over the file, within the write limit, taken as any write of the file is.
  # Decision 493 (RV-19): a write of it that fails or is cut is published to the
  # subscribers, `{:forces, {:error, reason}}`, as the store's is, whatever the end, so
  # that a shutdown, which no caller waits on, tells it too, an HMI or a log warning that
  # the next start may bring back an old force; a stop/2 answers it besides
  # (stop_answer/2).
  def forces_kept(true, %{forces_unread: {_path, _reason}} = state) do
    text = Forces.file_text(state.forces, state.types)

    Writer.written(state.forces_at, text, state.write_limit)
    |> Forces.taken(state.forces, [], state)
    |> forces_told()
  end

  def forces_kept(_orderly, state), do: {:ok, state}

  defp forces_told({:ok, _state} = kept), do: kept

  defp forces_told({{:error, {:forces, reason}}, state} = failed) do
    _ = Events.published(state, [{:forces, {:error, reason}}])
    failed
  end

  # Decision 475 (RV-18): the groups of files whose last write was cut at its limit and may
  # yet land: the forces file's, a force's write cut (`forces_cut`), and the store's, a
  # write of it or its copy unknown (decision 391), the period's among them where its
  # writer was stopped in it.
  def cut_groups(state), do: forces_group(state) ++ store_group(state)

  defp forces_group(%{forces_cut: true}), do: [:forces]
  defp forces_group(_state), do: []

  defp store_group(%{retain: %{unknown: at}}) when is_binary(at), do: [:retain]
  defp store_group(_state), do: []

  # Each file of a group cut handed to a holder of logex's own, which holds it until every
  # call of the file system the cut write made has been answered, and every other file
  # given up at once (decision 356).
  def ended_files(files, groups) do
    cut = for {_at, role} = file <- files, group_of(role) in groups, do: file
    Paths.held_on(cut, self(), held_path(cut))
    Paths.release(files -- cut, self())
  end

  defp group_of(:forces), do: :forces
  defp group_of({:tmp, :forces}), do: :forces
  defp group_of(_store), do: :retain

  defp held_path([{at, _role} | _rest]), do: at
  defp held_path([]), do: nil

  def stoppers(named) do
    receive do
      {Logex.Runner, :stopping, pid, ref} -> stoppers([{pid, ref} | named])
    after
      0 -> named
    end
  end

  def answered_stop([], reason, _forced, state), do: shut_down(reason, state)

  def answered_stop(stoppers, _reason, forced, state) do
    {reply, state} = stop_written(state)
    reply = stop_answer(reply, forced)
    for {pid, ref} <- stoppers, do: send(pid, {ref, reply})
    state
  end

  # Decision 472 (RV-18): the stop's answer the store's write's, and where that landed the
  # forces file's, `{:error, {:forces, reason}}`; and since decision 493 (RV-19) where both
  # fail or are cut, both in one error, `{:error, [forces: reason, retain: reason]}`, in
  # the order they were written (decision 506: the list and its order), where it answered
  # the store's alone and the forces file's failure went untold.
  defp stop_answer(:ok, forced), do: forced
  defp stop_answer(failed, :ok), do: failed

  defp stop_answer({:error, {:retain, stored}}, {:error, {:forces, forced}}),
    do: {:error, [forces: forced, retain: stored]}

  # c1-runner-rounds-5, c2-runner-persist-2 (RV-4): a clock gone as the stop writes names
  # no time, so the stop's write is none, answered as a write that failed, the runner
  # stopped by its stop's reason all the same, where the clock's exit escaped to the caller.
  defp stop_written(state) do
    Store.kept_store(state, state.runtime, :end)
  catch
    :exit, {:shutdown, {:clock, reason}} -> {{:error, {:retain, {:clock, reason}}}, state}
  end

  # Decisions 316, 327 and 328: every orderly exit writes the store as stop/2 does, a
  # parent's `:normal`, `:shutdown` or `{:shutdown, term}` and a `GenServer.stop/3` with
  # one of them from any process, told by its reason alone; the clock gone, which stops
  # the runner as a shutdown of its own, and every other reason, a crash's, write none
  # (decision 292), as a kill, which runs no terminate/2, does. A clock that goes down
  # while the shutdown writes names no time, so that write is none too. A runner whose
  # devices cannot be opened never reaches here: its init/1 gives `{:error, reason}`, on
  # which a GenServer calls no terminate/2, so it writes nothing.
  defp shut_down(reason, state), do: shut(orderly?(reason), state)

  defp shut(false, state), do: state

  defp shut(true, state) do
    {_written, state} = Store.kept_store(state, state.runtime, :end)
    state
  catch
    :exit, {:shutdown, {:clock, _reason}} -> state
  end
end
