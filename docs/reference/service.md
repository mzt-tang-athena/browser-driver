# Service reference

The service runs the loop behind a small HTTP API. It needs a bearer token
and binds to loopback by default. [Run the service](../guides/run-the-service.md)
has the steps. [ADR 0002](../adr/0002-driver-as-a-service-with-a-small-http-api.md)
explains the API shape, and
[ADR 0010](../adr/0010-service-keeps-runs-in-memory.md) explains how the
service keeps runs.

## Endpoints

Every endpoint needs the token, except `GET /health`.

| Method and path | What it does |
| --- | --- |
| `GET /health` | Reports that the service is up |
| `POST /runs` | Starts a run and answers with its id |
| `GET /runs` | Lists the runs |
| `GET /runs/:id` | Shows one run |
| `GET /runs/:id/events` | Reads the run's event stream |
| `POST /runs/:id/approve` | Answers a pending approval |
| `POST /runs/:id/stop` | Stops the run and closes its browser |
| `GET /runs/:id/observe` | Reads the page of an open browser |
| `POST /runs/:id/act` | Runs one action in an open browser |

## The event stream

The stream ends with `run.finished`. Add `follow=1` to wait for new
events. Pass the last `next` value as `after` on the next call. Do not ask
with `after=0` in a loop: it returns the whole stream every time.

## Browser lifetime

A browser stays open for a run that ends `paused` or
`needs-human-input`. A client can then `observe` and `act`, and `stop`
closes it. The other outcomes close the browser at once.

## Settings

The service reads each setting below from the environment first, then
from `.env`. For the `NTFY_*` settings, a value in `.env` wins.

| Setting | Default | Purpose |
|---|---|---|
| `BROWSER_DRIVER_TOKEN` | none, required | Bearer token for every request |
| `BROWSER_DRIVER_HOST` | `127.0.0.1` | Bind address |
| `BROWSER_DRIVER_PORT` | `8787` | Port |
| `BROWSER_DRIVER_PROFILES` | `./profiles` | Named browser profiles |
| `APPROVAL_TIMEOUT_MS` | `300000` | How long an approval waits |
| `BROWSER_DRIVER_MAX_RUNS` | `100` | Finished runs kept in memory |
| `NTFY_TOPIC` | off | Push approvals and run ends to ntfy |
| `NTFY_URL` | `https://ntfy.sh` | ntfy server |
| `NTFY_TOKEN` | none | ntfy access token |

`scripts/worktree-setup.sh` writes the worktree's own port into `.env` as
`BROWSER_DRIVER_PORT`.

The model settings are in [Architecture](architecture.md#models) and
`.env.example`.
