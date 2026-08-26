import { FileStateStore } from "./state.js";
import { Scheduler } from "./scheduler.js";
import type { GitHubPort, GitPort, IssueState, PiPort, RunnerIssue, RunnerState, Worktree } from "./types.js";

const ISSUE_BUDGET = 8;
const MAX_ATTEMPTS = 3;

export interface RunnerOptions { directory?: string; stateStore?: FileStateStore }

export class Runner {
  private readonly scheduler: Scheduler;
  private readonly stateStore: FileStateStore;
  constructor(private readonly github: GitHubPort, private readonly git: GitPort, private readonly pi: PiPort, options: RunnerOptions = {}) {
    this.scheduler = new Scheduler(github);
    this.stateStore = options.stateStore ?? new FileStateStore(options.directory);
  }

  async run(): Promise<void> {
    const state = await this.stateStore.load();
    while (true) {
      const issue = await this.scheduler.next(state);
      if (issue === undefined) return;
      await this.process(issue, state);
      Object.assign(state, await this.stateStore.load());
    }
  }

  private async process(issue: RunnerIssue, state: RunnerState): Promise<void> {
    const prior = state.issues[String(issue.number)];
    let issueState: IssueState = prior ?? { outcome: "running", attempts: [] };
    let worktree: Worktree | undefined;
    state.activeIssueNumber = issue.number;
    state.issues[String(issue.number)] = issueState;
    await this.stateStore.save(state);
    try {
      worktree = issueState.worktree && issueState.branch ? { path: issueState.worktree, branch: issueState.branch } : await this.git.createWorktree(issue.number);
      issueState = { ...issueState, worktree: worktree.path, branch: worktree.branch, outcome: "running" };
      state.issues[String(issue.number)] = issueState;
      await this.stateStore.save(state);
      let cost = issueState.attempts.reduce((sum, attempt) => sum + attempt.cost, 0);
      let checks = [] as Awaited<ReturnType<GitPort["runChecks"]>>;
      let lastError = "";
      while (issueState.attempts.length < MAX_ATTEMPTS && cost < ISSUE_BUDGET) {
        const result = await this.pi.runAttempt({ issue, worktree, remainingBudget: ISSUE_BUDGET - cost });
        cost += result.cost;
        issueState = { ...issueState, attempts: [...issueState.attempts, { number: issueState.attempts.length + 1, startedAt: new Date().toISOString(), finishedAt: new Date().toISOString(), cost: result.cost, sessionId: result.sessionId, ...(result.agentError === undefined ? {} : { agentError: result.agentError }), physicalValidationRequired: result.physicalValidationRequired }] };
        state.issues[String(issue.number)] = issueState;
        await this.stateStore.save(state);
        if (result.agentError) { lastError = result.agentError; continue; }
        checks = await this.git.runChecks(worktree);
        if (checks.every((check) => check.exitCode === 0)) {
          if (result.physicalValidationRequired || issue.labels.includes("physical-required")) {
            await this.github.ensureLabel("needs-physical-validation", "fbca04", "requires physical validation");
            await this.github.addLabel(issue.number, "needs-physical-validation");
            issueState = { ...issueState, outcome: "physical-validation" };
            await this.finish(state, issue, issueState, `physical validation required; simulator checks passed\n${formatChecks(checks)}`);
            return;
          }
          if (!(await this.git.isClean(worktree))) { lastError = "worktree is dirty after checks"; continue; }
          await this.git.push(worktree.branch);
          const merge = await this.git.mergeFastForward(worktree.branch);
          issueState = { ...issueState, outcome: "merged" };
          await this.finish(state, issue, issueState, `merged: ${merge}\nbranch: ${worktree.branch}\n${formatChecks(checks)}`);
          await this.github.close(issue.number);
          await this.git.removeWorktree(worktree);
          return;
        }
        lastError = formatChecks(checks);
      }
      const outcome = cost >= ISSUE_BUDGET ? "budget-exhausted" : "retry-exhausted";
      issueState = { ...issueState, outcome };
      await this.finish(state, issue, issueState, `${outcome}: ${lastError}\nbranch: ${worktree.branch}\n${formatChecks(checks)}`);
    } catch (error) {
      const diagnostic = error instanceof Error ? error.message : String(error);
      issueState = { ...issueState, outcome: "retry-exhausted" };
      await this.finish(state, issue, issueState, `infrastructure failure: ${diagnostic}\nworktree: ${worktree?.path ?? "not created"}`);
    }
  }

  private async finish(state: RunnerState, issue: RunnerIssue, issueState: IssueState, reason: string): Promise<void> {
    state.issues[String(issue.number)] = issueState;
    delete state.activeIssueNumber;
    await this.stateStore.save(state);
    await this.github.comment(issue.number, `Overnight runner: ${issueState.outcome}\nattempts: ${issueState.attempts.length}\ncumulative cost: ${issueState.attempts.reduce((sum, attempt) => sum + attempt.cost, 0).toFixed(2)}\n${reason}`);
  }
}

function formatChecks(checks: Array<{ exitCode: number; stdout: string; stderr: string }>): string {
  return checks.map((check, index) => `check ${index + 1}: exit ${check.exitCode}; ${check.stdout}${check.stderr}`).join("\n");
}
