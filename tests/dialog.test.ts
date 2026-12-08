// Native page dialogs, in a real browser. Playwright dismisses a dialog when
// nothing listens, so these tests pin what the driver does instead: it answers,
// records, and asks the run's gate before an irreversible confirm.

import { readFileSync } from "node:fs";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { chromium, type Browser, type Page } from "playwright";
import { afterAll, afterEach, beforeAll, describe, expect, it } from "vitest";
import { PlaywrightDriver } from "../src/driver/playwright.ts";
import { ReflexLoop } from "../src/loop.ts";
import type { LoopOptions } from "../src/loop.ts";
import { FakePlanner } from "../src/planner/fake.ts";
import { FakeReflex } from "../src/reflex/fake.ts";
import type { ApprovalRequest, StepRecord } from "../src/types.ts";

const fixture = readFileSync(new URL("../fixtures/dialogs.html", import.meta.url), "utf8");
const other = "<!doctype html><html><head><title>Other</title></head><body><p>other page</p></body></html>";

class CaptureLog {
  readonly records: StepRecord[] = [];
  write(record: StepRecord): void {
    this.records.push(record);
  }
}

let server: ReturnType<typeof createServer>;
let browser: Browser;
let base = "";
const pages: Page[] = [];

beforeAll(async () => {
  server = createServer((request, response) => {
    response.setHeader("content-type", "text/html");
    response.end(request.url === "/dialogs" ? fixture : other);
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
  browser = await chromium.launch();
});

afterEach(async () => {
  for (const page of pages.splice(0)) await page.close().catch(() => undefined);
});

afterAll(async () => {
  await browser.close();
  await new Promise<void>((resolve) => server.close(() => resolve()));
});

async function open(): Promise<{ page: Page; driver: PlaywrightDriver }> {
  const page = await browser.newPage();
  pages.push(page);
  await page.goto(`${base}/dialogs`, { waitUntil: "load" });
  return { page, driver: new PlaywrightDriver(page) };
}

async function refFor(driver: PlaywrightDriver, name: string): Promise<string> {
  const observation = await driver.observe();
  return observation.elements.find((element) => element.name === name)?.ref as string;
}

async function run(driver: PlaywrightDriver, pick: RegExp, gate?: LoopOptions["gate"]): Promise<StepRecord[]> {
  const log = new CaptureLog();
  const loop = new ReflexLoop({
    goal: "Use the dialogs page",
    reflex: new FakeReflex({ rules: [{ pick }] }),
    planner: new FakePlanner({}),
    driver,
    log,
    maxSteps: 1,
    gate,
  });
  await loop.run();
  return log.records;
}

describe("native dialogs", () => {
  it("accepts a confirm and records it in the step log", async () => {
    const { page, driver } = await open();

    const records = await run(driver, /delete item/i);
    expect(records).toHaveLength(1);
    expect(records[0]?.result).toContain('dialog confirm "Delete this item?" accepted');
    expect(await page.locator("#status").textContent()).toBe("confirmed");
  });

  it("dismisses an irreversible confirm the human denies, and records the gate question", async () => {
    const { page, driver } = await open();
    const ref = await refFor(driver, "Delete item");
    const asked: ApprovalRequest[] = [];

    const records = await run(driver, /delete item/i, {
      approve: async (request) => {
        asked.push(request);
        return false;
      },
    });

    expect(asked).toHaveLength(1);
    expect(asked[0]?.question).toBe('Approve this dialog: confirm "Delete this item?"');
    expect(asked[0]?.action).toMatchObject({ kind: "click", ref });
    expect(records[0]?.result).toContain('dialog confirm "Delete this item?" dismissed');
    expect(await page.locator("#status").textContent()).toBe("cancelled");
  });

  it("dismisses when the gate throws, instead of hanging the page", async () => {
    const { page, driver } = await open();

    const records = await run(driver, /delete item/i, {
      approve: async () => {
        throw new Error("the approval service is down");
      },
    });

    expect(records[0]?.result).toContain('dialog confirm "Delete this item?" dismissed (the approval gate failed: the approval service is down)');
    expect(await page.locator("#status").textContent()).toBe("cancelled");
  });

  it("answers a prompt with an empty string and records it", async () => {
    const { page, driver } = await open();

    const records = await run(driver, /ask name/i);
    expect(records[0]?.result).toContain('dialog prompt "Your name?" answered ""');
    expect(await page.locator("#status").textContent()).toBe("name:");
  });

  it("accepts an alert", async () => {
    const { page, driver } = await open();

    const records = await run(driver, /show alert/i);
    expect(records[0]?.result).toContain('dialog alert "Saved." accepted');
    expect(await page.locator("#status").textContent()).toBe("alerted");
  });

  it("accepts a beforeunload so a navigation is not stuck", async () => {
    const { driver } = await open();
    const alertRef = await refFor(driver, "Show alert");
    await driver.execute({ kind: "click", ref: alertRef, label: 'click button "Show alert"' });
    await driver.settle();
    expect((await driver.observe()).dialogs.map((dialog) => dialog.type)).toEqual(["alert"]);

    await driver.execute({ kind: "goto", url: `${base}/other`, label: "open the other page" });
    const after = await driver.observe();
    expect(after.url).toBe(`${base}/other`);
    expect(after.dialogs.map((dialog) => dialog.type)).toEqual(["beforeunload"]);
  });

  it("dismisses when the dialog policy throws, instead of leaving the page paused", async () => {
    const { page, driver } = await open();
    const ref = await refFor(driver, "Delete item");
    driver.setDialogPolicy({
      answer: async () => {
        throw new Error("no gate here");
      },
    });

    await driver.execute({ kind: "click", ref, label: 'click button "Delete item"' });
    await driver.settle();
    const after = await driver.observe();
    expect(await page.locator("#status").textContent()).toBe("cancelled");
    expect(after.dialogs[0]).toMatchObject({ type: "confirm", accepted: false });
    expect(after.dialogs[0]?.note).toContain("the dialog policy failed: no gate here");
  });
});
