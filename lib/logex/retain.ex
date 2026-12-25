defmodule Logex.Retain do
  @moduledoc false
  # M6-5 (docs/organisation.md §4.13, decisions 275, 276, 285 and 312): the store, the file
  # on the host's disk that stands in for battery-backed memory. Internal: `Logex.Runner`
  # alone reads and writes it, the core staying pure (decision 282), and a resource's
  # retained image, `Logex.Runtime.retained/1`'s, is what it holds.
  #
  # Its text is decision 276's, a person's to read after an incident and, where decision
  # 284 has it, to edit by hand, since decision 355 (RV-5) of version 2 and since decision
  # 530 (RV-26), as every store the runner writes names its program, of version 3, and
  # since decision 604 (RV-34), as every one it writes holds the digest of its value lines,
  # of version 4, each digest after the word of its scheme since decision 641 (RV-34), built
  # before version 4 landed, so that none is without it:
  #
  #     logex retain 4
  #     configuration plant written 2026-10-27T14:00:00Z
  #     resource md5 3c59dc048e8850243be8079a5c74d079
  #     program motor md5 7d793037a0760186574b0282f2f435e7
  #     global total_boxes dint 41
  #     trigger arm 0
  #     instance m1 motor
  #     m1.boxes ctu
  #     m1.boxes.cu bool 1
  #     m1.boxes.cv dint 41
  #     m1.weights int[8] 0 0 12 14 0 0 0 0
  #     digest md5 9e107d9d372bb6826bd81d3542a419d6
  #     end 13 lines
  #
  # a header, `logex retain 4`; the configuration's name and the time of the write on the
  # host's wall clock, in UTC to the second, for a person and for `status/1`, never for a
  # timer; since decision 517 (c) (RV-21) the program the runner ran as it wrote the store,
  # `resource <scheme> <digest>`, of the configuration's own lines, and `program <type>
  # <scheme> <digest>`, of each program type's text, in name order, the scheme's word a row
  # of schemes/0 (decision 641; a store of version 3 or 2 gives each digest alone, MD5's),
  # since decision 527 (RV-26) as
  # `Logex.Printer` prints it and since decision 532 (RV-27) with each word logex reads in
  # any case lowercased and a literal bit number in brackets the plain bit, `XIC` and
  # `w.[4]` read as `xic` and `w.4` (written_by/1), which a warm fresh start lays beside the
  # program it is given and warns where they differ (warning/3), a store written before
  # RV-21 naming none and read as it was, and one that names a type and no resource
  # refused, each line read wherever it stands (decision 531); since decision 530 (RV-26)
  # the header `logex retain 3`, where RV-21 wrote these lines under `logex retain 2`, so
  # that a logex before RV-26 says plainly that it does not read the store's version, where
  # one before RV-21 told its `resource` line as one before any `instance` line. A store of
  # `logex retain 2` that names its program, RV-21's, names each type by its text's bytes,
  # and is laid beside the start's program digested so (compared/3, decision 534); one of
  # `logex retain 3` that names none, a hand edit's, is refused at its first line, as one
  # that names it in part is (decision 535, RV-27), where it was read as naming none, and
  # since decision 539 (RV-28) one that names its resource and no program type at its
  # `resource` line (decision 543), where it was read and warned that each type was not in
  # the store, each of the three partial forms told only once its count reads, since
  # decision 544 (RV-29) decision 531's too (naming/3); encode/2, which names no program,
  # writes `logex retain 2`; each retained
  # global, `global <name> <type> <value>`; since decision 313 each
  # retained `single`'s last sample, `trigger <name> <sample>`, and since RV-3's review a
  # task's own where it is not its trigger's, `trigger <task> <sample>` (decision 350); and
  # each instance whose
  # program retains anything, `instance <name> <program type>`, followed by its lines in
  # path order (`Logex.Image.ordered/1`), each instance on the way to a value `<path>
  # <kind>`, an array of instances `m1.lane_t ton[4]`, and each value `<path> <type>
  # <value>`, an array's elements in the elements' order, the rightmost subscript fastest,
  # each path the instance's name and then the path inside it, an element by its
  # subscripts' values (decision 312). An integer and a bool are written in decimal, a real
  # in the shortest text that reads back to it, a single's for a `real` (`Logex.Real.
  # spelled/2`), and a timer's `last` never (decision 273); and since decision 604 (RV-34)
  # the digest of the value lines, `digest <scheme> <digest>`, just before the end line,
  # the MD5 of every line after the configuration's but the naming lines and itself, each
  # ended by LF, so that a hand edit that does not mend it is refused at the next fresh
  # start, told what to write, the scheme's word and the digest its lines give, and the
  # way out, its version `logex retain 4`, a store of
  # version 3, 2 or 1, which holds none, read as before and one of 4 with none refused,
  # told that its end may have been lost and the way out alone (seal/2, unsealed/3;
  # decisions 664 to 668 and 671).
  #
  # The end line (decision 355): a store's last line is `end <count> lines`, its count of
  # lines, the header and the end line among them, as `wc -l` counts a file whose last
  # line ends with a newline (the words decision 409's), and since decision 410 however
  # each line ends, LF, CRLF or a lone CR. A store of version 2 whose last line is no end
  # line, or whose end line counts other than the lines it has, is refused at a fresh
  # start, naming the file and the line, so that a store is read whole or not at all. Why
  # a count of lines catches both kinds of cut: a cut keeps a file's first bytes, and the
  # end line, which holds the count, is the last of them. A cut at a line boundary, or
  # inside a line before the end line, a value's number cut in its digits among them,
  # takes the end line with it, and the line that is then last counts nothing; a cut
  # inside the end line cuts its count or the word after it, and a count cut in its digits
  # is smaller than the lines before it and it, which the cut did not change. Only a cut
  # of the last newline alone keeps every line whole, and that store is read. The count
  # catches, too, a line lost or doubled inside the file, and a line a hand edit added or
  # removed without changing it. A store of version 1, which has no end line, is read as
  # it was, a cut one among it; every store written since RV-5 is of version 2, and since
  # RV-26 of version 3, whose end line is version 2's, a cut one refused naming its own
  # header.
  #
  # A store's lines end with LF, as the runner writes them, and since decision 410 (RV-13)
  # a line ended by CRLF or a lone CR is read alike, as B8 has the source's and a
  # configuration file's readers read it, so that a store a hand edit saved with CRLF line
  # ends starts, where RV-5 (a7-docs-1, c2-runner-persist-10) refused it at its first line
  # holding a carriage return; a store saved so and cut short is refused as any cut store
  # is, its last line no end line or its count cut. A refusal names the file and each
  # line, bounded and printable as `Logex.Refusal` has it, the forces file's and the
  # image's too (b3-store-image-11); and a comment, a tab and a byte no store holds are
  # each told as what it is (b3-store-image-10), where a line holding one was told as a
  # line of no shape, or one before any instance's lines, and an empty line after the end
  # line as one, where it would be told as a store cut short. Since RV-5's review a store
  # that begins with a byte-order mark, as an editor that saves UTF-8 with one writes it,
  # is told so in plain words and the rest read as if it were not there; a store cut after
  # its header, inside its second line or at its end, is told once, at the line the cut
  # left last; an end line in a store whose header is not `logex retain 2`, which only
  # version 2's rule reads, and since RV-26 version 3's, is told as one that header does
  # not take, never as one before the store's last, its message naming version 2 alone,
  # since RV-26's review naming versions 3 and 2 in a store of a header this logex does
  # not read, `logex retain 3 ` mistyped among them, and since decision 536 (RV-27) in a
  # store of `logex retain 1` too, one message for every header that takes no end line;
  # and the message for a store cut short said that `start: :cold`
  # writes over it at once, and since decision 417 (RV-13) says that it copies it first,
  # to the next of its numbered copies (decision 418), and then writes over it, as a cold
  # start over any store a fresh start would refuse does (`Logex.Runner`), the way out
  # every refusal of the naming lines ends with too since decision 540 (RV-28), and since
  # decision 545 (RV-29) the renamed configuration's, where it said nothing of the copy,
  # told from one place (`@way_out`, told_once/1), once a refusal; a refusal for what a hand
  # can mend, a junk line, a naming line's digest mistyped or a miscount, tells none
  # (decision 545), and since RV-34's second host lane's review a digest line mistyped
  # tells it where nothing else is wrong, with the digest its lines give (unsealed/3).
  # Since decision 684 (RV-36) a scheme's word a hand mistyped, where the line is the
  # store's own, tells what to write and no way out (mistyped/3).

  alias Logex.{Array, Declarations, Image, Real, Refusal}

  # Decision 530 (RV-26): the header of a store that names its program, as the runner
  # writes every store; and that of one that names none, as encode/2 writes it and every
  # store was written from decision 355 to RV-26, read as it was.
  @header "logex retain 4"
  @named "logex retain 3"
  @unnamed "logex retain 2"

  # The headers this logex reads, the newest first; those of a store that names its
  # program, decision 530's and decision 604's (RV-34); and those that end with an end
  # line, decision 355's.
  @headers [@header, @named, @unnamed, "logex retain 1"]
  @naming [@header, @named]
  @ending [@header, @named, @unnamed]

  # Decision 417 (RV-13), and since decision 540 (RV-28) from this one place for every
  # refusal that tells it, the cut-short store's (ending/4), each of the naming lines'
  # (unnamed/1) and since decision 545 (RV-29) the renamed configuration's
  # (configuration/3), each marked by way_out/1 and told by told_once/1: the way to start
  # over a store a fresh start refuses, a cold start, which copies it first to the next of
  # its numbered copies (decision 418) and then writes a new store over it.
  @way_out "start it with start: :cold to start over it, which copies it first to the next " <>
             "`.dropped.<n>` beside it and then writes a new store over it"

  @reals Declarations.reals()

  # Each elementary type by its word, as a declaration's type word is read.
  @words Map.new(Declarations.elementary(), &{Declarations.word(&1), &1})

  # Decision 641 (RV-34): the schemes, the one table of them, a row a scheme, `{word,
  # function, digits}`: the word a line names it by, written lowercase and read in any
  # case; its function, of a text as iodata, the digest's bytes; and its digest's form, so
  # many lowercase hexadecimal digits. In a store of `logex retain 4` every digest stands
  # after its scheme's word, `digest md5 <digest>`, `resource md5 <digest>` and `program
  # <type> md5 <digest>`, each line naming its own, so that the scheme can change one day
  # and a store written before the change still be read: the writer writes the first row's
  # (written/0), the reader reads any row's (line/2, any_case/3) and refuses a line naming
  # a scheme that is no row, naming it and the rows (unread_scheme/2), and each message
  # that gives a digest's form reads it here. Another scheme is a row here and a decision
  # of `docs/organisation.md` §7, and nothing else of the reader or the writer names one:
  # `retain_store_test.exs` compiles this module with a row added and reads a store of
  # that row's. MD5 by `:erlang.md5/1`, which needs no `crypto` application, finds a hand
  # edit that was not mended; it guards nothing against a person who mends it, and no
  # scheme without a key would (decision 604).
  def schemes, do: [{"md5", &:erlang.md5/1, 32}]

  # The scheme of the digests of a store of version 3 or 2, which name none: its row stays
  # while those versions are read.
  @unschemed "md5"

  # ---- written ------------------------------------------------------------------------

  # A resource's retained image as the store's text, written at `at`, a UTC DateTime, its
  # last line its count of lines (decision 355), naming no program (a store's text as it
  # was before decision 517), its header `logex retain 2`.
  def encode(image, at), do: encode(image, at, nil)

  # Decision 517 (c), RV-21: and the program that wrote it, `by` (written_by/1), its
  # `resource` line and a `program` line a program type, in name order, after the
  # configuration's line, so that a fresh start can tell a store written by another program
  # than the one it was given (warning/3); since decision 530 (RV-26) under the header
  # `logex retain 3`, so that a logex before it says that it does not read the store's
  # version, where one before RV-21 told a `resource` line as one before any instance's.
  def encode(%{configuration: name, globals: globals, instances: instances} = image, at, by) do
    by = by_lines(by)
    globals = for {name, entry} <- Enum.sort(globals), do: ["global #{name} ", entry(entry), "\n"]
    triggers = for {name, sample} <- Enum.sort(image.triggers), do: "trigger #{name} #{sample}\n"
    instances = for {name, lone} <- Enum.sort(instances), do: instance(name, lone)
    sealed = seal(by, [globals, triggers, instances])

    count =
      3 + length(by) + length(sealed) + length(globals) + length(triggers) +
        Enum.sum(Enum.map(instances, &length/1))

    IO.iodata_to_binary([
      header_of(by),
      "\n",
      "configuration #{name} written #{DateTime.to_iso8601(at)}\n",
      by,
      globals,
      triggers,
      instances,
      sealed,
      "end #{count} lines\n"
    ])
  end

  # Decision 604 (RV-34): a store that names its program, every store the runner writes,
  # holds the digest of its value lines, `digest md5 <digest>` just before its end line,
  # the MD5 of every line after the configuration's but the naming lines, each ended by LF,
  # in 32 lowercase hexadecimal digits, after the word of its scheme (decision 641), the
  # writer's, the first row of schemes/0, so that a hand edit that does not mend it is told
  # at the next fresh start; a store that names none, encode/2's, holds none, as before
  # (decisions 664, 665 and 671).
  defp seal([], _values), do: []
  defp seal(_by, values), do: ["digest #{word(written())} #{digest(values)}\n"]

  defp header_of([]), do: @unnamed
  defp header_of(_by), do: @header

  defp by_lines(nil), do: []

  # Decision 641 (RV-34): each digest after its scheme's word, the writer's (written/0),
  # which written_by/1 digests by.
  defp by_lines(%{resource: resource, programs: programs}) do
    scheme = word(written())

    [
      "resource #{scheme} #{resource}\n"
      | for({name, digest} <- Enum.sort(programs), do: "program #{name} #{scheme} #{digest}\n")
    ]
  end

  # Decision 517 (c), RV-21, and decision 527 (RV-26): the program a configuration runs, as
  # a store names it, `%{resource: digest, programs: %{type => digest}}`, each digest the
  # MD5 of a text in 32 lowercase hexadecimal digits. A program type's is of its text and,
  # where it holds user blocks, of each block's name and text after it, in name order, so
  # that a block edited is its holder's text changed too; and since decision 527 each text
  # is the one `Logex.Printer` prints of its parse tree, each literal by its value
  # (canonical/2), as the configuration's own lines are printed before theirs, so that a
  # comment, an empty line, CRLF, spacing or a literal respelt, `16#ff` for `255`, in a
  # name too since RV-26's review, `arr[16#2]` for `arr[2]`, `w.03` for `w.3` and
  # `int[004]` for `int[4]`, in a program's `.ld` or a block's warns of nothing, where
  # the bytes of each file were digested and `md5sum conveyor.ld` gave a type with no
  # blocks; and since decision 532 (RV-27) each word logex reads in any case lowercased,
  # `XIC` for `xic`, `DINT` for `dint` or `FUNCTION_BLOCK` heading a block's file, and a
  # literal bit number in brackets the plain bit, `w.[4]` for `w.4`, so that neither warns,
  # where a tag's name, its case among it, a member's, a label's and a user block's are the
  # text's (cased/2). One with no source
  # text, built by hand, of its rungs and tags as data. The resource's is of the
  # configuration's own lines, its tasks, globals, instances and connections, as
  # `Logex.Configuration.Text.print/1` prints them with no line of their own, so that a
  # comment or an empty line added to the file changes nothing and a task, a global, an
  # instance's type or task, a connection or their order does. The configuration's name is
  # the store's second line already (decision 285). Since RV-21's review its elements
  # are printed as one list, in the order `print/1` gives a configuration of no lines,
  # its tasks, globals, instances and connections, the same text checked once where the
  # configuration's printing checked each part and then the whole; and the runner makes
  # it at a fresh start and, for an edit's candidate, at accept in the caller, never in
  # its own process at a step (`Logex.Runner`'s state).
  # Since decision 641's review the writer's row is taken once, so that a program type's
  # digest makes the calls it made before 641, where the table was looked up at each.
  def written_by(%Logex.Configuration{programs: programs} = configuration),
    do: written_by(written(), programs, configuration)

  defp written_by(row, programs, configuration),
    do: %{
      resource: digest(row, resource_text(configuration)),
      programs:
        Map.new(programs, fn {name, program} ->
          {name, digest(row, texts(program, :canonical))}
        end)
    }

  # Decisions 530 (RV-26) and 534 (RV-27): the program a store of version 2 or 1 names, as
  # RV-21's logex wrote it, `logex retain 2` with its `resource` and `program` lines, each
  # type's digest the MD5 of its text's bytes, is laid beside the start's program digested
  # so, its configuration's lines as ever, so that a fresh start from such a store warns as
  # RV-21's logex would have, where every type's printed digest would differ from its
  # bytes' and warn of every program once; a store of version 3 names its program printed
  # (written_by/1), which `by` is.
  def compared(
        %{bytes: true} = stored,
        by,
        %Logex.Configuration{programs: programs} = configuration
      ),
      do:
        under(
          stored,
          %{
            by
            | programs:
                Map.new(programs, fn {name, program} ->
                  {name, digest(texts(program, :bytes))}
                end)
          },
          :bytes,
          configuration
        )

  def compared(stored, by, configuration), do: under(stored, by, :canonical, configuration)

  # Decision 641 (RV-34): a line of the store that names a scheme other than the writer's,
  # which decoded!/2 marks, `schemes: %{line => word}`, is laid beside the start's text
  # digested by that scheme, the same text in the same form, so that a store a logex of
  # another first row wrote warns of what differs and of nothing else; a store whose lines
  # all name the writer's scheme, every store this logex writes, carries no mark and costs
  # no digest here. A program type the start does not run is left to warning/3, which
  # tells it as not in this start.
  defp under(%{schemes: schemes}, by, form, configuration),
    do: Enum.reduce(schemes, by, &under_scheme(&1, &2, form, configuration))

  defp under(_stored, by, _form, _configuration), do: by

  defp under_scheme({:resource, word}, by, _form, configuration),
    do: %{by | resource: digest(scheme(word), resource_text(configuration))}

  defp under_scheme({{:program, name}, word}, by, form, %{programs: programs}),
    do: program_under(Map.fetch(programs, name), name, scheme(word), form, by)

  defp program_under({:ok, program}, name, row, form, by),
    do: %{by | programs: Map.put(by.programs, name, digest(row, texts(program, form)))}

  defp program_under(:error, _name, _row, _form, by), do: by

  defp resource_text(configuration),
    do: Logex.Configuration.Text.print(unlined(configuration))

  defp unlined(configuration),
    do:
      for(
        part <- [
          configuration.tasks,
          configuration.globals,
          configuration.instances,
          configuration.connections
        ],
        entry <- part,
        do: %{entry | line: nil}
      )

  # Decision 532 (RV-27): a program type's own text, `:program`, and each block's, `:block`,
  # whose first word, `function_block`, is reserved in a block's file alone.
  defp texts(%Logex.Program{source: source, blocks: blocks} = program, form),
    do: [
      own_text(source, program, {form, :program})
      | for(
          {name, %Logex.FbType{body: %Logex.Program{} = body}} <- Enum.sort(blocks),
          do: ["\n", name, "\n", own_text(body.source, body, {form, :block})]
        )
    ]

  defp own_text(source, program, {:canonical, kind}) when is_binary(source),
    do: canonical(source, {kind, program})

  defp own_text(source, _program, {:bytes, _kind}) when is_binary(source), do: source

  defp own_text(nil, program, _form),
    do: :erlang.term_to_binary({program.rungs, program.tags}, [:deterministic])

  # Decision 527 (RV-26): a program's or a block's text as `Logex.Printer` prints its parse
  # tree, one rung a line and one space between its elements, each literal by its value,
  # `255` for `16#ff` and `1.0` for `1.0e0`, and since RV-26's review each number in a
  # name, a subscript, a bit's number or an array's size (by_value/2), and since decision
  # 532 (RV-27) each word logex reads in any case lowercased and a literal bit number in
  # brackets as the plain bit, so that what the lexer skips, a comment, an empty line, a
  # line's end and its spacing, a literal's spelling and what logex reads alike are not
  # the program's; the declarations are rungs to the parser, and printed so too. A text
  # that does not lex or parse, which only a program built by hand holds, every compile's
  # text doing both, is digested as its bytes.
  defp canonical(source, read), do: lexed(Logex.Lexer.tokenize(source), source, read)

  defp lexed({:ok, tokens, _end_line}, source, read),
    do: parsed(Logex.Parser.parse(tokens), source, read)

  defp lexed(_error, source, _read), do: source

  defp parsed({:ok, {:routine, {:rungs, rungs}}}, _source, read),
    do: Logex.Printer.print({:routine, {:rungs, Enum.map(rungs, &by_value(&1, read))}})

  defp parsed(_error, source, _read), do: source

  defp by_value({:rung, elements}, read), do: {:rung, Enum.map(elements, &by_value(&1, read))}

  defp by_value({:branches, legs}, read),
    do: {:branches, Enum.map(legs, &Enum.map(&1, fn e -> by_value(e, read) end))}

  defp by_value({:int_lit, line, value, _spelling}, _read), do: {:int_lit, line, value}
  defp by_value({:real_lit, line, value, _spelling}, _read), do: {:real_lit, line, value}

  # RV-26's review: a number in a name, a subscript, a bit's number or an array's size,
  # by its value too (`Logex.Name.each_by_value/1`), so that `arr[16#2]`, `w.03` and
  # `int[004]` are `arr[2]`, `w.3` and `int[4]`, as the configuration's own lines read
  # `int[16#4]`; since decision 532 (RV-27) a literal bit number in brackets the plain
  # bit, `w.[4]` and `w.[16#4]` both `w.4`, and the name's case read as logex reads it
  # (cased/2).
  defp by_value({:name, line, name}, read),
    do: {:name, line, cased(Logex.Name.each_by_value(name), read)}

  defp by_value(element, _read), do: element

  # Decision 532 (RV-27): each word logex reads in any case lowercased, wherever it stands
  # in the tree, so that `XIC start` for `xic start`, `VAR_INPUT`, `RETAIN`, `DINT`,
  # `TON[4]` for `ton[4]` and, in a block's file, `FUNCTION_BLOCK` change nothing, as the
  # configuration's print lowercases its keywords: a word that `Logex.Declarations.
  # reserved/1` names, a mnemonic, a section, a qualifier, an elementary type's word or a
  # built-in block's type, from the one table that reserves each, whole or as the word
  # before an array's sizes; and in a block's text the word that heads its file
  # (`Logex.Declarations.kinds/0`), which a program's text may hold as a tag's name. Every
  # other name is kept as written, its case its name's: a tag's, a member's, a label's and
  # a user block's, each of which logex reads by its exact name, so that `Start` for
  # `start` is another tag and warns. Only a name holding a capital letter is looked at
  # past one search for one, a program written in lowercase paying that alone; and such a
  # name's word, the whole name or its part before the first `[` or `.`, is looked up
  # first among the tags its text declares, none of which a word logex reserves can be,
  # and kept where it is one, so that a tag in CamelCase, as Logix shops write them,
  # `Eye`, `C7` or `C[7].q`, costs a map's look-up (RV-27's review: each such name
  # looked up in the table, and an element's word read past its subscripts, cost a
  # program of CamelCase tags near a quarter over its texts printed); only a word that is
  # no tag, a keyword, a label or a user block's name, is looked up in the table.
  @capitals for c <- ?A..?Z, do: <<c>>

  defp cased(name, read), do: capital(:binary.match(name, @capitals), name, read)

  defp capital(:nomatch, name, _read), do: name
  defp capital(_found, name, read), do: worded(:binary.match(name, ["[", "."]), name, read)

  defp worded(:nomatch, name, read), do: declared(name, name, read)
  defp worded({at, _length}, name, read), do: declared(binary_part(name, 0, at), name, read)

  defp declared(word, name, {_kind, %{tags: tags}}) when is_map_key(tags, word), do: name

  defp declared(name, name, {kind, _program}),
    do: whole(Declarations.reserved(name), name, kind)

  defp declared(word, name, _read), do: sized(Declarations.reserved(word), byte_size(word), name)

  defp whole(nil, name, :block), do: heading(String.downcase(name) in Declarations.kinds(), name)
  defp whole(nil, name, :program), do: name
  defp whole(_as, name, _kind), do: String.downcase(name)

  defp sized(nil, _at, name), do: name

  defp sized(_as, at, name),
    do: String.downcase(binary_part(name, 0, at)) <> binary_part(name, at, byte_size(name) - at)

  defp heading(true, name), do: String.downcase(name)
  defp heading(false, name), do: name

  # Decision 641 (RV-34): a text's digest by a scheme's row, its function's bytes in
  # lowercase hexadecimal digits; the writer's row is the table's first, and a word names
  # a row in any case, as the store's type words are read.
  defp digest(text), do: digest(written(), text)

  defp digest({_word, function, _digits}, text),
    do: Base.encode16(function.(text), case: :lower)

  defp written, do: hd(schemes())

  # The row a line's mark names, a row's own word, lowercase (by_entered/5).
  defp scheme(word), do: List.keyfind(schemes(), word, 0)

  defp word({word, _function, _digits}), do: word

  defp instance(name, %{program: program, kinds: kinds, values: values}) do
    lines =
      Image.ordered(
        Enum.map(kinds, fn {path, kind} -> {path, {:kind, kind}} end) ++
          Enum.map(values, fn {path, entry} -> {path, {:value, entry}} end)
      )

    [
      "instance #{name} #{program}\n"
      | for({path, line} <- lines, do: [name, ?., path, ?\s, line_of(line), ?\n])
    ]
  end

  defp line_of({:kind, {:array, kind, dims}}), do: sized(kind, dims)
  defp line_of({:kind, kind}), do: kind
  defp line_of({:value, entry}), do: entry(entry)

  defp entry({{:array, type, dims}, list}),
    do: [
      sized(Declarations.word(type), dims) | Enum.map(List.flatten(list), &[?\s, value(type, &1)])
    ]

  defp entry({type, value}), do: [Declarations.word(type), ?\s, value(type, value)]

  defp sized(word, dims), do: "#{word}[#{Enum.join(dims, ",")}]"

  defp value(type, value) when type in @reals, do: Real.spelled(type, value)
  defp value(_type, value), do: Integer.to_string(value)

  # The time a store is written at, the host's wall clock in ms since the Unix epoch, to
  # the second, as the header holds it.
  def at(wall_ms),
    do: wall_ms |> DateTime.from_unix!(:millisecond) |> DateTime.truncate(:second)

  # The forces file's write rule (decision 127), shared with the store's (decision 275):
  # the text written whole to `<path>.tmp` beside the file, flushed to the disk, closed and
  # renamed over it, so that a crash at any moment leaves the old file or the new; a write
  # that fails leaves the file as it was, `{:error, reason}`, its `.tmp` deleted.
  #
  # Each write's `.tmp` is its own (M10, RV-4), a new file made under the one name,
  # exclusively: where something stands at `<path>.tmp` it is deleted and the file made
  # then, so that a write killed inside a call of the file system, by the runner past its
  # limit or with the runner as it is killed, the write linked to it
  # (`Logex.Runner.Writer`), which runs on to its end in the kernel after the kill, a
  # process killed in a file's call being down at once, and then does nothing more, never
  # reaches this write's file:
  # - a killed write's open, write, sync or close, raw, reaches its own file, which this
  #   write's delete unlinks; an open of its that ends after this one finds this file there
  #   and makes none;
  # - a killed write's rename, which the VM's file server holds in the order asked, has its
  #   file whole and synced at `<path>.tmp`, so this write's open finds it there and its
  #   delete, which goes through that server too, waits for the rename, the store then that
  #   write, whole, and the `.tmp` free.
  # So the store is the old or the new, never a mix, and a write killed in its rename
  # may still land once the disk answers. A FIFO, a link or a leftover at `<path>.tmp` is
  # removed, never written through; a directory there cannot be, and the write fails,
  # `:eisdir`. Only the rename, and a delete where something stands, go through the file
  # server, whose queue every other process's file calls share; the rest is raw.
  # (Decision 392: one name, its file new each write, where the review suggested a unique
  # name a write, which would leave each killed write's file beside the store and change
  # the name decision 325 and the documents give.)
  def written(path, text) when is_binary(path) do
    beside = path <> ".tmp"
    renamed(written_out(made(beside), text), beside, path)
  end

  # Decision 418 (RV-13): a copy of the store, `{path, beside}`, its name of its own,
  # `<store>.dropped.<n>`, written through the one `.tmp` every copy of the store is
  # written through, `<store>.dropped.tmp` (decision 392's one `.tmp`, unchanged), by the
  # same rule, and not renamed over a file that stands at its name as it looks: where
  # anything stands there, looked at raw once the `.tmp` is written, just before the
  # rename, which its number, one past the highest that stands
  # (`Logex.Runner.Writer.copy/3`), leaves only to a file made there since the directory
  # was read, the write fails, `{:error, :eexist}`, its `.tmp` deleted, the file that
  # stands untouched. The look and the rename are two calls, the rename through the VM's
  # file server, whose queue on a stalled disk it waits in: a file a host makes at the
  # copy's name between them is replaced by the copy (decision 449, as built: a rename
  # that refuses a name that stands is a hard link, which a FAT card has not); one made
  # before the look fails the copy, owed (decision 448).
  def written({path, beside}, text),
    do: unreplaced(written_out(made(beside), text), beside, path)

  defp unreplaced(:ok, beside, path),
    do: free(:file.read_link_info(path, [:raw]), beside, path)

  defp unreplaced(error, beside, _path), do: discarded(error, beside)

  defp free({:error, :enoent}, beside, path), do: renamed(:ok, beside, path)
  defp free({:ok, _info}, beside, _path), do: discarded({:error, :eexist}, beside)
  defp free(error, beside, _path), do: discarded(error, beside)

  defp made(beside), do: made_again(made_new(beside), beside)

  defp made_new(beside), do: :file.open(beside, [:write, :exclusive, :raw, :binary])

  defp made_again({:error, :eexist}, beside) do
    _ = :file.delete(beside)
    standing(made_new(beside), beside)
  end

  defp made_again(opened, _beside), do: opened

  # What stands at the `.tmp` and cannot be deleted: a directory, `:eisdir`, as an open
  # of it says, or anything else, `:eexist`.
  defp standing({:error, :eexist}, beside),
    do: {:error, kind_of(:file.read_link_info(beside, [:raw]))}

  defp standing(opened, _beside), do: opened

  defp kind_of({:ok, info}) when elem(info, 2) == :directory, do: :eisdir
  defp kind_of(_other), do: :eexist

  defp written_out({:ok, io}, text), do: synced(:file.write(io, text), io)
  defp written_out(error, _text), do: error

  defp synced(:ok, io), do: closed(:file.sync(io), io)
  defp synced(error, io), do: closed(error, io)

  defp closed(:ok, io), do: :file.close(io)

  # Decision 550: after a write or a sync that failed the close's own answer is dropped on
  # purpose, the failure it follows being the one the write gives and the runner reports;
  # a close after a good sync is the write's answer, above.
  defp closed(error, io) do
    _ = :file.close(io)
    error
  end

  defp renamed(:ok, beside, path), do: discarded(:file.rename(beside, path), beside)
  defp renamed(error, beside, _path), do: discarded(error, beside)

  defp discarded(:ok, _beside), do: :ok

  # Decision 550: the `.tmp` of a write that failed is deleted and the delete's own answer
  # dropped on purpose: the write gives the failure it follows, and a `.tmp` a failed
  # delete leaves is never read as a store and is deleted by the next write (made_again/2).
  defp discarded(error, beside) do
    _ = :file.delete(beside)
    error
  end

  # ---- read ---------------------------------------------------------------------------

  # A store's text read back, `{image, written_at}`, for the configuration `name`; one that
  # is not one, or is of another configuration, is the host's mistake, every problem a line
  # of one ArgumentError, `<path>: line <n>: …` (decisions 276 and 285). What its image
  # holds is judged by `Logex.Runtime.start/2`, which forgives a changed configuration.
  def decode!(text, named) do
    {image, written_at, _by} = decoded!(text, named)
    {image, written_at}
  end

  # Decision 517 (c), RV-21: the same, and the program the store names as its writer, as
  # written_by/1 gives one, nil for a store that names none, one written before RV-21 among
  # them, which is read as it was and warns of nothing.
  def decoded!(text, {path, name}) do
    {marked, lines} = text |> lines() |> unended() |> Enum.with_index(1) |> marked()
    {written_at, problems} = headed(lines, name)
    {body, ending, trailed, last} = ended(lines)

    acc = %{
      image: empty(name),
      by: nil,
      instance: nil,
      seen: %{},
      problems: Enum.reverse(marked ++ before_end(problems, last)),
      unprintable: Refusal.pattern(),
      ended: last != nil,
      unread_by: %{},
      sealed: match?([{@header, 1} | _rest], lines),
      digest: nil,
      naming: naming_forms(lines),
      schemed: %{},
      # Decision 641's review: the table of schemes read once a store, its rows by their
      # words, the writer's row and version 3's, so that a naming line or a digest line
      # makes the calls it made before 641, its scheme found in the line's own clause.
      rows: Map.new(schemes(), &{word(&1), &1}),
      writer: written(),
      plain: List.keyfind(schemes(), @unschemed, 0),
      values: Enum.drop(body, 2),
      sums: nil,
      unschemed: nil
    }

    values = acc.values

    acc =
      values
      |> Enum.reduce(acc, &line/2)
      |> naming(lines, ending)
      |> unsealed(ending, values)

    refused!(
      told_once(Enum.sort_by(Enum.reverse(acc.problems), &elem(&1, 0)) ++ ending ++ trailed),
      path
    )

    {acc.image, written_at, versioned(acc.by, lines, acc.schemed)}
  end

  # Decisions 538 (RV-27) and 544 (RV-29): the one place the naming lines wait. A store
  # whose end line does not read, cut short or miscounted, is told that alone (decision
  # 355), and the lines that name its program only once the count reads, each of the three
  # partial forms alike, decision 531's refusal among them since decision 544, where it was
  # told beside the count since RV-21's review: a cut before the configuration's line's
  # end takes the lines that name its program with it, and a store told cut is not also
  # told what the cut took, so one rule for the three tells the way out once (told_once/1).
  # An empty line after an end line whose count reads, told as itself, holds them back no
  # longer (RV-28's review), the count read, where it held them to the next try. A store of
  # `logex retain 1`, which has no end line, waits for nothing (ended/1).
  defp naming(acc, lines, []), do: acc |> resourced(lines) |> owed(lines)
  defp naming(acc, _lines, _ending), do: acc

  # Decision 535 (RV-27): a store of `logex retain 3` is one that names the program that
  # wrote it, as every store the runner writes since decision 530 does, so one that names
  # none, its `resource` and `program` lines a hand edit took away, is refused, located at
  # its header, the line that says it names one, the one line that makes the naming lines
  # owed (decision 537), as decision 531 refuses one that names it in part at its first
  # `program` line, where it was read as naming none; a cold start copies it first, as any
  # refused store (decision 417). A store of `logex retain 2` or `logex retain 1` that
  # names none is read as it was, one relabelled so by hand among them; and one whose
  # `resource` or `program` line does not read is told that line, and not that it names
  # none (unread_by/2).
  defp owed(%{by: nil, unread_by: unread} = acc, [{header, 1} | _rest])
       when map_size(unread) == 0 and header in @naming,
       do:
         problem(
           acc,
           1,
           unnamed(
             "`#{header}` heads a store that names the program that wrote it, and the " <>
               "store names none",
             acc.naming
           )
         )

  # Decision 539 (RV-28): one of `logex retain 3` that names its resource and no program
  # type, which no configuration gives, each declaring a program, a hand edit's that took
  # its `program` lines away, is refused too, as decisions 531 and 535 refuse the other
  # two partial forms, where it was read and a warm start from it warned that each type
  # it runs was not in the store, a cause no hand edit is; located at its `resource`
  # line, wherever it stands, the line that names the program in part, as decision 531
  # tells its refusal at the first `program` line and decision 537 tells 535's at the
  # header only where no line names any of it (decision 543), and only once the count
  # reads (naming/3), a cut after the `resource` line taking the `program` lines with it.
  # A `program` line that does not read is told as itself, and the store not told also
  # that it names no program type (unread_by/2); a second `resource` line that does not
  # read, beside one that does, is told as itself and the store told this too, since
  # mending it names no program type (RV-28's review), as decision 531's refusal is told
  # beside a second `program` line that does not read (resourced/1), each refusal held
  # back only by a line of the kind it says is missing.
  defp owed(
         %{by: %{resource: resource, programs: programs}, unread_by: unread} = acc,
         [{header, 1} | _rest] = lines
       )
       when is_binary(resource) and map_size(programs) == 0 and not is_map_key(unread, :program) and
              header in @naming,
       do:
         problem(
           acc,
           Map.fetch!(acc.seen, :resource),
           unnamed(
             "#{quoted(text_at(lines, Map.fetch!(acc.seen, :resource)))} names the resource " <>
               "of the store's writer, and the store names no program type",
             acc.naming
           )
         )

  defp owed(acc, _lines), do: acc

  # A line's own text, by its number: what a naming refusal quotes, the line as the store
  # holds it, its scheme's word among it in a store of `logex retain 4` (decision 641).
  defp text_at(lines, n), do: lines |> List.keyfind(n, 1) |> elem(0)

  # Decision 604 (RV-34): a store of `logex retain 4` holds the digest of its value lines
  # (seal/2), judged once its count reads and every other line of it does, the last thing
  # told of a store, so that a store cut short, miscounted or holding a line that does not
  # read is told that alone, as the naming lines wait for the count (naming/3): one whose
  # digest is not its lines', a value line a hand edited, added or removed, its count
  # mended or not, and the digest not mended to it, is refused at its digest line, told the
  # digest its lines give, so that an edit meant is kept by writing it there, and the way
  # out; since RV-34's second host lane's review one whose digest line does not read,
  # a digest mistyped, is told so the same, where it was told that line alone, no way out
  # and no digest, and is so still beside another problem; and one with no digest line is
  # refused at its header, told that its end may have been lost and the values after its
  # last line with it, and the way out alone, since that review offering no digest,
  # where it offered the digest its lines give and so turned a store cut short, an end line
  # written after the cut, into one read with the values the cut took at their initial
  # values, nothing reported (decisions 666 to 668 and 670). A store of version 3, 2 or 1
  # holds none and is read as before.
  defp unsealed(%{sealed: true, digest: nil, problems: []} = acc, [], values),
    do:
      problem(
        acc,
        1,
        way_out(
          "`#{@header}` heads a store that holds the digest of its value lines, and the " <>
            "store holds no `digest` line: its end was lost, the store cut short and an end " <>
            "line written after the cut, or its `digest` line was taken away, so the values " <>
            "that stood after line #{last_line(values)} may be lost and the store is not " <>
            "read; to start anyway"
        )
      )

  defp unsealed(
         %{sealed: true, digest: {:unread, n, message, row, fault}, problems: []} = acc,
         [],
         values
       ),
       do: problem(acc, n, kept(fault, message, "#{word(row)} #{lines_digest(row, values)}"))

  defp unsealed(%{digest: {:unread, n, message, _row, _fault}} = acc, _ending, _values),
    do: problem(acc, n, message)

  defp unsealed(%{sealed: true, digest: {:read, read, at}, problems: []} = acc, [], values),
    do: sealed_by(lines_digest(elem(read, 0), values), read, at, acc)

  defp unsealed(acc, _ending, _values), do: acc

  # Decision 641 (RV-34): what to write in a digest line's place, whole, the scheme's word
  # and the digest, by the scheme the line names where this logex reads it and by the
  # writer's where the line names none. Since decision 684 (RV-36) a scheme's word a hand
  # mistyped, `:typo`, is told that alone and no way to start cold, a fault a hand can
  # mend (decision 545).
  defp kept(:typo, message, whole), do: to_keep(message, whole)

  defp kept(:unread, message, whole),
    do: way_out("#{to_keep(message, whole)}, and to start anyway")

  defp to_keep(message, whole),
    do:
      "#{message}, and the store's value lines' digest is `#{whole}`: to keep them write " <>
        "`digest #{whole}` in its place"

  # The store's last line before its end line, its configuration's where it holds no other.
  defp last_line([]), do: 2
  defp last_line(values), do: values |> List.last() |> elem(1)

  defp sealed_by(same, {_row, same}, _at, acc), do: acc

  defp sealed_by(digest, {row, _given}, {text, n}, acc),
    do:
      problem(
        acc,
        n,
        way_out(
          "#{quoted(text)} is not the digest of the store's value lines, which is " <>
            "`#{word(row)} #{digest}`: a value line was edited, added or removed by hand " <>
            "and the digest not mended, so the store is not read; to keep the edit write " <>
            "`digest #{word(row)} #{digest}` in its place, and to start anyway"
        )
      )

  # The value lines as seal/2 digests them: every line after the configuration's but a
  # `resource`, a `program` and a `digest` line, as read, each ended by LF, whatever line
  # end the store holds (decision 410), by the scheme the digest line names (decision
  # 641).
  defp lines_digest(row, values),
    do: digest(row, for({text, _n} <- values, not sealing?(text), do: [text, ?\n]))

  defp sealing?("resource " <> _rest), do: true
  defp sealing?("program " <> _rest), do: true
  defp sealing?("digest " <> _rest), do: true

  # The word alone, a digest line that does not read (decision 641's build): no value
  # line, so that the digest its refusal tells is of the lines without it and reads once
  # written in its place, where the word was digested as a value line.
  defp sealing?("digest"), do: true
  defp sealing?(_text), do: false

  # Each refusal of the naming lines, decision 531's, 535's and 539's: what is missing,
  # then what a store that names its program gives, and since decision 540 (RV-28) the way
  # to start anyway, `@way_out`, as the cut-short store's ends (ending/4), the one way out
  # every refused store is told, where 531's and 535's named the fault and the shape alone;
  # since decision 544 (RV-29) 531's waits for the count as 535's and 539's do (naming/3),
  # so no store is told one of them beside its cut, where 531's was, the way out twice.
  defp unnamed(missing, naming),
    do:
      way_out(missing <> ": a store that names the program that wrote it gives " <> given(naming))

  # Decision 641 (RV-34): the naming lines a store gives, by its header's forms (form/2),
  # each sentence whole, so that its article stands before a line's form written out and
  # never before an interpolation, which `type_table_test.exs` holds lib/ to.
  defp given(:schemed),
    do:
      "`resource <scheme> <digest>` straight after its configuration's line, and then a " <>
        "`program <type> <scheme> <digest>` a type"

  defp given(_plain),
    do:
      "`resource <digest>` straight after its configuration's line, and then a `program " <>
        "<type> <digest>` a type"

  # Decision 641 (RV-34): the naming lines' and the digest line's forms, as a store of
  # `logex retain 4` holds them, `:schemed`, each digest after its scheme's word, and as
  # one of version 3 or 2, whose digests name none, holds the naming lines, each message
  # that gives a form reading it here but the naming refusals' sentence (given/1).
  defp form(:schemed, "resource"), do: "resource <scheme> <digest>"
  defp form(:schemed, "program"), do: "program <type> <scheme> <digest>"
  defp form(:schemed, "digest"), do: "digest <scheme> <digest>"
  defp form(_plain, "resource"), do: "resource <digest>"
  defp form(_plain, "program"), do: "program <type> <digest>"

  # Decision 641 (RV-34): how a store's naming lines give their digests, by its header: of
  # `logex retain 4` after the scheme's word, `:schemed`; of version 3, 2 or 1 alone,
  # `:plain`, as they were written; and under a header this logex does not read, a later
  # version's or one mistyped, `:either`, each form read and a line that is neither told
  # as before, the header's refusal the one that counts, so that a store of version 4
  # whose header a hand mistyped is not told also that its naming lines are none.
  defp naming_forms([{@header, 1} | _rest]), do: :schemed
  defp naming_forms([{header, 1} | _rest]) when header in @headers, do: :plain
  defp naming_forms([]), do: :plain
  defp naming_forms(_unread), do: :either

  # Decisions 540 (RV-28) and 545 (RV-29): a refusal that tells the way to start over a
  # store, the cut-short store's (ending/4), each of the naming lines' (unnamed/1) and since
  # decision 545 the renamed configuration's (configuration/3), where it ended "start it
  # with start: :cold to start over it" and said nothing of the copy, its text marked here
  # and the way out, `@way_out`, joined to it by `: ` in told_once/1, the one place it is
  # told. A refusal for what a hand can mend, a junk line, a digest mistyped or a
  # miscount, tells none, so that an operator mends it and keeps the count, where a cold
  # start sets it back to its initial value (decision 545).
  defp way_out(text), do: {:way_out, text}

  # The way out told once a refusal (provisional, `PLAN.md`'s RV-29): at the first line, in
  # line order, of the refusal's lines that tell it, so that a store told the renamed
  # configuration and a naming refusal, or a cut, is told it once, at line 2 or, where
  # decision 535's refusal comes first, at line 1, the lines after it ending at what they
  # say is missing or wrong, and the way out shown wherever any line that tells it is,
  # among `Logex.Refusal`'s first 50: each such line quotes only texts `Logex.Refusal`
  # bounds, at most 60 bytes each, so that with the way out it stays within the 1,000
  # bytes a refusal shows of a line (RV-29's review); since decision 544 no other store
  # has two lines that tell it.
  defp told_once(problems), do: elem(Enum.map_reduce(problems, :untold, &out_told/2), 0)

  defp out_told({n, {:way_out, text}}, :untold), do: {{n, text <> ": " <> @way_out}, :told}
  defp out_told({n, {:way_out, text}}, :told), do: {{n, text}, :told}
  defp out_told(problem, told), do: {problem, told}

  # Decision 530 (RV-26): the program a store names, as a store of version 3 names it,
  # printed; one of version 2 or 1 that names one, as RV-21's logex wrote it, marked as
  # digested by its bytes (compared/3).
  defp versioned(nil, _lines, _schemed), do: nil

  defp versioned(by, [{header, 1} | _rest], schemed) when header in @naming,
    do: otherwise_schemed(by, schemed)

  defp versioned(by, _lines, schemed), do: otherwise_schemed(Map.put(by, :bytes, true), schemed)

  # Decision 641 (RV-34): the lines that name a scheme other than the writer's, marked for
  # compared/3; a store whose lines all name the writer's is given as written_by/1 gives
  # one.
  defp otherwise_schemed(by, schemed) when map_size(schemed) == 0, do: by
  defp otherwise_schemed(by, schemed), do: Map.put(by, :schemes, schemed)

  # Decision 517 (c), RV-21, and decision 527 (RV-26): what a warm fresh start warns of,
  # nil where the store names no program, written before RV-21, or the very program the
  # start was given; otherwise one message, naming the start's store as the host spelled
  # it, the configuration's own lines where their digest differs and each program type
  # whose digest differs, is only the store's or only the start's, in name order, the
  # first ten and then a count, and since decision 527 both causes, a deploy of changed
  # files, or an edit tested or assembled online, which lives in the runner and the store,
  # that never reached the files the start was given, where it named the edit alone. It
  # changes nothing else: the image is laid over the start's configuration by name and type
  # as decision 277 has it.
  def warning(nil, _by, _path), do: nil

  def warning(stored, by, path),
    do:
      told(
        resource_differs(stored.resource == by.resource) ++
          Enum.flat_map(
            Enum.sort(Enum.uniq(Map.keys(stored.programs) ++ Map.keys(by.programs))),
            &program_differs(Map.get(stored.programs, &1), Map.get(by.programs, &1), &1)
          ),
        path
      )

  defp resource_differs(true), do: []

  defp resource_differs(false),
    do: ["the configuration's tasks, globals, instances or connections differ"]

  defp program_differs(same, same, _name), do: []
  defp program_differs(nil, _digest, name), do: ["`#{name}` is not in the store"]
  defp program_differs(_digest, nil, name), do: ["`#{name}` is not in this start"]
  defp program_differs(_stored, _digest, name), do: ["`#{name}`'s text differs"]

  # The programs that differ told ten and a count by `Logex.Array.capped/2`, left as they
  # are beside decision 629's hundred names (decision 642).
  defp told([], _path), do: nil

  defp told(differences, path),
    do:
      "#{Refusal.path(path)}: the store was written by another program than the one this " <>
        "start was given: " <>
        Enum.join(Array.capped(differences, &"and #{&1} more"), ", ") <>
        "; whether by a deploy of changed files, or an edit tested or assembled online that " <>
        "never reached the files, this start runs the program it was given, with the " <>
        "store's retained values laid over it by name and type"

  # RV-5's review: a store that begins with a byte-order mark, as an editor that saves
  # UTF-8 with one writes it, told so in plain words at its first line, and the rest of
  # the store read as if the mark were not there, so that its header and its end line are
  # each judged as they are, where the header was told as no store's and its true end
  # line as one before the store's last.
  defp marked([{<<0xEF, 0xBB, 0xBF, first::binary>>, 1} | rest]),
    do:
      {[
         {1,
          "the store begins with a byte-order mark, `\\xEF\\xBB\\xBF`, as an editor that saves " <>
            "UTF-8 with one writes it: a store is ASCII and begins `#{begun(first)}`, so save it " <>
            "without one"}
       ], [{first, 1} | rest]}

  defp marked(lines), do: {[], lines}

  # Decision 530 (RV-26): the header a store begins with where it is one this logex reads,
  # and otherwise the one it writes.
  defp begun(first) when first in @headers, do: first
  defp begun(_first), do: @header

  # RV-5's review: the header's problems at the line judged as the store's end line, or
  # after it, which only a store cut inside its first two lines has, not told, that line
  # told once as the store's last and every problem in line order, where a cut inside the
  # second line told it twice and a cut after the first told the second before it.
  defp before_end(problems, nil), do: problems
  defp before_end(problems, last), do: for({n, _} = problem <- problems, n < last, do: problem)

  # Decision 355: a store of version 2 ends with its end line, `end <count> lines`, the
  # count every line it has, the header and the end line among them; its lines before it
  # are the store's, and a last line that is no end line, or whose count is not the
  # store's, is a problem of its line, the store refused whole, so that a store cut short
  # anywhere is never read short (see the head of this module). The last line of such a
  # store is judged as its end line alone, so that a line a cut left half is told once,
  # its number given back, nil for a store judged by version 1's rule. A store of version
  # 1 has no end line and is read as it was. The end line's own problem and those of the
  # empty lines after it come apart, so that the naming lines wait for the count alone
  # (naming/3, decision 538), an empty line after an end line whose count reads told
  # beside them (RV-28's review).
  defp ended([{header, 1} | _rest] = lines) when header in @ending,
    do: trailing(Enum.reverse(lines), [], header)

  defp ended(lines), do: {lines, [], [], nil}

  # RV-5 (b3-store-image-10): an empty line after the last a store holds, which a hand
  # edit's editor may leave, told as what it is, the line before it judged as the end
  # line, where it was told as a store cut short.
  defp trailing([{"", n} | rest], empty, header) when rest != [],
    do: trailing(rest, [n | empty], header)

  defp trailing(reversed, empty, header), do: end_line(Enum.reverse(reversed), empty, header)

  defp end_line(lines, empty, header) do
    {text, n} = List.last(lines)

    {Enum.drop(lines, -1), ending(String.split(text, " "), text, n, header), after_end(empty), n}
  end

  defp after_end(empty),
    do: for(n <- empty, do: {n, "an empty line, which a store never holds: its end line is last"})

  defp ending(["end", count, "lines"], text, n, _header), do: counted(number(count), text, n)

  # Decision 417 (RV-13): the remedy says that a cold start copies the store first, under
  # the next of its numbered copies (decision 418), and then writes over it, where it
  # warned the operator to copy it aside first; since decision 530 (RV-26) naming the
  # store's own header, `logex retain 3` or `logex retain 2`.
  defp ending(_other, text, n, header),
    do: [
      {n,
       way_out(
         "#{quoted(text)} is the store's last line, and no end line: a store of " <>
           "`#{header}` ends with `end <count> lines`, its count of lines, so this one was " <>
           "cut short, and a store cut short is not read"
       )}
    ]

  defp counted({:ok, n}, _text, n), do: []

  defp counted({:ok, count}, _text, n) when is_integer(count) and count >= 0,
    do: [
      {n,
       "the store's end line counts #{count} lines, and the store has #{n}: a line was " <>
         "lost or doubled, or a hand edit added or removed one without changing the count, " <>
         "which counts every line, the end line among them, and the store is not read"}
    ]

  defp counted(_other, text, n),
    do: [
      {n,
       "#{quoted(text)} counts no lines: a store's end line is `end <count> lines`, its " <>
         "count of lines a whole number"}
    ]

  # Decision 410 (RV-13): a store's lines end with LF, CRLF or a lone CR alike, as B8 has
  # the source's and a configuration file's readers read them (`Logex.Lexer`,
  # `Logex.Configuration.Text`), so that a store a hand edit saved with CRLF line ends,
  # or a lone CR's, is read as the store it is, where since RV-5 it was refused at its
  # first line holding a carriage return; the runner writes LF. `\r\n` is one line end,
  # the longest of the three where they meet, and `\r\r\n` two, a line left empty between
  # them, as the lexer reads it.
  defp lines(text), do: String.split(text, ["\r\n", "\r", "\n"])

  # The text after the last line end, empty in a file the runner wrote, is no line.
  defp unended(lines), do: unended(List.last(lines), lines)
  defp unended("", lines), do: Enum.drop(lines, -1)
  defp unended(_last, lines), do: lines

  defp empty(name), do: %{configuration: name, globals: %{}, instances: %{}, triggers: %{}}

  defp refused!([], _path), do: :ok
  defp refused!(problems, path), do: raise(ArgumentError, Refusal.of(problems, path))

  defp quoted(text), do: Refusal.quoted(text)

  # The header, its version, and the configuration and the time, each a problem of its
  # line where it is not one.
  defp headed([], _name),
    do: {nil, [{1, "the store is empty: its first line is `#{@header}`"}]}

  defp headed([{first, 1} | rest], name),
    do: {written_at(rest), header(String.split(first, " "), first) ++ named(rest, name)}

  defp header(["logex", "retain", version], _text) when version in ["1", "2", "3", "4"],
    do: []

  # Decision 530 (RV-26): a version past 3 told plainly, as a logex before RV-26 tells a
  # store of version 3, and since decision 604 (RV-34) one past 4.
  defp header(["logex", "retain", version], _text),
    do: [
      {1,
       "the store is of version #{Refusal.shown(version)}, which this logex does not " <>
         "read: it reads `#{@header}`, `#{@named}`, `#{@unnamed}` and `logex retain 1`"}
    ]

  defp header(_other, text),
    do: [{1, "#{quoted(text)} is no store's header: a store's first line is `#{@header}`"}]

  defp named([], _name),
    do: [
      {2,
       "the store names no configuration: its second line is `configuration <name> " <>
         "written <time>`"}
    ]

  defp named([{text, 2} | _rest], name),
    do: configuration(String.split(text, " "), text, name)

  defp configuration(["configuration", name, "written", time], _text, name), do: time_lines(time)

  # Decision 545 (RV-29): a store of another configuration, as a renamed one's is, starts
  # only cold, its refusal ending with the full way out (way_out/1), the copy among it,
  # where it ended "start it with start: :cold to start over it". Both names quoted as a
  # refusal quotes any text, at most 60 bytes (`Logex.Refusal`), this configuration's own
  # among them since RV-29's review, so that the line keeps the way out within the 1,000
  # bytes `Logex.Refusal` shows of a line, where a name of some 650 bytes or more, which a
  # configuration may have, pushed it past them and the refusal told it nowhere
  # (provisional, the name cut at 60 bytes, `PLAN.md`'s RV-29, question 2).
  defp configuration(["configuration", stored, "written", time], _text, name),
    do:
      [
        {2,
         way_out(
           "the store is of configuration #{quoted(stored)}, and this configuration is " <>
             "#{quoted(name)}: a store starts only the configuration it was written for, so a " <>
             "renamed configuration starts only cold"
         )}
      ] ++ time_lines(time)

  defp configuration(_other, text, _name),
    do: [
      {2,
       "#{quoted(text)} names no configuration: a store's second line is `configuration " <>
         "<name> written <time>`"}
    ]

  defp time_lines(time), do: time_problem(DateTime.from_iso8601(time), time)

  defp time_problem({:ok, _at, 0}, _time), do: []

  defp time_problem(_other, time),
    do: [
      {2, "#{quoted(time)} is no time a store is written at, in UTC, as 2026-10-27T14:00:00Z"}
    ]

  defp written_at([{text, 2} | _rest]), do: at_of(String.split(text, " "))
  defp written_at(_none), do: nil

  defp at_of(["configuration", _name, "written", time]), do: utc(DateTime.from_iso8601(time))
  defp at_of(_other), do: nil

  defp utc({:ok, at, 0}), do: at
  defp utc(_other), do: nil

  # Each line after the header: a global, a trigger, an instance, or one of the instance's
  # lines, a kind or a value. Since RV-5 (b3-store-image-10) a comment, `//` or `#`, a tab
  # and a byte no store holds are each told as what they are, where a line holding one
  # was told as a line of no shape, or as one that comes before any instance's lines.
  defp line({<<"//", _::binary>> = text, n}, acc), do: problem(acc, n, commented(text))
  defp line({<<"#", _::binary>> = text, n}, acc), do: problem(acc, n, commented(text))

  defp line({text, _n} = at, acc),
    do: printable(Refusal.unprintable(text, acc.unprintable), at, acc)

  defp printable(:nomatch, {text, _n} = at, acc), do: spaced(String.split(text, " "), at, acc)

  defp printable({byte, 1}, {text, n}, acc),
    do: problem(acc, n, unprintable(:binary.at(text, byte), text))

  defp commented(text),
    do:
      "#{quoted(text)} is a comment, and a store holds none: the runner writes the store " <>
        "whole at every write, so no comment outlives the next"

  defp unprintable(?\t, text),
    do: "#{quoted(text)} holds a tab, and a store's words are each one space apart"

  defp unprintable(byte, text),
    do:
      "#{quoted(text)} holds the byte #{Refusal.escaped(byte)}, which no store holds: a " <>
        "store's text " <>
        "is printable ASCII, its words each one space apart"

  # A line's words each one space apart, with none before or after: any other spacing is
  # no line.
  defp spaced(words, at, acc), do: shaped("" in words, words, at, acc)

  defp shaped(true, _words, at, acc), do: line([], at, acc)
  defp shaped(false, words, at, acc), do: line(words, at, acc)

  defp line(["global", name, type | values], at, acc) when values != [],
    do: entered(typed(type, values), {:global, name}, at, acc)

  defp line(["trigger", name, sample], at, acc),
    do: entered(sample(number(sample), sample), {:trigger, name}, at, acc)

  defp line(["instance", name, program], at, acc), do: instance(name, program, at, acc)

  # Decision 517 (c), RV-21: the program that wrote the store, its resource's digest and a
  # program type's, each once, each digest 32 lowercase hexadecimal digits, as encode/3
  # writes it; a word that is no path, having no `.`, so that no instance's line is one.
  # Each is read wherever it stands, as a global's and a trigger's line are, a line's kind
  # its first word; and a type's name is any name, as an `instance` line's is, `ton` and
  # `end` naming types a configuration may hold. Since RV-21's review a store that
  # names a program type names its resource too (resourced/1), so that a store whose
  # `resource` line a hand edit took away is refused, where it was read and warned that the
  # configuration's lines differed, which nothing said.
  # Decision 641 (RV-34): in a store of `logex retain 4` each digest stands after its
  # scheme's word, a row of schemes/0 read in any case (any_case/3); in one of version 3 or
  # 2 it stands alone, MD5's, as it was written (no_digest/3). A line of the other
  # version's form is told as one that is no line of its store's (no_line/3), in a store
  # of version 4 with the form that names the scheme and what the writer writes; under a
  # header this logex does not read, either form is read (naming_forms/1).
  # Since decision 641's review a scheme's word as a row spells it, as the writer writes
  # it, is found in the clause's head, a map's key, and only another looked for again in
  # lowercase (any_case/3), so that a store the runner wrote pays for its scheme no call
  # a line, where a look-up of the table, a lowercasing and the row's word compared with
  # the writer's cost a naming line some 24 reductions, one of version 3 some 19.
  defp line(["resource", word, digest], at, %{naming: naming, rows: rows} = acc)
       when naming != :plain and is_map_key(rows, word),
       do: by_entered(digested(:erlang.map_get(word, rows), digest), :schemed, :resource, at, acc)

  defp line(["resource", word, digest], at, %{naming: naming, rows: rows} = acc)
       when naming != :plain,
       do:
         by_entered(
           swapped(any_case(word, digest, rows), digest, rows),
           :schemed,
           :resource,
           at,
           acc
         )

  defp line(["resource", digest], at, %{naming: naming, plain: plain} = acc)
       when naming != :schemed,
       do: by_entered(digested(plain, digest), :plain, :resource, at, acc)

  # Decision 604 (RV-34): the digest of a store of `logex retain 4`'s value lines, read
  # wherever it stands, once, as the naming lines are; one that does not read told as
  # itself, and the store not told also that it holds none; one in a store of another
  # version told so, which holds none.
  defp line(["digest", word, digest], at, %{sealed: true, rows: rows} = acc)
       when is_map_key(rows, word),
       do: sealed_entered(digested(:erlang.map_get(word, rows), digest), at, acc)

  defp line(["digest", word, digest], at, %{sealed: true, rows: rows} = acc),
    do: sealed_judged(mistyped(any_case(word, digest, rows), digest, acc), at)

  defp line(["digest" | _words], {text, n}, %{sealed: true, writer: writer} = acc),
    do: unread_digest(acc, n, no_line(text, "digest", :schemed), writer, :unread)

  defp line(["digest" | _words], {text, n}, acc),
    do:
      problem(
        acc,
        n,
        "#{quoted(text)} is a digest line, which a store whose first line is `#{@header}` " <>
          "holds, and this store's first line is not"
      )

  defp line(["program", name, word, digest], {_text, n} = at, %{naming: naming, rows: rows} = acc)
       when naming != :plain and is_map_key(rows, word),
       do:
         by_entered(
           digested(:erlang.map_get(word, rows), digest),
           :schemed,
           {:program, name},
           at,
           named_problem(acc, name, n, "program type")
         )

  defp line(["program", name, word, digest], {_text, n} = at, %{naming: naming, rows: rows} = acc)
       when naming != :plain,
       do:
         by_entered(
           swapped(any_case(word, digest, rows), digest, rows),
           :schemed,
           {:program, name},
           at,
           named_problem(acc, name, n, "program type")
         )

  defp line(["program", name, digest], {_text, n} = at, %{naming: naming, plain: plain} = acc)
       when naming != :schemed,
       do:
         by_entered(
           digested(plain, digest),
           :plain,
           {:program, name},
           at,
           named_problem(acc, name, n, "program type")
         )

  defp line(["resource" | _words], {text, n}, acc),
    do: problem(unread_by(acc, :resource), n, no_line(text, "resource", acc.naming))

  defp line(["program" | _words], {text, n}, acc),
    do: problem(unread_by(acc, :program), n, no_line(text, "program", acc.naming))

  # Decision 355: an end line anywhere but last, which no path is, having no `.`; and since
  # RV-5's review one in a store not judged by version 2's rule, its header not `logex
  # retain 2`, told so, where its last line was told as one before the store's last.
  defp line(["end", _count, "lines"], {text, n}, %{ended: true} = acc),
    do:
      problem(
        acc,
        n,
        "#{quoted(text)} comes before the store's last line: a store's end line is its last " <>
          "line"
      )

  # RV-26's review and decision 536 (RV-27): in a store whose first line takes no end
  # line, a header this logex does not read or `logex retain 1`, an end line is told as one
  # of either header that takes one, `logex retain 3`, which the runner writes since
  # decision 530, or `logex retain 2`, which it wrote before, one message for every such
  # header, where it named version 2 alone, so that a hand edit of a version 3 store, its
  # header mistyped or made `logex retain 1`, is not pointed at version 2's, which would
  # read its digests as RV-21's and warn that its text differs though nothing does.
  defp line(["end", _count, "lines"], {text, n}, acc),
    do:
      problem(
        acc,
        n,
        "#{quoted(text)} is an end line, which a store whose first line is `#{@header}`, " <>
          "`#{@named}` or `#{@unnamed}` ends with, and this store's first line is none of them"
      )

  defp line([path, kind], at, acc), do: under(acc.instance, path, {:kind, kind}, at, acc)

  defp line([path, type | values], at, acc) when values != [],
    do: under(acc.instance, path, {:value, type, values}, at, acc)

  defp line(_other, {text, n}, acc),
    do:
      problem(
        acc,
        n,
        "#{quoted(text)} is no line of a store: a line is `global <name> <type> <value>`, " <>
          "`trigger <name> <sample>`, `#{form(acc.naming, "resource")}`, " <>
          "`#{form(acc.naming, "program")}`, " <>
          sealing_form(acc.naming) <>
          "`instance <name> <program type>`, `<path> <kind>` or `<path> <type> <value>`"
      )

  # Decision 641's review: in a store of `logex retain 4` a line of no shape is told the
  # digest line's form too, which it may be, its words not one space apart, where since
  # decision 604 the list named the naming lines alone; a store of another version holds
  # no digest line.
  defp sealing_form(:schemed), do: "`#{form(:schemed, "digest")}`, "
  defp sealing_form(_plain), do: ""

  # A `resource`, a `program` or a `digest` line that is not its form, the form its store's
  # version gives (form/2): and since decision 641 (RV-34), in a store of `logex retain 4`,
  # told that each digest names its scheme, with the line as the writer writes it, so that
  # a line of version 3's form, `resource <digest>`, a hand's or a script's, is told what
  # to add.
  defp no_line(text, kind, :schemed),
    do:
      "#{quoted(text)} is no #{kind}'s line of a store of `#{@header}`, which names each " <>
        "digest's scheme: it is `#{form(:schemed, kind)}`, as " <>
        "`#{written_form(kind, written())}`"

  defp no_line(text, kind, plain),
    do: "#{quoted(text)} is no #{kind}'s line: it is `#{form(plain, kind)}`"

  defp written_form("program", row), do: "program <type> #{digest_form(row)}"
  defp written_form(kind, row), do: "#{kind} #{digest_form(row)}"

  defp digest_form({word, _function, digits}),
    do: "#{word} <#{digits} lowercase hexadecimal digits>"

  # Decision 641 (RV-34): a line whose scheme is no row of schemes/0, a later logex's or a
  # word mistyped, told the scheme it names and those this logex reads, and the way out,
  # since no hand gives the digest of a scheme logex does not hold.
  defp unread_scheme(text, word),
    do:
      "#{quoted(text)} names the scheme #{quoted(word)}, which this logex does not read: " <>
        "it reads #{listed(Enum.map(schemes(), &"`#{word(&1)}`"))}"

  # Decision 641's review: the schemes named as the header's refusal names the versions,
  # each but the last after a comma and the last after `and`, where a second row would
  # have been joined by commas alone.
  defp listed([one]), do: one
  defp listed(words), do: Enum.join(Enum.drop(words, -1), ", ") <> " and " <> List.last(words)

  defp problem(acc, n, message), do: %{acc | problems: [{n, message} | acc.problems]}

  # RV-21's review: a store that names its writer's program types names its resource
  # too, a problem of the first `program` line where it does not, as the reader read it.
  # The line is the three words the reader took it as, each one space apart. Since
  # decision 544 (RV-29) it is told only once the count reads, as 535's and 539's are
  # (naming/3), where it was told beside an end line that does not read since RV-21's
  # review, the cut-short message beside it so that the way out was told twice: a cut
  # keeps the `resource` line, which comes before every `program` line the runner writes,
  # so only a hand edit makes this store, and one rule for the three partial forms tells
  # a store miscounted or cut short its end line alone, and this refusal at the next try,
  # once the count reads. A `resource` line that does not read holds it back, the line it
  # says is missing perhaps that one mistyped; a second `program` line that does not read,
  # beside one that does, does not (RV-28's review).
  defp resourced(%{by: %{resource: nil}, unread_by: %{resource: true}} = acc, _lines), do: acc

  defp resourced(%{by: %{resource: nil}} = acc, lines) do
    n = Enum.min(for({{:program, _name}, n} <- acc.seen, do: n))

    problem(
      acc,
      n,
      unnamed(
        "#{quoted(text_at(lines, n))} names a program type " <>
          "of the store's writer, and the store names no resource",
        acc.naming
      )
    )
  end

  defp resourced(acc, _lines), do: acc

  defp instance(name, program, {_text, n} = at, acc) do
    acc =
      %{acc | instance: name}
      |> named_problem(name, n, "instance")
      |> named_problem(program, n, "program type")

    once(acc, {:instance, name}, at, fn acc ->
      lone = %{program: program, kinds: %{}, values: %{}}
      %{acc | image: %{acc.image | instances: Map.put(acc.image.instances, name, lone)}}
    end)
  end

  defp named_problem(acc, name, n, what),
    do: name_problem(Declarations.name?(name), name, n, what, acc)

  defp name_problem(true, _name, _n, _what, acc), do: acc

  defp name_problem(false, name, n, what, acc),
    do: problem(acc, n, "#{quoted(name)} names no #{what}")

  defp under(nil, _path, _line, {text, n}, acc),
    do:
      problem(
        acc,
        n,
        "#{quoted(text)} comes before any `instance` line: an instance's lines follow its own"
      )

  defp under(name, path, line, at, acc),
    do: inside(String.split(path, name <> ".", parts: 2), name, line, at, acc)

  defp inside(["", inner], name, line, at, acc) when inner != "",
    do: put(read_line(line), name, inner, at, acc)

  defp inside(_other, name, _line, {text, n}, acc),
    do:
      problem(
        acc,
        n,
        "#{quoted(text)} is not under the instance #{quoted(name)} whose lines it follows"
      )

  defp read_line({:kind, kind}), do: kind(sized_word(kind), kind)
  defp read_line({:value, type, values}), do: typed(type, values)

  # A kind: a built-in's or a block's name, or an array of its instances, `ton[4]`.
  defp kind(nil, kind), do: kind_named(Declarations.name?(kind), kind, kind)

  defp kind({name, sizes}, kind),
    do: kind_named(Declarations.name?(name), {:array, name, sizes}, kind)

  defp kind(:error, kind), do: {:error, no_kind(kind)}

  defp kind_named(true, kind, _text), do: {:ok, {:kind, kind}}
  defp kind_named(false, _kind, text), do: {:error, no_kind(text)}

  defp no_kind(kind),
    do:
      "#{quoted(kind)} is no kind of instance: a built-in's or a block's name, or an array of " <>
        "its instances, as `ton[4]`"

  # A word with sizes, `int[8]` or `ton[2,3]`, as a store's text spells one: a word, one
  # `[`, the sizes split by `,` and the `]` that ends the word, `{word, sizes}`, each size a
  # whole number above 0 that `number/1` reads, an array's 1 to 3 of them and 65,536
  # elements at most (decision 151); nil where the word holds no `[`; and `:error` where its
  # brackets or its sizes are no array's, `real[]]`, `int[2#]`, `int[3a]` or `int[0]`, which
  # only a hand edit writes (decision 284), so that every such line is refused in its own
  # words and none reaches a reader that takes the lexer's word for the text.
  defp sized_word(word), do: sized_parts(:binary.split(word, "["))

  defp sized_parts([_word]), do: nil
  defp sized_parts([base, rest]), do: bracket_closed(:binary.split(rest, "]"), base)

  defp bracket_closed([inner, ""], base),
    do: bounded(sizes(:binary.split(inner, ",", [:global])), base)

  defp bracket_closed(_other, _base), do: :error

  defp bounded(:error, _base), do: :error

  defp bounded(sizes, base),
    do:
      bounded_at(
        length(sizes) <= Array.max_dimensions() and Array.size(sizes) <= Array.max_elements(),
        sizes,
        base
      )

  defp bounded_at(true, sizes, base), do: {base, sizes}
  defp bounded_at(false, _sizes, _base), do: :error

  defp sizes(texts), do: Enum.reduce_while(texts, [], &size/2) |> sized_list()

  defp size(text, acc), do: size_of(number(text), acc)

  defp size_of({:ok, n}, acc) when is_integer(n) and n > 0, do: {:cont, [n | acc]}
  defp size_of(_other, _acc), do: {:halt, :error}

  defp sized_list(:error), do: :error
  defp sized_list(sizes), do: Enum.reverse(sizes)

  # A type word, an elementary type's or an array's, `int[8]`, and its values, one each
  # element, each a number the lexer reads as one literal.
  defp typed(word, values), do: values_of(type(word), values, word)

  defp type(word), do: type_of(Map.fetch(@words, String.downcase(word)), word)

  defp type_of({:ok, type}, _word), do: {:ok, type}
  defp type_of(:error, word), do: array_type(sized_word(word))

  defp array_type({base, dims}), do: element_type(Map.fetch(@words, String.downcase(base)), dims)
  defp array_type(_none), do: :error

  defp element_type({:ok, type}, dims), do: {:ok, {:array, type, dims}}
  defp element_type(:error, _dims), do: :error

  defp values_of(:error, _values, word),
    do:
      {:error,
       "#{quoted(word)} is no type of a retained value: an elementary type's word, or an array " <>
         "of one, as `int[8]`"}

  defp values_of({:ok, {:array, type, dims} = whole}, values, word),
    do: counted(length(values) == Array.size(dims), whole, numbers(values, type), word)

  defp values_of({:ok, type}, [value], _word), do: one(number(value), type, value)

  defp values_of({:ok, _type}, values, word),
    do: {:error, "#{quoted(word)} holds one value, and the line gives #{length(values)}"}

  defp counted(true, {:array, _type, dims} = whole, {:ok, values}, _word),
    do: {:ok, {:value, {whole, Array.to_list(Array.from_flat(values, dims), dims)}}}

  defp counted(true, _whole, {:error, text}, _word), do: {:error, no_number(text)}

  defp counted(false, {:array, _type, dims}, _values, word),
    do:
      {:error,
       "#{quoted(word)} holds #{Array.size(dims)} values, one an element, in the elements' " <>
         "order"}

  defp numbers(values, type),
    do: Enum.reduce_while(values, {:ok, []}, &each_number(&1, &2, type)) |> reversed()

  defp each_number(text, {:ok, acc}, type), do: next_number(number(text), text, acc, type)

  defp next_number({:ok, n}, _text, acc, type), do: {:cont, {:ok, [held(type, n) | acc]}}
  defp next_number(:error, text, _acc, _type), do: {:halt, {:error, text}}

  defp reversed({:ok, values}), do: {:ok, Enum.reverse(values)}
  defp reversed(error), do: error

  defp sample({:ok, n}, _text), do: {:ok, n}
  defp sample(:error, text), do: {:error, no_number(text)}

  defp one({:ok, n}, type, _text), do: {:ok, {:value, {type, held(type, n)}}}
  defp one(:error, _type, text), do: {:error, no_number(text)}

  defp no_number(text), do: "#{quoted(text)} is no number"

  # A real's text read as its type's nearest value, as a forces file's is (decision 156),
  # so that the shortest text of a single reads back to the single; one past its range
  # kept as read, which the start drops as a misfit.
  defp held(type, n) when type in @reals and is_float(n),
    do: held_real(Real.in_range?(type, n), type, n)

  defp held(_type, n), do: n

  defp held_real(true, type, n), do: Real.nearest(type, n)
  defp held_real(false, _type, n), do: n

  # A global's or a trigger's entry, once, its name a name.
  defp entered({:error, message}, _key, {_text, n}, acc), do: problem(acc, n, message)

  defp entered({:ok, entry}, {kind, name} = key, {_text, n} = at, acc) do
    acc = named_problem(acc, name, n, "global")
    once(acc, key, at, &put_entry(kind, name, entry, &1))
  end

  # Decision 517 (c), RV-21: a digest, as encode/3 writes one, and since decision 641
  # (RV-34) by its scheme's row, so many lowercase hexadecimal digits, `{:ok, row,
  # digest}`; one that is not its row's form `{:error, row, digest}`, told the form its row
  # gives (no_digest/3), with the row, by which a digest line mistyped is told the digest
  # its lines give (unsealed/3).
  defp digested({_word, _function, digits} = row, digest) when byte_size(digest) == digits,
    do: hex(Base.decode16(digest, case: :lower), row, digest)

  defp digested(row, digest), do: {:error, row, digest}

  defp hex({:ok, _bytes}, row, digest), do: {:ok, row, digest}
  defp hex(:error, row, digest), do: {:error, row, digest}

  # Decision 641 (RV-34): a scheme's word in any case, where it is not a row's word as the
  # row spells it (line/2's clauses); one that names no row, `{:unknown, word}`.
  defp any_case(word, digest, rows),
    do: any_row(Map.fetch(rows, String.downcase(word)), word, digest)

  defp any_row({:ok, row}, _word, digest), do: digested(row, digest)
  defp any_row(:error, word, _digest), do: {:unknown, word}

  defp written_for({:ok, row, digest}),
    do: ": write `#{word(row)} #{digest}` in place of its last two words"

  defp written_for({:error, _row, _digest}), do: ""

  # A digest not its row's form: in a store of `logex retain 4` named by its scheme
  # (decision 641), and in one of version 3 or 2, whose digests name none, MD5's, told as it
  # was.
  defp no_digest(:schemed, {word, _function, digits}, digest),
    do: "#{quoted(digest)} is no `#{word}` digest: one is #{digits} lowercase hexadecimal digits"

  defp no_digest(:plain, {_word, _function, digits}, digest),
    do: "#{quoted(digest)} is no digest: a store's is #{digits} lowercase hexadecimal digits"

  defp sealed_entered({:error, row, digest}, {_text, n}, acc),
    do: unread_digest(acc, n, no_digest(:schemed, row, digest), row, :unread)

  # Decision 641 (RV-34): a digest line whose scheme this logex does not read, told so at
  # once, with the way out and no digest offered, since its lines cannot be judged by a
  # scheme logex does not hold; a store so told has a problem, and so is not told also
  # that it holds no digest line, nor what its lines' digest is (unsealed/3).
  defp sealed_entered({:unknown, word}, {text, n}, acc),
    do: %{problem(acc, n, way_out(unread_scheme(text, word))) | unschemed: acc.unschemed || n}

  # Decision 684 (RV-36): a scheme's word a hand mistyped (mistyped/3), told as a line not
  # in its form, and, where nothing else is wrong, what to write (unsealed/3).
  defp sealed_entered({:typo, row}, {text, n}, acc),
    do: unread_digest(acc, n, no_line(text, "digest", :schemed), row, :typo)

  # Decision 685 (RV-36): a `digest` line that reads after one that does not is told at
  # once, as naming what the first names, so that the first is told alone and the operator
  # removes one line and mends the other in one repair, where it was kept from the first's
  # place and not told, so that the line the refusal gave, written in, left two.
  defp sealed_entered(
         {:ok, _row, _digest},
         {text, n},
         %{digest: {:unread, first, _, _, _}} = acc
       ),
       do: problem(acc, n, named_already(text, first))

  # Decision 701 (RV-37): a `digest` line that reads after one of a scheme this logex does
  # not read is told too, where the first alone was told, with the way out as the one thing
  # to do: where its digest is the value lines', the first is told to be removed.
  defp sealed_entered({:ok, row, digest}, {text, n}, %{unschemed: first} = acc)
       when first != nil,
       do: judged_second(summed(acc), {row, digest}, {text, n}, first)

  defp sealed_entered({:ok, row, digest}, at, acc),
    do: once(acc, :digest, at, &%{&1 | digest: {:read, {row, digest}, at}})

  # The value lines' digest made once a read, as at a mistyped scheme's word (summed/1).
  defp judged_second(%{sums: sums} = acc, {row, digest}, {text, n}, first),
    do: problem(acc, n, second(text, first, Map.get(sums, digest) == row))

  defp second(text, first, matches),
    do:
      "#{quoted(text)} is a second `digest` line, and a store holds one: line #{first} " <>
        "names a scheme this logex does not read" <> kept_by(matches, first)

  defp kept_by(true, first),
    do:
      ", while this line is the digest of the store's value lines: to keep them remove " <>
        "each `digest` line of a scheme this logex does not read, line #{first} the first, " <>
        "and make the end line count what is left"

  defp kept_by(false, _first), do: ""

  # Decision 684 (RV-36): where logex can tell that a `digest` line whose word it does not
  # read is this store's own, the line is a hand's typo and no later logex's: its words
  # swapped, the second a scheme's, `digest <digest> md5`, or its digest the value lines'
  # by a scheme logex reads, `digest mb5 <digest>`. Any other is a scheme logex does not
  # read, as before.
  defp mistyped({:unknown, _word} = unknown, digest, %{rows: rows} = acc),
    do: own_swapped(swapped(unknown, digest, rows), digest, acc)

  defp mistyped(read, _digest, acc), do: {read, acc}

  defp own_swapped({:swapped, row, _digest}, _given, acc), do: {{:typo, row}, acc}
  defp own_swapped(unknown, digest, acc), do: own(summed(acc), digest, unknown)

  # The value lines' digest by each scheme, made once a read, at the first line that asks:
  # made at each, a store of many `digest` lines cost by the square of its size.
  defp summed(%{sums: nil, rows: rows, values: values} = acc),
    do: %{acc | sums: Map.new(Map.values(rows), &{lines_digest(&1, values), &1})}

  defp summed(acc), do: acc

  defp own(%{sums: sums} = acc, digest, unknown),
    do: own_row(Map.fetch(sums, digest), unknown, acc)

  defp own_row({:ok, row}, _unknown, acc), do: {{:typo, row}, acc}
  defp own_row(:error, unknown, acc), do: {unknown, acc}

  defp sealed_judged({read, acc}, at), do: sealed_entered(read, at, acc)

  # Decision 684 (RV-36): the two words of a digest written the wrong way round, the second
  # a scheme this logex reads: `{:swapped, row, digest}`, the digest the first word. A
  # naming line's digest is of a program's text, which the store's reader does not have, so
  # only its swapped words tell it as the store's own (PLAN.md's RV-36, question 5).
  defp swapped({:unknown, first} = unknown, second, rows),
    do: swapped_to(Map.fetch(rows, String.downcase(second)), first, unknown)

  defp swapped(read, _second, _rows), do: read

  defp swapped_to({:ok, row}, first, _unknown), do: {:swapped, row, first}
  defp swapped_to(:error, _first, unknown), do: unknown

  # Decision 604 (RV-34), since RV-34's second host lane's review: the first digest
  # line that does not read, kept to be told once the store's other lines are judged
  # (unsealed/3), with the digest its lines give, and the way out where its fault is no
  # typo (kept/3), where nothing else is wrong; one after another digest line told as
  # itself at once.
  defp unread_digest(%{digest: nil} = acc, n, message, row, fault),
    do: %{acc | digest: {:unread, n, message, row, fault}}

  defp unread_digest(acc, n, message, _row, _fault), do: problem(acc, n, message)

  defp by_entered({:error, row, digest}, form, key, {_text, n}, acc),
    do: problem(unread_by(acc, by_kind(key)), n, no_digest(form, row, digest))

  # Decision 641 (RV-34): a naming line whose scheme this logex does not read, told so
  # and the way out, as the naming refusals tell it (decision 540), and the store not told
  # also that it names no resource or no program type, which the line may name.
  defp by_entered({:unknown, word}, _form, key, {text, n}, acc),
    do: problem(unread_by(acc, by_kind(key)), n, way_out(unread_scheme(text, word)))

  # Decision 684 (RV-36): a naming line's words swapped (swapped/3), told as a line not in
  # its form, with what to write where its first word is a digest, and no way to start
  # cold; the store not told also that it names no resource or no program type.
  defp by_entered({:swapped, row, digest}, _form, key, {text, n}, acc),
    do:
      problem(
        unread_by(acc, by_kind(key)),
        n,
        no_line(text, Atom.to_string(by_kind(key)), :schemed) <>
          written_for(digested(row, digest))
      )

  # Decision 641 (RV-34): a line of the writer's scheme, every line of a store the runner
  # wrote, entered as before 641; one of another row's marked by that row's word, for
  # compared/3.
  defp by_entered({:ok, row, digest}, _form, key, at, %{writer: row} = acc),
    do: once(acc, key, at, &%{&1 | by: put_by(key, digest, by_of(&1.by))})

  defp by_entered({:ok, {word, _function, _digits}, digest}, _form, key, at, acc),
    do:
      once(
        acc,
        key,
        at,
        &%{&1 | by: put_by(key, digest, by_of(&1.by)), schemed: Map.put(&1.schemed, key, word)}
      )

  # RV-27's review: a `resource` or `program` line that does not read, its digest none or
  # its words not the line's, told as itself, and the store not told also that it names
  # no resource (resourced/1) or none (naming/3), which it may name once that line is
  # mended: decision 535 refuses a store with neither line, and decision 531 one that names
  # a type and no resource, where such a line is one.
  defp unread_by(acc, kind), do: %{acc | unread_by: Map.put(acc.unread_by, kind, true)}

  defp by_kind({:program, _name}), do: :program
  defp by_kind(:resource), do: :resource

  defp by_of(nil), do: %{resource: nil, programs: %{}}
  defp by_of(by), do: by

  defp put_by(:resource, digest, by), do: %{by | resource: digest}

  defp put_by({:program, name}, digest, by),
    do: %{by | programs: Map.put(by.programs, name, digest)}

  defp put_entry(:global, name, {:value, entry}, acc),
    do: %{acc | image: %{acc.image | globals: Map.put(acc.image.globals, name, entry)}}

  defp put_entry(:trigger, name, sample, acc),
    do: %{acc | image: %{acc.image | triggers: Map.put(acc.image.triggers, name, sample)}}

  defp put({:error, message}, _name, _inner, {_text, n}, acc), do: problem(acc, n, message)

  defp put({:ok, line}, name, inner, at, acc),
    do:
      once(acc, {name, inner}, at, fn acc ->
        lone = put_lone(line, inner, Map.fetch!(acc.image.instances, name))
        %{acc | image: %{acc.image | instances: Map.put(acc.image.instances, name, lone)}}
      end)

  defp put_lone({:kind, kind}, inner, lone), do: %{lone | kinds: Map.put(lone.kinds, inner, kind)}

  defp put_lone({:value, entry}, inner, lone),
    do: %{lone | values: Map.put(lone.values, inner, entry)}

  # What a line names, once: a second line naming it is a problem of its own, the first
  # line kept.
  defp once(acc, key, {text, n}, put),
    do: once_at(Map.fetch(acc.seen, key), key, {text, n}, acc, put)

  defp once_at({:ok, first}, _key, {text, n}, acc, _put),
    do: problem(acc, n, named_already(text, first))

  defp once_at(:error, key, {_text, n}, acc, put),
    do: put.(%{acc | seen: Map.put(acc.seen, key, n)})

  defp named_already(text, first), do: "#{quoted(text)} names what line #{first} names already"

  # A number's text, any number the lexer reads as one literal, decision 149's forms
  # among them, `37.50`, `3.75e1`, `16#ff` or `1_000`, and nothing else, so that a comment
  # or a tab the lexer would pass over, `1//c` or `1\t`, is none: the forces file's rule
  # (decisions 218 and 226), shared with the store's.
  def number(text), do: valued(number_text?(text), Logex.Lexer.tokenize(text))

  defp number_text?(<<c, rest::binary>>)
       when c in ?0..?9 or c in ?a..?z or c in ?A..?Z or c in [?-, ?#, ?_, ?.],
       do: number_text?(rest)

  defp number_text?(<<>>), do: true
  defp number_text?(_other), do: false

  defp valued(false, _tokens), do: :error

  defp valued(true, {:ok, [{kind, _at, number}], _end_line}) when kind in [:int_lit, :real_lit],
    do: {:ok, number}

  # Since decision 228 a subnormal double, `1.0e-310`, lexes as itself; and since decision
  # 231 one no float holds, `1.0e-400`, lexes as 0.0 with its spelling.
  defp valued(true, {:ok, [{kind, _at, number, _spelling}], _end_line})
       when kind in [:int_lit, :real_lit],
       do: {:ok, number}

  defp valued(true, _other), do: :error
end
