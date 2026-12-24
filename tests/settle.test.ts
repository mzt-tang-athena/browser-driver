import { readFileSync } from "node:fs";
import { chromium, type Browser, type Page } from "playwright";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { ACTION_TIMEOUT_MS, describeSettleExpiry } from "../src/actuator.ts";
import { PlaywrightDriver } from "../src/driver/playwright.ts";

const HELD_MS = 400;
const RUNS = 20;
const THROTTLE = 4;
const OLD_FIXED_SLEEP_MS = 250;
const ORIGIN = "http://fixture.test";
const html = readFileSync(new URL("../fixtures/late-render.html", import.meta.url), "utf8");

let browser: Browser;

beforeAll(async () => {
  browser = await chromium.launch();
});

afterAll(async () => {
  await browser.close();
});

async function openFixture(throttle: number): Promise<{ page: Page; driver: PlaywrightDriver }> {
  const page = await browser.newPage();
  await page.route(`${ORIGIN}/**`, async (route) => {
    const path = new URL(route.request().url()).pathname;
    if (path === "/answer") {
      await new Promise((resolve) => setTimeout(resolve, HELD_MS));
      await route.fulfill({ contentType: "text/plain", body: "Answer arrived" });
      return;
    }
    if (path === "/next") {
      await route.fulfill({ contentType: "text/html", body: "<!doctype html><title>Next</title><h1>Next page arrived</h1>" });
      return;
    }
    await route.fulfill({ contentType: "text/html", body: html });
  });
  await page.goto(`${ORIGIN}/`, { waitUntil: "load" });
  if (throttle > 1) {
    const session = await page.context().newCDPSession(page);
    await session.send("Emulation.setCPUThrottlingRate", { rate: throttle });
  }
  return { page, driver: new PlaywrightDriver(page) };
}

async function clickAndRead(driver: PlaywrightDriver, name: string): Promise<{ changed: boolean; outline: string }> {
  const before = await driver.observe();
  const ref = before.elements.find((element) => element.name === name)?.ref as string;
  expect(ref).toBeTruthy();
  await driver.execute({ kind: "click", ref, role: "button", label: `click button "${name}"` });
  await driver.settle();
  const after = await driver.observe();
  return { changed: after.fingerprint !== before.fingerprint, outline: after.fullOutline };
}

const scenarios = [
  { label: "a fetch the route holds", button: "Load answer", expected: "Answer arrived" },
  { label: "a transition that ends later", button: "Fade out", expected: "Fade finished" },
  { label: "a navigation after a held fetch", button: "Leave after answer", expected: "Next page arrived" },
];

describe("settle waits on the page's own signals, not a fixed sleep, when the change renders after a held fetch or running transition", () => {
  for (const { label, button, expected } of scenarios) {
    describe(`with ${label}, CPU throttled ${THROTTLE}x`, () => {
      it.each(Array.from({ length: RUNS }, (_, index) => index + 1))("reads the change on run %i", async () => {
        const { page, driver } = await openFixture(THROTTLE);
        try {
          const result = await clickAndRead(driver, button);
          expect(result.outline).toContain(expected);
          expect(result.changed).toBe(true);
        } finally {
          await page.close();
        }
      });
    });
  }

  it("reports an expired cap when a fetch never ends, and not when the page settles", async () => {
    const { page, driver } = await openFixture(1);
    const hung: Array<() => void> = [];
    await page.unroute(`${ORIGIN}/**`);
    await page.route(`${ORIGIN}/**`, async (route) => {
      const path = new URL(route.request().url()).pathname;
      if (path === "/hang") {
        await new Promise<void>((resolve) => hung.push(resolve));
        await route.abort().catch(() => {});
        return;
      }
      await route.fulfill({ contentType: "text/html", body: html });
    });
    try {
      const calm = await driver.settle();
      expect(calm).toEqual({ expired: false, pendingRequests: 0 });

      const before = await driver.observe();
      const ref = before.elements.find((element) => element.name === "Never answer")?.ref as string;
      await driver.execute({ kind: "click", ref, role: "button", label: 'click button "Never answer"' });
      const started = performance.now();
      const outcome = await driver.settle();
      const waited = performance.now() - started;

      expect(outcome).toEqual({ expired: true, pendingRequests: 1 });
      expect(waited).toBeGreaterThanOrEqual(ACTION_TIMEOUT_MS - 250);
      expect(describeSettleExpiry(outcome)).toContain("settle gave up after 5000 ms with 1 request still in flight");
    } finally {
      for (const release of hung) release();
      await page.close();
    }
  }, ACTION_TIMEOUT_MS * 3);

  it("settles a static page faster than the old quarter second", async () => {
    const { page, driver } = await openFixture(1);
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
      await page.close();
    }
  });
});
