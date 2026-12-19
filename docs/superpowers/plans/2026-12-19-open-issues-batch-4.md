# Open Issues Batch 4 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close #176, #175, #129, #153 and #130, and fix or document #149, in three PRs. iOS simulators verify everything. The two real iPhones are used only for what a simulator cannot do: VoiceOver, and one game between two phones.

**Architecture:** Three PRs, merged in order. Each later PR branches from `main` after the earlier one merges, because they share files (`RoundTable.swift`, `TableView.swift`, `SettingsView.swift`):

- PR 1 (`fix(app)`, branch `fix/contrast-and-name-input`) holds Tasks 1–4: #176, #175, #149.
- PR 2 (`feat(app)`, branch `feat/seat-list`) holds Tasks 5–8: #129, #153.
- PR 3 (`feat(app)`, branch `feat/theme-previews`) holds Task 9: #130.

**Tech Stack:** Swift 6, SwiftUI, UIKit (`UITextView`), Swift Testing, XCUITest (`performAccessibilityAudit`), xcodegen, Xcode 27.

**Spec:** the GitHub issues listed below, and the decisions and mockups in this plan. On 2026-12-19 the owner chose to have the design decided in this plan, with no separate brainstorm or spec.

## Devices

- All UI tests run on the `SE3 test` simulator (iPhone SE 3rd generation), as in AGENTS.md.
- The `iPhone 18 Pro Max` simulator is used once, for a manual look at the largest screen (Task 8).
- Two real iPhones are used only in Task 8 Step 8 and Task 9 Step 6: VoiceOver (the simulator has none) and one game between two phones. No other step needs a real device.

## Issues in scope

- #176: "Contrast nearly passed" in Felt Light. The last local run (`.build/uitests/UITests.xcresult`, 2026-12-01) shows two different findings:
  - The turn sweep flags a bet on the felt ("20"). The bet is the dark `onTable` ink on the green felt.
  - The payout sweep flags no bet. It flags the rank "7" of a board card: the four-color green on the cream card face. The issue names `seatBet` for both sweeps; only the turn sweep's finding is a bet.
- #175: a burst of keys can leave more than 32 characters visible in the name field.
- #149: the last entry, `nextLevel` (contrast), fails in Neon, Rubin and Royal although the pixels pass.
- #129: the table screen breaks at large text sizes. Fix: offer a list view.
- #153: Dynamic Type and clipped text on the table screen. Decide per area.
- #130: theme picker with small previews instead of a menu.

## Out of scope

