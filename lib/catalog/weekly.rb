module Catalog
  class Weekly
    def initialize(entries, url: ->(repo) { repo }, protocol: "https")
      @entries, @url, @protocol = entries, url, protocol
    end

    # { name => why }
    def dead
      @entries.filter_map do |entry|
        Git.pinned(@url.(entry.data["repo"]), entry.data["sha"], protocol: @protocol) do |git|
          Catalog.refuse "the package is not the one admitted" unless Package.read(git, entry.data["sha"], entry.data["subdir"]).digest == entry.data["digest"]
        end
        nil
      rescue Refused => refused
        [ entry.name, refused.message ]
      end.to_h
    end
  end
end
