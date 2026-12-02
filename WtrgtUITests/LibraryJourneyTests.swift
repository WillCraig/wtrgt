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
        if !app.searchFields.firstMatch.waitForExistence(timeout: 3) {
            app.collectionViews.firstMatch.swipeDown()
        }
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(UITestFixtures.invoiceQuery)
        if (field.value as? String)?.localizedStandardContains(UITestFixtures.invoiceQuery) != true {
            field.tap()
            field.typeText(UITestFixtures.invoiceQuery)
        }

        let notesGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: notes
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [notesGone], timeout: 15),
            .completed,
            "Non-matching scan row still present after search:\n\(app.debugDescription)"
        )

        XCTAssertTrue(invoice.waitForExistence(timeout: 10))
        invoice.tap()

        let deleteButton = app.buttons[A11y.deleteScan].firstMatch
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10))
        deleteButton.tap()

        let confirmDelete = app.buttons["Delete scan"].firstMatch
        XCTAssertTrue(confirmDelete.waitForExistence(timeout: 10))
        confirmDelete.tap()

        let remainingInvoice = app.descendants(matching: .any)[A11y.scanRow(UITestFixtures.invoiceID)].firstMatch
        let invoiceGone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: remainingInvoice
        )
        XCTAssertEqual(
            XCTWaiter().wait(for: [invoiceGone], timeout: 15),
            .completed,
            "Seeded invoice row still present after delete:\n\(app.debugDescription)"
        )
    }
}
