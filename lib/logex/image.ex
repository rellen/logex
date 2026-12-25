defmodule Logex.Image do
  @moduledoc false
  # M6-4 (docs/organisation.md §4.13, decisions 273, 277 and 282): the retained image, the
  # plain data a store will hold (M6-5), taken out of an instance or a resource and laid
  # over a new one. Internal: `Logex.Runtime.retained/1,2`, `start/2` and `instance/2` are
  # its doors, and `Logex.Runtime` alone builds the resource, as its opacity requires.
  #
  # A lone instance's image is `%{program: name, kinds: kinds, values: values}`, each
  # keyed by a path inside the instance, as logic names it: `values` every retained leaf,
  # `boxes.cv` to `{:dint, 41}`, its type an elementary type's atom or an array of one,
  # `{:array, :int, [8]}`, with a host's list for its value; `kinds` every instance on the
  # way to a leaf, `boxes` to `"ctu"`, a user block's by its name, `s1` to `"seal"`, an
  # array of instances `{:array, "ton", [4]}`, its elements `lane_t[2].acc` by their
  # subscripts' values. A timer's `last` is never in it: each retained timer starts at
  # the start's `now` (decision 273). A resource's is `%{configuration: name, globals:
  # globals, instances: instances, triggers: triggers}`, `globals` each retained global by
  # name to `{type, value}`, `instances` each instance whose program retains anything by
  # name to its image, and since decision 313 `triggers` each retained global that is a
  # task's `single` by name to its last sample, and since RV-3's review a task whose own
  # last sample is not its trigger's, by the task's name (decision 350). The shape is
  # decision 307's, the maintainer's confirmation of M6-4's; `triggers` decision 313's.

  import Logex.Declarations, only: [is_elementary: 1, is_fitting: 2]

  alias Logex.{Array, Declarations, FbType, Program}
  alias Logex.FbType.Member

  @reals Declarations.reals()

  # Every built-in type's preset member, `pre` and `pv` (Logex.FbType.rules/1), so that a
  # value is looked at for decision 308 only where its last segment is one.
  @preset_members Logex.FbType.builtins()
                  |> Map.values()
                  |> Enum.map(&Logex.FbType.rules(&1).preset)
                  |> Enum.uniq()

  # Decision 385: the built-in kinds a restart puts at rest where held on, `tof` and
  # `tof_ltime` (Logex.FbType.rules/1, their family).
  @tofs for {word, type} <- Logex.FbType.builtins(),
            Logex.FbType.rules(type).family == "tof",
            do: word

  # ---- taken out ----------------------------------------------------------------------

  # A lone instance's image, from its env: one walk of the program's retained paths, so
  # its cost is the retained values' and the paths', whatever else the instance holds.
  def of(%Program{name: name, retained: nil}, _env),
    do: %{program: name, kinds: %{}, values: %{}}

  def of(%Program{name: name, retained: paths} = program, env) do
    {kinds, values} =
      Enum.reduce(paths, {%{}, %{}}, fn path, acc ->
        {_value, acc} = along(path, program, env, acc, &taken/4)
        acc
      end)

    %{program: name, kinds: kinds, values: values}
  end

  # Each value's entry, its type and its host's form; nothing changed.
  defp taken(path, {:array, _type, dims} = whole, value, {kinds, values}),
    do: {value, {kinds, Map.put(values, path, {whole, Array.to_list(value, dims)})}}

  defp taken(path, type, value, {kinds, values}),
    do: {value, {kinds, Map.put(values, path, {type, value})}}

  # The retained globals of a resource, by name, each its type and its value as the
  # resource holds it (retained_globals/2), and their entries, each its host's form
  # (globals/1): decision 488's hand-off picks out the first in the runner and the writer
  # makes the second.
  def retained_globals(globals, values),
    do:
      for(
        %Logex.Configuration.Global{retain: :retain, name: name, type: type} <- globals,
        into: %{},
        do: {name, {type, Map.fetch!(values, name)}}
      )

  def globals(retained),
    do: Map.new(retained, fn {name, {type, value}} -> {name, entry(type, value)} end)

  # Decision 488 (RV-18): the names a program's retained paths start from, the tags an
  # instance's image is taken out of, `boxes` for `boxes`, `s1` for `s1.count` and `gates`
  # for `gates[*].k`, read as along/5 reads a path's first segment.
  def heads(paths) do
    paths
    |> Enum.map(fn path ->
      [first | _rest] = String.split(path, ".", parts: 2)
      {name, _each} = each(first)
      name
    end)
    |> Enum.uniq()
  end

  # Decision 488 (RV-18): a program as the walk of its retained paths reads it, its code
  # left out: its name, its retained paths, the tags they start from and its blocks, each
  # user block's body with no rungs and no tags, as type_of/2 and within/2 read a body for
  # its blocks alone, which within/2 sets from the program's.
  def schema(%Program{retained: paths, tags: tags, blocks: blocks} = program),
    do: %Program{
      name: program.name,
      retained: paths,
      rungs: [],
      tags: Map.take(tags, heads(paths)),
      blocks: Map.new(blocks, fn {name, type} -> {name, bodiless(type)} end)
    }

  defp bodiless(%FbType{body: %Program{}} = type),
    do: %{type | body: %Program{rungs: [], tags: %{}}}

  defp bodiless(type), do: type

  defp entry({:array, _type, dims} = type, value), do: {type, Array.to_list(value, dims)}
  defp entry(type, value), do: {type, value}

  # ---- one walk of a retained path ------------------------------------------------------

  # A retained path of `Program.retained`, `boxes`, `s1.count` or `gates[*].k`, walked
  # through `env`, each instance on the way given its kind and each value under it given
  # to `leaf`, which gives the value to put back and the accumulator: `{env, acc}`.
  # A program handed in and checked, which the host then edited by hand, is trusted, as
  # decision 194 has it, and a walk that reaches a retained path its tags do not give
  # raises a pinned ArgumentError there, as a warm restart's does (M6-2's review). A path
  # the tags give and the env lacks, a tag or a member a plain swap's program declares and
  # its state never held, holds nothing to take out: the walk passes it by, so the image
  # lacks it and `instance/2` starts it at its initial value, as a warm restart does (the
  # review after Milestone 6, c4-api-fuzz-5), where until then it blamed a hand edit.
  defp along(path, %Program{tags: tags, blocks: blocks}, env, acc, leaf) do
    [first | rest] = String.split(path, ".")
    {name, each} = each(first)
    type = typed(Map.fetch!(tags, name).type, blocks)
    held_at(Map.fetch(env, name), {each, rest, {name, type}}, {env, acc, leaf})
  rescue
    _error in [KeyError, BadMapError, FunctionClauseError, ArgumentError, MatchError] ->
      reraise(
        ArgumentError,
        [
          message:
            "the retained image reaches the retained path #{Logex.Lexer.inspected(path)}, which the " <>
              "program's tags do not give: the program was edited by hand after it was " <>
              "handed in and checked"
        ],
        __STACKTRACE__
      )
  end

  defp held_at(:error, _at, {env, acc, _leaf}), do: {env, acc}

  defp held_at({:ok, value}, {each, rest, {name, _type} = at}, {env, acc, leaf}) do
    {value, acc} = down(each, rest, at, value, {acc, leaf})
    {Map.put(env, name, value), acc}
  end

  defp typed({:block, name}, blocks), do: FbType.within(Map.fetch!(blocks, name), blocks)

  defp typed({:array, {:block, name}, dims}, blocks),
    do: {:array, FbType.within(Map.fetch!(blocks, name), blocks), dims}

  defp typed(type, _blocks), do: type

  defp each(segment), do: each_of(:binary.split(segment, "[*]"))

  defp each_of([name, ""]), do: {name, true}
  defp each_of([name]), do: {name, false}

  # `[*]`: every element of an array of instances, the rest of the path in each.
  defp down(true, rest, {path, {:array, type, dims} = whole}, values, {acc, leaf}) do
    acc = kind(path, whole, acc)
    indexed(dims, values, {acc, leaf}, &walk(rest, {Array.name(path, &1), type}, &2, &3))
  end

  defp down(false, rest, at, value, with), do: walk(rest, at, value, with)

  defp walk([], at, value, with), do: whole(at, value, with)

  defp walk([segment | rest], {path, %FbType{} = type}, value, {acc, leaf}) do
    acc = kind(path, type, acc)
    {name, each} = each(segment)
    member = member!(type, name)
    at = {path <> "." <> name, FbType.type_of(type, member)}
    member_down(Map.fetch(value, name), {each, rest, at, name}, {value, acc, leaf})
  end

  defp member_down(:error, _at, {value, acc, _leaf}), do: {value, acc}

  defp member_down({:ok, held}, {each, rest, at, name}, {value, acc, leaf}) do
    {kept, acc} = down(each, rest, at, held, {acc, leaf})
    {Map.put(value, name, kept), acc}
  end

  defp member!(%FbType{members: members}, name), do: Enum.find(members, &(&1.name == name))

  # Everything under a path: an instance's members, a timer's `last` left out, each
  # element of an array of instances, or a value.
  defp whole({path, %FbType{} = type}, value, with),
    do: instance(held?(type, value), {path, type, value}, with)

  defp whole({path, {:array, %FbType{} = type, dims} = array}, values, {acc, leaf}) do
    acc = kind(path, array, acc)

    indexed(dims, values, {acc, leaf}, fn index, value, with ->
      element_whole(held?(type, value), {Array.name(path, index), type, value}, with)
    end)
  end

  defp whole({_path, :clock}, value, {acc, _leaf}), do: {value, acc}
  defp whole({path, type}, value, {acc, leaf}), do: leaf.(path, type, value, acc)

  # Decision 690 (RV-36): a timer or a counter whose map lacks a member, which
  # `Logex.Runtime.retained/2` takes (decision 689), is left out of the image, kind and
  # values, so that `instance/2` starts it at its initial value, as a warm restart does.
  defp held?(%FbType{body: nil, members: members} = type, value),
    do: Enum.all?(members, &is_map_key(value, &1.name)) and not FbType.rtos?(type, value)

  defp held?(_block, _value), do: true

  defp instance(true, {path, %FbType{members: members} = type, value}, {acc, leaf}),
    do: members(members, type, {path, value}, {kind(path, type, acc), leaf})

  defp instance(false, {_path, _type, value}, {acc, _leaf}), do: {value, acc}

  defp element_whole(true, {path, %FbType{members: members} = type, value}, with),
    do: members(members, type, {path, value}, with)

  defp element_whole(false, {_path, _type, value}, {acc, _leaf}), do: {value, acc}

  defp members(members, type, {path, value}, with),
    do:
      Enum.reduce(members, {value, elem(with, 0)}, fn %Member{name: name} = member,
                                                      {value, acc} ->
        member_whole(
          Map.fetch(value, name),
          {path <> "." <> name, FbType.type_of(type, member), name},
          {value, acc, elem(with, 1)}
        )
      end)

  defp member_whole(:error, _at, {value, acc, _leaf}), do: {value, acc}

  defp member_whole({:ok, held}, {path, type, name}, {value, acc, leaf}) do
    {kept, acc} = whole({path, type}, held, {acc, leaf})
    {Map.put(value, name, kept), acc}
  end

  # An instance's kind in the accumulator's kinds, where it keeps kinds: the walk that
  # takes an image out, and the one that finds what a program retains.
  # An element of an array of instances has no kind of its own: its array's names it.
  defp kind(path, _type, acc) when binary_part(path, byte_size(path) - 1, 1) == "]", do: acc

  defp kind(path, type, {kinds, values}) when is_map(kinds),
    do: {Map.put(kinds, path, kind_of(type)), values}

  defp kind(_path, _type, acc), do: acc

  defp kind_of(%FbType{name: name}), do: name
  defp kind_of({:array, %FbType{name: name}, dims}), do: {:array, name, dims}

  # Each element of an array of `dims`, by its index, each row's tuple built once.
  defp indexed(dims, values, with, fun), do: indexed(dims, values, [], with, fun)

  defp indexed([count | dims], values, above, {acc, leaf}, fun),
    do: row(0, {count, dims}, values, {above, leaf, fun}, {[], acc})

  defp row(count, {count, _dims}, _values, _at, {done, acc}),
    do: {done |> Enum.reverse() |> List.to_tuple(), acc}

  defp row(i, {count, dims}, values, {above, leaf, fun} = at, {done, acc}) do
    {kept, acc} = element(dims, elem(values, i), {above ++ [i], leaf, fun}, acc)
    row(i + 1, {count, dims}, values, at, {[kept | done], acc})
  end

  defp element([], value, {index, leaf, fun}, acc), do: fun.(index, value, {acc, leaf})

  defp element(dims, values, {index, leaf, fun}, acc),
    do: indexed(dims, values, index, {acc, leaf}, fun)

  # ---- the image checked ---------------------------------------------------------------

  # A resource's image, every problem a line of one ArgumentError, the matching forgiving
  # a changed configuration and never a broken image.
  def resource!(
        %{configuration: name, globals: globals, instances: instances, triggers: triggers} =
          image,
        config
      )
      when map_size(image) == 4 do
    lines =
      configuration_line(name, config.name) ++
        map_lines(globals, "globals", &global_lines/2) ++
        map_lines(instances, "instances", &instance_lines/2) ++
        map_lines(triggers, "triggers", &trigger_lines/2)

    raised(lines)
  end

  def resource!(other, _config),
    do:
      raise(
        ArgumentError,
        "a resource's retained image is a map of `configuration`, `globals`, `instances` " <>
          "and `triggers`, as Logex.Runtime.retained/1 gives one, got: #{Logex.Lexer.inspected(other)}"
      )

  # Decision 313: a retained `single`'s last sample, by its global's name, a bool's value,
  # of a global the image holds; and since RV-3's review a task's own, by the name of a
  # task, which no global can have. Since decision 389 (the maintainer, 2026-11-01) a
  # sample the start lays back on no task of the configuration is the start's to drop and
  # report, as a changed configuration's (`dropped_triggers/3`), and since the review of
  # RV-10 a name the image holds no global of is a task's sample whatever the
  # configuration now declares by it, a global of that name among them, since the image
  # keeps a global's sample only with its retained global: only a sample that is no bool's
  # value, or a name that is none, is the image's own mistake, where until the review a
  # name the configuration declares as a global was refused (decision 425).
  defp trigger_lines(name, sample),
    do: name_lines(name, "triggers") ++ sample_lines(sample, name)

  # Decision 389 (the maintainer, 2026-11-01), RV-3's question 16: a sample the image holds
  # that the start lays back on no task of the configuration is dropped and reported as a
  # dropped value is (decision 277), `{name, :undeclared}`, a dropped global's reason
  # (decision 425), and the resource starts, where until RV-10 the start was refused; so the
  # runner's fresh start reports it in `status/1`, and decision 360's copy of the store to
  # `<store>.dropped`, RV-5's, made from that start's dropped list, needs nothing of its own
  # for it. Since the review of RV-10 that is every such sample (`laid_samples/3`): a
  # task's own, a round cut short's (decision 350), where the configuration declares no
  # such task with a single, the task taken out, its trigger or a global named as it was,
  # or where the image holds its single's no sample apart from it, which a task's own
  # always has beside it, so that it is of another trigger, the task's single changed; and
  # a global's, where the start keeps that global and no task of the configuration takes
  # its sample, every task on it taken out. A global's sample whose global the start drops
  # goes with the global, reported once by its name.
  def dropped_triggers(%{triggers: triggers}, _config, _kept) when map_size(triggers) == 0,
    do: []

  def dropped_triggers(%{triggers: triggers, globals: globals}, %{tasks: tasks}, kept) do
    kept = MapSet.new(kept)
    laid = MapSet.new(for task <- tasks, name <- laid_samples(triggers, task, kept), do: name)

    for {name, _sample} <- Enum.sort(triggers),
        not MapSet.member?(laid, name),
        not is_map_key(globals, name) or MapSet.member?(kept, name),
        do: {name, :undeclared}
  end

  # The sample a task of the configuration takes from the image, by its name in
  # `triggers`, where its single is a global the start keeps: its own where the image holds
  # its single's sample too and the two differ, as `Logex.Runtime.retained/1` keeps a
  # task's own only beside its trigger's, and otherwise its single's; none where the image
  # holds neither (decision 319).
  defp laid_samples(triggers, %{name: name, single: single}, kept) when is_binary(single),
    do: laid_of(MapSet.member?(kept, single), triggers, {name, single})

  defp laid_samples(_triggers, _task, _kept), do: []

  defp laid_of(false, _triggers, _names), do: []

  defp laid_of(true, triggers, {name, single}),
    do: laid_name(Map.fetch(triggers, name), Map.fetch(triggers, single), {name, single})

  defp laid_name({:ok, own}, {:ok, sample}, {name, _single}) when own !== sample, do: [name]
  defp laid_name(_own, {:ok, _sample}, {_name, single}), do: [single]
  defp laid_name(_own, :error, _names), do: []

  @doc false
  # The last sample a task with a single the start keeps starts at (decisions 305, 313 and
  # 350, and since the review of RV-10 `laid_samples/3`'s rule): the image's own of the
  # task where it holds its single's too and the two differ, else its single's, else the
  # value the start put back, so that nothing fires (decision 319).
  def laid_sample(triggers, {name, single}, globals),
    do: sample_laid(Map.fetch(triggers, name), Map.fetch(triggers, single), {globals, single})

  defp sample_laid({:ok, own}, {:ok, sample}, _value) when own !== sample, do: own
  defp sample_laid(_own, {:ok, sample}, _value), do: sample
  defp sample_laid(_own, :error, {globals, single}), do: Map.fetch!(globals, single)

  defp sample_lines(sample, _name) when is_fitting(:bool, sample), do: []

  defp sample_lines(sample, name),
    do: [
      "`triggers` holds #{Logex.Lexer.inspected(name)} at #{Logex.Lexer.inspected(sample)}, which is no last sample of " <>
        "a trigger, a bool's value"
    ]

  # A lone instance's image.
  def lone!(image, %Program{name: name}) do
    raised(lone_lines(image, "") ++ program_line(image, name))
  end

  defp raised([]), do: :ok
  defp raised(lines), do: raise(ArgumentError, Declarations.told(lines))

  defp configuration_line(name, name), do: []

  defp configuration_line(name, config),
    do: [
      "the retained image is of configuration #{quoted(name)}, and this configuration is " <>
        "#{quoted(config)}: an image starts only the configuration it was taken from"
    ]

  defp quoted(name), do: Logex.Lexer.quoted_text(name)

  defp program_line(%{program: name}, name), do: []

  defp program_line(%{program: name}, program) when is_binary(name),
    do: [
      "the retained image is of program #{quoted(name)}, and this program is " <>
        "#{quoted(program)}: an image starts only an instance of the program it was taken from"
    ]

  defp program_line(_image, _program), do: []

  defp map_lines(map, _what, _fun) when map_size(map) == 0 and not is_struct(map), do: []

  defp map_lines(map, _what, fun) when is_map(map) and not is_struct(map),
    do: map |> Enum.sort() |> Enum.flat_map(fn {key, value} -> fun.(key, value) end)

  defp map_lines(other, what, _fun),
    do: ["the retained image's #{quoted(what)} are no map, got: #{Logex.Lexer.inspected(other)}"]

  defp global_lines(name, entry),
    do:
      name_lines(name, "globals") ++
        entry_lines(entry, "`globals` holds #{Logex.Lexer.inspected(name)}")

  defp instance_lines(name, image),
    do:
      name_lines(name, "instances") ++
        lone_lines(image, "instance #{Logex.Lexer.inspected(name)}: ")

  defp name_lines(name, what) do
    named(Declarations.name?(name), name, what)
  end

  defp named(true, _name, _what), do: []

  defp named(false, name, what),
    do: ["#{quoted(what)} holds #{Logex.Lexer.inspected(name)}, which names no #{singular(what)}"]

  defp singular("globals"), do: "global"
  defp singular("instances"), do: "instance"
  defp singular("triggers"), do: "global"

  defp lone_lines(%{program: program, kinds: kinds, values: values} = image, at)
       when map_size(image) == 3 and is_map(kinds) and not is_struct(kinds) and is_map(values) and
              not is_struct(values) do
    parsed_kinds = Map.new(kinds, fn {path, kind} -> {canonical(path), {parsed(path), kind}} end)

    program_lines(program, at) ++
      Enum.flat_map(Enum.sort(kinds), &kind_lines(&1, parsed_kinds, at)) ++
      one_path_lines(kinds, "`kinds`", at) ++
      Enum.flat_map(Enum.sort(values), &value_lines(&1, parsed_kinds, at)) ++
      one_path_lines(values, "`values`", at)
  end

  defp lone_lines(other, at),
    do: [
      "#{at}a retained image is a map of `program`, `kinds` and `values`, as " <>
        "Logex.Runtime.retained/2 gives one, got: #{Logex.Lexer.inspected(other)}"
    ]

  # Decision 312: two entries whose paths name one element by its value, `tl[01].acc` and
  # `tl[1].acc`, are one path given twice.
  defp one_path_lines(map, what, at),
    do:
      map
      |> Map.keys()
      |> Enum.group_by(&canonical/1)
      |> Enum.sort()
      |> Enum.flat_map(&one_path(&1, what, at))

  defp one_path({_path, [_one]}, _what, _at), do: []

  defp one_path({path, paths}, what, at),
    do: [
      "#{at}#{what} holds #{paths |> Enum.sort() |> Declarations.named(&"#{quoted(&1)}", " and ", " and ")}, " <>
        "which name one path, #{quoted(path)}"
    ]

  defp program_lines(program, at) do
    program_named(Declarations.name?(program), program, at)
  end

  defp program_named(true, _program, _at), do: []

  defp program_named(false, program, at),
    do: [
      "#{at}the image's `program` is #{Logex.Lexer.inspected(program)}, which names no program"
    ]

  defp kind_lines({path, kind}, kinds, at), do: kind_at(parsed(path), path, kind, kinds, at)

  defp kind_at({:error, _}, path, _kind, _kinds, at),
    do: ["#{at}`kinds` holds #{Logex.Lexer.inspected(path)}, which is no path"]

  defp kind_at(segments, path, kind, kinds, at),
    do:
      kind_word_lines(kind, path, at) ++
        whole_lines(segments, path, "`kinds`", at) ++
        above_lines(segments, kinds, {path, "`kinds`"}, at)

  defp kind_word_lines(kind, path, at) when is_binary(kind),
    do: kind_word(Declarations.name?(kind), kind, path, at)

  defp kind_word_lines({:array, kind, dims}, path, at) when is_binary(kind),
    do: kind_word(Declarations.name?(kind) and dims?(dims), {:array, kind, dims}, path, at)

  defp kind_word_lines(kind, path, at), do: kind_word(false, kind, path, at)

  defp kind_word(true, _kind, _path, _at), do: []

  defp kind_word(false, kind, path, at),
    do: [
      "#{at}`kinds` holds #{quoted(path)} as #{Logex.Lexer.inspected(kind)}, which is no kind of instance: a " <>
        "built-in's or a block's name, or {:array, name, sizes}"
    ]

  defp value_lines({path, entry}, kinds, at),
    do: value_at(parsed(path), path, entry, kinds, at)

  defp value_at({:error, _}, path, _entry, _kinds, at),
    do: ["#{at}`values` holds #{Logex.Lexer.inspected(path)}, which is no path"]

  defp value_at(segments, path, entry, kinds, at),
    do:
      entry_lines(entry, "#{at}`values` holds #{quoted(path)}") ++
        whole_lines(segments, path, "`values`", at) ++
        both_lines(Map.has_key?(kinds, canonical(path)), path, at) ++
        clock_lines(segments, kinds, path, at) ++
        above_lines(segments, kinds, {path, "`values`"}, at)

  defp entry_lines({type, _value}, at), do: type_lines(type?(type), type, at)

  defp entry_lines(other, at),
    do: ["#{at} as #{Logex.Lexer.inspected(other)}, which is no {type, value}"]

  defp type_lines(true, _type, _at), do: []

  defp type_lines(false, type, at),
    do: [
      "#{at} of the type #{Logex.Lexer.inspected(type)}, which is no type of a retained value: an " <>
        "elementary type's atom, or {:array, type, sizes}"
    ]

  defp type?(type) when is_elementary(type), do: true
  defp type?({:array, type, dims}) when is_elementary(type), do: dims?(dims)
  defp type?(_type), do: false

  defp dims?(dims) when is_list(dims) and length(dims) in 1..3,
    do: Enum.all?(dims, &(is_integer(&1) and &1 > 0)) and Array.size(dims) <= Array.max_elements()

  defp dims?(_dims), do: false

  # An array is retained whole, so no entry is one of its elements.
  defp whole_lines(segments, path, what, at), do: last_whole(List.last(segments), path, what, at)

  defp last_whole({_name, nil}, _path, _what, _at), do: []

  defp last_whole({_name, _index}, path, what, at),
    do: ["#{at}#{what} holds #{quoted(path)}, an element: an array is retained whole"]

  defp both_lines(false, _path, _at), do: []

  defp both_lines(true, path, at),
    do: [
      "#{at}`kinds` and `values` both hold #{quoted(path)}, which is an instance or a value, never both"
    ]

  # Decision 273: a timer's `last` is never in an image.
  defp clock_lines(segments, kinds, path, at) do
    clocked(List.last(segments), above_kind(segments, kinds), path, at)
  end

  defp clocked({"last", nil}, kind, path, at) when is_binary(kind),
    do: clocked_kind(FbType.rules(FbType.builtin(kind)), path, at)

  defp clocked(_segment, _kind, _path, _at), do: []

  defp clocked_kind(%{kind: :timer}, path, at),
    do: [
      "#{at}`values` holds #{quoted(path)}, a timer's clock, which no image holds: each retained " <>
        "timer starts at the start's `now`"
    ]

  defp clocked_kind(_rules, _path, _at), do: []

  # The kind of the instance a path's last segment is a member of, an array's elements'.
  defp above_kind(segments, kinds) when length(segments) > 1,
    do: element_kind(Map.get(kinds, key(Enum.drop(segments, -1))))

  defp above_kind(_segments, _kinds), do: nil

  defp element_kind({_segments, {:array, kind, _dims}}), do: kind
  defp element_kind({_segments, kind}), do: kind
  defp element_kind(nil), do: nil

  # Every instance above an entry is a kind the image holds: each segment's instance, an
  # element's its array's, of the right shape.
  defp above_lines(segments, kinds, {path, what}, at) do
    segments
    |> Enum.drop(-1)
    |> Enum.scan([], &(&2 ++ [&1]))
    |> Enum.flat_map(&above(Map.get(kinds, key(&1)), List.last(&1), key(&1), {path, what, at}))
  end

  defp above(nil, _segment, above, {path, what, at}),
    do: [
      "#{at}#{what} holds #{quoted(path)}, under #{quoted(above)}, which `kinds` does not hold"
    ]

  defp above({_segments, {:array, _kind, dims}}, {_name, index}, above, {path, what, at})
       when is_list(index) do
    in_array(is_list(dims) and length(index) == length(dims) and within?(index, dims), above, {
      path,
      what,
      at
    })
  end

  defp above({_segments, {:array, _kind, _dims}}, {_name, nil}, above, {path, what, at}),
    do: [
      "#{at}#{what} holds #{quoted(path)}, under #{quoted(above)}, an array of instances, by no element"
    ]

  defp above({_segments, _kind}, {_name, index}, above, {path, what, at}) when is_list(index),
    do: [
      "#{at}#{what} holds #{quoted(path)}, by an element of #{quoted(above)}, which is no array of instances"
    ]

  defp above(_kind, _segment, _above, _at), do: []

  defp in_array(true, _above, _at), do: []

  defp in_array(false, above, {path, what, at}),
    do: ["#{at}#{what} holds #{quoted(path)}, by an element outside #{quoted(above)}'s sizes"]

  defp within?(index, dims), do: Enum.all?(Enum.zip(index, dims), fn {i, n} -> i < n end)

  # ---- paths ------------------------------------------------------------------------------

  # A path as segments, each `{name, nil}` or an element's `{name, index}`, or `{:error, path}`.
  defp parsed(path) when is_binary(path),
    do: segments(:binary.split(path, ".", [:global]), [], path)

  defp parsed(path), do: {:error, path}

  defp segments([], done, _path), do: Enum.reverse(done)

  defp segments([segment | rest], done, path),
    do: segment(Logex.Name.element(segment), segment, {rest, done, path})

  defp segment(nil, name, {rest, done, path}),
    do: segment_named(Declarations.name?(name), {name, nil}, {rest, done, path})

  # Since the review of M6-4 each subscript is checked before it is read, digits alone;
  # since decision 312 one written with leading zeros, `tl[01]`, names the element of its
  # value, `tl[1]`, as a literal subscript in a rung does (decision 202).
  defp segment({name, subscripts}, whole, {rest, done, path}),
    do:
      subscripted(
        Declarations.name?(name) and String.ends_with?(whole, "]") and
          Enum.all?(subscripts, &value?/1),
        {name, subscripts},
        {rest, done, path}
      )

  defp subscripted(true, {name, subscripts}, at),
    do: segment_named(true, {name, Enum.map(subscripts, &String.to_integer/1)}, at)

  defp subscripted(false, segment, at), do: segment_named(false, segment, at)

  defp segment_named(true, segment, {rest, done, path}),
    do: segments(rest, [segment | done], path)

  defp segment_named(false, _segment, {_rest, _done, path}), do: {:error, path}

  defp value?(text), do: String.match?(text, ~r/\A[0-9]+\z/)

  # A path as logic names it, each subscript by its value (decision 312): `tl[01].acc` is
  # `tl[1].acc`. A path that is none stays as it was, for the check's line.
  defp canonical(path) when is_binary(path), do: zero_at(:binary.match(path, ["[0", ",0"]), path)
  defp canonical(path), do: path

  defp zero_at(:nomatch, path), do: path
  defp zero_at(_found, path), do: canonical_of(parsed(path), path)

  defp canonical_of({:error, _}, path), do: path
  defp canonical_of(segments, path), do: zeroed(:binary.match(path, ["[0", ",0"]), segments, path)

  # Only a subscript that starts with a 0 may be written otherwise than as its value.
  defp zeroed(:nomatch, _segments, path), do: path
  defp zeroed(_found, segments, _path), do: Enum.map_join(segments, ".", &written/1)

  # The kinds key of an instance: its segments, its own subscript left off.
  defp key(segments) do
    {name, _index} = List.last(segments)
    segments |> Enum.drop(-1) |> Enum.map(&written/1) |> Kernel.++([name]) |> Enum.join(".")
  end

  defp written({name, nil}), do: name
  defp written({name, index}), do: Array.name(name, index)

  # ---- the matching (decision 277) --------------------------------------------------------

  # A lone instance's image laid over `env`, its fresh env: `{env, dropped, held_on}`, each
  # kept value where the program declares its path retained, of exactly its type, the value
  # fitting it, under instances of the kinds the image holds, and the rest dropped, each
  # once by its path, `prefix` before it, with its reason; and since decision 385 whether a
  # `tof` it kept holds `.en` at 1, so that `Logex.Runtime` walks the instance to put it at
  # rest only then.
  def matched(%Program{} = program, env, %{kinds: kinds, values: values}, prefix) do
    wanted = wanted(program, env)
    kinds = Map.new(kinds, &parsed_kind/1)
    values = values |> Enum.map(&parsed_value/1) |> Enum.sort()

    {statuses, dropped} =
      Enum.reduce(Enum.sort(kinds), {%{}, []}, fn {path, _kind}, acc ->
        {_status, acc} = status(path, kinds, {program, wanted}, acc)
        acc
      end)

    {kept, dropped} =
      Enum.reduce(values, {%{}, dropped}, fn {path, segments, entry}, {kept, dropped} ->
        valued(
          above_ok?(segments, statuses),
          {path, segments, entry},
          {program, wanted, kinds},
          {kept, dropped}
        )
      end)

    {laid(program, env, kept),
     dropped |> collapsed(kinds) |> ordered() |> Enum.map(&prefixed(&1, prefix)),
     Enum.any?(kinds, &held_on?(&1, kept))}
  end

  # A kept `tof`, or an element of a kept array of them, whose `.en` is 1: one pass of the
  # kinds, one an instance, so that a start pays a look-up an instance and no more where
  # it keeps none.
  defp held_on?({key, {_segments, kind}}, kept) when kind in @tofs,
    do: Map.get(kept, key <> ".en") == 1

  defp held_on?({key, {_segments, {:array, kind, dims}}}, kept) when kind in @tofs,
    do: Enum.any?(Array.indexes(dims), &(Map.get(kept, Array.name(key, &1) <> ".en") == 1))

  defp held_on?(_kind, _kept), do: false

  defp prefixed({path, reason}, prefix), do: {prefix <> path, reason}

  # Each path read once, keyed as logic names it, a subscript by its value (decision 312).
  defp parsed_kind({path, kind}) do
    segments = parsed(path)
    {canonical_of(segments, path), {segments, kind}}
  end

  defp parsed_value({path, entry}) do
    segments = parsed(path)
    {canonical_of(segments, path), segments, entry}
  end

  # Since the review of M6-4, drops in path order segment by segment, an element by its
  # subscripts' values, `g[2].k` before `g[10].k`, where the path's text put it after;
  # since decision 310 `g[*].k`, every element's, before any one element's.
  def ordered(dropped), do: Enum.sort_by(dropped, fn {path, _reason} -> order_key(path) end)

  defp order_key(path), do: path |> :binary.split(".", [:global]) |> Enum.map(&order_segment/1)

  defp order_segment(segment), do: order_split(Logex.Name.element(segment), segment)

  defp order_split(nil, segment), do: {segment, []}
  defp order_split({name, subscripts}, _segment), do: {name, Enum.map(subscripts, &order_of/1)}

  defp order_of("*"), do: -1
  defp order_of(digits), do: String.to_integer(digits)

  # Decision 310 (the maintainer, 2026-10-30): where every element of an array of
  # instances drops the same member for the same reason, the drop is reported once,
  # `gates[*].j`, decision 259's path form; where the elements differ, each by its
  # element. The innermost arrays first, so that an array of blocks inside one, each of
  # whose elements drops `ws[*].x`, is reported `hs[*].ws[*].x`.
  defp collapsed(dropped, kinds) do
    kinds
    |> Enum.flat_map(&instance_array/1)
    |> Enum.sort_by(fn {key, _count} -> -length(:binary.split(key, ".", [:global])) end)
    |> Enum.reduce(dropped, &collapsed_in/2)
  end

  defp instance_array({key, {_segments, {:array, _kind, dims}}}), do: [{key, Array.size(dims)}]
  defp instance_array(_kind), do: []

  defp collapsed_in({key, count}, dropped) do
    {inside, rest} = Enum.split_with(dropped, &in_element?(&1, key <> "["))

    inside
    |> Enum.group_by(fn {path, reason} -> {element_rest(path, key), reason} end)
    |> Enum.flat_map(&every_element(&1, key, count))
    |> Kernel.++(rest)
  end

  defp in_element?({path, _reason}, start), do: String.starts_with?(path, start)

  # What follows an element's subscripts, `j` for `gates[3].j`.
  defp element_rest(path, key) do
    [_subscripts, rest] =
      :binary.split(binary_part(path, byte_size(key), byte_size(path) - byte_size(key)), "].")

    rest
  end

  defp every_element({{rest, reason}, drops}, key, count) when length(drops) == count,
    do: [{key <> "[*]." <> rest, reason}]

  defp every_element({_group, drops}, _key, _count), do: drops

  # What a program retains, its kinds and values, from its fresh env.
  defp wanted(%Program{retained: nil}, _env), do: {%{}, %{}}

  defp wanted(%Program{retained: paths} = program, env),
    do:
      Enum.reduce(paths, {%{}, %{}}, fn path, acc ->
        {_value, acc} =
          along(path, program, env, acc, fn path, type, value, {kinds, values} ->
            {value, {kinds, Map.put(values, path, {type, value})}}
          end)

        acc
      end)

  # An instance's kind matched, its ancestors' first: `:ok`, or `:dropped`, reported
  # once, every entry under it silent.
  defp status(path, kinds, at, {statuses, _dropped} = acc) do
    status_of(Map.fetch(statuses, path), path, kinds, at, acc)
  end

  defp status_of({:ok, status}, _path, _kinds, _at, acc), do: {status, acc}

  defp status_of(:error, path, kinds, at, acc) do
    {segments, kind} = Map.fetch!(kinds, path)
    {up, {statuses, dropped}} = above_status(Enum.drop(segments, -1), kinds, at, acc)
    {status, dropped} = own_kind(up, {path, kind}, segments, at, dropped)
    {status, {Map.put(statuses, path, status), dropped}}
  end

  defp above_status([], _kinds, _at, acc), do: {:ok, acc}

  defp above_status(segments, kinds, at, acc), do: status(key(segments), kinds, at, acc)

  defp own_kind(:ok, {path, kind}, segments, {program, {wanted_kinds, _values}}, dropped),
    do: judged(kind, Map.get(wanted_kinds, path), {path, segments, program}, dropped)

  defp own_kind(_dropped, _kind, _segments, _at, dropped), do: {:silent, dropped}

  # Declared, of exactly its type, retained; for a value, fitting too.
  defp judged(stored, stored, _at, dropped), do: {:ok, dropped}

  defp judged(stored, nil, {path, segments, program}, dropped),
    do: unwanted(stored, type_at(segments, program), path, dropped)

  defp judged(stored, now, {path, _segments, _program}, dropped),
    do: {:dropped, [{path, changed(stored, now)} | dropped]}

  defp unwanted(_stored, :undeclared, path, dropped),
    do: {:dropped, [{path, :undeclared} | dropped]}

  defp unwanted(stored, stored, path, dropped), do: {:dropped, [{path, :unretained} | dropped]}

  defp unwanted(stored, now, path, dropped),
    do: {:dropped, [{path, changed(stored, now)} | dropped]}

  defp changed({:array, type, from}, {:array, type, to}), do: {:resized, from, to}
  defp changed(stored, now), do: {:retyped, stored, now}

  defp above_ok?({:error, _}, _statuses), do: false

  defp above_ok?(segments, statuses),
    do:
      segments
      |> Enum.drop(-1)
      |> Enum.scan([], &(&2 ++ [&1]))
      |> Enum.all?(&(Map.fetch!(statuses, key(&1)) == :ok))

  defp valued(false, _entry, _at, acc), do: acc

  defp valued(
         true,
         {path, segments, {type, value}},
         {program, {_kinds, wanted}, kinds},
         {kept, dropped}
       ) do
    {now, fresh} = Map.get(wanted, path, {nil, nil})

    valued_as(
      judged(type, now, {path, segments, program}, dropped),
      {path, type, value},
      {preset?(segments, kinds) and given?(segments, program), fresh},
      {kept, dropped}
    )
  end

  defp valued_as({:ok, dropped}, {path, type, value}, preset, {kept, _dropped}),
    do: fitted(taken(type, value), path, preset, {kept, dropped})

  defp valued_as({:dropped, dropped}, _entry, _preset, {kept, _dropped}), do: {kept, dropped}

  defp fitted({:ok, value}, path, {false, _fresh}, {kept, dropped}),
    do: {Map.put(kept, path, value), dropped}

  # Decision 308 (the maintainer, 2026-10-30): a timer's or counter's preset follows the
  # program, not the image, as an edit's switch moves it: the fresh instance's, the
  # number on the instruction that runs it, is kept, and a stored one that differs is
  # reported, `{"lube.pre", {:preset, 360000000, 180000000}}`; its `.acc` or `.cv`, its
  # done bits and its edge memory are kept as any member is. Since decision 378 only where
  # an instruction gives it (`given?/2`).
  defp fitted({:ok, fresh}, _path, {true, fresh}, acc), do: acc

  defp fitted({:ok, stored}, path, {true, fresh}, {kept, dropped}),
    do: {kept, [{path, {:preset, stored, fresh}} | dropped]}

  defp fitted(:misfit, path, _preset, {kept, dropped}), do: {kept, [{path, :misfit} | dropped]}

  # Whether a path is a built-in instance's preset member, `pre` of a timer or `pv` of a
  # counter (Logex.FbType.rules/1), its kind the stored one, which by now is the
  # program's.
  defp preset?(segments, kinds), do: preset_at(List.last(segments), segments, kinds)

  defp preset_at({name, nil} = last, segments, kinds) when name in @preset_members,
    do: preset_of(above_kind(segments, kinds), last)

  defp preset_at(_last, _segments, _kinds), do: false

  defp preset_of(kind, {name, nil}) when is_binary(kind),
    do: preset_member(FbType.rules(FbType.builtin(kind))) == name

  defp preset_of(_kind, _segment), do: false

  defp preset_member(%{preset: member}), do: member
  defp preset_member(nil), do: nil

  # Decision 378 (the maintainer, 2026-11-01): whether an instruction of the program gives
  # the preset at `segments`, a built-in's preset member by now: the number the compiler
  # took from the instruction that runs the instance into its initial value, the tag's, an
  # element's by its index and each member's on the way, as `Logex.Program.initial_env/1`
  # starts it. A preset no instruction gives, a retained `ton t` the program declares and
  # runs no `ton` on, `t.pre` written by logic or by no one, is kept from the image as any
  # member is and reported as nothing, as a warm restart keeps it and as Logix's tag memory
  # would; one an instruction gives follows the program (decision 308).
  defp given?([{name, index} | rest], %Program{tags: tags, blocks: blocks}) do
    %Logex.Tag{type: type, initial: initial} = Map.fetch!(tags, name)
    given_at(element(typed(type, blocks), index), at_index(initial, index), rest)
  end

  defp given_at(%FbType{body: nil}, initial, [{member, nil}]),
    do: is_map(initial) and is_map_key(initial, member)

  defp given_at(%FbType{} = type, _initial, [{name, index} | rest]) do
    %Member{initial: initial} = member = member!(type, name)
    given_at(element(FbType.type_of(type, member), index), at_index(initial, index), rest)
  end

  defp element({:array, type, _dims}, index) when is_list(index), do: type
  defp element(type, nil), do: type

  defp at_index(initial, nil), do: initial
  defp at_index(initial, index) when is_map(initial), do: Map.get(initial, index)
  defp at_index(_none, _index), do: nil

  # A stored value taken as a state's is (decisions 171 to 188), an integer or a bool of
  # its type's range, a real of its type's values, an array a host's list of its shape:
  # `{:ok, value}` or `:misfit`. Since decision 311 (the maintainer, 2026-10-30) an integer
  # stored for a real is taken by a host input's rule, at its nearest real, one past the
  # real's range a misfit; a float for an integer, or a value of no number, still one.
  def taken({:array, type, dims}, list) when type in @reals,
    do: listed(Array.listed?(list, dims, &match?({:ok, _}, taken(type, &1))), list, {type, dims})

  def taken({:array, type, dims}, list),
    do: listed(Array.listed?(list, dims, &match?({:ok, _}, taken(type, &1))), list, nil)

  def taken(type, value) when is_fitting(type, value), do: {:ok, value}

  def taken(type, value) when type in @reals and is_integer(value),
    do: in_range(Logex.Real.in_range?(type, value), type, value)

  def taken(type, value) when type in @reals,
    do: real_value(Logex.Real.value?(type, value), value)

  def taken(_type, _value), do: :misfit

  defp in_range(true, type, value), do: {:ok, Logex.Real.nearest(type, value)}
  defp in_range(false, _type, _value), do: :misfit

  defp real_value(true, value), do: {:ok, value}
  defp real_value(false, _value), do: :misfit

  defp listed(false, _list, _real), do: :misfit
  defp listed(true, list, nil), do: {:ok, list}
  defp listed(true, list, {type, dims}), do: {:ok, reals(list, dims, type)}

  defp reals(list, [_count], type), do: Enum.map(list, &elem(taken(type, &1), 1))
  defp reals(list, [_count | dims], type), do: Enum.map(list, &reals(&1, dims, type))

  # The type a program declares at a path, in the image's words, or `:undeclared`.
  defp type_at([{name, index} | rest], %Program{tags: tags, blocks: blocks}),
    do: tag_at(Map.fetch(tags, name), {index, rest}, blocks)

  defp tag_at(:error, _at, _blocks), do: :undeclared

  defp tag_at({:ok, %Logex.Tag{type: type}}, {index, rest}, blocks),
    do: inside(typed(type, blocks), index, rest)

  defp inside(type, nil, []), do: image_type(type)

  # An element of an array of instances: its subscripts are within the array's sizes by
  # now, the array's kind matched, sizes and all, and the image's check holding the
  # subscripts to the stored ones.
  defp inside({:array, %FbType{} = type, _dims}, index, [{name, below} | rest])
       when is_list(index),
       do: member_inside(member!(type, name), type, {below, rest})

  defp inside(%FbType{} = type, nil, [{name, index} | rest]),
    do: member_inside(member!(type, name), type, {index, rest})

  defp inside(_type, _index, _rest), do: :undeclared

  defp member_inside(nil, _type, _at), do: :undeclared

  defp member_inside(member, type, {index, rest}),
    do: inside(FbType.type_of(type, member), index, rest)

  defp image_type(%FbType{} = type), do: kind_of(type)
  defp image_type({:array, %FbType{}, _dims} = type), do: kind_of(type)
  defp image_type(type), do: type

  # The kept values laid over the fresh env: one walk of the retained paths, each leaf the
  # kept value where there is one, an array's made a tuple, and the fresh one otherwise.
  defp laid(_program, env, kept) when map_size(kept) == 0, do: env

  defp laid(%Program{retained: paths} = program, env, kept),
    do:
      Enum.reduce(paths, env, fn path, env ->
        {env, nil} = along(path, program, env, nil, &put_back(&1, &2, &3, &4, kept))
        env
      end)

  defp put_back(path, type, value, nil, kept), do: {held(Map.fetch(kept, path), type, value), nil}

  defp held({:ok, list}, {:array, _type, dims}, _fresh), do: Array.from_list(list, dims, & &1)

  defp held({:ok, value}, _type, _fresh), do: value
  defp held(:error, _type, fresh), do: fresh

  # The retained globals of an image laid over a resource's: `{globals, dropped, kept}`,
  # `kept` the names of those it put back.
  def matched_globals(declared, values, stored) do
    by_name = Map.new(declared, &{&1.name, &1})

    {values, dropped, kept} =
      Enum.reduce(Enum.sort(stored), {values, [], []}, fn {name, {type, value}}, acc ->
        global(Map.get(by_name, name), {name, type, value}, acc)
      end)

    {values, Enum.reverse(dropped), kept}
  end

  defp global(nil, {name, _type, _value}, {values, dropped, kept}),
    do: {values, [{name, :undeclared} | dropped], kept}

  defp global(%{type: now}, {name, type, _value}, {values, dropped, kept}) when now != type,
    do: {values, [{name, changed(type, now)} | dropped], kept}

  defp global(%{retain: retain}, {name, _type, _value}, {values, dropped, kept})
       when retain != :retain,
       do: {values, [{name, :unretained} | dropped], kept}

  defp global(_global, {name, type, value}, acc),
    do: fitted_global(taken(type, value), {name, type}, acc)

  defp fitted_global({:ok, value}, {name, type}, {values, dropped, kept}),
    do: {Map.put(values, name, stored(type, value)), dropped, [name | kept]}

  defp fitted_global(:misfit, {name, _type}, {values, dropped, kept}),
    do: {values, [{name, :misfit} | dropped], kept}

  defp stored({:array, _type, dims}, list), do: Array.from_list(list, dims, & &1)
  defp stored(_type, value), do: value
end
