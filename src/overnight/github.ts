import { execFile } from "node:child_process";
import { promisify } from "node:util";
import type { GitHubPort, RunnerIssue } from "./types.js";

const execFileAsync = promisify(execFile);
export type GitHubCommand = (args: string[]) => Promise<string>;

export class GitHubClient implements GitHubPort {
  constructor(private readonly run: GitHubCommand = runGh) {}

  async listReadyIssues(): Promise<RunnerIssue[]> {
    const output = await this.run([
      "issue", "list", "--state", "open", "--label", "ready-for-agent", "--limit", "100",
      "--json", "number,title,body,labels",
    ]);
    const issues = JSON.parse(output) as Array<{ number: number; title: string; body: string; labels: Array<{ name: string }> }>;
    const candidates = await Promise.all(issues.map(async (issue) => ({
      number: issue.number,
      title: issue.title,
      body: issue.body,
      labels: issue.labels.map((label) => label.name),
      openBlockerCount: await this.getOpenBlockerCount(issue.number),
    })));
    return candidates.filter((issue) => issue.openBlockerCount === 0).sort((a, b) => a.number - b.number);
  }

  async getOpenBlockerCount(issueNumber: number): Promise<number> {
    const output = await this.run(["api", `repos/{owner}/{repo}/issues/${issueNumber}`, "--jq", ".issue_dependencies_summary.blocked_by | length"]);
    return Number.parseInt(output.trim(), 10) || 0;
  }

  async ensureLabel(name: string, color: string, description: string): Promise<void> {
    await this.run(["label", "create", name, "--color", color, "--description", description, "--force"]);
  }

  async addLabel(issueNumber: number, label: string): Promise<void> { await this.run(["issue", "edit", String(issueNumber), "--add-label", label]); }
  async comment(issueNumber: number, body: string): Promise<void> { await this.run(["issue", "comment", String(issueNumber), "--body", body]); }
  async close(issueNumber: number): Promise<void> { await this.run(["issue", "close", String(issueNumber)]); }
}

async function runGh(args: string[]): Promise<string> {
  const { stdout } = await execFileAsync("gh", args, { encoding: "utf8" });
  return stdout;
}
