export interface RunnerIssue {
  number: number;
  title: string;
  body: string;
  labels: string[];
  openBlockerCount: number;
}

export type IssueOutcome =
  | "running"
  | "merged"
  | "physical-validation"
  | "budget-exhausted"
  | "retry-exhausted";

export interface AttemptRecord {
  number: number;
  startedAt: string;
  finishedAt?: string;
  cost: number;
  sessionId?: string;
  agentError?: string;
  physicalValidationRequired: boolean;
}

export interface IssueState {
  outcome: IssueOutcome;
  attempts: AttemptRecord[];
  branch?: string;
  worktree?: string;
}

export interface RunnerState {
  activeIssueNumber?: number;
  issues: Record<string, IssueState>;
}

export interface CommandResult {
  exitCode: number;
  stdout: string;
  stderr: string;
}

export interface GitHubPort {
  listReadyIssues(): Promise<RunnerIssue[]>;
  getOpenBlockerCount(issueNumber: number): Promise<number>;
  ensureLabel(name: string, color: string, description: string): Promise<void>;
  addLabel(issueNumber: number, label: string): Promise<void>;
  comment(issueNumber: number, body: string): Promise<void>;
  close(issueNumber: number): Promise<void>;
}

export interface Worktree {
  path: string;
  branch: string;
}

export interface GitPort {
  createWorktree(issueNumber: number): Promise<Worktree>;
  runChecks(worktree: Worktree): Promise<CommandResult[]>;
  isClean(worktree: Worktree): Promise<boolean>;
  push(branch: string): Promise<void>;
  mergeFastForward(branch: string): Promise<string>;
  removeWorktree(worktree: Worktree): Promise<void>;
}

export interface PiAttemptInput {
  issue: RunnerIssue;
  worktree: Worktree;
  remainingBudget: number;
}

export interface PiAttemptResult {
  cost: number;
  sessionId: string;
  agentError?: string;
  physicalValidationRequired: boolean;
}

export interface PiPort {
  runAttempt(input: PiAttemptInput): Promise<PiAttemptResult>;
}

const terminalOutcomes = new Set<IssueOutcome>([
  "merged",
  "physical-validation",
  "budget-exhausted",
  "retry-exhausted",
]);

export function isTerminalOutcome(outcome: IssueOutcome): boolean {
  return terminalOutcomes.has(outcome);
}
