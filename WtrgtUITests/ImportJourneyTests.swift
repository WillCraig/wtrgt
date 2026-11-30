import XCTest
import WtrgtKit

final class ImportJourneyTests: XCTestCase {
    func testPhotosAndFilesImportersOpen() {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Library"].tap()

        let menu = app.descendants(matching: .any)[A11y.importMenu]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()

        let photos = app.buttons["Photos"]
        let files = app.buttons["Files"]
        XCTAssertTrue(photos.waitForExistence(timeout: 3))
        XCTAssertTrue(files.exists)

        photos.tap()
        dismissImporter(in: app)

        menu.tap()
        XCTAssertTrue(files.waitForExistence(timeout: 3))
        files.tap()
        dismissImporter(in: app)
    }

    private func dismissImporter(in app: XCUIApplication) {
        let cancel = app.buttons["Cancel"]
        if cancel.waitForExistence(timeout: 4) {
            cancel.tap()
        }
    }
}
