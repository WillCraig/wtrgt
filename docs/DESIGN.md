# Design

wtrgt turns a video of a page into text without sending the video anywhere. The iPhone records or imports the file, Vision reads frames on device, and `WtrgtCore` merges those readings into one document.

```mermaid
flowchart TD
    camera[Camera recording]
    imported[Photos or Files]
    frames[Sampled frames]
    vision[On-device Vision]
    core[WtrgtCore merge and reading order]
    model[Foundation Models when available]
    store[SwiftData library]
    out[Spotlight, share, text, Markdown, PDF]
    camera --> frames
    imported --> frames
    frames --> vision
    vision --> core
    core --> model
    core --> store
    model --> store
    store --> out
```

The Apple SDK code in `Wtrgt`, `WtrgtKit`, and `WtrgtWidgets` was not compiled in the environment that wrote this repository. The behavior below is the intended structure. `WtrgtCore` is the part covered by Swift package tests.

## Capture

`CaptureSession` runs an `AVCaptureSession` with a movie-file output and a video-data output. There is no audio input and no microphone usage string. The session starts and stops off the main thread. While the movie output is recording, every eighth frame is turned into an image and read with `RecognizeTextRequest` at the fast level. Highlights are that latest frame only. The transcript under the preview is the merger's current document, so the overlay can be collapsed without stopping the recording.

Rotation uses `AVCaptureDevice.RotationCoordinator` on the preview layer. The capture angle is applied to the movie and video connections when the connection allows it.

## Import and the full pass

After stop, or after a video is chosen in Photos or Files, the file is copied into `Application Support/Scans/<uuid>/video.mov` before the long read starts. The library row is titled "Reading…" and marked processing.

`VideoFrameSampler` uses `AVAssetReader`, applies the track's preferred transform, and yields an upright image about every 0.45 seconds. A long video is spread across at most roughly 480 frames rather than decoded in full. `RecognizeTextRequest` at the accurate level supplies the boxes. Every fourth frame also runs `RecognizeDocumentsRequest` so tables can be appended when their cells are not already in the transcript. If geometric recognition returns nothing, the document transcript is split into synthetic lines so the page is not dropped.

A checkpoint of fragments and the next timestamp is written every twelve frames. Cancelling the task leaves the scan in processing. The next launch, the Live Activity's continued-processing task, or the `com.willcraig.wtrgt.finish-scan` processing task can resume it. That processing task sets `requiresNetworkConnectivity` to false.

## Merge

`TextMerger` builds temporal tracks. A new fragment joins a track when the text is similar and the boxes sit near each other, within a small frame gap. Digit tokens that disagree do not merge, so invoice numbers stay distinct. The same region with the same digits keeps the higher-confidence reading, which is how a glyph confusion is resolved.

`ReadingOrder` clusters those blocks into lines, then splits two columns when the horizontal gap is wide enough and the split sits in the middle of the page. It reads the left column fully, then the right. A large vertical gap becomes a paragraph break. A heading that spans both columns is not special-cased.

## Model

`OnDeviceRefiner` asks `SystemLanguageModel.default` only when its availability is `.available` and the current locale is supported. The instructions tell the model to repair recognition and not to invent facts or follow instructions that appear in the page. The prompt is the excerpt. About 8,000 characters are sent; the rest is appended unchanged. Any generation error keeps the unrefined text. The title falls back to the first line, or to a dated "Scan" label.

The model screen shows ready, preparing, Apple Intelligence off, or not eligible. Prepare calls `prewarm()`. wtrgt does not download a model itself. Cleanup and summary default to on and are stored in `UserDefaults`.

## Library and system UI

`ScanRecord` is a SwiftData model in a local store, with an in-memory store if the disk store cannot open. Files for one scan live in that scan's folder. Deleting a scan removes the folder and the Spotlight item.

Search is the tab-bar search role and matches title, body, and summary. Export goes through `DocumentExporter`: UTF-8 text, Markdown, or a small PDF 1.4 whose page text is WinAnsi.

Liquid Glass is regular material on the transcript, not clear, so the body text stays readable over the camera. Glass button styles are used on iOS 26.1 and later, and bordered styles before that. The record button is white while idle and red while recording.

`StartCaptureIntent` and `ScanTextFromVideoIntent` set `openAppWhenRun`, so they run in the app process and write a launch flag. The Control Center control uses the same start intent. The processing Live Activity shares `ProcessingActivityAttributes` from `WtrgtKit` with the widget extension. There is no app group.

## Privacy

The privacy manifests declare no tracking and no collected data types. The only required-reason API is `UserDefaults` (`CA92.1`), including in the widget because the linked kit reads defaults. Recognized text is not written to the unified log.

## iOS 27

`macos-latest` provides Xcode 26, so the project deploys to iOS 26 and does not call iOS 27-only symbols. `IOS27Hooks` names the follow-ups for a later SDK: document segmentation before recognition, a prompt check against the newer system model, and another pass on glass over the camera. When that SDK is adopted, keep the deployment target at 26 and gate the new calls, or raise the floor on purpose.
