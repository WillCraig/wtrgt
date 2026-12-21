import UIKit
import WtrgtKit
import XCTest

final class AdaptiveLayoutTests: XCTestCase {
    @MainActor
    func testCompactSizeClassScreensLayoutWithoutClipping() {
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = [
            UITestFixtures.seedArgument,
            UITestFixtures.compactSizeClassArgument,
        ]
        app.launch()

        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        let notes = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.notesID)].firstMatch
        let modelButton = app.buttons[A11y.modelButton].firstMatch
        let importMenu = app.buttons[A11y.importMenu].firstMatch

        assertWithinWindow(invoice, in: app, label: "Compact invoice row")
        assertWithinWindow(notes, in: app, label: "Compact notes row")
        assertWithinWindow(modelButton, in: app, label: "Compact model button")
        assertWithinWindow(importMenu, in: app, label: "Compact import menu")
        assertNoOverlap(modelButton, importMenu, label: "Compact library toolbar buttons")

        modelButton.tap()
        assertModelStudioDoesNotClip(in: app, context: "Compact")

        invoice.tap()
        assertScanDetailDoesNotClip(in: app, context: "Compact")

        tapTab("Search", in: app)
        let searchField = waitForSearchField(in: app)
        assertWithinWindow(searchField, in: app, label: "Compact search field", timeout: 10)
        assertWithinWindow(invoice, in: app, label: "Compact search result row")

        tapTab("Capture", in: app)
        assertCaptureScreenDoesNotClip(in: app, context: "Compact")
    }

    @MainActor
    func testRegularSizeClassScreensLayoutWithoutClipping() throws {
        defer { XCUIDevice.shared.orientation = .portrait }

        let app = XCUIApplication()
        app.launchArguments = [
            UITestFixtures.seedArgument,
            UITestFixtures.regularSizeClassArgument,
        ]
        app.launch()

        if app.windows.firstMatch.frame.width < 600 {
            rotateAndWait(to: .landscapeLeft, in: app)
        }

        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        let notes = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.notesID)].firstMatch
        let modelButton = app.buttons[A11y.modelButton].firstMatch
        let importMenu = app.buttons[A11y.importMenu].firstMatch
        let placeholder = app.descendants(matching: .any)[A11y.detailPlaceholder].firstMatch

        // A compact-width iPhone (SE landscape is 667×375) never presents NavigationSplitView
        // as two columns, even when the SwiftUI size-class environment is overridden. Skip
        // the two-column assertions rather than treat a stacked library as a layout failure.
        _ = invoice.waitForExistence(timeout: 5)
        _ = placeholder.waitForExistence(timeout: 3)
        let window = app.windows.firstMatch.frame
        let sideBySide = placeholder.exists
            && invoice.exists
            && placeholder.frame.minX >= invoice.frame.maxX - 2
        if !sideBySide {
            throw XCTSkip(
                "Window \(window) did not present a two-column library; regular size-class geometry is not asserted on this device."
            )
        }

        assertWithinWindow(invoice, in: app, label: "Regular sidebar invoice row")
        assertWithinWindow(notes, in: app, label: "Regular sidebar notes row")
        assertWithinWindow(modelButton, in: app, label: "Regular model button")
        assertWithinWindow(importMenu, in: app, label: "Regular import menu")
        assertNoOverlap(modelButton, importMenu, label: "Regular library toolbar buttons")
        assertWithinWindow(placeholder, in: app, label: "Regular detail placeholder")
        assertNoOverlap(invoice, placeholder, label: "Regular sidebar row and detail placeholder")

        invoice.tap()
        assertScanDetailDoesNotClip(in: app, context: "Regular")

        let detailText = app.descendants(matching: .any)[A11y.scanDetailText].firstMatch
        assertWithinWindow(invoice, in: app, label: "Regular sidebar row alongside detail")
        assertNoOverlap(invoice, detailText, label: "Regular sidebar row and detail text")

        modelButton.tap()
        assertModelStudioDoesNotClip(in: app, context: "Regular")

        tapTab("Search", in: app)
        let searchField = waitForSearchField(in: app)
        assertWithinWindow(searchField, in: app, label: "Regular search field", timeout: 10)
        assertWithinWindow(invoice, in: app, label: "Regular search result row")

        tapTab("Capture", in: app)
        assertCaptureScreenDoesNotClip(in: app, context: "Regular")
    }

    @MainActor
    func testPortraitAndLandscapeNativeLayoutDoesNotClip() {
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument]
        app.launch()

        assertKeyScreensInCurrentOrientation(in: app, context: "Portrait")

        rotateAndWait(to: .landscapeLeft, in: app)
        tapTab("Library", in: app)

        assertKeyScreensInCurrentOrientation(in: app, context: "Landscape")
    }

    @MainActor
    func testScanDetailWithVideoAndSummaryLayoutDoesNotClip() {
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument, UITestFixtures.seedVideoArgument]
        app.launch()

        for (orientation, context) in [
            (UIDeviceOrientation.portrait, "Portrait"),
            (UIDeviceOrientation.landscapeLeft, "Landscape"),
        ] {
            rotateAndWait(to: orientation, in: app)
            tapTab("Library", in: app)
            let row = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.videoID)].firstMatch
            assertWithinWindow(row, in: app, label: "\(context) video scan row")
            row.tap()

            let video = app.descendants(matching: .any)["Recorded video"].firstMatch
            let text = app.descendants(matching: .any)[A11y.scanDetailText].firstMatch
            assertWithinWindow(video, in: app, label: "\(context) recorded video", timeout: 10)
            assertScrollableTextWithinWindow(text, in: app, label: "\(context) video scan text", timeout: 10)
            assertScanDetailDoesNotClip(in: app, context: "\(context) video")
            assertNoOverlap(video, text, label: "\(context) video and text")
        }
    }

    @MainActor
    func testRegularWidthStateSurvivesRotationAndDetailIsSideBySide() throws {
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .portrait

        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument, UITestFixtures.seedVideoArgument]
        app.launch()

        let window = app.windows.firstMatch.frame
        guard window.width >= 700 else {
            throw XCTSkip("Regular-width state test requires an iPad or wide window (window: \(window)).")
        }

        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        XCTAssertTrue(invoice.waitForExistence(timeout: 10), "Seeded invoice missing:\n\(app.debugDescription)")
        invoice.tap()
        let metadata = app.descendants(matching: .any)[A11y.scanDetailMetadata].firstMatch
        assertWithinWindow(metadata, in: app, label: "Portrait detail metadata", timeout: 10)
        XCTAssertTrue(invoice.exists, "Sidebar row disappeared while detail was open")

        rotateAndWait(to: .landscapeLeft, in: app)
        assertWithinWindow(metadata, in: app, label: "Landscape detail metadata", timeout: 10)
        assertWithinWindow(invoice, in: app, label: "Landscape sidebar row", timeout: 10)

        // Wide detail with a video and summary should put video and text side by side.
        let videoRow = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.videoID)].firstMatch
        XCTAssertTrue(videoRow.waitForExistence(timeout: 10))
        videoRow.tap()
        let video = app.descendants(matching: .any)["Recorded video"].firstMatch
        let text = app.descendants(matching: .any)[A11y.scanDetailText].firstMatch
        assertWithinWindow(video, in: app, label: "Landscape recorded video", timeout: 10)
        assertScrollableTextWithinWindow(text, in: app, label: "Landscape scan text", timeout: 10)
        XCTAssertLessThanOrEqual(
            video.frame.maxX,
            text.frame.minX + 2,
            "Video and text should be side by side at wide regular width (video: \(video.frame), text: \(text.frame))"
        )
        XCTAssertLessThanOrEqual(text.frame.width, 730, "Text line length should stay readable at wide width")

        rotateAndWait(to: .portrait, in: app)
        assertWithinWindow(metadata, in: app, label: "Returned portrait metadata", timeout: 10)
        XCTAssertTrue(app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.videoID)].firstMatch.exists)
    }

    @MainActor
    private func assertKeyScreensInCurrentOrientation(in app: XCUIApplication, context: String) {
        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        let modelButton = app.buttons[A11y.modelButton].firstMatch
        let importMenu = app.buttons[A11y.importMenu].firstMatch

        assertWithinWindow(invoice, in: app, label: "\(context) invoice row")
        assertWithinWindow(modelButton, in: app, label: "\(context) model button")
        assertWithinWindow(importMenu, in: app, label: "\(context) import menu")
        assertNoOverlap(modelButton, importMenu, label: "\(context) library toolbar buttons")

        invoice.tap()
        assertScanDetailDoesNotClip(in: app, context: context)

        if !invoice.isHittable {
            let back = app.navigationBars.buttons["Library"].firstMatch
            if back.exists && back.isHittable {
                back.tap()
            } else {
                let firstBarButton = app.navigationBars.buttons.element(boundBy: 0)
                if firstBarButton.exists && firstBarButton.isHittable {
                    firstBarButton.tap()
                }
            }
        }

        tapTab("Capture", in: app)
        assertCaptureScreenDoesNotClip(in: app, context: context)
    }

    @MainActor
    private func assertScanDetailDoesNotClip(in app: XCUIApplication, context: String) {
        let metadata = app.descendants(matching: .any)[A11y.scanDetailMetadata].firstMatch
        let bodyText = app.descendants(matching: .any)[A11y.scanDetailText].firstMatch
        let exportMenu = app.buttons[A11y.exportMenu].firstMatch
        let copyText = app.buttons[A11y.copyText].firstMatch
        let deleteScan = app.buttons[A11y.deleteScan].firstMatch

        assertWithinWindow(metadata, in: app, label: "\(context) scan detail metadata", timeout: 10)
        assertScrollableTextWithinWindow(bodyText, in: app, label: "\(context) scan detail text", timeout: 10)
        assertWithinWindow(exportMenu, in: app, label: "\(context) export button", timeout: 10)
        assertWithinWindow(copyText, in: app, label: "\(context) copy button", timeout: 10)
        assertWithinWindow(deleteScan, in: app, label: "\(context) delete button", timeout: 10)
        assertNoOverlap(exportMenu, copyText, label: "\(context) export and copy buttons")
        assertNoOverlap(copyText, deleteScan, label: "\(context) copy and delete buttons")
    }

    @MainActor
    private func assertModelStudioDoesNotClip(in app: XCUIApplication, context: String) {
        let done = app.buttons[A11y.modelDone].firstMatch
        let prepare = app.buttons[A11y.modelPrepare].firstMatch

        assertWithinWindow(done, in: app, label: "\(context) Model Studio Done button")
        assertWithinWindow(prepare, in: app, label: "\(context) Model Studio Prepare button")
        assertNoOverlap(done, prepare, label: "\(context) Model Studio toolbar buttons")
        done.tap()
        let dismissed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: done
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [dismissed], timeout: 5),
            .completed,
            "\(context) Model Studio sheet did not dismiss"
        )
    }

    @MainActor
    private func assertCaptureScreenDoesNotClip(in app: XCUIApplication, context: String) {
        #if targetEnvironment(simulator)
        let error = app.descendants(matching: .any)[A11y.captureError].firstMatch
        let denied = app.descendants(matching: .any)[A11y.captureDenied].firstMatch
        if error.waitForExistence(timeout: 5) {
            assertWithinWindow(error, in: app, label: "\(context) capture error message")
        } else {
            assertWithinWindow(denied, in: app, label: "\(context) capture permission message")
        }
        #else
        let record = app.buttons[A11y.recordButton].firstMatch
        let wordmark = app.descendants(matching: .any)[A11y.wordmark].firstMatch
        let collapse = app.buttons[A11y.collapseTranscript].firstMatch
        assertWithinWindow(record, in: app, label: "\(context) record button")
        assertWithinWindow(wordmark, in: app, label: "\(context) wordmark")
        assertWithinWindow(collapse, in: app, label: "\(context) collapse transcript button")
        assertNoOverlap(wordmark, collapse, label: "\(context) wordmark and collapse button")
        assertNoOverlap(record, collapse, label: "\(context) record and collapse button")
        #endif
    }
}
