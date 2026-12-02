# wtrgt

wtrgt turns a video of a page — one you record or one you already have — into clean, selectable text, a short summary, and a searchable library. It is built for people who want the words out of a document they filmed: receipts, invoices, notes on a whiteboard, a page in a book. Recognition, cleanup, and storage all stay on the iPhone.

- **Platforms:** iPhone only, iOS 26 or later. There is no iPad or Mac app.
- **Status:** in development (version 1.0). No App Store or TestFlight release is set up in this repository.

## Features

### Capture

- Record a page with the camera. The video is written to a local file and read afterwards on the device.
- Live text while recording: yellow highlights over the words as they are recognized, plus a live transcript panel under the preview.
- Hide the live text with a chevron button; recording keeps running and the transcript keeps building.
- Recording timer, and the screen stays awake while recording.

### Import

- Bring in a video from **Photos** or **Files** (the **+** menu in the Library).
- Videos are copied into the app's own storage before the read starts, so the read survives leaving the screen.
- A video with no readable video track fails with a message instead of producing an empty scan.

### Reading the video

- Frames are read on device: a quick pass while you record, then a thorough pass over the whole saved video.
- Repeated readings of the same line collapse into one, keeping the best-confidence version. Numbers that disagree stay separate, so an invoice number is not "corrected" into the wrong one.
- Text comes back in reading order: top to bottom, left column before right on a two-column page, with paragraph breaks where the page has them.
- Tables are detected and appended as Markdown when their cells are not already in the text.
- A scan can resume after being interrupted: progress is checkpointed, and a background task, the Live Activity, or the next launch can finish an unfinished read.
- Each scan ends with a title (taken from the first line if the model isn't used), a thumbnail, and an average confidence percentage.

### On-device cleanup (Apple Intelligence)

- Optional cleanup fixes broken line wraps and obvious recognition mistakes, and an optional short summary is written — both on device with Apple's system model.
- Works only when Apple Intelligence is available for the device and the language; otherwise the recognized text is kept unchanged.
- **On-device model** screen (the Apple Intelligence icon in the Library toolbar) shows status, whether the current language is supported, the context size in tokens, and the languages on this iPhone, and has toggles for cleanup and summary plus a **Prepare** button.
- Runs are capped at about 8,000 characters through the model; the rest of the text is appended unchanged.

### Library

- A list of scans with thumbnail, title, date, and source (Camera, Photos, Files), including a "Reading" state for scans still processing.
- **Search** tab matches title, body text, and summary.
- **Copy text** to the clipboard in one tap.
- **Export** to plain text, Markdown, or PDF through the system share sheet.
- Swipe to delete, or **Delete scan** on the detail screen; the video, thumbnail, text, and Spotlight entry are removed together.
- Spotlight indexing, so a scan appears in system search and opens straight to the detail screen.

### System integration

- **Shortcuts**: "Scan text from video" (takes a video, or opens the camera) and "Start capture".
- **Control Center** control named "Start capture" that opens the camera.
- **Live Activity** with progress while a long video is read, including a Dynamic Island presentation.
- Accessibility identifiers and VoiceOver labels on the controls the UI tests drive.

### Privacy

- No network client at all — CI fails the build if `URLSession`, `NWConnection`, or `import Network` appears in the app, kit, widget, or package sources.
- No microphone access; the camera is used for video only.
- Videos, thumbnails, and text live in the app's Application Support folder. Spotlight indexing is on device.
- Privacy manifest declares no tracking and no collected data types; the only required-reason API is `UserDefaults`.

## Quick user guide

**First launch**

1. Open wtrgt. You land on **Library**; before any scan exists it says "No scans yet".
2. Allow camera access when iOS asks. If you decline, the Capture tab offers **Open Settings**.

**Record a page**

1. Tap the **Capture** tab.
2. Point the camera at the page and tap the round record button (**Start recording** to VoiceOver). It turns red.
3. Watch the highlights and the live transcript, or tap the chevron to hide them.
4. Tap the button again (**Stop recording**). The scan appears in **Library** as "Reading" and finishes on its own — you can leave the app.
5. Tap the scan to read it. If the read is long, a Live Activity shows progress and ends with "Text is ready".

**Scan a video you already have**

1. Tap the **Library** tab and the **+** button (**Import video**), then **Photos** or **Files**.
2. Pick the video. It is imported and read the same way a recording is.
3. Or run "Scan text from video" from Shortcuts with a video, which opens wtrgt on the new scan.

**Read, copy, and share a scan**

1. Tap a row in **Library**. The detail screen shows the video, date, source, confidence, summary, and text.
2. Tap **Copy text** to put the whole transcript on the clipboard, or select just part of it by hand.
3. Tap **Export** and choose **Text**, **Markdown**, or **PDF**; the share sheet opens with the file.

**Find and remove scans**

1. Tap the **Search** tab and type into **Search scans** — titles, body text, and summaries all match.
2. Swipe a row in **Library** to delete, or open the scan and tap **Delete scan**. Confirm in the dialog.

**Turn cleanup on or off**

1. In **Library**, tap the Apple Intelligence icon (**On-device model**).
2. Check **Status**; if it says "Ready", use the toggles for **Clean up recognition** and **Write a short summary**.
3. Tap **Prepare** to warm the model, then **Done**.

**Scanning from the Lock Screen or Home Screen**

1. Add the wtrgt "Start capture" control in Control Center, or use the Shortcuts app.
2. Running it opens wtrgt on the **Capture** tab ready to record.

## Building and testing

Requires Xcode 26 or newer. Open `Wtrgt.xcodeproj`, choose the **Wtrgt** scheme, and run on an iPhone simulator or device. The bundle identifier is `com.willcraig.wtrgt`; the Home Screen name is **wtrgt**.

Package tests (merge, reading order, tables, export, PDF) need only a Swift 6.2 toolchain and run anywhere, including Linux:

```sh
cd WtrgtCore
swift test --parallel
```

Build the app and run the UI tests:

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

For the record journey, grant the simulator camera first:

```sh
xcrun simctl privacy booted grant camera com.willcraig.wtrgt
```

The library UI test launches with `--wtrgt-seed-library`, which inserts two fixed scans; the argument is ignored otherwise. Continuous integration runs the package tests on `ubuntu-latest` (plus the no-network check) and the Xcode build and UI tests on `macos-latest`. See [AGENTS.md](AGENTS.md) for the environment caveat: the Apple SDK targets were not compiled in the environment that authored this repository, so a green `swift test` is not a green Xcode build.

## Layout

- `WtrgtCore` — merge, reading order, tables, PDF and text export (Swift package, tested)
- `WtrgtKit` — accessibility identifiers, launch flags, App Intents, Live Activity attributes
- `Wtrgt` — the SwiftUI app
- `WtrgtWidgets` — Control Center control and the processing Live Activity
- `WtrgtUITests` — record, import, and library journeys

Design notes and the pipeline diagram: [docs/DESIGN.md](docs/DESIGN.md).

Planned work: see [ROADMAP.md](ROADMAP.md).

## License

MIT. See [LICENSE](LICENSE). Copyright © 2026 Will Craig.
