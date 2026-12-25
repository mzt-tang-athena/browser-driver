# browser-driver

A browser driver service for agents that browse and act on the web.
Playwright does the acting. A reflex model (Jev API) makes the routine
decisions. A planner model handles hard steps, writes text, and verifies
the goal. The cheap reflex answers most steps, so the split makes browser
agents faster and cheaper by about ten times. Agents, people and shells
drive it through a small HTTP API and a CLI.

## Status

The driver service, the CLI, the guardrails, and the evals work on a
local machine. An MCP adapter, a web UI, and voice come next, per
[the roadmap](docs/roadmap.md).

## Quick start

It needs Node 24. The install reads a dev package from GitHub Packages,
so set up a `read:packages` token first, as
[the toolchain guide](docs/guides/toolchain.md#set-up-the-package-token)
shows. Then install the packages and Chromium, and run the demo:

```sh
npm install
npx playwright install chromium
npm run demo
```

`npm run demo` runs one hard-coded goal on a local fixture page and
prints the step log. With a key, the reflex and the planner run live
models through the OpenCode Console. Without one, both run as test fakes.
`--reflex=fake` and `--planner=fake` force either fake.
[Architecture](docs/reference/architecture.md#models) says where the key
comes from, and `.env.example` lists every setting.

To run the driver as a service, start it with a token. The service needs
a model key.

```sh
export BROWSER_DRIVER_TOKEN="$(openssl rand -hex 16)"
npm run service
```

Then, in a second shell, send it a goal with the same token:

```sh
export BROWSER_DRIVER_TOKEN="<the same token>"
npm run --silent cli -- run --goal "Order a latte" \
  --url "file://$PWD/fixtures/latte.html" --allowlist file
```

[Run the service](docs/guides/run-the-service.md) covers the HTTP API,
the event stream, profiles, and a manual login.

## Develop

In a new worktree, run `scripts/worktree-setup.sh`. It installs the
packages and the Chromium build the pinned Playwright wants. In a fresh
clone, run `make hooks` once.

```sh
npm run typecheck
npm test
npm run eval
```

- `npm test` runs the unit and browser tests, one file at a time. Browser files
  that run side by side slow each other's launches past the 5 s test default.
- `npm run eval` runs seven goal scenarios in a real browser with scripted
  models. The run is deterministic and runs in CI. Add `--live` to use the
  real models for a manual check, as [the evals readme](evals/README.md)
  explains.
- `make lint` runs the shared checks from `template.mk`, then the prose
  lint.
- `scripts/gate.sh full` runs `make ci`, which mirrors CI.

[The toolchain guide](docs/guides/toolchain.md) covers the token, the
lint, the gate, the hooks, and the template sync.

## Docs

[docs/README.md](docs/README.md) indexes every guide, reference page, the
roadmap, and the decision record in `docs/adr/`.
