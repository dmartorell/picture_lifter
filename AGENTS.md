## Agent skills

### Issue tracker

Issues and specs live in GitHub Issues. See `docs/agents/issue-tracker.md`.

### Domain docs

Single-context repository. See `docs/agents/domain.md`.

### Unattended runner agents

When executing an issue autonomously, do not invoke the `commit` skill or request confirmation for commits. After required checks pass, create the planned commit directly without agent attribution.

Run the autonomous issue runner with `npm run overnight`. Read `docs/overnight-runner.md` before operating it.

Generate the native Xcode project after changing `project.yml` with `xcodegen generate`. Native app build and launch commands are documented in `docs/native-apps.md`.
