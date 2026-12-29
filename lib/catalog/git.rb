require "open3"
require "tmpdir"

module Catalog
  # Git, asked for objects alone. Nothing is ever checked out, so no file of an author's lands on disk under a name of its choosing, no
  # link is followed, and no hook, filter, attribute or submodule runs.
  class Git
    ENVIRONMENT = { "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1", "GIT_TERMINAL_PROMPT" => "0", "GIT_ASKPASS" => "false",
      "GIT_NO_LAZY_FETCH" => "1", "GIT_LFS_SKIP_SMUDGE" => "1", "GIT_NO_REPLACE_OBJECTS" => "1", "LC_ALL" => "C",
      "GITHUB_TOKEN" => nil }.freeze # git asks for public things alone
    SHA = /\A[0-9a-f]{40}\z/
    # One object of a tree: its mode, kind and name.
    Item = Struct.new(:mode, :kind, :sha, :path) do
      def file? = mode == "100644" && kind == "blob"
    end

    # What Brain takes of a repository (Extension::Commit): the MB that come, the largest file that is sent at all, how many objects there are
    # and the bytes of all of them, written out.
    MAX_FETCHED = 32
    LARGEST = "300k"
    MAX_OBJECTS = 50_000
    MAX_WHOLE = 128 * 1024 * 1024
    # And of the commit and of each folder it opens (`entries`): their bytes, and those of a name.
    MAX_OBJECT = 2 * 1024 * 1024
    LONGEST_NAME = 255
    # What a plain file and a folder are in the bytes of a tree.
    FILE, FOLDER = "100644", "40000"

    # The commit of a repository, alone and without its large files, in a folder that goes away. `protocol` is a test's.
    def self.pinned(url, sha, protocol: "https", seconds: 120, megabytes: MAX_FETCHED)
      Dir.mktmpdir("pinned") do |dir|
        git = new(dir, protocol:)
        git.run("init", "--quiet", "--bare")
        git.fetch(url, sha, seconds:, megabytes:)
        yield git
      end
    end

    def initialize(dir, protocol: "https")
      @dir, @protocol = dir, protocol
    end

    # With `largest`, a file that is larger is not even sent.
    def fetch(url, sha, seconds:, megabytes:, largest: LARGEST)
      done = system(ENVIRONMENT.merge("GIT_ALLOW_PROTOCOL" => @protocol), "timeout", "--kill-after=5", seconds.to_s, "git", "-C", @dir, "-c", "http.followRedirects=false", "-c", "fetch.fsckObjects=true",
        "-c", "credential.helper=", "fetch", "--quiet", "--no-tags", "--no-recurse-submodules", "--depth=1", *("--filter=blob:limit=#{largest}" if largest), "--end-of-options", url, sha,
        rlimit_fsize: megabytes * 1024 * 1024, out: File::NULL, err: File::NULL)
      Catalog.refuse "this computer has no `timeout` program, which bounds the fetch (README)" if done.nil?
      Catalog.refuse "repo: the pinned commit could not be fetched within #{seconds} seconds and #{megabytes} MB" unless done && commit?(sha)
    end

    # A commit of this repository's own remote, a pull request's included, into the checkout a job already has.
    def bring(sha)
      Catalog.refuse "git: not a commit" unless SHA.match?(sha.to_s)
      ask("fetch", "--quiet", "--no-tags", "--no-recurse-submodules", "origin", sha)
      commit?(sha) or Catalog.refuse("git: the commit could not be fetched")
    end

    def commit?(sha) = ask("cat-file", "-t", sha)&.strip == "commit"

    # Refuses what came of a repository when Brain would not take it all.
    def bounded
      sizes = run("cat-file", "--batch-all-objects", "--batch-check=%(objectsize)").split
      Catalog.refuse "repo: more than Brain takes of a repository: #{MAX_OBJECTS} files and folders, #{MAX_WHOLE / 1024 / 1024} MB in all" if sizes.size > MAX_OBJECTS || sizes.sum(&:to_i) > MAX_WHOLE
    end

    # The files under a folder of this catalog's, however deep, or nil when no such folder is there.
    def tree(sha, folder)
      return unless ask("cat-file", "-t", "#{sha}:#{folder}")&.strip == "tree"

      run("ls-tree", "-r", "-z", "--full-tree", "#{sha}:#{folder}").split("\0").map { item(it) }
    end

    def item_at(sha, path)
      run("ls-tree", "-z", "--full-tree", sha, "--", path).split("\0").map { item(it) }.find { it.path == path }
    end

    # The tree of a folder of an author's commit, or of its top, walked as Brain walks it; nil when no such folder is there.
    def folder(sha, path = nil)
      top = whole("commit", sha)[/\Atree (\h{40})\n/, 1]
      path.to_s.split("/").reduce(top) do |tree, part|
        entries(tree).find { |mode, name, _| mode == FOLDER && name == part }&.last or return
      end
    end

    # What an author's folder has, one at a time: [ mode, name, sha ], by the tree's own bytes, which are what Brain judges. `ls-tree` tidies
    # them: a mode git no longer writes reads there as today's, and an empty folder is not there at all.
    def entries(tree)
      return enum_for(:entries, tree) unless block_given?

      bytes, at = whole("tree", tree), 0
      while at < bytes.bytesize
        finish = bytes.index("\0".b, at)
        mode, name = bytes.byteslice(at, finish - at).split(" ", 2)
        Catalog.refuse "repo: a name longer than #{LONGEST_NAME} bytes" if [ name.bytesize, finish - at - FILE.bytesize - 1 ].max > LONGEST_NAME

        yield mode, readable(name), bytes.byteslice(finish + 1, 20).unpack1("H*")
        at = finish + 21
      end
    end

    # In bytes; nil for a file too large to have been sent.
    def size(sha) = ask("cat-file", "-s", sha)&.to_i
    def read(blob) = run("cat-file", "blob", blob)

    # The one commit both come from; none, or more than one, is a history made to confuse.
    def base_of(one, other)
      bases = ask("merge-base", "--all", one, other).to_s.split
      bases.first if bases.size == 1
    end

    # What a merge of the two would really be, as a tree: nil when it conflicts.
    def merged(one, other) = ask("merge-tree", "--write-tree", "--no-messages", one, other)&.strip

    # [ [ status, mode before, mode after, blob before, blob after, path ] ], with no rename guessed.
    def changes(from, to)
      run("diff-tree", "-r", "-z", "--raw", "--no-renames", "--full-index", "--no-commit-id", "--no-ext-diff", from, to).split("\0").each_slice(2).map do |facts, path|
        before, after, blob_before, blob_after, status = facts.delete_prefix(":").split
        [ status, before, after, blob_before, blob_after, readable(path) ]
      end
    end

    def ask(*arguments)
      out, _, status = Open3.capture3(ENVIRONMENT, "git", "-C", @dir, "-c", "core.quotePath=false", *arguments, binmode: true)
      out if status.success?
    end

    def run(*arguments) = ask(*arguments) || Catalog.refuse("git #{arguments.first}: could not be read")

    private
      def whole(kind, sha)
        Catalog.refuse "repo: a commit or a folder larger than #{MAX_OBJECT / 1024 / 1024} MB" unless size(sha)&.<= MAX_OBJECT
        run("cat-file", kind, sha)
      end

      def item(line)
        facts, path = line.split("\t", 2)
        Item.new(*facts.split, readable(path))
      end

      # A name of an author's choosing may be no text at all; it is then no name this catalog knows.
      def readable(path) = path.dup.force_encoding(Encoding::UTF_8).scrub("?")
  end
end
