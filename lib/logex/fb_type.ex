defmodule Logex.FbType do
  @moduledoc """
  A function block type: the schema every instance of it shares (PLAN.md M1-6, decision
  3). An instance is a tag whose type is the schema itself, `var t1 ton` or `var s1 seal`,
  and its state is a map from each member's name to its value, nested in the env under the
  instance's name, so that `.acc` and `.dn` change together in one scan. Every key is a
  string.

  Each member has a `role`, after IEC's declaration sections inside a function block:

  - `:input`, a value the block is given (IEC's VAR_INPUT);
  - `:output`, a value the block sets (VAR_OUTPUT);
  - `:local`, a user block's own `var`, an instance it holds included (IEC's VAR): in the
    state, and named only inside the block's own body (M2-5);
  - `:internal`, a built-in block's bookkeeping: in the state, but no name in a program
    reaches it.

  Every input and output may be read from outside, anywhere an operand of its type may go.
  `write: true` marks the members logic outside the block may also write: of a `ton`,
  `.pre` and `.acc` (decision 9), and of an `rto` its reset `r` too (decision 90); of a
  counter, its inputs `r`, `ld` and `pv` (decision 86); of a user block, none (M2-5). `initial` is the member's
  value in a new instance; for a member whose type is itself a `%Logex.FbType{}`, it is a
  map of that nested instance's own initial values, by member name.

  A member holding an instance of a user block has the type `{:block, name}`, as the
  instance's tag in the body has, and the block's type itself is held once per outermost
  type (decision 53; `docs/organisation.md` §4.10, "Held types"): the type a compile gives
  holds, in its body's `blocks`, every user block type its instances are of at any depth,
  by name, each held with no table of its own (`held/1`), and every instance at any depth
  names its type, so that a `cal` finds it there and `type_of/2` gives it. A program holds
  its types so too (`Logex.Program`). A copy of a type that keeps no sharing (a message,
  `:erlang.term_to_binary/1`, `:erlang.phash2/1`) then grows with the number of distinct
  types it holds, whatever the shape: a type reached through two holders at every level,
  as when each level has two types and each holds both of the level below, is written out
  once, as one reached through one is. An instance's state still grows with the instances
  it nests, at any depth.

  `body` is nil for a built-in type: the `ton`, since M3-1 the counters `ctu`, `ctd` and
  `ctud`, since M3-2 the timers `tof`, `tp` and `rto`, and since M5-5 IEC's typed
  counters, `ctu_int` to `ctud_ulint`, each its kind's members with `pv` and `cv` of its
  integer type, named by its word (decision 158), and since M5-6 the long timers,
  `ton_ltime`, `tof_ltime`, `tp_ltime` and `rto_ltime`, each its kind's members with `pre`
  and `acc` lint counts of nanoseconds, a millisecond of the scan's clock adding 1,000,000
  to its `acc`, so its resolution is a millisecond (decision 158) (`rules/1`). `ctu_dint`, `ctd_dint` and
  `ctud_dint` are no types of their own: each word gives the type of `ctu`, `ctd` or
  `ctud` (`builtins/0`, decision 163), so an instance keeps no spelling. For a user function block (M2-5) it is the block's compiled body,
  a `%Logex.Program{}` named after the block, whose tags are its members, whose `blocks`
  holds the types of the instances it declares at any depth, whose rungs `cal` runs over
  an instance's map, and whose `source` is the block's text. `of/1` builds the type from
  it. A user type is valid exactly when it is the one its text compiles to
  (decision 54; `user?/1`): `of/1` of the body `Logex.compile/2` gives for its `source`, a
  block of its name, the file it was read from aside, and every type its table holds the
  one its own text compiles to in turn, each under its own name, with no table of its own,
  and none holding an instance of a type of its own name, at any depth.

  `elements` is what an instance of the type holds at every depth, since RV-9 (decision
  370), counted since RV-12 as decision 403 has it: every tag, element and instance its
  members hold, summed, each elementary tag one, each array its elements, a timer or a
  counter one, its members not counted, and an instance of a user block one and what its
  own type holds, so a block of `var t ton[256]` alone holds 256, one of two single
  timers 2, and 0 for a built-in. `of/1` counts it from the members, each type an
  instance names read in the table, so each type is counted once, as it is built, and a
  declaration reads it in constant time (`Logex.Declarations.check/1`, which counts the
  instance itself too and refuses one past 65,536). It is part of the type a check
  compares, so a type handed in with another count is not the one its text compiles to.

  Outside the host contract, this module takes logex's own data unguarded, and anything
  else may raise as Elixir does: a host's way in is `Logex`, `Logex.Runtime`, `Logex.Edit`,
  `Logex.Configuration` and `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and
  `Logex.Tag.new!/5` (decision 514).
  """

  alias Logex.{Program, Tag}
  # M5-10: the reals, whose members start at their nearest values.
  @reals Logex.Declarations.reals()

  defmodule Member do
    @moduledoc """
    One member of a function block type. See `Logex.FbType`.

    Outside the host contract, this module takes logex's own data unguarded, and anything
    else may raise as Elixir does: a host's way in is `Logex`, `Logex.Runtime`,
    `Logex.Edit`, `Logex.Configuration` and `Logex.Configuration.Edit`, `Logex.Runner`,
    `Logex.IO` and `Logex.Tag.new!/5` (decision 514).
    """
    @enforce_keys [:name, :type, :role]
    defstruct [:name, :type, :role, write: false, initial: 0, retain: nil]

    # RV-24's review (F3): a member's type and initial value are a tag's, an array's among
    # them, its initial list or nil, a real's a float, and a built-in's own `:clock`.
    @type t :: %__MODULE__{
            name: String.t(),
            type: Logex.Tag.type() | :clock,
            role: :input | :output | :local | :internal,
            write: boolean,
            initial: Logex.Tag.initial(),
            retain: :retain | :non_retain | nil
          }
  end

  @enforce_keys [:name, :members]
  defstruct [:name, :members, body: nil, elements: 0]

  @type t :: %__MODULE__{
          name: String.t(),
          members: [Member.t()],
          body: Logex.Program.t() | nil,
          elements: non_neg_integer
        }

  # The on-delay timer (docs/naming.md, `ton`): the conventional TIMER's members,
  # lowercased. `.pre` plays IEC's PT, `.acc` its ET and `.dn` its Q, by an inference
  # docs/organisation.md §8 records; `.tt` and `.en` are the conventional set's. `last` is
  # the time its `ton` last ran, energised or not (docs/organisation.md §4.6): a `:clock`,
  # an unbounded count of milliseconds, which no declaration can give a tag.
  @doc "The built-in on-delay timer, as `var t1 ton` declares it."
  def ton,
    do: %__MODULE__{
      name: "ton",
      members: [
        %Member{name: "pre", type: :dint, role: :input, write: true},
        %Member{name: "acc", type: :dint, role: :output, write: true},
        %Member{name: "dn", type: :bool, role: :output},
        %Member{name: "tt", type: :bool, role: :output},
        %Member{name: "en", type: :bool, role: :output},
        %Member{name: "last", type: :clock, role: :internal}
      ]
    }

  # M3-2: the off-delay timer (docs/naming.md, `tof`), with the `ton`'s members (decision
  # 68): `.dn` is IEC's Q, set while the rung is true and through the delay, `.tt` while the
  # delay runs, and `last` the time its `tof` last ran, as the `ton`'s.
  @doc "The built-in off-delay timer, as `var run_on tof` declares it (M3-2)."
  def tof, do: %{ton() | name: "tof"}

  # M3-2: the pulse timer (docs/naming.md, `tp`), with the `ton`'s members (decision 68):
  # its pulse is `.tt`, `.dn` set as the pulse ends while the rung holds (decision 74), and
  # `.en` the rung's power at its last run, its edge memory.
  @doc "The built-in pulse timer, as `var horn_pulse tp` declares it (M3-2)."
  def tp, do: %{ton() | name: "tp"}

  # M3-2: the retentive timer (docs/naming.md, `rto`), the `ton`'s members (decision 68) and
  # a reset input, `r`, which logic writes and the timer reads at its next run (decisions
  # 90 and 95).
  @doc "The built-in retentive timer, as `var lube rto` declares it (M3-2)."
  def rto do
    %__MODULE__{members: members} = ton = ton()
    {timer, [last]} = Enum.split(members, -1)

    %{
      ton
      | name: "rto",
        members: timer ++ [%Member{name: "r", type: :bool, role: :input, write: true}, last]
    }
  end

  # M3-1: IEC's three counters (decision 67), their pins lowercased (decision 68; Ed 3
  # §6.6.3.5.4, Table 45), and the conventional set's overflow and underflow flags, which
  # IEC has none of (docs/naming.md, `ctu`). `cu` and `cd` are the count inputs, which the
  # power into a `ctu` and a `ctd` drives, held from the last run as the edge memory; `r`,
  # `ld` and `pv` the inputs logic writes, read at the counter's next run (decision 84);
  # and logic writes nothing else (decision 86).
  @doc "The built-in up counter, as `var boxes ctu` declares it (M3-1)."
  def ctu,
    do: %__MODULE__{
      name: "ctu",
      members: [
        %Member{name: "cu", type: :bool, role: :input},
        %Member{name: "r", type: :bool, role: :input, write: true},
        %Member{name: "pv", type: :dint, role: :input, write: true},
        %Member{name: "q", type: :bool, role: :output},
        %Member{name: "cv", type: :dint, role: :output},
        %Member{name: "ov", type: :bool, role: :output}
      ]
    }

  @doc "The built-in down counter, as `var hopper ctd` declares it (M3-1)."
  def ctd,
    do: %__MODULE__{
      name: "ctd",
      members: [
        %Member{name: "cd", type: :bool, role: :input},
        %Member{name: "ld", type: :bool, role: :input, write: true},
        %Member{name: "pv", type: :dint, role: :input, write: true},
        %Member{name: "q", type: :bool, role: :output},
        %Member{name: "cv", type: :dint, role: :output},
        %Member{name: "un", type: :bool, role: :output}
      ]
    }

  @doc "The built-in up-down counter, as `var stock ctud` declares it (M3-1)."
  def ctud,
    do: %__MODULE__{
      name: "ctud",
      members: [
        %Member{name: "cu", type: :bool, role: :input},
        %Member{name: "cd", type: :bool, role: :input},
        %Member{name: "r", type: :bool, role: :input, write: true},
        %Member{name: "ld", type: :bool, role: :input, write: true},
        %Member{name: "pv", type: :dint, role: :input, write: true},
        %Member{name: "qu", type: :bool, role: :output},
        %Member{name: "qd", type: :bool, role: :output},
        %Member{name: "cv", type: :dint, role: :output},
        %Member{name: "ov", type: :bool, role: :output},
        %Member{name: "un", type: :bool, role: :output}
      ]
    }

  # M5-5 (decision 158): IEC's typed counters, one of each kind for each integer type Ed 3
  # Table 45 gives a counter but the dint, which `ctu`, `ctd` and `ctud` are: `ctu_int` an
  # up counter whose `pv` and `cv` are ints, and so on, each a type of its own, named by
  # its word, its other members its kind's.
  @counts [:int, :lint, :udint, :ulint]
  @counter_kinds [:ctu, :ctd, :ctud]

  for kind <- @counter_kinds, count <- @counts do
    @doc "The built-in #{kind} whose `pv` and `cv` are #{count}s, as `var c #{kind}_#{count}` declares it (M5-5)."
    def unquote(:"#{kind}_#{count}")(), do: counting(unquote(kind)(), unquote(count))
  end

  defp counting(%__MODULE__{name: kind, members: members} = type, count),
    do: %{type | name: "#{kind}_#{count}", members: Enum.map(members, &counted(&1, count))}

  defp counted(%Member{name: name} = member, count) when name in ["pv", "cv"],
    do: %{member | type: count}

  defp counted(member, _count), do: member

  # M5-6 (decision 158): the long timers, IEC's TON_LTIME, TOF_LTIME and TP_LTIME (Ed 3
  # Table 46 features 2c, 3c and 1c) and `rto_ltime`, the retentive timer IEC's suffix
  # names (decision 158's note): each its plain timer's members with `pre` and `acc` lint
  # counts of nanoseconds, named by its word, the one instruction of its kind running it.
  @timer_kinds [:ton, :tof, :tp, :rto]

  for kind <- @timer_kinds do
    @doc "The built-in #{kind} whose `pre` and `acc` are lint nanoseconds, as `var t #{kind}_ltime` declares it (M5-6)."
    def unquote(:"#{kind}_ltime")(), do: long(unquote(kind)())
  end

  defp long(%__MODULE__{name: kind, members: members} = type),
    do: %{type | name: "#{kind}_ltime", members: Enum.map(members, &nanoseconds/1)}

  defp nanoseconds(%Member{name: name} = member) when name in ["pre", "acc"],
    do: %{member | type: :lint}

  defp nanoseconds(member), do: member

  # The timers with no reset: each but `rto`, plain and long.
  @resetless for kind <- ["ton", "tof", "tp"], unit <- ["", "_ltime"], do: kind <> unit

  @doc false
  defguard is_resetless(name) when name in @resetless

  @doc false
  # Decision 699 (RV-37): whether a timer's map holds an rto's reset, `r`, which its own
  # type has no member for, as a plain swap of `var t rto` to `var t ton`, a `tof` or a
  # `tp` leaves it, the new timer done early on the rto's time. Told by the type's name, a
  # guard the runtime's state check matches on too, which every scan makes.
  def rtos?(%__MODULE__{name: name}, %{"r" => _}) when is_resetless(name), do: true
  def rtos?(_type, _map), do: false

  # M5-5 (decision 163): IEC's names for the dint counters, second words for `ctu`, `ctd`
  # and `ctud`, which are the same types: a declaration with either word gives the one
  # type, and keeps no spelling.
  @aliases %{"ctu_dint" => "ctu", "ctd_dint" => "ctd", "ctud_dint" => "ctud"}

  @doc """
  The built-in function block types, by their lowercase type word. Since M5-5 the typed
  counters are among them, `ctu_int` and the rest (decision 158), and `ctu_dint`,
  `ctd_dint` and `ctud_dint`, each the very type its plain word gives (decision 163); and
  since M5-6 the long timers, `ton_ltime`, `tof_ltime`, `tp_ltime` and `rto_ltime`.
  """
  def builtins, do: Logex.FbType.Builtins.table()

  # The table `builtins/0` gives, which `Logex.FbType.Builtins` builds once, as logex
  # compiles: built on each call, it made every type word's lookup cost a table.
  @doc false
  def built do
    plain =
      Map.merge(
        %{
          "ton" => ton(),
          "tof" => tof(),
          "tp" => tp(),
          "rto" => rto(),
          "ctu" => ctu(),
          "ctd" => ctd(),
          "ctud" => ctud()
        },
        Map.new(
          for(kind <- @counter_kinds, count <- @counts, do: "#{kind}_#{count}") ++
            for(kind <- @timer_kinds, do: "#{kind}_ltime"),
          &{&1, apply(__MODULE__, String.to_existing_atom(&1), [])}
        )
      )

    Map.merge(plain, Map.new(@aliases, fn {alias, word} -> {alias, Map.fetch!(plain, word)} end))
  end

  # What each built-in type is to the instructions that run it, by its type word: the one
  # description the compiler, the walks, the warnings and the edit read, rather than match
  # on a type's name (M3-1). `kind` is what it does, `:timer`, which keeps time, or
  # `:counter`, which keeps none; `preset` the member the number on its instruction starts;
  # `done` the member a moved preset changes at its next run; `times` the member whose 1
  # says a timer is adding time between its runs, which an edit's resume reads, nil for a
  # counter; `forecast` how a moved preset's effect on `done` is forecast, by the rule the
  # type keeps (M3-2): `:on_delay` for a `ton`, `:off_delay` for a `tof`, `:pulse` for a
  # `tp`, `:retentive` for an `rto`, `:count` for a counter; and `runs` each
  # instruction that runs it, by its IR symbol, to `{edge, reads}`: the member that is that
  # instruction's edge memory, nil for none, and the member a rung below reads it by. A
  # `ctd`'s `q` is `cv <= 0`, which no preset moves, so it has no `done`; a `ctud` is run by
  # a `ctu` and a `ctd`, each its own side (decision 85).
  @runs %{
    "ton" => %{
      kind: :timer,
      preset: "pre",
      done: "dn",
      times: "en",
      forecast: :on_delay,
      runs: %{ton: {nil, "dn"}}
    },
    # M3-2: a `tof` adds time while its delay runs, `.tt`, and a moved preset changes `.dn`
    # only there. Its falling edge needs no memory on the block list: an edit that drops its
    # rung starts the delay, as the rung falling would, and `.dn` stays set through it.
    "tof" => %{
      kind: :timer,
      preset: "pre",
      done: "dn",
      times: "tt",
      forecast: :off_delay,
      runs: %{tof: {nil, "dn"}}
    },
    # M3-2: a `tp` adds time while its pulse runs, `.tt`, which a rung below reads, and its
    # rising edge is read from `.en`, which an edit's block list holds (decision 94).
    "tp" => %{
      kind: :timer,
      preset: "pre",
      done: "dn",
      times: "tt",
      forecast: :pulse,
      runs: %{tp: {"en", "tt"}}
    },
    # M3-2: an `rto` adds time while its rung is true, `.en`, as a `ton` does, and keeps
    # `.dn` across a false rung, which its forecast reads (decision 95).
    "rto" => %{
      kind: :timer,
      preset: "pre",
      done: "dn",
      times: "en",
      forecast: :retentive,
      runs: %{rto: {nil, "dn"}}
    },
    "ctu" => %{
      kind: :counter,
      preset: "pv",
      done: "q",
      times: nil,
      forecast: :count,
      runs: %{ctu: {"cu", "q"}}
    },
    "ctd" => %{
      kind: :counter,
      preset: "pv",
      done: nil,
      times: nil,
      forecast: :count,
      runs: %{ctd: {"cd", "q"}}
    },
    "ctud" => %{
      kind: :counter,
      preset: "pv",
      done: "qu",
      times: nil,
      forecast: :count,
      runs: %{ctu: {"cu", "qu"}, ctd: {"cd", "qd"}}
    }
  }

  # M5-5 (decision 158): every row says the kind of instance its instructions take, its
  # `family`, its own word for each plain type, and each typed counter is its kind's row
  # under its own word, the one instruction of its kind running it.
  # A counter's row says the type of its count, `counts`, the type of its `pv` and `cv`,
  # whose limits it stops at (decision 71 by width); since M5-6 a timer's says the type of
  # its `pre` and `acc`, a dint for the plain timers and a lint for the long ones, and
  # `per_ms`, what a millisecond adds to its `acc`: 1 for a plain timer, whose unit is the
  # millisecond, and 1,000,000 for a long one, whose unit is the nanosecond, so that its
  # resolution is a millisecond (§4.12, "Timers and counters"); nil for a counter.
  @plain %{counter: {:dint, nil}, timer: {:dint, 1}}

  @rules Map.new(@runs, fn {word, row} ->
           {counts, per_ms} = Map.fetch!(@plain, row.kind)
           {word, Map.merge(row, %{family: word, counts: counts, per_ms: per_ms})}
         end)
         |> Map.merge(
           Map.new(
             for(kind <- @counter_kinds, count <- @counts, do: {kind, count}),
             fn {kind, count} ->
               {"#{kind}_#{count}",
                Map.merge(Map.fetch!(@runs, "#{kind}"), %{
                  family: "#{kind}",
                  counts: count,
                  per_ms: nil
                })}
             end
           )
         )
         |> Map.merge(
           Map.new(@timer_kinds, fn kind ->
             {"#{kind}_ltime",
              Map.merge(Map.fetch!(@runs, "#{kind}"), %{
                family: "#{kind}",
                counts: :lint,
                per_ms: 1_000_000
              })}
           end)
         )

  @doc """
  What a built-in function block type is to the instructions that run it (M3-1), or nil
  for a user function block: `%{kind:, preset:, done:, times:, forecast:, runs:}`. `kind`
  is `:timer` for a type that keeps time and `:counter` for a counter; `preset` the member
  the number on its instruction starts, `"pre"` for a `ton` and `"pv"` for a counter;
  `done` the member a moved preset changes at its next run, `"dn"`, `"q"` or a `ctud`'s
  `"qu"`, nil for a `ctd`, whose `q` is `cv <= 0`; `times` the member whose 1 says a timer
  adds time between its runs, `"en"` for a `ton` and an `rto`, `"tt"` for a `tof` and a
  `tp`, nil for a counter (M3-2); `forecast` the rule a moved preset's forecast follows,
  `:on_delay` for a `ton`, `:off_delay` for a `tof`, `:pulse` for a `tp`, `:retentive` for
  an `rto` and `:count` for a counter (M3-2); and `runs`
  each instruction that runs it, by its IR symbol, to `{edge, reads}`, the member that is
  that instruction's edge memory, nil for none, and the member a rung below reads it by.
  Since M5-5, `family`, the word of the kind of instance an instruction's slot takes,
  `"ctu"` for a `ctu` and for each typed up counter, `ctu_int` among them (decision 158),
  and each type's own word for every other; and `counts`, a counter's integer type, that
  of its `pv` and `cv`, whose limits it stops at, `:dint` for a `ctu` and `:int` for a
  `ctu_int`. Since M5-6 a timer's `counts` is the type of its `pre` and `acc`, `:dint` for
  a `ton` and `:lint` for a `ton_ltime`, whose `family` is `"ton"` (decision 158); and
  `per_ms` is what a millisecond adds to a timer's `acc`, 1 for a timer counted in
  milliseconds and 1,000,000 for a long timer, counted in nanoseconds, nil for a counter.
  """
  def rules(%__MODULE__{name: name, body: nil}) when is_map_key(@rules, name),
    do: Map.fetch!(@rules, name)

  def rules(_type), do: nil

  @doc """
  The IR symbols of the instructions that run a built-in instance, each once, in order:
  every key of a built-in type's `runs` (`rules/1`).
  """
  def runners,
    do: @rules |> Map.values() |> Enum.flat_map(&Map.keys(&1.runs)) |> Enum.uniq() |> Enum.sort()

  @doc """
  The word of the kind of instance `type` is to the instructions that run it (M5-5): its
  `rules/1`'s `family`, `"ctu"` for a `ctu_int`, or nil for a user block's.
  """
  def family(type), do: family_of(rules(type))

  defp family_of(%{family: family}), do: family
  defp family_of(nil), do: nil

  @doc "Whether the instruction `symbol` runs an instance of `type` (`rules/1`)."
  def runs?(type, symbol), do: runs_in?(rules(type), symbol)

  defp runs_in?(%{runs: runs}, symbol), do: is_map_key(runs, symbol)
  defp runs_in?(nil, _symbol), do: false

  @doc "The built-in type a word names, in any case, or nil."
  def builtin(word) when is_binary(word), do: Map.get(builtins(), String.downcase(word))

  @doc """
  A new instance's state: every member at its initial value, a nested instance at its
  own, and each member named in `overrides` at the value given there instead.
  """
  def initial(%__MODULE__{members: members} = type, overrides \\ %{}),
    do:
      Map.new(members, fn %Member{name: name} = member ->
        {name, Map.get_lazy(overrides, name, fn -> start(member, type) end)}
      end)

  defp start(%Member{type: %__MODULE__{} = type, initial: overrides}, _owner),
    do: initial(type, overrides)

  defp start(%Member{type: {:block, _name}, initial: overrides} = member, owner),
    do: initial(type_of(owner, member), overrides)

  # M5-14 (decision 154): a member that is an array of instances, a block's own `var`,
  # each element at its type's start, read inside the owner's table.
  defp start(%Member{type: {:array, %__MODULE__{}, _} = type, initial: initial}, _owner),
    do: started(type, initial)

  defp start(%Member{type: {:array, {:block, _}, _}, initial: initial} = member, owner),
    do: started(type_of(owner, member), initial)

  # M5-11 (decision 151): a member that is an array, a block's own `var`, starts as an
  # array tag does.
  defp start(%Member{type: {:array, _, _} = type, initial: initial}, _owner),
    do: Logex.Array.started(type, initial)

  # M5-10 (decision 150): a member that is a real starts at its declared value's nearest.
  defp start(%Member{type: type, initial: initial}, _owner) when type in @reals,
    do: Logex.Real.nearest(type, initial)

  defp start(%Member{initial: initial}, _owner), do: initial

  @doc """
  The type of `member`, a member of `type`: its own, or for one holding an instance of a
  user block, `{:block, name}`, the block's type, which `type`'s body holds (M2-5), as it
  reads inside `type` (`within/2`), so that the types it holds are found in turn.
  """
  def type_of(%__MODULE__{body: %Program{blocks: blocks}}, %Member{type: {:block, name}}),
    do: within(Map.fetch!(blocks, name), blocks)

  # M5-14: an array of instances of a user block so, its elements' type found in turn.
  def type_of(%__MODULE__{body: %Program{blocks: blocks}}, %Member{
        type: {:array, {:block, name}, dims}
      }),
      do: {:array, within(Map.fetch!(blocks, name), blocks), dims}

  def type_of(_type, %Member{type: type}), do: type

  @doc """
  M5-14 (decision 154): an array of instances' first value, the one rule for it, a tuple
  of tuples in the elements' order as any array's (`Logex.Array`), each element a new
  instance of `type` (`initial/2`), its members named in `presets` by its index, a list of
  subscripts, at the values given there: the preset the compiler gives the element from
  the instruction that runs it.
  """
  def started({:array, %__MODULE__{} = type, dims}, presets),
    do:
      dims
      |> Logex.Array.indexes()
      |> Enum.map(&initial(type, Map.get(presets || %{}, &1, %{})))
      |> Logex.Array.from_flat(dims)

  @doc """
  A type as a table holds it (decision 53): its body with no table of its own, `blocks`
  empty, since the outermost type or program that holds it holds every type below it
  once. A type that holds no instance of a user block is its own held form.
  """
  def held(%__MODULE__{body: %Program{} = body} = type), do: %{type | body: %{body | blocks: %{}}}

  @doc """
  A held type as it reads inside the outermost type or program whose table is `blocks`:
  its body given that table, so that each type its instances name is found there, at any
  depth (decision 53). It builds no copy of the table, which every type read so shares.
  """
  def within(%__MODULE__{body: %Program{} = body} = type, blocks),
    do: %{type | body: %{body | blocks: blocks}}

  @doc "The member a program may name, `{:ok, member}`, or `:error` for none or a hidden one."
  def member(%__MODULE__{} = type, name), do: found(Enum.find(public(type), &(&1.name == name)))

  defp found(nil), do: :error
  defp found(member), do: {:ok, member}

  @doc """
  The members a program may name, in the type's order: its inputs and outputs, an
  allowlist, so neither an internal member nor a user block's own `var` is among them.
  """
  def public(%__MODULE__{members: members}),
    do: Enum.filter(members, &(&1.role in [:input, :output]))

  @doc "The members logic outside the block may write, in the type's order."
  def writable(%__MODULE__{} = type), do: Enum.filter(public(type), & &1.write)

  @doc """
  A user function block's type, from its compiled body (M2-5): the body's tags become its
  members, a `var_input` an `:input`, a `var_output` an `:output` and a `var` a `:local`,
  each of its tag's type, so a member holding an instance of a user block names it,
  `{:block, name}`, as its tag does, and since M6-1 of its tag's qualifier, `retain`
  (decision 270). A built-in's members have none: they follow their instance. Their order is `cal`'s positional order: the tags
  declared from Elixir first, which have no line, by name, then the source's in the order
  they are declared. No member of a user block is written from outside it. Its `elements`
  are counted from its members, each type an instance names read in the body's `blocks`
  (decisions 370 and 403).
  """
  # M5-11: a block's own `var` may be an array, a member of its array type, which starts
  # at its initial list or its elements' zero (`Logex.Array.started/2`).
  def of(%Program{blocks: blocks} = body), do: of(body, blocks)

  # Decisions 370 and 403 (RV-9, RV-12): its `elements` counted from its members, each
  # type an instance names read in `blocks`, the table it is read inside, where its own is
  # kept (decision 53), or the table a check compiled it again over (check/2).
  defp of(%Program{name: name, tags: tags} = body, blocks) do
    members = tags |> Map.values() |> Enum.sort_by(&order/1) |> Enum.map(&member_of/1)

    %__MODULE__{
      name: name,
      members: members,
      body: body,
      elements: Logex.Array.held_by(members, blocks)
    }
  end

  defp order(%Tag{line: nil, name: name}), do: {0, name}
  defp order(%Tag{line: line}), do: {1, line}

  defp member_of(%Tag{name: name, type: type, section: section, initial: initial} = tag),
    do: %Member{
      name: name,
      type: type,
      role: role(section),
      initial: starts(type, initial),
      retain: tag.retain
    }

  defp role(:var_input), do: :input
  defp role(:var_output), do: :output
  defp role(:var), do: :local

  # M5-11: an array member keeps its initial list, or nil for its elements' zero, which
  # `initial/2` makes its value from (`Logex.Array.started/2`).
  defp starts({:array, _, _}, initial), do: initial
  defp starts(%__MODULE__{}, nil), do: %{}
  defp starts({:block, _name}, nil), do: %{}
  defp starts(type, nil) when type in @reals, do: 0.0
  defp starts(_type, nil), do: 0
  defp starts(_type, initial), do: initial

  @doc """
  What `cal` takes for an instance of a user block (M2-5): the instance, then each
  var_input as a value and each var_output as a tag it writes, in declaration order, as
  IL's non-formal CAL (docs/organisation.md §4.3). Each slot is `{access, type}`, as a
  mnemonic's are in `Logex.Compiler.instructions/0`, with the formal it fills.
  """
  def signature(%__MODULE__{name: name, members: members}),
    do: [
      {{:instance, name}, nil}
      | for(%Member{role: :input} = m <- members, do: {{:value, m.type}, m}) ++
          for(%Member{role: :output} = m <- members, do: {{:write, m.type}, m})
    ]

  @doc """
  Whether two user function block types are one version of one block, as a compile takes
  them (M2-5; `docs/organisation.md` §4.10, "Types given"): one name and the same members,
  and bodies of one name, source text, rungs and tag table, each type the first holds one
  version with the type of its name the second holds. Their warnings are no part of a
  version, nor is the file a body was read from: a block compiled from its file stamps each
  warning with the path, under whatever spelling of it, and one compiled from its text has
  none. A type compared with itself, the usual case, is one term, so no walk is made. Two
  held types (`held/1`) hold no table, so comparing them compares their own bodies: a
  compile takes the types of each name across the tables it is given one name at a time
  (decision 53). It is the one definition of a version, for a compile's one-version check
  (`Logex.Compiler`), and expects two types a compile could give, or their held forms.
  """
  def same?(type, type), do: true

  def same?(
        %__MODULE__{name: name, members: members, body: %Program{} = one},
        %__MODULE__{name: name, members: members, body: %Program{} = other}
      ),
      do:
        one.name == other.name and one.source == other.source and one.rungs == other.rungs and
          one.tags == other.tags and
          Enum.all?(one.blocks, fn {held, type} -> same?(type, Map.get(other.blocks, held)) end)

  def same?(_one, _other), do: false

  @doc """
  Whether `type` is a user function block type `Logex.compile/2` gives (decision 54): one
  whose body is the one its own source text compiles to. Each type the value holds, the
  outermost and every type in its body's `blocks`, is compiled again from its body's
  `source`, as a block of its name, over the types its instances name, as the table holds
  them (`Logex.Compiler.recompiled/4`), and must be exactly what that compile gives: its
  members, and its body's name, rungs, tag table and warnings, with the file its body
  keeps, which no text gives: nil, or a path to a file named after the block, as
  `Logex.compile_file/1` reads one, which stamps each warning with it. The table must be
  the one a compile holds (decision 53): each user block type the instances reach at any
  depth, once, under the name they give it, and no other, none reaching itself. Each is
  compiled again before any type that names it, since a body is lowered over the members
  of the types it names.

  So a type edited by hand is refused where it is given, whether or not text could say
  what it holds: a rung edited into another that text could say, the text left as it
  was; a tag, a member or a warning edited, added or dropped; a source text edited, the
  body left as it was; a file that is no such path; or a table that lacks a type, holds
  one no instance reaches, or holds one with a table of its own. A block that
  `Logex.Compiler.instructionize/3` builds from a parse tree keeps a source text that
  gives its rungs on their lines, its members declared from Elixir not in it: those, the
  tags with no line, are handed to the recompile again, so such a type is one a compile
  takes, and a member from Elixir edited by hand is refused like any other tag. A type
  with no source text at all is refused. Total: a hand-built value of any shape is `false`, never an exception. The
  table holds each type once, so each is compiled again once a call, however many paths
  of holders reach it, and the check is linear in the source text of the types a value
  holds, but every call compiles them all again (`check/2`).
  """
  def user?(type), do: check(type, %{}) != :error

  @doc """
  `user?/1` for one of several types a compile is given, or holds through its tags
  declared from Elixir (decisions 53 and 54): `{:ok, checked}` where `type` is one
  `user?/1` takes, or `:error`. `checked` is what the calls before it in the same compile
  checked, `%{}` for the first: each type compiled again, under every version of the types
  it names that it was compiled again over. So a type the table holds that an earlier
  type's table held too, the same term over the same types it names, is not compiled
  again: a compile given types, or tags, that share what they hold compiles each shared
  type's source once, and stays linear in the distinct types (`Logex.Declarations.split/4`
  shares it with the tags). Every type given is still walked, and compiled again at full
  depth where it holds anything new. `checked` is trusted as the calls before it made it:
  one a host builds that names a type edited by hand answers for that type, and a
  compile, which starts its own at `%{}`, refuses it (decision 436, since decision 432).
  """
  def check(%__MODULE__{body: %Program{tags: tags, blocks: blocks}} = type, checked)
      when is_map(tags) and not is_struct(tags) and is_map(blocks) and is_map(checked),
      do: walked(reaches(type, blocks), type, checked)

  def check(_type, _checked), do: :error

  # Each type of the value, every one its table holds, a type before any that names it,
  # then the outermost in its held form, each with the types it names: compiled again over
  # them, unless the same type over the same types was checked already.
  defp walked(:error, _type, _checked), do: :error

  defp walked({:ok, order}, %__MODULE__{body: %Program{blocks: blocks}} = type, checked) do
    fresh =
      for held <- Enum.map(order, &Map.fetch!(blocks, &1)) ++ [held(type)],
          key = {held, Enum.map(named(held), &Map.fetch!(blocks, &1))},
          key not in Map.get(checked, held.name, []),
          do: key

    built(Enum.all?(fresh, &compiles?(&1, blocks)), fresh, checked)
  end

  defp built(false, _fresh, _checked), do: :error

  defp built(true, fresh, checked),
    do:
      {:ok,
       Enum.reduce(fresh, checked, fn {held, _named} = key, checked ->
         Map.update(checked, held.name, [key], &[key | &1])
       end)}

  # Decision 54: a held type is the one its source text compiles to over the types it
  # names, read inside the table, its body keeping the file it was read from: none, or a
  # path to a file named after the block, as Logex.compile_file/1 names one.
  # The members declared from Elixir, which have no line, are handed to the recompile again,
  # since a block built by Logex.Compiler.instructionize/3 from them keeps no text for them.
  defp compiles?({%__MODULE__{name: name, body: %Program{source: source}} = held, named}, blocks),
    do:
      recompiled(
        Logex.Compiler.recompiled(
          source,
          name,
          Map.new(named, &{&1.name, within(&1, blocks)}),
          from_elixir(within(held, blocks))
        ),
        held,
        blocks
      )

  defp from_elixir(%__MODULE__{body: body}),
    do: for({_name, %Tag{line: nil} = tag} <- Program.typed_tags(body), do: tag)

  defp recompiled(
         {:ok, body},
         %__MODULE__{name: name, body: %Program{source: source, file: file}} = held,
         blocks
       ),
       do: read_from?(file, name) and of(%{filed(body, file) | source: source}, blocks) == held

  defp recompiled(:error, _held, _blocks), do: false

  defp read_from?(nil, _name), do: true
  # RV-2 (the review after Milestone 6, a5-data-model-9): read from the file its loader
  # reads, `<name>.ld` exactly, where any extension and the extension's case were taken.
  defp read_from?(file, name) when is_binary(file), do: Path.basename(file) == name <> ".ld"
  defp read_from?(_file, _name), do: false

  defp filed(%Program{warnings: warnings} = body, file),
    do: %{body | file: file, warnings: Enum.map(warnings, &%{&1 | file: file})}

  # The names in the table, a type before every type that names it, where the table holds
  # exactly the types `type` reaches through it (decision 53): a walk down from `type`,
  # each type entered once, however many paths reach it. A type reached again on the path
  # down to it would hold itself, and a type no walk reaches makes the table hold one too
  # many.
  defp reaches(type, blocks),
    do: exact(reach(named(type), %{type.name => true}, blocks, {:ok, %{}, []}), blocks)

  defp exact({:ok, reached, order}, blocks) when map_size(reached) == map_size(blocks),
    do: {:ok, Enum.reverse(order)}

  defp exact(_reached, _blocks), do: :error

  # The names of the user block types a body's instances are of, as its tags name them.
  # Since M5-14 an array of instances of a user block names its type too.
  defp named(%__MODULE__{body: %Program{tags: tags}}),
    do:
      for(
        {_, %Tag{type: type}} <- tags,
        held = held_name(type),
        held != nil,
        do: held
      )

  defp held_name({:block, name}), do: name
  defp held_name({:array, {:block, name}, _dims}), do: name
  defp held_name(_other), do: nil

  defp reach(_names, _path, _blocks, :error), do: :error
  defp reach([], _path, _blocks, ok), do: ok

  defp reach([name | names], path, blocks, ok),
    do: reach(names, path, blocks, visit(name, path, blocks, ok))

  # reach/4 stops at the first :error, so a visit is never handed one (decision 515 (c),
  # RV-24: Dialyzer found the clause that took it unreachable).
  defp visit(name, path, _blocks, _ok) when is_map_key(path, name), do: :error

  defp visit(name, _path, _blocks, {:ok, reached, _order} = ok) when is_map_key(reached, name),
    do: ok

  defp visit(name, path, blocks, {:ok, reached, order}),
    do: entered(Map.fetch(blocks, name), name, path, {blocks, reached, order})

  defp entered({:ok, %__MODULE__{body: %Program{tags: tags}} = type}, name, path, table)
       when is_map(tags) and not is_struct(tags),
       do: descend(type, name, path, table)

  defp entered(_not_held, _name, _path, _table), do: :error

  defp descend(type, name, path, {blocks, reached, order}),
    do:
      finished(
        reach(
          named(type),
          Map.put(path, name, true),
          blocks,
          {:ok, Map.put(reached, name, true), order}
        ),
        name
      )

  defp finished({:ok, reached, order}, name), do: {:ok, reached, [name | order]}
  defp finished(:error, _name), do: :error
end
