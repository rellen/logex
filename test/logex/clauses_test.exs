defmodule Logex.ClausesTest do
  @moduledoc """
  Decision 264: CLAUDE.md's rule, multiple function clauses and not conditionals, held on
  the walks' and the end-to-end tests' oracles. Each module of the walks' files,
  `api_contract*.exs`, names its draws, the functions that draw a program, an input, a step
  or a fault at random or write a drawn program as text, in `@draws`; a `case`, `cond`,
  `if` or `unless`, and since decision 655 a `with` or a `&&`, lies only in one of them,
  and every other function, macro and test, each
  oracle and the harness that compares it with logex, and every other form of a module's
  body, a `setup`, a module attribute's anonymous function or the body's own code, is
  clauses. `end_to_end_test.exs` holds none, nor does `readme_test.exs`, the harness that
  runs README's examples, nor `scripts/page.exs`, the reading of a page the harness reads
  through, nor any example, a script under `examples/` (decision 517 (b)),
  and in each file the code outside every module, its top level, is
  read as a module's body is. A script under `scripts/` is in the manner of
  `scripts/failed.exs`: it may hold a `case`, a `with` and a `&&`, and no `cond`, `if` or
  `unless`. The files are read as syntax trees, so that a
  conditional in a string, a comment or a heredoc is none and one written inline,
  `if(x, do: 1, else: 0)`, or through its module, `Kernel.if(x, do: 1)`, is one.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  # Decision 655: `with` and `&&` are conditionals too, everywhere but in a script of
  # scripts/ other than `page.exs`, and in a draw; `||` is not one, provisional (PLAN.md's
  # RV-35, question 9).
  @kinds [:case, :cond, :if, :unless, :with, :&&]
  @scripted [:cond, :if, :unless]
  @defs [:def, :defp, :defmacro, :defmacrop]
  @kernel [[:Kernel], [:Kernel, :SpecialForms]]
  @each_example "Module.concat(Logex.ReadmeTest, Logex.ReadmeTest.Examples.named(example))"
  @top "the file's top level"

  # Decision 515 (d), RV-25: the contract walks are in these files, one a family of
  # walks, and what more than one uses in the helper, so that a file added or gone is
  # seen here.
  @walks ~w(
    api_contract_array_test.exs api_contract_config_edit_test.exs
    api_contract_counter_timer_test.exs api_contract_edit_test.exs api_contract_helper.exs
    api_contract_hold_test.exs api_contract_number_test.exs
    api_contract_pulse_jump_test.exs api_contract_resource_test.exs
    api_contract_retain_test.exs api_contract_runner_test.exs api_contract_test.exs
    api_contract_type_test.exs
  )

  test "a walk's conditional lies only in a draw its module names, and each draw named is one of its functions" do
    paths = Enum.sort(Path.wildcard(Path.join(@root, "test/logex/api_contract*.exs")))
    assert Enum.map(paths, &Path.basename/1) == @walks
    read = Enum.flat_map(paths, &modules/1)

    # The walks name their draws; a module inside one, a seam's stand-in, holds none, and
    # nor do the life walk, whose draws are the runner walk's, and the helper.
    drawing =
      for {module, %{draws: [_ | _]}} <- read, do: module

    assert Enum.sort(drawing) == [
             Logex.ApiContractTest,
             Logex.ApiContractTest.ArrayWalk,
             Logex.ApiContractTest.ConfigEditWalk,
             Logex.ApiContractTest.CounterTimerWalk,
             Logex.ApiContractTest.CrossTypeWalk,
             Logex.ApiContractTest.EditWalk,
             Logex.ApiContractTest.HoldWalk,
             Logex.ApiContractTest.NumberWalk,
             Logex.ApiContractTest.PulseJumpWalk,
             Logex.ApiContractTest.ResourceWalk,
             Logex.ApiContractTest.RetainWalk,
             Logex.ApiContractTest.RunnerWalk
           ]

    for {module, %{draws: draws, functions: functions, conditionals: conditionals}} <- read do
      assert draws -- functions == [], "#{inspect(module)} names draws it does not define"

      outside = for {name, line, kind} <- conditionals, name not in draws, do: {name, line, kind}
      assert outside == [], "#{inspect(module)}: a conditional outside the draws"
    end
  end

  test "an end-to-end test's oracle, and every function and test beside it, holds no conditional" do
    path = Path.join(@root, "test/logex/end_to_end_test.exs")

    for {module, %{conditionals: conditionals}} <- modules(path),
        do: assert(conditionals == [], inspect(module))
  end

  test "README's examples' harness, and every function and test beside it, holds no conditional" do
    path = Path.join(@root, "test/logex/readme_test.exs")
    modules = modules(path)
    assert Map.has_key?(modules, Logex.ReadmeTest.Examples)
    # The module each example is, defined by a `for`, is read too, and so is the `for`
    # itself, at the file's top level.
    assert Map.has_key?(modules, Module.concat([@each_example]))
    assert Map.has_key?(modules, @top)

    for {module, %{conditionals: conditionals}} <- modules,
        do: assert(conditionals == [], inspect(module))
  end

  # The harness reads each page through `scripts/page.exs` (decision 546 (d)), the one
  # reading of a page every script shares: it is the harness's own, and holds no
  # conditional, a `case` no more than an `if`.
  test "the reading of a page the examples' harness reads through holds no conditional" do
    modules = modules(Path.join(@root, "scripts/page.exs"))
    assert Map.has_key?(modules, Page)

    for {module, %{conditionals: conditionals}} <- modules,
        do: assert(conditionals == [], inspect(module))
  end

  # The scripts' manner, `scripts/failed.exs`'s and `scripts/changelog.exs`'s: a `case`
  # where a value is told apart, function clauses for the rest, and no `cond`, `if` or
  # `unless`.
  test "a script under scripts/ holds no cond, if or unless" do
    scripts = Path.wildcard(Path.join(@root, "scripts/*.exs"))

    assert Enum.sort(Enum.map(scripts, &Path.basename/1)) ==
             ~w(changelog.exs draw.exs failed.exs page.exs pictures.exs prose.exs site.exs)

    found =
      for path <- scripts,
          {module, %{conditionals: conditionals}} <- modules(path),
          {owner, line, kind} <- conditionals,
          kind in @scripted,
          do: {Path.basename(path), module, owner, line, kind}

    assert found == []
  end

  # Decision 517 (b): README's examples, shipped as scripts under `examples/`, are held to
  # the rule as their harness is, each script read whole, a module it defines and its top
  # level alike.
  test "README's examples, each script under examples/, hold no conditional" do
    scripts = Path.wildcard(Path.join(@root, "examples/**/*.exs"))
    assert Enum.map(scripts, &Path.basename/1) -- ["mix.exs"] != []

    for path <- scripts,
        {module, %{conditionals: conditionals}} <- modules(path),
        do: assert(conditionals == [], "#{Path.relative_to(path, @root)}: #{inspect(module)}")
  end

  # The rule in `lib/` itself (decision 264, CLAUDE.md's Conventions), read as the walks'
  # are, from each file's syntax tree, so that a conditional written inline, `if(x, do:
  # 1)`, or through its module is found, and one in a moduledoc's example is none: the
  # parser's three `case`s alone. The review after Milestone 6 (a7-docs-9) found that
  # `instance_array_test.exs`'s reading of lines took an example in `Logex.Runner`'s
  # moduledoc for the runner's one and could see no inline form.
  test "lib/ holds no conditional, inline or in a block, but the parser's three `case`s" do
    found =
      for path <- Path.wildcard(Path.join(@root, "lib/**/*.ex")),
          {_module, %{conditionals: conditionals}} <- modules(path),
          {_owner, _line, kind} <- conditionals,
          do: {Path.relative_to(path, @root), kind}

    assert Enum.sort(found) == List.duplicate({"lib/logex/parser.ex", :case}, 3)
  end

  test "a module named by an expression is read, by the expression's text" do
    source = ~S'''
    for n <- [1, 2] do
      defmodule Module.concat(M, "N#{n}") do
        def f(x), do: if(x, do: 1)
      end
    end
    '''

    name = Module.concat([~S|Module.concat(M, "N#{n}")|])
    assert %{^name => %{functions: [:f], conditionals: [{:f, _, :if}]}} = read(source)
  end

  # Code outside every module, a `for` that defines a module for each of its elements or
  # a form after the last module, is read as the file's top level, where no draw is.
  test "a conditional at a file's top level, outside every module, is found" do
    source = ~S'''
    for n <- [1, 2] do
      _ = if n == 2, do: :skip
      defmodule Module.concat(M, "N#{n}") do
        def f(x), do: x
      end
    end

    defmodule P do
      def g(x), do: x
    end

    if System.get_env("X"), do: :skipped
    '''

    name = Module.concat([~S|Module.concat(M, "N#{n}")|])
    assert %{^name => %{conditionals: []}, P => %{conditionals: []}} = read(source)
    assert %{@top => %{draws: [], conditionals: found}} = read(source)
    assert found == [{@top, 2, :if}, {@top, 12, :if}]
  end

  # The check itself: each kind found, inline and in a block, where it is, and nothing in
  # a string, a comment or a heredoc.
  test "the reading finds every conditional, inline or in a block, and none in a string" do
    source = ~S'''
    defmodule M do
      @draws ~w(d)a
      # if this were code
      @doc "if x, do: y"
      def d(x), do: if(x, do: 1, else: 0)
      defp o(x) do
        case x do
          _ -> cond do
            true -> unless(x, do: "case")
          end
        end
      end
      test "t" do
        if true, do: :ok
      end
    end
    '''

    assert %{M => %{draws: [:d], conditionals: found, functions: functions}} = read(source)
    assert Enum.sort(functions) == [:d, :o]

    assert Enum.map(found, fn {name, _line, kind} -> {name, kind} end) == [
             {:d, :if},
             {:o, :case},
             {:o, :cond},
             {:o, :unless},
             {"test t", :if}
           ]
  end

  # Wherever a module's body holds code, not only in a `def`, `defp` or `test`: a `setup`,
  # a macro, a module attribute's anonymous function, a `describe`'s tests and a
  # conditional written through its module, each a conditional outside the draws unless a
  # draw holds it.
  test "the reading finds a conditional in a setup, a macro, an attribute, a describe or " <>
         "written through Kernel" do
    source = ~S'''
    defmodule M do
      @draws ~w(d)a
      @pick fn x -> case x do _ -> x end end
      setup do
        if true, do: :ok
      end
      defmacrop m(x), do: quote(do: unless(unquote(x), do: 1))
      def d(x), do: Kernel.if(x, do: 1)
      defp o(x), do: Kernel.SpecialForms.cond(do: (x -> 1))
      describe "a" do
        test "t", do: Kernel.unless(true, do: :ok)
      end
      if Mix.env() == :test, do: :ok
    end
    '''

    assert %{M => %{draws: [:d], conditionals: found, functions: functions}} = read(source)
    assert Enum.sort(functions) == [:d, :m, :o]

    assert Enum.map(found, fn {name, _line, kind} -> {name, kind} end) == [
             {"@pick", :case},
             {"setup", :if},
             {:m, :unless},
             {:d, :if},
             {:o, :cond},
             {"test t", :unless},
             {"the module's body", :if}
           ]
  end

  # Decision 655: a `with` and a `&&` are found, written through their module too; a `||`
  # and an `and`, a variable of the name `with` and a `&&` in a string are none.
  test "the reading finds a with and a &&" do
    source = ~S'''
    defmodule M do
      def w(x), do: with({:ok, y} <- x, do: y)

      def block(x) do
        with {:ok, y} <- x do
          y
        end
      end

      def a(x), do: x && 1
      def k(x), do: Kernel.&&(x, 1)
      def capture(x), do: Enum.map(x, &(&1 && 1))
      def none(with), do: with || (with and "x && y")
    end
    '''

    assert %{M => %{conditionals: found}} = read(source)

    assert Enum.map(found, fn {name, _line, kind} -> {name, kind} end) == [
             {:w, :with},
             {:block, :with},
             {:a, :&&},
             {:k, :&&},
             {:capture, :&&}
           ]
  end

  defp modules(path), do: read(File.read!(path))

  # Each module of the file by its name, and the file's own top level, the code outside
  # every module, a `for` that defines one among it, under `@top`.
  defp read(text) do
    {:ok, ast} = Code.string_to_quoted(text)
    {_ast, modules} = Macro.prewalk(ast, %{}, &module/2)
    Map.put(modules, @top, top(ast))
  end

  # The file's top level is read as a module's body is, each form whole, a module inside
  # it read as its own and not here, and none of it a draw.
  defp top(ast) do
    found =
      Enum.reduce(forms(ast), %{draws: [], functions: [], conditionals: []}, &walk(&1, @top, &2))

    %{found | conditionals: Enum.reverse(found.conditionals)}
  end

  defp module({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, modules) do
    name = Module.concat(parts)
    found = Enum.reduce(forms(body), %{draws: [], functions: [], conditionals: []}, &form/2)
    modules = Map.put(modules, name, %{found | conditionals: Enum.reverse(found.conditionals)})
    # A module inside it is read as its own.
    {{:__block__, [], []}, Map.merge(read_nested(body), modules)}
  end

  # A module named by an expression, one a `for` defines for each of its elements, is read
  # as one, named by the expression's text.
  defp module({:defmodule, _, [name, [do: body]]}, modules) do
    module({:defmodule, [], [{:__aliases__, [], [Macro.to_string(name)]}, [do: body]]}, modules)
  end

  defp module(node, modules), do: {node, modules}

  defp read_nested(body) do
    {_body, nested} = Macro.prewalk(body, %{}, &module/2)
    nested
  end

  defp forms({:__block__, _, forms}), do: forms
  defp forms(form), do: [form]

  # Each form of a module's body is read whole, a conditional anywhere in it found under
  # the function, macro or test that holds it, or else under the form itself: a `setup`,
  # a `describe`'s, a module attribute's anonymous function or the body's own code, none
  # of which is a draw.
  defp form({:@, _, [{:draws, _, [{:sigil_w, _, [{:<<>>, _, [words]}, ~c"a"]}]}]}, found),
    do: %{found | draws: Enum.map(String.split(words), &String.to_atom/1)}

  defp form({:@, _, [{attribute, _, _}]} = node, found),
    do: walk(node, "@#{attribute}", found)

  defp form({name, _, _} = node, found) when is_atom(name) and name not in @kinds,
    do: walk(node, "#{name}", found)

  defp form(node, found), do: walk(node, "the module's body", found)

  defp walk({:defmodule, _, _}, _owner, found), do: found

  defp walk({kind, _, [head | body]}, _owner, found) when kind in @defs do
    name = name(head)
    walk(body, name, %{found | functions: Enum.uniq([name | found.functions])})
  end

  defp walk({:test, _, [title | body]}, _owner, found) when is_binary(title),
    do: walk(body, "test #{title}", found)

  defp walk({:test, _, [_title | body]}, _owner, found), do: walk(body, "test", found)

  defp walk({kind, meta, args}, owner, found) when kind in @kinds and is_list(args),
    do: walk(args, owner, conditional(owner, meta, kind, found))

  # A conditional written through its module, `Kernel.if(x, do: 1)`.
  defp walk({{:., _, [{:__aliases__, _, parts}, kind]}, meta, args}, owner, found)
       when parts in @kernel and kind in @kinds,
       do: walk(args, owner, conditional(owner, meta, kind, found))

  defp walk({left, _meta, right}, owner, found), do: walk(right, owner, walk(left, owner, found))
  defp walk({left, right}, owner, found), do: walk(right, owner, walk(left, owner, found))
  defp walk([node | rest], owner, found), do: walk(rest, owner, walk(node, owner, found))
  defp walk(_leaf, _owner, found), do: found

  defp conditional(owner, meta, kind, found),
    do: %{found | conditionals: [{owner, meta[:line], kind} | found.conditionals]}

  defp name({:when, _, [head | _]}), do: name(head)
  defp name({name, _, _}) when is_atom(name), do: name
  # A function `lib/` names by `unquote`, one a `for` defines for each built-in type.
  defp name({{:unquote, _, _} = name, _, _}), do: Macro.to_string(name)
end
