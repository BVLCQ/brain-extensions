# The catalog of Brain's extensions: how an entry is judged, and when a pull request merges by itself. Ruby's own library only.
module Catalog
  # What is wrong, in words its author can act on. Nothing else a file of an author's may cause ends a run in green.
  class Refused < StandardError; end

  def self.refuse(why) = raise(Refused, why)
end

require_relative "catalog/text"
require_relative "catalog/names"
require_relative "catalog/strict_yaml"
require_relative "catalog/git"
require_relative "catalog/package"
require_relative "catalog/brain"
require_relative "catalog/entry"
require_relative "catalog/removed_list"
require_relative "catalog/tree"
require_relative "catalog/pull"
require_relative "catalog/validation"
require_relative "catalog/merge_decision"
require_relative "catalog/github"
require_relative "catalog/weekly"