- #105 (iPad): needs iPad simulators. The owner chose iPhones only (2026-12-19). It also builds better on the new table layout from PR 2.
- #19: needs an Android client and device.
- A card back pattern picker with previews (#130 says "consider"). The card row above it in Settings already shows the chosen back live.
- #129's rule "a small screen with more than 6 seats defaults to the list". At the default text size, the SE with 10 seats passes every sweep today. Anyone who prefers the list can pick it.

## Decisions

### #176: bets and card inks

- No ink reaches 4.5:1 on the whole Felt Light felt. The bet ink `0x062522` gives 5.37:1 on the middle felt stop `0x3aa862`, but only 3.74:1 on the outer stop `0x2b8a4e`. Black gives 4.85:1 there.
- So a bet on the felt gets the plate the pot already has: seat fill, `seatText` ink, `seatBorder` line. It gets the plate in every theme, like the pot.
- Card inks below 5:1 on their face go to 5.5:1. The hue stays. Cards are shuffled, so a red card fails as often as the green one:

  | Ink | Old | New | New ratio |
  |---|---|---|---|
  | `fourColorGreen` (all cream and white faces) | `0x1b7a40` (4.69 on cream) | `0x186e3a` | 5.50 cream, 6.31 white |
  | `cream.red` (Felt, Rubin, Royal) | `0xc0392b` (4.75) | `0xad3327` | 5.59 |
  | Neon light card red | `0xd63b3b` (4.62 on white) | `0xbe3535` | 5.60 |

  The Neon dark card inks stay as they are. Their lowest ratio is red at 5.17:1.

### #175: name field

- `NameField` is a `UIViewRepresentable` that wraps a `UITextView`. It wraps text like today's vertical field (#146).
- The field cuts in `textViewDidChange`, where UIKit redraws at once. The SwiftUI field skipped that redraw. The rule is today's `onChange` rule:
  - A full name rejects the key and keeps the caret where it was.
  - Any other input past the limit is cut to 32 characters.
- During IME composition (`markedTextRange != nil`) the field does not cut. It cuts when the composition ends.
- Return ends editing and inserts no newline. A pasted newline is dropped.
- The field grows with its text and has no line limit. A name has at most 32 characters, so it never needs more than a few lines.
- XCUITest sees the field as a `textView`, no longer a `textField`.

### #149: `nextLevel`

The fix is a probe with a time limit (Task 4). Run at most three probes, in order, and keep the first one that passes. If none passes, the entry stays, the evidence goes into a comment on #149, and the issue stays open.

### #129: seat list

- A new setting, "Seats", has three segments: Auto, Table and List. It is stored as `@AppStorage("seatLayout")` and defaults to Auto.
  - Auto shows the list when the text size is above Large, the round table's cap.
  - Table and List always show that layout.
- Each row is a seat, in `tableOrder(viewer:)`: the viewer first, then clockwise. This is the order of play and the round table's order, so rows do not move between hands.
- Markers are text tags:

  | Tag | Spoken | When |
  |---|---|---|
  | `D` | Dealer | always, like the dealer disk |
  | `SB` | Small blind | while betting or at showdown |
  | `BB` | Big blind | while betting or at showdown |
  | `To act` | To act | on the acting seat |

- A row shows:
  - the markers;
  - the name, which wraps and is heavy for the viewer;
  - the stack, or the hand's result at hand end, with the same rule as the seat label;
  - the bet while betting.
  - A second line shows "All-in", "Folded" or the revealed cards (`CardsText`).
- No row is drawn translucent: a translucent row fails the contrast audit. A folded row says "Folded" instead.
- Showdown picking works on the rows as it does on the seats:
  - Eligible rows are buttons with the `.selectable` border.
  - A picked row shows "✓" and has the `.isSelected` trait.
  - Other rows are not buttons.
- The list screen scrolls as one piece: header, dealer hint, board and pot, rows, own cards and stack. The bottom bar (action, showdown or next hand) stays pinned with `safeAreaInset(edge: .bottom)` on `theme.background`.
- Copy: the showdown hint becomes "Tap the winners' seats", so it fits both layouts.

```text
List, default text size              List, accessibility text size
┌──────────────────────────────┐     ┌──────────────────────────────┐
│ Tester's table           (…) │     │ Tester's table           (…) │
│ Level 1 · 10/20              │     │ Level 1 ·                    │
│ 09:39                        │     │ 10/20                        │
│ Next: 15/30                  │     │ ┌──────────────────────────┐ │
│ ┌──────────────────────────┐ │     │ │ D  To act                │ │
│ │ 5♥ 7♣ 3♠                 │ │     │ │ Tester                   │ │
│ │ Pot 170                  │ │     │ │ 1,000                    │ │
│ └──────────────────────────┘ │     │ └──────────────────────────┘ │
│ ┌──────────────────────────┐ │     │ ┌──────────────────────────┐ │
│ │ D To act Tester    1,000 │ │     │ │ SB                       │ │
│ ├──────────────────────────┤ │     │ │ King Kev                 │ │
│ │ SB King Kev    990  ●10  │ │     │ │ 990  ●10                 │ │
│ │ BB Cowboy      980  ●20  │ │     │ └──────────────────────────┘ │
│ │ Big Slick      980  ●20  │ │     │            ⋮ (scrolls)       │
│ │ Min-Raiser     980       │ │     ├──────────────────────────────┤
│ │   Folded                 │ │     │ [         Fold             ] │
│ │ …                        │ │     │ [        Call 20           ] │
│ └──────────────────────────┘ │     │ [      Raise to 40         ] │
│ [4♥][9♥]  Your stack 1,000   │     └──────────────────────────────┘
├──────────────────────────────┤
│ ─────●───────────────────    │
│ [½ Pot 115][Pot 210][All-in] │
│ [ Fold ][ Call 20 ][Raise 40]│
└──────────────────────────────┘
```

### #153: per area

- **Table mode is a fixed layout.** The whole table screen is capped at Large, not only the round table. Header and bar then stay on screen at every text size in Table mode. Today the bar is cut off from XXXL on (#129). This is a known limit, and the Settings footer states it.
- **List mode follows every text size.** Its sweeps run with every audit type.
- Table-mode sweeps keep skipping Dynamic Type and Text clipped. This decision caps everything on that screen, so one ignore entry per element would ignore the whole screen. This deviates from #153's "ignore entries only for what stays capped": in Table mode, everything stays capped.
- When a bar's row does not fit, its buttons stack vertically (`ViewThatFits`). This applies to the quick picks, the action buttons and, at accessibility sizes, the showdown pot picker (a menu instead of segments).

### #130: theme previews

- The Theme menu becomes a grid of four tiles. Each tile draws a small table from that theme's own palette:
  - `RoomBackground`;
  - `TableSurface`, which shows the rail, cushion, felt and line;
  - one card face (A♠) in the middle.
  - The theme's name sits under the tile.
- Tiles follow the sheet's color scheme. They change when Brightness changes.
- The grid is adaptive. Its minimum tile width is `@ScaledMetric(relativeTo: .caption) 64`, so four tiles fit in a row on an SE at the default size, and fewer at larger text sizes.
- The selected tile has a 3 pt `formTint` ring, a checkmark symbol and the `.isSelected` trait.
- Each tile is a button labeled with the theme name, identifier `themeTile`. The drawing is `accessibilityHidden`.

```text
┌ Theme ────────────────────────────────┐
│ ┌──────┐ ┌──────┐ ┌──────┐ ┌──────┐   │
│ │ (◯A) │ │ (◯A) │ │ (◯A) │ │ (◯A) │   │
│ └──✓───┘ └──────┘ └──────┘ └──────┘   │
│   Felt     Neon    Rubin    Royal     │
│ [ Light | Dark | System ]             │
└───────────────────────────────────────┘
```

## Global Constraints

- Swift 6 language mode. Do not silence any concurrency warning.
- Write code, comments, docs and commits in English. Use Conventional Commits. Every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- There is no wire format change: `GameState.blindIDs` is computed, not encoded. `Protocol.md` stays as it is.
- Before each PR, run `pre-commit run --all-files`, `swift test`, the docs build, the app build and the UI test command from AGENTS.md. All must be green. Every PR touches `App/`.
- `App/project.yml` needs no change: new files under `App/Sources` and `App/UITests` are picked up by `xcodegen generate`.
- Carry `ponytail:` comments along in code you move. The `wonWithHand` note and the bet animation note are both in `RoundTable.swift`.
- Use this exact new copy:
  - "Seats", "Auto", "Table", "List"
  - the footer "List follows your text size. Table stays at the Large text size; Auto picks List above it."
  - "D", "SB", "BB", "To act", "Folded", "Tap the winners' seats"
  - the section header "Theme"
  - spoken labels "Dealer", "Small blind", "Big blind"
- Each PR body says "Closes #N" for each issue it fixes, links this plan, and includes the named screenshots.

## Review Focus

1. **IME composition near the limit.** Typing Japanese kana into a 30-character name must not break the composition or cut it in the middle. The field cuts only once the composition ends. Task 3, Step 6 checks this by hand.
2. **Showdown picking in list mode.** It must pick and pay out like the round table: tapping an eligible row selects it, and an ineligible row cannot be selected. Task 6 has a test for it.
3. **A player removed in the middle of a hand.** The player is folded with no chips. The row must say "Folded", and the blinds must stay on the seats that posted them. `blindIDs` is computed from the same rule as `startHand`. Eliminations take effect only at hand end, so the blinds hold within a hand. Task 5 tests a seat eliminated before the hand. Task 8, Step 6 checks a removal during a hand by hand.
4. **Switching Seats or the theme while a hand runs.** The picked winners must survive the switch: they live in `TableView`, not in `RoundTable` or `SeatList`. Task 8, Step 6 checks this by hand.
5. **Long names in the list at the largest text size.** A 20-character name ("Maximilian-Alexander") must wrap and not be cut. The list sweeps' Text clipped audit covers this (Task 8).

---

## PR 1: `fix/contrast-and-name-input`

### Task 1: Bets on the felt sit on a plate (#176, turn sweep)

**Files:**

- Modify: `App/Sources/RoundTable.swift`: the bet on the felt (lines 63–70), `winnerLines` (lines 189–205), `pot` (lines 208–228).

**Interfaces:**

- Produces: `private extension View { func seatPlate(_ theme: Theme) -> some View }` in `RoundTable.swift`. It applies the `seatText` ink, padding (4 horizontal, 2 vertical), the seat fill at corner radius 8, and a 1 pt `seatBorder` line.

- [ ] **Step 1: Run the turn sweep and check it fails**

Run: `xcodebuild test -project App/PokerChipCase.xcodeproj -scheme PokerChipCase -destination 'platform=iOS Simulator,name=SE3 test' -derivedDataPath .build/uitests -only-testing:PokerChipCaseUITests/TurnTableSweepTests -quiet`
Expected: FAIL with "Contrast nearly passed". The element screenshot shows a bet ("20").

- [ ] **Step 2: Implement.**
  - Add `seatPlate(_:)`.
  - Use it in `pot` and `winnerLines` in place of their four plate lines.
  - The bet on the felt becomes `bet(seat.roundBet).seatPlate(theme)`, followed by the same `.position` and `.transition`. Drop its `onTable` ink and `onTableShadow`. The side pot line still uses both.
  - Keep the `ponytail:` comment above it.

- [ ] **Step 3: Run the turn sweep again**

Expected: PASS. Export the attachments (AGENTS.md). In `table-turn-felt-light` and `table-turn-neon-dark`, 9 bets sit on plates and no plate covers a seat label.

- [ ] **Step 4: Commit**

```bash
git add App/Sources/RoundTable.swift
git commit -m "fix(app): bets on the felt sit on the seat plate (#176)"
```

### Task 2: Card inks reach 5.5:1 on their face (#176, payout sweep)

**Files:**

- Modify: `App/Sources/ThemePalettes.swift:25-27, 105`

- [ ] **Step 1: Change the three inks** to the values in the Decisions table: `fourColorGreen`, the red in `cream`, and the red in `neonLight`'s `card`. Add one comment above `fourColorGreen` and `cream`: "Card inks reach 5.5:1 on their face: at 4.7:1 the audit flags a small rank as nearly passed (#176)."

- [ ] **Step 2: Run the payout sweep three times**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/PayoutTableSweepTests -test-iterations 3`
Expected: PASS in all 3 iterations. The four-color deck is on in this sweep, so the board shows green and blue cards. In `table-payout-felt-light`, hearts and clubs are still clearly red and green.

- [ ] **Step 3: Commit**

```bash
git add App/Sources/ThemePalettes.swift
git commit -m "fix(app): card inks reach 5.5:1 on their face (#176)"
```

### Task 3: The name field rejects input past 32 characters itself (#175)

**Files:**

- Create: `App/Sources/NameField.swift`
- Modify: `App/Sources/StartView.swift:21, 41-56` (the field, its comment, `nameFocused`)
- Modify: `App/Sources/PokerChipCaseApp.swift:20` (the DEBUG self-check call)
- Test: `App/UITests/NameFieldTests.swift`

**Interfaces:**

- Produces:
  - `struct NameField: UIViewRepresentable`, built as `NameField(text: Binding<String>, placeholder: String, limit: Int)`. Its `UITextView` has the accessibility identifier `playerName` and the accessibility label `placeholder`.
  - `static func edited(old: String, new: String, limit: Int) -> String` on `NameField`. It drops newlines and cuts to `limit` characters (`Character`s, like `StartView.editedName`). It returns `old` when `old` and the cut result both have `limit` characters and the cut changed `new`.
  - `static func checkEdits()` on `NameField`, DEBUG only.

- [ ] **Step 1: Change the tests.** In `NameFieldTests`, every `app.textFields["playerName"]` becomes `app.textViews["playerName"]`. `testNameFieldStopsAt32Characters` types all 40 characters in one `typeText` call (delete the per-key loop and its comment), then:

```swift
app.waitFor(field, "value == %@", "abcdefghijklmnopqrstuvwxyz123456", "name field shows more than 32 characters")
app.buttons["Create table"].tap()
XCTAssertEqual(app.textFields["Table name"].value as? String, "abcdefghijklmnopqrstuvwxyz123456's table")
```

Delete `testBurstPastTheLimitStillNamesTheTableWith32Characters`: the test above covers it.

- [ ] **Step 2: Run them and check they fail**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/NameFieldTests`
Expected: FAIL. No `textViews["playerName"]` exists yet.

- [ ] **Step 3: Implement `NameField`.**
  - The `UITextView` settings:
    - `isScrollEnabled = false`;
    - font `.preferredFont(forTextStyle: .body)` with `adjustsFontForContentSizeCategory = true`;
    - clear background, zero `textContainerInset` and `lineFragmentPadding`;
    - `returnKeyType = .done`;
    - `tintColor = UIColor(theme.formTint)`, set in `updateUIView`.
  - `updateUIView` sets `text` only when it differs, so the caret stays where it is.
  - `sizeThatFits(_:uiView:context:)` returns the proposed width and the height of `uiView.sizeThatFits` at that width.
  - Coordinator, as a `UITextViewDelegate`:
    - `shouldChangeTextIn` resigns first responder and returns `false` when the replacement is exactly a newline.
    - `textViewDidChangeSelection` remembers the selection while no text is marked.
    - `textViewDidChange` returns early while text is marked. Otherwise it applies `edited(old:new:limit:)`. When the result is `old`, it restores the remembered selection; when the result differs from the view's text, it puts the caret at the end. Then it writes the binding and remembers the text as `old`.
  - The placeholder is a SwiftUI overlay: `Text(placeholder)` in `Color(uiColor: .placeholderText)`, shown while the text is empty, with `accessibilityHidden(true)` and `allowsHitTesting(false)`.
  - `checkEdits()` asserts these cases:

```swift
let full = "abcdefghijklmnopqrstuvwxyz123456"
assert(edited(old: "", new: full + "7890ABCD", limit: 32) == full)
assert(edited(old: full, new: "X" + full, limit: 32) == full)
assert(edited(old: "Anna", new: "Anna\n", limit: 32) == "Anna")
assert(edited(old: String(full.prefix(31)), new: String(full.prefix(31)) + "👩🏽‍💻e\u{301}", limit: 32) == String(full.prefix(31)) + "👩🏽‍💻")
assert(edited(old: "Bo", new: "Bob", limit: 32) == "Bob")
```

- [ ] **Step 4: Use it in `StartView`.**
  - `Section { NameField(text: $playerName, placeholder: "Name", limit: TableHost.maxNameLength) }`. Keep the `themedRow()` and the header.
  - Delete the `TextField`, its `onChange`, `nameFocused`, and the comment block above the field. Replace the comment with one line: "UIKit cuts a burst in the view itself; SwiftUI skipped the redraw (#175)."
  - Keep `name`, `editedName` and the `onAppear` cut: they guard values stored by older builds.
  - Call `NameField.checkEdits()` in the DEBUG block of `PokerChipCaseApp.init`.

- [ ] **Step 5: Run the name field tests three times**

Run: the Step 2 command with `-test-iterations 3`
Expected: all pass, 3 iterations. `start-long-name` shows the full name on two lines.

- [ ] **Step 6: Check by hand in the simulator**
  - With a hardware keyboard (I/O › Keyboard › Connect Hardware Keyboard), hold a key past 32 characters. The field stops at 32.
  - Put the caret in the middle of a 32-character name and type a key. Nothing changes and the caret stays.
  - Add the Japanese Kana keyboard. Type kana into a 30-character name. The composition works and the name ends at 32 characters (Review Focus 1).

- [ ] **Step 7: Commit**

```bash
git add App/Sources/NameField.swift App/Sources/StartView.swift App/Sources/PokerChipCaseApp.swift App/UITests/NameFieldTests.swift
git commit -m "fix(app): the name field rejects input past 32 characters itself (#175)"
```

### Task 4: Probe the `nextLevel` contrast finding (#149)

**Files:**

- Modify: `App/Sources/TableView.swift:101-120` (`header`)
- Modify: `App/UITests/KnownAuditIssues.swift:27-31` (the `nextLevel` entry)

- [ ] **Step 1: Delete the `nextLevel` entry and its three comment lines. Run the turn sweep and check it fails**

Run: the Task 1 command
Expected: FAIL with a contrast finding on "Next: 15/30" in Neon, Rubin or Royal.

- [ ] **Step 2: Probe A.** Add `.accessibilityElement(children: .combine)` and `.accessibilityIdentifier("tableHeader")` to the header's `VStack`. The audit then judges one element whose largest text is the headline. VoiceOver reads the header as one element. Run the turn and payout sweeps. If both pass, go to Step 5.

- [ ] **Step 3: Probe B.** Undo A. "Next: …" uses `.font(.footnote)` instead of `.caption`. Run both sweeps. If both pass, go to Step 5.

- [ ] **Step 4: Probe C.** Undo B. "Next: …" gets the seat plate from Task 1: move `seatPlate` to an internal extension in `Theme.swift`. Run both sweeps. If both pass, go to Step 5.

  If none passed: restore the entry and the code. Post a comment on #149 that names each probe and its finding's `compactDescription`, and leave #149 open. The PR body says "Refs #149". Commit nothing for this task.

- [ ] **Step 5: Commit the probe that passed**

```bash
git add App/Sources/TableView.swift App/UITests/KnownAuditIssues.swift
git commit -m "fix(app): next level text passes the contrast audit (#149)"
```

Then open PR 1 with "Closes #176" and "Closes #175", plus "Closes #149" or "Refs #149". Attach the `table-turn-felt-light`, `table-payout-felt-light` and `start-long-name` screenshots.

## PR 2: `feat/seat-list` (branch from `main` after PR 1 merges)

### Task 5: The game state names the blinds (#129)

**Files:**

- Modify: `Sources/PokerCore/Hand.swift:30-59`
- Test: `Tests/PokerCoreTests/HandStartTests.swift`

**Interfaces:**

- Produces:
  - `func blindIndices() -> (small: Int, big: Int)?` on `GameState`, internal. It returns nil without a button. It uses the same rule `startHand` uses today, and `startHand` calls it.
  - `public var blindIDs: (small: PlayerID, big: PlayerID)?` on `GameState`. It is non-nil only while `phase` is `.betting` or `.showdown`. Its doc comment says so.

- [ ] **Step 1: Write the failing tests** in `HandStartTests`:

```swift
@Test func blindsNameTheSmallAndBigBlind() throws {
    let g = try Game.started()
    #expect(g.state.blindIDs?.small == "B" && g.state.blindIDs?.big == "C")
}

@Test func headsUpBlindsStartAtTheButton() throws {
    let g = try Game.started(["A": 1000, "B": 1000])
    #expect(g.state.blindIDs?.small == "A" && g.state.blindIDs?.big == "B")
}

@Test func blindsSkipAnEliminatedSeat() throws {
    var g = try Game.started(["A": 1000, "B": 1000, "C": 1000, "D": 1000])
    g.state.seats[1].eliminatedRank = 4
    #expect(g.state.blindIDs?.small == "C" && g.state.blindIDs?.big == "D")
}

@Test func noBlindsOutsideAHand() throws {
    #expect(Game(hostID: "A", hostName: "A", config: .relaxed).state.blindIDs == nil)
    var g = try Game.started()
    try g.act(.fold)
    try g.act(.fold)
    #expect(g.state.phase == .handComplete && g.state.blindIDs == nil)
}
```

- [ ] **Step 2: Run them and check they fail**

Run: `swift test --filter HandStartTests`
Expected: FAIL to compile, because `blindIDs` is not defined.

- [ ] **Step 3: Implement** `blindIndices()` and `blindIDs`. In `startHand`, the two `let sb`/`let bb` lines become `let (sb, bb) = blindIndices()!`.

- [ ] **Step 4: Run the package tests**

Run: `swift test`
Expected: all pass, including `threeHandedBlindsAndFirstToAct` and `headsUpButtonPostsSmallBlind`.

- [ ] **Step 5: Commit**

```bash
git add Sources/PokerCore/Hand.swift Tests/PokerCoreTests/HandStartTests.swift
git commit -m "feat(core): name the blinds of the running hand"
```

### Task 6: The seat list and the Seats setting (#129)

**Files:**

- Create: `App/Sources/SeatList.swift`
- Modify: `App/Sources/Theme.swift`: add `SeatLayout` after `Appearance`.
- Modify: `App/Sources/SettingsView.swift`: add the Seats section after the theme section.
- Modify: `App/Sources/TableView.swift`: switch between the layouts.
- Modify: `App/Sources/RoundTable.swift`: move `revealed`, `wonWithHand` and `handWinners` to `GameState`.
- Modify: `App/Sources/ShowdownView.swift:31`: the copy "Tap the winners' seats".
- Modify: `App/UITests/AppLaunch.swift`: add `contentSize` and `seatLayout` arguments.
- Test: `App/UITests/SeatListTests.swift`

**Interfaces:**

- Consumes: `GameState.blindIDs` (Task 5).
- Produces:
  - `enum SeatLayout: String, CaseIterable { case auto, table, list }`, with `var label: String` ("Auto", "Table", "List") and `func showsList(at size: DynamicTypeSize) -> Bool`. The latter is true for `.list`, and for `.auto` when `size > .large`.
  - `extension GameState` in `RoundTable.swift`, internal:
    - `func showsCards(of seat: Seat) -> Bool` (was `revealed`);
    - `func wonWithHand(_ seat: Seat) -> Bool`, with its `ponytail:` comment;
    - `var handWinners: [(Seat, HandValue)]`.
  - `struct SeatList: View`, built as `SeatList(state:viewer:seatState:onTapSeat:)` with the same parameter types and defaults as `RoundTable`. Each row is one accessibility element (`children: .combine`) with the identifier `seatRow`.
  - `struct BoardAndPot: View`, built as `BoardAndPot(state:)`, on the seat plate. It shows:
    - the board as `CardsText` in `.title2`, in digital games;
    - "Pot N" in `.headline`, with identifier `pot`, and the side pots line;
    - after the payout, the winning hands and the winners.
    - With none of these, it shows nothing.
  - In `TableView`: `@AppStorage("seatLayout") private var seatLayout = SeatLayout.auto` and `@Environment(\.dynamicTypeSize) private var typeSize`. The body becomes either `listBody` or today's layout as `tableBody`. Both share `header`, the dealer hint, `myBlock` (today's hole cards and stack `HStack`) and `bottom`. In list mode, `bottom` sits in `.safeAreaInset(edge: .bottom)` on `theme.background`.
  - `XCUIApplication.launched(…, contentSize: String? = nil, seatLayout: String? = nil)`: both parameters go after `storedPlayerName`. They add `-UIPreferredContentSizeCategoryName <contentSize>` and `-seatLayout <seatLayout>`.

- [ ] **Step 1: Write the failing tests** in a new `SeatListTests` class:

```swift
private extension XCUIApplication {
    var seatRows: XCUIElementQuery { descendants(matching: .any).matching(identifier: "seatRow") }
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
```

- [ ] **Step 2: Run them and check they fail**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/SeatListTests`
Expected: FAIL to compile, because `seatLayout:` is not an argument of `launched`. `testAutoShowsTheTableAtLarge` passes once it compiles; it guards Step 3.

- [ ] **Step 3: Implement** the Interfaces block and the Decisions for #129:
  - A row is a plate: the seat fill and `seatText`, padding 8, full width, corner radius 8. The border is the accent at 2 pt while the seat acts; otherwise it uses `RoundTable`'s border colors.
  - At accessibility sizes, the numbers move under the name (`VStackLayout`). Otherwise they sit trailing on the same line (`HStackLayout`).
  - The tags use `.caption2.weight(.heavy)`, never a fixed point size. Each has the spoken label from the Decisions table.
  - Settings: a `Section` with header "Seats" (in `theme.muted`), a segmented `Picker("Seats", …)`, and the footer copy from Global Constraints (in `theme.muted`), plus `.themedRow()`.

- [ ] **Step 4: Run the list tests and the existing table tests**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/SeatListTests -only-testing:PokerChipCaseUITests/TableTests -only-testing:PokerChipCaseUITests/TurnTableSweepTests`
Expected: all pass. In `list-turn`, D, SB and BB sit on three neighboring rows.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/SeatList.swift App/Sources/Theme.swift App/Sources/SettingsView.swift App/Sources/TableView.swift \
  App/Sources/RoundTable.swift App/Sources/ShowdownView.swift App/UITests/AppLaunch.swift App/UITests/SeatListTests.swift
git commit -m "feat(app): seat list for large text, with a Seats setting (#129)"
```

### Task 7: Every control stays reachable at every text size (#129, #153)

**Files:**

- Modify: `App/Sources/TableView.swift`: cap the table body.
- Modify: `App/Sources/RoundTable.swift:81-82` (remove its cap) and lines 32–34 (the `reserve` comment)
- Modify: `App/Sources/ActionBar.swift`
- Modify: `App/Sources/ShowdownView.swift`
- Test: `App/UITests/SeatListTests.swift`

**Interfaces:**

- Consumes: `tableBody`, `listBody` and `SeatLayout` (Task 6).

- [ ] **Step 1: Write the failing tests** in `SeatListTests`:

```swift
func testEveryControlIsReachableAtTheLargestText() {
    let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester",
                                       contentSize: "UICTContentSizeCategoryAccessibilityXXXL")
    app.waitForTableStop("turn")
    XCTAssertTrue(app.buttons["Fold"].isHittable, "Fold off screen")
    for prefix in ["Call", "Raise to"] {
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch.isHittable, prefix)
    }
    let last = app.descendants(matching: .any).matching(identifier: "seatRow").element(boundBy: 9)
    for _ in 0..<15 where !last.isHittable { app.scrollViews.firstMatch.swipeUp() }
    XCTAssertTrue(last.isHittable, "last seat row not reachable")
    app.attachScreenshot("list-ax5")
}

