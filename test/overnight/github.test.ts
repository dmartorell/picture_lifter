import { describe, expect, it } from "vitest";
import { GitHubClient } from "../../src/overnight/github.js";

it("lists only ready open issues without native blockers", async () => {
  const calls: string[][] = [];
  const client = new GitHubClient(async (args) => {
    calls.push(args);
    if (args[1] === "list") {
      return JSON.stringify([
        { number: 8, title: "ready", body: "body", labels: [{ name: "ready-for-agent" }] },
        { number: 3, title: "not ready", body: "", labels: [] },
      ]);
    }
    return args[1]?.includes("/8") ? "0" : "1";
  });

  await expect(client.listReadyIssues()).resolves.toEqual([
    { number: 8, title: "ready", body: "body", labels: ["ready-for-agent"], openBlockerCount: 0 },
  ]);
  expect(calls).toContainEqual(["api", "repos/{owner}/{repo}/issues/8", "--jq", ".issue_dependencies_summary.blocked_by | length"]);
});

describe("GitHubClient mutations", () => {
  it("builds label, comment, and close commands", async () => {
    const calls: string[][] = [];
    const client = new GitHubClient(async (args) => { calls.push(args); return ""; });
    await client.ensureLabel("needs-physical-validation", "fbca04", "requires device validation");
    await client.addLabel(2, "needs-physical-validation");
    await client.comment(2, "diagnostic");
    await client.close(2);
    expect(calls).toEqual([
      ["label", "create", "needs-physical-validation", "--color", "fbca04", "--description", "requires device validation", "--force"],
      ["issue", "edit", "2", "--add-label", "needs-physical-validation"],
      ["issue", "comment", "2", "--body", "diagnostic"],
      ["issue", "close", "2"],
    ]);
  });
});
