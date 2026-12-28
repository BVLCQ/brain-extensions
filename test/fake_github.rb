# Loaded before bin/merge by merge_test.rb: GitHub's answers come from a file and what is sent to it goes to another, and the
# authors' repositories are one on this disk. The script itself is the real one.
require_relative "../lib/catalog"

Catalog::Github.prepend(Module.new do
  def over_https(verb, uri, body)
    answers = JSON.parse(File.read(ENV.fetch("FAKE_ANSWERS")))
    File.write(ENV.fetch("FAKE_SENT"), "#{JSON.generate([ verb, uri.path, body ])}\n", mode: "a") unless verb == :get
    [ 200, verb == :get ? answers.fetch(uri.path[%r{actions/runs|pulls}]) : { "merged" => true, "sha" => "c" * 40 } ]
  end
end)

Catalog::Git.singleton_class.prepend(Module.new do
  def pinned(_url, sha, **, &) = super(ENV.fetch("FAKE_AUTHOR"), sha, protocol: "file", &)
end)
