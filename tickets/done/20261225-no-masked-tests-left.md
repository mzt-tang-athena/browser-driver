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

The profile test never needed more than the default. The `30_000` arrived
with the service in ticket 0003 and covered no measured slowness. It took
0.6 to 2.9 s on the laptop, idle and under 6 busy loops, and 0.4 to 1.8 s in
recent CI runs. The number is deleted.

The `/answer` route now waits for the test to release it. The test calls
`settle`, lets the page paint 3 frames and then releases, so the request is
pending while `settle` runs and no clock is involved. With `settle` changed
to ignore requests, 25 of the 68 tests in `tests/settle.test.ts` fail.
