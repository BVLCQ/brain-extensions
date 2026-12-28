require "json"

module Catalog
  # The catalog itself at one commit: its entries and its removed list, read from git's objects.
  class Tree
    INDEX_MAX = 4_000_000

    def initialize(git, sha)
      @git, @sha = git, sha
    end

    def entries
      @entries ||= (@git.tree(@sha, "catalog") || []).map do |item|
        path = "catalog/#{item.path}"
        Catalog.refuse "#{Text.quote(path)}: not a plain file" unless item.file?
        Entry.parse(@git.read(item.sha), path:)
      end
    end

    def removed
      @removed ||= begin
        item = @git.item_at(@sha, RemovedList::FILE)
        Catalog.refuse "#{RemovedList::FILE}: missing, or not a plain file" unless item&.file?
        RemovedList.parse(@git.read(item.sha))
      end
    end

    def community = entries.reject(&:official?)
    def names = entries.map(&:name) | removed.keys

    # What Brain reads to say what exists: the community's, none that was removed, in the order of their names. The same tree gives
    # the same bytes.
    def index
      rows = community.reject { removed.key?(it.name) }.sort_by(&:name).map(&:row)
      JSON.generate({ "format" => 1, "entries" => rows }).tap { |text| Catalog.refuse "index.json: larger than Brain reads" if text.bytesize > INDEX_MAX }
    end
  end
end
