import XCTest

/// The debug game's cards: physical (none on screen), or digital in the two- or four-color deck.
enum TestDeck { case physical, twoColor, fourColor }

extension XCUIApplication {
    /// Launches the app in English with the given debug launch arguments.
    /// `look` pins the theme and appearance; sweeps never pass it, because a
    /// launch argument wins over the Settings sheet.
    /// `storedPlayerName` seeds the saved preference without overriding subsequent writes.
    /// `contentSize` is a `UIContentSizeCategory` raw value, e.g. `UICTContentSizeCategoryXXL`;
    /// `seatLayout` is `auto`, `table` or `list`.
    /// `debugStop` starts a debug table that rests at that stop: `turn`, `showdown` or `payout`.
    @discardableResult
    static func launched(
        debugStop: String? = nil,
        deck: TestDeck = .physical,
        playerName: String? = nil,
        look: (theme: String, appearance: String)? = nil,
        storedPlayerName: String? = nil,
        contentSize: String? = nil,
        seatLayout: String? = nil
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let debugStop { args += ["-debugTable", "-debugStop", debugStop] }
        if deck != .physical { args += ["-digitalCards", "YES"] }
        if deck == .fourColor { args += ["-fourColorDeck", "YES"] }
        if let playerName { args += ["-playerName", playerName] }
        if let look { args += ["-theme", look.theme, "-appearance", look.appearance] }
        if let contentSize { args += ["-UIPreferredContentSizeCategoryName", contentSize] }
        if let seatLayout { args += ["-seatLayout", seatLayout] }
        app.launchArguments = args
        if let storedPlayerName { app.launchEnvironment["POKERCHIPCASE_STORED_PLAYER_NAME"] = storedPlayerName }
        app.launch()
        return app
    }
}

extension XCUIApplication {
    /// Waits until the debug table rests at `stop`: `turn` is the host's own turn
    /// (enabled Fold button), `payout` is a digital game after its first paid-out
    /// showdown (Next hand button). Fails the test when `timeout` passes first.
    func waitForTableStop(_ stop: String, timeout: TimeInterval = 120) {
        let button = switch stop {
        case "turn": buttons["Fold"]
        case "payout": buttons["Next hand"]
        default: preconditionFailure("unknown table stop \(stop)")
        }
        let reached = NSPredicate(format: "exists == true AND isEnabled == true")
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: reached, object: button)], timeout: timeout)
        XCTAssertEqual(result, .completed, "table did not reach stop \(stop)")
    }
}

extension XCUIApplication {
    /// Waits for the start screen to load, then discards every save an earlier test on this simulator left
    /// (host game and seat ticket), so Create opens its sheet instead of asking to replace a game.
    func discardSavedGames() {
        waitFor(buttons["Create table"], "isEnabled == %@", true, "start screen did not finish loading")
        let discards = buttons.matching(NSPredicate(format: "label == %@", "Discard"))
        while discards.count > 0 {
            let count = discards.count
            discards.firstMatch.tap()
            waitFor(discards, "count < %@", count, "saved game not discarded")
        }
    }
}

extension XCUIElement {
    /// Deletes the current text value, if any. Taps the trailing edge first so
    /// the caret sits at the end, where delete keys remove text.
    func clearText() {
        guard let value = value as? String, !value.isEmpty, value != placeholderValue else { return }
        coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
    }
}
