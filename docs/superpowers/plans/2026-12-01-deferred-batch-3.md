# Deferred Issues Batch 3 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the open issues #163, #164, #154, #146 and #171 in two PRs, grouped by topic.

**Architecture:** There are two PRs. They touch disjoint files and can run in parallel:

- PR 1 (`fix(net)`, branch `fix/channel-close-gaps`) holds Tasks 1–2: #163 and #164, both in `MessageChannel`'s graceful close.
- PR 2 (`fix(app)`, branch `fix/name-field`) holds Tasks 3–5: #154 and #146 (the start screen's name field), and #171 (the start sweep's elementless Dynamic Type finding).

**Tech Stack:** Swift 6, Swift Testing, Network.framework, SwiftUI, XCUITest (`performAccessibilityAudit`), xcodegen, Xcode 27.

**Spec:** the GitHub issues listed below and the decisions in this plan.

## Issues in scope

- Net: #163 (closing a channel while its Bonjour service resolves leaves the TLS connection open), #164 (a handover to a slow phone can miss the 5 s close deadline).
- Start screen: #154 (fast typing can save a name longer than 32 characters), #146 (name field text clipped), #171 (start sweep can fail on an elementless Dynamic Type finding in parallel runs).

## Out of scope

- #129, #153: the table at large text sizes. Both need the list-view brainstorm and mockup from #129 first; #153's "decide per area" depends on its outcome.
- #130 (theme picker previews), #105 (iPad): need a brainstorm and mockup.
- #19: needs an Android client and device; `help wanted`.
- #149: its fix shipped in PR #170. The only entry left is `nextLevel` (contrast), which fails whatever the ink and ground; the audit rule behind it is unknown. It needs a probe, not a plan. Leave the issue open.

## Decisions

- #163: a closing flag on the channel, checked in `connectResolved` next to `isCancelled`. The resolver is cancelled there, so the stream ends.
- #164: the close deadline grows with the bytes still queued: `timeout + perMiB × queuedBytes / 1 MiB`, default `perMiB` 4 s (the issue's "1 s per 256 KiB"). A 1 MiB handover then gets 9 s. Stall tests pass `perMiB: .zero`, so they keep their short deadline.
- #154: cut the name in a custom `Binding` setter, so the stored value never exceeds 32 characters, and in the `name` getter, so a stale long value can never reach a table or hello.
- #146: the name field wraps (`axis: .vertical`, `lineLimit(1...3)`). A vertical field inserts a newline on Return and fires no `onSubmit`, so the same setter drops newlines and ends editing.
- #171: an elementless `dynamicType` entry for `start` under #147. The ignore path logs the finding's `compactDescription` into the test activity, so the next occurrence leaves evidence in the xcresult.
- Every PR closes its issues with "Closes #N" in the PR body.

## Global Constraints

- Swift 6 language mode; no concurrency warnings silenced.
- Code, comments, docs and commits in English; Conventional Commits; every commit message ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- No wire format change, so `Protocol.md` stays as it is.
- Before each PR: `pre-commit run --all-files`, `swift test`, the docs build and the app build from AGENTS.md. PR 2 also runs the UI test command from AGENTS.md, green.
- `App/project.yml` is the source of project settings; never edit the generated project.
- Carry `ponytail:` comments along in edited code (for example the `@unchecked Sendable` note in `MessageChannel`).

## Review Focus

1. Closing a `.service` channel after the TLS connection has started (resolve already done) must still close gracefully: the flag must not skip the final send. Covered by the existing `closeDeliversWhatWasQueuedBefore` (loopback) and `clientConnectsViaDiscoveredEndpoint`; both must stay green.
2. `queuedBytes` must not drift: every `send` adds its bytes and its completion subtracts them, also on error. A send that fails must not leave bytes counted. Task 2's completion runs for every outcome.
3. Pasting a 40-character name, or a name with a line break, must store at most 32 characters and no newline. Task 4's test types a name with `\n`.
4. Editing the middle of a 32-character name (insert one character) must not jump the caret or keep 33 characters. Checked by hand in the simulator in Task 3, step 5; no UI test.
5. The 32-character name must not be clipped at the default text size; at Accessibility sizes the field may wrap to 3 lines. Task 4's audit test covers the default size.

