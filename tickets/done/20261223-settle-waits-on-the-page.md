---
title: Settle waits on the page, not a quarter second
created: 2026-12-23
priority: normal
assignee: work-laptop
pr: 29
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

Reproduce on demand: build a fixture page whose click starts a fetch.
The test holds that route for 400 ms. The page writes the answer into
the DOM. Drive one click and one observation through the real
`PlaywrightDriver`, as `tests/driver.test.ts` does. The fingerprint
reads unchanged. A second fixture starts a 400 ms CSS transition.

Wait on the page's own state instead. Settle once no request is in
flight and every `document.getAnimations()` entry has finished, then
after one animation frame. The action timeout bounds the wait. A
change that a bare timer makes later has no signal to wait on, so it
stays out of scope.

## Acceptance

- [x] The fixture test reads "unchanged" before the change.
- [x] `settle` holds no fixed sleep.
- [x] Both fixture tests read the change, 20 of 20, with the CPU
      throttled 4x.
- [x] A static page settles in less time than today.

## Outcome

The guess held. On the old `settle`, a click that starts a fetch held
400 ms, and a click that starts a 400 ms transition, both read as
unchanged, and a static page took 252 ms to settle.

`settle` now waits for `load`, then for no request in flight, then for
every finite animation to end, then one painted frame. A new request
restarts the wait, a navigation mid-wait waits for the new document, and
the 5 s action timeout bounds it. Event streams and web sockets do not
count as in flight. `PlaywrightDriver` starts counting requests when it
is built, so a request the action starts is seen.

`tests/settle.test.ts` runs 20 throttled (4x) runs each for the held
fetch, the transition and a navigation after a held fetch. All pass. A
static page settles in about 50 ms. Limits: iframe animations are not
counted, a hidden tab paints no frame so the cap ends that wait, and a
long-lived fetch or XHR costs the full cap each step. A change a bare
page timer makes later stays out of scope.
