# Run the service

This guide starts the driver service, sends it a goal, and reads the
result. The endpoints and settings are in
[the service reference](../reference/service.md). The CLI flags and exit
codes are in [the CLI reference](../reference/cli.md).

## Start the service

The service needs a bearer token and binds to loopback by default.

```sh
# shell 1
export BROWSER_DRIVER_TOKEN="$(openssl rand -hex 16)"
npm run service
```

The service needs a model key, as [Architecture](../reference/architecture.md#models)
explains. It listens on port 8787 by default. In a worktree, `.env` sets
this worktree's own port. Set `BROWSER_DRIVER_URL` to the address the
service prints, and use it below.

## Send a goal over HTTP

```sh
# shell 2
export BROWSER_DRIVER_TOKEN="<the same token>"
export BROWSER_DRIVER_URL="http://127.0.0.1:8787"
curl -s -X POST "$BROWSER_DRIVER_URL/runs" \
  -H "authorization: Bearer $BROWSER_DRIVER_TOKEN" \
  -H "content-type: application/json" \
  -d "{\"goal\":\"Order a latte\",\"url\":\"file://$PWD/fixtures/latte.html\",\"allowlist\":[\"file\"]}"
```

The answer carries the run id. Read the event stream with
`GET /runs/<id>/events?follow=1`. The stream ends with `run.finished`.
[The event stream](../reference/service.md#the-event-stream) explains how
to page through it.

## Send a goal with the CLI

The CLI is a thin client over the same API. It reads
`BROWSER_DRIVER_TOKEN` and `BROWSER_DRIVER_URL` from the environment,
never from `.env`. `npm link` puts
`browser-driver` on your path. Without it, use
`npm run --silent cli --` in place of `browser-driver`.

```sh
browser-driver run --goal "Order a latte" \
  --url "file://$PWD/fixtures/latte.html" --allowlist file
browser-driver events <run-id> --follow
browser-driver approve <run-id> --yes
browser-driver stop <run-id>
browser-driver observe <run-id>
browser-driver act <run-id> --action '{"kind":"click","ref":"e4","label":"click button \"Go\""}'
```

## Keep a login in a profile

Pass `--profile work` to keep cookies and logins in `profiles/work`. To
log in once by hand, start a headed run on the login page (`--headed`).
The loop asks for a human, the window stays open, and you log in. Then
`browser-driver stop <run-id>`. The profile keeps the session for every
later run.

## Watch a run

Headless is the default. A headed browser needs a display and a VNC
server. [Live view](live-view.md) shows the Xvfb and noVNC setup for a PC
and a phone.
