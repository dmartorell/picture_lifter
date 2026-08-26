# Picture Lifter Implementation Plan

> **For agentic workers:** Implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Establish testable, native Swift foundations for a user-approved, verified Picture Lifter archive flow from a Fototeca to a paired Mac receptor.

**Architecture:** Keep product behavior in `PictureLifterCore` behind `PhotoLibrary`, `LocalTransport`, catalog, and durable-lot seams so the end-to-end archive flow is device-independent. Add concrete local receiver storage and PhotoKit adapters conditionally, and keep SwiftUI views as thin, observable presentation state over the core behavior.

**Tech Stack:** Swift 6, Swift Package Manager, Swift Testing, Foundation/CryptoKit, PhotoKit, SwiftUI.

---

## File structure

- `Sources/PictureLifterCore/`: domain types, approval-gated archive orchestration, candidate and pairing behavior, durable stores, and Mac reception storage.
- `Sources/PictureLifterCore/PhotoKitAdapters.swift`: iOS-only adapter for Fototeca authorization, originals, thumbnails, and native deletion.
- `Sources/PictureLifterUI/`: iOS sender view models and SwiftUI views for authorization, Fototeca inicial, suggestions, receipt, and cleanup review.
- `Tests/PictureLifterCoreTests/`: observable contract tests using substitute Fototeca, transport, catalog, and storage.

### Task 1: Protect archive invariants

**Files:**
- Modify: `Sources/PictureLifterCore/PictureLifterCore.swift`
- Test: `Tests/PictureLifterCoreTests/PictureLifterCoreTests.swift`

- [x] Add failing contract tests for receiver acknowledgements, failed-resource retry, duplicate acknowledgements, and cleanup eligibility.
- [x] Run `swift test --filter PictureLifterCoreTests` and verify the new contracts fail.
- [x] Make the coordinator persist acknowledgement state before moving on, retry only failed/pending resources, catalog duplicate receipts, and permit cleanup only for a fully verified lot.
- [x] Run `swift test` and verify all archive-seam contracts pass.

### Task 2: Implement Mac reception persistence

**Files:**
- Modify: `Sources/PictureLifterCore/Persistence.swift`
- Test: `Tests/PictureLifterCoreTests/PictureLifterCoreTests.swift`

- [x] Add failing tests for folder-access failure, capture-month organization, name collision suffixes, hash/size/type verification, and idempotent receiver acknowledgement.
- [x] Run `swift test --filter PictureLifterCoreTests` and verify they fail.
- [x] Add a receiver store that writes verified payloads only after folder access and digest validation, persists the Catálogo de archivo, and returns idempotent acknowledgements for duplicate hashes.
- [x] Run `swift test` and verify all receiver contracts pass.

### Task 3: Add native iPhone seams and presentation behavior

**Files:**
- Create: `Sources/PictureLifterCore/PhotoKitAdapters.swift`
- Modify: `Sources/PictureLifterUI/SenderViews.swift`
- Test: `Tests/PictureLifterCoreTests/PictureLifterCoreTests.swift`

- [x] Add testable sender view-model contracts for manual selection, suggested-lot approval, receipt cleanup exclusions, and partial deletion presentation.
- [x] Run `swift test --filter PictureLifterCoreTests` and verify the contracts fail.
- [x] Add conditional PhotoKit adapters for authorization status, originals including network-approved iCloud downloads, and native deletion; add view model state for candidate review, cleanup warning, receipt, and deletion outcome.
- [x] Run `swift test` and verify all tests pass.

### Task 4: Verify and deliver

**Files:**
- Modify: `Package.swift` only if target declarations need support for the new sources
- Modify: `docs/2026-08-28-picture-lifter-implementation-plan.md` to check completed tasks

- [x] Run `swift test`.
- [x] Run `swift build`.
- [x] Inspect `git diff --check` and `git status --short`.
- [x] Commit the implementation with `git commit -m "feat: establish verified picture archive flow"`.

## Self-review

- **Spec coverage:** The archive integration seam covers user approval, iCloud confirmation, recovery, per-resource receiver verification, Catálogo de archivo, receipt, and cleanup gating. Core contracts cover pairing identity, duplicate handling, candidate exclusions/ranking, and folder-access failure. PhotoKit and SwiftUI additions cover authorization, Fototeca selection, suggestions, receipt review, exclusions, and partial deletion state. Bonjour, QR rendering/scanning, and a production HTTPS listener require entitlement/device integration and remain represented by injectable pairing and transport seams in this package baseline.
- **Placeholder scan:** No implementation placeholders are used in the tasks.
- **Type consistency:** `PhotoLibrary`, `LocalTransport`, `ArchiveCatalog`, `LotStore`, `ArchiveCoordinator`, `TransferLot`, and `ArchiveReceipt` are the shared contracts throughout.
