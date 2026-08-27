# Native App Bundles Implementation Plan

> **For agentic workers:** Implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce signed, launchable iOS and macOS Picture Lifter application bundles from the existing Swift sources.

**Architecture:** Keep `Package.swift` as the unit-test package and make a checked-in XcodeGen specification the source of truth for the Xcode project. The generated project has two SwiftUI app targets, each depending on the local `PictureLifterCore` package product, with platform-specific privacy, networking, and sandbox declarations. App target sources remain small composition roots; domain and transfer logic stay in `PictureLifterCore`.

**Tech Stack:** Xcode 17, XcodeGen, Swift 6, SwiftUI, Swift Package Manager, `xcodebuild`, `xcrun devicectl`.

---

## File Structure

- `project.yml`: XcodeGen source of truth for shared settings, local package dependency, app targets, schemes, and bundle IDs.
- `PictureLifter.xcodeproj/`: generated Xcode project committed so Xcode can open and run the apps without requiring XcodeGen at launch time.
- `Supporting/iOS/Info.plist`: iPhone privacy and local-network declarations.
- `Supporting/iOS/PictureLifterIPhone.entitlements`: iPhone local-network capability declaration.
- `Supporting/macOS/Info.plist`: Mac app metadata.
- `Supporting/macOS/PictureLifterMac.entitlements`: app sandbox and user-selected folder access declarations.
- `docs/native-apps.md`: reproducible build, install, launch, and device-validation commands.

### Task 1: Add iOS and macOS app metadata

**Files:**
- Create: `Supporting/iOS/Info.plist`
- Create: `Supporting/iOS/PictureLifterIPhone.entitlements`
- Create: `Supporting/macOS/Info.plist`
- Create: `Supporting/macOS/PictureLifterMac.entitlements`

- [ ] **Step 1: Write a failing device build command**

Run:

```bash
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterIPhone \
  -destination 'platform=iOS,id=00008101-001C30911411001E' \
  -derivedDataPath build/DerivedData \
  build
```

Expected: FAIL because `PictureLifter.xcodeproj` does not exist.

- [ ] **Step 2: Add platform declarations**

Create `Supporting/iOS/Info.plist` with these required keys:

```xml
<key>CFBundleDisplayName</key><string>Picture Lifter</string>
<key>NSPhotoLibraryUsageDescription</key><string>Picture Lifter necesita acceso a tu fototeca para preparar recursos multimedia para archivar.</string>
<key>NSPhotoLibraryAddUsageDescription</key><string>Picture Lifter necesita guardar el estado de los recursos multimedia archivados.</string>
<key>NSLocalNetworkUsageDescription</key><string>Picture Lifter busca Macs receptores emparejados en tu Wi-Fi doméstica.</string>
<key>NSBonjourServices</key><array><string>_picturelifter._tcp</string></array>
```

Create `Supporting/iOS/PictureLifterIPhone.entitlements` with `com.apple.developer.networking.multicast` set to `true`. Create `Supporting/macOS/PictureLifterMac.entitlements` with `com.apple.security.app-sandbox` and `com.apple.security.files.user-selected.read-write` set to `true`. Create the macOS `Info.plist` with `CFBundleDisplayName` set to `Picture Lifter`.

- [ ] **Step 3: Commit metadata**

```bash
git add Supporting
git commit -m "feat: add native app privacy and sandbox metadata"
```

### Task 2: Generate the application project

**Files:**
- Create: `project.yml`
- Create: `PictureLifter.xcodeproj/`

- [ ] **Step 1: Write the XcodeGen project specification**

Create `project.yml` with a local package reference and both app targets:

