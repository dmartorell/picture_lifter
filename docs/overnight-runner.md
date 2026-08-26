# Overnight issue runner

Install dependencies with `npm install`, then verify GitHub CLI authentication with `gh auth status`. Run `npm run overnight` from the repository root.

The runner selects one open issue labelled `ready-for-agent` with no open native blockers. Each issue gets one initial Pi attempt and at most two retries. Pi model cost is cumulative and capped at $8 per issue. Failed, exhausted, or infrastructure-stopped issues remain open and receive a diagnostic comment.

Worktrees live under `.overnight-runner/worktrees/issue-<number>`. Durable recovery state is `.overnight-runner/state.json`. A restart resumes the recorded active issue before selecting another frontier issue.

Checks run in the issue worktree before push and fast-forward merge. Only verified merges close issues. Tickets requiring real hardware or network validation run available simulator/host checks, receive `needs-physical-validation`, remain open, and include the remaining checks in the GitHub report.

Inspect state with `cat .overnight-runner/state.json` and inspect the full audit trail with `gh issue view <number> --comments`.
