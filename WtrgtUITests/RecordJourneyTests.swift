import XCTest
import WtrgtKit

final class RecordJourneyTests: XCTestCase {
    func testStartAndStopRecording() {
        let app = XCUIApplication()
        app.launch()
        addUIInterruptionMonitor(withDescription: "Camera permission") { alert in
            let allow = alert.buttons["Allow"]
            if allow.exists {
                allow.tap()
                return true
            }
            return false
        }

        app.tabBars.buttons["Capture"].tap()
        app.buttons[A11y.recordButton].tap()
        app.tap()

        let stop = app.buttons["Stop recording"]
        if !stop.waitForExistence(timeout: 8) {
            let error = app.descendants(matching: .any)[A11y.captureError]
            XCTFail("Recording did not start. \(error.label)")
            return
        }
        stop.tap()
        XCTAssertTrue(app.buttons["Start recording"].waitForExistence(timeout: 8))
    }
}
