import XCTest

/// Table mode is a fixed layout capped at Large; the list is the Dynamic Type layout and its sweeps audit every type (#153).
private let tableAudit = XCUIAccessibilityAuditType.all.subtracting([.dynamicType, .textClipped])

@MainActor
private func openTableSettings(_ app: XCUIApplication) {
    app.buttons["Table"].tap()
    app.buttons["Settings"].tap()
}

// Separate classes so Xcode runs them in parallel on simulator clones.
@MainActor
final class StartScreenTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testStartScreenWithASavedGame() {
        let table = XCUIApplication.launched(debugTable: true, stop: "lobby", playerName: "Tester")
        // The host save exists once the table screen is up.
        XCTAssertTrue(table.buttons["Table"].waitForExistence(timeout: 30), "table screen not shown")
        table.terminate()
        let app = XCUIApplication.launched(playerName: "Tester", look: ("felt", "light"))
        XCTAssertTrue(app.buttons["resumeGame"].waitForExistence(timeout: 10), "saved game not offered")
        audit(app, screen: "start")
        app.attachScreenshot("start-saved-game")
    }

    func testStartScreenSweep() {
        let app = XCUIApplication.launched(playerName: "Tester")
        // So the sweep sees a clean start.
        app.discardSavedGames()
        XCTAssertFalse(app.buttons["resumeGame"].exists, "saved game still offered")
        app.sweepThemes(screen: "start", auditsSettings: true) { app.navigationBars.buttons["Settings"].tap() }
    }
}

@MainActor
final class TurnTableSweepTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testTurnTableSweep() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester")
        app.waitForTableStop("turn")
        app.sweepThemes(screen: "table-turn", auditTypes: tableAudit) { openTableSettings(app) }
    }
}

@MainActor
final class PayoutTableSweepTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testPayoutTableSweep() {
        let app = XCUIApplication.launched(debugTable: true, stop: "payout", digitalCards: true, fourColorDeck: true, playerName: "Tester")
        app.waitForTableStop("payout")
        app.sweepThemes(screen: "table-payout", auditTypes: tableAudit) { openTableSettings(app) }
    }
}

@MainActor
final class ListTurnSweepTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// At an accessibility text size, so Auto must pick the list.
    func testListTurnSweep() {
        let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester",
                                           contentSize: "UICTContentSizeCategoryAccessibilityL")
        app.waitForTableStop("turn")
        XCTAssertTrue(app.descendants(matching: .any)["seatRow"].exists, "Auto did not show the list")
        app.sweepThemes(screen: "list-turn") { openTableSettings(app) }
    }
}

@MainActor
final class ListPayoutSweepTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testListPayoutSweep() {
        let app = XCUIApplication.launched(debugTable: true, stop: "payout", digitalCards: true, fourColorDeck: true,
                                           playerName: "Tester", seatLayout: "list")
        app.waitForTableStop("payout")
        // No contrast: the audit scrolls this long list itself and measures rows on the move, which fails them
        // at random. The rows share the seats' plate and inks, which table-payout audits for contrast (#153).
        app.sweepThemes(screen: "list-payout", auditTypes: .all.subtracting(.contrast)) { openTableSettings(app) }
    }
}
