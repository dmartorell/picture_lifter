# Pair Mac Receivers Implementation Plan

> **For agentic workers:** Implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** Pair an iPhone with each Mac receptor by QR or short code, retain the trusted identity, discover only trusted Macs through Bonjour, and protect transfer payloads with authenticated encryption.

**Architecture:** `PictureLifterCore` owns invitations, stable pairing records, JSON persistence, Bonjour endpoint filtering, and a CryptoKit ChaChaPoly envelope. Platform apps compose these seams: the Mac advertises its stable identity over Bonjour and displays a QR/short code invitation; the iPhone scans or enters an invitation and manages trusted Macs.

**Tech Stack:** Swift 6, SwiftUI, Observation, Foundation, CryptoKit, Network, CoreImage, VisionKit, Swift Testing.

---

### Task 1: Define and test durable, trusted pairing records

**Files:**
- Modify: `Sources/PictureLifterCore/PictureLifterCore.swift`
- Modify: `Sources/PictureLifterCore/Persistence.swift`
- Test: `Tests/PictureLifterCoreTests/PictureLifterCoreTests.swift`

- [x] **Step 1: Write failing tests** for a `PairingInvitation` encoded into QR data, a distinct short-code lookup, renaming/revocation, and a second `PairingBook` reading the JSON file.
- [x] **Step 2: Run `swift test --filter pairing`** and confirm the durable invitation APIs do not yet exist.
- [x] **Step 3: Implement `PairingInvitation`, `ShortPairingCode`, `PairingStore`, `JSONFilePairingStore`, and an async `PairingBook` which rejects identity changes and persists each mutation.** Store one locally generated shared key per pairing and expose it only through `trustedSecret(for:)`.
- [x] **Step 4: Run `swift test --filter pairing`** and confirm the pairing tests pass.

### Task 2: Secure the transfer envelope and Bonjour trust filter

**Files:**
- Modify: `Sources/PictureLifterCore/PictureLifterCore.swift`
- Test: `Tests/PictureLifterCoreTests/PictureLifterCoreTests.swift`

- [x] **Step 1: Write failing tests** that seal a resource payload for its paired Mac, open it using the same trusted secret, reject a modified ciphertext, and ignore Bonjour endpoints whose identity does not match a pairing.
- [x] **Step 2: Run `swift test --filter "secure\|Bonjour"`** and confirm the crypto/discovery APIs do not yet exist.
- [x] **Step 3: Implement `SecureTransferEnvelope` with CryptoKit `ChaChaPoly`, binding the receiver ID and resource metadata as authenticated data, plus `BonjourMacEndpoint` and a `PairingBook.discovered(_:)` identity gate.**
- [x] **Step 4: Run `swift test --filter "secure\|Bonjour"`** and confirm tampering and untrusted discovery are rejected.

### Task 3: Expose native pairing and discovery UI

**Files:**
- Create: `Sources/PictureLifterCore/BonjourDiscovery.swift`
- Modify: `Sources/PictureLifterMac/PictureLifterMacApp.swift`
- Modify: `Sources/PictureLifterIPhone/PictureLifterIPhoneApp.swift`
- Modify: `Package.swift`

- [x] **Step 1: Implement a macOS Bonjour advertiser** using `_picturelifter._tcp`, publishing the receiver ID and stable public identity in TXT metadata while its reception folder is configured.
- [x] **Step 2: Add the Mac pairing screen** with a generated `CIQRCodeGenerator` QR image as the primary instruction and a short code as fallback.
- [x] **Step 3: Add an iPhone pairing manager** with a VisionKit QR scanner where available, a short-code field fallback, a list that updates from Bonjour discovery, and accessible rename/revoke controls.
- [x] **Step 4: Run `swift build --target PictureLifterIPhone && swift build --target PictureLifterMac`** and confirm both native targets compile.

### Task 4: Verify repository integration

**Files:**
- Modify: no source files expected

- [x] **Step 1: Run `swift test`.** Expected: all Swift Testing tests pass.
- [x] **Step 2: Run `npm test && npm run typecheck`.** Expected: all existing runner tests and TypeScript checks pass.
- [x] **Step 3: Commit** with `git add Package.swift Sources Tests docs/2026-08-28-pair-mac-receivers-implementation-plan.md && git commit -m "feat: pair and discover Mac receivers"`.
