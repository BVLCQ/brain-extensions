module Catalog
  # Whether an entry may be in the catalog. Two halves: whose it is, which asks nothing of the network, and what it points at.
  class Validation
    # `brain` is asked of the package too, last of all (Brain): nil where none is at hand.
    def initialize(pull, brain: nil, url: ->(repo) { repo }, protocol: "https")
      @pull, @brain, @url, @protocol = pull, brain, url, protocol
    end

    def run
      ownership
      package
      @pull.entry
    end

    def ownership
      entry = @pull.entry
      tree = @pull.tree
      Catalog.refuse "#{entry.name}: only a maintainer changes an official entry" if entry.official?
      Catalog.refuse "#{entry.name}: it was removed from the catalog; ask in an issue" if tree.removed.key?(entry.name)
      Names.judge(entry.name, tree.names)
      Catalog.refuse "author: the entry says #{entry.data["author"]}, and another account opened this pull request" unless
        entry.data["author_id"] == @pull.author_id && entry.data["author"].casecmp?(@pull.author.to_s)

      others = tree.community.reject { it.name == entry.name }
      if (before = @pull.before)
        Catalog.refuse "#{entry.name}: it is another author's" unless !before.official? && before.data["author_id"] == @pull.author_id
        Catalog.refuse "#{entry.name}: a new pin is a new version, above #{before.version}" unless entry.version > before.version
      elsif others.count { it.data["author_id"] == @pull.author_id } >= Entry::MAX_PER_AUTHOR
        Catalog.refuse "author: #{Entry::MAX_PER_AUTHOR} extensions at most for one author; ask in an issue"
      end
      title_taken(entry, tree.entries.reject { it.name == entry.name })
    end

    # The pinned commit is fetched and judged, and the entry must be what it gives, byte for byte.
    def package
      entry = @pull.entry
      Git.pinned(@url.(entry.data["repo"]), entry.data["sha"], protocol: @protocol) do |git|
        package = Package.read(git, entry.data["sha"], entry.data["subdir"])
        written = @pull.git.read(@pull.git.item_at(@pull.head, @pull.path).sha).force_encoding(Encoding::UTF_8)
        Catalog.refuse "#{@pull.path}: it is not what bin/entry writes of the pinned commit; run it again and commit the file as it is" unless written == Entry.render(entry.given, package)

        needed = needs(package.facts["asks"]["requires"])
        @brain&.judge(entry.name, package, needs: needed.transform_values { admitted(it) })
      end
    end

    private
      # The entries of the catalog it needs, and those they need, by name. What is nobody's no Brain has, and it could never be installed.
      def needs(names, found = {})
        (names - Names::OFFICIAL - found.keys).each do |name|
          found[name] = @pull.tree.community.find { it.name == name && it.name != @pull.entry.name && !@pull.tree.removed.key?(name) } or
            Catalog.refuse "requires: #{name} is not Brain's, nor another extension of the catalog"
          needs(found[name].data["asks"]["requires"], found)
        end
        found
      end

      def admitted(entry)
        Package.admitted(entry, url: @url, protocol: @protocol)
      rescue Refused => refused
        Catalog.refuse "requires: #{entry.name}: #{refused.message}"
      end

      def title_taken(entry, others)
        fold = ->(title) { Names.skeleton(title.unicode_normalize(:nfkd).gsub(/[^\p{L}\p{N}]/, "").downcase) }
        taken = others.find { fold.(it.data["title"]) == fold.(entry.data["title"].to_s) }
        Catalog.refuse "title: #{taken.name} has it already, or one that reads the same" if taken
      end
  end
end
