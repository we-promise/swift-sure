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
    app.buttons["Save"].tap()
    XCTAssertTrue(app.staticTexts["Reviewed"].waitForExistence(timeout: 6))
  }

  @MainActor
  func testChangingAccountUsesItsCurrencyAndShowsAConfirmedMismatchOnce() throws {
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
    name.typeText("Cafe")
    let amount = app.textFields["transaction-amount-field"]
    amount.tap()
    amount.typeText("12.35")
    let before = XCTAttachment(screenshot: app.screenshot())
    before.name = "Before submitting in EUR"
    before.lifetime = .keepAlways
    add(before)
    app.buttons["Save"].tap()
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
