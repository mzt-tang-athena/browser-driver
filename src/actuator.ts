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

const OPEN_BY_DESIGN = "eventsource";

interface Activity {
  inFlight: Set<Request>;
  idle: Array<() => void>;
}

const activity = new WeakMap<Page, Activity>();

export function watchPage(page: Page): Activity {
  const known = activity.get(page);
  if (known) return known;
  const state: Activity = { inFlight: new Set(), idle: [] };
  const done = (request: Request): void => {
    state.inFlight.delete(request);
    if (state.inFlight.size === 0) for (const wake of state.idle.splice(0)) wake();
  };
  page.on("request", (request) => {
    if (request.resourceType() === OPEN_BY_DESIGN) return;
    state.inFlight.add(request);
  });
  page.on("requestfinished", done);
  page.on("requestfailed", done);
  activity.set(page, state);
  return state;
}

const FINITE_ANIMATIONS_IN_PAGE = `(async () => {
  const finite = () =>
    document.getAnimations().filter((animation) => {
      const end = animation.effect && animation.effect.getComputedTiming().endTime;
      return (animation.playState === "running" || animation.playState === "pending") && typeof end === "number" && Number.isFinite(end);
    });
  for (let pending = finite(); pending.length > 0; pending = finite()) {
    await Promise.allSettled(pending.map((animation) => animation.finished));
  }
})()`;

const ONE_PAINTED_FRAME_IN_PAGE = "new Promise((resolve) => requestAnimationFrame(() => resolve()))";

export const CONTEXT_LOSSES_BEFORE_SETTLE_GIVES_UP = 3;

export type SettleOutcome =
  | { expired: false }
  | { expired: true; capMs: number; cause: "requests"; pendingRequests: number }
  | { expired: true; capMs: number; cause: "load" | "animations" | "frame" | "navigation" };

export type ExpiredSettle = Extract<SettleOutcome, { expired: true }>;

function expiryReason(outcome: ExpiredSettle): string {
  switch (outcome.cause) {
    case "requests":
      return `${outcome.pendingRequests} request${outcome.pendingRequests === 1 ? "" : "s"} still in flight`;
    case "load":
      return "the page's load event still pending";
    case "animations":
      return "an animation still running";
    case "frame":
      return "no frame painted, as in a hidden tab";
    case "navigation":
      return `the page's context lost ${CONTEXT_LOSSES_BEFORE_SETTLE_GIVES_UP} times to navigations`;
  }
}

export function describeSettleExpiry(outcome: ExpiredSettle): string {
  return `settle gave up within its ${outcome.capMs} ms cap with ${expiryReason(outcome)}, so the page may be half-settled`;
}

const CAPPED = Symbol("capped");

async function withinCap<T>(work: Promise<T>, ms: number): Promise<T | typeof CAPPED> {
  let timer: NodeJS.Timeout | undefined;
  const capped = new Promise<typeof CAPPED>((resolve) => {
    timer = setTimeout(() => resolve(CAPPED), ms);
  });
  try {
    return await Promise.race([work, capped]);
  } finally {
    clearTimeout(timer);
  }
}

export async function settle(page: Page, capMs: number = ACTION_TIMEOUT_MS): Promise<SettleOutcome> {
  const state = watchPage(page);
  const deadline = Date.now() + capMs;
  const remaining = (): number => Math.max(deadline - Date.now(), 0);
  const waitInPage = (source: string): Promise<boolean | typeof CAPPED> => withinCap(page.evaluate(source).then(() => true, () => false), remaining());
  let contextLosses = 0;
  while (!page.isClosed()) {
    const loaded = await withinCap(page.waitForLoadState("load").catch(() => undefined), remaining());
    if (loaded === CAPPED) return { expired: true, capMs, cause: "load" };
    if (state.inFlight.size > 0) {
      let wake: () => void = () => undefined;
      const idle = new Promise<void>((resolve) => {
        wake = resolve;
        state.idle.push(resolve);
      });
      const drained = await withinCap(idle, remaining());
      const index = state.idle.indexOf(wake);
      if (index >= 0) state.idle.splice(index, 1);
      if (drained === CAPPED) return { expired: true, capMs, cause: "requests", pendingRequests: state.inFlight.size };
      continue;
    }
    const animationsDone = await waitInPage(FINITE_ANIMATIONS_IN_PAGE);
    if (animationsDone === CAPPED) return { expired: true, capMs, cause: "animations" };
    const painted = animationsDone && (await waitInPage(ONE_PAINTED_FRAME_IN_PAGE));
    if (painted === CAPPED) return { expired: true, capMs, cause: "frame" };
    if (!painted) {
      contextLosses += 1;
      if (contextLosses >= CONTEXT_LOSSES_BEFORE_SETTLE_GIVES_UP) return { expired: true, capMs, cause: "navigation" };
      continue;
    }
    if (state.inFlight.size === 0) return { expired: false };
  }
  return { expired: false };
}
