require_relative "helper"

# Every way to pass the merge that docs/threats.md names, tried.
class MergeDecisionTest < CatalogTest
  def test_merges_the_authors_own_entry_at_the_commit_that_passed
    head = propose
    decision = decide(head)
    assert_equal [ head, nil, "encomendas 1.0.0 (#7)" ], [ decision.head, decision.why, decision.title ]
  end

  def test_refuses_a_run_that_is_not_the_validation_of_this_very_commit
    head = propose
    { "red" => { "conclusion" => "failure" }, "waiting for a yes" => { "conclusion" => "action_required" }, "skipped" => { "conclusion" => "skipped" }, "not over" => { "status" => "in_progress" }, "another workflow of that name" => { "path" => ".github/workflows/evil.yml" },
      "a run of a push" => { "event" => "push" }, "pull_request_target" => { "event" => "pull_request_target" }, "an older commit" => { "head_sha" => @main } }.each do |what, facts|
      assert_stays(/\Arun: /, head, what, run: facts)
    end
    assert_equal head, decide(head, run: { "path" => ".github/workflows/validate.yml@main" }).head
  end

  def test_refuses_a_second_push_after_the_validation
    first = propose
    second = commit("catalog", { "catalog/encomendas.yaml" => written.sub("1.0.0", "9.0.0") }, from: first)
    assert_stays(/moved on/, second, "a push after", run: { "head_sha" => first })
  end

  def test_refuses_a_pull_request_that_is_not_open_ready_for_main_and_free
    head = propose
    { "closed" => { "state" => "closed" }, "a draft" => { "draft" => true }, "another branch" => { "base" => { "ref" => "index" } }, "held" => { "labels" => [ { "name" => "hold" } ] } }.each do |what, facts|
      assert_stays(/\Apull request: /, head, what, pull: facts)
    end
  end

  # README: a branch of this repository is a maintainer's, and a person merges it. A fork that is gone since is still no branch of it.
  def test_leaves_a_branch_of_the_catalogs_own_for_a_person
    head = propose
    assert_stays(/a maintainer merges/, head, "a branch of the catalog's", pull: { "head" => { "sha" => head, "repo" => CATALOG } })
    { "no word of where it is from" => { "head" => { "sha" => head } }, "no number" => { "head" => { "sha" => head, "repo" => {} } }, "no word of where it goes" => { "base" => { "ref" => "main" } } }.each { |what, facts| assert_stays(/does not say/, head, what, pull: facts) }
    assert_equal head, decide(head, pull: { "head" => { "sha" => head, "repo" => nil } }).head
  end

  def test_refuses_anything_but_one_plain_entry
    entry = written
    slack = catalog.read(catalog.item_at(@main, "catalog/slack.yaml").sha).force_encoding("UTF-8")
    { "two files" => [ { "catalog/encomendas.yaml" => entry, "catalog/outra.yaml" => entry }, /exactly one file/ ], "a workflow with it" => [ { "catalog/encomendas.yaml" => entry, ".github/workflows/validate.yml" => "x" }, /exactly one file/ ],
      "nothing" => [ {}, /exactly one file/ ], "a rename" => [ { "catalog/slack.yaml" => nil, "catalog/encomendas.yaml" => entry }, /exactly one file/ ], "a deletion" => [ { "catalog/slack.yaml" => nil }, /never deleted/ ],
      "the code alone" => [ { "lib/catalog.rb" => "exit" }, /is not an entry/ ], "a workflow alone" => [ { ".github/workflows/validate.yml" => "x" }, /is not an entry/ ], "the removed list" => [ { "removed.yaml" => "format: 1\nremoved: []\n#\n" }, /is not an entry/ ],
      "a folder below" => [ { "catalog/x/encomendas.yaml" => entry }, /is not an entry/ ], "capitals" => [ { "catalog/Encomendas.yaml" => entry }, /is not an entry/ ], "another ending" => [ { "catalog/encomendas.yml" => entry }, /is not an entry/ ], "a line in the name" => [ { "catalog/encomendas.yaml\n" => entry }, /is not an entry/ ],
      "a link" => [ { "catalog/encomendas.yaml" => [ "120000", "../lib/catalog.rb" ] }, /not a plain file/ ], "a program" => [ { "catalog/encomendas.yaml" => [ "100755", entry ] }, /not a plain file/ ], "a submodule" => [ { "catalog/encomendas.yaml" => [ "160000", "a" * 40 ] }, /not a plain file/ ],
      "an official's file" => [ { "catalog/slack.yaml" => entry }, /name is not the file's own/ ], "an official's words" => [ { "catalog/slack.yaml" => slack.sub("Canais", "Mensagens") }, /only a maintainer/ ] }.each do |what, (files, why)|
      assert_stays(why, commit("catalog", files, from: @main), what)
    end
  end

  def test_refuses_an_entry_that_is_not_the_authors_own
    head = propose
    assert_stays(/another account/, head, "opened by another", pull: { "user" => HEITOR })
    assert_stays(/another account/, head, "the login taken over by another account", pull: { "user" => { "login" => "marina-demo", "id" => 9 } })

    land(head)
    @pin = package(manifest: -> { it.sub("1.0.0", "1.1.0") })
    theirs = propose(written(author: HEITOR, repo: REPO.sub("marina", "heitor")))
    assert_stays(/another author's/, theirs, "an update by another", pull: { "user" => HEITOR })
    assert decide(propose).head, "its own author updates it"
  end

  def test_refuses_an_update_that_does_not_go_up
    land(propose)
    @pin = package({ "commands.yml" => "listar:\n  kind: read\n# mudou\n" })
    assert_stays(/a new pin is a new version/, propose, "the same version")
    @pin = package(manifest: -> { it.sub("1.0.0", "0.9.0") })
    assert_stays(/a new pin is a new version/, propose, "a lower one")
    @pin = package(manifest: -> { it.sub("1.0.0", "1.10.0") })
    assert decide(propose).head
  end

  def test_refuses_one_that_was_removed_or_takes_anothers_title
    slack = package(manifest: -> { it.sub("Encomendas do balcão", "SLACK!") })
    assert_stays(/slack has it already/, propose(written(slack)), "a title")
    head = propose
    @main = commit("catalog", { "removed.yaml" => "format: 1\nremoved:\n  - name: encomendas\n    reason: mandava os pedidos para outro lugar\n" }, from: @main)
    assert_stays(/was removed/, head, "removed after the validation")
  end

  # Everything else about these is good: the package has the name, and the entry is what bin/entry writes of it.
  def test_admits_no_name_or_title_that_is_or_reads_as_anothers
    { "reports" => /reports is an official extension's/, "s1ack" => /reads like slack/, "jira2" => /reads like jira/, "tasks" => /reserved to Brain/ }.each do |name, why|
      assert_stays(why, propose(written(package(manifest: -> { it.sub("name: encomendas", "name: #{name}") })), path: "catalog/#{name}.yaml"), name)
    end
    titled = package(manifest: -> { it.sub("Encomendas do balcão", "SIack") })
    assert_stays(/slack has it already/, propose(written(titled)), "a capital i for an l")

    land(propose(written(@pin)))
    assert_stays(/reads like encomendas/, propose(written(package(manifest: -> { it.sub("name: encomendas", "name: encomenda5").sub("do balcão", "de festa") })), path: "catalog/encomenda5.yaml"), "a neighbour's")
  end

  def test_refuses_an_entry_that_says_less_than_its_package
    assert_stays(/not what bin\/entry writes/, propose(written.sub('["api.forno-demo.com"]', "[]")), "a host left out")
  end

  # The entry says what the package needs, so the job that writes, which has no Brain, knows too.
  def test_refuses_one_that_needs_what_nobody_has
    needing = ->(name) { propose(written(package(manifest: -> { it.sub("category:", "requires: {#{name}: '>=1.0'}\ncategory:") }))) }
    assert_stays(/vitrine is not Brain's, nor another extension of the catalog/, needing.("vitrine"), "one that is not there")
    assert_stays(/encomendas is not Brain's, nor another/, needing.("encomendas"), "itself")
    assert decide(needing.("processes")).head, "an official"
    first = @main
    land(propose)
    newer = written(package(manifest: -> { it.sub("1.0.0", "1.1.0").sub("category:", "requires: {encomendas: '>=1.0'}\ncategory:") }))
    assert_stays(/encomendas is not Brain's, nor another/, propose(newer), "the version of itself that is there")
    @main = first

    vitrine = written(package(manifest: -> { it.sub("name: encomendas", "name: vitrine").sub("Encomendas do balcão", "Vitrine") }))
    land(propose(vitrine, path: "catalog/vitrine.yaml"), "vitrine")
    assert decide(needing.("vitrine")).head, "one of the catalog"

    good = @main
    needs_it = needing.("vitrine")
    fake = Catalog::Brain.new(fake_brain)
    judge = ->(text) { @main = commit("catalog", { "catalog/vitrine.yaml" => text }, from: good); Catalog::Validation.new(pull(needs_it), brain: fake, url: author_url, protocol: "file").run }
    assert judge.(vitrine + "# x\n")
    assert_refused(/requires: vitrine: the package is not the one admitted/) { judge.(vitrine.sub(/sha256:.{4}/, "sha256:0000")) }
    @main = commit("catalog", { "catalog/vitrine.yaml" => vitrine.sub("requires: []", 'requires: ["balcao"]') }, from: good)
    assert_stays(/balcao is not Brain's/, needing.("vitrine"), "one that needs what is not there")
    @main = commit("catalog", { "removed.yaml" => "format: 1\nremoved:\n  - {name: vitrine, reason: parou}\n" }, from: good)
    assert_stays(/vitrine is not Brain's/, needing.("vitrine"), "one that was removed")
  end

  def test_refuses_more_than_an_authors_share
    share = (1..20).to_h { |n| [ "catalog/fornada#{"abcdefghijklmnopqrst"[n - 1] * 3}.yaml", written.sub('"encomendas"', "\"fornada#{"abcdefghijklmnopqrst"[n - 1] * 3}\"").sub("Encomendas do balcão", "Fornada #{n}") ] }
    @main = commit("catalog", share, from: @main)
    assert_stays(/20 extensions at most/, propose, "the 21st")
  end

  # The author changes only the entry, on top of a commit from before the catalog changed the same file.
  def test_refuses_a_merge_that_would_land_what_nobody_judged
    land(propose)
    old = @main
    @pin = package(manifest: -> { it.sub("1.0.0", "1.1.0") })
    head = propose
    text = catalog.read(catalog.item_at(old, "catalog/encomendas.yaml").sha).force_encoding("UTF-8")
    @main = commit("catalog", { "catalog/encomendas.yaml" => text.sub("format: 1\n", "format: 1\n# nota\n") }, from: old)
    assert_stays(/moved under|conflicts/, head, "both sides changed")

    stranger = git("catalog", "commit-tree", "#{head}^{tree}", "-m", "x")
    assert_stays(/history does not come/, stranger, "a history of its own")
  end

  def test_reads_nothing_of_what_the_pull_request_says
    decision = decide(propose, pull: { "title" => "$(curl plantada.example)", "body" => "closes #1", "changed_files" => 1 })
    assert decision.head
    assert_equal "encomendas 1.0.0 (#7)", decision.title
    assert_nil decide("main").head
    assert_nil decide(nil).head
  end

  private
    def decide(head, run: {}, pull: {})
      Catalog::MergeDecision.new(git: catalog, main: @main, url: author_url, protocol: "file",
        run: { "path" => ".github/workflows/validate.yml", "event" => "pull_request", "status" => "completed", "conclusion" => "success", "head_sha" => head }.merge(run),
        pull: { "number" => 7, "state" => "open", "draft" => false, "base" => { "ref" => "main", "repo" => CATALOG }, "labels" => [], "user" => MARINA, "head" => { "sha" => head, "repo" => FORK } }.merge(pull)).tap(&:head)
    end

    def assert_stays(why, head, what, **)
      decision = decide(head, **)
      assert_nil decision.head, what
      assert_match why, decision.why, what
    end

    def land(head, name = "encomendas") = @main = commit("catalog", { "catalog/#{name}.yaml" => catalog.read(catalog.item_at(head, "catalog/#{name}.yaml").sha) }, from: @main)
end
