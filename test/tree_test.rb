require_relative "helper"

class TreeTest < CatalogTest
  def test_makes_the_same_index_of_the_same_catalog_without_the_removed
    main = propose
    index = Catalog::Tree.new(catalog, main).index
    assert_equal index, Catalog::Tree.new(catalog, main).index
    entry = JSON.parse(index)["entries"].fetch(0)
    assert_equal [ 1, "encomendas", @pin, REPO ], [ JSON.parse(index)["entries"].size, *entry.values_at("name", "sha", "repo") ]
    refute entry.key?("author_id")

    removed = commit("catalog", { "removed.yaml" => "format: 1\nremoved:\n  - {name: encomendas, reason: parou}\n" }, from: main)
    assert_empty JSON.parse(Catalog::Tree.new(catalog, removed).index)["entries"]
  end

  def test_refuses_a_removed_list_brain_would_read_otherwise
    item = "  - {name: encomendas, reason: parou de funcionar}\n"
    assert_equal({ "encomendas" => "parou de funcionar" }, Catalog::RemovedList.parse("format: 1\nremoved:\n#{item}"))
    { "an official" => "  - {name: slack, reason: x}\n", "no reason" => "  - {name: encomendas}\n", "an empty reason" => "  - {name: encomendas, reason: ' '}\n", "a pattern" => "  - {name: '*', reason: x}\n", "twice" => item * 2, "a quotation" => "  - {name: encomendas, reason: 'x” y'}\n",
      "a long reason" => "  - {name: encomendas, reason: #{"x" * 201}}\n", "a field more" => "  - {name: encomendas, reason: x, until: y}\n", "an e-mail" => "  - {name: encomendas, reason: fale com x#{"@"}forno-demo.com}\n", "a name alone" => "  - encomendas\n" }.each do |what, text|
      assert_raises(Catalog::Refused, what) { Catalog::RemovedList.parse("format: 1\nremoved:\n#{text}") }
    end
    [ "", "removed: []\n", "format: 2\nremoved: []\n", "format: 1\n", "format: 1\nremoved: []\nmore: 1\n", "format: 1\nremoved: {}\n" ].each { |text| assert_raises(Catalog::Refused, text) { Catalog::RemovedList.parse(text) } }
  end

  def test_holds_the_catalog_as_it_is_published
    root = File.expand_path("..", __dir__)
    entries = Dir[File.join(root, "catalog/*")].map { Catalog::Entry.parse(File.read(it), path: "catalog/#{File.basename(it)}") }
    assert_equal Catalog::Names::OFFICIAL - %w[ reports ], entries.select(&:official?).map(&:name).sort
    Catalog::RemovedList.parse(File.read(File.join(root, "removed.yaml")))
  end

  def test_asks_github_for_the_commit_that_was_judged_and_says_when_it_did_not_merge
    asked = []
    answers = ->(status, body) { Catalog::Github.new(repository: "BVLCQ/brain-extensions", token: "x", transport: ->(verb, uri, sent) { asked << [ verb, uri.path, sent ]; [ status, body ] }) }
    assert_equal "c" * 40, answers.(200, { "merged" => true, "sha" => "c" * 40 }).merge(7, sha: "a" * 40, title: "encomendas 1.0.0 (#7)")
    assert_equal [ :put, "/repos/BVLCQ/brain-extensions/pulls/7/merge", "a" * 40, "squash" ], [ *asked.last.first(2), *asked.last.last.values_at(:sha, :merge_method) ]
    [ [ 409, {} ], [ 405, { "message" => "x" } ], [ 200, {} ], [ 200, { "merged" => false } ] ].each { |status, body| assert_refused(/did not merge/) { answers.(status, body).merge(7, sha: "a" * 40, title: "x") } }

    page = [ { "number" => 1, "head" => { "sha" => "a" * 40 } }, { "number" => 2, "head" => { "sha" => "b" * 40 } } ]
    assert_equal [ 1 ], answers.(200, page).pulls_at("a" * 40).map { it["number"] }
    assert_refused(/answered 500/) { answers.(500, {}).pulls_at("a" * 40) }
  end

  def test_publishes_the_index_alone_and_only_when_it_changed
    asked = []
    github = lambda do |now|
      Catalog::Github.new(repository: "a/b", token: "x", transport: lambda do |verb, uri, sent|
        asked << [ verb, uri.path.delete_prefix("/repos/a/b/git/"), sent ]
        case [ verb, uri.path[%r{git/([a-z-]+)}, 1] ]
        in [ :post, "trees" ] then [ 201, { "sha" => "new" } ]
        in [ :get, "matching-refs" ] then [ 200, now ? [ { "ref" => "refs/heads/index", "object" => { "sha" => "c0" } } ] : [] ]
        in [ :get, "commits" ] then [ 200, { "tree" => { "sha" => now } } ]
        in [ _, _ ] then [ verb == :patch ? 200 : 201, { "sha" => "c1" } ]
        end
      end)
    end
    assert_nil github.("new").publish("{}")
    assert_equal %i[ post get get ], asked.map(&:first)
    assert_equal "c1", github.("old").publish("{}")
    assert_equal [ :patch, "refs/heads/index", { sha: "c1", force: true } ], asked.last
    assert_equal "c1", github.(nil).publish("{}")
    assert_equal [ :post, "refs", { ref: "refs/heads/index", sha: "c1" } ], asked.last
    assert_equal [ "index.json" ], asked.first.last[:tree].map { it[:path] }
  end
end
