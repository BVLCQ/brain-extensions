module Catalog
  class Weekly
    def initialize(entries, url: ->(repo) { repo }, protocol: "https")
      @entries, @url, @protocol = entries, url, protocol
    end

    # { name => why }
    def dead
      @entries.filter_map do |entry|
        Package.admitted(entry, url: @url, protocol: @protocol)
        nil
      rescue Refused => refused
        [ entry.name, refused.message ]
      end.to_h
    end
  end
end
