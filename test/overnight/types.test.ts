import { describe, expect, it } from "vitest";
import { isTerminalOutcome } from "../../src/overnight/types.js";

it("recognizes every non-runnable issue outcome", () => {
  expect(isTerminalOutcome("merged")).toBe(true);
  expect(isTerminalOutcome("physical-validation")).toBe(true);
  expect(isTerminalOutcome("budget-exhausted")).toBe(true);
  expect(isTerminalOutcome("retry-exhausted")).toBe(true);
  expect(isTerminalOutcome("running")).toBe(false);
});
