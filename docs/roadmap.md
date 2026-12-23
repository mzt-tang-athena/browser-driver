# Roadmap

These are the themes the project works toward. Tickets in `tickets/` set
the order of work. Shipped work is in `tickets/done/`.

## An MCP adapter

Agents reach the driver over MCP. The adapter is a thin layer on the HTTP
API, and the API stays the core interface, per
[ADR 0002](adr/0002-driver-as-a-service-with-a-small-http-api.md).

## A web UI

People run and watch the driver from a browser: goal input, the run log,
the live view, and approvals.

## Voice

A person speaks a goal. The client captures the voice, and the server
gets the goal as text.

## No flaky tests

A flaky test is a bug. Each fix reproduces the failure on demand
first, then removes the cause, with no retry, raised timeout or fixed
wait. The fixes, by impact:

- `20261223-settle-waits-on-the-page`
- `20261223-service-tests-wait-on-events`
