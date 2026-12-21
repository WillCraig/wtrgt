import Foundation

/// Accessibility identifiers shared by the app and UI tests.
public enum A11y {
    public static let wordmark = "app.wordmark"
    public static let libraryTab = "tab.library"
    public static let captureTab = "tab.capture"
    public static let searchTab = "tab.search"
    public static let recordButton = "capture.record"
    public static let captureError = "capture.error"
    public static let captureDenied = "capture.denied"
    public static let collapseTranscript = "capture.collapse"
    public static let liveTranscript = "capture.transcript"
    public static let importMenu = "library.import"
    public static let importPhotos = "library.import.photos"
    public static let importFiles = "library.import.files"
    public static let modelButton = "library.model"
    public static let emptyLibrary = "library.empty"
    public static let detailPlaceholder = "library.detailPlaceholder"
    public static let noResults = "library.noResults"
    public static let searchField = "library.search"
    public static func scanRow(_ id: UUID) -> String { "library.scan.\(id.uuidString)" }
    public static let scanDetailMetadata = "scan.detail.metadata"
    public static let scanDetailText = "scan.detail.text"
    public static let deleteScan = "scan.delete"
    public static let copyText = "scan.copy"
    public static let exportMenu = "scan.export"
    public static let persistenceRecovery = "persistence.recovery"
    public static let persistenceRetry = "persistence.retry"
    public static let persistenceReset = "persistence.reset"
    public static let modelStudio = "model.studio"
    public static let modelDone = "model.done"
    public static let modelPrepare = "model.prepare"
    public static let settingsButton = "library.settings"
    public static let settings = "settings.root"
    public static let settingsDone = "settings.done"
    public static let recognitionLanguagePicker = "settings.recognitionLanguage"
    public static let exportDiagnostics = "settings.exportDiagnostics"
    public static let sendFeedback = "settings.sendFeedback"
    public static let editScan = "scan.edit"
    public static let doneEditing = "scan.edit.done"
    public static let undoEdit = "scan.edit.undo"
    public static let redoEdit = "scan.edit.redo"
    public static let retryScan = "scan.retry"
    public static let rereadScan = "scan.reread"
    public static let scanSummary = "scan.detail.summary"
    public static let recognitionWarning = "scan.detail.recognitionWarning"
}

/// Fixed library rows created only when UI tests pass `--wtrgt-seed-library`.
public enum UITestFixtures {
    public static let seedArgument = "--wtrgt-seed-library"
    public static let compactSizeClassArgument = "--wtrgt-size-class-compact"
    public static let regularSizeClassArgument = "--wtrgt-size-class-regular"
    public static let seedVideoArgument = "--wtrgt-seed-video"
    public static let seedTranscriptArgument = "--wtrgt-seed-transcript"
    public static let seedFailedArgument = "--wtrgt-seed-failed"
    public static let failedID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
    public static let failedTitle = "Interrupted scan"
    public static let videoID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
    public static let videoTitle = "Warehouse walkthrough"
    public static let videoSummary = "Shelf labels from aisles 4 through 9, with two damaged pallets flagged near the loading dock."
    public static let videoBody = "AISLE 4 / BAY 12\nBolts M8 x 40, qty 3 cartons\nAISLE 5 / BAY 3\nHydraulic fittings, qty 12\nDAMAGED: Pallet 7731, Pallet 7732\nAISLE 9 / BAY 1\nReturn to supplier before Friday"
    public static let invoiceID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    public static let notesID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    public static let invoiceTitle = "Quarterly invoice"
    public static let notesTitle = "Field notes"
    public static let invoiceBody = "Acme supply\nBolts 3\nTotal 40"
    public static let notesBody = "Walked the north gate and logged the serials."
    public static let invoiceQuery = "Acme"
}
