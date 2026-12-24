# Architecture

browser-driver runs an agent loop in a real browser, behind a small HTTP
API. This page names the parts, the models, and the limits the loop keeps.

## Why the split

Agents that drive a browser with a big model alone are slow and costly.
Most browsing decisions are small. A cheap reflex model answers them,
and the planner only steps in when needed. That split makes browser
agents faster and cheaper by about ten times.

## Parts

| Part | What it does |
| --- | --- |
| Driver service | Playwright, persistent browser profiles, and a small HTTP API |
| Loop | Observe, ask the reflex, act, escalate to the planner, verify |
| CLI | A thin client over the HTTP API for people and shells |

Playwright does the acting. The reflex model (Jev API) makes the routine
decisions. The planner model handles hard steps, writes text, and
verifies the goal. [ADR 0003](../adr/0003-reflex-and-planner-are-separate-roles.md)
splits the two roles. The parts still to come are on
[the roadmap](../roadmap.md).

## Models

The reflex runs the live Jev model. The planner runs a live chat model.
Both go through the OpenCode Console with one key, as
[ADR 0006](../adr/0006-reflex-runs-jev-via-opencode-console.md) sets out.

- The key comes from `OPENCODE_API_KEY`, in `.env` or in the environment.
  A value in `.env` wins.
- Without that variable, the key comes from the local OpenCode credential
  store.
- The service needs a key. A run with no key ends in an error before
  it opens a browser.
- `npm run demo` runs both models as test fakes when no key resolves.
  `--reflex=fake` and `--planner=fake` force either fake there.

`.env.example` lists the model names, the endpoints, and every other
setting.

## Guardrails

- An allowlist bounds navigation.
- An approval gate pauses before an irreversible action.
- Step and cost caps stop a run.
- The step log masks typed values, per
  [ADR 0009](../adr/0009-step-logs-mask-typed-values.md).
- The service sets the gate and the allowlist for each run.

The loop's ported limits and the human-input action are in
[ADR 0005](../adr/0005-port-tested-limits-and-add-human-input.md).

## Native page dialogs

The driver accepts and logs native page dialogs. An irreversible confirm
or prompt asks the gate first, and a denial dismisses the dialog.
[The dialog ADR](../adr/20261208-driver-answers-native-dialogs.md) has the
details.

## Settling after an action

After each action the driver waits on the page's own state. It waits for
the `load` state, then until no request is in flight and every finite
animation has ended, then one painted frame. A request the wait sees
start restarts it. The action timeout of five seconds bounds the whole
wait, so a request that never ends cannot hang a step. When the cap ends
the wait with work still pending, the step result in the run log says
"settle gave up after 5000 ms", and a client action's step event says the
same, so a half-settled read is never silent. Event streams and
web sockets stay open by design and do not count. Animations in
iframes are not counted, and a page in a hidden tab paints no frame, so
the cap ends that wait. A change that only a
bare page timer makes has no signal to wait on, so a step can still read
it late.

## Related repos

- `mzt-tang-athena/contracts` holds shared schemas, one package per
  domain. The run event schema lives there, per
  [ADR 0004](../adr/0004-event-schema-lives-in-contracts.md).
- A private work repo is the work sibling. We port its tested constants
  and patterns. These cover menu chunking at 24 options, escalation
  thresholds, flow recording with stable locators, and per-run stats.
