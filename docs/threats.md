# How a pull request could cheat, and what stops it

A pull request merges with no person looking. So the question for each step is what the author controls, and what a mistake there
would give them. The decision is `lib/catalog/merge_decision.rb`. The first column says which file of `test/` tries the row: **D**
`merge_decision_test`, **M** `merge_test`, **E** `entry_test`, **P** `package_test`, **B** `brain_test`, **W** `workflows_test`,
**S** `scripts_test`, **R** `brain_rules_test`, which needs Brain.

## The three steps

| Step | Whose code | On what | Token |
|---|---|---|---|
| `validate.yml` on `pull_request` | the workflow file may be the author's | the author's commit | reads only, no secret |
| `merge.yml`, job `check`, on `workflow_run` | `main`'s | the same commit, judged again whole | reads only |
| `merge.yml`, job `merge` | `main`'s | the same commit, judged again whole, then GitHub is asked to merge it | writes |

The author may change the first step and make it green. It buys nothing: the second judges everything again from `main`. The
third runs only on the second's yes, and does not trust it either: it judges the whole entry itself, on the commit it merges. The first is
there to tell the author what is wrong and to start the others, and the second so that what is refused never meets a token that writes.

One thing the third takes from the second: what Brain itself says of the package. Brain comes with gems, and none of them runs beside a token
that writes. So whoever could cheat the second job from inside would get in a package that Brain does not load, and nothing else: the third
judges by itself whose it is, where it points and what it asks for.

## The threats

| | The attempt | The answer |
|---|---|---|
| D M | Push again after the check passed | The run's commit must be the pull request's head, and GitHub is asked to merge that commit only (`sha`): one that moved gives 409 |
| D | Change a workflow, the code or `removed.yaml` too | Exactly one file may change, and it must be `catalog/<name>.yaml` |
| D | Add a workflow called `validate` that is always green | The run must be of the file `.github/workflows/validate.yml`, on `pull_request`; and all is judged again |
| D | Rename or delete an entry | Only an addition or a change is taken. Renames are not guessed: one is a deletion and an addition, two changes |
| D | Make the entry a link, a program or a submodule | Its mode must be `100644`, read from git's objects and not from GitHub's file API, which follows links |
| D | Hide a change in the history: old base, merge commit, no common history | What is judged is the tree git makes of `main` and the commit. It must differ from `main` in that one file, with the very content that was judged |
| D | Change an entry that `main` changed meanwhile, so that the merge mixes both | The change against `main` must be the change against the base; otherwise "update your branch" |
| E | Huge or malformed YAML: aliases, anchors, tags, merges, repeated keys, depth, a second document | The size first, before the file is read; then the parser's events are judged before any value is built. The file must also be what `bin/entry` writes, byte for byte |
| D E M | Say in the entry less than the package asks for | Everything below the pin is read from the package and compared |
| D E | Take an official name or title | The names are in the code; the titles are compared without marks, accents or capitals, and with the letters that look alike as one |
| D E | A name that reads like another's (`s1ack`, `jiras`, `encom_endas`) | Letters that look alike are one, `_` does not count, and for an official one letter of difference is not enough |
| D M | Open the pull request for somebody else's extension | `author_id` must be the account that opened it, and the repository must be that account's |
| D | Take over an abandoned login and update its extension | The account's number is compared, not the login |
| D | Put back an extension that was removed | A removed name is refused |
| D | Update to a lower version, or new content under the same version | The version must go up |
| D W | Words in the title or text of the pull request that a shell or GitHub would act on | They are never read. The merge commit's title is made from the judged name and version. No `run:` has a `${{ }}` in it |
| D | A pull request for another branch, a draft, a closed one, one held | Each is refused |
| D M | One from a branch of this repository, which `validate` judges less, since a person merges it | It waits for that person. GitHub's number of the repository it comes from must not be this one's, and the job that writes asks too |
| D E | Fill the catalog, or its index | 20 extensions for one author, and 4,000 bytes of the index for each |
| M | The same commit in two pull requests | Each is judged by itself. The one that is not the author's stays open |
| W | `pull_request_target`, or a comment that starts a job | No workflow has them (`test/workflows_test.rb`) |
| P | A package that attacks the job: hooks, filters, links, submodules, a repository of many GB | Nothing is checked out. Git runs with no configuration, no prompt, no token, `https` only and no redirect; two minutes, 32 MB and 50,000 objects at most, which is what Brain takes |
| P | Hide something behind a name that is passed over at a repository's top (a `README` that is a link or a program, `.github/workflows`, a `README.md` inside the package) | Only plain files by those very names, at the top alone. They are never read, and Brain does not install them |
| P R | A tree git shows as sound and Brain refuses: an empty folder, a file of mode `100664`, a name or a folder too long | An author's folders are read by their own bytes, as Brain reads them, and never by `ls-tree`, which leaves the first out and shows the second as `100644`. Both are asked of the same repositories |
| D R | Need an extension nobody has, so that Brain leaves its last checks out (`validate` says yes and names what is missing) | What it needs must be Brain's own or in the catalog, not removed, and so on down. Brain is then asked again with those loaded, for the version of Brain and all else |
| E D | Keep silent about a button on a person's or a project's page | `asks.pages` is read from `screens.yml` and compared, as the rest is |
| B M S | A package that attacks the Brain that judges it | It is written down only once every file's name and size was judged, in a folder that goes away. Brain reads it and runs nothing of it, in a process with none of the job's environment, in jobs that write nothing |
| B S | Words for GitHub Actions in what Brain says of the package | They are quoted as every author's words are, and what its process grumbles is not printed |
| W S | A poisoned gem of Brain's | They are those of Brain's `Gemfile.lock`, by their checksums, at a commit written down in `brain.json`; and they are only in jobs that read. Bundler, which has no checksum there, is the one that comes with the runner's Ruby: the lockfile's own is never brought (`BUNDLE_VERSION=system`) |
| E | A command for GitHub Actions in a refusal's text (`::add-path`, `##[set-output]`) | The author's words are quoted with control characters taken out and those marks broken |
| W | A poisoned action | One is used, GitHub's own `actions/checkout`, at a full commit. Ruby is the runner's |
| W | A poisoned cache | No cache is used |
| E | Move the tag or branch the entry points at | It points at a commit, and Brain also compares the digest |

## What this does not stop

- **An extension that does what it declares, and that is bad.** Nobody reads it. Brain shows what it asks for before installing, asks
  a typed yes for each host, and never lets it read notes, one-to-ones or what is private. `removed.yaml` is the answer afterwards.
- **An entry that passes here and fails in a Brain.** It was judged by the Brain of `brain.json`, with nothing installed but what ships with it and what
  the package needs of the catalog.
  Another version may have other rules, and another extension of the person's may have the same prefix or address. Each Brain judges again.
- **A day without GitHub or RubyGems.** Brain cannot be brought, the job is red, and nothing merges until it is run again.
- **More than 100 merges waiting.** Merges go one at a time, each against the catalog the last one left, and up to 100 wait
  ([`queue: max`](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)). GitHub cancels
  those beyond, and their pull requests stay open and green until `validate` is run again.
- **A removed author with a new account.** The name stays refused and the account can be blocked. Another account and another name are new.
- **The maintainer's account.** Who writes on `main` decides what every Brain turns off. Brain limits the harm: the list turns off
  only extensions of the community, deletes nothing, and nothing here is ever run by Brain as code.
