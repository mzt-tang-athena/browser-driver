// The Playwright driver: the one place that owns a Page.
// It wraps the eyes and the actuator behind the Driver port.

import type { Dialog, Page } from "playwright";
import { execute, settle, watchPage, type SettleOutcome } from "../actuator.ts";
import { observe } from "../eyes.ts";
import type { BrowserAction, DialogAnswer, DialogPolicy, DialogType, Observation, PageDialog } from "../types.ts";
import type { Driver } from "./driver.ts";

const firstLine = (text: string): string => String(text).split("\n")[0] as string;

export class PlaywrightDriver implements Driver {
  private policy: DialogPolicy | null = null;
  private readonly dialogs: PageDialog[] = [];

  constructor(
    private readonly page: Page,
    private readonly options: { settleCapMs?: number } = {},
  ) {
    watchPage(page);
    page.on("dialog", (dialog) => void this.answer(dialog));
  }

  async observe(): Promise<Observation> {
    const observation = await observe(this.page);
    return { ...observation, dialogs: this.dialogs.splice(0) };
  }

  execute(action: BrowserAction): Promise<void> {
    return execute(this.page, action);
  }

  settle(): Promise<SettleOutcome> {
    return settle(this.page, this.options.settleCapMs);
  }

  setDialogPolicy(policy: DialogPolicy | null): void {
    this.policy = policy;
  }

  // Playwright pauses the page until the dialog is answered, so this runs while
  // an action or a navigation waits. It never throws: an answer is always given.
  private async answer(dialog: Dialog): Promise<void> {
    const type = dialog.type() as DialogType;
    const message = dialog.message();
    let answer: DialogAnswer = { accept: true };
    try {
      answer = (await this.policy?.answer({ type, message, url: this.page.url() })) ?? { accept: true };
    } catch (error) {
      answer = { accept: false, note: `the dialog policy failed: ${firstLine(error instanceof Error ? error.message : String(error))}` };
    }

    const text = type === "prompt" ? (answer.text ?? "") : null;
    try {
      if (answer.accept) await dialog.accept(text ?? undefined);
      else await dialog.dismiss();
    } catch (error) {
      answer = { accept: false, note: `the dialog could not be answered: ${firstLine(error instanceof Error ? error.message : String(error))}` };
    }
    this.dialogs.push({ type, message, answer: answer.accept ? text : null, accepted: answer.accept, note: answer.note ?? null });
  }
}
