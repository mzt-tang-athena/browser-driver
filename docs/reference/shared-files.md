# Shared files

Every home repo holds the same bytes of the files that
`scripts/template-files.txt` lists. project-template owns them, and
`make sync-template` copies them. Never edit one in a repo. This file is
one of them. `scripts/test-check-doc-layout.sh` fails when the list names a file
that this page does not.

The steps for using these files are in
[the toolchain guide](../guides/toolchain.md).

## Template sync

| File | What it does |
| --- | --- |
| `scripts/template-files.txt` | Lists the shared files, one path per line. The sync reads the list from the template. A new line reaches a repo before the repo knows about it. |
| `scripts/sync-template.sh` | Copies the shared files, or with `--dry-run` names the ones that differ. It repairs a drifted exec bit, and names `Makefile` blocks that `template.mk` owns. |
| `scripts/test-template-sync.sh` | Runs the sync against a fixture template. `make test-template-sync` runs it. |
| `.playwright-version` | The one Playwright version every repo pins. The sync moves each repo's `package.json` pin to it. The reasoning is in the template's ADR `20261221-one-playwright-version`. |
| `template.mk` | The shared part of each `Makefile`. A repo adds `include template.mk`. It keeps hook git variables out of recipes, and defines `lint`, the shared targets, and the `DOCS_MD` list. |

## Gate

| File | What it does |
| --- | --- |
| `scripts/gate.sh` | Runs `make lint` for `fast` or `make ci` for `full`, writes a receipt keyed by the head, and posts a `local-gate` commit status. A full gate sources the repo's `scripts/gate-prelude.sh` first when it exists. |
| `scripts/test-gate.sh` | Runs the gate against a fake clock that steps backward. `make test-gate` runs it. |
| `scripts/changed-paths.sh` | Sorts changed paths into `docs` and `code`, for the CI job filters and the gate's mode. |

## Records and docs

| File | What it does |
| --- | --- |
| `scripts/check-records.sh` | Checks ADR and ticket file names, and duplicate ticket stems. |
| `scripts/test-check-records.sh` | Tests the record check and the commit message hook. `make test-check-records` runs it. |
| `scripts/check-tickets.sh` | Warns a branch that leaves a claimed ticket open, or closes one with no `pr:` or Outcome. `--strict` fails it. |
| `scripts/test-check-tickets.sh` | Tests both modes of the ticket check. `make test-check-tickets` runs it. |
| `scripts/check-doc-layout.sh` | Checks the README sections and budget, the docs index, and every relative link and anchor. The rules are in [the docs reference](docs.md). |
| `scripts/test-check-doc-layout.sh` | Breaks each docs rule in a fixture repo and checks that the docs check fails. `make test-check-doc-layout` runs it. |
| `tickets/README.md` | The ticket format and rules. |
| `docs/adr/adr-template.md` | The ADR format and the plain style every doc follows. |
| `docs/guides/toolchain.md` | The steps for this toolchain. |
| `docs/reference/agent-rules.md` | The agent rules every repo shares. Each `AGENTS.md` links it. |
| `docs/reference/docs.md` | The docs convention. |
| `docs/reference/shared-files.md` | This page. |

## Prose lint

| File | What it does |
| --- | --- |
| `scripts/sync-vale-packages.sh` | Runs `vale sync` when the `Packages` line in `.vale.ini` changes, and skips it otherwise. |

## Push guard and secrets

| File | What it does |
| --- | --- |
| `hooks/pre-push` | Runs the comment guard on each push, then `hooks/pre-push.local` when the repo has one. |
| `scripts/check-new-comments.py` | Refuses a push that adds a code comment line. |
| `scripts/test-no-comments.sh` | Pushes to fixture repos and checks what the guard refuses and lets through. `make test-no-comments` runs it. |
| `scripts/test-git-env.sh` | Replays a worktree push with the hook's `GIT_DIR` set. `make test-git-env` runs it. |
| `scripts/check-secrets.sh` | Checks the repo for committed credentials. CI and `make ci` run it. |

The comment guard judges only the commits a push adds: those that no
remote-tracking branch holds yet. It picks the comment syntax by file
type, and names each comment it finds as `path:line: text`. It exits 3
when it finds a comment, and the hook refuses only that code. Any other
failure prints one warning and lets the push through.

These pass the guard:

- Directives: shebangs, encoding lines, lint and type-check pragmas, and
  source map lines.
- A comment that replaces a comment in the same hunk.
- Markdown, `docs/`, `vendor/`, `node_modules/`, `dist/`, `build/`, and
  minified files.
- Every path in `scripts/template-files.txt`, because those files carry the
  template's comments.

The reasoning is in the template's ADR `20261208-hook-ownership`.
