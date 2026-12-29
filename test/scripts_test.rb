require_relative "helper"

# The scripts themselves, as the workflows run them, with a Brain made up. merge_test.rb has bin/merge.
class ScriptsTest < CatalogTest
  def test_check_pull_asks_brain_and_prints_nothing_of_what_it_grumbles
    dir, head = fake_brain, propose
    check = -> { script("check-pull", chdir: job(head), HEAD_SHA: head, AUTHOR: MARINA["login"], AUTHOR_ID: MARINA["id"].to_s, BRAIN_DIR: dir) }
    out, status = check.()
    assert_equal [ "encomendas 1.0.0: the entry is good.\n", true ], [ out, status.success? ]

    File.write(File.join(dir, "refusal"), JSON.generate("ok" => false, "error" => { "message" => "Não serve." }))
    out, status = check.()
    assert_equal [ "Refused. package: Brain refuses it: Não serve.\n", false ], [ out, status.success? ]
  end

  def test_follow_brain_is_red_when_a_file_changed_until_it_is_pinned
    pin = File.join(@root, "brain.json")
    follow = ->(step) { script("follow-brain", step, FAKE_PIN: pin) }
    first, *others = Catalog::Brain::COPIED
    old = commit("author", Catalog::Brain::COPIED.to_h { [ it, "# #{it}\n" ] }, from: nil)
    File.write(pin, JSON.generate("commit" => old, "files" => {}))

    assert_equal [ "brain.json is at #{old}.", true ], follow.("pin").then { |out, status| [ out.lines.last.chomp, status.success? ] }
    assert_equal [ "The rules here are of the files Brain has today.\n", true ], follow.("check").then { |out, status| [ out, status.success? ] }

    head = commit("author", { first => "# outra\n" })
    out, status = follow.("check")
    assert_equal [ "changed: #{first}", "#{Catalog::Brain::REPO}/compare/#{old}...#{head}" ], out.lines(chomp: true).grep(/^changed|compare/)
    refute status.success?, out

    commit("author", { others.first => nil })
    out, status = follow.("pin")
    assert_match(/gone from Brain.*#{others.first}/, out)
    assert_equal [ false, old ], [ status.success?, JSON.parse(File.read(pin))["commit"] ]
  end

  # `bundle` is one that writes down what it was given. The job's token is not among it, and the gems are those of the lockfile alone, brought by
  # the Bundler that is here.
  def test_fetch_brain_installs_the_gems_of_the_lockfile_with_nothing_of_the_jobs
    pin, bin, said, dir = %w[ brain.json bin said brain ].map { File.join(@root, it) }
    FileUtils.mkdir_p(bin)
    File.write(File.join(bin, RbConfig::CONFIG["ruby_install_name"]), "#!/bin/sh\nexec '#{RbConfig.ruby}' \"$@\"\n", perm: 0o755)
    File.write(File.join(bin, "bundle"), "#!/usr/bin/env ruby\nrequire \"json\"\nFile.write(#{said.inspect}, JSON.generate([ ARGV, Dir.pwd, ENV.to_h ]))\nexit !File.exist?(\"broken\")\n", perm: 0o755)
    fetch = lambda do |files|
      File.write(pin, JSON.generate("commit" => commit("author", files, from: nil), "files" => {}))
      script("fetch-brain", BRAIN_DIR: dir, FAKE_PIN: pin, FAKE_BIN: bin, GITHUB_TOKEN: "segredo", BUNDLE_GEMFILE: "/x")
    end

    out, status = fetch.({ "Gemfile.lock" => "x\n" })
    assert status.success?, out
    arguments, folder, environment = JSON.parse(File.read(said))
    assert_equal [ %w[ install --quiet ], File.realpath(File.join(dir, "source")) ], [ arguments, folder ]
    assert_equal [ nil, nil ], environment.values_at("GITHUB_TOKEN", "BUNDLE_GEMFILE")
    assert_equal [ "true", "system", File.join(dir, "gems") ], environment.values_at("BUNDLE_FROZEN", "BUNDLE_VERSION", "GEM_HOME")

    out, status = fetch.({ "broken" => "x\n" })
    assert_equal [ "Refused. Brain's gems could not be installed\n", false ], [ out, status.success? ]
  end
end
