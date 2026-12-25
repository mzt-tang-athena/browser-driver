import { readFileSync } from "node:fs";
import { chromium, type Browser, type Page } from "playwright";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { CONTEXT_LOSSES_BEFORE_SETTLE_GIVES_UP } from "../src/actuator.ts";
import { PlaywrightDriver } from "../src/driver/playwright.ts";

const FRAMES_BEFORE_ANSWER = 3;
const RUNS = 20;
const THROTTLE = 4;
const OLD_FIXED_SLEEP_MS = 250;
const SHORT_CAP_MS = 300;
const STREAM_CAP_MS = 2000;
const RENAVIGATING_CAP_MS = 3000;
const ORIGIN = "http://fixture.test";
const html = readFileSync(new URL("../fixtures/late-render.html", import.meta.url), "utf8");
const renavigating =
  "<!doctype html><title>Again</title><style>@keyframes pulse { to { opacity: 0.2; } } h1 { animation: pulse 2000ms linear; }</style>" +
  '<h1>Again</h1><script>setTimeout(() => location.replace("/again"), 100);</script>';

let browser: Browser;

beforeAll(async () => {
  browser = await chromium.launch();
});

afterAll(async () => {
  await browser.close();
});

interface Fixture {
  page: Page;
  driver: PlaywrightDriver;
  answer: () => void;
  close: () => Promise<void>;
}

async function openFixture(throttle: number, options: { settleCapMs?: number; path?: string } = {}): Promise<Fixture> {
  const page = await browser.newPage();
  const held: Array<() => void> = [];
  let answer: () => void = () => undefined;
  const answered = new Promise<void>((resolve) => {
    answer = resolve;
  });
  await page.route(`${ORIGIN}/**`, async (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path === "/answer") {
      await answered;
      await route.fulfill({ contentType: "text/plain", body: "Answer arrived" });
      return;
    }
    if (path === "/hang" || path === "/stream") {
      await new Promise<void>((resolve) => held.push(resolve));
      await route.abort().catch(() => {});
      return;
    }
    if (path === "/next") {
      await route.fulfill({ contentType: "text/html", body: "<!doctype html><title>Next</title><h1>Next page arrived</h1>" });
      return;
    }
    if (path === "/again") {
      await route.fulfill({ contentType: "text/html", body: renavigating });
      return;
    }
    if (path === "/stuck") {
      await route.fulfill({ contentType: "text/html", body: '<!doctype html><title>Stuck</title><img src="/hang" alt="never loads">' });
      return;
    }
    await route.fulfill({ contentType: "text/html", body: html });
  });
  await page.goto(`${ORIGIN}${options.path ?? "/"}`, { waitUntil: "load" });
  if (throttle > 1) {
    const session = await page.context().newCDPSession(page);
    await session.send("Emulation.setCPUThrottlingRate", { rate: throttle });
  }
  const close = async (): Promise<void> => {
    for (const release of held.splice(0)) release();
    await page.close();
  };
  return { page, driver: new PlaywrightDriver(page, { settleCapMs: options.settleCapMs }), answer, close };
}

async function click(driver: PlaywrightDriver, name: string): Promise<string> {
  const before = await driver.observe();
  const ref = before.elements.find((element) => element.name === name)?.ref as string;
  expect(ref).toBeTruthy();
  await driver.execute({ kind: "click", ref, role: "button", label: `click button "${name}"` });
  return before.fingerprint;
}

const framesInPage = (count: number): string =>
  `new Promise((resolve) => { let left = ${count}; const next = () => (left-- ? requestAnimationFrame(next) : resolve()); next(); })`;

async function clickAndRead(
  { page, driver, answer }: Fixture,
  name: string,
): Promise<{ returnedBeforeAnswer: boolean; changed: boolean; outline: string }> {
  const fingerprint = await click(driver, name);
  let returned = false;
  const settled = driver.settle().then(() => {
    returned = true;
  });
  await page.evaluate(framesInPage(FRAMES_BEFORE_ANSWER));
  const returnedBeforeAnswer = returned;
  answer();
  await settled;
  const after = await driver.observe();
  return { returnedBeforeAnswer, changed: after.fingerprint !== fingerprint, outline: after.fullOutline };
}

const scenarios = [
  { label: "a fetch the route holds", button: "Load answer", expected: "Answer arrived", holdsAnswer: true },
  { label: "a transition that ends later", button: "Fade out", expected: "Fade finished", holdsAnswer: false },
  { label: "a navigation after a held fetch", button: "Leave after answer", expected: "Next page arrived", holdsAnswer: true },
];

