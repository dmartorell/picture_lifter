# Overnight Issue Runner Design

## Goal

Run ready GitHub issues autonomously overnight with Pi, one issue at a time, while enforcing retry and cost limits and preserving an auditable GitHub record.

## Scope

The runner selects open issues labelled `ready-for-agent` whose native GitHub blockers are all closed. It starts with issue #2 when it is the frontier, processes one issue per isolated worktree, and stops when no eligible issue remains.

## Architecture

Implement a project-local Node.js CLI using Pi's SDK rather than a TUI extension. The runner owns scheduling, cost accounting, retries, GitHub mutations, worktree lifecycle, and durable local state. Each issue receives a fresh Pi SDK session with project skills and `AGENTS.md` loaded from its worktree.

The runner uses GitHub as the source of truth for issue state and native dependencies. Its local state records the active issue, attempt count, session identifiers, cumulative model cost, worktree path, and terminal outcome so a restarted process can continue or clean up safely.

## Issue Lifecycle

1. Query GitHub for open `ready-for-agent` issues.
2. Discard issues with open native blockers, issues already carrying `needs-physical-validation`, and issues with a terminal runner outcome.
3. Choose one eligible issue in dependency order.
4. Create a dedicated branch and worktree from current `main`.
5. Start a fresh Pi SDK session with a prompt that includes the full issue body, acceptance criteria, repository instructions, and autonomous execution rules.
6. Let the agent implement, run tests, inspect failures, and commit the result.
7. Monitor session events to accumulate reported model cost. Stop the attempt at $8 USD total for that issue.
8. Retry a failed attempt at most twice after the initial attempt, preserving the same issue budget and worktree state.
9. Inspect the worktree and required build/test results before any GitHub state change.
10. On success, push the branch, merge it into `main`, close the issue, comment with the commit, tests, cost, attempts, and outcome, then remove the worktree.
11. On a physical-validation requirement, run simulator tests first, apply `needs-physical-validation`, leave the issue open, comment with simulator results and remaining physical checks, then continue scheduling.
12. On exhausted retries, budget, or an unrecoverable failure, leave the issue open, comment with the diagnostic, and continue scheduling.

## Cost and Retry Policy

- Each issue has one initial attempt and at most two retries.
- The cumulative model cost across all attempts for one issue is capped at $8 USD.
- Cost includes all model calls in the issue's Pi sessions.
- Hitting the retry or cost limit is a terminal runner outcome for that invocation. The issue remains open.

## Git and GitHub Policy

- Never write directly to `main` from an agent worktree.
- Each issue has its own branch and worktree.
- Merge only after the runner confirms the required checks passed.
- Close only after a successful merge.
- Always post a final GitHub comment containing branch or commit, test commands and result, cost, attempt count, and terminal reason.
- Add `needs-physical-validation` when simulator coverage passes but the ticket requires a real iPhone, Mac, or home Wi-Fi test. Do not close these issues.

## Physical Validation

The runner runs simulator or host-Mac tests whenever available. It cannot treat simulator results as proof of PhotoKit behavior, Bonjour discovery, local-network permission, real-device iCloud access, native deletion confirmation, or multi-device transfer behavior. Tickets needing those checks remain open with the physical-validation label.

## Failure Handling

- A test failure is returned to the current agent attempt for diagnosis and correction.
- An agent error, timeout, malformed commit, failed push, failed merge, or budget breach records a durable diagnostic.
- The runner does not discard a worktree with uncommitted changes until the diagnostic includes its path and status.
- A restart reloads persisted state before selecting new work, preventing two runners from claiming the same issue.

## Testing Strategy

Test the runner with mocked GitHub and Pi SDK boundaries. Cover frontier selection, blocker handling, retry counts, cumulative budget accounting, worktree commands, merge/close ordering, physical-validation routing, state recovery, and final GitHub comments. Add an integration mode against a disposable local Git repository and mocked GitHub responses; real GitHub mutations remain behind an explicit execution flag.

## Out of Scope

- Parallel issue execution.
- Automatic real-device testing.
- Automatic resolution of merge conflicts.
- Pull-request review or human approval.
- Changing issue scope, acceptance criteria, or dependencies.
