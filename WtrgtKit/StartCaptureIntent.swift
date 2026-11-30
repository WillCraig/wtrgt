import AppIntents

public struct StartCaptureIntent: AppIntent {
    public static let title: LocalizedStringResource = "Start Capture"
    public static let description = IntentDescription("Open wtrgt and point the camera at a document.")
    public static let openAppWhenRun = true

    public init() {}

    public func perform() async throws -> some IntentResult {
        WtrgtLaunch.requestCapture()
        return .result()
    }
}
