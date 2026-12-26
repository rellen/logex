defmodule Logex.FbType do
  # Published text: PLAN.md M1-6; decisions 3, 9, 53, 54, 86, 90, 158, 163, 370, 403
  # and 514.

  @moduledoc """
  A function block type: the schema that every instance of it shares.

  An instance is a tag whose type is the schema itself, such as `var t1 ton` or
  `var s1 seal`. Its state is a map from the name of each member to its value, inside the
  `env` under the name of the instance. So `.acc` and `.dn` change together in 1 scan.
  Every key is a string.

  ## Members and roles

  Each member has a `role`, after the declaration sections of IEC in a function block:

  | `role` | The member is | IEC |
  |---|---|---|
  | `:input` | A value that the block gets | VAR_INPUT |
  | `:output` | A value that the block sets | VAR_OUTPUT |
  | `:local` | A `var` of a user block, also an instance that it holds. It is in the state, and only the body of the block names it | VAR |
  | `:internal` | The bookkeeping of a built-in block. It is in the state, but no name in a program reaches it | |

  Every input and output can be read from outside, anywhere an operand of its type can go.

  `write: true` marks the members that logic outside the block can also write:

  | Type | Members |
  |---|---|
  | `ton`, `tof`, `tp` and their long forms | `.pre` and `.acc` |
  | `rto` and `rto_ltime` | `.pre`, `.acc` and the reset `r` |
  | A counter | Its inputs `r`, `ld` and `pv`, as many of them as it has |
  | A user block | None |

  `initial` is the value of the member in a new instance. For a member that is itself a
  `%Logex.FbType{}`, it is a map of the initial values of that nested instance, by member
  name.

  ## Held types

  A member that holds an instance of a user block has the type `{:block, name}`, as the tag
  of the instance in the body has. The type of the block is held 1 time for each outermost
  type. The `blocks` of its body holds every user block type that an instance in it is of,
  at any depth, by name. Each one has an empty table (`held/1`).

  Every instance at any depth names its type, so a `cal` finds it there, and `type_of/2`
  gives it. A program holds its types in the same way (`Logex.Program`).

  Some copies do not keep sharing: a message, `:erlang.term_to_binary/1` and
  `:erlang.phash2/1`. Such a copy grows with the number of different types in the type. The
  shape does not matter: a type reached through 2 holders is written out 1 time.
  The state of an instance still grows with the instances that it holds, at any depth.

  ## `body`

  `body` is `nil` for a built-in type:

  | Built-in types | Words | Members |
  |---|---|---|
  | Timers | `ton`, `tof`, `tp`, `rto` | The members of a `ton` (`rto` also has `r`) |
  | Long timers | `ton_ltime`, `tof_ltime`, `tp_ltime`, `rto_ltime` | Those of the plain timer, with `pre` and `acc` as lint counts of ns |
  | Counters | `ctu`, `ctd`, `ctud` | `pv` and `cv` are dints |
  | Typed counters | `ctu_int` to `ctud_ulint` | Those of the counter, with `pv` and `cv` of the integer type |
  | Second names | `ctu_dint`, `ctd_dint`, `ctud_dint` | The types of `ctu`, `ctd` and `ctud` |

  For a long timer, 1 ms of the clock of the scan adds 1,000,000 to its `acc`, so its
  resolution is 1 ms. A second name is not a new type, so an instance keeps no record
  of the spelling (`builtins/0`). `rules/1` gives what each built-in type is to the
  instructions that run it.

  For a user function block, `body` is the compiled body of the block, a
  `%Logex.Program{}` with the name of the block. Then:

  - Its tags are the members of the type.
  - Its `blocks` holds the types of the instances that it declares, at any depth.
  - A `cal` runs its rungs on the map of an instance.
  - Its `source` is the text of the block.
  - `of/1` builds the type from it.

  A user type is valid only if it is the type that its source text compiles to
  (`user?/1`).

  ## `elements`

  `elements` is what an instance of the type holds at every depth. It is the sum over all
  tags, elements and instances of the members:

  | A member | Counts |
  |---|---|
  | An elementary tag | 1 |
  | An array | Its elements |
  | A timer or a counter | 1. Its members do not count |
  | An instance of a user block | 1, and what its own type holds |

  So a block with only `var t ton[256]` holds 256, a block with 2 single timers holds 2,
  and a built-in type holds 0. `of/1` counts it from the members and reads each type that
  an instance names in the table. So each type is counted 1 time, when it is built, and a
  declaration reads the count at constant cost (`Logex.Declarations.check/1`). That check
  also counts the instance itself, and refuses a declaration of more than 65,536.

  `elements` is part of the type that a check compares. So a type with a different count is
  not the type that its text compiles to.

  ## See also

  - [Function blocks](function-blocks.md)
  - [Timers and counters](instructions-timers-and-counters.md)

  This module is outside the host contract. It takes the data of logex and does not check
  it. Other data can raise an exception, as in any Elixir code. The entry points for a host
  are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
  `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
  """

  alias Logex.{Program, Tag}
  # M5-10: the reals, whose members start at their nearest values.
  @reals Logex.Declarations.reals()

  defmodule Member do
    @moduledoc """
    One member of a function block type. See `Logex.FbType`.

    | Field | Value |
    |---|---|
    | `name` | The name of the member |
    | `type` | A type, as for a tag, or `:clock` for a built-in's bookkeeping |
    | `role` | `:input`, `:output`, `:local` or `:internal` |
    | `write` | `true` if logic outside the block can write the member |
    | `initial` | The value in a new instance |
    | `retain` | The qualifier of the tag, `:retain`, `:non_retain` or `nil` |

    A member of a built-in type has no `retain`: it follows its instance.

    This module is outside the host contract. It takes the data of logex and does not check
    it. Other data can raise an exception, as in any Elixir code. The entry points for a
    host are `Logex`, `Logex.Runtime`, `Logex.Edit`, `Logex.Configuration`,
    `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and `Logex.Tag.new!/5`.
    """
    @enforce_keys [:name, :type, :role]
    defstruct [:name, :type, :role, write: false, initial: 0, retain: nil]

    # RV-24's review (F3): a member's type and initial value are a tag's, an array's among
    # them, its initial list or nil, a real's a float, and a built-in's own `:clock`.
    @typedoc "A member, with the fields that the documentation of the module gives."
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

  @typedoc "A function block type, with the fields that the documentation of the module gives."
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
  @doc "Returns the built-in on-delay timer, as `var t1 ton` declares it."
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
  @doc "Returns the built-in off-delay timer, as `var run_on tof` declares it."
  def tof, do: %{ton() | name: "tof"}

  # M3-2: the pulse timer (docs/naming.md, `tp`), with the `ton`'s members (decision 68):
  # its pulse is `.tt`, `.dn` set as the pulse ends while the rung holds (decision 74), and
  # `.en` the rung's power at its last run, its edge memory.
  @doc "Returns the built-in pulse timer, as `var horn_pulse tp` declares it."
  def tp, do: %{ton() | name: "tp"}

  # M3-2: the retentive timer (docs/naming.md, `rto`), the `ton`'s members (decision 68) and
  # a reset input, `r`, which logic writes and the timer reads at its next run (decisions
  # 90 and 95).
  @doc "Returns the built-in retentive timer, as `var lube rto` declares it."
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
  @doc "Returns the built-in up counter, as `var boxes ctu` declares it."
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

  @doc "Returns the built-in down counter, as `var hopper ctd` declares it."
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

  @doc "Returns the built-in up-down counter, as `var stock ctud` declares it."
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
    @doc "Returns the built-in #{kind} whose `pv` and `cv` have the type `#{count}`, as `var c #{kind}_#{count}` declares it."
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
    @doc "Returns the built-in #{kind} whose `pre` and `acc` are lint counts of ns, as `var t #{kind}_ltime` declares it."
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

  # Published text: decisions 158 and 163.

  @doc """
  Returns every built-in function block type, by its lowercase type word.

  | Kind | Type words |
  |---|---|
  | Timers | `ton`, `tof`, `tp`, `rto` |
  | Long timers | `ton_ltime`, `tof_ltime`, `tp_ltime`, `rto_ltime` |
  | Counters | `ctu`, `ctd`, `ctud` |
  | Typed counters | `ctu_int` to `ctud_ulint`, for `int`, `lint`, `udint` and `ulint` |
  | Second names | `ctu_dint`, `ctd_dint`, `ctud_dint`, each the same type as its plain word |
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

  # Published text: decisions 85, 95, 158 (M3-1, M3-2, M5-5, M5-6).

  @doc """
  Returns what a built-in function block type is to the instructions that run it, or `nil`
  for a user function block.

  The result is a map:

  | Key | Value |
  |---|---|
  | `kind` | `:timer` for a type that keeps time, `:counter` for a counter |
  | `preset` | The member that the number on its instruction starts: `"pre"` for a `ton`, `"pv"` for a counter |
  | `done` | The member that a moved preset changes at its next run: `"dn"`, `"q"` or `"qu"`. It is `nil` for a `ctd`, whose `q` is `cv <= 0` |
  | `times` | The member whose 1 says that a timer adds time between its runs. It is `"en"` for a `ton` and an `rto`, and `"tt"` for a `tof` and a `tp`. It is `nil` for a counter |
  | `forecast` | The rule of the forecast for a moved preset: `:on_delay` (`ton`), `:off_delay` (`tof`), `:pulse` (`tp`), `:retentive` (`rto`) or `:count` (a counter) |
  | `runs` | Each instruction that runs it, by its IR symbol, to `{edge, reads}` |
  | `family` | The word of the kind of instance that an instruction's slot takes |
  | `counts` | The integer type of the `pv` and `cv` of a counter, or of the `pre` and `acc` of a timer |
  | `per_ms` | What 1 ms adds to the `acc` of a timer. It is 1 for a timer in ms and 1,000,000 for a long timer in ns. It is `nil` for a counter |

  In `runs`, `edge` is the member that is the edge memory of the instruction, or `nil`.
  `reads` is the member that a rung under it reads it by.

  `family` is `"ctu"` for a `ctu` and each typed up counter, such as `ctu_int`, and
  `"ton"` for a `ton` and a `ton_ltime`. So it is the plain word of the kind. A counter
  stops at the limits of `counts`: `:dint` for a `ctu`, `:int` for a `ctu_int`. For a
  timer, `counts` is `:dint` for a `ton` and `:lint` for a `ton_ltime`.
  """
  def rules(%__MODULE__{name: name, body: nil}) when is_map_key(@rules, name),
    do: Map.fetch!(@rules, name)

  def rules(_type), do: nil

  @doc """
  Returns the IR symbols of the instructions that run a built-in instance, in order and
  with no repeat. They are the keys of the `runs` of every built-in type (`rules/1`).
  """
  def runners,
    do: @rules |> Map.values() |> Enum.flat_map(&Map.keys(&1.runs)) |> Enum.uniq() |> Enum.sort()

  @doc """
  Returns the word of the kind of instance that `type` is to the instructions that run it.

  This is the `family` of `rules/1`, `"ctu"` for a `ctu_int`, or `nil` for a user block's
  type.
  """
  def family(type), do: family_of(rules(type))

  defp family_of(%{family: family}), do: family
  defp family_of(nil), do: nil

  @doc "Returns `true` if the instruction `symbol` runs an instance of `type` (`rules/1`)."
  def runs?(type, symbol), do: runs_in?(rules(type), symbol)

  defp runs_in?(%{runs: runs}, symbol), do: is_map_key(runs, symbol)
  defp runs_in?(nil, _symbol), do: false

  @doc "Returns the built-in type that a word names, in any case, or `nil`."
  def builtin(word) when is_binary(word), do: Map.get(builtins(), String.downcase(word))

  @doc """
  Returns the state of a new instance: every member at its initial value, and each nested
  instance at its own.

  Each member that `overrides` names gets the value given there.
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
  Returns the type of `member`, a member of `type`.

  A member that holds an instance of a user block has the type `{:block, name}`. For it,
  the function returns that block's type from the body of `type`, as it reads inside `type`
  (`within/2`).
  So the types that it holds are found in turn. For an array of such instances, it returns
  the array of that type. For each other member, it returns the type of the member.
  """
  def type_of(%__MODULE__{body: %Program{blocks: blocks}}, %Member{type: {:block, name}}),
    do: within(Map.fetch!(blocks, name), blocks)

  # M5-14: an array of instances of a user block so, its elements' type found in turn.
  def type_of(%__MODULE__{body: %Program{blocks: blocks}}, %Member{
        type: {:array, {:block, name}, dims}
      }),
      do: {:array, within(Map.fetch!(blocks, name), blocks), dims}

  def type_of(_type, %Member{type: type}), do: type

  # Published text: decision 154.

  @doc """
  Returns the first value of an array of instances: a tuple of tuples in the order of the
  elements, as for any array (`lib/logex/array.ex`).

  Each element is a new instance of `type` (`initial/2`). `presets` names the members of
  an element by its index, a list of subscripts, and gives their values. These are the
  presets that the compiler gives the element from the instruction that runs it.
  """
  def started({:array, %__MODULE__{} = type, dims}, presets),
    do:
      dims
      |> Logex.Array.indexes()
      |> Enum.map(&initial(type, Map.get(presets || %{}, &1, %{})))
      |> Logex.Array.from_flat(dims)

  @doc """
  Returns a type as a table holds it: its body with an empty `blocks` table.

  The outermost type or program that holds it holds every type inside it 1 time. A type
  that holds no instance of a user block is its own held form.
  """
  def held(%__MODULE__{body: %Program{} = body} = type), do: %{type | body: %{body | blocks: %{}}}

  @doc """
  Returns a held type as it reads inside the outermost type or program whose table is
  `blocks`: its body with that table.

  So each type that its instances name is found there, at any depth. It makes no copy of
  the table, which every type read in this way shares.
  """
  def within(%__MODULE__{body: %Program{} = body} = type, blocks),
    do: %{type | body: %{body | blocks: blocks}}

  @doc "Returns `{:ok, member}` for a member that a program can name, or `:error` for none or a hidden one."
  def member(%__MODULE__{} = type, name), do: found(Enum.find(public(type), &(&1.name == name)))

  defp found(nil), do: :error
  defp found(member), do: {:ok, member}

  @doc """
  Returns the members that a program can name, in the order of the type: its inputs and
  outputs.

  It is a list of the allowed roles, so it has no internal member and no `var` of a user
  block.
  """
  def public(%__MODULE__{members: members}),
    do: Enum.filter(members, &(&1.role in [:input, :output]))

  @doc "Returns the members that logic outside the block can write, in the order of the type."
  def writable(%__MODULE__{} = type), do: Enum.filter(public(type), & &1.write)

  # Published text: decisions 270, 370 and 403.

  @doc """
  Returns the type of a user function block from its compiled body.

  The tags of the body become the members:

  | Tag of the body | Member |
  |---|---|
  | `var_input` | `:input` |
  | `var_output` | `:output` |
  | `var` | `:local` |

  Each member has the type of its tag, so a member that holds an instance of a user block
  names it, `{:block, name}`. It also has the qualifier of its tag, `retain`. A built-in's
  members have none, because they follow their instance.

  The order of the members is the order of the operands of `cal`. First come the tags that
  were declared from Elixir, which have no line, by name. Then come the tags of the source,
  in the order of their declarations. Nothing outside the block writes a member of a user
  block. `elements` is counted from the members, and each type that an instance names is
  read in the `blocks` of the body.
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
  Returns what `cal` takes for an instance of a user block. First the instance, then each
  `var_input` as a value, then each `var_output` as a tag that it writes.

  The inputs and the outputs are in the order of their declarations. This is the
  non-formal CAL of IL.

  Each slot is `{{access, type}, member}`, as the slots of a mnemonic are in
  `Logex.Compiler.instructions/0`, with the member that it fills. The first slot is
  `{{:instance, name}, nil}`.
  """
  def signature(%__MODULE__{name: name, members: members}),
    do: [
      {{:instance, name}, nil}
      | for(%Member{role: :input} = m <- members, do: {{:value, m.type}, m}) ++
          for(%Member{role: :output} = m <- members, do: {{:write, m.type}, m})
    ]

  # Published text: decision 53 and the rules of "Types given".

  @doc """
  Returns `true` if 2 user function block types are 1 version of 1 block, as a compile
  takes them.

  They must have:

  - 1 name and the same members
  - bodies of 1 name, source text, rungs and tag table
  - each type that the first holds in 1 version with the type of its name in the second

  The warnings are no part of a version, and nor is the file that a body was read from. A
  block compiled from its file stamps each warning with the path, in your spelling. A
  block compiled from its text has no path.

  A type compared with itself is 1 term, so the function walks nothing. 2 held types
  (`held/1`) hold no table, so this compares their own bodies. A compile takes the types of
  each name across the tables that it gets, 1 name at a time.

  This is the only definition of a version, for the one-version check of a compile
  (`Logex.Compiler`). It expects 2 types that a compile can give, or their held forms.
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

  # Published text: decisions 53, 54 and 436.

  @doc """
  Returns `true` if `type` is a user function block type that `Logex.compile/2` gives: its
  body is the one that its own source text compiles to.

  For any other value, it returns `false`. It never raises.

  ## What is compiled again

  Each type that the value holds is compiled again from the `source` of its body. These
  are the outermost type and every type in the `blocks` of its body. Each one is compiled as a
  block of its name, over the types that its instances name, as the table holds them
  (`Logex.Compiler.recompiled/4`).

  The result must be exactly what that compile gives. This covers the members, and the
  name, rungs, tag table and warnings of the body.

  No text gives the file that a body keeps. It must be `nil`, or a path to a file named
  after the block, `<name>.ld`, as `Logex.compile_file/1` reads one. That function stamps
  each warning with it.

  The table must be as a compile makes it:

  - Each user block type that the instances reach, at any depth, 1 time, under the name
    that they give it.
  - No other type, and no type that reaches itself.

  Each type is compiled again before any type that names it, because a body is lowered over
  the members of the types that it names.

  ## What is refused

  A type that was edited by hand is refused where you give it. This applies even if a text
  can express its content:

  - a rung edited into another rung, with the text as it was
  - a tag, a member or a warning that was edited, added or removed
  - a source text that was edited, with the body as it was
  - a file that is not such a path
  - a table that lacks a type, holds a type that no instance reaches, or holds a type with a
    table inside it
  - a type with no source text

  A block that `Logex.Compiler.instructionize/3` builds from a parse tree keeps a source
  text that gives its rungs on their lines. The members declared from Elixir are not in it.
  Those are the tags with no line, and they go to the compile again. So a compile takes
  such a type, and a member from Elixir that was edited by hand is refused like any tag.

  ## Cost

  The table holds each type 1 time, so each type is compiled 1 time in a call. The number of
  paths of holders that reach it does not matter. The check is linear in the source text of the types that a
  value holds. Each call compiles them all again (`check/2`).
  """
  def user?(type), do: check(type, %{}) != :error

  # Published text: decisions 53, 54, 432 and 436.

  @doc """
  Returns `{:ok, checked}` if `user?/1` takes `type`, or `:error`.

  Use it when a compile gets several types, or holds them through its tags declared from
  Elixir. `checked` is what the calls before in the same compile checked. Give `%{}` to the
  first call. It maps each type to every version of the types that it names with which it
  was compiled again.

  An earlier type's table can hold the same term, over the same types that it names. Then
  the function does not compile that type again. A compile that gets types, or tags, that
  share what they hold compiles the source of each shared type 1 time. It stays linear in
  the number of different types (`Logex.Declarations.split/4` shares it with the tags).

  Every type that you give is still walked. It is compiled again at full depth where it
  holds something new.

  `checked` is trusted as the calls before made it. A `checked` that a host builds, with a
  type that was edited by hand, answers for that type. A compile starts its own at `%{}`
  and refuses such a type.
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
