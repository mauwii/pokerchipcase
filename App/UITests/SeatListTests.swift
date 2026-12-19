import XCTest

private extension XCUIApplication {
    var seatRows: XCUIElementQuery { descendants(matching: .any).matching(identifier: "seatRow") }
}

/// The seat list that replaces the round table at large text sizes, or when picked in Settings (#129).
@MainActor
final class SeatListTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testListShowsButtonBlindsAndTurn() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester", seatLayout: "list")
        app.waitForTableStop("turn")
        XCTAssertEqual(app.seatRows.count, 10)
        for marker in ["Dealer", "Small blind", "Big blind", "To act"] {
            XCTAssertEqual(app.seatRows.matching(NSPredicate(format: "label CONTAINS %@", marker)).count, 1, marker)
        }
        // The host is on the button and the turn stop is the host's turn; the viewer's row comes first.
        let mine = app.seatRows.element(boundBy: 0).label
        XCTAssertTrue(mine.contains("Tester") && mine.contains("Dealer") && mine.contains("To act"), mine)
        app.attachScreenshot("list-turn")
    }

    func testAutoShowsTheListAboveLarge() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester",
                                           contentSize: "UICTContentSizeCategoryXXL")
        app.waitForTableStop("turn")
        XCTAssertGreaterThan(app.seatRows.count, 0, "Auto did not show the list at XXL")
    }

    func testAutoShowsTheTableAtLarge() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester")
        app.waitForTableStop("turn")
        // The turn stop shows the table screen; without rows, it shows the round table.
        XCTAssertEqual(app.seatRows.count, 0)
    }

    func testShowdownPicksWinnersInTheList() {
        let app = XCUIApplication.launched(debugTable: true, stop: "showdown", playerName: "Tester", seatLayout: "list")
        let payOut = app.buttons["Pay out"]
        XCTAssertTrue(payOut.waitForExistence(timeout: 120), "showdown not reached")
        let eligible = app.seatRows.matching(NSPredicate(format: "elementType == %d", XCUIElement.ElementType.button.rawValue))
        XCTAssertGreaterThan(eligible.count, 0, "no row can be picked")
        eligible.firstMatch.tap()
        app.waitFor(eligible.firstMatch, "isSelected == %@", true, "row not picked")
        app.attachScreenshot("list-showdown")
    }

    func testEveryControlIsReachableAtTheLargestText() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester",
                                           contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
        app.waitForTableStop("turn")
        app.waitFor(app.buttons["Fold"], "isHittable == %@", true, "Fold off screen")
        for prefix in ["Call", "Raise to"] {
            XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch.isHittable, prefix)
        }
        // The list scrolled to the bar on my turn; the rows and the header are above it.
        let last = app.seatRows.element(boundBy: 9)
        for _ in 0..<15 where !last.isHittable { app.scrollViews.firstMatch.swipeDown() }
        XCTAssertTrue(last.isHittable, "last seat row not reachable")
        let level = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Level")).firstMatch
        for _ in 0..<30 where !level.isHittable { app.scrollViews.firstMatch.swipeDown() }
        XCTAssertTrue(level.isHittable, "header not reachable")
        app.attachScreenshot("list-ax5")
    }

    func testTableModeKeepsTheBarOnScreenAtTheLargestText() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester",
                                           contentSize: "UICTContentSizeCategoryAccessibilityXXXL", seatLayout: "table")
        app.waitForTableStop("turn")
        XCTAssertTrue(app.buttons["Fold"].isHittable, "Fold off screen")
        app.attachScreenshot("table-ax5")
    }
}
