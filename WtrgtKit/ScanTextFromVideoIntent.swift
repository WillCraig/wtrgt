import AppIntents
import Foundation
import UniformTypeIdentifiers

public struct ScanTextFromVideoIntent: AppIntent {
    public static let title: LocalizedStringResource = "Scan Text from Video"
    public static let description = IntentDescription(
        "Extract text from a video on this iPhone. Nothing is uploaded."
    )
    public static let openAppWhenRun = true

    @Parameter(
        title: "Video",
        description: "A video of a document or file.",
        supportedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie, .video]
    )
    public var video: IntentFile?

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        if let video {
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("wtrgt-import-\(UUID().uuidString).mov")
            if let fileURL = video.fileURL {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: fileURL, to: destination)
            } else {
                try video.data.write(to: destination, options: .atomic)
            }
            WtrgtLaunch.stageVideo(at: destination)
            return .result(dialog: "Reading that video on this iPhone.")
        }
        WtrgtLaunch.requestCapture()
        return .result(dialog: "Opening the camera.")
    }
}
