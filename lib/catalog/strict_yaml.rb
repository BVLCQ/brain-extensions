require "psych"
require "set"

module Catalog
  # YAML as plain data, or refused, by the rules Brain itself reads a package with: no alias, anchor, tag, merge, repeated key or
  # second document, and a bound on the depth and on the count. The events are judged before any value is built.
  class StrictYaml < Psych::Handler
    MAX_DEPTH = 16
    MAX_NODES = 5_000

    def self.load(text, file:, max_bytes: 65_536, max_nodes: MAX_NODES)
      Catalog.refuse "#{file}: larger than #{max_bytes / 1024} KB" if text.bytesize > max_bytes
      text = text.dup.force_encoding(Encoding::UTF_8)
      Catalog.refuse "#{file}: not UTF-8" unless text.valid_encoding?

      Psych::Parser.new(new(file, max_nodes)).parse(text)
      Psych.safe_load(text, aliases: false).tap { plain(it, file) }
    rescue Psych::Exception
      Catalog.refuse "#{file}: not YAML this catalog reads"
    end

    def self.plain(value, file)
      case value
      when Hash
        Catalog.refuse "#{file}: a key that is not text" unless value.keys.all?(String)
        value.each_value { plain(it, file) }
      when Array then value.each { plain(it, file) }
      when Float then Catalog.refuse "#{file}: a number that is not one" unless value.finite?
      end
    end
    private_class_method :plain

    def initialize(file, max_nodes)
      super()
      @file, @max_nodes, @open, @nodes, @documents = file, max_nodes, [], 0, 0
    end

    def start_document(*) = ((@documents += 1) > 1 and refuse("a second document"))
    def alias(_anchor) = refuse("an alias")
    def scalar(value, anchor, tag, *) = node(anchor, tag, value)

    def start_mapping(anchor, tag, *)
      node(anchor, tag)
      open({ keys: Set.new, at_key: true })
    end

    def start_sequence(anchor, tag, *)
      node(anchor, tag)
      open(nil)
    end

    def end_mapping = @open.pop
    def end_sequence = @open.pop

    private
      def node(anchor, tag, key = nil)
        refuse "an anchor" if anchor
        refuse "a tag" if tag
        refuse "too much in it" if (@nodes += 1) > @max_nodes
        return unless (mapping = @open.last)

        if mapping[:at_key]
          refuse "a key that is not text" if key.nil? || key == "<<"
          refuse "a repeated key, #{Text.quote(key)}" unless mapping[:keys].add?(key)
        end
        mapping[:at_key] = !mapping[:at_key]
      end

      def open(collection)
        @open.push(collection)
        refuse "too deep" if @open.size > MAX_DEPTH
      end

      def refuse(why) = Catalog.refuse("#{@file}: #{why}")
  end
end