func testTableModeKeepsTheBarOnScreenAtTheLargestText() {
    let app = XCUIApplication.launched(debugTable: true, stop: "turn", playerName: "Tester",
                                       contentSize: "UICTContentSizeCategoryAccessibilityXXXL", seatLayout: "table")
    app.waitForTableStop("turn")
    XCTAssertTrue(app.buttons["Fold"].isHittable, "Fold off screen")
    app.attachScreenshot("table-ax5")
}
```

- [ ] **Step 2: Run them and check they fail**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/SeatListTests`
Expected: FAIL. Either a "Call"/"Raise to" button or the bar is clipped in the list, and "Fold off screen" appears in table mode.

- [ ] **Step 3: Implement.**
  - `tableBody` gets `.dynamicTypeSize(...DynamicTypeSize.large)`. Remove that cap from `RoundTable`.
  - The `reserve` comment now says that it follows the capped text size of the whole table screen.
  - In `ActionBar`, the quick picks and the action buttons each become `ViewThatFits(in: .horizontal) { HStack { … } VStack { … } }`. Share their content through two `@ViewBuilder` properties.
  - In `ShowdownView`, the pot picker uses `.menu` at accessibility sizes (`typeSize.isAccessibilitySize`) and `.segmented` otherwise.

- [ ] **Step 4: Run all UI tests**

