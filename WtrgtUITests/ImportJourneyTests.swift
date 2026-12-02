import XCTest
import WtrgtKit

final class ImportJourneyTests: XCTestCase {
    @MainActor
    func testPhotosAndFilesImportersOpen() {
        let app = XCUIApplication()
        app.launch()
        app.tabBars.buttons["Library"].tap()

        let menu = app.buttons[A11y.importMenu].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()

        let photos = app.buttons["Photos"].firstMatch
        let files = app.buttons["Files"].firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 5))
        XCTAssertTrue(files.waitForExistence(timeout: 5))

        photos.tap()
        dismissImporter(in: app, returningTo: menu)

        menu.tap()
        XCTAssertTrue(files.waitForExistence(timeout: 5))
        files.tap()
        dismissImporter(in: app, returningTo: menu)
    }

    @MainActor
    private func dismissImporter(in app: XCUIApplication, returningTo menu: XCUIElement) {
        let dismissPredicate = NSPredicate(format: "label == 'Cancel' OR label == 'Close'")
        let dismiss = app.buttons.matching(dismissPredicate).firstMatch
        if dismiss.waitForExistence(timeout: 5) {
            dismiss.tap()
        }
        if !waitForHittable(menu, timeout: 5) {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
            start.press(forDuration: 0.05, thenDragTo: end)
            _ = waitForHittable(menu, timeout: 5)
        }
    }

    @MainActor
    private func waitForHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND isHittable == true"),
            object: element
        )
        return XCTWaiter().wait(for: [ready], timeout: timeout) == .completed
    }
}
