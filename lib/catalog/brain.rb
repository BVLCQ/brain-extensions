require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

module Catalog
  # Brain itself, at one commit of its public repository (`brain.json`), asked of a package what it says at every start. Package holds
  # Brain's rules on the files and the manifest, written again here so that whoever judges with a token that writes needs no gem. This one
  # holds all of them, the rules on records, commands, screens and skills included, by running `brain extensions validate`.
  class Brain
    REPO = "https://github.com/BVLCQ/Brain"
    PIN = File.expand_path("../../brain.json", __dir__)
    # Where the rules that are written again here come from: when one of these changes there, a person looks (bin/follow-brain).
    COPIED = %w[
      app/models/extension/catalog.rb
      app/models/extension/catalog/index.rb
      app/models/extension/catalog/removed_list.rb
      app/models/extension/commit.rb
      app/models/extension/commit/pack.rb
      app/models/extension/commit/wire.rb
      lib/brain/cli/terminal.rb
      lib/brain/extensions/declarative.rb
      lib/brain/extensions/declarative/files.rb
      lib/brain/extensions/declarative/package.rb
      lib/brain/extensions/declarative/part.rb
      lib/brain/extensions/declarative/publishable.rb
      lib/brain/extensions/declarative/screens.rb
      lib/brain/extensions/declarative/strict_yaml.rb
      lib/brain/extensions/declarative/template.rb
      lib/brain/extensions/manifest.rb
      lib/brain/invisible.rb
    ].freeze

    BESIDE = File.expand_path("ask_beside.rb", __dir__)

    class << self
      def pin = JSON.parse(File.read(PIN, encoding: Encoding::UTF_8))
      def write_pin(commit, files) = File.write(PIN, JSON.pretty_generate({ "commit" => commit, "files" => files }) + "\n")

      # Puts that commit's files in `dir`. Unlike an author's repository it is checked out: its code is what runs.
      def fetch(dir, commit: pin["commit"], url: REPO, protocol: "https")
        FileUtils.mkdir_p(dir)
        git = Git.new(dir, protocol:)
        git.run("init", "--quiet")
        git.fetch(url, commit, seconds: 120, megabytes: 200, largest: nil)
        git.run("checkout", "--quiet", "--force", "--detach", commit)
      end

      # What `main` has today: its commit, and each copied file's digest, by git's own count.
      def now(url: REPO, protocol: "https")
        out, _, status = Open3.capture3(Git::ENVIRONMENT.merge("GIT_ALLOW_PROTOCOL" => protocol), "git", "ls-remote", "--end-of-options", url, "refs/heads/main")
        commit = out[/\A\h{40}/] if status.success?
        Catalog.refuse "Brain's repository does not answer" unless commit

        Git.pinned(url, commit, protocol:, megabytes: 200) { |git| [ commit, COPIED.to_h { [ it, git.item_at(commit, it)&.sha ] } ] }
      end

      # The copied files that are not what they were when somebody last looked.
      def parted(files) = pin["files"].to_a.difference(files.to_a).map(&:first) | (files.keys - pin["files"].keys)
    end

    # `dir` has Brain's files in `source`, and its gems in `gems` (bin/fetch-brain).
    def initialize(dir)
      @source, @gems = File.join(dir, "source"), File.join(dir, "gems")
    end

    # Refuses what Brain does, in its words. The package is written down only now, once Package has judged every file's name. `needs` are the
    # packages of the catalog that this one cannot be without, by name.
    def judge(name, package, needs: {})
      Dir.mktmpdir("package") do |home|
        folder = write(File.join(home, "package", name), package)
        answer = ask(folder, home)
        refused(answer.dig("error", "message")) unless answer["ok"] == true
        Catalog.refuse "package: Brain counts another digest" unless answer.dig("data", "digest") == package.digest

        ask_beside(folder, needs, home) unless answer.dig("data", "missing") == []
      end
    end

    # Its gems, exactly those of its own Gemfile.lock, by their checksums.
    def install_gems
      FileUtils.mkdir_p(@gems)
      system(environment(Dir.home).merge("BUNDLE_JOBS" => "4"), RbConfig.ruby, "-S", "bundle", "install", "--quiet", chdir: @source, unsetenv_others: true) or Catalog.refuse("Brain's gems could not be installed")
    end

    # A program of Brain's, with nothing of this process's environment, its token least of all.
    def run(*program, home:) = Open3.capture2(environment(home), RbConfig.ruby, *program, chdir: @source, unsetenv_others: true, err: File::NULL)

    private
      def write(folder, package)
        package.texts.each do |path, text|
          FileUtils.mkdir_p(File.dirname(File.join(folder, path)), mode: 0o755)
          File.write(File.join(folder, path), text, perm: 0o644)
        end
        folder
      end

      def refused(words) = Catalog.refuse("package: Brain refuses it: #{Text.quote(words, max: 400)}")

      # `validate` has only what comes with Brain, and of a package that needs more it leaves out its last checks (the versions, the links, what
      # two have in common) and says yes. So it is asked again with what it needs loaded before it, as where somebody installs it.
      def ask_beside(folder, needs, home)
        needs.each { |name, package| write(File.join(home, "needs", name), package) }
        run(BESIDE, @source, File.join(home, "needs"), folder, home:)
        answer = JSON.parse(File.read(File.join(home, "answer"), encoding: Encoding::UTF_8))
        refused(answer["refusal"]) if answer["refusal"]
        Catalog.refuse "package: Brain does not load what it needs" unless answer["missing"] == []
      rescue JSON::ParserError, SystemCallError
        Catalog.refuse "package: Brain gave no answer"
      end

      def ask(folder, home)
        out, = run(File.join(@source, "bin/brain"), "extensions", "validate", folder, home:)
        answer = JSON.parse(out.dup.force_encoding(Encoding::UTF_8))
        answer.is_a?(Hash) ? answer : Catalog.refuse("package: Brain gave no answer")
      rescue JSON::ParserError, SystemCallError
        Catalog.refuse "package: Brain gave no answer"
      end

      def environment(home)
        { "PATH" => [ RbConfig::CONFIG["bindir"], "/usr/local/bin:/usr/bin:/bin" ].join(":"), "HOME" => home, "LANG" => "C.UTF-8", "GEM_HOME" => @gems, "BUNDLE_FROZEN" => "true",
          "BUNDLE_VERSION" => "system", # or it would bring the lockfile's own Bundler, the one gem there with no checksum
          "BUNDLE_WITHOUT" => "development:test" }
      end
  end
end
