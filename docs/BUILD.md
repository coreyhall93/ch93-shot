# Build CH93 Shot

Use a current Xcode with the macOS SDK. The deployment target is macOS 13. Open `CH93Shot.xcodeproj`, select the `CH93Shot` scheme, and press ⌘R for a local debug run. Debug builds use `com.coreyhall.ch93shot.debug` and keep their preferences and CLI socket separate.

## Local release build

Run the following command from the repository root. Xcode resolves the pinned packages on the first build.

```bash
xcodebuild -project CH93Shot.xcodeproj -scheme CH93Shot -configuration Release -destination 'platform=macOS' -derivedDataPath build/Local CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO build
open 'build/Local/Build/Products/Release/CH93 Shot.app'
```

An ad hoc build is for this Mac. macOS may ask for screen recording permission again after a rebuild. Quit any installed copy before launching another build with the same bundle ID.

## Universal build for signing

```bash
xcodebuild -project CH93Shot.xcodeproj -scheme CH93Shot -configuration Release -destination 'generic/platform=macOS' -derivedDataPath build/Universal ONLY_ACTIVE_ARCH=NO ARCHS="arm64 x86_64" SWIFT_COMPILATION_MODE=incremental CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

The result is `build/Universal/Build/Products/Release/CH93 Shot.app`. Xcode embeds the `ch93shot` CLI at `Contents/Helpers/ch93shot`. Both executables need to be signed before distribution. Follow [the packaging guide](RELEASES.md).

## Checks

```bash
swift test --package-path Packages/CH93ShotCLIKit
swift tools/localization/CatalogTool.swift verify
xcodebuild -project CH93Shot.xcodeproj -scheme CH93Shot -destination 'platform=macOS' -derivedDataPath build/Local -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO test
```

Some UI and recording tests need an interactive Mac. See [the CI workflow](../.github/workflows/ci.yml) for the current exclusions. The catalog check compares source keys. Run `LocalizationUntranslatedKeyTests` to check the strings Xcode actually embeds.

## App icon

Edit `artwork/CH93Shot.png` and run `scripts/generate-app-icon-assets.sh` with ImageMagick installed. The script writes ten sizes with the artwork centered inside an 832 × 832 area on a transparent 1024 × 1024 canvas. The menu bar uses a separate monochrome template.
