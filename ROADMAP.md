# Roadmap

Version 1.0, in development. iPhone and iPad, iOS 26 or later, no Mac app. No App Store or
TestFlight release is set up in this repository. Recognition, cleanup, and storage stay
on the device.

## Done

- Camera recording, with a live text overlay and transcript that can be collapsed while the recording continues
- Import from Photos and Files, with the video copied into the app's own storage before the read starts
- On-device Vision: fast frames while recording, then a full pass over the saved video at the accurate level
- Merge across frames, reading order (top to bottom, two columns), and table detection in `WtrgtCore`, which `swift test` covers on both CI runners
- Checkpointed reads that resume from the Live Activity, a background processing task, or the next launch
- Optional on-device cleanup, summary, and title with Apple Intelligence, with a status screen and Prepare button
- Library with search over title, body, and summary; copy; export to text, Markdown, and PDF
- Spotlight indexing, Live Activity with Dynamic Island, Shortcuts, and a Control Center control
- Privacy manifest, no network client (CI fails the build if one appears), no microphone permission
- Edit recognized text on a finished scan with undo/redo, title-fallback and Spotlight refresh, and a guard against editing a processing scan
- Recognition language selection (automatic or explicit), per-scan language recording, script-mismatch warning, and re-read with current settings
- Retry for transient failed scans using the video already copied into the app
- Deleting a scan mid-read cancels the read and never recreates its folder or Spotlight entry
- Incremental live transcript merge, table-to-table dedupe with bounded checkpoints, cached downsampled thumbnails
- VoiceOver-readable live transcript and structured scan paragraphs with headings
- MetricKit payload persistence, Settings diagnostics export, Send Feedback, and dSYM documentation
- Rotation coordinator set up after cold-start configuration and capture angle updates during recording
- Universal iPhone and iPad layout, adaptive size classes, fold-region avoidance hooks, and sensible iPad window minimum size
- Shipped in this cycle: the iOS 27 archive and Siri-text fix ([#3](https://github.com/WillCraig/wtrgt/pull/3)) and the README overhaul ([#4](https://github.com/WillCraig/wtrgt/pull/4)). A first TestFlight upload was built from the same patch set, but there is no release set up in this repository.

## Next

Ranked. Each line is the reason to do it, not a spec.

1. **Multi-page scans.** A receipt stapled to an invoice, or a page that needs two passes, currently becomes two unrelated scans; page dividers would make one document out of them.
2. **Share extension.** Sending a video in from Photos or Files should not require opening wtrgt, switching tabs, and using the import menu.
3. **Tags, folders, and saved filters.** Search is the only way to find a scan in a library of a hundred, and it is a linear text scan with no way to pin a set.
4. **Re-run cleanup on a finished scan.** The cleanup and summary toggles only affect new reads, so turning them on later cannot improve the scans already in the library.
5. **A widget for the latest scan, plus one-tap capture.** The Control Center control starts capture; a Home Screen surface that also shows the last scan makes the app reachable without opening it.
6. **Export with the page image.** A PDF of text alone loses the layout someone filmed; pairing each exported document with the best frame keeps the evidence.
7. **Merge two scans of the same document.** Re-recording a page is common; collapsing a continuation or duplicate pair would prevent two half-documents in the library.
8. **Read a scanned table as a spreadsheet.** Tables are appended as Markdown; CSV or a real table export is what people do with an invoice next.

## Known limitations

- PDF export uses a built-in Helvetica/WinAnsi font; non-WinAnsi text is preserved for selection via `/ActualText` but is not rendered with a script-specific glyph font.
- Recognition quality depends on the selected language list; automatic detection runs on the accurate pass, not the fast live pass.
- A read cannot be cancelled from the UI; deleting its scan cancels it and cleans up files.
- iPad free-form window resizing and iPhone Duo fold behavior are covered by layout hooks and simulator checks, but real hardware fold behavior is not assumed available in CI.

## Not doing

- **Apple Watch as a remote.** The camera session, the save path, and the Live Activity all assume the phone is in hand; the remote would add a platform for one button.
- **On-device translation of a finished scan.** Apple's translation assets and the language-model path are not reliable enough offline for the languages wtrgt's users film, so it would be a feature that fails quietly.
- **Full-width headings that span two columns.** This is a reading-order defect in `WtrgtCore`, not a roadmap item; it is tracked as a bug so the fix lands with tests.

## Waiting on an SDK

`macos-latest` provides Xcode 26, so the project deploys to iOS 26 and does not call iOS 27-only symbols. `IOS27Hooks` names the follow-ups for a later SDK: page segmentation before recognition, a prompt re-check against the newer system model, Vision tool types, and another pass on glass over the camera. When that SDK is adopted, keep the deployment target at 26 and gate the new calls, or raise the floor on purpose.
