---
title: The driver accepts and logs native dialogs
created: 2026-12-08
priority: normal
assignee: opencode
pr: 21
depends: []
---

## Spec

Playwright dismisses a page dialog (`alert`, `confirm`, `prompt`,
`beforeunload`) when no handler listens. A click on "Delete" that opens a
confirm then looks like a click that did nothing, and the loop cannot
tell the page asked something.

The driver now answers every dialog and records it:

- A dialog is accepted, so the page's action completes, and its type,
  message and answer go into the step log and the observation.
- A `confirm` or `prompt` whose message looks irreversible goes through
  the run's approval gate before it is answered, when the run has one.
  Denied means the dialog is dismissed.
- A `beforeunload` dialog is accepted, so navigation is never stuck.
- A dialog never throws into the loop, and never blocks a run that has
  no gate.

## Acceptance

- [x] A fixture page's `confirm` is accepted and appears in the step log.
- [x] A denied irreversible dialog is dismissed and the loop records it.
- [x] A `prompt` answer is recorded, and a `beforeunload` never stalls.
- [x] `npm test` and `npm run typecheck` pass.

## Outcome

The driver answers every native dialog and records the type, message, and
answer. `Observation.dialogs` carries them, and the loop writes them into the
step log's result line and into the state text a model reads. A confirm or
prompt that matches the loop's `IRREVERSIBLE` words asks the run's gate
first, and a denial dismisses. A failing gate or policy dismisses and records
the failure, so the page never hangs. ADR 20261208 records the choice.

`tests/dialog.test.ts` covers the accept, deny, throwing gate, prompt, alert,
beforeunload, and throwing policy paths in a real browser. `npm test` passes
109 tests, `npm run typecheck` and `make lint` pass, and `npm run eval` passes
7/7. PR #21.
