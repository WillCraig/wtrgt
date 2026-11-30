import Foundation

/// Notes for the iOS 27 SDK. This target builds against the iOS 26 SDK because
/// GitHub-hosted `macos-latest` provides Xcode 26, not the Xcode 27 image.
/// Do not reference iOS 27-only symbols in this file.
enum IOS27Hooks {
    /// When the project is opened in Xcode 27, run document segmentation on the
    /// full-quality pass before recognition and correct perspective from the
    /// quadrilateral. The iOS 26 path sends upright frames straight to
    /// RecognizeDocumentsRequest and RecognizeTextRequest.
    static let segmentDocumentBeforeOCR = "vision.detectDocumentSegmentation"

    /// iOS 27 adds Vision tool types such as OCRTool and BarcodeReaderTool.
    /// wtrgt does not call them. A later pass can offer them only as on-device
    /// helpers behind an availability check.
    static let visionTools = "vision.tools.ocr"

    /// The system language model shipped with iOS 27 is a new version.
    /// Re-read OnDeviceRefiner's instructions against that model before
    /// changing the prompt. The refiner already refuses to run when the model
    /// is unavailable and keeps the recognized text.
    static let foundationModelPromptReview = "foundation-models.version.27"

    /// Retest regular glass over the camera preview. Clear glass stays
    /// inappropriate for the transcript panel: the text is not bold enough,
    /// and the preview would need a dimming layer that hides the page.
    static let liquidGlassRetest = "swiftui.glass.camera"
}
