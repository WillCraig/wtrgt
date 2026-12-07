import Foundation
import UIKit
import XCTest

@MainActor
func tapTab(
    _ title: String,
    in app: XCUIApplication,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    let tabBarButton = app.tabBars.buttons[title].firstMatch
    if tabBarButton.waitForExistence(timeout: 2) {
        tabBarButton.tap()
        return
    }
    // On iOS 26 compact Tab(role: .search), the tab bar collapses to a single
    // button (value == "Collapsed") beside the search field; tap it to expand.
    let collapsedTabBarButton = app.tabBars.buttons.matching(
        NSPredicate(format: "value == %@", "Collapsed")
    ).firstMatch
    if collapsedTabBarButton.exists {
        collapsedTabBarButton.tap()
        if tabBarButton.waitForExistence(timeout: timeout) {
            tabBarButton.tap()
            return
        }
    }
    let fallbackButton = app.buttons[title].firstMatch
    XCTAssertTrue(
        fallbackButton.waitForExistence(timeout: timeout),
        "Tab '\(title)' not found:\n\(app.debugDescription)",
        file: file,
        line: line
    )
    fallbackButton.tap()
}

@MainActor
func waitForSearchField(in app: XCUIApplication) -> XCUIElement {
    let field = app.searchFields.firstMatch
    if !field.waitForExistence(timeout: 3) {
        if app.collectionViews.firstMatch.exists {
            app.collectionViews.firstMatch.swipeDown()
        }
    }
    return field
}

@MainActor
func rotateAndWait(
    to orientation: UIDeviceOrientation,
    in app: XCUIApplication,
    timeout: TimeInterval = 5
) {
    XCUIDevice.shared.orientation = orientation
    let expectLandscape = orientation == .landscapeLeft || orientation == .landscapeRight
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        let frame = app.windows.firstMatch.frame
        if expectLandscape ? (frame.width > frame.height) : (frame.height >= frame.width) {
            return
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
}

@MainActor
func assertWithinWindow(
    _ element: XCUIElement,
    in app: XCUIApplication,
    label: String,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertTrue(
        element.waitForExistence(timeout: timeout),
        "\(label) did not appear:\n\(app.debugDescription)",
        file: file,
        line: line
    )
    let windowFrame = app.windows.firstMatch.frame
    let frame = element.frame
    XCTAssertGreaterThan(
        frame.width,
        0,
        "\(label) has zero width (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    XCTAssertGreaterThan(
        frame.height,
        0,
        "\(label) has zero height (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    let tolerance: CGFloat = 2
    XCTAssertGreaterThanOrEqual(
        frame.minX,
        windowFrame.minX - tolerance,
        "\(label) clips past leading edge (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    XCTAssertLessThanOrEqual(
        frame.maxX,
        windowFrame.maxX + tolerance,
        "\(label) clips past trailing edge (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    XCTAssertGreaterThanOrEqual(
        frame.minY,
        windowFrame.minY - tolerance,
        "\(label) clips past top edge (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    XCTAssertLessThanOrEqual(
        frame.maxY,
        windowFrame.maxY + tolerance,
        "\(label) clips past bottom edge (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
}

@MainActor
func assertNoOverlap(
    _ first: XCUIElement,
    _ second: XCUIElement,
    label: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    let intersection = first.frame.intersection(second.frame)
    let overlaps = !intersection.isNull && intersection.width > 1 && intersection.height > 1
    XCTAssertFalse(
        overlaps,
        "\(label) overlap unexpectedly (first: \(first.frame), second: \(second.frame))",
        file: file,
        line: line
    )
}

@MainActor
func assertScrollableTextWithinWindow(
    _ element: XCUIElement,
    in app: XCUIApplication,
    label: String,
    timeout: TimeInterval = 5,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertTrue(
        element.waitForExistence(timeout: timeout),
        "\(label) did not appear:\n\(app.debugDescription)",
        file: file,
        line: line
    )
    let windowFrame = app.windows.firstMatch.frame
    let frame = element.frame
    XCTAssertGreaterThan(frame.width, 0, "\(label) has zero width (frame: \(frame), window: \(windowFrame))", file: file, line: line)
    XCTAssertGreaterThan(frame.height, 0, "\(label) has zero height (frame: \(frame), window: \(windowFrame))", file: file, line: line)
    let tolerance: CGFloat = 2
    XCTAssertGreaterThanOrEqual(
        frame.minX,
        windowFrame.minX - tolerance,
        "\(label) clips past leading edge (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    XCTAssertLessThanOrEqual(
        frame.maxX,
        windowFrame.maxX + tolerance,
        "\(label) clips past trailing edge (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    XCTAssertGreaterThanOrEqual(
        frame.minY,
        windowFrame.minY - tolerance,
        "\(label) starts above the window (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
    // Body text in a ScrollView may legitimately extend past the bottom.
    let visible = frame.intersection(windowFrame)
    XCTAssertGreaterThan(
        visible.height,
        8,
        "\(label) is not visibly on screen (frame: \(frame), window: \(windowFrame))",
        file: file,
        line: line
    )
}
