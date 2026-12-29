# An entry

One file, `catalog/<name>.yaml`, written by `bin/entry`. It must be byte for byte what `bin/entry` writes for the pinned commit.

```yaml
format: 1
name: "encomendas"
tier: "community"
author: "marina-demo"
author_id: 1001
repo: "https://github.com/marina-demo/encomendas"
sha: "0123456789abcdef0123456789abcdef01234567"
subdir: "extensao"
# All below is read from the package at that commit by bin/entry. A change by hand is refused.
digest: "sha256:5abc94013d32d867d2691d50e20a6d58c4247e84e419efa9ae74663d3be7bb27"
version: "1.0.0"
requires_brain: ">=3.0 <4"
title: "Encomendas"
summary: "Encomendas antecipadas do balcão: cliente, data de retirada, itens e sinal pago."
category: "operations"
asks:
  reads: ["tasks"]
  hosts: []
  credential: []
  routines: ["conferir"]
  requires: []
  requires_capability: []
  skills: []
  pages: ["person"]
```

| Field | What it is |
|---|---|
| `name` | the extension's name, the same as the file's and the manifest's: 2 to 40 of `a-z`, `0-9` and `_` |
| `tier` | `community`; `official` is Brain's own, listed with no pin |
| `author`, `author_id` | the GitHub login and account number of who opens the pull request. The number is what counts: a login can change hands |
| `repo` | `https://github.com/<author>/<repository>`, the author's own |
| `sha` | the whole commit. Never a branch or a tag |
| `subdir` | the package's folder in the repository, up to 200 characters, or `.` for its top |
| `digest` | SHA-256 over every file of the package, sorted by path: `<bytes>:<path><bytes>:<content>` for each. Brain counts the same and refuses a package that differs |
| `version`, `requires_brain`, `title`, `summary`, `category` | from `extension.yml`. The catalog requires a title and a summary |
| `asks` | what a person reads before installing: what it reads of theirs, the hosts it reaches, the one it holds a key for, what it runs by itself, the extensions and capabilities it needs, its skills, and the pages of Brain's it puts a button on |
| `asks.pages` | from `pages` in `screens.yml`: `person`, `project`. Left out when the package has none, and then the entry is as it was before there were buttons. A Brain that knows them refuses to install a package whose entry keeps silent about one (`install_differs`); an older one passes over the line |

## The package

The rules are Brain's own ([docs/spec/11-extensions.md](https://github.com/BVLCQ/Brain/blob/main/docs/spec/11-extensions.md)), held twice:

- **Written again here**, in `lib/catalog`, those that need no Brain: the closed list of files, their sizes (64 files, 1 MB in all, 64 KB each,
  256 KB for `records.yml` and `locales/pt-BR.yml`, 16 KB for a template), plain files only and no other folder, strict YAML, the manifest's
  keys and what each may say. They are what `bin/entry` and the job that merges have. `brain.json` has the digest of each of Brain's files they came from.
- **By Brain itself**, all of them: what the records, commands, screens and skills say too. The jobs `entry` and `check` run `brain extensions
  validate` of the commit in `brain.json`, and ask again with what the package needs of the catalog beside it, when it
  needs any. Each Brain judges the package once more before it loads it.

At the top of a repository, and there alone, these plain files are passed over, never read and no part of the digest: `README` and `LICENSE`, bare or
as `.md` or `.txt`, and those whose names begin with `.git`. A file manager's files (`.DS_Store`) are refused, as they are by Brain when it reads a
repository; it passes over them only in a folder of the person's own computer.

# `removed.yaml`

`format: 1` and `removed:`, a list of `name` and `reason`. The reason is one line, up to 200 characters, with no quotation mark. An
official extension is never in it. Brain takes the file whole or not at all: if it cannot read it, nothing is turned off.

# `index.json`

On the branch `index`, replaced whole each time: `{"format":1,"entries":[…]}`, one entry per community extension that is not removed,
with `name`, `version`, `sha`, `digest`, `repo`, `subdir`, `category`, `title`, `summary`, `requires_brain` and `asks`. An
entry takes up to 4,000 bytes there; one that would take more is refused.
