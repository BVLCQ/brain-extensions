require_relative "helper"

# What the workflows may do, read from the files themselves.
class WorkflowsTest < Minitest::Test
  FILES = Dir[File.expand_path("../.github/workflows/*", __dir__)].to_h { [ File.basename(it, ".yml"), File.read(it) ] }
  READS = { "contents" => "read" }.freeze

  def test_gives_the_authors_commit_no_secret_and_no_token_that_writes
    validate = Psych.safe_load(FILES.fetch("validate"))
    assert_equal [ "pull_request" ], validate[true].keys
    assert_equal READS, validate["permissions"]
    assert(validate["jobs"].values.none? { it.key?("permissions") })
    refute_match(/secrets\.|github\.token|GITHUB_TOKEN/, FILES["validate"])
  end

  def test_never_runs_the_authors_code_with_a_token_that_writes
    FILES.each do |name, text|
      refute_match(/pull_request_target|issue_comment|self-hosted|secrets/, text, name)
      workflow = Psych.safe_load(text)
      workflow["jobs"].each do |job, spec|
        next if spec.key?("uses")

        checkout = spec["steps"].first["with"]
        assert_equal false, checkout["persist-credentials"], "#{name}/#{job}"
        assert_equal "main", checkout["ref"], "#{name}/#{job}" unless [ name, job ] == %w[ validate suite ]
        assert spec["timeout-minutes"], "#{name}/#{job}"
      end
      assert_includes [ {}, READS ], workflow["permissions"], name
    end
    writers = FILES.flat_map { |name, text| Psych.safe_load(text)["jobs"].filter_map { |job, spec| "#{name}/#{job}" if spec.fetch("permissions", {}).value?("write") } }
    assert_equal %w[ index/publish merge/index merge/merge ], writers.sort
  end

  # The job that writes comes after the one that judged, and only on its yes; and it is one at a time, with none lost.
  def test_merges_only_after_the_check_said_yes
    jobs = Psych.safe_load(FILES.fetch("merge"))["jobs"]
    assert_equal %w[ check index merge ], jobs.keys.sort
    assert_equal "github.event.workflow_run.conclusion == 'success' && github.event.workflow_run.event == 'pull_request'", jobs.dig("check", "if")
    assert_equal "${{ steps.judge.outputs.ready }}", jobs.dig("check", "outputs", "ready")
    assert_equal [ "judge", "bin/merge check" ], jobs.dig("check", "steps").last.values_at("id", "run")
    assert_equal [ "check", "needs.check.outputs.ready == 'yes'", "bin/merge merge" ], [ *jobs["merge"].values_at("needs", "if"), jobs.dig("merge", "steps").last["run"] ]
    assert_equal({ "group" => "merge", "queue" => "max" }, jobs.dig("merge", "concurrency"))
    assert_equal "merge", jobs.dig("index", "needs")
    refute(jobs["check"]["permissions"].value?("write"))
  end

  # Brain's gems run only where nothing can be written, and the Brain that is asked has no token of the job's.
  def test_brings_brain_only_to_jobs_that_read
    with_brain = FILES.flat_map do |name, text|
      Psych.safe_load(text)["jobs"].filter_map do |job, spec|
        bring = spec.fetch("steps", []).find { it["run"] == "bin/fetch-brain" } or next
        assert_equal({ "BRAIN_DIR" => "${{ runner.temp }}/brain" }, bring["env"], "#{name}/#{job}")
        assert_equal bring["env"]["BRAIN_DIR"], spec["steps"].last.dig("env", "BRAIN_DIR"), "#{name}/#{job}"
        refute spec.fetch("permissions", {}).value?("write"), "#{name}/#{job}"
        "#{name}/#{job}"
      end
    end
    assert_equal %w[ merge/check validate/entry validate/suite ], with_brain.sort
    assert_equal "bin/follow-brain check", Psych.safe_load(FILES.fetch("weekly")).dig("jobs", "brain", "steps").last["run"]
  end

  def test_keeps_nothing_between_runs
    FILES.each { |name, text| refute_match(/cache|upload-artifact|download-artifact/i, text.gsub("RUNNER_TOOL_CACHE", ""), name) }
  end

  def test_puts_nothing_of_a_pull_request_in_a_command_and_pins_every_action
    FILES.each do |name, text|
      Psych.safe_load(text)["jobs"].each_value do |spec|
        spec.fetch("steps", []).each { refute_match(/\$\{\{/, it["run"].to_s, name) }
      end
      uses = text.scan(/uses: (\S+)/).flatten.reject { it.start_with?("./") }
      assert(uses.all? { it == "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1" }, name)
    end
  end
end
