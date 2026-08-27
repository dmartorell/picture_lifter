import { describe, expect, it } from "vitest";
import { GitClient } from "../../src/overnight/git.js";

it("creates, checks, pushes, merges, and removes an issue worktree", async () => {
  const calls: Array<{ args: string[]; cwd?: string }> = [];
  const run = async (args: string[], cwd?: string) => {
    calls.push({ args, ...(cwd === undefined ? {} : { cwd }) });
    if (args[0] === "status") return { exitCode: 0, stdout: "", stderr: "" };
    if (args[0] === "merge") return { exitCode: 0, stdout: "merge commit\n", stderr: "" };
    return { exitCode: 0, stdout: "", stderr: "" };
  };
  const git = new GitClient("/repo", run, ["npm test", "npm run typecheck"], run);
  const worktree = await git.createWorktree(7);
  await git.runChecks(worktree);
  await git.push(worktree.branch);
  await git.mergeFastForward(worktree.branch);
  await git.removeWorktree(worktree);

  expect(worktree).toEqual({ branch: "overnight/issue-7", path: "/repo/.overnight-runner/worktrees/issue-7" });
  expect(calls).toEqual(expect.arrayContaining([
    { args: ["worktree", "add", "-b", "overnight/issue-7", "/repo/.overnight-runner/worktrees/issue-7", "main"], cwd: "/repo" },
    { args: ["npm", "test"], cwd: "/repo/.overnight-runner/worktrees/issue-7" },
    { args: ["npm", "run", "typecheck"], cwd: "/repo/.overnight-runner/worktrees/issue-7" },
    { args: ["push", "-u", "origin", "overnight/issue-7"], cwd: "/repo" },
    { args: ["merge", "--ff-only", "overnight/issue-7"], cwd: "/repo" },
    { args: ["worktree", "remove", "/repo/.overnight-runner/worktrees/issue-7"], cwd: "/repo" },
  ]));
});

it("rejects a dirty worktree before merge or cleanup", async () => {
  const git = new GitClient("/repo", async (args) => ({
    exitCode: 0,
    stdout: args[0] === "status" ? " M file" : "",
    stderr: "",
  }));
  const worktree = { branch: "overnight/issue-7", path: "/repo/worktree" };
  await expect(git.isClean(worktree)).resolves.toBe(false);
  await expect(git.removeWorktree(worktree)).rejects.toThrow("dirty");
});
