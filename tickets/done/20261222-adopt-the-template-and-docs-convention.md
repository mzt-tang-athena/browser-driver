---
title: Adopt the template and the docs convention
created: 2026-12-22
priority: normal
assignee: work-laptop
pr: 22
depends: []
---

## Spec

browser-driver is not on the project-template sync. It has no
`scripts/template-files.txt` and no `template.mk`, so it misses the shared
gate, the record and ticket checks, the push guard, and the shared docs.
Its `Makefile`, CI and `.vale.ini` hold hand-copied versions of the
template's prose lint setup.

project-template PR #35 (branch `wl/20261222-docs-convention`) also sets
one docs layout for every home repo. It adds `scripts/check-doc-layout.sh`,
the shared docs under `docs/guides/` and `docs/reference/`, and a
`lint-docs` target over every doc. The layout is in the template's
`docs/reference/docs.md`.

Bring the repo onto the template and the convention in one change, from
the #35 branch, by the template's `docs/guides/adopt-the-template.md`:

- Take the shared files and `template.mk`. Wire the `Makefile` and CI the
  template's way, with no new CI job. Keep the repo's own build, tests and
  evals working. Reconcile any clash with the repo's own `.vale.ini`,
  hooks and record check, and record a choice in an ADR when it carries a
  trade-off.
- `README.md` keeps at most 150 lines, with a title paragraph and the
  sections Status, Quick start, Develop and Docs.
- Depth moves to `docs/guides/` and `docs/reference/`.
  `docs/live-view.md` is a guide and moves there. The plan becomes themes
  in `docs/roadmap.md`. Retired docs go to `docs/history/`.
- The hand-copied token and prose lint text becomes a link to
  `docs/guides/toolchain.md`. The hand-written ADR list becomes a link to
  `docs/adr/`.
- `docs/README.md` links every doc, `docs/adr/`, and `evals/README.md`,
  which stays the evals folder's own readme.
- `AGENTS.md` keeps only this repo's rules and links the shared ones.

Every fact moves; none is deleted unless it is stale, and the PR says why.
The PR merges after project-template #35, and re-syncs if #35 changes in
review.

## Acceptance

- [x] `scripts/sync-template.sh --dry-run` against the #35 branch reports
      no file that differs or is missing.
- [x] The `Makefile` includes `template.mk` and holds no block that
      `template.mk` owns. CI runs the docs check as a step, with no new job.
- [x] `scripts/check-doc-layout.sh` prints `docs: ok` with no `--warn` flag
      in the `Makefile`.
- [x] `README.md` is at most 150 lines with only the four sections.
- [x] `docs/README.md` links every doc, `docs/adr/` and `evals/README.md`.
- [x] Every fact the old README held is in the new README or a doc under
      `docs/`.
- [x] `npm run typecheck`, `npm test` and `npm run eval` pass.
- [x] `make lint-docs` and `scripts/gate.sh full` pass, and CI is green.

## Outcome
The repo took the shared files from project-template #35 at `010b35d`,
synced with `TEMPLATE_DIR` set to that branch's worktree. A dry run
against it reports 25 match and nothing that differs. The `Makefile`
includes `template.mk`, and a new `ci` target mirrors CI, tests and evals
included. CI gained the secrets, ticket and docs layout steps in the
checks job, and the docs job runs `make lint-docs`. CI has no new job.

`write-good` now comes from the v0.4.1 Vale package, as in the template.
It raised the same 27 warnings as the `c9ceca7` clone, so ADR 0011 got an
amendment and no new ADR.

`README.md` went from 168 lines and nine sections to 81 lines with
Status, Quick start, Develop and Docs. The service steps, the CLI, the
profile login and the live view moved to `docs/guides/`. The parts,
models, guardrails, endpoints, settings and CLI commands moved to
`docs/reference/`. The later parts became themes in `docs/roadmap.md`.
`docs/README.md` indexes every doc, `docs/adr/` and `evals/README.md`.
`AGENTS.md` keeps three repo rules and links the shared agent rules.
