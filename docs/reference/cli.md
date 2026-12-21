# CLI reference

The CLI is a thin client over the service's HTTP API.
[Run the service](../guides/run-the-service.md) shows it in use, and
`browser-driver --help` prints the usage.

## Commands

| Command | What it does |
| --- | --- |
| `run --goal <text>` | Starts a run. It takes `--url`, `--profile`, `--allowlist`, `--cost-cap`, `--max-steps` and `--headed` |
| `status <run-id>` | Shows one run |
| `events <run-id>` | Reads the event stream. It takes `--follow`, `--after` and `--timeout` |
| `approve <run-id>` | Answers a pending approval with `--yes` or `--no` |
| `stop <run-id>` | Stops the run and closes its browser |
| `observe <run-id>` | Reads the page of an open browser |
| `act <run-id> --action <json>` | Runs one action in an open browser |

`run` waits for the end and prints one JSON object. Add `--no-wait` to get
the run id at once, and `--quiet` to drop the progress lines on stderr.
`events --follow` prints one JSON line per event.

## Config

Config comes from `--base-url` and `--token`, or from `BROWSER_DRIVER_URL`
and `BROWSER_DRIVER_TOKEN`. The base URL defaults to
`http://127.0.0.1:8787`.

## Exit codes

| Exit code | Outcome |
|---|---|
| 0 | done, or still running |
| 1 | error |
| 2 | paused or needs-human-input |
| 3 | blocked |
| 4 | max-steps |
