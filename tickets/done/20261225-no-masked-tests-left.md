---
title: No masked tests left before the stricter masking lint arrives
created: 2026-12-25
priority: normal
assignee: work-laptop
pr: 31
depends: []
---

## Spec

project-template #41 makes `scripts/check-test-masking.py` refuse every
timeout form. Run it on this repo's main and it reports 2 findings:

- `tests/browser-profile.test.ts:67`: a `30_000` timeout on a test that
  launches a browser twice.
- `tests/settle.test.ts:42`: a Promise around `setTimeout` holds the
  `/answer` route for a fixed 400 ms.

Fix both before a template sync brings the check in. Do not raise, move or
allowlist either one. Find why the profile test would need more than the
5 s default. Make the held answer wait on an event instead of a clock.

## Acceptance

- [x] The checker at project-template main reports 0 findings.
- [x] No timeout, allowlist line or exclusion replaces either finding.
- [x] The profile test's time is recorded at idle and under 6 busy loops.
- [x] A settle that does not wait on requests still fails the settle tests.

## Outcome

The `30_000` is deleted. Alone, the profile test takes under 1.5 s. In the
full suite it shared the disk with four other browser test files, and under a
6-process `fsync` load it hit the 5 s default in 1 of 5 runs. Test files now
run one at a time (`fileParallelism: false`). Under the same load it took 0.6
to 1.6 s, and the suite took 30 to 38 s instead of 24 to 27 s.

The `/answer` route now waits for the test to release it. The test calls
`settle`, lets the page paint 3 frames and then releases, so the request is
pending while `settle` runs and no clock is involved. With `settle` changed
to ignore requests, 25 of the 68 tests in `tests/settle.test.ts` fail.
