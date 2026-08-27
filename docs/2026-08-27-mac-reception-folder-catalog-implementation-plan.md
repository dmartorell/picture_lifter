# Mac Reception Folder and Archive Catalog Implementation Plan

> **For agentic workers:** Implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a Mac receptor retain a chosen Carpeta de recepción and archive received resources into its durable Catálogo de archivo.

**Architecture:** `MacReceptionStore` remains the receiver-side, serial archive boundary and is verified with filesystem tests for date folders, collisions, and a persisted catalog. The macOS target owns security-scoped bookmark access and presents the initial folder choice plus later changes through native SwiftUI.

**Tech Stack:** Swift 6, SwiftUI, Foundation, XCTest/Swift Testing, macOS 14+.

---

### Task 1: Verify receiver filesystem behavior

**Files:**
- Modify: `Tests/PictureLifterCoreTests/PictureLifterCoreTests.swift`

- [ ] Add a failing test that receives same-named distinct resources and an undated resource, then asserts the `year/month` paths, collision suffix, original names, and catalog fields.
- [ ] Run: `swift test --filter "Mac reception"`; expected: FAIL until the receiver behavior is covered.
- [ ] Keep the test deterministic by injecting capture and reception dates plus a temporary reception root.

### Task 2: Make the reception choice persistent and configurable in macOS

**Files:**
- Modify: `Sources/PictureLifterMac/PictureLifterMacApp.swift`

- [ ] Add a `@MainActor @Observable` selection model that persists a security-scoped bookmark in `UserDefaults`, resolves the bookmark at launch, and holds its security scope for the app lifetime.
- [ ] Present a native `fileImporter` restricted to folders for first setup and subsequent changes, with an accessible current-folder status and a change button.
- [ ] Add a macOS Settings scene containing the same configuration control.
- [ ] Run: `swift build --target PictureLifterMac`; expected: PASS.

### Task 3: Verify integration

**Files:**
- Modify: no additional source expected

- [ ] Run: `swift test && swift build --target PictureLifterIPhone && swift build --target PictureLifterMac && npm test && npm run typecheck`; expected: all checks PASS.
- [ ] Commit the focused implementation with `git commit -m "feat: configure Mac reception folder"`.
