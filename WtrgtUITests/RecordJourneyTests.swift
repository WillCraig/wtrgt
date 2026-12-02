import XCTest
import WtrgtKit

final class RecordJourneyTests: XCTestCase {
    @MainActor
    func testStartAndStopRecording() {
        let app = XCUIApplication()
        app.launch()

        let captureTab = app.tabBars.buttons["Capture"].firstMatch
        XCTAssertTrue(captureTab.waitForExistence(timeout: 5))
        captureTab.tap()

        #if targetEnvironment(simulator)
        let error = app.descendants(matching: .any)[A11y.captureError].firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 5))
        #else
        addUIInterruptionMonitor(withDescription: "Camera permission") { alert in
            let allow = alert.buttons["Allow"]
            if allow.exists {
                allow.tap()
                return true
            }
            return false
        }

        let record = app.buttons[A11y.recordButton].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5))
        record.tap()
        app.tap()

        let stop = app.buttons["Stop recording"].firstMatch
        if !stop.waitForExistence(timeout: 8) {
            let error = app.descendants(matching: .any)[A11y.captureError].firstMatch
            XCTFail("Recording did not start. \(error.label)")
            return
        }
        stop.tap()
        XCTAssertTrue(app.buttons["Start recording"].firstMatch.waitForExistence(timeout: 8))
        #endif
    }
}
