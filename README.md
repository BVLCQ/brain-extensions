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

1. Put the package in a folder of its own in a **public repository of your own account**. The folder holds the package and nothing
   else: a README goes beside the folder, not in it. Commit and push.
2. Fork this repository, clone your fork, and write your entry. It needs Ruby 4.0, with no gem, git, and the `timeout` program (Linux has it;
   on a Mac without it, `brew install coreutils` and put its `gnubin` folder in your `PATH`):

   ```sh
   bin/entry https://github.com/marina-demo/encomendas 0123456789abcdef0123456789abcdef01234567 extensao
   ```

   It fetches that commit, judges the package, and writes `catalog/encomendas.yaml`. Do not edit the file: what it says about your
   extension (its title, what it reads, which hosts it reaches) is read from the package, and a change by hand is refused.
3. Commit that one file and open a pull request.

**When the check is green the pull request merges by itself; nobody approves it.** When it is red, the
log of the job `entry` says what to fix. If this is your first contribution on GitHub, the check waits until a maintainer lets it start.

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
4. **A ruleset on `main` alone** (Settings › Rules › Rulesets, *Active*): *Restrict deletions* and *Block force pushes*. Do not require a pull
   request, so that `removed.yaml` can change at once. Do not cover the branch `index`, which is replaced whole each time.
5. **Make it public, enable Actions, and run `index` by hand** (Actions › `index` › *Run workflow*). The branch `index` must then hold `index.json`.

Before the first pull request, read steps 2 and 4 again on the page. GitHub's documentation does not say whether all of them can be made
while the repository is private on a free account, or with Actions disabled:

- it describes the approval of step 2 for public repositories only;
- it lists protected branches in private repositories as a feature of the paid plan, and says nothing of rulesets;
- it says that push rulesets are turned off when a repository becomes public, and nothing of the branch ruleset of step 4;
- choosing which actions are allowed may itself turn Actions on. While the repository is private that does no harm: no stranger can open a
  pull request.

What cannot be made before is made right after the repository becomes public, and before Actions is on. If a setting only shows with Actions
on, turn it on, make the setting at once, and check that no pull request was opened meanwhile.

```sh
bin/test        # the whole suite, with no network and no GitHub
bin/check-tree  # judges the catalog as committed
```
