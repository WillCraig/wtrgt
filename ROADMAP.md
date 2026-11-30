# Roadmap

## In this build

- Manual camera recording with a live text overlay that can be collapsed while recording continues
- Import from Photos and Files
- On-device Vision for live frames and a full pass over the saved video
- Merge across frames, reading order, and table markdown in `WtrgtCore`
- Optional on-device cleanup and summary when Apple Intelligence is available
- A library of scans with search, copy, and export to text, Markdown, and PDF
- Spotlight indexing, a Live Activity while a long video is read, and background tasks that can resume an unfinished scan
- Shortcuts for “Scan text from video” and “Start capture”, plus a Control Center control
- A privacy manifest and no microphone permission

## Later

- Perspective correction. On an iOS 27 SDK, segment the page before recognition. The hook is in `Wtrgt/Support/IOS27Hooks.swift`. This target stays on the iOS 26 SDK so `macos-latest` can build it.
- Full-width headings that span two columns. Today a heading is kept in the column that contains it.
- A share extension so a video can be sent in from another app without opening the library first
- A widget that shows the latest scan
- Apple Watch as a remote for start and stop
- On-device translation of a finished scan