Run: the UI test command from AGENTS.md.
Expected: green. Check two screenshots:

- `list-ax5`: the buttons are stacked and the header scrolls.
- `table-ax5`: the table looks as it does at the default size.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/TableView.swift App/Sources/RoundTable.swift App/Sources/ActionBar.swift App/Sources/ShowdownView.swift App/UITests/SeatListTests.swift
git commit -m "fix(app): controls stay reachable at every text size (#129, #153)"
```

### Task 8: List sweeps audit every type (#153) and the device check

**Files:**

- Modify: `App/UITests/SweepTests.swift`: the `tableAudit` comment, and two new classes.
- Modify: `App/UITests/KnownAuditIssues.swift`, only if Step 3 allows it.

**Interfaces:**

- Consumes: `launched(…contentSize:seatLayout:)` (Task 6), `sweepThemes(screen:auditTypes:auditsSettings:openSettings:)`, and `openTableSettings` (private in `SweepTests.swift`, so the new classes go in that file).

- [ ] **Step 1: Write the sweeps.**
  - `ListTurnSweepTests.testListTurnSweep` launches with `debugTable`, stop `turn`, player "Tester" and `contentSize: "UICTContentSizeCategoryAccessibilityL"`. Auto must pick the list there. It waits for the turn stop and asserts that `seatRow` exists. Then it calls `sweepThemes(screen: "list-turn") { openTableSettings(app) }` with the default `.all` audit.
  - `ListPayoutSweepTests.testListPayoutSweep` launches with stop `payout`, `digitalCards: true`, `fourColorDeck: true` and `seatLayout: "list"`, then sweeps `screen: "list-payout"`.
  - The `tableAudit` comment becomes: "Table mode is a fixed layout capped at Large; the list is the Dynamic Type layout and its sweeps audit every type (#153)."

- [ ] **Step 2: Run them**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/ListTurnSweepTests -only-testing:PokerChipCaseUITests/ListPayoutSweepTests`
Expected: PASS, or findings that Step 3 fixes.

