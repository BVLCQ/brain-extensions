require_relative "helper"
require "rbconfig"

class PackageTest < CatalogTest
  # Brain's Package#digest, spelt out: each file in the order of its name, its name and its text after their lengths in bytes.
  def test_counts_the_digest_as_brain_does
    whole = PACKAGE.sort.map { |path, text| "#{path.bytesize}:#{path}#{text.bytesize}:#{text}" }.join
    assert_equal "sha256:#{Digest::SHA256.hexdigest(whole)}", Catalog::Package.new(PACKAGE).digest
    refute_equal Catalog::Package.new(PACKAGE).digest, Catalog::Package.new(PACKAGE.merge("commands.yml" => PACKAGE["commands.yml"] + "\n")).digest
  end

  def test_refuses_a_folder_that_is_not_a_package
    { "a program" => [ { "extension.yml" => [ "100755", PACKAGE["extension.yml"] ] }, /not a plain file/ ], "a link" => [ { "commands.yml" => [ "120000", "/etc/passwd" ] }, /not a plain file/ ], "a submodule" => [ { "commands.yml" => [ "160000", "a" * 40 ] }, /not a plain file/ ],
      "code" => [ { "lib/x.rb" => "x" }, /no place/ ], "a page" => [ { "README.md" => "x" }, /no place/ ], "git's own" => [ { ".gitignore" => "x" }, /no place/ ], "a file manager's" => [ { ".DS_Store" => "x" }, /no place/ ], "a name that is no text" => [ { "\xFF.yml".b => "x" }, /no place/ ], "a large file" => [ { "commands.yml" => "#" + "x" * 65_536 }, /larger than 64 KB/ ], "a huge file" => [ { "records.yml" => "#" + "x" * 400_000 }, /larger|could not/ ],
      "a large template" => [ { "templates/x.liquid" => "x" * 16_385 }, /larger than 16 KB/ ], "no manifest" => [ { "extension.yml" => nil }, /no extension.yml/ ], "hidden text" => [ { "mcp/prompts/conferir.md" => "a\u202Eb\n" }, /nobody sees/ ],
      "a token" => [ { "mcp/prompts/conferir.md" => "ghp_#{"a" * 36}\n" }, /a token/ ], "an e-mail" => [ { "mcp/prompts/conferir.md" => "fale com contato#{"@"}forno-demo.com\n" }, /an e-mail/ ], "bad YAML" => [ { "commands.yml" => "a: &x 1\n" }, /anchor/ ] }.each do |what, (files, why)|
      assert_refused(why, what) { written(commit("author", files.to_h { |path, content| [ "extensao/#{path}", content ] }, from: @pin)) }
    end
    many = package((1..65).to_h { [ "templates/t#{it}.liquid", "x" ] })
    assert_refused(/more than 64 files/) { written(many) }
  end

  # Brain passes over the README, the licence and git's own files at a repository's top, there alone, and so does the catalog: they are no part
  # of the package nor of its digest.
  def test_takes_a_package_at_the_top_of_its_repository_and_what_is_beside_it
    beside = { "README.md" => "# Encomendas\n\nfale com x#{"@"}forno-demo.com\n", "LICENSE" => "MIT\n", ".gitignore" => "tmp\n", ".gitattributes" => "* text\n", "README" => "x" * 400_000 }
    pin = commit("author", PACKAGE.merge(beside), from: nil)
    text = written(pin, subdir: ".")
    assert_includes text, Catalog::Package.new(PACKAGE).digest
    assert_equal ".", validate(propose(text)).data["subdir"]

    { "a program" => [ "README.rb", "x" ], "small letters" => [ "readme.md", "x" ], "another licence" => [ "LICENSE-MIT", "x" ], "a notice" => [ "NOTICE", "x" ], "a workflow" => [ ".github/workflows/x.yml", "x" ], "a secret" => [ ".env", "x" ], "a file manager's" => [ ".DS_Store", "x" ], "below" => [ "mcp/README.md", "x" ],
      "a folder of that name" => [ "README.md/a", "x" ], "a link" => [ "README.md", [ "120000", "/etc/passwd" ] ], "a program of that name" => [ "README", [ "100755", "x" ] ], "a submodule" => [ ".gitmodulo", [ "160000", "a" * 40 ] ] }.each do |what, (path, content)|
      assert_refused(/no place|not a plain file/, what) { written(commit("author", PACKAGE.merge(path => content), from: nil), subdir: ".") }
    end
    assert_refused(/more than 64 files/) { written(commit("author", PACKAGE.merge((1..65).to_h { [ ".gitx#{it}", "x" ] }), from: nil), subdir: ".") }
    assert_refused(/not a folder/) { written(@pin, subdir: "outra") }
  end

  # What `git ls-tree` does not show, or shows as something else. brain_rules_test.rb asks Brain of the same ones.
  def test_reads_a_repository_by_its_own_bytes
    odd_repositories.each do |what, (pin, subdir, taken)|
      next assert(written(pin, subdir:), what) if taken

      assert_refused(/no place|not a plain file|not a folder|longer than|larger than|could not be fetched/, what) { written(pin, subdir:) }
    end
  end

  def test_takes_no_more_of_a_repository_than_brain_does
    lots = commit("author", (1..30).to_h { [ "fotos/#{it}", "#{it}" * 1_000 ] }, from: @pin)
    { MAX_OBJECTS: 20, MAX_WHOLE: 20_000 }.each do |bound, value|
      with_bound(bound, value) { assert_refused(/more than Brain takes/, bound.to_s) { written(lots) } }
    end
    assert written(lots)
  end

  def test_refuses_a_manifest_brain_would
    { "a key it does not know" => [ /\z/, "outbound: [memory.llm]\n", /outbound/ ], "doors" => [ /\z/, "doors: {}\n", /doors/ ], "an area Brain has not" => [ "tasks,", "padaria,", /reads/ ], "a write" => [ "people.read", "people.write", /reads/ ], "another's records, unasked" => [ "people.read", "processes.process", /reads/ ], "a capability alone" => [ /\z/, "requires_capability: [recall]\n", /requires_capability/ ],
      "a key with nothing in it" => [ /\z/, "requires:\n", /requires/ ], "a category with nothing in it" => [ "category: operations", "category:", /category/ ], "a routine that says more" => [ "command: listar", "command: listar, every: hour", /routines/ ], "a routine of no command" => [ ", command: listar", "", /routines/ ], "a routine of another hour" => [ "auto_sync", "night", /routines/ ],
      "a routine twice" => [ /^( +- .*\n)/, "  - { name: conferir, in: auto_sync, command: outro }\n  - { name: conferir, in: auto_sync, command: listar }\n", /routines/ ], "a private read" => [ "tasks,", "notes,", /reads/ ], "a private part" => [ "people.read", "people.private", /reads/ ], "an address in numbers" => [ "[api.forno-demo.com]", "[\"#{[ 10, 0, 0, 1 ].join(".")}\"]", /egress/ ],
      "his own network" => [ "[api.forno-demo.com]", "[forno.local]", /egress/ ], "a coded host" => [ "[api.forno-demo.com]", "[xn--frno-0na.com]", /egress/ ], "another's key" => [ "credential: api", "credential: www", /credential/ ], "a range that is none" => [ '">=3.0 <4"', '"three"', /requires_brain/ ],
      "a title that poses" => [ "Encomendas do balcão", "Brain Encomendas", /title/ ], "an official title" => [ "Encomendas do balcão", "Encomendas (extensão oficial)", /title/ ], "two alphabets" => [ "Encomendas do", "Еncomendas do", /title/ ], "a quotation mark" => [ "antecipadas:", "antecipadas”:", /summary/ ],
      "a category of its own" => [ "operations", "jogos", /category/ ], "a version with letters" => [ "1.0.0", "1.0.0-beta", /version/ ] }.each do |what, (from, to, why)|
      assert_refused(why, what) { written(package(manifest: -> { it.sub(from, to) })) }
    end
  end

  def test_refuses_a_pin_that_is_not_there_and_goes_through_no_other_protocol
    assert_refused(/could not be fetched/) { Catalog::Git.pinned(author_url.(nil), "a" * 40, protocol: "file") { flunk } }
    assert_refused(/could not be fetched/) { Catalog::Git.pinned(author_url.(nil), @pin) { flunk } }
    tree = git("author", "rev-parse", "HEAD^{tree}")
    assert_refused(/could not be fetched/) { Catalog::Git.pinned(author_url.(nil), tree, protocol: "file") { flunk } }
  end

  # What git is really asked, written down by a `timeout` of ours.
  def test_fetches_with_no_redirect_no_prompt_and_in_bounds
    bin = File.join(@root, "bin")
    FileUtils.mkdir_p(bin)
    said = File.join(@root, "said")
    File.write(File.join(bin, "timeout"), <<~RUBY)
      #!#{RbConfig.ruby}
      told = { "token" => "GITHUB_TOKEN", "protocol" => "GIT_ALLOW_PROTOCOL", "prompt" => "GIT_TERMINAL_PROMPT", "config" => "GIT_CONFIG_GLOBAL" }.map { |name, key| "\#{name}=\#{ENV[key]}" }
      File.write(#{said.inspect}, [ *ARGV, *told, "largest file=\#{Process.getrlimit(:FSIZE).first}" ].join("\n"))
      exit 1
    RUBY
    File.chmod(0o755, File.join(bin, "timeout"))
    in_environment("PATH" => "#{bin}:#{ENV["PATH"]}", "GITHUB_TOKEN" => "segredo") do
      assert_refused(/could not be fetched/) { Catalog::Git.pinned(REPO, @pin) { flunk } }
    end
    lines = File.readlines(said, chomp: true)
    assert_equal [ "--kill-after=5", "120", "git" ], lines.first(3)
    assert_equal [ REPO, @pin ], lines[lines.index("--end-of-options") + 1, 2]
    %w[ http.followRedirects=false fetch.fsckObjects=true credential.helper= --no-tags --no-recurse-submodules --depth=1 --filter=blob:limit=300k token= protocol=https prompt=0 config=/dev/null ].each { assert_includes lines, it }
    assert_includes lines, "largest file=#{32 * 1024 * 1024}"
  end

  def test_says_when_the_computer_has_no_timeout
    bin = File.join(@root, "bin")
    FileUtils.mkdir_p(bin)
    File.write(File.join(bin, "git"), "#!/bin/sh\nPATH='#{ENV["PATH"]}' exec git \"$@\"\n")
    File.chmod(0o755, File.join(bin, "git"))
    in_environment("PATH" => bin) { assert_refused(/no `timeout` program/) { Catalog::Git.pinned(REPO, @pin) { flunk } } }
  end

  def test_names_the_dead_entries_and_not_the_living
    alive = Catalog::Entry.parse(written, path: "catalog/encomendas.yaml")
    gone = Catalog::Entry.parse(written.sub(@pin, "b" * 40), path: "catalog/encomendas.yaml")
    changed = Catalog::Entry.parse(written.sub(/sha256:.{4}/, "sha256:0000"), path: "catalog/encomendas.yaml")
    dead = ->(entry) { Catalog::Weekly.new([ entry ], url: author_url, protocol: "file").dead }
    assert_empty dead.(alive)
    assert_match(/could not be fetched/, dead.(gone)["encomendas"])
    assert_match(/not the one admitted/, dead.(changed)["encomendas"])
  end

  private
    def with_bound(name, value)
      before = Catalog::Git.const_get(name)
      put = ->(it) { Catalog::Git.send(:remove_const, name); Catalog::Git.const_set(name, it) }
      put.(value)
      yield
    ensure
      put.(before)
    end
end
