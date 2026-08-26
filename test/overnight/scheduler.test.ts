import { expect, it } from "vitest";
import { Scheduler } from "../../src/overnight/scheduler.js";
import type { GitHubPort, RunnerIssue } from "../../src/overnight/types.js";

const issue = (number: number, labels = ["ready-for-agent"]): RunnerIssue => ({ number, title: `#${number}`, body: "", labels, openBlockerCount: 0 });

function github(issues: RunnerIssue[], blockers: Record<number, number> = {}): GitHubPort {
  return {
    listReadyIssues: async () => issues,
    getOpenBlockerCount: async (number) => blockers[number] ?? 0,
    ensureLabel: async () => undefined, addLabel: async () => undefined,
    comment: async () => undefined, close: async () => undefined,
  };
}

it("resumes an active issue rather than selecting another", async () => {
  const scheduler = new Scheduler(github([issue(2), issue(4)]));
  await expect(scheduler.next({ activeIssueNumber: 4, issues: { "4": { outcome: "running", attempts: [] } } })).resolves.toEqual(issue(4));
});

it("skips terminal and physical-validation issues and selects the lowest live-unblocked issue", async () => {
  const scheduler = new Scheduler(github([issue(2), issue(3), issue(4), issue(5)], { 3: 1 }));
  await expect(scheduler.next({ issues: {
    "2": { outcome: "merged", attempts: [] },
    "4": { outcome: "physical-validation", attempts: [] },
  } })).resolves.toEqual(issue(5));
});
