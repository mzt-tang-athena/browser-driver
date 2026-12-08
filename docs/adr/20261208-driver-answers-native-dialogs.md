# The driver answers native dialogs

- **Status:** accepted
- **Date:** 2026-12-08

## Context

Playwright dismisses a page dialog when no handler listens. A click on a
Delete button that opens a `confirm` then looks like a click that did
nothing. The loop cannot tell that the page asked something.

The loop owns the approval gate. The driver owns the page, so it sees the
dialog first.

## Decision

`PlaywrightDriver` listens for dialogs and answers every one. It accepts an
alert, a confirm, a prompt with an empty answer, and a beforeunload. It
records the type, the message, and the answer in a buffer.

The loop hands the driver a `DialogPolicy` through the `Driver` port. A
confirm or prompt whose message matches the loop's `IRREVERSIBLE` words asks
the gate first. A denial dismisses the dialog.

We chose the port over a fixed policy inside the driver. The gate belongs to
one run. A driver with no policy still accepts and records every dialog.

## Consequences

A run with no gate answers dialogs instead of dismissing them. The page's
action completes, and the step log shows what the page asked.

A dialog that opens with no action in flight skips the gate. The approval
request carries the browser action that opened the dialog, and no action
means nothing to carry. The driver accepts that dialog and records it.

Playwright keeps the page paused while the handler waits for a human. A slow
approval makes the triggering action hit its own timeout. The page still
finishes the action after the answer.
