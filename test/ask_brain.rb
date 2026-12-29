# Run inside Brain itself by brain_rules_test.rb: ruby ask_brain.rb <Brain's files> <questions> <answers>. It says its rules as they are
# loaded, and what it makes of each package and of the row index.json would have of it.
source, questions, answers = ARGV
ENV.update("RAILS_ENV" => "production", "BRAIN_CORE_ONLY" => "1", "BRAIN_DATA_DIR" => File.dirname(answers), "BOOTSNAP_CACHE_DIR" => File.join(File.dirname(answers), "cache"), "SECRET_KEY_BASE" => "x" * 64)
require File.join(source, "config/environment")

declarative = Brain::Extensions::Declarative
manifest, files, package, publishable = Brain::Extensions::Manifest, declarative::Files, declarative::Package, declarative::Publishable
index, commit = Extension::Catalog::Index, Extension::Commit
plain = ->(value) { value.is_a?(Regexp) ? [ value.source, value.options ] : value }

rules = {
  "LAYOUT" => files::LAYOUT, "MAX_FILES" => files::MAX_FILES, "MAX_BYTES" => files::MAX_BYTES, "MAX_FILE" => files::MAX_FILE_BYTES, "LIMITS" => files::LIMITS, "MAX_TEMPLATE" => declarative::Template::MAX_BYTES,
  "BESIDE" => commit::BESIDE, "MAX_FETCHED" => commit::MAX_BYTES, "MAX_OBJECTS" => commit::Pack::MAX_OBJECTS, "MAX_WHOLE" => commit::Pack::MAX_WHOLE, "LARGEST" => commit::Wire::LARGEST,
  "KEYS" => package::KEYS, "READS" => package::READS, "NEVER" => package::NEVER, "SCOPE" => package::SCOPE, "TITLE_MAX" => package::TITLE_MAX, "SUMMARY_MAX" => package::TEXT_MAX, "LIST_MAX" => package::LIST_MAX, "HOSTS_MAX" => package::HOSTS_MAX,
  "NAME" => manifest::NAME, "CAPABILITY" => manifest::CAPABILITY, "HOST" => manifest::HOST, "CATEGORIES" => manifest::CATEGORIES, "ROUTINE_KEYS" => [ *manifest::ROUTINE_FIELDS, "command" ], "ROUTINE_INS" => manifest::ROUTINE_INS, "PART" => declarative::Part::NAME,
  "VERSION" => publishable::VERSION, "RANGE_MAX" => publishable::RANGE_MAX, "WORD_MAX" => publishable::WORD_MAX, "UNSEEN" => publishable::UNSEEN, "PRIVATE" => publishable::PRIVATE.values, "CLAIMS" => publishable::CLAIMS, "RESERVED" => publishable::RESERVED, "OURS" => publishable::OURS,
  "MARKS" => declarative::MARKS, "ALPHABETS" => declarative::ALPHABETS, "MAX_DEPTH" => declarative::StrictYaml::MAX_DEPTH, "MAX_NODES" => declarative::StrictYaml::MAX_NODES,
  "REASON_MAX" => Extension::Catalog::RemovedList::REASON_MAX, "asks" => index.said_by(Brain::Extensions.registry.package("reports"))["asks"].keys
}.transform_values { |value| value.is_a?(Array) ? value.map(&plain) : plain.(value) }

judged = JSON.parse(File.read(questions)).map do |question|
  verdict = declarative::Check.call(question["folder"])
  entry = index.parse(JSON.generate("format" => 1, "entries" => [ question["row"] ].compact)).first
  { "refusal" => verdict.refusal, "digest" => verdict.package&.digest, "listed" => !entry.nil?, "says" => !!(entry && verdict.package && index.says?(entry, verdict.package)) }
end

officials = Brain::Extensions.registry.manifests.to_h { [ it.name, [ it.title, it.summary, it.category ] ] }
File.write(answers, JSON.generate("rules" => rules, "judged" => judged, "officials" => officials))
