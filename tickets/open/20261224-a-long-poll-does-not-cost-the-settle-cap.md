---
title: A long poll does not cost the settle cap on every step
created: 2026-12-24
priority: normal
assignee:
pr:
depends: []
---

## Spec

`settle` in `src/actuator.ts` waits until no request is in flight. A
page that keeps a long-lived `fetch` or XHR open, such as a long poll,
holds one request in flight for good. Every step then waits the full 5 s
cap, and the step result now says so: "settle gave up within its 5000
ms cap with 1 request still in flight". Only `eventsource` requests are
excluded today; Playwright reports no request for a web socket.

A run on such a page spends 5 s per step on a wait that can never end,
and tells the model the page may be half-settled on every step.

Suspected failure mode, a guess: a request that was already open
before the action started, and is still open after it, is not work the
action caused.

Reproduce on demand: add a route to `tests/settle.test.ts` that holds
`/poll` open from page load, then settle on an otherwise static page.
Record the wait. It should be near 5 s.

- Decide which requests the action owns. A request that began before
  the action and stayed open is a candidate to ignore.
- Keep a request the action starts counted, so a late render still
  waits.

## Acceptance

- [ ] The reproduction waits the cap before the change, the time
      recorded.
- [ ] A static page with an open long poll settles in under a second,
      and reports no expiry.
- [ ] A click that starts a held fetch on the same page still waits
      for it.

## Outcome

(filled in before moving to done/)