```yaml
name: PictureLifter
options:
  bundleIdPrefix: com.dmartorell.picturelifter
packages:
  PictureLifterPackage:
    path: .
targets:
  PictureLifterIPhone:
    type: application
    platform: iOS
    deploymentTarget: "17.0"
    sources: [Sources/PictureLifterIPhone]
    dependencies:
      - package: PictureLifterPackage
        product: PictureLifterCore
    info:
      path: Supporting/iOS/Info.plist
    entitlements:
      path: Supporting/iOS/PictureLifterIPhone.entitlements
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.dmartorell.picturelifter.iphone
        CODE_SIGN_STYLE: Automatic
        DEVELOPMENT_TEAM: ""
  PictureLifterMac:
    type: application
    platform: macOS
    deploymentTarget: "14.0"
    sources: [Sources/PictureLifterMac]
    dependencies:
      - package: PictureLifterPackage
        product: PictureLifterCore
    info:
      path: Supporting/macOS/Info.plist
    entitlements:
      path: Supporting/macOS/PictureLifterMac.entitlements
    settings:
      base:
        PRODUCT_BUNDLE_IDENTIFIER: com.dmartorell.picturelifter.mac
        CODE_SIGN_STYLE: Automatic
        DEVELOPMENT_TEAM: ""
schemes:
  PictureLifterIPhone:
    build:
      targets: { PictureLifterIPhone: all }
    run:
      config: Debug
  PictureLifterMac:
    build:
      targets: { PictureLifterMac: all }
    run:
      config: Debug
```

- [ ] **Step 2: Generate and inspect the project**

Run:

```bash
xcodegen generate
xcodebuild -project PictureLifter.xcodeproj -list
```

Expected: `PictureLifterIPhone` and `PictureLifterMac` appear as schemes.

- [ ] **Step 3: Commit the generated project**

```bash
git add project.yml PictureLifter.xcodeproj
git commit -m "feat: generate native app project"
```

### Task 3: Build, install, and launch the signed apps

**Files:**
- Modify: `docs/native-apps.md`

- [ ] **Step 1: Build both app bundles without signing**

Run:

```bash
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterMac \
  -destination 'platform=macOS' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterIPhone \
  -destination 'platform=iOS,id=00008101-001C30911411001E' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Expected: both commands end with `BUILD SUCCEEDED` and create `PictureLifterMac.app` and `PictureLifterIPhone.app` under `build/DerivedData/Build/Products`.

- [ ] **Step 2: Add operations documentation**

Create `docs/native-apps.md` containing these launch commands:

```bash
# macOS
open build/DerivedData/Build/Products/Debug/PictureLifterMac.app

# iPhone, after selecting a Development Team in Xcode Signing & Capabilities
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterIPhone \
  -destination 'platform=iOS,id=00008101-001C30911411001E' \
  -derivedDataPath build/DerivedData -allowProvisioningUpdates build
xcrun devicectl device install app \
  --device 5B910197-BF28-51B8-B8A7-7630202F9896 \
  build/DerivedData/Build/Products/Debug-iphoneos/PictureLifterIPhone.app
xcrun devicectl device process launch \
  --device 5B910197-BF28-51B8-B8A7-7630202F9896 \
  com.dmartorell.picturelifter.iphone
```

Document that the first launch may require trusting the developer certificate on the iPhone, and that automatic signing requires an Apple Development team.

- [ ] **Step 3: Commit documentation**

```bash
git add docs/native-apps.md
git commit -m "docs: document native app launch commands"
```

### Task 4: Verify package and application deliverables

**Files:**
- Modify: `AGENTS.md`

- [ ] **Step 1: Run all verification**

```bash
swift test
npm run typecheck
npm test
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterMac \
  -destination 'platform=macOS' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterIPhone \
  -destination 'platform=iOS,id=00008101-001C30911411001E' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Expected: all commands succeed.

- [ ] **Step 2: Document the app-project command**

Append to `AGENTS.md`:

```markdown
Generate the native Xcode project after changing `project.yml` with `xcodegen generate`. Native app build and launch commands are documented in `docs/native-apps.md`.
```

- [ ] **Step 3: Commit final verification documentation**

```bash
git add AGENTS.md
git commit -m "docs: record native app project workflow"
```

## Self-Review

- Spec coverage: Tasks 1–2 create signed application-target inputs, Task 3 produces and documents installable bundles, and Task 4 verifies package plus iOS and macOS builds.
- Placeholder scan: every generated file, build output, device identifier, bundle identifier, and install command is specified.
- Type consistency: both app targets import the existing `PictureLifterCore` package product; bundle IDs used by XcodeGen match the `devicectl` launch command.