---

### Task 1: Closing while resolving ends the channel (#163)

**Files:**

- Modify: `Sources/PokerNet/MessageChannel.swift:28-31, 74-83, 114-121`
- Test: `Tests/PokerNetTests/DiscoveryTests.swift`

**Interfaces:**

- Produces: `private var isClosing = false` on `MessageChannel`, set on `queue` by `finish(with:timeout:)`.

- [ ] **Step 1: Write the failing test** in `DiscoveryTests`:

```swift
/// A close queued while the service still resolves must not open the TLS connection afterwards (#163).
@Test func closeWhileResolvingEndsTheChannel() async throws {
    let (host, name) = try await advertisedHost()
    let channel = MessageChannel(to: .service(name: name, type: Wire.serviceType, domain: "local.", interface: nil),
                                 code: code4711)
    let rec = EventRecorder(channel.events)
    channel.start()
    channel.close(timeout: .milliseconds(500))
    _ = try await rec.waitForEnd(timeout: discoveryTimeout)
    #expect(await !rec.all.contains(.ready))
    await host.stop()
}
```

- [ ] **Step 2: Run it and check it fails**

Run: `swift test --filter DiscoveryTests/closeWhileResolvingEndsTheChannel`
Expected: FAIL with `TimeoutError` (today the TLS connection replaces the resolver and the stream never ends).

- [ ] **Step 3: Implement.** `finish(with:timeout:)` sets `isClosing = true` inside its `queue.async` block. `connectResolved(using:)` starts with `guard !isCancelled, !isClosing else { return connection.cancel() }`. The cancel ends the stream through `.cancelled`. Update the doc comment on `finish` to name #163.

- [ ] **Step 4: Run the PokerNet tests**

Run: `swift test --filter PokerNetTests`
Expected: all pass, including `closeWhileResolvingEndsTheChannel`, `clientConnectsViaDiscoveredEndpoint` and `wrongCodeViaBonjourFailsWithoutRetry`.

- [ ] **Step 5: Commit**

```bash
git add Sources/PokerNet/MessageChannel.swift Tests/PokerNetTests/DiscoveryTests.swift
git commit -m "fix(net): no TLS connection after a close during resolve (#163)"
```

### Task 2: The close deadline grows with the queued bytes (#164)

**Files:**

- Modify: `Sources/PokerNet/MessageChannel.swift:19-20, 57-83`
- Test: `Tests/PokerNetTests/ChannelTests.swift`

**Interfaces:**

- Consumes: `finish(with:timeout:)` from Task 1.
- Produces:
  - `static let closeTimeoutPerMiB: Duration = .seconds(4)`
  - `static func closeDeadline(timeout: Duration, perMiB: Duration, queuedBytes: Int) -> Duration`
  - `func sendAndClose(_ data: Data, timeout: Duration = closeTimeout, perMiB: Duration = closeTimeoutPerMiB)`
  - `func close(timeout: Duration = closeTimeout, perMiB: Duration = closeTimeoutPerMiB)`
  - `private var queuedBytes = 0`, touched only on `queue`.

- [ ] **Step 1: Write the failing test** in `ChannelTests`:

```swift
@Test func closeDeadlineGrowsWithQueuedBytes() {
    #expect(MessageChannel.closeDeadline(timeout: .seconds(5), perMiB: .seconds(4), queuedBytes: 0) == .seconds(5))
    #expect(MessageChannel.closeDeadline(timeout: .seconds(5), perMiB: .seconds(4), queuedBytes: 1_048_576) == .seconds(9))
    #expect(MessageChannel.closeDeadline(timeout: .seconds(5), perMiB: .seconds(4), queuedBytes: 262_144) == .seconds(6))
    #expect(MessageChannel.closeDeadline(timeout: .milliseconds(500), perMiB: .zero, queuedBytes: 64 << 20) == .milliseconds(500))
}
```

