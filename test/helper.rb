require "minitest/autorun"
require "fileutils"
require "tmpdir"
require_relative "../lib/catalog"

# Two real repositories on this disk, the author's and the catalog's, made with git alone: no network and no GitHub.
class CatalogTest < Minitest::Test
  MARINA = { "login" => "marina-demo", "id" => 1001 }.freeze
  HEITOR = { "login" => "heitor-demo", "id" => 1002 }.freeze
  REPO = "https://github.com/marina-demo/encomendas".freeze
  PACKAGE = {
    "extension.yml" => <<~YAML, "commands.yml" => "listar:\n  kind: read\n", "locales/pt-BR.yml" => "encomendas:\n  name: Encomendas\n", "mcp/prompts/conferir.md" => "Confira as encomendas de hoje.\n"
      name: encomendas
      version: 1.0.0
      requires_brain: ">=3.0 <4"
      title: Encomendas do balcão
      summary: "Encomendas antecipadas: cliente, retirada e sinal pago."
      category: operations
      reads: [tasks, people.read]
      egress: [api.forno-demo.com]
      credential: api.forno-demo.com
      routines:
        - { name: conferir, in: auto_sync, command: listar }
      declarative:
        commands: [listar]
    YAML
  }.freeze

  def setup
    @root = Dir.mktmpdir("catalog")
    repository("author")
    @pin = package
    repository("catalog")
    @main = commit("catalog", { "README.md" => "x\n", "removed.yaml" => "format: 1\nremoved: []\n", "lib/catalog.rb" => "# code\n",
      "catalog/slack.yaml" => File.read(File.expand_path("../catalog/slack.yaml", __dir__)) })
  end

  def teardown = FileUtils.rm_rf(@root)

  def git(dir, *arguments, input: "")
    env = Catalog::Git::ENVIRONMENT.merge("GIT_AUTHOR_NAME" => "marina-demo", "GIT_AUTHOR_EMAIL" => "marina@forno.example", "GIT_COMMITTER_NAME" => "marina-demo", "GIT_COMMITTER_EMAIL" => "marina@forno.example")
    out, error, status = Open3.capture3(env, "git", "-C", File.join(@root, dir), *arguments, stdin_data: input)
    status.success? ? out.strip : raise("git #{arguments.join(" ")}: #{error}")
  end

  def repository(name)
    FileUtils.mkdir_p(File.join(@root, name))
    git(name, "init", "--quiet", "--bare", "-b", "main")
    git(name, "config", "core.ignoreCase", "false")
    git(name, "config", "uploadpack.allowAnySHA1InWant", "true")
    git(name, "config", "uploadpack.allowFilter", "true")
  end

  # A commit on top of `from`, or of the last one: each path with its text, nil to delete it, or [ mode, text ]. Made in the index alone, so
  # what this disk thinks of a link, of capitals or of an odd name changes nothing.
  def commit(name, files, from: @last&.fetch(name, nil))
    git(name, "read-tree", from || "--empty")
    lines = files.map do |path, content|
      next "0 #{"0" * 40}\t#{path}" if content.nil?

      mode, text = content.is_a?(Array) ? content : [ "100644", content ]
      "#{mode} #{mode == "160000" ? text : git(name, "hash-object", "-w", "--stdin", input: text)}\t#{path}"
    end
    git(name, "update-index", "-z", "--index-info", input: lines.map { "#{it}\0" }.join)
    sha = git(name, "commit-tree", git(name, "write-tree"), *(from ? [ "-p", from ] : []), "-m", "x")
    git(name, "update-ref", "refs/heads/main", sha)
    (@last ||= {})[name] = sha
  end

  def package(changes = {}, manifest: nil)
    files = PACKAGE.merge(changes)
    files["extension.yml"] = manifest.call(files["extension.yml"]) if manifest
    commit("author", files.to_h { |path, content| [ "extensao/#{path}", content ] })
  end

  def catalog = Catalog::Git.new(File.join(@root, "catalog"))
  def author_url = ->(_repo) { "file://#{File.join(@root, "author")}" }

  # What bin/entry writes for the pin.
  def written(pin = @pin, author: MARINA, repo: REPO, subdir: "extensao")
    given = { "author" => author["login"], "author_id" => author["id"], "repo" => repo, "sha" => pin, "subdir" => subdir }
    Catalog::Git.pinned(author_url.(repo), pin, protocol: "file") { Catalog::Entry.render(given, Catalog::Package.read(it, pin, subdir)) }
  end

  def pull(head, author: MARINA, main: @main) = Catalog::Pull.new(git: catalog, main:, head:, author: author["login"], author_id: author["id"])
  def validate(head, **) = Catalog::Validation.new(pull(head, **), url: author_url, protocol: "file").run
  def propose(text = written, path: "catalog/encomendas.yaml", from: @main) = commit("catalog", { path => text }, from:)

  # A Brain whose `extensions validate` counts the digest as Brain's does, writes what it was asked in `asked`, and refuses when `refusal` is there.
  def fake_brain
    dir = File.join(@root, "brain")
    FileUtils.mkdir_p(File.join(dir, "source/bin"))
    File.write(File.join(dir, "source/bin/brain"), <<~RUBY)
      require "digest"; require "json"
      files = Dir.glob("**/*.*", base: ARGV[2]).to_h { [ it, File.binread(File.join(ARGV[2], it)) ] }
      digest = Digest::SHA256.hexdigest(files.sort.flatten.map { "\#{it.bytesize}:\#{it}" }.join)
      File.write(#{File.join(dir, "asked").inspect}, JSON.generate("arguments" => ARGV, "environment" => ENV.keys, "modes" => files.keys.to_h { [ it, File.stat(File.join(ARGV[2], it)).mode.to_s(8) ] }))
      refusal = #{File.join(dir, "refusal").inspect}
      puts File.exist?(refusal) ? File.read(refusal) : JSON.generate("ok" => true, "data" => { "digest" => "sha256:\#{digest}" })
    RUBY
    dir
  end

  def in_environment(changes)
    before = changes.to_h { |name, _| [ name, ENV[name] ] }
    ENV.update(changes)
    yield
  ensure
    ENV.update(before)
  end

  def assert_refused(pattern, message = nil)
    assert_match pattern, assert_raises(*[ Catalog::Refused, message ].compact) { yield }.message, message
  end
end
