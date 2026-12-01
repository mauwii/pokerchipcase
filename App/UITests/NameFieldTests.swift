import XCTest

@MainActor
final class NameFieldTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testNameFieldStopsAt32Characters() {
        let app = XCUIApplication.launched(storedPlayerName: "")
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "name field not shown")
        field.tap()
        field.clearText()
        field.typeText("abcdefghijklmnopqrstuvwxyz123456")
        // One key at a time: a burst past the limit can outrun the field's cut (#154); the next test covers the burst.
        for key in "7890ABCD" { field.typeText(String(key)) }
        XCTAssertEqual(field.value as? String, "abcdefghijklmnopqrstuvwxyz123456")
    }

    /// A burst past the limit may stay visible in the field, but the name the table uses is cut (#154).
    func testBurstPastTheLimitStillNamesTheTableWith32Characters() {
        let app = XCUIApplication.launched(storedPlayerName: "")
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "name field not shown")
        field.tap()
        field.clearText()
        field.typeText("abcdefghijklmnopqrstuvwxyz1234567890ABCD")
        app.buttons["Create table"].tap()
        XCTAssertEqual(app.textFields["Table name"].value as? String, "abcdefghijklmnopqrstuvwxyz123456's table")
    }

    /// A key typed into a full name is rejected; it must not push the last character out.
    func testKeyInsideAFullNameKeepsTheName() {
        let app = XCUIApplication.launched(storedPlayerName: "abcdefghijklmnopqrstuvwxyz123456")
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // The leading edge puts the caret before the first character.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)).tap()
        field.typeText("X")
        XCTAssertEqual(field.value as? String, "abcdefghijklmnopqrstuvwxyz123456")
    }

    func testLongNameIsNotClipped() {
        let app = XCUIApplication.launched(playerName: "abcdefghijklmnopqrstuvwxyz123456", look: ("felt", "light"))
        XCTAssertTrue(app.textFields["playerName"].waitForExistence(timeout: 10))
        audit(app, screen: "start", types: .textClipped)
        app.attachScreenshot("start-long-name")
    }

    func testReturnEndsEditingWithoutANewline() {
        let app = XCUIApplication.launched(storedPlayerName: "")
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Anna\n")
        app.waitFor(app.keyboards, "count == %@", 0, "Return did not end editing")
        XCTAssertEqual(field.value as? String, "Anna")
    }

    func testPrefilledLongNameIsLimitedBeforeEditing() {
        assertPrefilledName(
            "abcdefghijklmnopqrstuvwxyz1234567890ABCD",
            becomes: "abcdefghijklmnopqrstuvwxyz123456", screenshot: "restored-ascii-name")
    }

    func testPrefilledUnicodeNameKeepsWholeCharacters() {
        assertPrefilledName(
            String(repeating: "👩🏽‍💻e\u{301}", count: 20),
            becomes: String(repeating: "👩🏽‍💻e\u{301}", count: 16), screenshot: "restored-unicode-name")
    }

    func testPrefilledValidNameIsPreserved() {
        let app = XCUIApplication.launched(look: ("felt", "light"), storedPlayerName: "  Anna  ")
        defer { app.terminate() }
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, "  Anna  ")
    }

    func testPrefilledEmptyNameStaysEmpty() {
        let app = XCUIApplication.launched(look: ("felt", "light"), storedPlayerName: "")
        defer { app.terminate() }
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let value = field.value as? String
        XCTAssertTrue(value == "" || value == field.placeholderValue)
    }

    private func assertPrefilledName(_ name: String, becomes expected: String, screenshot: String) {
        let app = XCUIApplication.launched(look: ("felt", "light"), storedPlayerName: name)
        let field = app.textFields["playerName"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // Swift equality also accepts canonically equivalent Unicode spellings returned by accessibility.
        let limited = NSPredicate { _, _ in field.value as? String == expected }
        let result = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: limited, object: nil)], timeout: 10)
        XCTAssertEqual(field.value as? String, expected)
        XCTAssertEqual(result, .completed, "prefilled name was not limited before editing")
        app.attachScreenshot(screenshot)
        app.terminate()

        // Relaunch without seeding a name to check the shortened value was persisted.
        let reopened = XCUIApplication.launched(look: ("felt", "light"))
        defer { reopened.terminate() }
        let restored = reopened.textFields["playerName"]
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        XCTAssertEqual(restored.value as? String, expected)
    }
}
