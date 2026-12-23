defmodule Logex.ApiContract.Helper do
  @moduledoc """
  What more than one of the contract walks uses (`api_contract_test.exs` names them): the
  draws, the oracles' parts, the reach's records and the tables, each a clause or a draw
  as in the walks. It is loaded by each walk that uses it with `Code.require_file/2`,
  and its name ends in `_helper.exs`, so that `mix test` neither loads it as a test file
  nor warns of it.
  """

  import ExUnit.Assertions
  alias Logex.Scan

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
  @bit_widths %{byte: 8, word: 16, dword: 32, lword: 64}

  # Each width's range from IEC's footnotes c and d.
  def width_range(type), do: width_range_of(Map.fetch!(@widths, type))
  def width_range_of({:signed, n}), do: -Integer.pow(2, n - 1)..(Integer.pow(2, n - 1) - 1)//1
  def width_range_of({:unsigned, n}), do: 0..(Integer.pow(2, n) - 1)//1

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

  def pick(list), do: Enum.at(list, :rand.uniform(length(list)) - 1)

  # Decision 264: a condition as the bit it is, 1 or 0.
  def bit(true), do: 1
  def bit(false), do: 0

  def since_enabled(1, last, was), do: last - was
  def since_enabled(_en, _last, _was), do: 0

  # Records each documented kind of refusal it sees, for the reach assertion. An accepted
  # call is made twice and must give the same result: nothing in the runtime reads a clock
  # or any state but its arguments (docs/organisation.md §4.6).
  def attempt(fun, refusals \\ @refusals, key \\ :refused) do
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

  def reached(key, name),
    do: Process.put(key, MapSet.put(Process.get(key, MapSet.new()), name))

  # A reach where its condition holds, and none where not (decision 264).
  def reached_when(true, key, name), do: reached(key, name)
  def reached_when(false, _key, _name), do: nil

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

  # Decision 329, restated: a value is what the retained image keeps, a timer's map
  # without its `last`, at any depth, and an array a list, as a host is given one.
  def image_kept(%{"pre" => _, "last" => _} = timer), do: image_kept(Map.delete(timer, "last"))
  def image_kept(%{} = map), do: Map.new(map, fn {key, value} -> {key, image_kept(value)} end)

  def image_kept(tuple) when is_tuple(tuple),
    do: Enum.map(Tuple.to_list(tuple), &image_kept/1)

  def image_kept(value), do: value

  # A task's sample of its trigger's global, none for a task with no trigger.
  def sampled(nil, _globals), do: nil
  def sampled(trigger, globals), do: globals[trigger]

  def overlapped(missed, task, events) when missed > 0,
    do: [{:overlap, task.name, missed} | events]

  def overlapped(_missed, _task, events), do: events

  # A connection's far end, a global by its name or a constant.
  def connected_value(global, model) when is_binary(global), do: model.globals[global]
  def connected_value(constant, _model), do: constant

  def ct_spec_kept(:assemble, w), do: w.c
  def ct_spec_kept(_cancel, w), do: w.spec

  # The scan, restated: every counter as IEC's body leaves it, run rung by rung over the
  # input image, from the state before the scan. A side runs exactly where it has run under
  # its rung's text with no switch since; one a switch came before counts no edge, unless
  # it last ran under the same text, in which case it may count it, the edit's block list
  # being the implementation's and no part of this oracle.
  def ct_sides(:test, w), do: {w.spec, w.c}
  def ct_sides(_untest, w), do: {w.c, w.spec}

  def ct_round_of(:test, env), do: env
  def ct_round_of(_untest, _env), do: nil

  def ct_memory(:up), do: "cu"
  def ct_memory(:down), do: "cd"

  def ct_allowed(true, _clean?, _same?), do: [false]
  def ct_allowed(false, true, _same?), do: [true]
  def ct_allowed(false, false, true), do: [false, true]
  def ct_allowed(false, false, false), do: [false]

  @doc false
  def bit_widths, do: @bit_widths

  @doc false
  def edges, do: @edges

  @doc false
  def figure_11, do: @figure_11

  @doc false
  def junk, do: @junk

  @doc false
  def refusals, do: @refusals

  @doc false
  def report_kinds, do: @report_kinds

  @doc false
  def width_types, do: @width_types

  @doc false
  def widths, do: @widths
end
