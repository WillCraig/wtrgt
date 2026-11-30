# wtrgt

wtrgt reads text out of a video on the iPhone that recorded it. Point the camera at a page, or bring in a video you already have. Recognition, cleanup, and the library stay on the device.

The Xcode scheme and target are **Wtrgt**. The bundle identifier is `com.willcraig.wtrgt`. The name on the Home Screen is **wtrgt**.

## Run it

Open `Wtrgt.xcodeproj` in Xcode 26 or newer, select the **Wtrgt** scheme, and run it on an iPhone. The deployment target is iOS 26. The project is iPhone only.

The first time you record, iOS asks for the camera. wtrgt does not use the microphone. The photo-library string is there for videos you pick; the system shows that prompt only when it needs to.

## Tests you can run anywhere

The merge, reading order, and export code lives in `WtrgtCore` and does not link Apple frameworks.

```sh
cd WtrgtCore
swift test --parallel
```

GitHub Actions runs that package on `ubuntu-latest`, and builds and UI-tests the Xcode project on `macos-latest`. See [AGENTS.md](AGENTS.md).

The Apple SDK targets were not compiled in the environment that wrote this repository. A green `swift test` is not a green Xcode build.

## Privacy

Video, thumbnails, and extracted text are stored in the app's local Application Support folder. Nothing in the app opens a network connection to send a page away. Optional cleanup uses Apple's on-device system model when Apple Intelligence is available, and the recognized text is kept when it is not. Spotlight indexing is on-device.

The planned list is in [ROADMAP.md](ROADMAP.md). The pipeline is drawn in [docs/DESIGN.md](docs/DESIGN.md).
