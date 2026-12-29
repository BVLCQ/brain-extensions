require_relative "helper"

# How Brain is brought and asked, with one made up in its place. brain_rules_test.rb asks the real one.
class BrainTest < CatalogTest
  def test_asks_of_the_very_files_that_were_judged_and_gives_nothing_of_this_process
    in_environment("GITHUB_TOKEN" => "segredo", "BUNDLE_GEMFILE" => "/x") { brain.judge("encomendas", Catalog::Package.new(PACKAGE)) }
    asked = JSON.parse(File.read(File.join(@root, "brain/asked")))
    assert_equal [ "extensions", "validate", "encomendas" ], [ *asked["arguments"].first(2), File.basename(asked["arguments"].last) ]
    assert_equal PACKAGE.keys.sort.to_h { [ it, "100644" ] }, asked["modes"].sort.to_h
    refute_includes asked["environment"], "GITHUB_TOKEN"
    refute_includes asked["environment"], "BUNDLE_GEMFILE"
    refute File.exist?(asked["arguments"].last), "what was written down goes"
  end

  def test_takes_nothing_but_a_yes_about_the_same_files
    package = Catalog::Package.new(PACKAGE)
    { JSON.generate("ok" => false, "error" => { "message" => "O nome já é do Brain.\n##[set-output name=x;]" }) => /Brain refuses it: O nome já é do Brain\.\?## \[set/, JSON.generate("ok" => true, "data" => { "digest" => "sha256:#{"0" * 64}" }) => /another digest/,
      JSON.generate("ok" => true, "data" => { "digest" => package.digest, "missing" => [ "vitrine" ] }) => /no answer/, JSON.generate("ok" => true, "data" => { "digest" => package.digest }) => /no answer/,
      "{}" => /Brain refuses it/, "" => /no answer/, "[]" => /no answer/, "ok" => /no answer/ }.each do |answer, why|
      dir = fake_brain
      File.write(File.join(dir, "refusal"), answer)
      assert_refused(why, answer) { Catalog::Brain.new(dir).judge("encomendas", package) }
    end
    assert_refused(/no answer/) { Catalog::Brain.new(File.join(@root, "nada")).judge("encomendas", package) }
  end

  def test_refuses_an_entry_that_brain_does_last_of_all
    dir = fake_brain
    File.write(File.join(dir, "refusal"), JSON.generate("ok" => false, "error" => { "message" => "Não serve." }))
    judge = ->(text) { Catalog::Validation.new(pull(propose(text)), brain: Catalog::Brain.new(dir), url: author_url, protocol: "file").run }
    assert_refused(/not what bin\/entry writes/) { judge.(written.sub("antecipadas", "de sempre")) }
    refute File.exist?(File.join(dir, "asked"))
    assert_refused(/Brain refuses it: Não serve\./) { judge.(written) }
  end

  def test_brings_the_pinned_commit_whole_and_no_other
    old = commit("author", { "bin/brain" => "puts 1\n", "large" => "x" * 400_000 }, from: nil)
    commit("author", { "bin/brain" => "puts 2\n" }, from: old)
    dir = File.join(@root, "fetched")
    Catalog::Brain.fetch(dir, commit: old, url: author_url.(nil), protocol: "file")
    assert_equal [ "puts 1\n", 400_000 ], [ File.read(File.join(dir, "bin/brain")), File.size(File.join(dir, "large")) ]
    assert_refused(/could not be fetched/) { Catalog::Brain.fetch(File.join(@root, "outra"), commit: "a" * 40, url: author_url.(nil), protocol: "file") }
  end

  def test_names_what_changed_in_brain_since_a_person_looked
    pinned = Catalog::Brain.pin
    assert_match Catalog::Git::SHA, pinned["commit"]
    assert_equal Catalog::Brain::COPIED, pinned["files"].keys
    assert_empty Catalog::Brain.parted(pinned["files"])

    first, second = Catalog::Brain::COPIED.first(2)
    assert_equal [ first, second ], Catalog::Brain.parted(pinned["files"].merge(first => "0" * 40, second => nil))

    head = commit("author", { first => "x\n" }, from: nil)
    now, files = Catalog::Brain.now(url: author_url.(nil), protocol: "file")
    assert_equal [ head, git("author", "rev-parse", "#{head}:#{first}"), nil ], [ now, *files.values_at(first, second) ]
    assert_refused(/does not answer/) { Catalog::Brain.now(url: "file://#{@root}/nada", protocol: "file") }
  end

  private
    def brain = Catalog::Brain.new(fake_brain)
end
