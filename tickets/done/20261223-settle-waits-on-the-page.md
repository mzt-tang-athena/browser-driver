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

Review follow-up: when the cap ran out with work pending, `settle`
returned quietly and the loop read a half-settled page. It now returns
`{ expired, pendingRequests }`. The loop appends "settle gave up after
5000 ms with N requests still in flight" to the step's result, so the run
report and the model's history show it, and the service does the same for
a client action. An error would end a run over a page the loop can often
still read, and the step log already carries dialog notes the same way.
`tests/settle.test.ts` hangs a fetch outside the event stream exclusions
and checks the expiry. The long-poll cost stays open as
`20261224-a-long-poll-does-not-cost-the-settle-cap`.

Second review follow-up: the cap could still run out silently. The page
side raced its own timer, so an 8 s transition spent the full 5 s and
returned `expired: false`, as did three lost contexts in a row. Each wait
now races a deadline held in Node, and an expired settle names its cap
and its cause: requests in flight, the `load` event, a running
animation, no painted frame, or a page that kept navigating. The cap is a
`PlaywrightDriver` option, so the expiry tests run at 300 ms within the
default test timeout. Tests now cover each cause, an open event stream, a
navigation that lands while settle waits on a transition, and the
service's step-event note. The started-request recheck is gone: a
navigation commits before its document request finishes, 20 of 20 in a
probe, so the in-flight check already sees it.
