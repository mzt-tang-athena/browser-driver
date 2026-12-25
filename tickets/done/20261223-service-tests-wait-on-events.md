---
title: The service tests wait on events, not a clock
created: 2026-12-23
priority: low
assignee: work-laptop
pr: 30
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
- [x] No test polls against a wall-clock bound, and `testTimeout` is
      the default.
- [x] The loaded run passes 20 of 20 after the change.

## Outcome

The guess did not reproduce, so the first box stays open. With the
`until` bound cut to 300 ms, `testTimeout` at the default and 8 busy
loops, `tests/service.test.ts` passed 20 of 20 on this Mac, with no
timeout. The slowest test took 228 ms, so no test needs more than
Vitest's 5 s default.

The tests still waited on a wall-clock bound, so they now wait on the
service's own events. `eventOf` follows the run's event stream and
returns the first `run.finished` or `approval.needed` event. The
service sets the status before it emits that event, so a read of the
run after the event sees the matching state. The refusal test waits for
the driver to reach its gate instead of polling for the 409. `until` is
gone and `vitest.config.ts` has no `testTimeout`. The helper holds a
60 s long-poll, so `afterEach` closes open connections. The approval
timeout defaults to 300 s, because a 1 s default raced the approve
call under load, and only the timeout test sets 30 ms. The full suite
passes at Vitest's 5 s default.

After the change the loaded run (8 busy loops) passed 20 of 20. One
earlier batch lost a run to `npx` itself: the package scan timed out
before Vitest started, so no test ran. The 20 of 20 batch calls
`node_modules/.bin/vitest` directly.
