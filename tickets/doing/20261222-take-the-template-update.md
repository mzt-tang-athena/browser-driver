---
title: Take the template update
created: 2026-12-22
priority: normal
assignee: work-laptop
pr: 23
depends: []
---

## Spec

PR #22 synced the shared files from project-template at `010b35d`.
project-template main is now `cf4c698`. Since then six synced files
changed:

- `.playwright-version` is new and names 1.66.1, the one Playwright
  every home repo pins.
- `scripts/sync-template.sh` moves each repo's Playwright pin to that
  version.
- `scripts/template-files.txt`, `scripts/test-template-sync.sh`,
  `docs/guides/toolchain.md` and `docs/reference/shared-files.md`
  follow.

The repos on one machine share one Playwright browser cache. An install
deletes every build no live checkout wants, so one repo's pin can delete
the build another repo runs. The template's ADR
`20261221-one-playwright-version` has the reasoning.

Playwright is this repo's product runtime: the driver, the service, the
browser tests and the evals all run Chromium through it. `package.json`
lists `playwright` `^1.55.0` as a dependency, and the lock holds 1.64.1.

Take the update the template's way, in its "Take a template update"
steps. Run `make sync-template` twice: the first copies the new
`sync-template.sh`, the second moves the pin to exactly 1.66.1 in
`package.json` and `package-lock.json`.

Then make the repo agree with the pin:

- Every browser install, in setup, `make ci`, CI and the README, asks
  the installed runner, so it gets that runner's build. No older version
  stays hard-coded anywhere.
- `scripts/worktree-setup.sh` checks the installed runner against
  `.playwright-version`, as monkey-tasks' setup does, and gets the
  browser that runner wants.
- Fix any test or eval that fails on 1.66.1 at its cause.

## Acceptance

- [ ] The shared files match project-template `cf4c698`, and
      `make check-template` reports no drift and no pin.
- [ ] `package.json` and `package-lock.json` pin `playwright` and
      `playwright-core` at exactly 1.66.1.
- [ ] No Playwright version older than 1.66.1 is named in a tracked
      file outside the ticket and history records.
- [ ] `scripts/worktree-setup.sh` refuses a runner that differs from
      `.playwright-version`, and installs Chromium only on a miss.
- [ ] `npm test` and `npm run eval` pass on 1.66.1, and a cold
      Chromium install through setup works.
- [ ] `scripts/check-doc-layout.sh` and `scripts/gate.sh full` pass.
- [ ] CI passes on the PR.

## Outcome

