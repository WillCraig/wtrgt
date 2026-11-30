# Working on wtrgt

wtrgt is an iPhone app. The text-merging and export logic is a Swift package so it can be tested without Xcode. The app, widget, and UI tests are Apple SDK targets.

## What this environment did not compile

The environment that authored the repository has a Linux Swift toolchain and no Xcode. `Wtrgt`, `WtrgtKit`, `WtrgtWidgets`, and `WtrgtUITests` were not compiled here. Do not treat a green package test as a verified app. The `macos-latest` workflow is the compile.

## Package tests

```sh
cd WtrgtCore
swift test --parallel
```

Swift 6.2 is enough. The package tools version is 6.0. Platforms in the manifest are iOS 17 and macOS 14 so the package still builds on Linux; the app deployment target is iOS 26.

## Xcode

Open `Wtrgt.xcodeproj`. The shared scheme is **Wtrgt**. It builds the app (and, through target dependencies, the widget and `WtrgtKit`) and runs `WtrgtUITests`.

Signing uses team `R956U7L6NL` and automatic signing. Continuous integration overrides that:

```sh
xcodebuild \
  -project Wtrgt.xcodeproj \
  -scheme Wtrgt \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath /tmp/wtrgt-dd \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build test
```

Grant the simulator camera before UI tests if you want the record journey to pass the permission prompt:

```sh
xcrun simctl privacy booted grant camera com.willcraig.wtrgt
```

The library UI test launches with `--wtrgt-seed-library`. That argument inserts two fixed scans and is ignored otherwise.

The widget appex is embedded without a nested codesign attribute so an unsigned CI build can copy it. A normal Xcode run on a device uses automatic signing for the app and the extension.

## Continuous integration

Workflows use GitHub-hosted runners only.

- `ubuntu-latest` installs Swift 6.2.3 and runs `swift test` in `WtrgtCore`. It also rejects `URLSession`, `NWConnection`, and `import Network` under the app, kit, widget, and package sources.
- `macos-latest` runs the package tests and `xcodebuild build test` against an available iPhone simulator, preferring the name iPhone 17. It does not use a self-hosted runner or the Xcode 27 image.

## Layout

- `WtrgtCore` — merge, reading order, tables, PDF and text export
- `WtrgtKit` — accessibility identifiers, launch flags, App Intents, Live Activity attributes
- `Wtrgt` — SwiftUI app
- `WtrgtWidgets` — Control Center control and the processing Live Activity
- `WtrgtUITests` — record, import, and library journeys
- `docs/DESIGN.md` — pipeline and the iOS 27 notes