- [ ] **Step 3: Fix the findings.**
  - Only one kind of finding may get a `KnownAuditIssue` entry under #153: a Dynamic Type finding on a card picture (`cardGlyph`, `holeCards`). Card pictures are sized by the layout, and VoiceOver reads the card names. Add a one-line comment saying so.
  - Fix every other finding in the list code.
  - If a finding is still there after two fixes, stop and report it to the owner with its element screenshot.

- [ ] **Step 4: Run the full UI test command from AGENTS.md twice**

Expected: green both times.

- [ ] **Step 5: Run every command from AGENTS.md** (lint, `swift test`, docs, app build).

Expected: green.

- [ ] **Step 6: Check by hand on the `iPhone 18 Pro Max` simulator.**
  - Start `-debugTable -debugStop showdown` with Seats set to List.
  - Pick one winner. Switch Seats to Table and back, and switch the theme. The pick survives every switch (Review Focus 4).
  - Pay out.
  - In the next hand, remove a bot from the Table menu while it has a bet. Its row says "Folded", and SB and BB stay where they were (Review Focus 3).

- [ ] **Step 7: Commit** any fix from Steps 3–6:

```bash
git add App/UITests/SweepTests.swift App/UITests/KnownAuditIssues.swift App/Sources
git commit -m "test(app): list sweeps audit every type (#153)"
```

