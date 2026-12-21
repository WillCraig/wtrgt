import XCTest
import WtrgtKit

final class FeaturesTests: XCTestCase {
    @MainActor
    func testLiveTranscriptExposesRecognizedTextAndSurvivesRotation() {
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedTranscriptArgument]
        app.launch()

        tapTab("Capture", in: app)

        let transcript = app.descendants(matching: .any)[A11y.liveTranscript].firstMatch
        XCTAssertTrue(transcript.waitForExistence(timeout: 10), "Live transcript did not appear:\n\(app.debugDescription)")
        let value = (transcript.value as? String) ?? ""
        XCTAssertTrue(
            value.contains("Quarterly invoice") && value.contains("Total 40"),
            "Live transcript accessibility value did not expose the recognized text: \(value)"
        )

        rotateAndWait(to: .landscapeLeft, in: app)
        assertWithinWindow(transcript, in: app, label: "Landscape live transcript")
        XCTAssertEqual((transcript.value as? String) ?? "", value, "Live transcript text was lost after rotation")
        let record = app.buttons[A11y.recordButton].firstMatch
        assertWithinWindow(record, in: app, label: "Landscape record button")

        rotateAndWait(to: .portrait, in: app)
        assertWithinWindow(transcript, in: app, label: "Portrait live transcript")
        XCTAssertEqual((transcript.value as? String) ?? "", value, "Live transcript text was lost after rotating back")
    }

    @MainActor
    func testEditFinishedScanAndUndo() {
        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument]
        app.launch()

        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        XCTAssertTrue(invoice.waitForExistence(timeout: 10))
        invoice.tap()

        let edit = app.buttons[A11y.editScan].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "Edit button missing:\n\(app.debugDescription)")
        edit.tap()

        let editor = app.textViews[A11y.scanDetailText].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "Text editor missing:\n\(app.debugDescription)")
        editor.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.9)).tap()
        editor.typeText(" EDITED")

        let done = app.buttons[A11y.doneEditing].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()

        let editedText = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "EDITED")
        ).firstMatch
        XCTAssertTrue(editedText.waitForExistence(timeout: 10), "Edited text was not saved:\n\(app.debugDescription)")

        let undo = app.buttons[A11y.undoEdit].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "Undo button missing after edit:\n\(app.debugDescription)")
        undo.tap()

        let stillEdited = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "EDITED")
        ).firstMatch
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: stillEdited
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [gone], timeout: 10),
            .completed,
            "Undo did not restore the original text:\n\(app.debugDescription)"
        )
    }

    @MainActor
    func testFailedScanOffersRetryAndBecomesReady() {
        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument, UITestFixtures.seedFailedArgument]
        app.launch()

        let row = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.failedID)].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Failed fixture row missing:\n\(app.debugDescription)")
        row.tap()

        let retry = app.buttons[A11y.retryScan].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 10), "Retry button missing on failed scan:\n\(app.debugDescription)")
        retry.tap()

        let emptyMessage = app.staticTexts["No text was recognized in this video."].firstMatch
        XCTAssertTrue(
            emptyMessage.waitForExistence(timeout: 45),
            "Retried scan did not finish reading:\n\(app.debugDescription)"
        )
    }

    @MainActor
    func testSettingsScreenShowsRecognitionAndDiagnostics() {
        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument]
        app.launch()

        let settingsButton = app.buttons[A11y.settingsButton].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "Settings button missing:\n\(app.debugDescription)")
        settingsButton.tap()

        let settings = app.descendants(matching: .any)[A11y.settings].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "Settings screen missing:\n\(app.debugDescription)")
        XCTAssertTrue(app.buttons[A11y.recognitionLanguagePicker].waitForExistence(timeout: 5) || app.staticTexts["Recognition language"].exists)
        XCTAssertTrue(app.buttons[A11y.sendFeedback].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[A11y.exportDiagnostics].waitForExistence(timeout: 5))

        let done = app.buttons[A11y.settingsDone].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: settings)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed)
    }
}
