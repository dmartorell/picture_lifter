import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { CommandResult, GitPort, Worktree } from "./types.js";

const execFileAsync = promisify(execFile);
export type GitCommand = (args: string[], cwd?: string) => Promise<CommandResult>;

export class GitClient implements GitPort {
  constructor(
    private readonly repositoryPath: string,
    private readonly run: GitCommand = runGit,
    private readonly checkCommands: string[] = ["npm test", "npm run typecheck", "swift test"],
    private readonly runCheck: GitCommand = runCommand,
  ) {}

  async createWorktree(issueNumber: number): Promise<Worktree> {
    const branch = `overnight/issue-${issueNumber}`;
    const path = `${this.repositoryPath}/.overnight-runner/worktrees/issue-${issueNumber}`;
    await this.requireSuccess(["worktree", "add", "-b", branch, path, "main"], this.repositoryPath);
    return { path, branch };
  }

  async runChecks(worktree: Worktree): Promise<CommandResult[]> {
    return Promise.all(this.checkCommands.map(async (command) => {
      const [program, ...args] = command.split(" ");
      if (program === undefined) throw new Error("empty check command");
      return this.runCheck([program, ...args], worktree.path);
    }));
  }

  async isClean(worktree: Worktree): Promise<boolean> {
    const result = await this.run(["status", "--porcelain"], worktree.path);
    return result.exitCode === 0 && result.stdout.trim() === "";
  }

  async push(branch: string): Promise<void> { await this.requireSuccess(["push", "-u", "origin", branch], this.repositoryPath); }

  async mergeFastForward(branch: string): Promise<string> {
    const result = await this.run(["merge", "--ff-only", branch], this.repositoryPath);
    if (result.exitCode !== 0) throw new Error(`git merge failed: ${result.stderr}`);
    return result.stdout.trim();
  }

  async removeWorktree(worktree: Worktree): Promise<void> {
    if (!(await this.isClean(worktree))) throw new Error(`refusing to remove dirty worktree: ${worktree.path}`);
    await this.requireSuccess(["worktree", "remove", worktree.path], this.repositoryPath);
  }

  private async requireSuccess(args: string[], cwd: string): Promise<void> {
    const result = await this.run(args, cwd);
    if (result.exitCode !== 0) throw new Error(`git ${args[0]} failed: ${result.stderr}`);
  }
}

async function runGit(args: string[], cwd?: string): Promise<CommandResult> {
  return runCommand(["git", ...args], cwd);
}

async function runCommand(args: string[], cwd?: string): Promise<CommandResult> {
  const [program, ...programArgs] = args;
  if (program === undefined) return { exitCode: 1, stdout: "", stderr: "empty command" };
  try {
    const { stdout, stderr } = await execFileAsync(program, programArgs, { cwd, encoding: "utf8" });
    return { exitCode: 0, stdout, stderr };
  } catch (error) {
    const failed = error as { code?: number; stdout?: string; stderr?: string };
    return { exitCode: failed.code ?? 1, stdout: failed.stdout ?? "", stderr: failed.stderr ?? "" };
  }
}
