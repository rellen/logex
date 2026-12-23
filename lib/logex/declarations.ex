defmodule Logex.Declarations do
  @moduledoc """
  Declaration lines, resolved after parsing as mnemonics are (PLAN.md §6): to the parser
  `var_input start bool` is a rung of three names. A declaration is a rung whose first word
  is a section keyword, and every one comes before the first rung of logic.

      <section> [<qualifier>] <name> <type> [<initial>...]
          section:   var | var_input | var_output | var_external
          qualifier: retain | non_retain
          type:      bool | sint | int | dint | lint | usint | uint | udint | ulint
                     | byte | word | dword | lword | real | lreal
                     | a word of Logex.FbType.builtins/0, ton among them
                     | a block's name
                     | any of these with an array's sizes, int[8], int[4,8]

  A type word may carry an array's sizes, `real[8]`, `int[4,8]` or `bool[2,3,4]`, Logix's
  form (decision 151), and an array's initial value is one literal for every element,
  `var limits int[3] 10 20 30`, in the elements' order, the rightmost subscript fastest:
  `check/1` refuses an array of more than three dimensions, of a dimension of 0 or of more
  than 65,536 elements, an initial list of another length and an element's value that its
  type does not hold, each naming the tag or the element, `limits[2]`; a type word sized by
  a tag's name is refused for its type word, its name's uses excused. An array of
  instances, `var lane_t ton[4]` or `var gates gate[4]`, is declared with `var` alone and
  takes no initial list (decision 154). No tag is named with brackets.

  Since RV-9 (decision 370) the 65,536 elements bound a declaration at every depth, and
  since RV-12 (decision 403) a declaration counts every tag, element and instance its
  first state holds, at every depth, summed (`Logex.Array.deep_size/1`). One element of
  an elementary array counts one, and the array is its elements, so `int[65536]` holds
  65,536; an elementary tag counts one; a timer or a counter counts one, its members not
  counted, so `ton[65536]` holds 65,536; and an instance of a user block counts one and
  every tag, element and instance its type holds, its var_inputs and var_outputs among
  them, so an array of instances counts each element so. So `var row k[256]`, `k` holding
  `ton[256]` alone, would hold 65,792, 256 instances each counting itself and 256 timers;
  `var x two`, `two` holding two `int[40000]` alone, 80,001, the instance and its 80,000
  elements, a single instance counting itself as an element of an array of instances does
  (decision 429); and `var w wide[65536]`, `wide`
  holding 200 single timers alone, 13,172,736: each is refused at its line, in words that
  name the count and the bound, from Elixir too. A chain of blocks each holding two
  single instances of the one below doubles at each block, and is refused at the
  declaration whose count passes 65,536. The count is kept in each type's schema,
  `Logex.FbType`'s `elements`, what an instance of it holds, counted once a type as it is
  built, so a declaration reads it in constant time and nothing is built; its type known
  and its own sizes taken first, so an array past the bound by its sizes is told so
  alone. A block's own declarations are each bounded so, not their sum: a block holding
  two `int[40000]` compiles, and no instance of it can be declared.

  A qualifier (decisions 267 to 270) comes straight after the section word, `var retain
  count dint`, on a program's `var` and `var_output` and a block's three sections: never on
  a program's `var_input` nor a `var_external`, never twice nor both, and never after the
  name, the type or the initial value, each refused at its line; a line refused for its
  qualifiers alone still declares its tag, keeping a qualifier only where it stands in its
  place. A word is told a qualifier first by a guard on its length and first letter, so
  that a line of none costs what it would with no qualifiers in the language. Both words
  are reserved in any case.

  The section and type words are data, in `@sections` and the one table of elementary
  types, `table/0` (`docs/organisation.md` §4.12, "The types", decisions 144 and 145): each
  type's word, kind, width, range, zero, article and the types Ed 3 Figure 11 widens it
  into, which every range message, article, guard (`is_elementary/1`, `is_fitting/2`) and
  `fits?/2` in `lib/` reads, and the configuration file's type words and did-you-mean
  (`Logex.Configuration.Text`). A type's kind is `:boolean`, `:signed`, `:unsigned`,
  `:bit_string` (IEC's four bit strings, `byte word dword lword`, each a row of N bits
  whose values are 0 to 2^N - 1, with no arithmetic, decision 155) or `:real` (`real` and
  `lreal`). IEC's generic types an instruction's slot takes are data too, each the kinds it
  holds: `:any_int`, `:any_num`, `:any_real`, `:any_bitwise` (a bool among them,
  decision 206) and `:any_elementary` (`is_class/1`). A function block type's word is
  `Logex.FbType.builtins/0`'s: a new section or type is a row there and a stanza in
  `docs/naming.md`, not a second declaration parser. An instance of a function block,
  `var t1 ton` or `var s1 seal`, is declared with `var` and takes no initial value. A user
  function block's name is a type word only where the compile is given that block
  (`Logex.compile/2`'s `types:`), and is not reserved: it is built per compile, not a row
  (PLAN.md M1-3).

  A `var_external` names a configuration's global, declared there again with `var_global`
  (Ed 2 §2.4.3): of an elementary type or an array of one, exactly its global's type and
  sizes (decision 159), with no initial value (Ed 2 §2.4.3.2) and no instance, and named
  by no configuration file's keyword (`Logex.Configuration.Text.keywords/0`), since its
  name is a global's too (`docs/organisation.md` §4.8). Logic reads and writes it. A
  function block's file refuses it (`Logex.Compiler`), and a program run alone keeps it as
  a tag of its own, at 0, which its host cannot set (`Logex.Runtime`).

  Outside the host contract, this module takes logex's own data unguarded, and anything
  else may raise as Elixir does: a host's way in is `Logex`, `Logex.Runtime`, `Logex.Edit`,
  `Logex.Configuration` and `Logex.Configuration.Edit`, `Logex.Runner`, `Logex.IO` and
  `Logex.Tag.new!/5` (decision 514).
  """

  alias Logex.{Diagnostic, FbType, Lexer, Parser, Tag}
  import Logex.Parser, only: [is_literal: 1]
  import Logex.Array, only: [is_array: 1]
  alias Logex.Configuration.Text

  @sections %{
    "var" => :var,
    "var_input" => :var_input,
    "var_output" => :var_output,
    "var_external" => :var_external
  }
  # A program's var_input told apart, the one section of a program that takes no qualifier
  # (of_kind/2).
  @program_sections Map.put(@sections, "var_input", {:program, :var_input})
  # M6-1 (docs/organisation.md §4.13, decisions 267 to 270): IEC's two qualifiers, a third
  # kind of word beside the sections and the types, each straight after a line's section
  # word, `var retain count dint`, and reserved in any case.
  @qualifiers %{"retain" => :retain, "non_retain" => :non_retain}
  @qualifier_atoms Map.values(@qualifiers)
  # A word that may be a qualifier, told in a guard by its length, `retain` six bytes and
  # `non_retain` ten, and since M6-2's review its first letter, in either case, so that a
  # line of none, `var lane_c ctu[4]` among them, is read in what it was before M6-1.
  defguardp may_qualify(word)
            when byte_size(word) in [6, 10] and binary_part(word, 0, 1) in ["r", "R", "n", "N"]

  # M5-1 (docs/organisation.md §4.12, "The types", decisions 144 and 145): the one table of
  # elementary types, a row each, in the record's order: its word, its value in a tag
  # (`type`), its kind, its width in bits, its range, its zero and the article a message
  # says it with. Every range message, article, guard and fits?/2 reads it, and so do the
  # configuration file's type words. IEC 61131-3 Ed 3 Table 10: a BOOL is 0 or 1, a signed
  # integer of N bits is two's complement, -(2^(N-1))..2^(N-1) - 1 (footnote c), and an
  # unsigned one 0..2^N - 1 (footnote d). M5-3 adds IEC's seven other integer widths, and
  # since it each row's `widens`, the types Ed 3 Figure 11 (p.67) converts it into
  # implicitly, its "i" cells among the types the table holds (decision 147): never signed
  # into unsigned, nor unsigned into a signed type of its own width, nor narrowing. M5-8
  # adds IEC's four bit strings (Table 10 features 18 to 21, decision 155), each a row of N
  # bits, 0..2^N - 1, the unsigned integer IEC compares it as (§6.6.2.5.10), with no
  # arithmetic, and Figure 11's cells for them: a bool widens into each, and each into the
  # wider ones, never into an integer nor an integer into one. M5-10 adds IEC's two reals
  # (Table 10 features 10 and 11, decision 150), each of kind `:real` and no integer range,
  # its zero 0.0, and Figure 11's cells for them: `sint int usint uint` widen into both,
  # `dint` and `udint` into an `lreal` alone, and a `real` into an `lreal`.
  @table Enum.map(
           [
             {"bool", :boolean, 1, 0..1, "a", [:byte, :word, :dword, :lword]},
             {"sint", :signed, 8, -128..127, "an", [:int, :dint, :lint, :real, :lreal]},
             {"int", :signed, 16, -32_768..32_767, "an", [:dint, :lint, :real, :lreal]},
             {"dint", :signed, 32, -2_147_483_648..2_147_483_647, "a", [:lint, :lreal]},
             {"lint", :signed, 64, -9_223_372_036_854_775_808..9_223_372_036_854_775_807, "an",
              []},
             {"usint", :unsigned, 8, 0..255, "a",
              [:uint, :udint, :ulint, :int, :dint, :lint, :real, :lreal]},
             {"uint", :unsigned, 16, 0..65_535, "a",
              [:udint, :ulint, :dint, :lint, :real, :lreal]},
             {"udint", :unsigned, 32, 0..4_294_967_295, "a", [:ulint, :lint, :lreal]},
             {"ulint", :unsigned, 64, 0..18_446_744_073_709_551_615, "a", []},
             {"real", :real, 32, nil, "a", [:lreal]},
             {"lreal", :real, 64, nil, "an", []},
             {"byte", :bit_string, 8, 0..255, "a", [:word, :dword, :lword]},
             {"word", :bit_string, 16, 0..65_535, "a", [:dword, :lword]},
             {"dword", :bit_string, 32, 0..4_294_967_295, "a", [:lword]},
             {"lword", :bit_string, 64, 0..18_446_744_073_709_551_615, "an", []}
           ],
           fn {word, kind, width, range, article, widens} ->
             %{
               word: word,
               type: String.to_atom(word),
               kind: kind,
               width: width,
               range: range,
               zero: Map.get(%{real: 0.0}, kind, 0),
               article: article,
               widens: widens
             }
           end
         )

  @types Map.new(@table, &{&1.word, &1.type})
  # M5-10: the reals, `real` and `lreal`, of IEEE 754 single and double precision, held as
  # BEAM floats (Logex.Real), whose range is no integer range: a row of the table with no
  # `range`, which every guard and range message built from the table passes over.
  @reals for %{kind: :real, type: type} <- @table, do: type
  @ranged for %{range: range} = row <- @table, range != nil, do: row
  @rows Map.new(@table, &{&1.type, &1})
  @integers for %{kind: kind, type: type} <- @table, kind in [:signed, :unsigned], do: type
  @bit_strings for %{kind: :bit_string, type: type} <- @table, do: type
  # M5-8 (decision 148): the types a conversion runs between, the integers and the bit
  # strings, in the table's order.
  @convertible @integers ++ @bit_strings

  @section_atoms Map.values(@sections)
  @type_atoms Enum.map(@table, & &1.type)

  # M5-4 (decision 147): IEC's generic types that an instruction's slots take, as data, each
  # the kinds of the table's rows it holds and the words a message names it with (Ed 3
  # Figure 5): ANY_INT, the integers, and ANY_NUM, the integers and the reals, which hold
  # no row until M5-10. IEC's ANY_MAGNITUDE, which ADD's inputs are, adds TIME, which logex
  # defers (§4.12), so logex's arithmetic takes ANY_NUM. M5-8 adds two (decisions 147 and
  # 155): the bitwise instructions' slots, IEC's ANY_BIT, with the integers the
  # maintainer's "Logix-friendly" follow-up added, `:any_bitwise`, which holds a bool since
  # decision 206, as IEC's ANY_BIT holds BOOL (Ed 3 Figure 5); and the comparisons',
  # IEC's ANY_ELEMENTARY less its BOOL (Ed 3 Table 33), the numbers and the bit strings,
  # `:any_elementary`, a bit string compared as the unsigned integer IEC reads it as.
  @classes %{
    any_int: %{kinds: [:signed, :unsigned], word: "an integer"},
    any_num: %{kinds: [:signed, :unsigned, :real], word: "a number"},
    # M5-10: IEC's ANY_REAL, what `sqrt` writes (Ed 3 Figure 5, Table 28).
    any_real: %{kinds: [:real], word: "a real"},
    any_bitwise: %{
      kinds: [:boolean, :signed, :unsigned, :bit_string],
      word: "a bool, a bit string or an integer"
    },
    any_elementary: %{
      kinds: [:signed, :unsigned, :real, :bit_string],
      word: "a number or a bit string"
    }
  }
  @class_atoms Map.keys(@classes)

  @doc """
  The section, qualifier and type words, lowercase. Each is reserved, in any case: since
  M6-1 the qualifiers `retain` and `non_retain` (decision 267) among them.
  """
  def keywords,
    do:
      Map.keys(@sections) ++
        Map.keys(@qualifiers) ++ Map.keys(@types) ++ Map.keys(FbType.builtins())

  @doc """
  The words that head a file of a kind other than a program, lowercase (M2-5), each
  surveyed like a keyword. Each is reserved in its kind of file only, in any case
  (`docs/organisation.md` §4.8): `Logex.Compiler` refuses `function_block` as a tag's name
  in a block's file and as a block's name, and takes it anywhere else as a name. A user
  block's own name is no row here, and is not reserved: it is built per compile.
  """
  def kinds, do: ["function_block"]

  @doc """
  The words a message names an instance's type with (M2-5): `a ton` for a built-in type,
  its article by `a_or_an/2` (`an rto`, M3-2), and `` an instance of `seal` `` for a user
  function block, whose name is any name, so it takes no article of its own, as `an outer`
  or `a user` would want.
  """
  def instance_of(%FbType{name: name, body: nil}), do: a_or_an(name)
  def instance_of(%FbType{name: name}), do: "an instance of `#{name}`"

  # M3-2: the article each of logex's own type words takes, by how the word is said. An
  # elementary type's is said as a word, `a bool`; a built-in function block type's is said
  # letter by letter where it is no word, so `rto`, "R-T-O", takes `an`, as `tp` and `ctud`
  # take `a`, and `ton` and `tof` are said as words. A word with no row takes `a`: since
  # M5-5 each typed counter and alias, said as its kind, letter by letter, then its integer
  # type's word, `a ctu_int` (decisions 158 and 163), so it needs none; since M5-6 a long
  # timer is said as its kind, so `rto_ltime` takes `an`, as `rto` does.
  # validation_test.exs holds every word of Logex.FbType.builtins/0 to its article.
  @articles Map.merge(Map.new(@table, &{&1.word, &1.article}), %{
              "ton" => "a",
              "tof" => "a",
              "tp" => "a",
              "rto" => "an",
              "rto_ltime" => "an",
              "ctu" => "a",
              "ctd" => "a",
              "ctud" => "a"
            })

  @doc """
  A type word with its indefinite article, by how the word is said (M3-2): `a ton`,
  `a tp`, `a ctud`, and `an rto`, said letter by letter. `shown` is the word as the message
  writes it, `` an `rto` `` where it quotes the mnemonic. Each of logex's own type words
  that takes `an`, and the elementary ones and the plain built-ins, has its row; any other,
  a typed counter, `a ctu_int`, or one only a type built by hand can name, takes `a`. A user block's name is never given
  one: `instance_of/1` names its instance's type `` an instance of `seal` ``, whatever its
  sound. A word or a shown word that is no binary raises `ArgumentError`.
  """
  def a_or_an(word, shown \\ nil)
  def a_or_an(word, nil) when is_binary(word), do: a_or_an(word, word)

  def a_or_an(word, shown) when is_binary(word) and is_binary(shown),
    do: "#{Map.get(@articles, word, "a")} #{shown}"

  # RV-2's review: a word that is no binary is a caller's mistake, said so in pinned words,
  # where the clauses above left it a FunctionClauseError (and before RV-2 recursed for ever).
  def a_or_an(word, shown),
    do:
      raise(
        ArgumentError,
        "a_or_an/2 takes a word and the word as shown, each a binary, got: " <>
          "#{Logex.Lexer.inspected(word)} and #{Logex.Lexer.inspected(shown)}"
      )

  @doc """
  What a function block type given where a program goes is told, after its name (M2-5):
  the one message of every entry point that takes a program, `Logex.Runtime`,
  `Logex.Edit.accept/3` and `Logex.Configuration`, which runs inside a program through the
  instruction that runs it, `cal` for a user block and a built-in's own mnemonic.
  """
  def not_a_program(type),
    do:
      "a function block type, which runs inside a program through `#{runner(type)}`: " <>
        "an instance is of a %Logex.Program{}"

  # M3-1: a built-in's instructions (Logex.FbType.rules/1), a ctud's two, or for a type
  # built by hand that names none, its own word.
  defp runner(%FbType{name: name, body: nil} = type) when is_binary(name),
    do: own_runners(FbType.rules(type), name)

  defp runner(_user_block), do: "cal"

  defp own_runners(%{runs: runs}, _name),
    do: runs |> Map.keys() |> Enum.sort(:desc) |> Enum.join("` and `")

  defp own_runners(nil, name), do: String.downcase(name)

  # A type word names an elementary type or a built-in function block type, in any case,
  # or a function block the compile is given, by its exact name: an entry of `types`, a
  # `%Logex.FbType{}`, or `{:recursive, chain}` for one that would hold the block being
  # compiled (Logex.Compiler).
  defp type_word(word, types), do: type_of(String.downcase(word), word, types)

  defp type_of(key, _word, _types) when is_map_key(@types, key), do: Map.fetch!(@types, key)
  defp type_of(key, word, types), do: builtin_or(FbType.builtin(key), word, types)

  defp builtin_or(nil, word, types), do: Map.get(types, word)
  defp builtin_or(builtin, _word, _types), do: builtin

  @doc """
  What a word is reserved as, in any case: `:mnemonic`, `:section`, `:qualifier` (M6-1,
  `retain` and `non_retain`), `:type` or nil.
  """
  def reserved(word) do
    key = String.downcase(word)
    reserved_as(key, Map.has_key?(Logex.Compiler.instructions(), key))
  end

  defp reserved_as(_key, true), do: :mnemonic
  defp reserved_as(key, false) when is_map_key(@sections, key), do: :section
  defp reserved_as(key, false) when is_map_key(@qualifiers, key), do: :qualifier
  defp reserved_as(key, false) when is_map_key(@types, key), do: :type
  defp reserved_as(key, false), do: fb_word(FbType.builtin(key))

  defp fb_word(nil), do: nil
  defp fb_word(%FbType{}), do: :type

  @doc """
  Whether `word` is shaped like a name: a letter or `_`, then letters, digits or `_`. The
  one rule for a program's name, and the lexer's for a tag.
  """
  def name?(word) when is_binary(word), do: String.match?(word, ~r/\A[A-Za-z_][A-Za-z0-9_]*\z/)
  def name?(_word), do: false

  @doc """
  Whether `word` may name a user function block (M2-5): a name, spelled as a type word in
  the files that hold the block, so no reserved word, in any case, and not the word that
  heads a block's file, which is reserved in one (`docs/organisation.md` §4.8).
  """
  def block_name?(word),
    do:
      name?(word) and reserved(word) == nil and
        String.downcase(word) not in kinds()

  # Decision 613: the longest text a refusal quotes whole, `Logex.Lexer.quoted_text/1`'s.
  @longest_text Logex.Lexer.longest_text()

  @doc """
  A did-you-mean for `name` among `names`, as a suffix for a message, or "". A name
  differing only in case is always the suggestion; otherwise the nearest by Jaro distance,
  if it is near enough. A `name` that is not valid UTF-8 gets none, and since decision 613
  neither does one past 4,096 bytes, nor is one past them among `names` ever the
  suggestion (decision 631). `shown` renders the
  name chosen, so a member is matched on its own name and shown whole, as `t1.dn`, and
  `kind` says what is case-sensitive: `"tags"`, or `"members"`.
  """
  def suggest(name, names, shown \\ & &1, kind \\ "tags")

  # Decision 613 (RV-33): a name past 4,096 bytes, which a refusal cuts, is offered none,
  # looked for among nothing, so that a megabyte a host sends as a name costs no Jaro
  # distance to every name (a type's text in `Logex.Tag.new!/5`, 13 s at a megabyte).
  def suggest(name, _names, _shown, _kind) when byte_size(name) > @longest_text, do: ""

  # RV-33's review (F2): nor is a name past 4,096 bytes ever offered, so that a megabyte a
  # host gives as a name among the names looked through costs no Jaro distance to it
  # (`Logex.Configuration.new!/1`'s program types given, 16 M reductions at a megabyte).
  def suggest(name, names, shown, kind),
    do:
      suggested(
        String.valid?(name),
        name,
        for(n <- names, byte_size(n) <= @longest_text, do: n),
        {shown, kind}
      )

  defp suggested(false, _name, _names, _how), do: ""

  defp suggested(true, name, names, how) do
    folded = String.downcase(name)
    same_but_case(Enum.find(names, &(String.downcase(&1) == folded)), name, names, how)
  end

  defp same_but_case(nil, name, names, how),
    do: nearest(Enum.max_by(names, &String.jaro_distance(&1, name), fn -> nil end), name, how)

  defp same_but_case(same, _name, _names, {shown, kind}),
    do: " — did you mean `#{shown.(same)}`? (#{kind} are case-sensitive)"

  defp nearest(nil, _name, _how), do: ""

  defp nearest(best, name, {shown, _kind}),
    do: near(String.jaro_distance(best, name) >= 0.8, shown.(best))

  defp near(true, best), do: " — did you mean `#{best}`?"
  defp near(false, _best), do: ""

  # Decision 520 (c, RV-20): a compile's did-you-means are bounded, a program's and a
  # configuration's alike, so a refusal of many names it cannot find costs near their
  # count, where each was matched against every name the text declares, 50 s for 2,000 of
  # them among a box counter's 4,000 tags. The decision's first form, the first hundred
  # names alone, kept since its review, the one its figures favour once the compile runs
  # in its own process: the first hundred names a text cannot find, in line order, a type
  # word among them, are each offered the nearest of every name, as suggest/4 finds it,
  # as before the decision; every name after them is told what a name with none near it
  # is told, and looked for among nothing. A site that would suggest gives its diagnostic
  # `offer/5` as its message, which holds the look-up and what the message is made of
  # around the suggestion, and the text's last pass over its diagnostics in line order,
  # `offered/1`, makes each message (decision 522: the first hundred, each offered the
  # nearest of every name). A message that ends with a list of
  # names, a type's members or the blocks given, gives it in each of the hundred, as ever,
  # and after them once a list, by the first message that would give it, none where one
  # before gave it, so that the refusal's text grows with its count and not as its count
  # times the list (`listing/3`). A host's call that names what is not there,
  # `Logex.Runtime`'s, the runner's and `Logex.IO`'s, is no compile's refusal, and
  # suggest/4 offers it the nearest of every name, as ever.
  @offered 100

  @doc false
  # A did-you-mean deferred to the text's last pass: `build` makes the message from the
  # suggestion, "" where none is offered, or a `listing/3` where it ends with a list.
  # `names` may be a function that gives them, so a name past the hundredth costs no list
  # of every name.
  def offer(name, names, shown, kind, build), do: {:offer, name, names, {shown, kind}, build}

  @doc false
  # As `offer/5`, and `otherwise` gives the suggestion where the search gives none
  # (decision 644), called only among the hundred.
  def offer(name, names, shown, kind, otherwise, build),
    do: {:offer, name, names, {shown, kind, otherwise}, build}

  @doc false
  # A message an offer's `build` makes that ends with a list of names, `list` making it and
  # `key` naming it: given in full among the first hundred, and after them once.
  def listing(message, key, list), do: {:listing, message, key, list}

  @doc false
  # Decision 520: each message `offer/5` deferred, made in the order given, line order, the
  # first hundred offered a suggestion and the rest none, each list after them given once.
  def offered(diagnostics) do
    {diagnostics, _state} = Enum.map_reduce(diagnostics, {0, MapSet.new()}, &offering/2)
    diagnostics
  end

  defp offering(
         %Diagnostic{message: {:offer, name, names, how, build}} = d,
         {count, listed}
       )
       when count < @offered,
       do: made(d, build.(searched(name, candidates(names), how)), {count + 1, listed}, true)

  defp offering(%Diagnostic{message: {:offer, _name, _names, _how, build}} = d, state),
    do: made(d, build.(""), state, false)

  defp offering(diagnostic, state), do: {diagnostic, state}

  defp searched(name, names, {shown, kind}), do: suggest(name, names, shown, kind)

  defp searched(name, names, {shown, kind, otherwise}),
    do: none_found(suggest(name, names, shown, kind), otherwise)

  defp none_found("", otherwise), do: otherwise.()
  defp none_found(suggestion, _otherwise), do: suggestion

  defp candidates(names) when is_function(names, 0), do: names.()
  defp candidates(names), do: names

  # A list among the hundred is given, and marked given; after them, only where none
  # before gave it.
  defp made(d, {:listing, message, key, list}, {count, listed}, true),
    do: {%{d | message: message <> list.()}, {count, MapSet.put(listed, key)}}

  defp made(d, {:listing, message, key, list}, {count, listed}, false),
    do: listed_once(MapSet.member?(listed, key), d, {message, key, list}, {count, listed})

  defp made(d, message, state, _within), do: {%{d | message: message}, state}

  defp listed_once(true, d, {message, _key, _list}, state), do: {%{d | message: message}, state}

  defp listed_once(false, d, {message, key, list}, {count, listed}),
    do: {%{d | message: message <> list.()}, {count, MapSet.put(listed, key)}}

  # Decision 610 (RV-33): a refusal of the host contract that tells a line a mistake tells
  # the first hundred, decision 520's bound, `@offered`, in the order it tells them, and one
  # line that counts the rest, `and 99900 more mistakes, not listed`, none of them made, so
  # that 100,000 keys a bridge sends by mistake are told in a few kilobytes, where
  # `Logex.Runtime.put_inputs/3` told 9.6 MB. A mistake is its line, or a function that
  # makes it, called only among the hundred, so that a line past them never looks for its
  # did-you-mean or quotes its value, as a name past decision 520's hundred is looked for
  # among nothing. `made` takes the hundred lines made, where a refusal gives a list of
  # names once, on the first line that needs it (Logex.Runtime's once/1), and `more` counts
  # what a refusal told in an earlier message holds past its own hundred (`untold/1`). The
  # count's words are decision 627's; a line that lists names in one line tells the first
  # hundred names and a count, decision 629's, through `named/3` below.
  @doc false
  def told(mistakes, made \\ & &1, more \\ 0) do
    {shown, rest} = Enum.split(mistakes, @offered)
    Enum.join(made.(Enum.map(shown, &made_line/1)) ++ more_told(length(rest) + more), "\n")
  end

  defp made_line(line) when is_function(line, 0), do: line.()
  defp made_line(line), do: line

  defp more_told(0), do: []
  defp more_told(1), do: ["and 1 more mistake, not listed"]
  defp more_told(count), do: ["and #{count} more mistakes, not listed"]

  @doc false
  # A line of a message `told/3` made: the count of the mistakes it did not list, or the
  # line itself, so that a refusal that tells another's lines among its own counts them.
  def untold("and 1 more mistake, not listed"), do: {:more, 1}

  def untold("and " <> rest = line),
    do: untold_count(Integer.parse(rest), line)

  def untold(line), do: {:line, line}

  defp untold_count({count, " more mistakes, not listed"}, _line), do: {:more, count}
  defp untold_count(_other, line), do: {:line, line}

  # Decision 629 (RV-34), reached into diagnostics too (PLAN.md's RV-34): a line that lists names,
  # `put_inputs/3`'s var_inputs, `cycle/3`'s input points, an access path's members and
  # `Logex.Configuration.new!/1`'s types given among them, gives the first hundred,
  # `@offered`, in the order it is handed them, and how many more there are, so that a fan
  # controller's 10,000 var_inputs and one key no tag has are told in a few kilobytes,
  # where one line held every name, 100,047 bytes. `quote` makes an entry's text, called
  # only among the hundred, so that a name past them is never quoted; `last` joins the
  # last two of a list told whole, `" and "`, or `", "` where the line joins every name
  # with a comma, and `between` the others, `", "`, or `" and "` where the line joins
  # every name so. A list past the hundred ends `and 9900 more, not listed`, `and 1 more,
  # not listed` for one, the count line's words (decision 627) without the noun, which the
  # line names before its list (decision 649).
  @doc false
  def named(names, quote, last \\ " and ", between \\ ", ") do
    {shown, rest} = Enum.split(names, @offered)
    named_list(Enum.map(shown, quote), length(rest), {last, between})
  end

  # RV-34's review: a chain of blocks each holding the next, `b1 → b2 → b1`, a list of
  # names too (decision 636), its first hundred joined by arrows and a count.
  @doc false
  def chained(chain), do: named(chain, & &1, " → ", " → ")

  defp named_list([], 0, _joins), do: ""
  defp named_list([one], 0, _joins), do: one

  defp named_list(quoted, 0, {last, between}),
    do: Enum.join(Enum.drop(quoted, -1), between) <> last <> List.last(quoted)

  defp named_list(quoted, more, {_last, between}),
    do: Enum.join(quoted, between) <> " and #{more} more, not listed"

  @doc """
  The elementary types, one row each of the table in `docs/organisation.md` §4.12 ("The
  types", M5-1), in its order: `word`, `type`, `kind` (`:boolean`, `:signed` or
  `:unsigned`, M5-3), `width` in bits, `range`, `zero`, `article`, and since M5-3 `widens`,
  the types Ed 3 Figure 11 converts it into implicitly (decision 147).
  """
  def table, do: @table

  @doc "The elementary types' values in a tag, `:bool`, `:sint` and the rest, in the table's order."
  def elementary, do: @type_atoms

  @doc "The elementary types' words, `bool`, `sint` and the rest, in the table's order."
  def type_words, do: Enum.map(@table, & &1.word)

  @doc "The integer types, signed and unsigned, in the table's order (M5-3)."
  def integers, do: @integers

  @doc "The bit-string types, `byte word dword lword`, in the table's order (M5-8)."
  def bit_strings, do: @bit_strings

  @doc "The real types, `real` and `lreal`, in the table's order (M5-10)."
  def reals, do: @reals

  @typedoc "An elementary type, a row of `table/0`."
  @type elementary ::
          unquote(
            @type_atoms
            |> Enum.reverse()
            |> Enum.reduce(fn type, union -> quote(do: unquote(type) | unquote(union)) end)
          )

  @doc "Whether `type` is an elementary type, a row of `table/0`: a guard."
  defguard is_elementary(type) when type in @type_atoms

  @doc """
  A guard: whether `value` is an integer that fits the elementary type `type`, as
  `fits?/2` says, built from the table's ranges (decision 171), so that a check of every
  value a state holds costs a guard a value. A real, which has no integer range, never
  passes it: its value is checked by `Logex.Real.value?/2` (M5-10).
  """
  defmacro is_fitting(type, value) do
    @ranged
    |> Enum.map(fn %{type: atom, range: first..last//1} ->
      quote do
        unquote(type) === unquote(atom) and is_integer(unquote(value)) and
          unquote(value) >= unquote(first) and unquote(value) <= unquote(last)
      end
    end)
    |> Enum.reduce(&quote(do: unquote(&2) or unquote(&1)))
  end

  @doc "An elementary type's word, `dint` for `:dint`."
  def word(type) when type in @type_atoms, do: Map.fetch!(@rows, type).word

  @doc "An elementary type's kind: `:boolean`, `:signed`, `:unsigned`, `:real` or `:bit_string`."
  def kind(type) when type in @type_atoms, do: Map.fetch!(@rows, type).kind

  @doc "An elementary type's range of values."
  def range(type) when type in @type_atoms, do: Map.fetch!(@rows, type).range

  @doc "An elementary type's width in bits, 32 for a dint: the bits a wrap keeps (M5-2)."
  def width(type) when type in @type_atoms, do: Map.fetch!(@rows, type).width

  @doc "An elementary type's value before anything sets it."
  def zero(type) when type in @type_atoms, do: Map.fetch!(@rows, type).zero

  @doc """
  A type's word with its article, as a message names it: `a dint`, the elementary types'
  from the table, and any other atom's, a member's `:clock` among them, by `a_or_an/2`.
  """
  def a_type(type) when type in @type_atoms, do: a_or_an(word(type))
  def a_type(type) when is_atom(type), do: a_or_an(to_string(type))
  # M5-11 (decision 151): an array by its sizes and its elements' type, `an array of 8 ints`.
  def a_type(type) when is_array(type), do: Logex.Array.a_type(type)

  @doc """
  A global of `type` as a message names it, `a dint global`, and since M5-11 an array
  global by its sizes, `a global array of 8 ints`.
  """
  def a_global(type) when is_array(type),
    do: "a global " <> String.replace_prefix(a_type(type), "an ", "")

  def a_global(type), do: a_type(type) <> " global"

  @doc """
  Whether a value of the elementary type `from` widens into `to` with no word (M5-3,
  decision 147): the same type, or one of `from`'s `widens`, Ed 3 Figure 11's "i" cells, so
  that every value of `from` is one of `to`.
  """
  def widens?(type, type) when type in @type_atoms, do: true

  def widens?(from, to) when from in @type_atoms and to in @type_atoms,
    do: to in Map.fetch!(@rows, from).widens

  @doc """
  Whether `class` is one of IEC's generic types a slot takes, `:any_int`, `:any_num`,
  `:any_real`, `:any_bitwise` or `:any_elementary`: a guard.
  """
  defguard is_class(class) when class in @class_atoms

  @doc """
  Whether the elementary type `type` is one of the generic type `class`'s (M5-4, decision
  147), by its kind: an `int` is ANY_INT's and ANY_NUM's, a bool neither's.
  """
  def in_class?(type, class) when type in @type_atoms and class in @class_atoms,
    do: Map.fetch!(@rows, type).kind in Map.fetch!(@classes, class).kinds

  @doc "A generic type as a message names it, `an integer` for `:any_int` (M5-4)."
  def a_class(class) when class in @class_atoms, do: Map.fetch!(@classes, class).word

  @doc """
  The values of the generic type `class`'s integer types together, from the least of
  their ranges' firsts to the greatest of their lasts (M5-4): -2^63 to 2^64 - 1, what an
  integer literal must fit where no type is known for it, a comparison's of two literals.
  A class's bit strings hold no value its unsigned integers do not, so they add nothing.
  """
  def class_range(class) when class in @class_atoms do
    ranges = for type <- @integers, in_class?(type, class), do: range(type)
    ranged(ranges)
  end

  # RV-2 (the review after Milestone 6, a3-compiler2-10): a class of no integer type,
  # `:any_real`, has no integer range, nil, where Enum.min/1 of none raised.
  defp ranged([]), do: nil

  defp ranged(ranges),
    do: Enum.min(Enum.map(ranges, & &1.first))..Enum.max(Enum.map(ranges, & &1.last))//1

  @doc """
  The conversion that takes a value of `from` into `to`, its mnemonic, `dint_to_int`, or
  nil where logex has none (M5-3, decision 148): one for each ordered pair of two integer
  types, and none with a bool, whose conversions IEC's Tables 24 and 25 give and logex
  defers, a contact and a coil doing the work. Since M5-8 one for each ordered pair of two
  bit strings, and of a bit string and an integer type either way, `word_to_int` and
  `int_to_word`, the binary transfers of IEC's Tables 24 and 25.
  """
  def conversion(from, to) when from in @convertible and to in @convertible and from != to,
    do: "#{word(from)}_to_#{word(to)}"

  # M5-10 (decision 148): between a real and an integer type, either way, and between the
  # two reals, Ed 3 Table 23's 34; none with a bit string or a bool (§4.12, "Conversions").
  def conversion(from, to)
      when (from in @reals and to in @integers) or (from in @integers and to in @reals) or
             (from in @reals and to in @reals and from != to),
      do: "#{word(from)}_to_#{word(to)}"

  def conversion(_from, _to), do: nil

  @doc "The types a conversion runs between, the integers and then the bit strings (M5-8)."
  def convertible, do: @convertible

  # M5-8: each bit string's unsigned integer of its own width, the integer IEC compares it
  # as (Ed 3 §6.6.2.5.10), from the table: a byte's a usint.
  @unsigned_of for bits <- @bit_strings,
                   into: %{},
                   do:
                     {bits,
                      Enum.find(@integers, fn type ->
                        Map.fetch!(@rows, type).kind == :unsigned and
                          Map.fetch!(@rows, type).width == Map.fetch!(@rows, bits).width
                      end)}

  @doc """
  A bit string's unsigned integer type of its own width, `:uint` for a `:word` (M5-8): the
  integer a refusal names the conversion to, `word_to_uint`, where a bit string meets an
  instruction that takes no bit string, `add` among them.
  """
  def unsigned_of(bits) when bits in @bit_strings, do: Map.fetch!(@unsigned_of, bits)

  @doc """
  Whether a value fits a type, the rule for a value a host, a device or a force gives: an
  integer of the type's range, and since M5-10 for a real a number, integer or float, whose
  nearest value of the real is finite, its precision lost silently (decision 166).
  """
  for %{type: type, range: range} <- @ranged do
    def fits?(unquote(type), value), do: value in unquote(Macro.escape(range))
  end

  def fits?(type, value) when type in @reals, do: Logex.Real.in_range?(type, value)

  @doc """
  Whether a literal's value is one of a type's (M5-10, decision 147's literal rules): an
  integer type's, a bool's and a bit string's as `fits?/2` has it, an integer, so a real
  literal is never one; a real's an integer it holds exactly, 16777216 and never 16777217
  for a `real`, or a real literal whose nearest value is finite, which a write rounds, and
  since decision 216 not nearer 0.0 than the type's smallest normal value, so that a write
  would flush it to 0.0, `1.0e-40` in a `real`, 0.0 itself taken.
  """
  for %{type: type, range: range} <- @ranged do
    def holds?(unquote(type), value), do: value in unquote(Macro.escape(range))
  end

  def holds?(type, value) when type in @reals and is_integer(value),
    do: Logex.Real.exact?(type, value)

  def holds?(type, value) when type in @reals,
    do: Logex.Real.in_range?(type, value) and not Logex.Real.flushed?(type, value)

  @doc """
  What a message says of a literal's value that `holds?/2` refuses, after the type is
  named (M5-10): a real literal where an integer or a bit string is wanted, `` `1.5` is a
  real, and an int holds integers ``; an integer a real holds only to the nearest, ``
  `16777217` is no real's: the nearest is 16777216.0 ``; and otherwise `misfit/2`'s words.
  `shown` is the literal as written. `use` is how its slot takes it, `:written`, the
  default, where it is written or computed with, or `:read`, a comparison's, which writes
  nothing: a literal a real would flush is told "it would be written as 0.0" or, since
  decision 263, "it would be read as 0.0".
  """
  def literal_misfit(type, value, shown, use \\ :written)

  def literal_misfit(type, value, nil, use), do: literal_misfit(type, value, "it", use)

  def literal_misfit(type, value, shown, _use) when type in @reals and is_integer(value),
    do: nearest_misfit(Logex.Real.in_range?(type, value), type, value, shown)

  def literal_misfit(type, value, shown, _use) when is_float(value) and type not in @reals,
    do: "#{shown} is a real, and #{a_type(type)} #{integers_only(kind(type), type)}"

  def literal_misfit(type, value, shown, use) when is_float(value),
    do: real_misfit(Logex.Real.in_range?(type, value), type, shown, use)

  def literal_misfit(type, _value, "it", _use), do: misfit(type)
  def literal_misfit(type, _value, shown, _use), do: misfit(type, shown)

  @doc """
  Whether a literal's value is one of the generic type `class`'s, where no type is known
  for it, a comparison's of two literals (M5-4): an integer within `class_range/1`, and
  since M5-10 a real literal where the class holds a real.
  """
  def class_holds?(class, value) when is_integer(value),
    do: integer_held(class_range(class), value)

  def class_holds?(class, value) when is_float(value),
    do: :real in Map.fetch!(@classes, class).kinds

  # A class of reals alone holds an integer literal where an lreal holds it exactly, as a
  # real slot holds one (decision 147's literal rule).
  defp integer_held(nil, value), do: Logex.Real.exact?(:lreal, value)
  defp integer_held(range, value), do: value in range

  # Decision 216: a real literal nearer 0.0 than the type's smallest normal value, which a
  # write would flush to 0.0, told so, as one past the range is told the range.
  # Decision 263: a comparison reads the literal and writes nothing, so it is told the
  # literal would be read as 0.0.
  defp real_misfit(true, type, shown, use),
    do:
      "#{shown} is too near 0.0 for #{a_type(type)}, whose smallest above 0.0 is " <>
        "#{Float.to_string(Logex.Real.min(type))}: it would be #{use} as 0.0"

  defp real_misfit(false, type, "it", _use), do: misfit(type)
  defp real_misfit(false, type, shown, _use), do: misfit(type, shown)

  defp nearest_misfit(true, type, value, shown),
    do:
      "#{shown} is no value of #{a_type(type)}, which holds integers exactly only to " <>
        "#{exact_to(type)}: the nearest it holds is #{trunc(Logex.Real.nearest(type, value))}.0"

  defp nearest_misfit(false, type, _value, shown), do: misfit(type, shown)

  defp exact_to(:real), do: "2^24"
  defp exact_to(:lreal), do: "2^53"

  defp integers_only(:boolean, type), do: "holds only #{values(type)}"
  defp integers_only(_integer_or_bits, _type), do: "holds only integers"

  @doc """
  What a message says of a value that does not fit a type, after the type is named, from
  the table (M5-1): `` only 0 or 1 fit, found `2` `` for a bool, and for every integer
  type its range, signed or unsigned (decision 177): `` `2147483648` is outside
  -2147483648 to 2147483647 `` for a dint, `` `-1` is outside 0 to 255 `` for a usint,
  `shown` being the value as the message shows it; with `shown` nil, the words where the
  value was named before them, `only 0 or 1 fit` and `it is outside 0 to 255`.
  """
  def misfit(type, shown \\ nil) when type in @type_atoms,
    do: misfit_of(Map.fetch!(@rows, type), shown)

  defp misfit_of(%{kind: :real} = row, nil), do: "it is #{range_words(row)}"
  defp misfit_of(%{kind: :real} = row, shown), do: "#{shown} is #{range_words(row)}"
  defp misfit_of(%{kind: :boolean} = row, nil), do: "only #{values(row)} fit"
  defp misfit_of(%{kind: :boolean} = row, shown), do: "only #{values(row)} fit, found #{shown}"
  defp misfit_of(%{range: first..last//1}, nil), do: "it is outside #{first} to #{last}"
  defp misfit_of(%{range: first..last//1}, shown), do: "#{shown} is outside #{first} to #{last}"

  # M5-10 (decision 166): a real's range, past which a number's nearest value is no finite
  # value of the type.
  defp range_words(%{type: type, article: article, word: word}),
    do:
      "beyond #{article} #{word}'s range, #{Float.to_string(-Logex.Real.max(type))} to " <>
        "#{Float.to_string(Logex.Real.max(type))}"

  @doc """
  What a message says of a declared initial value that does not fit a type, after the type
  is named (M5-1): `` its initial value must be 0 or 1, found `2` `` for a bool, and for an
  integer type `misfit/2`'s words.
  """
  def initial_misfit(type, shown) when type in @type_atoms,
    do: initial_of(Map.fetch!(@rows, type), type, shown)

  defp initial_of(%{kind: :boolean} = row, _type, shown),
    do: "its initial value must be #{values(row)}, found #{shown}"

  defp initial_of(_row, type, shown), do: misfit(type, shown)

  @doc """
  A type's values in words (M5-1): `0 or 1` for a bool, `an integer from -2147483648 to
  2147483647` for a dint, and so for every integer type.
  """
  def values(type) when type in @type_atoms, do: values(Map.fetch!(@rows, type))

  def values(%{kind: :real, type: type}),
    do:
      "a number from #{Float.to_string(-Logex.Real.max(type))} to " <>
        "#{Float.to_string(Logex.Real.max(type))}"

  def values(%{kind: :boolean, range: first..last//1}), do: "#{first} or #{last}"
  def values(%{range: first..last//1}), do: "an integer from #{first} to #{last}"

  @doc """
  The elementary types each shown by `shown`, joined by commas and an `or` before the last
  (M5-1): `` :bool, :sint, … or :ulint `` with `&Logex.Lexer.inspected/1`.
  """
  def either(shown), do: either_of(Enum.map(@type_atoms, shown))

  defp either_of([one]), do: one
  defp either_of(words), do: Enum.join(Enum.drop(words, -1), ", ") <> " or " <> List.last(words)

  @doc """
  Splits parsed rungs into a tag table and the rungs of logic:
  `{tags, logic_rungs, diagnostics, untyped}`, the diagnostics in line order.

  `declared` are tags built in Elixir with `Logex.Tag.new!/4`. Each is checked again by
  `validate!/1` and they enter the table first; anything invalid among them, a clash
  included, raises `ArgumentError`. A function block type is checked once a call, however
  many of them hold it: one given in `types` is known by being the one given, and another
  is known once a tag before it held that very type, by value. Another is the one its
  source text compiles to (`Logex.FbType.check/2`, decision 54), and each type its table
  shares with the types checked before it is compiled again no more: `checked` is what
  `Logex.FbType.check/2` checked of the types this compile was given, `%{}` for none, and
  each tag's check adds to it. A declaration after the first rung is
  reported and still declared, so its tag is not also reported as undeclared wherever it
  is used.

  `untyped` is the `MapSet` of the names declared by a line refused for its type word
  alone (M2-5): a word that names no type this compile knows, or a function block that
  would hold the block being compiled. Such a line declares nothing, and
  `Logex.Compiler` excuses its name's uses rather than report each as undeclared: one
  mistake, one message, so a misspelled block name gives the unknown type alone. A line
  refused for anything else, such as two names before its type or `retain`, excuses
  nothing; since M5-13's review a scalar's line refused for its initial value alone,
  `var r int 40000` or `var r real 1.0e-40`, declares its tag with none, so that its uses
  are checked and not each told it is undeclared, as an array refused for its initial list
  is (provisional).

  `kind` is the routine's, `:program` or `{:block, name}` (`Logex.Compiler`): since M6-1 a
  program's `var_input` takes no qualifier, a block's does (decision 268), refused at its
  line, its tag declared with none, and from Elixir as a host's mistake.
  """
  def split(rungs, declared \\ [], types \\ %{}, checked \\ %{}, kind \\ :program)

  # RV-2 (the review after Milestone 6, c4-api-fuzz-7): an improper list of tags is
  # refused as any other value that is no list, where it raised in a map over it.
  def split(rungs, declared, types, checked, kind) when is_list(declared),
    do: proper_split(proper?(declared), {rungs, declared, types, checked, kind})

  def split(_rungs, declared, _types, _checked, _kind), do: declared!(declared)

  defp proper?([_ | rest]), do: proper?(rest)
  defp proper?([]), do: true
  defp proper?(_improper), do: false

  defp proper_split(false, {_rungs, declared, _types, _checked, _kind}), do: declared!(declared)

  defp proper_split(true, {rungs, declared, types, checked, kind}) do
    {leading, rest} = Enum.split_while(rungs, &declaration?/1)
    {late, logic} = Enum.split_with(rest, &declaration?/1)
    first = first_line(logic)
    late = Enum.map(late, &late(&1, first))

    {entries, diagnostics} =
      Enum.flat_map_reduce(leading ++ late, [], &declare(&1, &2, types, kind))

    {untyped, tags} = Enum.split_with(entries, &match?({:untyped, _name}, &1))
    {declared, _known} = Enum.map_reduce(declared, {types, checked}, &validate!/2)
    Enum.each(declared, &input!(&1, kind))
    {table, diagnostics} = table(declared, tags, diagnostics)
    sorted = Enum.sort_by(Enum.reverse(diagnostics), & &1.line)
    {table, logic, sorted, MapSet.new(untyped, fn {:untyped, name} -> name end)}
  end

  defp declared!(declared),
    do:
      raise(
        ArgumentError,
        "declared must be a list of %Logex.Tag{}, got: #{Logex.Lexer.inspected(declared)}"
      )

  @doc """
  A tag declared from Elixir, checked by `check/1`: the tag itself, or `ArgumentError`
  with the first rule it breaks. It can be applied twice, as `Logex.Tag.new!/4` and
  `split/2` both do. Such a tag has no `line`: a line is what marks a tag declared in
  source, which the warnings and every "declared on line" message rely on.
  """
  def validate!(%Tag{line: nil} = tag), do: validated(check(tag), tag)

  def validate!(%Tag{line: line}),
    do:
      raise(
        ArgumentError,
        "a tag declared from Elixir has no line, got: #{Logex.Lexer.inspected(line)}"
      )

  def validate!(other),
    do: raise(ArgumentError, "expected a %Logex.Tag{}, got: #{Logex.Lexer.inspected(other)}")

  defp validated([], tag), do: tag

  defp validated([message | _], %Tag{name: name}),
    do: raise(ArgumentError, cut_name(message, name))

  # Decision 613, RV-33's review (F2): a refusal of a tag declared from Elixir quotes its
  # name cut past 4,096 bytes, `` `aaaa…` (1000000 bytes) ``, and a line to copy that holds
  # it holds its cut start, `` `ton aaaa… 5000` ``, where the line's message quotes it
  # whole, as a compile's diagnostic does.
  defp cut_name(message, name) when is_binary(name) and byte_size(name) > @longest_text,
    do:
      message
      |> :binary.replace("`" <> name <> "`", Logex.Lexer.quoted_text(name), [:global])
      |> :binary.replace(name, Logex.Lexer.cut_start(name), [:global])

  defp cut_name(message, _name), do: message

  # validate!/1 for split/4, given the types known and what this compile has checked: a
  # type given, or one a tag before held, is not checked again for each instance of it, and
  # a type the table of another holds, given or a tag's, is not compiled again (M2-5,
  # decision 54).
  defp validate!(%Tag{line: nil, type: %FbType{name: name} = type} = tag, {types, checked})
       when is_binary(name) do
    {messages, checked} = check(tag, types, checked)
    {validated(messages, tag), {Map.put(types, name, type), checked}}
  end

  # M5-14: an array of instances from Elixir so, its type known as an instance's is.
  defp validate!(
         %Tag{line: nil, type: {:array, %FbType{name: name} = type, _}} = tag,
         {types, checked}
       )
       when is_binary(name) do
    {messages, checked} = check(tag, types, checked)
    {validated(messages, tag), {Map.put(types, name, type), checked}}
  end

  defp validate!(tag, known), do: {validate!(tag), known}

  defp declaration?({:rung, [{:name, _, word} | _]}), do: reserved(word) == :section
  defp declaration?(_rung), do: false

  defp late({:rung, [{:name, line, word} | _]} = rung, first),
    do:
      {:late, rung,
       diagnostic(
         line,
         "`#{word}` after the first rung#{at(first)}: " <>
           "declarations come first"
       )}

  defp at(nil), do: ""
  defp at(line), do: " (line #{line})"

  # The first rung's own line. A rung of empty groups, such as `( )`, has none, and then no
  # line is cited rather than a later rung's.
  defp first_line([{:rung, elements} | _]), do: line_in(elements)
  defp first_line([]), do: nil

  defp line_in([{:branches, legs} | rest]), do: Enum.find_value(legs, &line_in/1) || line_in(rest)
  defp line_in([{_, line, _} | _]), do: line

  defp line_in([{kind, line, _value, _spelling} | _]) when kind in [:int_lit, :real_lit],
    do: line

  defp line_in([]), do: nil

  defp declare({:late, rung, late}, diagnostics, types, kind),
    do: declare(rung, [late | diagnostics], types, kind)

  # M6-1: a line whose second word may be a qualifier, told by its length and first
  # letter (may_qualify/1); any other line is read as it was before M6-1.
  defp declare(
         {:rung, [{:name, line, keyword} | [{:name, _, word} | _] = rest]},
         diagnostics,
         types,
         kind
       )
       when may_qualify(word) do
    section = Map.fetch!(@sections, String.downcase(keyword))
    qualified(qualifier(rest), {keyword, of_kind(section, kind), line}, diagnostics, types)
  end

  # A line of no qualifier: its section told apart for a program by a table of its own, so
  # that a qualifier out of its place on a program's var_input is told the section takes
  # none (RV-2's review) at no cost to any other line.
  defp declare({:rung, [{:name, line, keyword} | rest]}, diagnostics, types, :program) do
    section = Map.fetch!(@program_sections, String.downcase(keyword))
    declared(shape(rest, keyword, types), {section, nil}, line, diagnostics, types)
  end

  defp declare({:rung, [{:name, line, keyword} | rest]}, diagnostics, types, _kind) do
    section = Map.fetch!(@sections, String.downcase(keyword))
    declared(shape(rest, keyword, types), {section, nil}, line, diagnostics, types)
  end

  @doc """
  M6-1 (decision 267): a declaration's rung with its qualifier taken out, `var retain s1
  seal` read as `var s1 seal`, for a reader of a declaration's words by their place, the
  loader's and the warnings'; and since M6-2's review one out of its place before the type
  word, `var s1 retain seal`, which the compiler tells where it goes and reads without it;
  any other rung as it is. A word is told a qualifier by its length and first letter
  first, so that a rung of none is passed over in a clause head.
  """
  def unqualified({:rung, [{:name, _, _} = section, {:name, _, word} | rest]} = rung)
      when may_qualify(word),
      do: unqualified_of(qualifier_word?(word), section, rest, rung)

  def unqualified({:rung, [{:name, _, _} = section, name, {:name, _, word} | rest]} = rung)
      when may_qualify(word),
      do: unqualified_of(qualifier_word?(word), section, [name | rest], rung)

  def unqualified(rung), do: rung

  defp unqualified_of(true, section, rest, _rung), do: unqualified({:rung, [section | rest]})
  defp unqualified_of(false, _section, _rest, rung), do: rung

  # M6-1 (decision 267): a qualifier straight after the section word, `var retain count
  # dint`, in any case, qualifies the one tag the line declares, and the line's messages
  # quote both words, `var retain`; a line with none is read as it was before qualifiers.
  # Told by its length and first letter first (may_qualify/1), so that a line of no
  # qualifier is read in what it was before M6-1, its name never folded.
  defp qualifier([{:name, _, word} | rest] = words) when may_qualify(word),
    do: qualifier_of(Map.get(@qualifiers, String.downcase(word)), word, rest, words)

  defp qualifier(words), do: {nil, nil, words}

  defp qualifier_of(nil, _word, _rest, words), do: {nil, nil, words}
  defp qualifier_of(retain, word, rest, _words), do: {retain, word, rest}

  defp qualified({nil, nil, rest}, {keyword, section, line}, diagnostics, types),
    do: declared(shape(rest, keyword, types), {section, nil}, line, diagnostics, types)

  defp qualified({retain, word, rest}, {keyword, section, line}, diagnostics, types),
    do:
      declared(
        again(qualifier(rest), word, rest, {"#{keyword} #{word}", types}),
        {section, retain},
        line,
        diagnostics,
        types
      )

  # M6-1 (decision 268): a program's var_input is told apart, `{:program, :var_input}`, as
  # the one section of a program that takes no qualifier; every other section is itself.
  defp of_kind(:var_input, :program), do: {:program, :var_input}
  defp of_kind(section, _kind), do: section

  # Decision 267: the two are alternatives, as IEC's grammar makes them, so a line takes
  # one, once.
  defp again({nil, nil, rest}, _word, rest, {kw, types}), do: shape(rest, kw, types)

  # M6-2's review (provisional reading 2): a line refused for its qualifiers alone still
  # declares its tag, with none, since neither of two can be taken, so that its uses are
  # checked (`:refused`, declared/5).
  defp again({_retain, second, rest}, word, _words, {kw, types}),
    do:
      {:refused, twice(String.downcase(second) == String.downcase(word), word, second),
       shape(rest, section_word(kw), types), :none}

  defp twice(true, word, second),
    do:
      "`#{second}` is given twice: a declaration takes `#{word}` once, as in " <>
        "`var #{word} count dint`"

  defp twice(false, word, second),
    do:
      "a declaration takes `retain` or `non_retain`, not both: found `#{word}` and " <>
        "`#{second}`"

  # M6-1 (decision 268): a program's var_input from Elixir with a qualifier, refused as a
  # host's mistake in the words its line would be.
  defp input!(%Tag{section: :var_input, retain: retain, name: name}, :program)
       when retain != nil,
       do: raise(ArgumentError, input_message(name, retain))

  defp input!(_tag, _kind), do: :ok

  defp input_message(name, retain),
    do:
      "`#{name}` is a program's var_input, which takes no `#{retain}`: a var_input holds " <>
        "the host's value, which every restart keeps where it fits"

  # M6-1: a qualifier anywhere but straight after the section word is told where it goes.
  # Since M6-2's review the line is read without it and declares its tag, with the
  # qualifier in its place where it has one and none otherwise (provisional reading 2).
  # Since RV-2's review a section that takes no qualifier, a program's var_input or a
  # var_external, is told so instead, as where the qualifier stands in its place: moved
  # there it would still be refused (refusal/3).
  defp misplaced(word, kw, shaped), do: {:refused, {:misplaced, word, kw}, shaped, :kept}

  defp refusal({:misplaced, word, kw}, section, shaped),
    do: misplaced_in(section, word, kw, shaped_name(shaped))

  defp refusal(message, _section, _shaped), do: message

  defp misplaced_in({:program, :var_input}, word, _kw, name) when is_binary(name),
    do: input_message(name, Map.fetch!(@qualifiers, String.downcase(word)))

  defp misplaced_in(:var_external, word, _kw, name) when is_binary(name),
    do: external_message(name, Map.fetch!(@qualifiers, String.downcase(word)))

  defp misplaced_in(_section, word, kw, _name),
    do:
      "`#{word}` comes straight after the section word, as in " <>
        "`#{section_word(kw)} #{word} count dint`"

  defp shaped_name({:ok, name, _type, _initial, _shown}), do: name
  defp shaped_name({:error, _message, %Tag{name: name}}), do: name
  defp shaped_name(_shaped), do: nil

  defp section_word(kw), do: kw |> String.split(" ") |> hd()

  # The section a line's words name: its first word's, a qualifier after it aside (M6-1).
  defp section_of(kw), do: Map.fetch!(@sections, String.downcase(section_word(kw)))

  # A block's type came from `types`, which `Logex.compile/2` checked on entry, so it is
  # known by being the one given under its name, not checked again for every instance.
  # Decision 202: an initial value written other than as its plain decimal is quoted as
  # written, `16#ffff`, which the tag, a value, does not keep.
  # M6-2's review: a line refused for a qualifier out of place or given twice, read
  # without it, declares what the rest of it declares, with the qualifier in its place
  # where there is one, and none where two were given.
  defp declared({:refused, message, shaped, kept}, {section, retain}, line, diagnostics, types),
    do:
      declared(
        shaped,
        {section, refused_keeps(kept, retain)},
        line,
        [diagnostic(line, refusal(message, section, shaped)) | diagnostics],
        types
      )

  # M6-1: a program's var_input refused for its qualifier, declared with none, so that its
  # uses are checked.
  defp declared(
         {:ok, name, _, _, _} = ok,
         {{:program, :var_input}, retain},
         line,
         diagnostics,
         types
       )
       when retain != nil,
       do:
         declared(
           ok,
           {:var_input, nil},
           line,
           [diagnostic(line, input_message(name, retain)) | diagnostics],
           types
         )

  defp declared(
         {:error, message, tag},
         {{:program, :var_input}, retain},
         line,
         diagnostics,
         types
       )
       when retain != nil,
       do:
         declared(
           {:error, message, tag},
           {:var_input, nil},
           line,
           [diagnostic(line, input_message(tag.name, retain)) | diagnostics],
           types
         )

  defp declared(shaped, {{:program, section}, retain}, line, diagnostics, types),
    do: declared(shaped, {section, retain}, line, diagnostics, types)

  defp declared({:ok, name, type, initial, shown}, {section, retain}, line, diagnostics, types) do
    tag = %Tag{
      name: name,
      type: type,
      section: section,
      initial: initial,
      line: line,
      retain: retain
    }

    {messages, _checked} = check(tag, types, %{}, shown)
    checked(messages, tag, line, diagnostics)
  end

  defp declared({:error, message}, _section, line, diagnostics, _types),
    do: {[], [diagnostic(line, message) | diagnostics]}

  # M2-5: a line whose type word names no type declares nothing, and its name is marked so
  # that its uses are excused (split/3).
  defp declared({:untyped, name, message}, _section, line, diagnostics, _types),
    do: {[{:untyped, name}], [diagnostic(line, message) | diagnostics]}

  defp declared({:error, message, tag}, {_section, retain}, line, diagnostics, _types),
    do:
      {recovered(%{tag | line: line, retain: retain}), [diagnostic(line, message) | diagnostics]}

  defp refused_keeps(:kept, retain), do: retain
  defp refused_keeps(:none, _retain), do: nil

  defp checked([], tag, _line, diagnostics), do: {[tag], diagnostics}

  defp checked(messages, tag, line, diagnostics),
    do:
      {checked_recovered(tag),
       Enum.reverse(Enum.map(messages, &diagnostic(line, &1)), diagnostics)}

  # M5-13's review (provisional): a scalar whose line is refused for its initial value
  # alone is declared with none, its type plainly known, as an array refused for its list
  # is (`recovered/1`); refused for anything else, it declares nothing, as before.
  defp checked_recovered(%Tag{type: type, initial: initial} = tag)
       when is_atom(type) and initial != nil,
       do: recover(check(%{tag | initial: nil}), %{tag | initial: nil})

  # M6-1 (provisional): so is one refused for its qualifier alone, `var_external retain e
  # bool`, declared with none, its uses checked.
  defp checked_recovered(%Tag{retain: retain} = tag) when retain != nil,
    do: recover(check(%{tag | retain: nil}), %{tag | retain: nil})

  defp checked_recovered(tag), do: recovered(tag)

  # M1-6: an instance declared in the wrong section, with an initial value, or with its
  # line broken after its type word, is still plainly an instance, so it is declared as
  # `var t1 ton` too, and its uses are not each reported as undeclared: one mistake, one
  # message. A bad name is not recovered, and any other broken line declares nothing, as a
  # broken line for a bool or a dint does, whose initial value could be any of its words.
  defp recovered(%Tag{type: %FbType{}, name: name} = tag),
    do: recover(name(name), %{tag | section: :var, initial: nil})

  # M5-14: an array of instances so; one whose sizes are refused declares nothing, and its
  # uses are excused, as an elementary array's are (array_recovered/3).
  defp recovered(%Tag{type: {:array, %FbType{}, dims}, name: name} = tag),
    do:
      instances_recovered(
        dimensions(counts?(dims), name, dims),
        name(name),
        %{tag | section: :var, initial: nil}
      )

  # M5-11: an array whose type is one is declared with no initial list where its list is
  # refused, so its uses are checked; one whose type is none declares nothing, and its
  # uses are excused, as an unknown type's are (split/4).
  defp recovered(%Tag{type: type, name: name} = tag) when is_array(type),
    do: array_recovered(array_type(name, type), name(name), tag)

  defp recovered(_tag), do: []

  defp instances_recovered([], named, tag), do: recover(named, tag)
  defp instances_recovered(_unsized, [], tag), do: [{:untyped, tag.name}]
  defp instances_recovered(_unsized, _bad_name, _tag), do: []

  defp array_recovered([], [], tag), do: [%{tag | initial: nil}]
  defp array_recovered(_untyped, [], tag), do: [{:untyped, tag.name}]
  defp array_recovered(_typed, _bad_name, _tag), do: []

  defp recover([], tag), do: [tag]
  defp recover(_problems, _tag), do: []

  # The shape of a declaration line, before its meaning is checked.
  defp shape([], kw, _types),
    do: {:error, "`#{kw}` needs a tag name and a type, as in `#{kw} fault bool`"}

  defp shape([{:branches, _} | _], _kw, _types),
    do: {:error, "a declaration cannot hold a branch group"}

  defp shape([literal | _], kw, _types) when is_literal(literal),
    do: {:error, "expected a tag name after `#{kw}`, found `#{Parser.spelling(literal)}`"}

  defp shape([{:name, _, name}], kw, types), do: {:error, short(one(name, types), name, nil, kw)}

  defp shape([{:name, _, name}, literal | _], kw, types) when is_literal(literal),
    do: {:error, short(one(name, types), name, Parser.spelling(literal), kw)}

  defp shape([{:name, _, _}, {:branches, _} | _], _kw, _types),
    do: {:error, "a declaration cannot hold a branch group"}

  defp shape([{:name, _, name}, {:name, _, word} | tail], kw, types) do
    type = declared_type(word, types)
    salvaged(typed(type, name, word, tail, {kw, types}), type, {name, kw})
  end

  # M5-11 (decision 151): a type word with sizes, `int[8]`, `real[4,8]` or `bool[2,3,4]`,
  # Logix's form (1756-PM004L pp.34-36), declares an array of that elementary type, each
  # size a literal number, judged by check/1 with every array's rule, from Elixir too; one
  # of an instance's type, `ton[4]`, waits for arrays of instances (decision 154), and one
  # sized by a tag's name, `int[n]`, is no array a program can declare. Either is refused
  # for its type word, its name's uses excused, as an unknown type's are.
  # Told from a scalar's type word by its last byte, which the clause's guard reads, so a
  # scalar's declaration costs what it did before arrays.
  defp declared_type(word, types) when binary_part(word, byte_size(word) - 1, 1) == "]",
    do: sized(Logex.Name.element(word), word, types)

  defp declared_type(word, types), do: type_of(String.downcase(word), word, types)

  defp sized(nil, word, types), do: type_word(word, types)

  defp sized({base, sizes}, word, types),
    do: array_of(type_word(base, types), Enum.map(sizes, &Logex.Name.subscript/1), {base, word})

  defp array_of(type, sizes, at) when is_elementary(type),
    do: literal_sizes(Enum.find(sizes, &match?({:tag, _}, &1)), type, sizes, at)

  defp array_of(nil, _sizes, {base, _word}), do: {:unknown, base}

  # M5-14 (decision 154): an array of instances, `ton[4]` or `seal[4]`, each element an
  # instance of its own; one of a block that would hold the block being compiled is
  # refused as an instance of it is.
  defp array_of(%FbType{} = type, sizes, at),
    do: literal_sizes(Enum.find(sizes, &match?({:tag, _}, &1)), type, sizes, at)

  defp array_of(recursive, _sizes, _at), do: recursive

  defp literal_sizes(nil, type, sizes, _at),
    do: {:array, type, Enum.map(sizes, fn {:literal, n} -> n end)}

  defp literal_sizes({:tag, size}, _type, _sizes, {_base, word}), do: {:sized_by_tag, word, size}

  # `var t1 ton 5 6`: the name and the type word came before the mistake (M1-6).
  defp salvaged({:error, message}, %FbType{} = type, {name, _kw}),
    do: {:error, message, %Tag{name: name, type: type, section: :var}}

  # M5-11: `var w int[2] 1 x`, an array whose initial list is broken, is still plainly an
  # array of its line's section, declared with no initial list, so its uses are checked.
  defp salvaged({:error, message}, {:array, _, _} = type, {name, kw}),
    do: {:error, message, %Tag{name: name, type: type, section: section_of(kw)}}

  defp salvaged(shaped, _type, _named), do: shaped

  defp typed(nil, name, type, tail, {kw, types}),
    do: unqualified(qualifier_word?(type), name, type, tail, {kw, types})

  defp typed({:unknown, base}, name, _word, tail, {kw, types}),
    do: untyped(String.downcase(name), name, base, tail, {kw, types})

  defp typed({:sized_by_tag, word, size}, name, _word, _tail, _kw),
    do:
      {:untyped, name,
       "`#{name}` is declared `#{word}`, sized by `#{size}`: an array's sizes are literal " <>
         "numbers, as in `int[8]`, fixed when the program compiles"}

  # M5-11 (decision 151): an array's initial list, one literal for every element in the
  # elements' order, each quoted as written where it is spelled (decision 202).
  # M5-14: an array of instances takes no initial list, as an instance takes no initial
  # value; it is still plainly an array of its line's section, so its uses are checked.
  # RV-2 (M15): a qualifier after an array's type word, before or among its initial list,
  # `var x int[2] retain 1 2` or `var t ton[2] retain`, is told where it goes, as a scalar's
  # is, and the line read without it, where it was told it was no literal of the list or
  # that an array of instances takes none.
  defp typed({:array, _, _} = type, name, word, [_ | _] = tail, at),
    do: array_initial(Enum.find_index(tail, &qualifier_operand?/1), type, {name, word}, tail, at)

  # M2-5: a function block never holds an instance of itself, at any depth (Ed 2 §2.5,
  # docs/organisation.md §4.3). Logex.Compiler marks the types that would. The line's name
  # is marked too, as an unknown type's is.
  defp typed({:recursive, chain}, name, _word, _tail, _kw),
    do: {:untyped, name, recursive(chain)}

  defp typed(type, name, _word, [], _kw), do: {:ok, name, type, nil, nil}
  defp typed(type, name, _word, [{:int_lit, _, v}], _kw), do: {:ok, name, type, v, nil}

  defp typed(type, name, _word, [{:int_lit, _, v, spelling}], _kw),
    do: {:ok, name, type, v, spelling}

  # M5-10: a real initial value, `var setpoint real 37.5`, quoted as written where its
  # spelling is kept.
  defp typed(type, name, _word, [{:real_lit, _, v} = literal], _kw),
    do: {:ok, name, type, v, Parser.spelling(literal)}

  defp typed(type, name, _word, [{:real_lit, _, v, spelling}], _kw),
    do: {:ok, name, type, v, spelling}

  defp typed(_type, _name, _word, [{:branches, _} | _], _kw),
    do: {:error, "a declaration cannot hold a branch group"}

  defp typed(_type, _name, _word, [literal, {:branches, _} | _], _kw) when is_literal(literal),
    do: {:error, "a declaration cannot hold a branch group"}

  # M6-2's review: so is a qualifier after an initial value, `var count dint 5 retain`.
  defp typed(type, name, word, [literal, {:name, _, extra} | rest], at)
       when is_literal(literal),
       do:
         after_type(
           qualifier_word?(extra),
           {type, name, word},
           [literal | rest],
           {:after_initial, extra, at}
         )

  defp typed(_type, name, _word, [literal, extra | _], _kw) when is_literal(literal),
    do: {:error, "unexpected #{describe(extra)} after the declaration of `#{name}`"}

  # M6-1: so is one after the type word, `var count dint retain`.
  defp typed(type, name, word, [{:name, _, extra} | _] = tail, at),
    do: after_type(qualifier_word?(extra), {type, name, word}, tail, at)

  defp typed(_type, name, _word, [extra | _], _kw),
    do: {:error, "unexpected #{describe(extra)} after the declaration of `#{name}`"}

  defp after_type(true, {type, name, word}, [{:name, _, qualifier} | rest], {kw, _} = at),
    do: misplaced(qualifier, kw, salvaged(typed(type, name, word, rest, at), type, {name, kw}))

  defp after_type(true, {type, name, word}, initial, {:after_initial, qualifier, {kw, _} = at}),
    do: misplaced(qualifier, kw, salvaged(typed(type, name, word, initial, at), type, {name, kw}))

  defp after_type(false, {_type, name, _word}, [_literal | _], {:after_initial, extra, _at}),
    do: {:error, "unexpected `#{extra}` after the declaration of `#{name}`"}

  defp after_type(false, {_type, name, _word}, [extra | _], _at),
    do: {:error, "unexpected #{describe(extra)} after the declaration of `#{name}`"}

  defp array_initial(nil, {:array, %FbType{}, _dims} = type, {name, _word}, _tail, _at),
    do: {:error, instances_initial(name, type)}

  defp array_initial(nil, type, {name, _word}, tail, _at),
    do: listed(Enum.all?(tail, &is_literal/1), type, name, tail)

  defp array_initial(index, type, {name, word}, tail, {kw, _types} = at) do
    {{:name, _, qualifier}, rest} = List.pop_at(tail, index)
    misplaced(qualifier, kw, salvaged(typed(type, name, word, rest, at), type, {name, kw}))
  end

  defp qualifier_operand?({:name, _, word}) when may_qualify(word), do: qualifier_word?(word)
  defp qualifier_operand?(_element), do: false

  defp listed(true, type, name, tail),
    do: {:ok, name, type, Enum.map(tail, &Parser.value/1), Enum.map(tail, &shown_literal/1)}

  defp listed(false, _type, name, tail),
    do: unlisted(Enum.find(tail, &(not is_literal(&1))), name)

  defp unlisted({:branches, _}, _name), do: {:error, "a declaration cannot hold a branch group"}

  defp unlisted(extra, name),
    do:
      {:error,
       "unexpected #{describe(extra)} in the initial list of `#{name}`: an array's initial " <>
         "list is one literal for every element"}

  defp shown_literal({:int_lit, _, _}), do: nil
  defp shown_literal(literal), do: Parser.spelling(literal)

  # The one word after a section: a type word first, since `ton` is a mnemonic too (M1-6).
  defp one(word, types), do: one_of(declared_type(word, types), word)
  defp one_of(nil, word), do: reserved(word)
  defp one_of({:recursive, _chain}, word), do: reserved(word)
  defp one_of({:unknown, _base}, word), do: reserved(word)
  defp one_of({:sized_by_tag, _, _}, word), do: reserved(word)
  defp one_of(type, _word), do: {:type, type}

  # A line with one word after its section: a tag with no type, or a type with no tag.
  defp short({:type, type}, word, _v, kw),
    do:
      "`#{kw}` needs a tag name before the type `#{word}`" <>
        as_in(type, section_of(kw), word, kw)

  # A name that can never be declared says so first, rather than ask for a type.
  defp short(nil, name, v, kw),
    do: typeless(dotted(String.contains?(name, "."), name), name, v, kw)

  defp short(reserved, name, _v, _kw), do: hd(name(reserved, name, :reserved))

  # An instance is declared only with `var` (M1-6), so its example is the declaration that
  # works, whatever section the line was written with.
  defp as_in(%FbType{} = type, section, word, _kw) when section != :var,
    do: "; #{instance_of(type)} is declared with `var`, as in `var #{example(type)} #{word}`"

  defp as_in(type, _section, word, kw), do: ", as in `#{kw} #{example(type)} #{word}`"

  defp typeless([message], _name, _v, _kw), do: message

  defp typeless([], name, nil, kw),
    do: "`#{name}` needs a type, as in `#{kw} #{name} bool` or `#{kw} #{name} dint`"

  defp typeless([], name, v, _kw), do: "`#{name}` needs a type before its initial value `#{v}`"

  # M6-1: a qualifier where a type word goes, `var count retain dint`, is told where it goes.
  # Read again without it, its name a token of no line, which no shape reads.
  defp unqualified(true, name, word, tail, {kw, types}),
    do: misplaced(word, kw, shape([{:name, nil, name} | tail], kw, types))

  defp unqualified(false, name, type, tail, at),
    do: untyped(String.downcase(name), name, type, tail, at)

  defp qualifier_word?(word), do: is_map_key(@qualifiers, String.downcase(word))

  defp untyped(_key, name, type, tail, {kw, types}),
    do: unknown_type(Enum.any?(tail, &type_word?(&1, types)), name, type, {kw, types})

  defp unknown_type(true, name, type, {kw, _types}),
    do: {:error, "`#{kw}` declares one tag: found `#{name}` and `#{type}` before the type"}

  # M2-5: the function blocks this compile was given are named too, where it was given any,
  # with a did-you-mean among them, since a block's name is matched exactly; and the line's
  # name is marked, so that its uses are excused (split/3). M3-2: the type words are
  # logex's own, the elementary ones and each of Logex.FbType.builtins/0, and the
  # did-you-mean is among them too, `tpp` told of `tp`. None of them differs from `type`
  # only in case, since a type word is read in any case, so a case-sensitive one is a
  # block's. Decision 520 (c, RV-20): the did-you-mean is offered among the first hundred
  # names the text cannot find (offered/1), and the blocks given, which a host may give by
  # the hundred, are listed by each of those and after them once, each looked at only
  # where a message needs them.
  defp unknown_type(false, name, type, {_kw, types}) do
    blocks = fn -> Enum.sort(for {block, %FbType{}} <- types, do: block) end

    unknown =
      "unknown type `#{type}`: logex has " <> listed(Enum.map(own_type_words(), &"`#{&1}`"))

    {:untyped, name,
     offer(
       type,
       fn -> own_type_words() ++ blocks.() end,
       & &1,
       "type names",
       &given_type(&1, unknown, blocks)
     )}
  end

  defp given_type("", unknown, blocks),
    do: listing(unknown, :blocks, fn -> given(Enum.map(blocks.(), &"`#{&1}`")) end)

  defp given_type(suggestion, unknown, blocks),
    do: unknown <> given(Enum.map(blocks.(), &"`#{&1}`")) <> suggestion

  # logex's own type words: the elementary types in the table's order, `bool`, then the
  # signed integers and the unsigned by width (M5-3), then the built-in function block
  # types in order, so a new built-in is named where it lands.
  defp own_type_words,
    do: type_words() ++ Enum.sort(Map.keys(FbType.builtins()))

  # The same as the values that declare them from Elixir: an alias's is its plain word's
  # (decision 163), named once.
  defp own_type_values,
    do: own_type_words() |> Enum.map(&as_value/1) |> Enum.uniq()

  # Decision 636 (RV-34): the function blocks given, as any list of names a diagnostic
  # gives, the first hundred and a count; logex's own type words are fewer.
  defp listed(words), do: named(words, & &1)

  defp given([]), do: ""
  defp given([one]), do: ", and the function block #{one}"

  defp given(names), do: ", and the function blocks " <> listed(names)

  defp recursive([block, block]),
    do:
      "`#{block}` cannot hold an instance of `#{block}`: " <>
        "a function block never holds an instance of itself"

  defp recursive([block, held | _] = chain),
    do:
      "`#{block}` cannot hold an instance of `#{held}` (#{chained(chain)}): " <>
        "a function block never holds an instance of itself, at any depth"

  defp type_word?({:name, _, word}, types),
    do: declared_type(word, types) not in [nil, {:unknown, Logex.Name.base(word)}]

  defp type_word?(_element, _types), do: false

  defp example(%FbType{name: name}), do: String.first(name) <> "1"
  defp example(type) when is_array(type), do: "temps"
  defp example(_elementary), do: "fault"

  defp describe({:name, _, word}), do: "`#{word}`"
  defp describe(literal) when is_literal(literal), do: "`#{Parser.spelling(literal)}`"

  @doc """
  M5-11 (decision 151): an array's type word, `int[8]`, as a configuration file's
  `var_global` line reads it, `{:ok, {:array, type, dims}}` for an elementary type and
  literal sizes, whatever their values, which `array_misfits/3` judges, or `:error` for
  any other: a type word with no sizes, an unknown base, sizes held in tags, or an
  instance's type.
  """
  def array_word(word) when is_binary(word), do: array_word_of(declared_type(word, %{}), word)

  defp array_word_of({:array, element, _} = type, _word) when is_elementary(element),
    do: {:ok, type}

  defp array_word_of(_other, _word), do: :error

  @doc """
  M5-11 (decision 151): what an array named `name`, of `type` and the initial list
  `initial`, nil for none, breaks of the rules every array meets, as messages naming it: its
  dimensions and sizes, and its initial list, its length and each element's value. The
  rules a declaration line's array meets, which a configuration's global array meets too.
  """
  def array_misfits(name, {:array, _, _} = type, initial) do
    typed = array_type(name, type)

    typed ++
      judged_initial(typed, %Tag{name: name, type: type, section: :var, initial: initial}, nil)
  end

  @doc """
  The rules a tag must meet however it is declared, as messages: the one validator for a
  declaration line and for `Logex.Tag.new!/4`.

  So it refuses, from Elixir too, what no declaration line can say (OE-1;
  `docs/organisation.md` §4.9, decisions 24 and 28): any initial value on an instance,
  whose preset is the number on the `ton` that runs it, with the message `var t1 ton 5`
  gets. A negative initial value it refused too, until a negative literal lexed (M3-3,
  decision 97): a dint's may now be negative, as `var offset dint -5` says.
  A compiled timer carries its preset as an initial value (`Logex.Compiler`), which no
  declaration may give, so this refuses it too.
  """
  def check(%Tag{} = tag) do
    {messages, _checked} = check(tag, %{}, %{})
    messages
  end

  # `shown` is the initial value as its declaration line wrote it, where that is not its
  # plain decimal (decision 202), and nil otherwise, and from Elixir.
  defp check(tag, types, checked, shown \\ nil)

  defp check(%Tag{type: %FbType{} = type} = tag, types, checked, _shown) do
    {known, checked} = fb_type(type, types, checked)

    {name(tag.name) ++ known ++ section(tag.section, tag) ++ looked_into(known, tag), checked}
  end

  # M5-14 (decision 154): an array of instances, its type known as an instance's is and its
  # sizes judged as any array's, declared as an instance is.
  defp check(%Tag{type: {:array, %FbType{} = type, dims}} = tag, types, checked, _shown) do
    {known, checked} = fb_type(type, types, checked)
    sized = dimensions(counts?(dims), tag.name, dims)

    {name(tag.name) ++
       known ++
       sized ++ section(tag.section, tag) ++ instances_into(known ++ sized, tag), checked}
  end

  # M5-11 (decision 151): an array's initial list is judged once its type is one; told by
  # its clause's head, so that a scalar's check costs what it did before arrays.
  defp check(%Tag{type: {:array, _, _} = type} = tag, _types, checked, shown) do
    typed = array_type(tag.name, type)

    {name(tag.name) ++
       typed ++
       section(tag.section, tag) ++ judged_initial(typed, tag, shown) ++ external(tag), checked}
  end

  defp check(%Tag{} = tag, _types, checked, shown),
    do:
      {name(tag.name) ++
         type(tag.type) ++
         section(tag.section, tag) ++ initial(tag, shown) ++ external(tag), checked}

  defp name(name) when is_binary(name), do: name(reserved(name), name, Logex.Lexer.tokenize(name))
  defp name(name), do: ["#{shown(name)} is not a tag name"]

  defp name(:mnemonic, name, _), do: ["`#{name}` is an instruction and cannot name a tag"]
  defp name(:type, name, _), do: ["`#{name}` is a type and cannot name a tag"]
  defp name(:section, name, _), do: ["`#{name}` is a keyword and cannot name a tag"]
  defp name(:qualifier, name, _), do: ["`#{name}` is a keyword and cannot name a tag"]

  # M5-11: brackets name no tag either: they are kept for an element's subscripts (decision
  # 151), told by the name's last byte, which the clause's guard reads.
  defp name(nil, name, {:ok, [{:name, _, name}], _})
       when binary_part(name, byte_size(name) - 1, 1) == "]",
       do: [
         "#{label(name)} cannot name a tag: brackets are kept for an element's subscripts, as in " <>
           "`temps[3]`"
       ]

  defp name(nil, name, {:ok, [{:name, _, name}], _}),
    do: dotted(String.contains?(name, "."), name)

  defp name(nil, name, _), do: ["#{shown(name)} is not a tag name"]

  # A name with `.` parts lexes as one token (PLAN.md §5), but the `.` reaches into an
  # instance, so it never names a tag of its own.
  defp dotted(false, _name), do: []

  defp dotted(true, name),
    do: ["#{label(name)} cannot name a tag: `.` is kept for a member, as in a timer's `t1.dn`"]

  defp type(type) when type in @type_atoms, do: []

  # M3-2: from Elixir, a type is an atom or a function block type's value, so each of
  # logex's type words is named as the value that declares it, and a type spelled like one,
  # `:tof` or `:Dint`, is told of it.
  defp type(type),
    do: [
      "unknown type #{shown(type)}: logex has " <>
        listed(own_type_values()) <> spelled_as(type)
    ]

  # M5-11 (decision 151): an array of an elementary type, of one to three dimensions, each
  # of 1 element or more, and of 65,536 elements in all at most (§4.12's proposal, which
  # M5-11's spike measured; provisional), each refusal naming the tag.
  defp array_type(name, {:array, type, dims}) when type in @type_atoms,
    do: dimensions(counts?(dims), name, dims)

  defp array_type(name, {:array, type, _dims}),
    do: [
      "#{label(name)} is an array whose elements are of an elementary type, as in " <>
        "{:array, :int, [8]}: logex has " <>
        listed(Enum.map(@type_atoms, &Logex.Lexer.inspected/1)) <> ", found #{shown(type)}"
    ]

  # A proper list of integers, one or more: Enum.all?/2 raises on an improper one.
  defp counts?([_ | _] = dims), do: integers?(dims)
  defp counts?(_dims), do: false

  defp integers?([n | rest]) when is_integer(n), do: integers?(rest)
  defp integers?([]), do: true
  defp integers?(_improper), do: false

  defp dimensions(false, name, dims),
    do: [
      "#{label(name)} is an array whose sizes are a list of one to three counts, as in " <>
        "{:array, :int, [4, 8]}, found #{shown(dims)}"
    ]

  defp dimensions(true, name, dims) when length(dims) > 3,
    do: [
      "#{label(name)} is declared with #{length(dims)} dimensions, `[#{joined(dims)}]`: " <>
        "an array has one to three, as in `int[8]`, `int[4,8]` or `int[2,3,4]`"
    ]

  defp dimensions(true, name, dims), do: sizes(Enum.find(dims, &(&1 < 1)), name, dims)

  defp sizes(nil, name, dims), do: within_limit(Logex.Array.size(dims), name, dims)

  defp sizes(size, name, dims),
    do: [
      "#{label(name)} is declared with a dimension of #{Lexer.shown_number(size)}, " <>
        "`[#{joined(dims)}]`: " <>
        "each dimension of an array holds 1 element or more"
    ]

  defp within_limit(size, name, dims) when size > 65_536,
    do: [
      "#{label(name)} would hold #{Lexer.shown_number(size)} elements, `[#{joined(dims)}]`: " <>
        "an array " <>
        "holds 65536 at most"
    ]

  defp within_limit(_size, _name, _dims), do: []

  # Decision 583 (RV-31): an array's sizes as a refusal quotes them, each through the one
  # cut a compile makes, a long size's first characters and how many it has.
  defp joined(dims), do: Enum.map_join(dims, ",", &Lexer.shown_number/1)

  # Decisions 370 and 403 (RV-9, RV-12): a declaration of instances holds 65,536 elements
  # at most, counting every tag, element and instance it holds at every depth
  # (`Logex.Array.deep_size/1`), as an array holds 65,536 of its own: an array of 256
  # blocks each holding `ton[256]` alone holds 65,792, an instance of a block holding
  # `int[65535]` alone 65,536, refused and taken at its line before anything is built. It
  # is judged by instance/1 and instances/1, once its type is known and its own sizes
  # taken, so a type the compile does not know is never counted and an array past the
  # bound by its own sizes is told so alone; each reads its type's `elements` in a
  # clause's guard, so a declaration of a type that holds nothing pays nothing for it: an
  # instance's guard is the bound itself, one for the instance and its type's `elements`,
  # and an array of instances' is that its type holds anything, its count then judged
  # here.
  defp held_within(%Tag{name: name, type: type}),
    do: held_limit(Logex.Array.deep_size(type), name, type)

  defp held_limit(count, name, type) when count > 65_536, do: [held_message(count, name, type)]
  defp held_limit(_count, _name, _type), do: []

  defp held_message(count, name, type),
    do:
      "#{label(name)} would hold #{Lexer.shown_number(count)} elements at every depth, " <>
        "#{holding(type)}: a " <>
        "declaration holds 65536 at most, counting every tag, element and instance it holds " <>
        "at every depth"

  defp holding({:array, %FbType{name: name, elements: elements}, dims}),
    do:
      "#{instances_of(Logex.Array.size(dims))} of `#{name}`, `[#{joined(dims)}]`, " <>
        "each counting itself and the #{elements} its type holds"

  defp holding(%FbType{name: name, elements: elements}),
    do: "the instance itself and the #{elements} its type `#{name}` holds"

  defp instances_of(1), do: "1 instance"
  defp instances_of(count), do: "#{Lexer.shown_number(count)} instances"

  defp as_value(word) when is_map_key(@types, word),
    do: Logex.Lexer.inspected(Map.fetch!(@types, word))

  defp as_value(word), do: "Logex.FbType.#{FbType.builtin(word).name}()"

  defp spelled_as(type) when is_atom(type), do: spelled(Atom.to_string(type))
  defp spelled_as(type) when is_binary(type), do: spelled(type)
  defp spelled_as(_type), do: ""

  # A word that is one of logex's type words, in any case, is told of it outright, as a
  # declaration line reads it; any other, of the nearest, as suggest/4 finds it.
  defp spelled(word) when byte_size(word) > @longest_text, do: ""

  defp spelled(word) do
    folded = String.downcase(word)
    word_of(Enum.find(own_type_words(), &(&1 == folded)), word)
  end

  defp word_of(nil, word), do: suggest(word, own_type_words(), &as_value/1)
  defp word_of(found, _word), do: " — did you mean `#{as_value(found)}`?"

  # A built-in function block type, exactly as Logex.FbType gives it; one this compile was
  # given, or a tag before held, by being that one, by value; or since M2-5 any user type
  # `Logex.compile/2` could have given, the one its source text compiles to
  # (`Logex.FbType.check/2`, decision 54), each type its table shares with the types this
  # compile checked before it compiled again no more. A hand-built one may hold anything,
  # and is refused, never looked up by a name that is not a string.
  defp fb_type(%FbType{name: name, body: nil} = type, _types, checked) when is_binary(name),
    do: {known(FbType.builtin(name) == type, type), checked}

  defp fb_type(%FbType{name: name} = type, types, checked) when is_binary(name),
    do: given(Map.get(types, name) == type, type, checked)

  defp fb_type(type, _types, checked), do: {known(false, type), checked}

  defp given(true, type, checked), do: {known(true, type), checked}
  defp given(false, type, checked), do: user(FbType.check(type, checked), type, checked)

  defp user({:ok, checked}, type, _checked), do: {known(true, type), checked}
  defp user(:error, type, checked), do: {known(false, type), checked}

  defp instances_into([], tag), do: instances(tag)
  defp instances_into(_unknown, _tag), do: []

  # An instance of a type that is not logex's is not looked into: its members may be junk.
  defp looked_into([], tag), do: instance(tag)
  defp looked_into(_unknown, _tag), do: []

  defp known(true, _type), do: []

  defp known(false, type),
    do: [
      "unknown function block type #{shown(type.name)}: logex has the built-in types of " <>
        "Logex.FbType.builtins/0 and the types Logex.compile/2 gives for a function block's file"
    ]

  # M1-6: an instance is the program's own state. It is not supplied from outside, and the
  # host reads none as an output, so the outputs of a scan of the program's own state stay
  # integers (docs/organisation.md §4.6; Logex.Runtime says what a state kept across a
  # recompile carries). Its preset is the operand of the instruction that runs it, and
  # nothing else: OE-1 withdrew the `%{"pre" => ms}` a tag from Elixir could carry, since a
  # `ton` silently replaced it and, with none, no text could give that `.pre`.
  defp instance(%Tag{section: section, name: name} = tag)
       when section in [:var_input, :var_output, :var_external],
       do: [
         "#{label(name)} is #{instance_of(tag.type)}: an instance is the program's own, " <>
           "declared with `var`, as in `var #{display(name)} #{tag.type.name}`, not with " <>
           "`#{section}`"
       ]

  defp instance(%Tag{initial: nil, name: name, type: %FbType{elements: elements} = type})
       when elements >= 65_536,
       do: [held_message(1 + elements, name, type)]

  defp instance(%Tag{initial: nil}), do: []

  defp instance(%Tag{name: name, type: %FbType{body: %Logex.Program{}}} = tag),
    do: [
      "#{label(name)} is #{instance_of(tag.type)}, which takes no initial value: its " <>
        "members start where its type says"
    ]

  # M3-1: on the instruction its type's rules name, a ctud's `ctu` first.
  defp instance(%Tag{name: name, type: type} = tag) do
    {symbol, example} = preset_example(FbType.rules(type))

    [
      "#{label(name)} is #{a_or_an(tag.type.name)}: its preset is the number on its " <>
        "`#{symbol}` " <>
        "instruction, as in `#{symbol} #{display(name)} #{example}`, not an initial value on " <>
        "its declaration"
    ]
  end

  # M5-14 (decision 154): an array of instances is the program's own, as an instance is,
  # declared with `var` and with no initial values: each element's preset is the number on
  # the instruction that runs it, and a user block's members start where its type says.
  defp instances(%Tag{section: section, name: name, type: {:array, type, dims}} = tag)
       when section in [:var_input, :var_output, :var_external],
       do: [
         "#{label(name)} is #{a_type(tag.type)}: an array of instances is the program's own, " <>
           "declared with `var`, as in `var #{display(name)} #{type.name}[#{Enum.join(dims, ",")}]`" <>
           ", not with `#{section}`"
       ]

  defp instances(%Tag{initial: nil, type: {:array, %FbType{elements: elements}, _dims}} = tag)
       when elements > 0,
       do: held_within(tag)

  defp instances(%Tag{initial: nil}), do: []
  defp instances(%Tag{name: name, type: type}), do: [instances_initial(name, type)]

  defp instances_initial(name, {:array, %FbType{body: %Logex.Program{}}, _dims} = array),
    do:
      "#{label(name)} is #{a_type(array)}, which takes no initial values: each element's " <>
        "members start where its type says"

  defp instances_initial(name, {:array, type, dims} = array) do
    {symbol, example} = preset_example(FbType.rules(type))
    first = Logex.Array.name(display(name), Enum.map(dims, fn _ -> 0 end))

    "#{label(name)} is #{a_type(array)}, which takes no initial values: each element's " <>
      "preset is the number on its `#{symbol}` instruction, as in `#{symbol} #{first} " <>
      "#{example}`"
  end

  defp preset_example(%{kind: kind, runs: runs}),
    do: {runs |> Map.keys() |> Enum.max(), preset_number(kind)}

  defp preset_number(:timer), do: 5000
  defp preset_number(:counter), do: 10

  defp display(name) when is_binary(name), do: name
  defp display(_name), do: "t1"

  # M6-1 (decisions 267 and 268): a tag's qualifier, nil where its line has none, which a
  # `var_external` never takes, its global carrying it; a program's `var_input`, which no
  # restart puts back, is refused by Logex.Compiler, which knows a program from a block.
  defp retain_of(%Tag{retain: nil}), do: []

  defp retain_of(%Tag{retain: retain, section: :var_external, name: name})
       when retain in @qualifier_atoms,
       do: [external_message(name, retain)]

  defp retain_of(%Tag{retain: retain}) when retain in @qualifier_atoms, do: []

  defp retain_of(%Tag{retain: retain, name: name}),
    do: [
      "unknown qualifier #{shown(retain)} on #{label(name)}: logex has :retain and " <>
        ":non_retain, or nil for none"
    ]

  defp external_message(name, retain),
    do:
      "#{label(name)} is a var_external, which takes no `#{retain}`: its global carries " <>
        "it, as the configuration declares it"

  defp section(section) when section in @section_atoms, do: []
  defp section(section), do: ["unknown section #{shown(section)}"]

  # The section and, since M6-1, the qualifier, read in one call where the line has none,
  # so a tag of no qualifier is checked in what it was before M6-1.
  defp section(section, %Tag{retain: nil}) when section in @section_atoms, do: []
  defp section(section, tag), do: section(section) ++ retain_of(tag)

  # Messages name the tag with label/1, because from Elixir the name itself may be the
  # thing that is wrong.
  defp judged_initial([], tag, shown), do: initial(tag, shown)
  defp judged_initial(_untyped, _tag, _shown), do: []

  defp initial(%Tag{initial: nil}, _shown), do: []

  defp initial(%Tag{section: :var_input, name: name}, _shown),
    do: [
      "#{label(name)} is a var_input: its value comes from outside, so it takes no initial value"
    ]

  # M2-4: Ed 2 §2.4.3.2, p.43: "Initial values cannot be given in VAR_EXTERNAL
  # declarations." Its value is its global's, `Logex.Configuration.initial/1`'s at a start.
  defp initial(%Tag{section: :var_external, name: name}, _shown),
    do: [
      "#{label(name)} is a var_external: its value is the configuration's global of that " <>
        "name, so it takes no initial value"
    ]

  # M5-11 (decision 151): an array's initial list, one value for every element in the
  # elements' order, each judged as an initial value of its elements' type, by the
  # element's name, `limits[2]`; one of another length is refused, where IEC truncates or
  # fills with a warning (Ed 3 pp.39-40).
  defp initial(%Tag{type: {:array, _, _} = type, name: name, initial: values}, shown)
       when is_list(values),
       do: initial_list(proper_length(values), type, name, {values, shown})

  defp initial(%Tag{type: {:array, _, _} = type, name: name, initial: v}, _shown),
    do: [
      "#{label(name)} is #{a_type(type)}: its initial value is a list of its elements' " <>
        "values, found #{shown(v, charlists: :as_lists)}"
    ]

  # M5-10: a real's initial value is a number, an integer or a float; any other type's an
  # integer, a real one refused as a real literal in its slot is (decision 147).
  defp initial(%Tag{type: type, name: name, initial: v}, _shown)
       when type in @reals and not is_number(v),
       do: ["the initial value of #{label(name)} must be a number, found #{shown(v)}"]

  # RV-2 (the review after Milestone 6, a3-compiler2-9): a real literal is quoted as written,
  # `1.5e1`, as every message quotes a literal (decision 202), where it was its value,
  # 15.0; a value from Elixir, which has no spelling, as the value it is.
  defp initial(%Tag{type: type, name: name, initial: v}, shown)
       when type not in @reals and not is_integer(v),
       do: ["the initial value of #{label(name)} must be an integer, found #{found(shown, v)}"]

  # The review after Milestone 6 (a5-data-model-8): -0.0 from Elixir, which no line gives,
  # a line's `-0.0` being read as 0.0, and which no real holds (decision 150), is refused,
  # an array's element by element, where until then an edit to the same tag declared on a
  # line reported `{:initial_changed, "x", {-0.0, 0.0}}`.
  defp initial(%Tag{type: type, name: name, initial: v}, nil)
       when type in @reals and v === -0.0,
       do: [
         "#{label(name)} is #{a_type(type)}: its initial value is -0.0, which no real holds " <>
           "and no line gives, a line's `-0.0` being 0.0: give 0.0"
       ]

  # Decision 231: an initial value that underflowed, `var big lreal 1.0e-400`, its value
  # 0.0 and its spelling no zero's, is refused as too near 0.0, as a subnormal one is.
  defp initial(%Tag{type: type, name: name, initial: v}, shown)
       when type in @reals and v == 0.0 and is_binary(shown),
       do:
         fit(
           not Parser.underflowed?({:real_lit, nil, v, shown}),
           type,
           name,
           {quoted(shown, v), v}
         )

  defp initial(%Tag{type: type, name: name, initial: v}, shown) when type in @type_atoms,
    do: fit(holds?(type, v), type, name, {quoted(shown, v), v})

  defp initial(_tag, _shown), do: []

  defp initial_list(-1, array, name, {values, _shown}),
    do: [
      "#{label(name)} is #{a_type(array)}: its initial value is a list of its elements' " <>
        "values, found #{shown(values, charlists: :as_lists)}"
    ]

  defp initial_list(length, {:array, type, dims} = array, name, {values, shown}) do
    size = Logex.Array.size(dims)

    elements(
      length == size,
      {array, name, size, length},
      Enum.zip([Logex.Array.indexes(dims), values, shown_list(shown, length)]),
      type
    )
  end

  defp elements(true, {array, name, _size, _length}, elements, type),
    do:
      elements
      |> Enum.flat_map(fn {index, v, shown} ->
        tag = %Tag{type: type, name: element_name(name, index), section: :var, initial: v}
        initial(tag, shown)
      end)
      |> Logex.Array.capped(&more_misfits(array, name, &1))

  defp elements(false, {array, name, size, length}, _elements, _type),
    do: [
      "#{label(name)} is #{a_type(array)}: its initial list holds #{length} " <>
        "#{plural(length, "value")}, and an array's holds one for every element, #{size}, " <>
        "in the elements' order"
    ]

  defp more_misfits(array, name, count),
    do:
      "#{label(name)} is #{a_type(array)}: its initial list holds #{count} more " <>
        "#{plural(count, "value")} outside its type, not listed"

  defp element_name(name, index) when is_binary(name), do: Logex.Array.name(name, index)
  defp element_name(name, index), do: Logex.Array.name(shown(name), index)

  defp shown_list(shown, _length) when is_list(shown), do: shown
  defp shown_list(_none, length), do: List.duplicate(nil, length)

  defp plural(1, word), do: word
  defp plural(_count, word), do: word <> "s"

  defp proper_length([]), do: 0
  defp proper_length([_ | rest]), do: plus_one(proper_length(rest))
  defp proper_length(_improper), do: -1

  defp plus_one(-1), do: -1
  defp plus_one(n), do: n + 1

  defp found(spelling, _v) when is_binary(spelling), do: spelling
  defp found(_none, v), do: shown(v)

  # Decision 583 (RV-31): a value from Elixir, which has no spelling, through the one cut
  # a compile makes: a long number's first characters and how many it has.
  defp quoted(nil, v), do: Lexer.quoted_number(v)
  defp quoted(spelling, _v), do: "`#{spelling}`"

  # M2-4: a var_external's name is a global's too, declared with `var_global` in a
  # configuration file, so a word that file reserves names none, in any case
  # (docs/organisation.md §4.8). A word reserved here too is refused by name/1 already.
  defp external(%Tag{section: :var_external, name: name}) when is_binary(name),
    do: keyword(reserved(name) == nil and String.downcase(name) in Text.keywords(), name)

  defp external(_tag), do: []

  defp keyword(false, _name), do: []

  defp keyword(true, name),
    do: [
      "`#{name}` is a keyword of a configuration file, where a var_external's global is " <>
        "declared, so it cannot name a var_external"
    ]

  defp fit(true, _type, _name, _v), do: []

  defp fit(false, type, name, {shown, v}),
    do: ["#{label(name)} is #{a_type(type)}: #{initial_of_literal(type, v, shown)}"]

  defp initial_of_literal(type, v, shown) when is_float(v) or type in @reals,
    do: literal_misfit(type, v, shown)

  defp initial_of_literal(type, _v, shown), do: initial_misfit(type, shown)

  # RV-33's review (F3): a tag's name whole, as a compile's diagnostic quotes it; a refusal
  # of `Logex.Tag.new!/5` cuts one past 4,096 bytes where it raises (`validated/2`).
  defp label(name), do: Logex.Lexer.quoted_whole(name)

  # A value a refusal shows, as `inspect/2` does, each long number in it cut (decision
  # 583, `Logex.Lexer.inspected/2`).
  defp shown(value, options \\ []), do: Lexer.inspected(value, options)

  # Tags from Elixir first, then the source's own, each checked against those before it.
  # `folded` indexes the table by lowercased name, so a case-only twin is one lookup.
  defp table(declared, tags, diagnostics) do
    {tables, []} = Enum.reduce(declared, {{%{}, %{}}, []}, &enter(&1, &2, :raise))

    {{table, _folded}, diagnostics} =
      Enum.reduce(tags, {tables, diagnostics}, &enter(&1, &2, :report))

    {table, diagnostics}
  end

  defp enter(tag, {{table, folded}, diagnostics}, mode) do
    key = String.downcase(tag.name)
    clash(Map.get(folded, key), tag, key, {table, folded}, diagnostics, mode)
  end

  defp clash(nil, tag, key, {table, folded}, diagnostics, _mode),
    do: {{Map.put(table, tag.name, tag), Map.put(folded, key, tag)}, diagnostics}

  defp clash(%Tag{name: name} = first, %Tag{name: name} = tag, _key, tables, diagnostics, mode),
    do: {tables, report(mode, tag, "`#{name}` is declared twice: #{first(first)}", diagnostics)}

  defp clash(first, tag, _key, tables, diagnostics, mode) do
    message =
      "`#{tag.name}` and `#{first.name}`#{where(first)} differ only in case: " <>
        "tags are case-sensitive, so these would be two tags"

    {tables, report(mode, tag, message, diagnostics)}
  end

  defp first(%Tag{line: nil}), do: "the caller's table already has it"
  defp first(%Tag{line: line}), do: "first on line #{line}"

  defp where(%Tag{line: nil}), do: " (the caller's table)"
  defp where(%Tag{line: line}), do: " (line #{line})"

  defp report(:raise, _tag, message, _diagnostics), do: raise(ArgumentError, message)

  defp report(:report, tag, message, diagnostics),
    do: [diagnostic(tag.line, message) | diagnostics]

  defp diagnostic(line, message), do: %Diagnostic{stage: :validate, line: line, message: message}
end
