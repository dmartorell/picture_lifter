import { isTerminalOutcome } from "./types.js";
import type { GitHubPort, RunnerIssue, RunnerState } from "./types.js";

export class Scheduler {
  constructor(private readonly github: GitHubPort) {}
  async next(state: RunnerState): Promise<RunnerIssue | undefined> {
    const issues = await this.github.listReadyIssues();
    if (state.activeIssueNumber !== undefined) {
      const active = issues.find((issue) => issue.number === state.activeIssueNumber);
      if (active) return active;
    }
    for (const issue of issues.sort((a, b) => a.number - b.number)) {
      const prior = state.issues[String(issue.number)];
      if (prior && isTerminalOutcome(prior.outcome)) continue;
      if (await this.github.getOpenBlockerCount(issue.number) !== 0) continue;
      if (issue.labels.includes("needs-physical-validation")) continue;
      return issue;
    }
    return undefined;
  }
}
