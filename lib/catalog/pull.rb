module Catalog
  # What a pull request would really change on `main`, by git's own account and never by what the pull request says.
  class Pull
    attr_reader :git, :main, :head, :author, :author_id

    # `author` and `author_id` are GitHub's word on who opened it.
    def initialize(git:, main:, head:, author:, author_id:)
      Catalog.refuse "pull request: the commits are not whole" unless [ main, head ].all? { it.is_a?(String) && Git::SHA.match?(it) }
      @git, @main, @head, @author, @author_id = git, main, head, author, author_id
    end

    # The one entry it adds or changes, or a refusal.
    def entry
      @entry ||= begin
        base = git.base_of(main, head) or Catalog.refuse("pull request: its history does not come from this catalog's")
        change = only(git.changes(base, head))
        merged = git.merged(main, head) or Catalog.refuse("pull request: it conflicts with the catalog; update your branch")
        # The merge is what lands. A change of the same file on both sides would land a mixture nobody has judged.
        Catalog.refuse "pull request: the catalog moved under this entry; update your branch" unless only(git.changes(main, merged)) == change

        judge(*change)
      end
    end

    def before = @before ||= git.item_at(main, path).then { it && Entry.parse(git.read(it.sha), path:) }
    def path = "catalog/#{entry.name}.yaml"
    def tree = @tree ||= Tree.new(git, main)

    private
      def only(changes)
        Catalog.refuse "pull request: it must change exactly one file, catalog/<name>.yaml, and it changes #{changes.size}" unless changes.size == 1
        changes.first
      end

      def judge(status, mode_before, mode_after, _, blob, path)
        Catalog.refuse "pull request: #{Text.quote(path)} is not an entry, catalog/<name>.yaml" unless Entry::PATH.match?(path)
        Catalog.refuse "pull request: an entry is added or changed, never deleted; ask in an issue" unless %w[ A M ].include?(status)
        Catalog.refuse "pull request: the entry is not a plain file" unless mode_after == "100644" && [ "000000", "100644" ].include?(mode_before)

        Catalog.refuse "pull request: the entry is larger than #{Entry::MAX_BYTES / 1024} KB" unless git.size(blob)&.<= Entry::MAX_BYTES

        Entry.parse(git.read(blob), path:)
      end
  end
end
