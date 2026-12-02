import XCTest
import WtrgtKit

final class LibraryJourneyTests: XCTestCase {
    @MainActor
    func testSearchAndDeleteSeededScan() {
        let app = XCUIApplication()
        app.launchArguments = [UITestFixtures.seedArgument]
        app.launch()

        let invoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        let notes = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.notesID)].firstMatch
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
        XCTAssertEqual(XCTWaiter().wait(for: [notesGone], timeout: 5), .completed)

        XCTAssertTrue(invoice.waitForExistence(timeout: 5))
        invoice.tap()

        let deleteButton = app.buttons[A11y.deleteScan].firstMatch
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 5))
        deleteButton.tap()

        let confirmDelete = app.buttons["Delete scan"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 5))
        confirmDelete.tap()

        let remainingInvoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        let invoiceGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: remainingInvoice
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [invoiceGone], timeout: 10),
            .completed,
            "Seeded invoice row still present after delete:\n\(app.debugDescription)"
        )
    }
}
