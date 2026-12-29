require "json"

module Catalog
  # One extension of the catalog, `catalog/<name>.yaml`. An author gives where the package is; all the rest is read from the package at
  # that commit, and the file must be, byte for byte, what `render` writes of it: nothing in it can be typed by hand and stay.
  class Entry
    FORMAT = 1
    PATH = %r{\Acatalog/([a-z][a-z0-9_]{1,39})\.yaml\z}
    MAX_BYTES = 16_384
    MAX_PER_AUTHOR = 20
    # What of an entry goes to index.json, and its limit there, in bytes: room for a thousand of the largest (Tree::INDEX_MAX).
    INDEXED = %w[ name version sha digest repo subdir category title summary requires_brain asks ].freeze
    MAX_ROW = 4_000

    LOGIN = /\A[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?\z/
    REPO = %r{\Ahttps://github\.com/([A-Za-z0-9-]{1,39})/(?!\.{1,2}\z)(?!.*\.git\z)[A-Za-z0-9._-]{1,100}\z}
    # `.` is the top of the repository. Brain leaves out of its store a longer one, or one with two dots together anywhere.
    SUBDIR = %r{\A(?:\.|(?=.{1,200}\z)(?!.*\.\.)(?!-)(?!\.(?:/|\z))[A-Za-z0-9._-]{1,60}(?:/(?!\.(?:/|\z))[A-Za-z0-9._-]{1,60}){0,5})\z}
    GIVEN = %w[ author author_id repo sha subdir ].freeze
    GENERATED = %w[ name digest version requires_brain title summary category asks ].freeze
    FIELDS = ([ "format", "tier" ] + GIVEN + GENERATED).freeze
    # An official one says where it is, and has no pin: it comes inside Brain's own release.
    OFFICIAL_FIELDS = %w[ format tier name repo subdir title summary category ].freeze
    # Brain holds its own summaries to no length.
    OFFICIAL_SUMMARY_MAX = 600
    OFFICIAL_REPO = "https://github.com/BVLCQ/Brain"

    attr_reader :data

    def self.parse(text, path:)
      name = path[PATH, 1] or Catalog.refuse("#{Text.quote(path)}: an entry is catalog/<name>.yaml")
      new(StrictYaml.load(text, file: path, max_bytes: MAX_BYTES), name, path)
    end

    # The whole file for a package of `given` (GIVEN's fields).
    def self.render(given, package)
      facts = package.facts
      line = ->(key, value) { "#{key}: #{JSON.generate(value)}" }
      [ line.("format", FORMAT), line.("name", facts["name"]), line.("tier", "community"), *GIVEN.map { line.(it, given[it]) },
        "# All below is read from the package at that commit by bin/entry. A change by hand is refused.",
        line.("digest", package.digest), *%w[ version requires_brain title summary category ].map { line.(it, facts[it]) },
        "asks:", *facts["asks"].map { |kind, words| "  #{line.(kind, words)}" } ].join("\n") + "\n"
    end

    def initialize(data, name, path)
      Catalog.refuse "#{path}: not a list of keys" unless data.is_a?(Hash)
      Catalog.refuse "#{path}: format #{FORMAT} is the only one" unless data["format"] == FORMAT
      Catalog.refuse "#{path}: name is not the file's own" unless data["name"] == name
      @data, @path = data, path
      official? ? judge_official : judge_community
    end

    def official? = data["tier"] == "official"
    def name = data["name"]
    def version = Gem::Version.new(data["version"])
    def given = data.slice(*GIVEN)
    def row = data.slice(*INDEXED)

    private
      def judge_official
        fields(OFFICIAL_FIELDS)
        refuse "tier: only an extension Brain ships is official" unless Names::OFFICIAL.include?(name) && data["repo"] == OFFICIAL_REPO && data["subdir"] == "extensions/#{name}"
        refuse "title, summary: one line each" unless Text.line?(data["title"], 60) && Text.line?(data["summary"], OFFICIAL_SUMMARY_MAX)
        refuse "category: not one of Brain's" unless Package::CATEGORIES.include?(data["category"])
      end

      def judge_community
        refuse "tier: community is the only one an author has" unless data["tier"] == "community"
        fields(FIELDS)
        refuse "author: a GitHub login" unless matches?("author", LOGIN)
        refuse "author_id: the account's number (https://api.github.com/users/<login>)" unless data["author_id"].is_a?(Integer) && data["author_id"].positive?
        refuse "repo: https://github.com/<you>/<repository>" unless matches?("repo", REPO)
        refuse "repo: it is not #{data["author"]}'s own" unless data["repo"][REPO, 1].casecmp?(data["author"])
        refuse "sha: the whole commit, 40 characters" unless matches?("sha", Git::SHA)
        refuse "subdir: the package's folder in the repository, or . for its top" unless matches?("subdir", SUBDIR)
        refuse "version: three numbers, as in 1.0.0" unless matches?("version", Package::VERSION)
        refuse "digest: written by bin/entry" unless matches?("digest", /\Asha256:[0-9a-f]{64}\z/)
        refuse "asks, summary: together they take more than #{MAX_ROW} bytes of the index; ask for less, or say it shorter" if JSON.generate(row).bytesize > MAX_ROW
      end

      def fields(wanted)
        wrong = ((data.keys - wanted) + (wanted - data.keys)).first
        refuse "#{Text.quote(wrong)}: #{data.key?(wrong) ? "not a field of an entry" : "missing"}" if wrong
      end

      def matches?(field, shape) = data[field].is_a?(String) && shape.match?(data[field])
      def refuse(why) = Catalog.refuse("#{@path}: #{why}")
  end
end
