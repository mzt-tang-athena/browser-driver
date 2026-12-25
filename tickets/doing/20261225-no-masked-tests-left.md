---
title: No masked tests left before the stricter masking lint arrives
created: 2026-12-25
priority: normal
assignee: work-laptop
pr:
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

- [ ] The checker at project-template main reports 0 findings.
- [ ] No timeout, allowlist line or exclusion replaces either finding.
- [ ] The profile test's time is recorded at idle and under 6 busy loops.
- [ ] A settle that does not wait on requests still fails the settle tests.

## Outcome

(filled in before moving to done/)