- [ ] **Step 2: Run it and check it fails**

Run: `swift test --filter ChannelTests/closeDeadlineGrowsWithQueuedBytes`
Expected: FAIL to compile, `closeDeadline` is not defined.

- [ ] **Step 3: Implement.**
  - `closeDeadline` returns `timeout + perMiB * (Double(queuedBytes) / 1_048_576)`.
  - `send(_:)` adds `data.count + 1` to `queuedBytes` on `queue`. Its completion becomes `.contentProcessed { [self] _ in queuedBytes -= count }`, which runs on `queue` for every outcome.
  - `finish` computes the deadline from `queuedBytes` plus the final content's size. It replaces the fixed `timeout` in `asyncAfter` with that deadline.
  - Update the stall tests `closeEndsAgainstAPeerThatStopsReading` and `closeEndsWhileTheHandshakeStalls` to call `close(timeout: .milliseconds(500), perMiB: .zero)`.
  - Update the doc comments of `close` and `sendAndClose`: "after `timeout` plus `perMiB` per MiB still queued at the latest (#164)".

- [ ] **Step 4: Run the package tests**

Run: `swift test`
Expected: all pass, including `HostHandoverTests`.

- [ ] **Step 5: Commit**

```bash
git add Sources/PokerNet/MessageChannel.swift Tests/PokerNetTests/ChannelTests.swift
git commit -m "fix(net): close deadline grows with the bytes still queued (#164)"
```

Then open PR 1 with "Closes #163" and "Closes #164", linking this plan.

### Task 3: The stored name never exceeds 32 characters (#154)

**Files:**

- Modify: `App/Sources/StartView.swift:23, 35-39`
- Test: `App/UITests/NameFieldTests.swift:9-19`

**Interfaces:**

- Produces:
  - `private static func editedName(_ input: String) -> String` in `StartView`: the input without newline characters, cut to `TableHost.maxNameLength` characters.
  - `private var nameBinding: Binding<String>`, whose setter stores `Self.editedName($0)`.

- [ ] **Step 1: Change the test** `testNameFieldStopsAt32Characters` to type all 40 characters in one `typeText` call. Delete the per-key loop and its #154 comment. Then:

```swift
app.waitFor(field, "value == %@", "abcdefghijklmnopqrstuvwxyz123456", "name field kept more than 32 characters")
app.buttons["Create table"].tap()
XCTAssertEqual(app.textFields["Table name"].value as? String, "abcdefghijklmnopqrstuvwxyz123456's table")
```

- [ ] **Step 2: Run it and check it fails** (it may pass on a lucky run; run it 3 times)

Run: `xcodebuild test -project App/PokerChipCase.xcodeproj -scheme PokerChipCase -destination 'platform=iOS Simulator,name=SE3 test' -derivedDataPath .build/uitests -only-testing:PokerChipCaseUITests/NameFieldTests/testNameFieldStopsAt32Characters -test-iterations 3 -quiet`
Expected: at least one FAIL with "name field kept more than 32 characters" or a table name ending in "CD's table".

- [ ] **Step 3: Implement.**
  - The `TextField` uses `nameBinding`. Delete its `onChange`.
  - `name` becomes `Self.editedName(playerName).trimmingCharacters(in: .whitespacesAndNewlines)`.
  - Keep the `onAppear` cut of the stored value.

- [ ] **Step 4: Run the name field tests**

Run: the Step 2 command with `-only-testing:PokerChipCaseUITests/NameFieldTests -test-iterations 3`
Expected: all pass, 3 iterations.

If the field value check alone fails (it shows 33–34 characters while the table name is right), stop. Report it to the owner with the screenshot: the field then needs a `UITextField` delegate, which is out of this plan's size.

