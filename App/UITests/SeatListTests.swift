import XCTest

private extension XCUIApplication {
    var seatRows: XCUIElementQuery { descendants(matching: .any).matching(identifier: "seatRow") }

    /// Opens Settings from the Table menu, runs `change`, and closes it again.
    func changeSettings(_ change: () -> Void) {
        buttons["Table"].tap()
        buttons["Settings"].tap()
        change()
        let done = navigationBars["Settings"].buttons["Done"]
        done.tap()
        waitFor(done, "exists == %@", false, "Settings did not close")
    }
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

    /// A winner picked in the list stays picked when Seats switches to Table and back, and when the theme changes.
    /// No Seats launch argument: it would outrank the setting. Ends on Auto and Felt for later tests on this clone.
    func testPickSurvivesLayoutAndThemeSwitches() {
        let app = XCUIApplication.launched(debugTable: true, stop: "showdown", playerName: "Tester")
        XCTAssertTrue(app.buttons["Pay out"].waitForExistence(timeout: 120), "showdown not reached")
        app.changeSettings { app.segmentedControls.buttons["List"].tap() }
        let eligible = app.seatRows.matching(NSPredicate(format: "elementType == %d", XCUIElement.ElementType.button.rawValue))
        eligible.firstMatch.tap()
        app.waitFor(eligible.firstMatch, "isSelected == %@", true, "row not picked")
        let picked = eligible.firstMatch.label
        app.changeSettings { app.segmentedControls.buttons["Table"].tap() }
        XCTAssertEqual(app.seatRows.count, 0, "Seats did not switch to Table")
        app.changeSettings {
            app.segmentedControls.buttons["List"].tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Theme, ")).firstMatch.tap()
            app.buttons["Neon"].tap()
        }
        let row = app.seatRows.matching(NSPredicate(format: "label == %@", picked)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "picked row gone: \(picked)")
        XCTAssertTrue(row.isSelected, "pick lost: \(picked)")
        app.changeSettings {
            app.segmentedControls.buttons["Auto"].tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Theme, ")).firstMatch.tap()
            app.buttons["Felt"].tap()
        }
    }

    /// Removing the big blind while their bet stands folds the row; the blinds keep their seats.
    func testRemovedBlindFoldsAndKeepsTheBlinds() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester", seatLayout: "list")
        app.waitForTableStop("turn")
        let bigBlind = app.seatRows.matching(NSPredicate(format: "label CONTAINS %@", "Big blind")).firstMatch
        let before = bigBlind.label
        app.buttons["Table"].tap()
        app.buttons["Remove player"].tap()
        let name = app.buttons.allElementsBoundByIndex.map(\.label).first { !$0.isEmpty && before.contains($0) }
        guard let name else { return XCTFail("big blind not in the Remove player menu: \(before)") }
        app.buttons[name].tap()
        app.buttons["Remove"].tap()
        let removed = app.seatRows.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        app.waitFor(removed, "label CONTAINS %@", "Folded", "removed big blind not folded")
        XCTAssertTrue(removed.label.contains("Big blind"), removed.label)
        XCTAssertEqual(app.seatRows.matching(NSPredicate(format: "label CONTAINS %@", "Small blind")).count, 1)
        app.attachScreenshot("list-removed-blind")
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
