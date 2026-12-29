require_relative "helper"
require "rbconfig"

# bin/merge itself, run as its workflow runs it, with GitHub's answers made up (fake_github.rb). Each step is run alone, as if no job
# had come before it.
class MergeTest < CatalogTest
  IMPOSTOR = { "login" => "caio-demo", "id" => 1003 }.freeze

  def test_check_says_yes_to_a_good_entry_and_merges_nothing
    out, sent, ready = merge("check", propose)
    assert_match(/#7: merges as “encomendas 1\.0\.0 \(#7\)”/, out)
    assert_equal [ [], "ready=yes\n" ], [ sent, ready ]
  end

  def test_merge_merges_a_good_entry_at_the_commit_it_judged
    head = propose
    _, sent, = merge("merge", head)
    assert_equal [ [ "put", "/repos/BVLCQ/brain-extensions/pulls/7/merge", { "sha" => head, "merge_method" => "squash", "commit_title" => "encomendas 1.0.0 (#7)", "commit_message" => "Merged by the catalog's own check." } ] ], sent
  end

  def test_neither_step_lets_a_lying_entry_or_an_impostor_by
    good = propose
    lying = propose(written.sub('["api.forno-demo.com"]', "[]"))
    %w[ check merge ].each do |step|
      { "an entry that hides its host" => [ lying, {}, /not what bin\/entry writes/ ], "an impostor" => [ good, { "user" => IMPOSTOR }, /another account/ ], "a push after the check" => [ good, { "head" => { "sha" => lying } }, /No open pull request/ ],
        "a red run" => [ good, { run: { "conclusion" => "failure" } }, /did not pass/ ] }.each do |what, (head, facts, why)|
        out, sent, ready = merge(step, head, **facts.transform_keys(&:to_sym))
        assert_match why, out, "#{step}, #{what}"
        assert_equal [ [], "ready=no\n" ], [ sent, ready ], "#{step}, #{what}"
      end
    end
  end

  # Brain is asked before the job that writes, which has none: what it refuses never gets there.
  def test_check_asks_brain_and_merge_has_none
    head = propose
    File.write(File.join(fake_brain, "refusal"), JSON.generate("ok" => false, "error" => { "code" => "validation", "message" => "O arquivo “commands.yml” não serve.\n::set-output name=ready::yes" }))
    out, sent, ready = merge("check", head)
    assert_match(/#7: stays open\. package: Brain refuses it: O arquivo “commands.yml” não serve\.\?: :set-output/, out)
    assert_equal [ [], "ready=no\n" ], [ sent, ready ]
    refute_match(/^::/, out)

    out, status = run_merge("check", brain: nil)
    refute status.success?, out
    FileUtils.rm_rf(File.join(@root, "brain"))
    assert_equal 1, merge("merge", head, brain: nil)[1].size
  end

  def test_merges_the_authors_own_of_two_pull_requests_at_one_commit
    head = propose
    out, sent, = merge("merge", head, others: [ { "number" => 6, "user" => IMPOSTOR } ])
    assert_match(/#6: stays open/, out)
    assert_equal [ "/repos/BVLCQ/brain-extensions/pulls/7/merge" ], sent.map { it[1] }
  end

  private
    # What it printed, what it sent GitHub that is no question, and what it told the next job.
    def merge(step, head, run: {}, others: [], brain: File.join(@root, "brain"), **pull)
      job, sent, output, answers = %w[ job sent output answers ].map { File.join(@root, it) }
      FileUtils.rm_rf([ job, sent, output ])
      git("catalog", "update-ref", "refs/heads/main", @main)
      git("catalog", "update-ref", "refs/pull/7/head", head)
      git(".", "clone", "--quiet", "--no-local", "-b", "main", "file://#{File.join(@root, "catalog")}", job)

      ours = { "number" => 7, "state" => "open", "draft" => false, "base" => { "ref" => "main" }, "labels" => [], "user" => MARINA, "head" => { "sha" => head } }.merge(pull.transform_keys(&:to_s))
      File.write(answers, JSON.generate("pulls" => [ *others.map { ours.merge(it) }, ours ],
        "actions/runs" => { "path" => ".github/workflows/validate.yml", "event" => "pull_request", "status" => "completed", "conclusion" => "success", "head_sha" => head }.merge(run)))
      fake_brain if brain
      out, status = run_merge(step, brain:)
      assert status.success?, out
      [ out, File.exist?(sent) ? File.readlines(sent).map { JSON.parse(it) } : [], File.read(output) ]
    end

    def run_merge(step, brain:)
      job, sent, output, answers = %w[ job sent output answers ].map { File.join(@root, it) }
      out, status = Open3.capture2e({ "FAKE_ANSWERS" => answers, "FAKE_SENT" => sent, "FAKE_AUTHOR" => author_url.(nil), "GITHUB_OUTPUT" => output, "GITHUB_REPOSITORY" => "BVLCQ/brain-extensions", "GITHUB_TOKEN" => "x", "RUN_ID" => "1", "BRAIN_DIR" => brain },
        RbConfig.ruby, "-r", File.expand_path("fake_github.rb", __dir__), File.expand_path("../bin/merge", __dir__), step, chdir: job)
      [ out.force_encoding("UTF-8"), status ]
    end
end
