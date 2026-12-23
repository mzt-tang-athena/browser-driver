---
title: Settle waits on the page, not a quarter second
created: 2026-12-23
priority: normal
assignee:
pr:
depends: []
---

## Spec

`settle` in `src/actuator.ts:61-64` waits for the `load` state, then
sleeps 250 ms. The loop calls it after every action
(`src/loop.ts:512`) and then compares the page's fingerprint with the
one before. The service calls it too (`src/service/runs.ts:313`).

A page that renders its change after 250 ms reads as unchanged. The
loop then tells the model the action did nothing, and the model acts
on a wrong page. A loaded host or a slow site makes that more likely.
On a fast page the sleep costs 250 ms per step for nothing.

No test or run has shown a wrong read yet. This ticket finds out.

Suspected failure mode, a guess: a click starts a fetch or an
animation that ends after the sleep. The next observation misses it.

Reproduce on demand: build a fixture page that changes its DOM 400 ms
after a click. Drive one click and one observation through the real
`PlaywrightDriver`, as `tests/driver.test.ts` does. Run it with and
without Chrome's CPU throttled 4x. The fingerprint reads unchanged.

Wait on the page instead: a quiet window with no DOM change and no
pending request. The action timeout bounds it. The window counts from
the last change. A fast page settles fast, and a slow one gets the
time it needs.

## Acceptance

- [ ] The fixture test reads "unchanged" before the change.
- [ ] `settle` holds no fixed sleep.
- [ ] The fixture test reads the change, 20 of 20, with the CPU
      throttled.
- [ ] A static page settles in less time than today.

## Outcome

(filled in before moving to done/)
