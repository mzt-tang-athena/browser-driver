# 0011. Use the shared Vale rules package

- **Status:** accepted
- **Date:** 2026-11-03

## Context

This repo kept its own copy of the `MyRules` styles and
`Readability/LIX`. The package `@mzt-tang-athena/vale-rules` now holds
the same rules. Two copies drift apart. A rule fix in one place leaves
the other behind.

## Decision

The repo installs `@mzt-tang-athena/vale-rules` as a dev dependency,
with a range of `^0.1.0`. `npx vale-rules sync` copies the pack into
`.vale/styles/` before Vale runs. That happens in `make lint` and in the
CI docs job. The copied files stay out of git.

We keep the `write-good` clone, because the pack does not ship it. We
keep the repo-specific overrides in `.vale.ini`, because the pack owns
the rule files, not the config.

We rejected a committed copy. A committed copy drifts from the pack, and
the drift is invisible. We rejected a git submodule. A submodule hides
its version from `package.json`.

## Consequences

One source feeds the prose rules for every repo. A rule change reaches
this repo through a package update and a sync.

A fresh clone runs `npm ci` and `npx vale-rules sync` before Vale. The
install needs a token with the `read:packages` scope. CI uses the
organization secret `VALE_RULES_TOKEN`.

The pack adds `Antithesis`, `Plain`, and `SentenceLength`. Prose that
passed before can now warn. We split the long sentences, so the tracked
markdown keeps 0 errors and 0 warnings.

## Amendment, 2026-11-12

The 0 warnings above held only for root files. `.vale.ini` used
`[**.md]`, and Vale skipped every file in a subdirectory. The glob is now
`[*.md]`. The ADRs and docs now show 24 warnings. Warnings do not fail
the lint, so they stay until someone edits those files.

## Amendment, 2026-12-22

The repo now takes its lint setup from project-template. `write-good`
comes from its v0.4.1 release zip, which the `Packages` line in
`.vale.ini` names. `scripts/sync-vale-packages.sh` fetches it in
`make lint` and in CI. The repo dropped the clone at commit `c9ceca7`,
with its flatten and filter steps. The reasoning is the template's ADR
`20261120-write-good-as-a-vale-package`. On the day of the switch, both
versions raised the same 27 warnings on this repo's docs.

CI no longer uses `VALE_RULES_TOKEN`. Since ticket 0014, each job reads
the package with the `GITHUB_TOKEN` that GitHub creates for the run.
