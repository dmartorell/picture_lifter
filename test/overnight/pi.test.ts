import { expect, it } from "vitest";
import type { PiAttemptInput } from "../../src/overnight/types.js";
import { PiClient } from "../../src/overnight/pi.js";

const input: PiAttemptInput = { issue: { number: 2, title: "Ticket", body: "Acceptance criteria", labels: [], openBlockerCount: 0 }, worktree: { path: "/tmp/work", branch: "b" }, remainingBudget: 8 };

it("builds an implementation prompt and aggregates session costs", async () => {
  let prompt = "";
  const session = { subscribe: (listener: (event: unknown) => void) => { listener({ type: "message_end", message: { usage: { cost: { total: 1.5 } } } }); return () => undefined; }, prompt: async (value: string) => { prompt = value; } };
  const client = new PiClient(async () => ({ session, extensionsResult: {} } as never));
  await expect(client.runAttempt(input)).resolves.toMatchObject({ cost: 1.5, sessionId: expect.any(String), physicalValidationRequired: false });
  expect(prompt).toContain("Acceptance criteria");
  expect(prompt).toContain("tests");
  expect(prompt).toContain("commit");
  expect(prompt).toContain("physical validation");
});
