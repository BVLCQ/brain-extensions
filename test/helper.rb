require "minitest/autorun"
require "fileutils"
require "tmpdir"
require_relative "../lib/catalog"

# Two real repositories on this disk, the author's and the catalog's, made with git alone: no network and no GitHub.
class CatalogTest < Minitest::Test
  MARINA = { "login" => "marina-demo", "id" => 1001 }.freeze
  HEITOR = { "login" => "heitor-demo", "id" => 1002 }.freeze
  # The two repositories of a pull request, as GitHub's API gives them.
  CATALOG, FORK = { "id" => 1 }.freeze, { "id" => 2 }.freeze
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

  # A commit of the author's with its trees written byte by byte, where `commit` has git tidy them: a text is a file, a hash a folder, and
  # [ mode, either ] one of that mode.
  def raw_commit(files, message: "x") = git("author", "commit-tree", raw_tree(files), input: message)

  def raw_tree(files)
    rows = files.map do |name, content|
      mode, content = content.is_a?(Array) ? content : [ content.is_a?(Hash) ? "40000" : "100644", content ]
      sha = content.is_a?(Hash) ? raw_tree(content) : raw_object("blob", content)
      [ content.is_a?(Hash) ? "#{name}/" : name, "#{mode} #{name}\0".b + [ sha ].pack("H*") ]
    end
    raw_object("tree", rows.sort.map(&:last).join.b)
  end

  def raw_object(kind, bytes) = (@raw ||= {})[[ kind, bytes ]] ||= git("author", "hash-object", "-t", kind, "-w", "--literally", "--stdin", input: bytes)

  # Repositories whose files are sound, and that git shows as if their trees were too: { what => [ commit, folder, whether Brain takes it ] }.
  def odd_repositories
    whole = PACKAGE.merge("mcp/prompts/conferir.md" => "---\nname: conferir\n---\nConfira.\n").each_with_object({}) do |(path, text), tree|
      *folders, name = path.split("/")
      folders.reduce(tree) { |inside, folder| inside[folder] ||= {} }[name] = text
    end
    inside = ->(more, **beside) { [ raw_commit({ "extensao" => whole.merge(more), **beside.transform_keys(&:to_s) }), "extensao" ] }
    top = ->(more) { [ raw_commit(whole.merge(more)), "." ] }
    aside = ->(more) { [ raw_commit({ "extensao" => whole }.merge(more)), "extensao" ] }
    {
      "an empty folder" => [ *inside.({ "docs" => {} }), false ], "an empty folder inside one" => [ *inside.({ "templates" => { "velhos" => {} } }), false ], "a folder of its own, empty" => [ *inside.({ "templates" => {} }), true ],
      "a file the group writes" => [ *inside.({ "extension.yml" => [ "100664", whole["extension.yml"] ] }), false ], "a folder of an old mode" => [ *inside.({ "mcp" => [ "040000", whole["mcp"] ] }), false ],
      "an empty .github at the top" => [ *top.({ ".github" => {} }), false ], "a README the group writes" => [ *top.({ "README.md" => [ "100664", "x" ] }), false ], "a README" => [ *top.({ "README.md" => "x" }), true ],
      "all of it beside the package" => [ *aside.({ ".github" => {}, "docs" => {}, "README.md" => [ "100664", "x" ] }), true ], "a way there of an old mode" => [ raw_commit({ "extensao" => [ "040000", whole ] }), "extensao", false ],
      "a name too long on the way" => [ *aside.({ "a" * 256 => "x" }), false ], "a name too long past it" => [ *aside.({ "z" * 256 => "x" }), true ], "a commit too long" => [ raw_commit({ "extensao" => whole }, message: "x" * 2_100_000), "extensao", false ]
    }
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
      warn "::error::what Brain grumbles"
      digest = Digest::SHA256.hexdigest(files.sort.flatten.map { "\#{it.bytesize}:\#{it}" }.join)
      File.write(#{File.join(dir, "asked").inspect}, JSON.generate("arguments" => ARGV, "environment" => ENV.keys, "modes" => files.keys.to_h { [ it, File.stat(File.join(ARGV[2], it)).mode.to_s(8) ] }))
      refusal = #{File.join(dir, "refusal").inspect}
      puts File.exist?(refusal) ? File.read(refusal) : JSON.generate("ok" => true, "data" => { "digest" => "sha256:\#{digest}", "missing" => [] })
    RUBY
    dir
  end

  # What a workflow has checked out: `main`, with that commit there to be fetched.
  def job(head)
    job = File.join(@root, "job")
    FileUtils.rm_rf(job)
    git("catalog", "update-ref", "refs/heads/main", @main)
    git("catalog", "update-ref", "refs/pull/7/head", head)
    git(".", "clone", "--quiet", "--no-local", "-b", "main", "file://#{File.join(@root, "catalog")}", job)
    job
  end

  # A script of bin/ itself, with what is outside this disk made up (fake_github.rb): all it printed, and how it ended.
  def script(name, *arguments, chdir: @root, **environment)
    out, status = Open3.capture2e({ "FAKE_AUTHOR" => author_url.(nil) }.merge(environment.transform_keys(&:to_s)), RbConfig.ruby, "-r", File.expand_path("fake_github.rb", __dir__), File.expand_path("../bin/#{name}", __dir__), *arguments, chdir:)
    [ out.force_encoding("UTF-8"), status ]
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