- [ ] **Step 8: Check on the two real iPhones** (the only device step in PR 2). Install the debug build on both from Xcode. Then:
  - Phone A: set Larger Text to an accessibility size (AX3) and host a table. Phone B: keep the default size and join it.
  - Play two hands. On A, the list's D, SB, BB and "To act" match B's dealer disk, bets and turn ring.
  - Turn on VoiceOver on A. A row reads like "Dealer, Tester, 1,000, To act". Fold, Call and Raise can be reached by swiping.
  - Put the results in the PR body.

Then open PR 2 with "Closes #129" and "Closes #153". Attach the `list-turn`, `list-showdown`, `list-ax5`, `table-ax5` and `list-payout-neon-dark` screenshots.

## PR 3: `feat/theme-previews` (branch from `main` after PR 2 merges)

### Task 9: Theme tiles instead of the menu (#130)

**Files:**

- Create: `App/Sources/ThemeTiles.swift`
- Modify: `App/Sources/SettingsView.swift:18-27` (the first section)
- Modify: `App/UITests/ThemeSweep.swift:37-50` (`pick`)

**Interfaces:**

- Produces: `struct ThemeTiles: View`, built as `ThemeTiles(selection: Binding<ThemeName>)`. Each tile is a `Button` labeled with `ThemeName.label`, identifier `themeTile`, with the `.isSelected` trait when picked. The drawing uses `name.palette(for: colorScheme)` from the environment.

