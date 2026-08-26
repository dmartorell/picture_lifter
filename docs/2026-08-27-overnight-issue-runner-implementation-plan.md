# Overnight Issue Runner Implementation Plan

> **For agentic workers:** Implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Autonomously implement ready GitHub issues with Pi SDK sessions, bounded retries and per-issue cost, then merge and close only verified work.

**Architecture:** A project-local TypeScript CLI owns GitHub queries, worktrees, durable state, Pi SDK sessions, and terminal GitHub actions. Ports isolate `gh`, `git`, persistence, and Pi so the scheduler can be tested without external mutation. One runner process handles one frontier issue at a time.

**Tech Stack:** Node.js 22.19+, TypeScript, `@earendil-works/pi-coding-agent` 0.84.3, `tsx`, Vitest, GitHub CLI.

---

## File Structure

- `package.json`: runner scripts and runtime/test dependencies.
- `tsconfig.json`: strict Node ESM compilation.
- `src/overnight/types.ts`: issue, attempt, outcome, state, and port contracts.
- `src/overnight/github.ts`: `gh`-backed GitHub port.
- `src/overnight/git.ts`: isolated branch, worktree, test, push, merge, and cleanup port.
- `src/overnight/state.ts`: atomic durable state store under `.overnight-runner/`.
- `src/overnight/pi.ts`: fresh SDK session per attempt and cost-event aggregation.
- `src/overnight/runner.ts`: frontier selection, retry/budget loop, physical-validation routing, and terminal actions.
- `src/overnight/cli.ts`: command-line entrypoint and exit status.
- `test/overnight/*.test.ts`: unit and integration-style tests using fake ports.

### Task 1: Bootstrap the runner package

**Files:**
- Create: `package.json`
- Create: `tsconfig.json`
- Create: `src/overnight/types.ts`
- Create: `test/overnight/types.test.ts`

- [x] **Step 1: Write the failing type-contract test**

```ts
import { describe, expect, it } from "vitest";
import { isTerminalOutcome } from "../../src/overnight/types.js";

it("recognizes every non-runnable issue outcome", () => {
  expect(isTerminalOutcome("merged")).toBe(true);
  expect(isTerminalOutcome("physical-validation")).toBe(true);
  expect(isTerminalOutcome("budget-exhausted")).toBe(true);
  expect(isTerminalOutcome("retry-exhausted")).toBe(true);
  expect(isTerminalOutcome("running")).toBe(false);
});
```

- [x] **Step 2: Run the test to verify it fails**

Run: `npm test -- types.test.ts`

Expected: FAIL because the package and module do not exist.

- [x] **Step 3: Add the package, strict compiler configuration, and contracts**

Create a Node ESM package with scripts `overnight`, `test`, and `typecheck`; pin Pi to `0.84.3`; use `tsx` for the CLI and Vitest for tests. Define `RunnerIssue`, `IssueOutcome`, `AttemptRecord`, `RunnerState`, `GitHubPort`, `GitPort`, and `PiPort`. Define `isTerminalOutcome` to return true only for `merged`, `physical-validation`, `budget-exhausted`, and `retry-exhausted`.

- [x] **Step 4: Run typecheck and tests**

Run: `npm run typecheck && npm test -- types.test.ts`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add package.json tsconfig.json src/overnight/types.ts test/overnight/types.test.ts
git commit -m "feat: bootstrap overnight runner"
```

### Task 2: Add GitHub and git ports

**Files:**
- Create: `src/overnight/github.ts`
- Create: `src/overnight/git.ts`
- Create: `test/overnight/github.test.ts`
- Create: `test/overnight/git.test.ts`

- [ ] **Step 1: Write failing port tests**

Test that GitHub issue parsing selects only open issues carrying `ready-for-agent` with zero open blockers, and that the Git port builds commands for a branch named `overnight/issue-<number>`, an isolated worktree, test execution, push, merge to `main`, and cleanup.

- [ ] **Step 2: Run the tests to verify they fail**

Run: `npm test -- github.test.ts git.test.ts`

Expected: FAIL because the ports do not exist.

- [ ] **Step 3: Implement the ports**

`GitHubPort` must list issues through `gh issue list`, read `issue_dependencies_summary.blocked_by` through `gh api`, create missing labels, add labels, comment, and close. `GitPort` must use `git worktree add -b`, execute configured test commands in the worktree, reject a dirty worktree before merge, push the issue branch, merge with `git merge --ff-only`, and remove only clean completed worktrees.

- [ ] **Step 4: Run typecheck and tests**

Run: `npm run typecheck && npm test -- github.test.ts git.test.ts`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/overnight/github.ts src/overnight/git.ts test/overnight/github.test.ts test/overnight/git.test.ts
git commit -m "feat: add runner github and git ports"
```

### Task 3: Persist runner state and choose the frontier

**Files:**
- Create: `src/overnight/state.ts`
- Create: `src/overnight/scheduler.ts`
- Create: `test/overnight/state.test.ts`
- Create: `test/overnight/scheduler.test.ts`

- [ ] **Step 1: Write failing recovery and scheduling tests**

Cover atomic save/load of `.overnight-runner/state.json`, resuming a recorded active issue rather than claiming another issue, skipping terminal outcomes and `needs-physical-validation`, and selecting the lowest-numbered ready issue without blockers.

