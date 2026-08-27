# Native app build and launch

Build the app bundles without signing:

```bash
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterMac \
  -destination 'platform=macOS' -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
xcodebuild -project PictureLifter.xcodeproj -scheme PictureLifterIPhone \
  -destination 'platform=iOS,id=00008101-001C30911411001E' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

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

The first launch may require trusting the developer certificate on the iPhone. Automatic signing requires an Apple Development team.
