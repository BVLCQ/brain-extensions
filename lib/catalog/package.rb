require "digest"
require "rubygems"

module Catalog
  # The package at the pinned commit: a folder of text files, judged by the rules of Brain's own loader that can be held without
  # Brain (docs/spec/11-extensions.md in BVLCQ/Brain). Every Brain judges the whole package again before it loads it.
  class Package
    LAYOUT = %r{\A(?:extension\.yml|records\.yml|commands\.yml|screens\.yml|locales/pt-BR\.yml|mcp/prompts/[a-z][a-z0-9]{0,39}\.md|templates/[a-z][a-z0-9_]{0,39}\.liquid)\z}
    # Every other folder is refused, an empty one too.
    FOLDERS = %w[ mcp mcp/prompts locales templates ].freeze
    # What a repository has at its top for whoever opens it, and is let be beside a package that is there: never read, and no part of it.
    BESIDE = /\A(?:(?:README|LICENSE)(?:\.(?:md|txt))?|\.git[A-Za-z0-9._-]{1,40})\z/
    TOP = "."
    MAX_FILES = 64
    MAX_BYTES = 1_048_576
    LIMITS = { "records.yml" => 262_144, "locales/pt-BR.yml" => 262_144 }.freeze
    MAX_FILE = 65_536
    MAX_TEMPLATE = 16_384

    KEYS = %w[ name version requires_brain title summary category requires enhances requires_capability reads routines egress credential declarative ].freeze
    VERSION = /\A(?:0|[1-9]\d{0,5})\.(?:0|[1-9]\d{0,5})\.(?:0|[1-9]\d{0,5})\z/
    CATEGORIES = %w[ memory sources portfolio calendar reports operations install other ].freeze
    CAPABILITY = /\A[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+\z/
    # What of Brain's a package may say it reads, by itself or as `<area>.read`; the rest is `<extension>.<record>`, of one it requires or enhances.
    READS = %w[ tasks areas people questions planning decisions wins shifts sources originals transcripts memory narratives ].freeze
    NEVER = %w[ notes one_to_ones private ].freeze
    SCOPE = /\A([a-z][a-z0-9_]*)(?:\.([a-z][a-z0-9_]*))?\z/
    # A routine, a command or a page, by its name.
    PART = /\A(?![a-z0-9_]*html\z)[a-z][a-z0-9_]{0,39}\z/
    ROUTINE_KEYS = %w[ name in command ].freeze
    ROUTINE_IN = "auto_sync"
    LABEL = "[a-z0-9](?:[a-z0-9-]*[a-z0-9])?"
    HOST = /\A(?=.{1,253}\z)(?!.*(?:\A|\.)xn--)(?:#{LABEL}\.)+(?!(?:local|localhost|localdomain|internal|intranet|lan|home|corp|arpa)\z)[a-z]{2,63}\z/
    TITLE_MAX = 60
    SUMMARY_MAX = 300
    LIST_MAX = 32
    HOSTS_MAX = 8
    WORD_MAX = 80
    RANGE_MAX = 60
    # A title that says it is Brain's own.
    CLAIMS = /\bbrain\b|segundo\W*cerebro|\boffici?al\b|\boficial\b/i
    # What an entry says a package asks for, in Brain's words.
    ASKS = %w[ reads hosts credential routines requires requires_capability skills pages ].freeze
    # What a manifest that leaves a key out says by it.
    ABSENT = { "category" => "other", "requires" => {}, "enhances" => {}, "requires_capability" => [], "reads" => [], "egress" => [], "routines" => [] }.freeze

    attr_reader :digest, :texts

    def self.read(git, sha, subdir)
      git.bounded
      folder = git.folder(sha, (subdir unless subdir == TOP)) or Catalog.refuse("subdir: #{Text.quote(subdir)} is not a folder of the pinned commit")
      files, beside = files_in(git, folder).partition { |path, _| !(subdir == TOP && BESIDE.match?(path)) }
      Catalog.refuse "package: more than #{MAX_FILES} files" if [ files, beside ].any? { it.size > MAX_FILES }

      sizes = files.map do |path, blob|
        Catalog.refuse "package: #{Text.quote(path)} has no place in a package" unless LAYOUT.match?(path)
        limit = path.end_with?(".liquid") ? MAX_TEMPLATE : LIMITS.fetch(path, MAX_FILE)
        git.size(blob).tap { |size| Catalog.refuse "package: #{path} is larger than #{limit / 1024} KB" unless size&.<= limit }
      end
      Catalog.refuse "package: larger than #{MAX_BYTES / 1024} KB in all" if sizes.sum > MAX_BYTES

      new(files.to_h { |path, blob| [ path, git.read(blob).force_encoding(Encoding::UTF_8) ] })
    end

    # Each plain file under the folder, with its blob: [ [ path, sha ] ]. Anything else, but for a package's own folders, is refused.
    def self.files_in(git, tree, within = nil)
      git.entries(tree).flat_map do |mode, name, sha|
        path = [ within, name ].compact.join("/")
        next files_in(git, sha, path) if mode == Git::FOLDER && FOLDERS.include?(path)

        Catalog.refuse "package: #{Text.quote(path)} is a folder that has no place in a package" if mode == Git::FOLDER
        Catalog.refuse "package: #{Text.quote(path)} is not a plain file, of mode #{Git::FILE} (it is a link, a program, a submodule, or of an old git's mode)" unless mode == Git::FILE
        [ [ path, sha ] ]
      end
    end
    private_class_method :files_in

    # The package of an entry the catalog has, or a refusal when it is not there any more as it was admitted.
    def self.admitted(entry, url:, protocol:)
      Git.pinned(url.(entry.data["repo"]), entry.data["sha"], protocol:) do |git|
        read(git, entry.data["sha"], entry.data["subdir"]).tap { Catalog.refuse "the package is not the one admitted" unless it.digest == entry.data["digest"] }
      end
    end

    def initialize(texts)
      @texts = texts
      # As Brain counts it: every file, in the order of their names, each name and each content after its length in bytes and a colon.
      @digest = "sha256:#{Digest::SHA256.hexdigest(texts.sort.flatten.map { "#{it.bytesize}:#{it}" }.join)}"
      judge_texts
      @manifest = StrictYaml.load(texts.fetch("extension.yml") { Catalog.refuse "package: no extension.yml" }, file: "extension.yml")
      judge_manifest
    end

    # What the entry repeats of the manifest, and nobody types: what a person reads before installing (R3).
    def facts
      { "name" => @manifest["name"], "version" => @manifest["version"], "requires_brain" => @manifest["requires_brain"], "title" => @manifest["title"], "summary" => @manifest["summary"],
        "category" => @manifest.fetch("category", "other"), "asks" => asks }
    end

    private
      def asks
        { "reads" => list("reads"), "hosts" => list("egress"), "credential" => [ @manifest["credential"] ].compact, "routines" => list("routines").map { it["name"] },
          "requires" => @manifest.fetch("requires", {}).keys, "requires_capability" => list("requires_capability"), "skills" => @texts.keys.filter_map { it[%r{\Amcp/prompts/(\w+)\.md\z}, 1] }.sort,
          **{ "pages" => pages }.reject { |_, places| places.empty? } }
      end

      # The pages of Brain's it puts a button on. An entry says them only when there is one: to Brain, one that does not say it says there is
      # none. Which pages may have one is Brain's to judge.
      def pages
        screens = StrictYaml.load(@texts.fetch("screens.yml", "{}"), file: "screens.yml")
        return [] unless screens.is_a?(Hash) && screens.key?("pages")

        pages = screens["pages"]
        Catalog.refuse "screens.yml: pages: use pages of Brain's, each with one of your commands" unless pages.is_a?(Hash) && pages.any? && pages.keys.all? { PART.match?(it) }
        pages.keys
      end

      def list(key) = @manifest.fetch(key, [])

      def judge_texts
        @texts.each do |path, text|
          Catalog.refuse "package: #{path} is not UTF-8" unless text.valid_encoding?
          Catalog.refuse "package: #{path} carries characters nobody sees" if text.delete("\r\n\t").match?(Text::UNSEEN)
          found = Text.private_in(text)
          Catalog.refuse "package: #{path} seems to carry #{found}" if found
        end
        @texts.each_key { StrictYaml.load(@texts[it], file: it, max_bytes: 262_144) if it.end_with?(".yml") }
      end

      def judge_manifest
        Catalog.refuse "extension.yml: not a list of keys" unless @manifest.is_a?(Hash)
        unknown = (@manifest.keys - KEYS).first
        Catalog.refuse "extension.yml: #{Text.quote(unknown)} is not a key of a declarative extension" if unknown

        ask("version", "three numbers, as in 1.0.0") { it.is_a?(String) && VERSION.match?(it) }
        ask("requires_brain", "a range, as in \">=3.0 <4\"") { range?(it) }
        ask("title", "one line of up to #{TITLE_MAX} characters, with no quotation mark and in one alphabet") { Text.line?(it, TITLE_MAX) && !Text.mixed?(it) }
        ask("summary", "one line of up to #{SUMMARY_MAX} characters, with no quotation mark") { Text.line?(it, SUMMARY_MAX) }
        ask("category", "one of #{CATEGORIES.join(", ")}") { CATEGORIES.include?(it) }
        ask("declarative", "what the package declares") { it.is_a?(Hash) }
        %w[ requires enhances ].each { |key| ask(key, "extensions by name, each with a range") { ranges?(it) } }
        ask("requires_capability", "a list of capabilities, each as in memory.recall") { words?(it, CAPABILITY) }
        ask("reads", "a list of areas of Brain's (#{READS.join(", ")}), or records of an extension it requires or enhances, and never notes, one_to_ones or private") { words?(it, SCOPE) && it.all? { |scope| reads?(scope) } }
        ask("egress", "up to #{HOSTS_MAX} hosts on the internet, by name") { hosts?(it) }
        ask("credential", "one of its own hosts") { it.nil? || list("egress").include?(it) }
        ask("routines", "a list of routines, each with a name, `in: #{ROUTINE_IN}` and one of its commands") { routines?(it) }
        Catalog.refuse "extension.yml: title: it says it is Brain's own" if @manifest["title"].unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").match?(CLAIMS)
      end

      # A key that is there with nothing in it is not one left out, but for `credential`.
      def ask(key, wanted) = (yield(@manifest.fetch(key) { ABSENT[key] }) or Catalog.refuse("extension.yml: #{key}: use #{wanted}"))
      def many?(value) = value.is_a?(Array) && value.size <= LIST_MAX && value.uniq.size == value.size
      def words?(value, shape) = many?(value) && value.all? { it.is_a?(String) && it.length <= WORD_MAX && shape.match?(it) }
      def hosts?(value) = many?(value) && value.size <= HOSTS_MAX && value.all? { it.is_a?(String) && HOST.match?(it) }
      def ranges?(value) = value.is_a?(Hash) && value.size <= LIST_MAX && value.all? { |name, range| Names::SHAPE.match?(name) && range?(range) }

      def reads?(scope)
        area, part = scope.match(SCOPE).captures
        return false if NEVER.intersect?([ area, part ])

        READS.include?(area) ? [ nil, "read" ].include?(part) : !part.nil? && %w[ requires enhances ].any? { @manifest.fetch(it, {}).key?(area) }
      end

      # Each calls a command of the package's in Auto-sync's round. Whether that one may run with nobody there is Brain's to judge.
      def routines?(value)
        many?(value) && value.all? { it.is_a?(Hash) && (it.keys - ROUTINE_KEYS).empty? && it.values_at("name", "command").all? { |name| name.is_a?(String) && PART.match?(name) } && it["in"] == ROUTINE_IN } &&
          value.uniq { it["name"] }.size == value.size
      end

      def range?(value)
        Text.line?(value, RANGE_MAX) && Gem::Requirement.new(*value.split) && true
      rescue Gem::Requirement::BadRequirementError
        false
      end
  end
end
