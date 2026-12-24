---
title: The service tests wait on events, not a clock
created: 2026-12-23
priority: low
assignee: work-laptop
pr:
depends: []
---

## Spec

`tests/service.test.ts:99-107` defines `until`, which polls a check
every 10 ms and throws after 3 s of wall time. The file calls it 11
times. `vitest.config.ts` raises `testTimeout` to 30 s, set when the
repo started. A wall-clock bound passes on an idle box and fails on a
loaded one. The raised timeout hides a test that has grown slow.

No CI run has failed on it yet.

Suspected failure mode, a guess: under load, a run's state changes
after the 3 s bound. Then `until` throws while the service is fine.

Reproduce on demand: cut the `until` bound to 300 ms and drop
`testTimeout` to the default. Run `npx vitest run
tests/service.test.ts` 20 times while 8 busy loops load the CPU.
Record each timeout and each test's time.

- Wait on the service's own events. The run log or the events stream
  can say when a run reaches a state.
- Find what makes a test need more than Vitest's 5 s default. Then
  drop the raised `testTimeout`.

## Acceptance

- [ ] The cut, loaded run fails before the change, each failure
      recorded with its test.
- [ ] No test polls against a wall-clock bound, and `testTimeout` is
      the default.
- [ ] The loaded run passes 20 of 20 after the change.

## Outcome

(filled in before moving to done/)