- [ ] **Step 5: Check by hand in the simulator** (Review Focus 4): with a 32-character name, put the caret in the middle and type one character. Expected: still 32 characters, and the caret does not jump to the end.

- [ ] **Step 6: Commit**

```bash
git add App/Sources/StartView.swift App/UITests/NameFieldTests.swift
git commit -m "fix(app): cut the name in the field's binding and where it is read (#154)"
```

### Task 4: The name field wraps instead of clipping (#146)

**Files:**

- Modify: `App/Sources/StartView.swift:35-39`
- Modify: `App/UITests/KnownAuditIssues.swift:18` (delete the `textClipped`/`playerName` entry)
- Test: `App/UITests/NameFieldTests.swift`

**Interfaces:**

- Consumes: `editedName(_:)` and `nameBinding` from Task 3.
- Produces: `@FocusState private var nameFocused: Bool` in `StartView`.

- [ ] **Step 1: Write the failing tests** in `NameFieldTests`:

```swift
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
```

Delete the `playerName` entry from `KnownAuditIssues.all`.

- [ ] **Step 2: Run them and check `testLongNameIsNotClipped` fails**

Run: the Task 3 command with `-only-testing:PokerChipCaseUITests/NameFieldTests`
Expected: `testLongNameIsNotClipped` FAILS with a "Text clipped" finding on `playerName`. `testReturnEndsEditingWithoutANewline` passes today; it guards Step 3.

- [ ] **Step 3: Implement.**
  - The field becomes `TextField("Name", text: nameBinding, axis: .vertical).lineLimit(1...3).focused($nameFocused)`.
  - The `nameBinding` setter sets `nameFocused = false` when the input contains a newline character. `editedName` already drops it.
  - If the vertical field reports as a `textView` to XCUITest, the tests' `app.textFields["playerName"]` queries need to change. In that case, use `app.descendants(matching: .any)["playerName"]` in `NameFieldTests` and `StartScreenTests`.

- [ ] **Step 4: Run the full UI test command from AGENTS.md**

Expected: green, with no `playerName` finding in the start sweep. Check the `start-long-name` screenshot: the name is fully visible.

- [ ] **Step 5: Commit**

```bash
git add App/Sources/StartView.swift App/UITests/NameFieldTests.swift App/UITests/KnownAuditIssues.swift
git commit -m "fix(app): name field wraps and ends editing on Return (#146)"
```

### Task 5: The start sweep tolerates an elementless Dynamic Type finding (#171)

**Files:**

- Modify: `App/UITests/KnownAuditIssues.swift:19-25, 32-36`

**Interfaces:**

- Consumes: `KnownAuditIssue(type:identifier:screen:issue:)`, `KnownAuditIssues.ignores(_:on:)`.

- [ ] **Step 1: Add the entry** after the #147 entries: `KnownAuditIssue(type: .dynamicType, identifier: nil, screen: "start", issue: 147)`. Add a one-line comment: "An elementless finding from a #147 element that appears or vanishes under load (#171)."

- [ ] **Step 2: Log ignored elementless findings.** In `ignores`, when `elementless()` matches, call `XCTContext.runActivity(named: "Ignored elementless \(screen) finding: \(issue.compactDescription)") { _ in }`, so the xcresult shows it. Keep `ignores` returning the same Bool as before for every other path.

- [ ] **Step 3: Run the full UI test command from AGENTS.md twice**

Expected: green both times. Search the activity logs for "Ignored elementless start finding". If it appears, add its description to the PR body as evidence for #171.

- [ ] **Step 4: Commit**

```bash
git add App/UITests/KnownAuditIssues.swift
git commit -m "test(app): ignore the start screen's elementless Dynamic Type finding (#171)"
```

Then open PR 2 with "Closes #154", "Closes #146" and "Closes #171", linking this plan, with the `start-long-name` screenshot.
