import XCTest

final class TransactionEditorUITests: XCTestCase {
  @MainActor
  func testAnnotatingASplitParentPreservesItsStoredAmount() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "transaction-note"
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
    app.launch()
    let amount = app.textFields["transaction-amount-field"]
    XCTAssertTrue(amount.waitForExistence(timeout: 10))
    XCTAssertEqual(amount.value as? String, "12.3456")
    XCTAssertFalse(amount.isEnabled)
    XCTAssertFalse(app.buttons["Income"].isEnabled)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Preserved split parent amount"
    shot.lifetime = .keepAlways
    add(shot)
    let note = app.descendants(matching: .any).matching(identifier: "transaction-notes-field").firstMatch
    if !note.isHittable { app.swipeUp() }
    note.tap()
    note.typeText("Reviewed")
    saveNote(in: app)
    XCTAssertTrue(app.staticTexts["Reviewed"].waitForExistence(timeout: 6))
  }

  @MainActor
  func testBuddhistCalendarNoteEditSendsNoDate() throws {
    try checkBuddhistCalendarNoteEdit(size: "UICTContentSizeCategoryAccessibilityM")
  }

  @MainActor
  func testCalendarAndFieldsFitAtLargestTextSize() throws {
    try checkBuddhistCalendarNoteEdit(size: "UICTContentSizeCategoryAccessibilityXXXL")
  }

  @MainActor
  private func checkBuddhistCalendarNoteEdit(size: String) throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "transaction-calendar"
    app.launchArguments = ["-AppleLocale", "en_US@calendar=buddhist",
      "-UIPreferredContentSizeCategoryName", size]
    app.launch()
    let note = app.descendants(matching: .any).matching(identifier: "transaction-notes-field").firstMatch
    XCTAssertTrue(note.waitForExistence(timeout: 10))
    let day = app.descendants(matching: .any)
      .matching(NSPredicate(format: "value CONTAINS '2567' OR label CONTAINS '2567'")).firstMatch
    XCTAssertTrue(day.exists)
    XCTAssertTrue(app.buttons["Cancel"].isHittable)
    try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = size.hasSuffix("XXXL") ? "Calendar at the largest text size" : "Existing transaction in the Buddhist calendar"
    shot.lifetime = .keepAlways
    add(shot)
    let controls = [app.staticTexts["Name"], app.textFields["transaction-name-field"],
      app.staticTexts["Amount"], app.textFields["transaction-amount-field"], app.staticTexts["Date"], day]
    for control in controls {
      XCTAssertTrue(control.exists)
      XCTAssertGreaterThan(control.frame.width, 0)
      XCTAssertGreaterThanOrEqual(control.frame.minX, app.frame.minX + 8)
      XCTAssertLessThanOrEqual(control.frame.maxX, app.frame.maxX - 8)
    }
    for _ in 0..<3 where !note.isHittable { app.swipeUp() }
    XCTAssertTrue(note.isHittable)
    note.tap()
    note.typeText("Reviewed")
    saveNote(in: app)
    // The fixture accepts a PATCH containing the note alone.
    XCTAssertTrue(app.staticTexts["Reviewed"].waitForExistence(timeout: 6))
  }

  @MainActor
  private func saveNote(in app: XCUIApplication) {
    // On iPhone Duo the title and Save can scroll out of view above the keyboard.
    let save = app.buttons["Save"]
    for _ in 0..<3 where !save.isHittable { app.swipeDown() }
    XCTAssertTrue(save.isHittable)
    save.tap()
  }

  @MainActor
  private func submit(_ title: String) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "transaction-currency"
    app.launch()
    XCTAssertTrue(app.staticTexts["USD"].waitForExistence(timeout: 10))
    app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Everyday Checking")).firstMatch.tap()
    app.buttons["Euro account"].tap()
    XCTAssertTrue(app.staticTexts["EUR"].waitForExistence(timeout: 5))
    let name = app.textFields["transaction-name-field"]
    name.tap()
    name.typeText(title)
    let amount = app.textFields["transaction-amount-field"]
    amount.tap()
    amount.typeText("12.35")
    let before = XCTAttachment(screenshot: app.screenshot())
    before.name = "Before submitting in EUR"
    before.lifetime = .keepAlways
    add(before)
    app.buttons["Save"].tap()
    return app
  }

  @MainActor
  func testCloseStartsAReadInsteadOfRetrying() {
    let app = submit("Cancelled reply")
    let check = app.buttons["Close and check Activity"]
    XCTAssertTrue(check.waitForExistence(timeout: 6))
    check.tap()
    XCTAssertTrue(app.staticTexts["Checking Activity"].waitForExistence(timeout: 6))
    XCTAssertFalse(app.buttons["Retry"].exists)
  }

  @MainActor
  func testRetryUsesTheSameReferenceAfterALostReply() throws {
    let app = submit("Interrupted")
    let retry = app.buttons["Retry"]
    XCTAssertTrue(retry.waitForExistence(timeout: 6))
    XCTAssertTrue(app.buttons["Close and check Activity"].exists)
    XCTAssertFalse(app.buttons["Save"].exists)
    try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Unconfirmed transaction before manual retry"
    shot.lifetime = .keepAlways
    add(shot)
    retry.tap()
    XCTAssertTrue(app.navigationBars["Transaction saved"].waitForExistence(timeout: 6))
    XCTAssertFalse(retry.exists)
  }

  @MainActor
  func testChangingAccountUsesItsCurrencyAndShowsAConfirmedMismatchOnce() throws {
    let app = submit("Cafe")
    XCTAssertTrue(app.staticTexts["You entered EUR. Sure saved this transaction in USD."].waitForExistence(timeout: 6))
    XCTAssertTrue(app.buttons["Done"].exists)
    XCTAssertFalse(app.buttons["Save"].exists)
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Cafe' AND label CONTAINS '12.35'")).firstMatch.exists)
    try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Confirmed currency differs from the selected account"
    shot.lifetime = .keepAlways
    add(shot)
  }
}