describe("settle waits on the page's own signals, not a fixed sleep, when the change renders after a held fetch or running transition", () => {
  for (const { label, button, expected, holdsAnswer } of scenarios) {
    describe(`with ${label}, CPU throttled ${THROTTLE}x`, () => {
      it.each(Array.from({ length: RUNS }, (_, index) => index + 1))("reads the change on run %i", async () => {
        const fixture = await openFixture(THROTTLE);
        try {
          const result = await clickAndRead(fixture, button);
          if (holdsAnswer) expect(result.returnedBeforeAnswer).toBe(false);
          expect(result.outline).toContain(expected);
          expect(result.changed).toBe(true);
        } finally {
          await fixture.close();
        }
      });
    });
  }

  it("follows a navigation that starts while it waits on a transition", async () => {
    const { driver, close } = await openFixture(1);
    try {
      await click(driver, "Leave during fade");
      expect(await driver.settle()).toEqual({ expired: false });
      expect((await driver.observe()).fullOutline).toContain("Next page arrived");
    } finally {
      await close();
    }
  });

  it("does not wait on an event stream the page holds open", async () => {
    const { page, driver, close } = await openFixture(1, { settleCapMs: STREAM_CAP_MS });
    try {
      const streamSeen = page.waitForRequest((request) => request.resourceType() === "eventsource");
      await click(driver, "Open stream");
      await streamSeen;
      expect(await driver.settle()).toEqual({ expired: false });
      expect((await driver.observe()).fullOutline).toContain("Stream opened");
    } finally {
      await close();
    }
  });

  it("settles a static page faster than the old quarter second", async () => {
    const { driver, close } = await openFixture(1);
    try {
      const samples: number[] = [];
      for (let run = 0; run < 10; run += 1) {
        const started = performance.now();
        await driver.settle();
        samples.push(performance.now() - started);
      }
      samples.sort((a, b) => a - b);
      expect(samples[Math.floor(samples.length / 2)]).toBeLessThan(OLD_FIXED_SLEEP_MS);
    } finally {
      await close();
    }
  });
});

describe("settle names why its cap ran out", () => {
  it("reports a fetch that never ends, after the full cap, and nothing when the page settles", async () => {
    const { driver, close } = await openFixture(1, { settleCapMs: SHORT_CAP_MS });
    try {
      expect(await driver.settle()).toEqual({ expired: false });

      await click(driver, "Never answer");
      const started = performance.now();
      const outcome = await driver.settle();
      const waited = performance.now() - started;

      expect(outcome).toEqual({ expired: true, capMs: SHORT_CAP_MS, cause: "requests", pendingRequests: 1 });
      expect(waited).toBeGreaterThanOrEqual(SHORT_CAP_MS - 5);
    } finally {
      await close();
    }
  });

  it("reports a page whose load event never fires", async () => {
    const { driver, close } = await openFixture(1, { settleCapMs: SHORT_CAP_MS });
    try {
      await driver.execute({ kind: "goto", url: "/stuck", label: "go to /stuck" });
      expect(await driver.settle()).toEqual({ expired: true, capMs: SHORT_CAP_MS, cause: "load" });
    } finally {
      await close();
    }
  });

  it("reports a transition that outlasts the cap", async () => {
    const { driver, close } = await openFixture(1, { settleCapMs: SHORT_CAP_MS });
    try {
      await click(driver, "Fade for eight seconds");
      expect(await driver.settle()).toEqual({ expired: true, capMs: SHORT_CAP_MS, cause: "animations" });
    } finally {
      await close();
    }
  });

  it("reports a page whose animation frames never come, as in a hidden tab", async () => {
    const { page, driver, close } = await openFixture(1, { settleCapMs: SHORT_CAP_MS });
    try {
      await page.evaluate("window.requestAnimationFrame = () => 0");
      expect(await driver.settle()).toEqual({ expired: true, capMs: SHORT_CAP_MS, cause: "frame" });
    } finally {
      await close();
    }
  });

  it(`reports a page that loses its context ${CONTEXT_LOSSES_BEFORE_SETTLE_GIVES_UP} times to navigations`, async () => {
    const { driver, close } = await openFixture(1, { settleCapMs: RENAVIGATING_CAP_MS, path: "/again" });
    try {
      expect(await driver.settle()).toEqual({ expired: true, capMs: RENAVIGATING_CAP_MS, cause: "navigation" });
    } finally {
      await close();
    }
  });
});
