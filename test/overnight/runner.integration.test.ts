import { execFile } from "node:child_process";
import { mkdtemp, writeFile } from "node:fs/promises";
import { promisify } from "node:util";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { expect, it } from "vitest";
import { GitClient } from "../../src/overnight/git.js";
import { Runner } from "../../src/overnight/runner.js";
import { FileStateStore } from "../../src/overnight/state.js";
import type { GitHubPort, PiPort, RunnerIssue } from "../../src/overnight/types.js";

const exec = promisify(execFile);
const issue: RunnerIssue = { number: 9, title: "integration", body: "add marker", labels: ["ready-for-agent"], openBlockerCount: 0 };

it("merges a fake Pi change in a disposable repository", async () => {
  const root = await mkdtemp(join(tmpdir(), "overnight-git-"));
  const remote = `${root}-remote`;
  await exec("git", ["init", "--bare", remote]);
  await exec("git", ["init", "-b", "main", root]);
  await exec("git", ["-C", root, "config", "user.email", "runner@example.test"]);
  await exec("git", ["-C", root, "config", "user.name", "runner"]);
  await writeFile(join(root, "README"), "base");
  await exec("git", ["-C", root, "add", "."]); await exec("git", ["-C", root, "commit", "-m", "base"]);
  await exec("git", ["-C", root, "remote", "add", "origin", remote]);
  const comments: string[] = [];
  const github: GitHubPort = { listReadyIssues: async () => comments.length ? [] : [issue], getOpenBlockerCount: async () => 0, ensureLabel: async () => undefined, addLabel: async () => undefined, comment: async (_n, body) => { comments.push(body); }, close: async () => undefined };
  const pi: PiPort = { runAttempt: async ({ worktree }) => { await writeFile(join(worktree.path, "marker"), "done"); await exec("git", ["-C", worktree.path, "add", "."]); await exec("git", ["-C", worktree.path, "-c", "user.email=runner@example.test", "-c", "user.name=runner", "commit", "-m", "implementation"]); return { cost: 1, sessionId: "fake", physicalValidationRequired: false }; } };
  const git = new GitClient(root, undefined, []);
  await new Runner(github, git, pi, { stateStore: new FileStateStore(`${root}/state`) }).run();
  expect((await exec("git", ["-C", root, "log", "-1", "--pretty=%s"])).stdout.trim()).toBe("implementation");
  expect(comments.join(" ")).toContain("merged");
});
