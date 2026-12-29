require_relative "helper"

class EntryTest < CatalogTest
  def test_admits_what_bin_entry_writes
    entry = validate(propose)
    assert_equal [ "encomendas", "1.0.0", @pin, "community" ], entry.data.values_at("name", "version", "sha", "tier")
    assert_equal({ "reads" => %w[ tasks people.read ], "hosts" => %w[ api.forno-demo.com ], "credential" => %w[ api.forno-demo.com ], "routines" => %w[ conferir ], "requires" => [], "requires_capability" => [], "skills" => %w[ conferir ] }, entry.data["asks"])
  end

  # Brain holds the entry to the package, so a button that the entry does not say is no install. One with none is written as it always was.
  def test_says_the_pages_it_puts_a_button_on_and_nothing_when_there_is_none
    refute_match(/pages/, written)
    @pin = package({ "screens.yml" => "list:\n  record: encomenda\npages:\n  person: listar\n  project: listar\n" })
    assert_match(/^  skills: \["conferir"\]\n  pages: \["person","project"\]\n\z/, written)
    entry = validate(propose)
    assert_equal [ %w[ person project ], Catalog::Package::ASKS ], [ entry.data["asks"]["pages"], entry.data["asks"].keys ]
    assert_equal %w[ person project ], entry.row["asks"]["pages"]
    { "left out" => [ /^  pages.*\n/, "" ], "one of the two" => [ '["person","project"]', '["person"]' ], "none" => [ '["person","project"]', "[]" ] }.each do |what, (from, to)|
      assert_refused(/not what bin\/entry writes/, what) { validate(propose(written.sub(from, to))) }
    end

    @pin = package({ "screens.yml" => "list:\n  record: encomenda\n" })
    refute_match(/pages/, written)
    [ "[person]", "{}", "person", "{\"a b\": listar}", "" ].each do |pages|
      assert_refused(/screens.yml: pages/, pages) { written(package({ "screens.yml" => "pages: #{pages}\n" })) }
    end
  end

  def test_refuses_a_generated_field_typed_by_hand
    { "what it asks" => [ '["api.forno-demo.com"]', "[]" ], "the summary" => [ "antecipadas", "de sempre" ], "the version" => [ '"1.0.0"', '"1.0.1"' ], "a comment" => [ "# All below", "# Tudo abaixo" ],
      "the digest" => [ /sha256:.{8}/, "sha256:00000000" ], "a blank line" => [ "asks:", "\nasks:" ] }.each do |what, (from, to)|
      assert_refused(/not what bin\/entry writes/, what) { validate(propose(written.sub(from, to))) }
    end
  end

  def test_refuses_what_is_no_entry
    text = written
    { "another format" => [ "format: 1", "format: 2", /format/ ], "a missing field" => [ /^digest.*\n/, "", /digest: missing/ ], "a field of its own" => [ /\z/, "html: x\n", /not a field/ ], "official" => [ '"community"', '"official"', /missing|not a field/ ],
      "a branch" => [ @pin, "main", /sha/ ], "a short commit" => [ @pin, @pin[0, 12], /sha/ ], "another host" => [ "https://github.com/", "https://plantada.example/", /repo/ ], "a user in the address" => [ "https://", "https://x@", /repo/ ],
      "another's repository" => [ REPO, REPO.sub("marina", "heitor"), /not marina-demo's own/ ], "a way out" => [ '"extensao"', '"../extensao"', /subdir/ ], "a git folder up" => [ '"extensao"', '"a/../../b"', /subdir/ ], "an option" => [ '"extensao"', '"--upload-pack=x"', /subdir/ ],
      "two dots in a name" => [ '"extensao"', '"minha..extensao"', /subdir/ ], "a folder Brain does not list" => [ '"extensao"', "\"#{([ "a" * 50 ] * 4).join("/")}\"", /subdir/ ], "the top, said twice" => [ '"extensao"', '"./."', /subdir/ ], "a folder of the top's" => [ '"extensao"', '"./extensao"', /subdir/ ],
      "a text number" => [ "1001", '"1001"', /author_id/ ] }.each do |what, (from, to, why)|
      assert_refused(why, what) { Catalog::Entry.parse(text.sub(from, to), path: "catalog/encomendas.yaml") }
    end
    assert_refused(/name is not the file's own/) { Catalog::Entry.parse(text, path: "catalog/outra.yaml") }
  end

  def test_refuses_yaml_that_is_more_than_data
    { "an alias" => "a: &x 1\nb: *x\n", "an anchor" => "a: &x 1\n", "a tag" => "a: !ruby/object:Object {}\n", "a binary" => "a: !!binary eA==\n", "a merge" => "<<: {a: 1}\n", "a repeated key" => "a: 1\na: 2\n", "two documents" => "a: 1\n---\nb: 1\n",
      "too deep" => "a: #{"[" * 30}#{"]" * 30}\n", "too much" => "a: [#{"1," * 6_000}]\n", "too big" => "a: #{"x" * 70_000}\n", "no YAML" => "a: [\n", "a number for a key" => "1: a\n", "no UTF-8" => "a: \xFF\n",
      "a bomb" => "a: &a [x,x]\nb: &b [*a,*a]\n" }.each do |what, text|
      assert_raises(Catalog::Refused, what) { Catalog::StrictYaml.load(text, file: "x.yaml") }
    end
    assert_raises(Catalog::Refused) { Catalog::StrictYaml.load("a: #{"[" * 100_000}", file: "x.yaml", max_bytes: 200_000) }
  end

  def test_refuses_an_entry_too_large_before_it_is_read
    pull = pull(propose("format: 1\n" + "#" * 16_384))
    pull.git.define_singleton_method(:read) { |_| raise "it was read" }
    assert_refused(/larger than 16 KB/) { pull.entry }
  end

  def test_refuses_an_entry_whose_row_would_fill_the_index
    text = written.sub(/^  reads: .*$/, "  reads: #{JSON.generate((1..32).map { "a#{it}".ljust(80, "b") })}")
    asks = ->(kind) { text.sub(/^  #{kind}: .*$/, "  #{kind}: #{JSON.generate((1..32).map { "a#{it}".ljust(80, "b") })}") }
    Catalog::Entry.parse(text, path: "catalog/encomendas.yaml")
    assert_refused(/more than 4000 bytes/) { Catalog::Entry.parse(asks.("requires_capability"), path: "catalog/encomendas.yaml") }
    assert_operator Catalog::Entry::MAX_ROW * 1_000, :<=, Catalog::Tree::INDEX_MAX
  end

  def test_quotes_an_authors_words_with_no_command_for_github
    [ "::add-path::x", "a:::b::::c", "##[set-output name=ready;]yes", "###[x]", "a\n::error::b", "\r::x", "a\u2028::x" ].each do |words|
      refute_match(/::|##\[|[\r\n\u2028]/, Catalog::Text.quote(words), words)
    end
    assert_equal "Pão: 12:30 #1 [x]", Catalog::Text.quote("Pão: 12:30 #1 [x]")
  end

  def test_shows_a_line_as_brain_does
    [ "Pão `quente`", "Pão ‹quente›", "Pão ″", "\u00A0", "\u2003\u3000", "a\uFFFCb", "a\u17B4b", "a\u180Bb", "a\nb", "a" * 61, "", nil, 1 ].each { refute Catalog::Text.line?(it, 60), it.inspect }
    [ "Pão d'água", "Encomendas – balcão", "a" * 60 ].each { assert Catalog::Text.line?(it, 60), it }
    { "Pão ขนม" => true, "Еncomendas" => true, "パンの注文" => false, "パン 注文 café" => true, "Pão nº 1 ½" => false }.each { |title, mixed| assert_equal mixed, Catalog::Text.mixed?(title), title }
  end

  def test_refuses_a_name_that_is_or_reads_as_anothers
    { "slack" => /official/, "reports" => /official/, "tasks" => /reserved/, "s1ack" => /reads like slack/, "sIack".downcase => /reads like|slack/, "slacks" => /reads like slack/, "salck" => /reads like slack/, "git_repo" => /reads like git_repos/, "gitrepos" => /reads like/,
      "granoia" => /reads like granola/, "jira2" => /reads like jira/, "jiras" => /reads like jira/, "jir4" => /reads like jira/, "ijra" => /reads like jira/, "encom_endas" => /reads like encomendas/, "encomenda5" => /reads like encomendas/, "brain_plus" => /Brain's own/, "slack_oficial" => /Brain's own/, "Pedidos" => /use 2 to 40/, "pedidos-x" => /use 2 to 40/, "pedidos\n" => /use 2 to 40/, "x" => /use 2 to 40/ }.each do |name, why|
      assert_refused(why, name) { Catalog::Names.judge(name, %w[ encomendas ]) }
    end
    %w[ encomendas vitrine focaccia fornada brainstorm jardim ].each { Catalog::Names.judge(it, %w[ encomendas ]) }
  end
end