- [ ] **Step 1: Change the test helper.** `pick(theme:brightness:on:)` taps the tile instead of the menu:

```swift
let tile = buttons[theme]
XCTAssertTrue(tile.waitForExistence(timeout: 10), "Settings sheet not shown on \(screen)")
tile.tap()
let segment = segmentedControls.buttons[brightness]
segment.tap()
waitFor(tile, "isSelected == %@", true, "Theme \(theme) not selected")
waitFor(segment, "isSelected == %@", true, "Brightness \(brightness) not selected")
```

Delete the "Theme, " picker comment and query.

- [ ] **Step 2: Run the start sweep and check it fails**

Run: the Task 1 command with `-only-testing:PokerChipCaseUITests/StartScreenTests/testStartScreenSweep`
Expected: FAIL with "Settings sheet not shown on start". No tile is labeled "Felt" yet.

- [ ] **Step 3: Implement** `ThemeTiles` as the Decisions for #130 describe:
  - `LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth), spacing: 12)], spacing: 12)`.
  - The drawing is `ZStack { RoomBackground(); TableSurface().padding(6); CardFaceView(card: Card("As")!, width: tileWidth * 0.22) }`, then `.environment(\.theme, palette)`, a frame `tileWidth` high, `.clipShape(.rect(cornerRadius: 10))` and `.accessibilityHidden(true)`.
  - The name sits under it in `.caption`.
  - Use `.buttonStyle(.plain)`.
  - In `SettingsView`, the first section becomes `Section { ThemeTiles(selection: $themeName); Picker("Brightness", …) } header: { Text("Theme").foregroundStyle(theme.muted) }`. Keep the `.id(theme.formTint)` on the `Form`: the card face and back pattern pickers are still menus.

- [ ] **Step 3a: Check the sheet's color scheme.** `TableSurface` reads `colorScheme` for its shadow, so the tiles must use the sheet's scheme, not the window's. With Brightness set to Dark, the tiles show the dark palettes even while the system is light.

- [ ] **Step 4: Run all UI tests**

Run: the UI test command from AGENTS.md.
Expected: green, with no new audit entry. The `settings-*` screenshots show the tiles: four in a row, with the picked one ringed.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/ThemeTiles.swift App/Sources/SettingsView.swift App/UITests/ThemeSweep.swift
git commit -m "feat(app): theme tiles instead of the theme menu (#130)"
```

- [ ] **Step 6: Check on one real iPhone** (VoiceOver). A tile reads "Felt, selected, button", and the other tiles read without "selected". At AX3 the grid wraps to fewer columns and no name is cut. Put the results in the PR body.

Then run every command from AGENTS.md. Open PR 3 with "Closes #130" and the `settings-felt-light` and `settings-neon-dark` screenshots.
