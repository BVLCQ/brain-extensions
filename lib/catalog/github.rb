require "json"
require "net/http"
require "uri"

module Catalog
  # The few things asked of GitHub's API. `transport` is a test's.
  class Github
    API = "https://api.github.com"

    def initialize(repository:, token:, transport: nil)
      Catalog.refuse "repository: owner/name" unless repository.to_s.match?(%r{\A[\w.-]+/[\w.-]+\z})
      @repository, @token, @transport = repository, token, transport || method(:over_https)
    end

    def run(id) = ok(:get, "actions/runs/#{Integer(id)}")

    # Every open pull request to main at that commit: the same commit may be in more than one, and each is judged by itself.
    def pulls_at(sha)
      (1..20).each_with_object([]) do |page, found|
        pulls = ok(:get, "pulls?state=open&base=main&sort=updated&direction=desc&per_page=100&page=#{page}")
        found.concat(pulls.select { it.dig("head", "sha") == sha })
        return found if pulls.size < 100
      end
    end

    # GitHub merges only if the pull request's head is still this commit; otherwise it answers 409 and nothing happens.
    def merge(number, sha:, title:)
      status, answer = call(:put, "pulls/#{Integer(number)}/merge", { sha:, merge_method: "squash", commit_title: title, commit_message: "Merged by the catalog's own check." })
      Catalog.refuse "GitHub did not merge: #{status} #{Text.quote(answer["message"])}" unless status == 200 && answer["merged"] == true
      answer["sha"]
    end

    # `index.json` alone on a branch of its own, replaced whole, with no history behind it.
    def publish(text, branch: "index")
      tree = ok(:post, "git/trees", { tree: [ { path: "index.json", mode: "100644", type: "blob", content: text } ] })["sha"]
      now = ok(:get, "git/matching-refs/heads/#{branch}").find { it["ref"] == "refs/heads/#{branch}" }
      return if now && ok(:get, "git/commits/#{now.dig("object", "sha")}").dig("tree", "sha") == tree

      commit = ok(:post, "git/commits", { message: "The catalog's index", tree:, parents: [] })["sha"]
      now ? ok(:patch, "git/refs/heads/#{branch}", { sha: commit, force: true }) : ok(:post, "git/refs", { ref: "refs/heads/#{branch}", sha: commit })
      commit
    end

    private
      def ok(verb, path, body = nil)
        status, answer = call(verb, path, body)
        Catalog.refuse "GitHub answered #{status} to #{verb} #{path.split("?").first}" unless (200..201).cover?(status)
        answer
      end

      def call(verb, path, body = nil) = @transport.call(verb, URI("#{API}/repos/#{@repository}/#{path}"), body)

      def over_https(verb, uri, body)
        request = Net::HTTP.const_get(verb.capitalize).new(uri, { "Accept" => "application/vnd.github+json", "X-GitHub-Api-Version" => "2022-11-28", "User-Agent" => "brain-extensions" })
        request["Authorization"] = "Bearer #{@token}" if @token
        request.body = JSON.generate(body) if body
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) { it.request(request) }
        [ response.code.to_i, (JSON.parse(response.body) rescue {}) ]
      end
  end
end
