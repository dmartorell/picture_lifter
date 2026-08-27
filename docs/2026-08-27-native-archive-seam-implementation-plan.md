# Native Archive Seam Implementation Plan

> **For agentic workers:** Implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Create native iPhone and Mac SwiftUI entry points and a testable archive-a-transfer-batch seam that completes a fully simulated archive.

**Architecture:** A platform-independent `PictureLifterCore` Swift package target owns the domain vocabulary, adapter protocols, and archive use case. iPhone and Mac executable SwiftUI targets depend on that core and render the same transfer-batch/archive-verified vocabulary. Test doubles inject each external boundary so the end-to-end test neither accesses Photos nor a network.

**Tech Stack:** Swift 6, Swift Package Manager, SwiftUI, XCTest, iOS 17+, macOS 14+.

---

### Task 1: Define the native package and domain vocabulary

**Files:**
- Create: `Package.swift`
- Create: `Sources/PictureLifterCore/TransferBatch.swift`
- Test: `Tests/PictureLifterCoreTests/ArchiveTransferBatchTests.swift`

- [ ] **Step 1: Write the failing test**

```swift
func testArchiveCompletesAReceivingTransferBatchAsVerifiedArchive() async throws {
    let batch = TransferBatch(id: "batch-1", receiver: MacReceiver(id: "mac-1", name: "Mac del salón"), resources: [])
    let result = try await ArchiveTransferBatchUseCase(/* adapters */).archive(batch)
    XCTAssertEqual(result.status, .verifiedArchive)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ArchiveTransferBatchTests/testArchiveCompletesAReceivingTransferBatchAsVerifiedArchive`
Expected: FAIL because the package target and archive types do not exist.

- [ ] **Step 3: Write the minimal implementation**

```swift
public enum TransferBatchStatus: Sendable, Equatable {
    case pending, receiving, verifiedArchive
}

public struct TransferBatch: Sendable, Equatable {
    public let id: String
    public let receiver: MacReceiver
    public let resources: [MediaResource]
    public var status: TransferBatchStatus
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ArchiveTransferBatchTests/testArchiveCompletesAReceivingTransferBatchAsVerifiedArchive`
Expected: PASS.

### Task 2: Add replaceable boundaries and archive orchestration

**Files:**
- Create: `Sources/PictureLifterCore/ArchiveTransferBatch.swift`
- Modify: `Sources/PictureLifterCore/TransferBatch.swift`
- Test: `Tests/PictureLifterCoreTests/ArchiveTransferBatchTests.swift`

- [ ] **Step 1: Write the end-to-end failing test with simulated adapters**

```swift
let result = try await ArchiveTransferBatchUseCase(
    photoLibrary: SimulatedPhotoLibrary(resources: [resource]),
    transport: SimulatedTransport(),
    storage: SimulatedStorage(),
    verifier: SimulatedVerifier(),
    catalog: SimulatedArchiveCatalog()
).archive(batch)
XCTAssertEqual(result.status, .verifiedArchive)
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ArchiveTransferBatchTests/testArchiveCompletesAReceivingTransferBatchAsVerifiedArchive`
Expected: FAIL because the adapters and orchestration do not exist.

- [ ] **Step 3: Write minimal protocols and orchestration**

```swift
public protocol PhotoLibraryAdapter: Sendable { func fetch(_ resource: MediaResource) async throws -> ArchivedPayload }
public protocol TransferTransportAdapter: Sendable { func transfer(_ payload: ArchivedPayload, batchID: String, to receiver: MacReceiver) async throws -> ReceivedPayload }
public protocol ArchiveStorageAdapter: Sendable { func store(_ payload: ReceivedPayload) async throws -> StoredArchive }
public protocol ArchiveVerifier: Sendable { func verify(_ archive: StoredArchive, against payload: ArchivedPayload) async throws -> VerifiedResource }
public protocol ArchiveCatalogAdapter: Sendable { func record(_ archive: VerifiedArchive) async throws }
```

The use case fetches each resource, transfers it, stores it, verifies hash/size/type, records a catalog entry only after every resource verifies, then returns a `TransferBatch` with `.verifiedArchive` status.

- [ ] **Step 4: Run the package suite**

Run: `swift test`
Expected: PASS with the end-to-end simulated archive test.

### Task 3: Add native iPhone and Mac launch targets

**Files:**
- Create: `Sources/PictureLifterIPhone/PictureLifterIPhoneApp.swift`
- Create: `Sources/PictureLifterMac/PictureLifterMacApp.swift`
- Modify: `Package.swift`

- [ ] **Step 1: Add the app entry points**

```swift
@main
struct PictureLifterIPhoneApp: App {
    var body: some Scene { WindowGroup { ArchiveStatusView() } }
}
```

Both app targets display `Lote de transferencia` and `Archivo verificado`, obtain their state from core types, and target iOS 17 and macOS 14 respectively.

- [ ] **Step 2: Build both native targets**

Run: `swift build --target PictureLifterIPhone && swift build --target PictureLifterMac`
Expected: both targets compile successfully on macOS.

### Task 4: Verify repository integration

**Files:**
- Modify: no source files expected

- [ ] **Step 1: Run Swift tests and native builds**

Run: `swift test && swift build --target PictureLifterIPhone && swift build --target PictureLifterMac`
Expected: PASS.

- [ ] **Step 2: Run existing repository checks**

Run: `npm test && npm run typecheck`
Expected: PASS.

- [ ] **Step 3: Commit**

```bash
git add Package.swift Sources Tests docs/2026-08-28-native-archive-seam-implementation-plan.md
git commit -m "feat: add native archive seam"
```
