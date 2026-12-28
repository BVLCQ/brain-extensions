module Catalog
  # Text that others wrote, as it may be shown or printed.
  module Text
    # What would end the quotation Brain puts it in, and what nobody sees or that turns a line around.
    MARKS = /["“”„‟«»＂]/
    UNSEEN = /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Co}\p{Cn}\u115F\u1160\u3164\uFFA0\u2800\u034F\u{FE00}-\u{FE0F}\u{E0100}-\u{E01EF}]/
    SCRIPTS = %w[ Latin Greek Cyrillic Armenian Hebrew Arabic Han Hiragana Katakana Hangul Cherokee ].map { /\p{#{it}}/ }

    # What no public package may carry (docs/schema.md). A guard against a slip, not against who hides it.
    PRIVATE = {
      "a private key" => /-----BEGIN [A-Z ]*PRIVATE KEY-----/,
      "a token" => /\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_\w{30,}|sk-[A-Za-z0-9_-]{24,}|xox[abprs]-[A-Za-z0-9-]{10,}|AKIA[0-9A-Z]{16}|AIza[\w-]{35})/,
      "an e-mail address" => /[\w.+-]+@(?!(?:[\w-]+\.)*(?:example|test|invalid)\b)(?:[\w-]+\.)+[a-z]{2,}\b/i,
      "a CPF" => /(?<!\d)\d{3}\.\d{3}\.\d{3}-\d{2}(?!\d)/
    }.freeze

    module_function

    def line?(text, max)
      text.is_a?(String) && text.valid_encoding? && !text.strip.empty? && text.length <= max && !text.match?(UNSEEN) && !text.match?(MARKS)
    end

    def mixed?(text) = SCRIPTS.count { text.match?(it) } > 1

    def private_in(text) = PRIVATE.find { |_, pattern| text.match?(pattern) }&.first

    # For a log: one short line, with nothing GitHub Actions would take as a command of its own: `::set-output` at the start of a
    # line, `##[set-output]` anywhere in it.
    def quote(text)
      text = text.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?").gsub(/[^\p{L}\p{N}\p{P}\p{S} ]/, "?").gsub(/:{2,}/) { it.chars.join(" ") }.gsub("##[", "## [")
      text.length > 80 ? "#{text[0, 80]}…" : text
    end
  end
end
