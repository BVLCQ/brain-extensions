# Brain extensions

The catalog of extensions for [Brain](https://github.com/BVLCQ/Brain), a second brain for professional work that runs on its owner's
computer. This repository holds no extension's code. It holds one small file per extension, which says where the extension is and
at which exact commit.

| | |
|---|---|
| `catalog/<name>.yaml` | one entry per extension ([the fields](docs/schema.md)) |
| `removed.yaml` | the extensions taken out. Every Brain that has one turns it off at its next daily look, and says why |
| `docs/threats.md` | how a pull request could cheat, and what stops it |
| branch `index` | `index.json`, made from the entries; what Brain reads |

## Publish your extension

You need a **declarative** extension: a folder of text files (`extension.yml`, `records.yml`, `commands.yml`, `screens.yml`,
`locales/pt-BR.yml`, skills in `mcp/prompts/`, templates in `templates/`). An extension that carries code is not accepted here.

1. Put the package in a **public repository of your own account**, at its top or in a folder of its own. At the top it may have beside it a
   `README` and a `LICENSE` (bare, `.md` or `.txt`) and git's own files (`.gitignore`, `.gitattributes`): Brain passes over them and never installs
   them. Nothing else goes there, a `.github` folder and a file manager's `.DS_Store` included. A folder of its own holds the package and
   nothing else, and the rest of the repository is not looked at. Commit and push.

   Where you have Brain, `brain extensions validate <folder>` says what is wrong before you publish, by the rules that hold here. It judges a
   folder of your computer, so ask it of one with the package alone: a README beside it is refused there. What it cannot tell is whether the name
   and the title are free, or read like another's.
2. Fork this repository, clone your fork, and write your entry. It needs Ruby 4.0, with no gem, git, and the `timeout` program (Linux has it;
   on a Mac without it, `brew install coreutils` and put its `gnubin` folder in your `PATH`):

   ```sh
   bin/entry https://github.com/marina-demo/encomendas 0123456789abcdef0123456789abcdef01234567 extensao
   ```

   The last word is the package's folder, or `.` when it is at the top.

   It fetches that commit, judges the package, and writes `catalog/encomendas.yaml`. Do not edit the file: what it says about your
   extension (its title, what it reads, which hosts it reaches, where it puts a button) is read from the package, and a change by hand is refused.
3. Commit that one file and open a pull request.

**When the check is green the pull request merges by itself; nobody approves it.** When it is red, the
log of the job `entry` says what to fix; where it says "Brain refuses it", the words are Brain's own. If this is your first contribution on GitHub, the check waits until a maintainer lets it start.

### Publish a new version

Raise `version` in your `extension.yml`, push, run `bin/entry` with the new commit, and open a pull request with the changed file. A
new commit is always a new version. Nobody's extension updates by itself: each person sees the new version and decides.

### What is refused

- a pull request that touches anything but one entry, or that deletes or renames one;
- a repository of another account, an organization's included, and an update by anyone but the entry's author;
- the name or the title of an official extension or of another one, and what reads like it: for an official name, one letter of difference is
  not enough;
- a package with code, links, programs, hidden characters, tokens, keys, e-mail addresses or CPF numbers;
- a manifest that asks for `notes`, `one_to_ones` or `private`, or for a host written in numbers;
- a package Brain itself would not load, whatever the reason: the check runs `brain extensions validate` on it;
- a package that needs (`requires`) an extension that is neither Brain's own nor in the catalog: publish that one first;
- a repository Brain would not read: more than 32 MB, or 50,000 files and folders, at that commit;
- an entry that asks for so much that it takes more than 4,000 bytes of the index;
- more than 20 extensions of one author.

Being in the catalog is not a recommendation. The check proves where the package comes from and what it declares, not that it is good.
Before it installs one, Brain shows the person what it asks for.

### Leave the catalog, move to another account, report a problem

Open an issue. A maintainer does these by hand. For an extension that does harm, say what you saw and at which commit.

## The official extensions

They are listed here with `tier: official`, so their names are taken, and they come inside Brain's own release: they have no pin and
are not installed from this catalog.

## For maintainers

- **Remove an extension at once:** add its name and a reason to `removed.yaml` on `main`. The reason is one line of Brazilian
  Portuguese, shown to every person who has it. Brain reads the file from `main`, so it works even if everything else here is broken.
  Taking the name out of the list lets people turn it on again; it never comes back on by itself.

  ```yaml
  format: 1
  removed:
    - name: encomendas
      reason: "mandava os pedidos para um endereço que não declarava"
  ```
  A removed author can come back under another name. Block the account too: on its profile, *Block or Report* › *Block user*. It can then
  open no pull request here. Nothing stops the person from making another account.
- **Stop one pull request from merging:** give it the label `hold`. Taking the label off starts nothing: open the pull request's last
  `validate` run and press *Re-run all jobs*, and it merges when that ends green.
- **Stop every merge:** Actions › `merge` › `⋯` › *Disable workflow*. Pull requests are still checked and stay open. After *Enable workflow*,
  re-run `validate` on each one that should merge.
- **Weekly check:** a red run of `weekly` names the entries whose commit is gone. It removes nothing. GitHub turns a schedule off after
  60 days with no activity in the repository; press *Enable workflow* on its page if that happens.
- **Follow Brain:** the rules on files and on the manifest are written again here, in Ruby with no gem, and all of Brain's rules are asked of Brain
  itself, at the commit in `brain.json`. When `weekly`'s job `brain` is red, Brain changed a file those rules came from. Read what changed at the
  address it prints, carry it over to `lib/catalog`, run `bin/follow-brain pin`, and open a pull request: the job `suite` then holds each
  rule here against that Brain. Move the pin also when Brain lets packages do something new, or their check goes on refusing it.
- **Change the code here:** use a branch of this repository. The job `suite` must be green, and you merge by hand.

### The repository's settings

Entries merge with no person looking, so these settings are part of what keeps that safe. Make them in this order.

1. **Create the repository private, with Actions disabled** (Settings › Actions › General › Actions permissions), and only then push `main`.
   `merge.yml` works from the moment `main` is public with Actions on.
2. **Settings › Actions › General:**
   - *Allow BVLCQ, and select non-BVLCQ, actions and reusable workflows*, with *Allow actions created by GitHub* alone, and *Require actions to
     be pinned to a full-length commit SHA*. Only `actions/checkout` is used.
   - Approval for running fork pull request workflows: *Require approval for first-time contributors who are new to GitHub*. GitHub's own
     choice holds everybody's first pull request until a person lets it run, and here nobody approves. This is the loosest there is.
   - Workflow permissions: the restricted one, which only reads. Each job here asks for what it needs.
   - *Allow GitHub Actions to create and approve pull requests*: off.
3. **No secrets and no collaborators.** In Settings › General › Pull Requests, *Allow squash merging* alone. Create the label `hold`. The account
   that owns this repository signs in with two factors: who writes on `main` decides what every Brain turns off.
4. **Make it public, with Actions still disabled.** On a free account a ruleset needs a public repository.
5. **A ruleset on `main` alone** (Settings › Rules › Rulesets, *Active*): *Restrict deletions* and *Block force pushes*. GitHub locks the
   repository for some seconds as it becomes public, and refuses the ruleset meanwhile: try again until it is there. Do not require a pull
   request, so that `removed.yaml` can change at once. Do not cover the branch `index`, which is replaced whole each time.
6. **Enable Actions with the choices of step 2, read them again on the page, and run `index` by hand** (Actions › `index` › *Run workflow*). The
   branch `index` must then hold `index.json`.

So it was made on 2026-12-28, with *Secret scanning* and its *Push protection* on as well.

A branch of this repository is a maintainer's: it is checked, and never merged by itself, an entry in it included. A person merges it.

```sh
bin/test                 # the suite, with no network and no GitHub; it skips the tests that need Brain
bin/check-tree           # judges the catalog as committed
bin/follow-brain check   # whether Brain changed a file whose rules are here

export BRAIN_DIR=/tmp/brain-of-the-catalog
bin/fetch-brain          # brings Brain and its gems there, and then
bin/test                 # is the whole suite
```
