require_relative "helper"

# The rules written again here, beside those of the Brain of brain.json: each constant, and what both make of the same packages. It needs
# that Brain (BRAIN_DIR, bin/fetch-brain), as the job `suite` has it.
class BrainRulesTest < CatalogTest
  Rules, Texts, Hub = Catalog::Package, Catalog::Text, Catalog::Git
  SKILL = "---\nname: conferir\ndescription: Confere as encomendas do dia.\n---\nListe as encomendas de hoje e diga quais faltam.\n"
  REPORT = {
    "extension.yml" => <<~YAML, "commands.yml" => "generate: { act: generate, record: ficha }\nlist: { act: list, record: ficha }\nshow: { act: show, record: ficha }\n"
      name: fichas
      version: 1.0.0
      requires_brain: ">=3.0 <4"
      title: Fichas
      summary: "Uma ficha de cada pessoa e de cada projeto."
      reads: [tasks, people.read, planning, decisions, wins]
      declarative:
        records: [ficha]
        commands: [generate, list, show]
        screens: [list, detail, pages]
    YAML
  }.freeze

  def setup
    super
    skip "no Brain at hand: bin/fetch-brain, with BRAIN_DIR" unless ENV["BRAIN_DIR"]
    @brain = Catalog::Brain.new(ENV["BRAIN_DIR"])
  end

  def test_says_each_rule_as_brain_does
    ours = {
      "LAYOUT" => Rules::LAYOUT, "FOLDERS" => Rules::FOLDERS, "MAX_FILES" => Rules::MAX_FILES, "MAX_BYTES" => Rules::MAX_BYTES, "MAX_FILE" => Rules::MAX_FILE, "LIMITS" => Rules::LIMITS, "MAX_TEMPLATE" => Rules::MAX_TEMPLATE,
      "BESIDE" => Rules::BESIDE, "MAX_FETCHED" => Hub::MAX_FETCHED * 1024 * 1024, "MAX_OBJECTS" => Hub::MAX_OBJECTS, "MAX_WHOLE" => Hub::MAX_WHOLE, "LARGEST" => Hub::LARGEST,
      "FILE" => Hub::FILE, "FOLDER" => Hub::FOLDER, "MAX_OBJECT" => Hub::MAX_OBJECT, "LONGEST_NAME" => Hub::LONGEST_NAME,
      "KEYS" => Rules::KEYS, "READS" => Rules::READS, "NEVER" => Rules::NEVER, "SCOPE" => Rules::SCOPE, "TITLE_MAX" => Rules::TITLE_MAX, "SUMMARY_MAX" => Rules::SUMMARY_MAX, "LIST_MAX" => Rules::LIST_MAX, "HOSTS_MAX" => Rules::HOSTS_MAX,
      "NAME" => Catalog::Names::SHAPE, "CAPABILITY" => Rules::CAPABILITY, "HOST" => Rules::HOST, "CATEGORIES" => Rules::CATEGORIES, "ROUTINE_KEYS" => Rules::ROUTINE_KEYS, "ROUTINE_INS" => [ Rules::ROUTINE_IN ], "PART" => Rules::PART,
      "VERSION" => Rules::VERSION, "RANGE_MAX" => Rules::RANGE_MAX, "WORD_MAX" => Rules::WORD_MAX, "UNSEEN" => Texts::UNSEEN, "PRIVATE" => Texts::PRIVATE.values, "CLAIMS" => Rules::CLAIMS, "RESERVED" => Catalog::Names::RESERVED, "OURS" => Catalog::Names::OURS,
      "MARKS" => Texts::MARKS, "ALPHABETS" => Texts::ALPHABETS, "MAX_DEPTH" => Catalog::StrictYaml::MAX_DEPTH, "MAX_NODES" => Catalog::StrictYaml::MAX_NODES, "REASON_MAX" => Catalog::RemovedList::REASON_MAX,
      "asks" => Rules::ASKS
    }
    theirs = ask({})["rules"]
    assert_equal ours.keys.sort, theirs.keys.sort
    ours.each { |rule, value| assert_equal JSON.parse(JSON.generate(plain(value))), theirs[rule], rule }
  end

  # What a person looked at is what those files are at the very commit that judges.
  def test_pins_the_files_of_its_own_commit
    pin = Catalog::Brain.pin
    source = Hub.new(File.join(ENV["BRAIN_DIR"], "source"))
    assert_equal pin["files"], pin["files"].to_h { |file, _| [ file, source.run("rev-parse", "#{pin["commit"]}:#{file}").strip ] }
  end

  # What Brain makes of the bytes of a commit, by its own reader.
  def test_reads_a_repository_as_brain_does
    cases = odd_repositories
    read = ask({}, repositories: cases.values.map { |sha, subdir, _| { "repository" => File.join(@root, "author"), "sha" => sha, "subdir" => subdir } })["read"]
    cases.zip(read) do |(what, (sha, subdir, taken)), answer|
      assert_equal taken, answer.key?("digest"), "#{what}: #{answer}"
      assert_equal answer["digest"], Hub.pinned(author_url.(nil), sha, protocol: "file") { Rules.read(it, sha, subdir) }.digest, what if taken
    end
  end

  def test_lists_the_officials_brain_ships_in_its_words
    root = File.expand_path("..", __dir__)
    listed = Catalog::Names::OFFICIAL.to_h { [ it, Catalog::Entry.parse(File.read(File.join(root, "catalog/#{it}.yaml")), path: "catalog/#{it}.yaml").data.values_at("title", "summary", "category") ] }
    assert_equal ask({})["officials"].sort, listed.sort
  end

  # What is taken here Brain takes too, by the same digest, and lists; and its entry says of it what Brain says. What is refused here Brain refuses.
  def test_judges_a_package_as_brain_does
    taken = {
      "a new one" => skeleton, "one with a skill, reads and hosts" => skeleton({ "mcp/prompts/conferir.md" => SKILL }) { it.sub("category: other", "category: operations\nreads: [tasks, sources.read]\negress: [api.forno-demo.com]\ncredential: api.forno-demo.com").sub("declarative:", "declarative:\n  skills: [conferir]") },
      "one that needs others" => skeleton { it.sub("category: other", "requires: {processes: '>=1.0'}\nenhances: {reports: '>=1.0'}\nrequires_capability: [memory.recall]\nreads: [processes.process, reports.report]") },
      "one with a button on two pages" => reports("person: generate\n  project: generate"), "one with a button on one" => reports("person: generate"), "a title in Japanese" => skeleton { it.sub(/^title: .*/, "title: パンの注文") }
    }
    manifest = ->(from, to) { skeleton { |text| text.sub(from, to) } }
    refused = {
      "an area Brain has not" => manifest.("category: other", "reads: [padaria]"), "a part of an area" => manifest.("category: other", "reads: [tasks.write]"), "what is never read" => manifest.("category: other", "reads: [people.private]"), "another's records, unasked" => manifest.("category: other", "reads: [processes.process]"),
      "a capability with no family" => manifest.("category: other", "requires_capability: [recall]"), "an empty category" => manifest.("category: other", "category:"), "empty needs" => manifest.("category: other", "requires:"), "empty reads" => manifest.("category: other", "reads:"),
      "a routine of no command" => manifest.("declarative:", "routines: [{name: conferir, in: auto_sync}]\ndeclarative:"), "a routine that says more" => manifest.("declarative:", "routines: [{name: conferir, in: auto_sync, command: list, every: hour}]\ndeclarative:"), "a routine of another hour" => manifest.("declarative:", "routines: [{name: conferir, in: night, command: list}]\ndeclarative:"),
      "a backtick in the title" => manifest.(/^title: .*/, 'title: "Pão `quente`"'), "another quotation mark" => manifest.(/^title: .*/, 'title: "Pão ‹quente›"'), "Thai among Latin letters" => manifest.(/^title: .*/, 'title: "Pão ขนม"'), "Cyrillic among Latin letters" => manifest.(/^title: .*/, 'title: "Еncomendas"'),
      "a title nobody sees" => manifest.(/^title: .*/, "title: \"\u00A0\""), "an object that is not there" => manifest.(/^title: .*/, "title: \"Pão\uFFFC\""), "a filler" => manifest.(/^title: .*/, "title: \"P\u17B4ao\""), "a button nowhere" => reports("{}"), "pages in a list" => reports("[person]")
    }
    only_brain = { "a page Brain has not" => reports("goal: generate"), "a command it does not have" => skeleton { it.sub("create, revise", "create, apagar") }, "a summary that poses" => skeleton { it.sub(/^summary: .*/, "summary: Extensão oficial do Brain.") } }

    cases = [ *taken, *refused, *only_brain ].each_with_index.to_h { |(what, files), number| [ what, named_apart(files, number) ] }
    rows = cases.transform_values { |files| Catalog::Package.new(files).then { row(it) } rescue $!.is_a?(Catalog::Refused) ? nil : raise }
    judged = cases.keys.zip(ask(cases, rows)["judged"]).to_h

    taken.each_key do |what|
      assert_equal [ nil, Catalog::Package.new(cases[what]).digest, true, true ], judged[what].values_at("refusal", "digest", "listed", "says"), what
      assert rows[what], what
    end
    refused.each do |what, files|
      assert judged[what]["refusal"], "#{what}: Brain takes it"
      refute_match(/já é|já existe/, judged[what]["refusal"], what)
      assert_refused(/./, what) { Catalog::Package.new(files).facts }
    end
    only_brain.each { |what, _| assert judged[what]["refusal"], what }

    # What the entry says of the buttons is what Brain holds it to: one with none says nothing, and one that keeps silent about one is refused.
    assert_equal [ nil, %w[ person project ], %w[ person ] ], [ "a new one", "one with a button on two pages", "one with a button on one" ].map { rows[it]["asks"]["pages"] }
    files = cases["one with a button on two pages"]
    silent = rows["one with a button on two pages"].then { it.merge("asks" => it["asks"].except("pages")) }
    assert_equal [ true, false ], ask({ "silent" => files }, { "silent" => silent })["judged"].first.values_at("listed", "says")
  end

  # `brain extensions validate` itself, as the job runs it, on a package at the top of its repository.
  def test_asks_brain_whole
    pin = commit("author", skeleton.merge("README.md" => "# Encomendas\n", ".gitignore" => "tmp\n"), from: nil)
    entry = Catalog::Validation.new(pull(propose(written(pin, subdir: "."))), brain: @brain, url: author_url, protocol: "file").run
    assert_equal [ "encomendas", "." ], entry.data.values_at("name", "subdir")
    assert_refused(/Brain refuses it: O arquivo “commands\.yml”/) { @brain.judge("encomendas", Catalog::Package.new(skeleton { it.sub("create, revise", "create, apagar") })) }
  end

  # One that needs another of the catalog has all of Brain's checks too, with that one beside it: its link is to a record of the other's.
  def test_asks_brain_whole_of_one_that_needs_another
    named = ->(files) { files.transform_values { it.gsub("encomendas", "vitrine").gsub("Encomendas", "Vitrine").gsub("ENCOM", "VITR") } }
    vitrine = commit("author", named.(skeleton), from: nil)
    @main = propose(written(vitrine, subdir: "."), path: "catalog/vitrine.yaml")
    needing = skeleton({ "records.yml" => skeleton["records.yml"].sub(/^  fields:\n/, "\\0    vitrine: { type: link, to: VITR }\n"), "locales/pt-BR.yml" => skeleton["locales/pt-BR.yml"].sub(/^( +)fields:\n/, "\\0\\1  vitrine: Vitrine\n") }) { it.sub("category: other", "requires: {vitrine: '>=0.1'}\ncategory: other") }
    pin = commit("author", needing, from: nil)
    assert_equal "encomendas", Catalog::Validation.new(pull(propose(written(pin, subdir: "."))), brain: @brain, url: author_url, protocol: "file").run.name

    needs = { "vitrine" => Catalog::Package.new(named.(skeleton)) }
    { "another Brain" => [ /^requires_brain: .*/, 'requires_brain: ">=99"', /3\.0\.0/ ], "another version of what it needs" => [ ">=0.1", ">=9.0", /vitrine/ ] }.each do |what, (from, to, why)|
      files = needing.merge("extension.yml" => needing["extension.yml"].sub(from, to))
      assert_refused(/Brain refuses it: .*#{why}/, what) { @brain.judge("encomendas", Catalog::Package.new(files), needs:) }
    end
    assert_refused(/does not load what it needs/) { @brain.judge("encomendas", Catalog::Package.new(needing)) }
  end

  private
    def plain(value)
      case value
      when Regexp then [ value.source, value.options ]
      when Array then value.map { plain(it) }
      else value
      end
    end

    # The package `brain extensions new` makes, with a summary; the block changes its manifest.
    def skeleton(more = {})
      @skeleton ||= Dir.mktmpdir do |dir|
        @brain.run(File.join(ENV["BRAIN_DIR"], "source/bin/brain"), "extensions", "new", "encomendas", "--in", dir, home: dir)
        folder = File.join(dir, "encomendas")
        Dir.glob("**/*.*", base: folder).to_h { [ it, File.read(File.join(folder, it), encoding: "UTF-8") ] }
      end
      files = @skeleton.merge(more)
      files["extension.yml"] = yield(files["extension.yml"]) if block_given?
      files
    end

    # One that makes a report of a person or a project, and puts the button that `pages` says.
    def reports(pages)
      REPORT.merge("records.yml" => <<~YAML, "screens.yml" => "list:\n  record: ficha\ndetail: {}\npages:\n  #{pages}\n", "locales/pt-BR.yml" => <<~YAML)
        ficha:
          prefix: FICHA
          schema_version: 1
          title: titulo
          fields:
            titulo: { type: text, required: true, max: 200 }
            feita_em: { type: date, required: true }
            tipo: { type: choice, required: true, options: [pessoa, projeto] }
            pessoa: { type: person }
            projeto: { type: link, to: PROJ }
          snapshot:
            by: tipo
            day: feita_em
            of:
              pessoa: { read: person, from: pessoa }
              projeto: { read: project, from: projeto }
      YAML
        fichas:
          records:
            ficha:
              name: Ficha
              fields:
                titulo: Título
                feita_em: Feita em
                tipo: Tipo
                pessoa: Pessoa
                projeto: Projeto
              options:
                tipo: { pessoa: Pessoa, projeto: Projeto }
      YAML
    end

    # One process of Brain's judges them all and keeps each that is sound, so no two have a name, a title, a prefix or a record in common.
    def named_apart(files, number)
      mark = [ number / 26, number % 26 ].map { ("a".ord + it).chr }.join
      files.transform_values { |text| text.gsub(/encomendas|fichas?/) { "#{it}#{mark}" }.gsub(/Encomendas|Fichas/) { "#{it} #{mark}" }.gsub(/ENCOM|FICHA/) { "#{it[0, 3]}#{mark.upcase}" } }
    end

    def row(package)
      name = package.facts["name"]
      given = { "author" => "marina-demo", "author_id" => 1001, "repo" => REPO, "sha" => @pin, "subdir" => "." }
      Catalog::Entry.parse(Catalog::Entry.render(given, package), path: "catalog/#{name}.yaml").row
    end

    def ask(cases, rows = {}, repositories: [])
      Dir.mktmpdir do |dir|
        questions = cases.map.with_index do |(what, files), number|
          folder = File.join(dir, number.to_s, files["extension.yml"][/^name: "?(\w+)/, 1])
          files.each do |path, text|
            FileUtils.mkdir_p(File.dirname(File.join(folder, path)))
            File.write(File.join(folder, path), text, perm: 0o644)
          end
          { "folder" => folder, "row" => rows[what] }
        end
        File.write(File.join(dir, "questions"), JSON.generate("packages" => questions, "repositories" => repositories))
        _, status = @brain.run(File.expand_path("ask_brain.rb", __dir__), File.join(ENV["BRAIN_DIR"], "source"), File.join(dir, "questions"), File.join(dir, "answers"), home: dir)
        assert status.success?, "Brain did not answer"
        JSON.parse(File.read(File.join(dir, "answers"), encoding: "UTF-8"))
      end
    end
end
