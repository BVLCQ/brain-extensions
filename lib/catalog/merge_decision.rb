module Catalog
  # Whether a pull request merges with nobody looking (docs/threats.md). It is asked by main's code alone, of GitHub's answers and of
  # git's objects, and it judges the whole entry by itself, whatever ran before it; what the pull request says of itself is never an
  # input. No answer means no merge.
  class MergeDecision
    WORKFLOW = ".github/workflows/validate.yml"
    HOLD = "hold"

    attr_reader :why

    # `run` is the validation run that ended and `pull` the pull request, as GitHub's API gives them; `git` holds both commits.
    # `source` is Validation's: the Brain that judges too, and what a test puts in the place of the network.
    def initialize(run:, pull:, git:, main:, **source)
      @run, @pull, @git, @main, @source = run, pull, git, main, source
    end

    # The commit to merge, or nil and `why`.
    def head
      validated
      mergeable
      from_a_fork
      judged = Pull.new(git: @git, main: @main, head: sha, author: @pull.dig("user", "login"), author_id: @pull.dig("user", "id"))
      @entry = Validation.new(judged, **@source).run
      sha
    rescue Refused => refused
      @why = refused.message
      nil
    end

    # The commit's own title: made here, of what was judged. The pull request's title and text are its author's words.
    def title = "#{@entry.name} #{@entry.version} (##{Integer(@pull["number"])})"

    private
      def sha = @pull.dig("head", "sha")

      def validated
        Catalog.refuse "run: not this catalog's validation" unless @run["path"].to_s.split("@").first == WORKFLOW && @run["event"] == "pull_request"
        Catalog.refuse "run: the validation did not pass" unless @run["status"] == "completed" && @run["conclusion"] == "success"
        Catalog.refuse "run: the pull request moved on since it was validated" unless sha.is_a?(String) && Git::SHA.match?(sha) && @run["head_sha"] == sha
      end

      def mergeable
        Catalog.refuse "pull request: it is not open" unless @pull["state"] == "open"
        Catalog.refuse "pull request: it is a draft" unless @pull["draft"] == false
        Catalog.refuse "pull request: it is not for main" unless @pull.dig("base", "ref") == "main"
        Catalog.refuse "pull request: held by a maintainer" if @pull.fetch("labels").any? { it["name"] == HOLD }
      end

      # A branch of the catalog's own is a maintainer's, and waits for a person. A fork deleted meanwhile is null, which the catalog cannot be.
      def from_a_fork
        head, base = %w[ head base ].map { |side| @pull[side].fetch("repo", {}).then { it && it["id"] } }
        gone = @pull["head"].fetch("repo", {}).nil?
        Catalog.refuse "pull request: GitHub does not say which repositories it is between" unless base.is_a?(Integer) && (gone || head.is_a?(Integer))
        Catalog.refuse "pull request: it is a branch of this repository, which a maintainer merges" if head == base
      end
  end
end
