import XCTest
import WtrgtKit

final class LibraryJourneyTests: XCTestCase {
    func testSearchAndDeleteSeededScan() {
        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument]
        app.launch()

        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)]
        let notes = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.notesID)]
        XCTAssertTrue(invoice.waitForExistence(timeout: 5))

        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(UITestFixtures.invoiceQuery)

        let notesGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: notes
        )
        XCTAssertEqual(XCTWaiter().wait(for: [notesGone], timeout: 3), .completed)

        invoice.tap()
        app.buttons[A11y.deleteScan].tap()
        app.buttons["Delete scan"].tap()

        let invoiceGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: invoice
        )
        XCTAssertEqual(XCTWaiter().wait(for: [invoiceGone], timeout: 3), .completed)
    }
}
