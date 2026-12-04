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
    public static let noResults = "library.noResults"
    public static let searchField = "library.search"
    public static func scanRow(_ id: UUID) -> String { "library.scan.\(id.uuidString)" }
    public static let deleteScan = "scan.delete"
    public static let copyText = "scan.copy"
    public static let exportMenu = "scan.export"
    public static let persistenceRecovery = "persistence.recovery"
    public static let persistenceRetry = "persistence.retry"
    public static let persistenceReset = "persistence.reset"
}

/// Fixed library rows created only when UI tests pass `--wtrgt-seed-library`.
public enum UITestFixtures {
    public static let seedArgument = "--wtrgt-seed-library"
    public static let invoiceID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    public static let notesID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
    public static let invoiceTitle = "Quarterly invoice"
    public static let notesTitle = "Field notes"
    public static let invoiceBody = "Acme supply\nBolts 3\nTotal 40"
    public static let notesBody = "Walked the north gate and logged the serials."
    public static let invoiceQuery = "Acme"
}
