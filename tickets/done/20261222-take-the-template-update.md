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

- [x] The shared files match project-template `cf4c698`, and
      `make check-template` reports no drift and no pin.
- [x] `package.json` and `package-lock.json` pin `playwright` and
      `playwright-core` at exactly 1.66.1.
- [x] No Playwright version older than 1.66.1 is named in a tracked
      file outside the ticket and history records.
- [x] `scripts/worktree-setup.sh` refuses a runner that differs from
      `.playwright-version`, and installs Chromium only on a miss.
- [x] `npm test` and `npm run eval` pass on 1.66.1, and a cold
      Chromium install through setup works.
- [x] `scripts/check-doc-layout.sh` and `scripts/gate.sh full` pass.
- [x] CI passes on the PR.

## Outcome

PR #23. The shared files come from project-template `cf4c698`.

- The first `make sync-template` copied the six changed files. The
  second moved the `playwright` dependency from `^1.55.0` to `1.66.1`,
  and the lock moved `playwright` and `playwright-core` with it.
- The tests and the evals pass on 1.66.1, including the live
  `ariaSnapshot` tests, so no source, test or eval changed.
- The Makefile `browsers` target, CI and the README already ask the
  installed runner for its browser, and nothing launches Chromium with a
  channel or a path. No tracked file named an older version.
- `scripts/worktree-setup.sh` now checks the runner against
  `.playwright-version` and refuses a stale `node_modules`. It installs
  Chromium only when a build lacks Playwright's `INSTALLATION_COMPLETE`
  marker.
- A setup rerun on macOS used to stop at `sed -i`, which BSD sed reads
  differently. It now uses `sed -i.bak`, so the browser check runs on
  every rerun.
- `AGENTS.md` and the README name the pin and the setup check.
