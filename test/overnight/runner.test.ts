import { randomUUID } from "node:crypto";
import { expect, it } from "vitest";
import { Runner } from "../../src/overnight/runner.js";
import type { GitHubPort, GitPort, PiPort, RunnerIssue } from "../../src/overnight/types.js";

const issue: RunnerIssue = { number: 2, title: "Ticket", body: "criteria", labels: ["ready-for-agent"], openBlockerCount: 0 };
function harness(results: number[], piResults: Array<{ cost: number; sessionId: string; physicalValidationRequired: boolean }>) {
  const comments: string[] = [];
  let piIndex = 0;
  const github: GitHubPort = { listReadyIssues: async () => piIndex < piResults.length ? [issue] : [], getOpenBlockerCount: async () => 0, ensureLabel: async () => undefined, addLabel: async (_n, label) => { comments.push(`label:${label}`); }, comment: async (_n, body) => { comments.push(body); }, close: async () => { comments.push("closed"); } };
  const git: GitPort = { createWorktree: async () => ({ path: "/tmp/w", branch: "overnight/issue-2" }), runChecks: async () => results.map((exitCode) => ({ exitCode, stdout: "ok", stderr: exitCode ? "failed" : "" })), isClean: async () => true, push: async () => { comments.push("pushed"); }, mergeFastForward: async () => "merge-sha", removeWorktree: async () => undefined };
  const pi: PiPort = { runAttempt: async () => piResults[piIndex++]! };
  return { runner: new Runner(github, git, pi, { directory: `/tmp/runner-state-${randomUUID()}` }), comments };
}

it("merges and closes after verified checks", async () => {
  const { runner, comments } = harness([0], [{ cost: 1, sessionId: "s1", physicalValidationRequired: false }]);
  await runner.run();
  expect(comments).toContain("closed");
  expect(comments.join(" ")).toContain("merge-sha");
});

it("retries twice and leaves a diagnostic open", async () => {
  const { runner, comments } = harness([1], [
    { cost: 1, sessionId: "a", physicalValidationRequired: false },
    { cost: 1, sessionId: "b", physicalValidationRequired: false },
    { cost: 1, sessionId: "c", physicalValidationRequired: false },
  ]);
  await runner.run();
  expect(comments).not.toContain("closed");
  expect(comments.join(" ")).toContain("retry");
});

it("labels physical validation without closing", async () => {
  const { runner, comments } = harness([0], [{ cost: 1, sessionId: "s", physicalValidationRequired: true }]);
  await runner.run();
  expect(comments).toContain("label:needs-physical-validation");
  expect(comments).not.toContain("closed");
});
