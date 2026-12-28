module Catalog
  # `removed.yaml`, the kill switch: every Brain that has one of these turns it off, and says why, at its next daily look. Written by a
  # maintainer alone. Judged harder than Brain reads it, since a mistake here is everybody's.
  module RemovedList
    FILE = "removed.yaml"
    REASON_MAX = 200
    MAX = 5_000

    # { name => reason }
    def self.parse(text)
      document = StrictYaml.load(text, file: FILE, max_bytes: 400_000, max_nodes: 50_000)
      Catalog.refuse "#{FILE}: `format: 1` and `removed:`, a list, and nothing else" unless document.is_a?(Hash) && document.keys.sort == %w[ format removed ] && document["format"] == 1 && document["removed"].is_a?(Array)

      items = document["removed"]
      Catalog.refuse "#{FILE}: more than #{MAX} names" if items.size > MAX
      items.each { judge(it) }
      names = items.map { it["name"] }
      Catalog.refuse "#{FILE}: #{names.tally.key(2)} is there twice" if names.uniq.size < names.size
      items.to_h { it.values_at("name", "reason") }
    end

    def self.judge(item)
      Catalog.refuse "#{FILE}: each item is a name and a reason, and nothing else" unless item.is_a?(Hash) && item.keys.sort == %w[ name reason ]
      name, reason = item.values_at("name", "reason")
      Catalog.refuse "#{FILE}: #{Text.quote(name)} is not an extension's name" unless name.is_a?(String) && Names::SHAPE.match?(name)
      Catalog.refuse "#{FILE}: #{name} is official, and leaves by a release of Brain's" if Names::OFFICIAL.include?(name)
      Catalog.refuse "#{FILE}: #{name}: the reason is one line of PT-BR, up to #{REASON_MAX} characters, with no quotation mark" unless Text.line?(reason, REASON_MAX)
      Catalog.refuse "#{FILE}: #{name}: the reason seems to carry #{Text.private_in(reason)}" if Text.private_in(reason)
    end
    private_class_method :judge
  end
end
