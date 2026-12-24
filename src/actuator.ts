// The actuator: run one action in the browser. Ported from the work repo (lib/actions.mjs),
// with scroll added and the human-input kind handled by the loop, not the browser.

import type { Page, Request } from "playwright";
import type { BrowserAction } from "./types.ts";

export const ACTION_TIMEOUT_MS = 5000;
// Radios and checkboxes that sit visually hidden behind a styled label cannot take a pointer click.
const HIDDEN_INPUT_TIMEOUT_MS = 1500;
const JS_CLICK_ROLES = new Set(["radio", "checkbox", "switch"]);
const SCROLL_PIXELS = 600;

async function click(page: Page, ref: string, role: string | undefined): Promise<void> {
  const locator = page.locator(`aria-ref=${ref}`);
  try {
    await locator.click({ timeout: role && JS_CLICK_ROLES.has(role) ? HIDDEN_INPUT_TIMEOUT_MS : ACTION_TIMEOUT_MS });
  } catch (error) {
    if (!role || !JS_CLICK_ROLES.has(role)) throw error;
    // A hidden radio fails its pointer click, so the JS click fallback should not wait the full timeout.
    await locator.evaluate((element) => element.click(), undefined, { timeout: ACTION_TIMEOUT_MS });
  }
}

/** Runs the browser part of an action. The done, blocked and human-input kinds never reach this. */
export async function execute(page: Page, action: BrowserAction): Promise<void> {
  switch (action.kind) {
    case "click":
      return click(page, action.ref, action.role);
    case "type": {
      const locator = page.locator(`aria-ref=${action.ref}`);
      await locator.fill(action.text, { timeout: ACTION_TIMEOUT_MS });
      // Many forms validate on blur and keep the next step disabled until then.
      await locator.blur({ timeout: ACTION_TIMEOUT_MS }).catch(() => {});
      return undefined;
    }
    case "select": {
      const locator = page.locator(`aria-ref=${action.ref}`);
      await locator.selectOption({ label: action.option }, { timeout: ACTION_TIMEOUT_MS });
      return undefined;
    }
    case "goto": {
      const url = new URL(action.url, page.url()).href;
      await page.goto(url, { waitUntil: "domcontentloaded", timeout: ACTION_TIMEOUT_MS * 3 });
      return undefined;
    }
    case "scroll": {
      if (action.direction === "up") await page.mouse.wheel(0, -SCROLL_PIXELS);
      else await page.mouse.wheel(0, SCROLL_PIXELS);
      return undefined;
    }
    case "wait":
      return new Promise((resolve) => setTimeout(resolve, 2000));
    default: {
      const never: never = action;
      throw new Error(`Unknown action kind "${JSON.stringify(never)}".`);
    }
  }
}

// Requests that stay open by design never end, so they are not a sign of work in flight.
const OPEN_BY_DESIGN = new Set(["eventsource", "websocket"]);

interface Activity {
  inFlight: Set<Request>;
  started: number;
  idle: Array<() => void>;
}

const activity = new WeakMap<Page, Activity>();

/** Starts counting the page's requests. Call it before the first action so a request the action starts is seen. */
export function watchPage(page: Page): Activity {
  const known = activity.get(page);
  if (known) return known;
  const state: Activity = { inFlight: new Set(), started: 0, idle: [] };
  const done = (request: Request): void => {
    state.inFlight.delete(request);
    if (state.inFlight.size === 0) for (const wake of state.idle.splice(0)) wake();
  };
  page.on("request", (request) => {
    if (OPEN_BY_DESIGN.has(request.resourceType())) return;
    state.inFlight.add(request);
    state.started += 1;
  });
  page.on("requestfinished", done);
  page.on("requestfailed", done);
  activity.set(page, state);
  return state;
}

// Runs in the page, as source text because the repo's TypeScript has no DOM types.
// Resolves once every finite animation has ended and one frame has painted.
const ANIMATIONS_AND_FRAME = `async (capMs) => {
  const finite = () =>
    document.getAnimations().filter((animation) => {
      const end = animation.effect && animation.effect.getComputedTiming().endTime;
      return (animation.playState === "running" || animation.playState === "pending") && typeof end === "number" && Number.isFinite(end);
    });
  const work = (async () => {
    for (let pending = finite(); pending.length > 0; pending = finite()) {
      await Promise.allSettled(pending.map((animation) => animation.finished));
    }
    await new Promise((resolve) => requestAnimationFrame(() => resolve()));
  })();
  await Promise.race([work, new Promise((resolve) => setTimeout(resolve, capMs))]);
}`;

/**
 * Waits for the page to settle after an action: no request in flight, every finite
 * animation ended, and one frame painted. A round that sees a new request starts over.
 * The action timeout bounds the wait, so a request that never ends cannot hang a step.
 */
export async function settle(page: Page): Promise<void> {
  const state = watchPage(page);
  const deadline = Date.now() + ACTION_TIMEOUT_MS;
  const remaining = (): number => Math.max(deadline - Date.now(), 0);
  let evaluateFailures = 0;
  while (remaining() > 0 && !page.isClosed()) {
    await page.waitForLoadState("load", { timeout: remaining() }).catch(() => {});
    const startedBefore = state.started;
    if (state.inFlight.size > 0) {
      let timer: NodeJS.Timeout | undefined;
      let wake: (() => void) | undefined;
      const capped = new Promise<void>((resolve) => {
        timer = setTimeout(resolve, remaining());
      });
      const idle = new Promise<void>((resolve) => {
        wake = resolve;
        state.idle.push(resolve);
      });
      await Promise.race([idle, capped]);
      clearTimeout(timer);
      const index = state.idle.indexOf(wake as () => void);
      if (index >= 0) state.idle.splice(index, 1);
      continue;
    }
    // A navigation destroys the page's context mid-wait. Go round again to wait for the new document.
    const evaluated = await page.evaluate(`(${ANIMATIONS_AND_FRAME})(${remaining()})`).then(() => true, () => false);
    if (!evaluated) {
      evaluateFailures += 1;
      if (evaluateFailures >= 3) return;
      continue;
    }
    if (state.inFlight.size === 0 && state.started === startedBefore) return;
  }
}