- [ ] **Step 2: Run the tests to verify they fail**

Run: `npm test -- state.test.ts scheduler.test.ts`

Expected: FAIL because state and scheduler modules do not exist.

- [ ] **Step 3: Implement durable scheduling**

Write state to a temporary sibling file then rename it. The scheduler must inspect GitHub's live blocker count and local terminal outcomes. It returns one issue or `undefined`; it must never schedule in parallel.

- [ ] **Step 4: Run typecheck and tests**

Run: `npm run typecheck && npm test -- state.test.ts scheduler.test.ts`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/overnight/state.ts src/overnight/scheduler.ts test/overnight/state.test.ts test/overnight/scheduler.test.ts
git commit -m "feat: persist runner state and schedule frontier issues"
```

### Task 4: Run a bounded Pi attempt

**Files:**
- Create: `src/overnight/pi.ts`
- Create: `test/overnight/pi.test.ts`

- [ ] **Step 1: Write failing Pi-port tests**

Use a fake session event stream to verify that `usage.cost.total` values accumulate across an attempt, the attempt aborts at the remaining issue budget, and the implementation prompt includes the issue body, acceptance criteria, test requirement, commit requirement, and physical-validation rule.

- [ ] **Step 2: Run the test to verify it fails**

Run: `npm test -- pi.test.ts`

Expected: FAIL because the Pi port does not exist.

- [ ] **Step 3: Implement fresh-session execution**

Create one `createAgentSession` instance per attempt with the issue worktree as `cwd` and `SessionManager.create(worktree)`. Subscribe to `message_end` events to aggregate cost. Abort the session when cumulative issue cost reaches $8. Return a structured attempt result containing cost, session identifier, agent error, and whether the agent explicitly reports physical validation needed.

- [ ] **Step 4: Run typecheck and tests**

Run: `npm run typecheck && npm test -- pi.test.ts`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/overnight/pi.ts test/overnight/pi.test.ts
git commit -m "feat: run budgeted pi issue attempts"
```

### Task 5: Orchestrate retries, verification, merge, and reporting

**Files:**
- Create: `src/overnight/runner.ts`
- Create: `src/overnight/cli.ts`
- Create: `test/overnight/runner.test.ts`
- Create: `test/overnight/cli.test.ts`

- [ ] **Step 1: Write failing lifecycle tests**

Cover successful tests → push → fast-forward merge → issue comment → close; two retries after an initial failed attempt; cumulative $8 enforcement; simulator-pass plus physical requirement → `needs-physical-validation` plus open issue; and exhausted retries → diagnostic comment plus open issue.

- [ ] **Step 2: Run the tests to verify they fail**

Run: `npm test -- runner.test.ts cli.test.ts`

Expected: FAIL because the orchestrator and CLI do not exist.

- [ ] **Step 3: Implement the runner loop**

The runner must process one scheduler result at a time. It creates or resumes that issue's worktree, calls the Pi port, runs the repository's test/build commands, and chooses exactly one terminal route. It must merge and close only after successful checks. Every terminal route posts a GitHub comment containing attempts, cumulative cost, worktree/branch or merge commit, commands/results, and stop reason. The CLI exits zero when no frontier issue remains and nonzero only for runner infrastructure failure.

- [ ] **Step 4: Run the full suite**

Run: `npm run typecheck && npm test`

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/overnight/runner.ts src/overnight/cli.ts test/overnight/runner.test.ts test/overnight/cli.test.ts
git commit -m "feat: orchestrate overnight issue execution"
```

### Task 6: Validate against a disposable repository and document operation

**Files:**
- Create: `test/overnight/runner.integration.test.ts`
- Create: `docs/overnight-runner.md`
- Modify: `AGENTS.md`

- [ ] **Step 1: Write the failing integration test**

Create a temporary Git repository with `main`, a ready issue supplied by a fake GitHub port, and a fake Pi port that commits a file. Assert that the runner creates an issue branch, merges it to `main`, records `merged`, and posts the final report through the fake GitHub port.

- [ ] **Step 2: Run the integration test to verify it fails**

Run: `npm test -- runner.integration.test.ts`

Expected: FAIL until the orchestrator uses real git commands correctly in an isolated repository.

- [ ] **Step 3: Add operations documentation**

Document `npm install`, `npm run overnight`, required `gh auth status`, the $8/two-retry limits, worktree location, resume behavior, simulator versus physical validation, and how to inspect state and logs. Add the command to `AGENTS.md`.

- [ ] **Step 4: Run all checks**

Run: `npm run typecheck && npm test && npm run overnight -- --help`

Expected: PASS; the help command must not call GitHub or mutate state.

- [ ] **Step 5: Commit**

```bash
git add test/overnight/runner.integration.test.ts docs/overnight-runner.md AGENTS.md
git commit -m "docs: document overnight runner operation"
```

## Self-Review

- Spec coverage: scheduler, worktrees, SDK sessions, two retries, $8 cumulative limit, simulated tests, physical-validation route, merge/close policy, durable state, and GitHub reports are covered by Tasks 1–6.
- Placeholder scan: no deferred implementation steps or unspecified failure behavior remain.
- Type consistency: all modules communicate through the contracts introduced in Task 1; GitHub, git, Pi, and state are ports consumed by the orchestrator.
