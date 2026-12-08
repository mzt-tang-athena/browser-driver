---
title: The driver accepts and logs native dialogs
created: 2026-12-08
priority: normal
assignee: opencode
pr:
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

- [ ] A fixture page's `confirm` is accepted and appears in the step log.
- [ ] A denied irreversible dialog is dismissed and the loop records it.
- [ ] A `prompt` answer is recorded, and a `beforeunload` never stalls.
- [ ] `npm test` and `npm run typecheck` pass.

## Outcome

(filled in before moving to done/)
