import XCTest

@MainActor
final class ReceiptUITests: XCTestCase {
  private func launch(_ scenario: String = "receipts") -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = scenario
    app.launch()
    return app
  }

  private func chooseLaunchDestination(_ destination: String) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment = ["SURE_SCENARIO": "receipts-launch", "RESET_LAUNCH_DESTINATION": "1"]
    app.launch()
    let home = app.tabBars.buttons["Home"]
    XCTAssertTrue(home.waitForExistence(timeout: 8))
    XCTAssertTrue(home.isSelected)
    app.tabBars.buttons["More"].tap()
    let settings = app.buttons["Settings"]
    if !settings.isHittable { app.scrollViews.firstMatch.swipeUp() }
    settings.tap()
    let setting = app.buttons["Open on launch"].firstMatch
    XCTAssertTrue(setting.waitForExistence(timeout: 5))
    XCTAssertEqual(setting.value as? String, "Home")
    setting.tap()
    let option = app.buttons[destination].firstMatch
    XCTAssertTrue(option.waitForExistence(timeout: 5))
    option.tap()
    XCTAssertEqual(setting.value as? String, destination)
    XCTAssertTrue(app.navigationBars["Settings"].exists)
    app.terminate()
    app.launchEnvironment["RESET_LAUNCH_DESTINATION"] = nil
    app.launch()
    return app
  }

  func testLaunchTabIsSelectedOnlyOnFreshLaunch() {
    let app = chooseLaunchDestination("Plan")
    let plan = app.tabBars.buttons["Plan"]
    XCTAssertTrue(plan.wait(for: \.isSelected, toEqual: true, timeout: 8))
    let activity = app.tabBars.buttons["Activity"]
    activity.tap()
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(activity.wait(for: \.isSelected, toEqual: true, timeout: 5))
    XCTAssertFalse(app.buttons["Capture sample receipt"].exists)
  }

  func testLaunchSettingSurvivesRelaunchAndDoesNotInterruptActivity() throws {
    let app = chooseLaunchDestination("Camera")
    let home = app.tabBars.buttons["Home"]
    let shutter = app.buttons["Capture sample receipt"]
    XCTAssertTrue(shutter.waitForExistence(timeout: 8))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    shutter.tap()
    let another = app.buttons["Scan another"]
    XCTAssertTrue(another.waitForExistence(timeout: 5))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    another.tap()
    XCTAssertTrue(shutter.waitForExistence(timeout: 5))
    shutter.tap()
    XCTAssertTrue(another.waitForExistence(timeout: 5))
    app.buttons["Done"].tap()
    XCTAssertTrue(home.waitForExistence(timeout: 5))
    XCTAssertTrue(home.isSelected)
    app.tabBars.buttons["More"].tap()
    app.buttons["Receipts, Scans, photos and PDFs"].tap()
    let rows = app.buttons.matching(identifier: "receipt-row")
    XCTAssertTrue(rows.element(boundBy: 2).waitForExistence(timeout: 5))
    XCTAssertEqual(rows.count, 3)
    app.tabBars.buttons["Activity"].tap()
    XCUIDevice.shared.press(.home)
    app.activate()
    XCTAssertTrue(app.tabBars.buttons["Activity"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.tabBars.buttons["Activity"].isSelected)
    XCTAssertFalse(shutter.exists)
  }

  func testShortcutOpensScannerAndCancelReturnsHome() {
    let app = launch("receipts-shortcut")
    XCTAssertTrue(app.buttons["Capture sample receipt"].waitForExistence(timeout: 8))
    app.buttons["Cancel"].tap()
    let home = app.tabBars.buttons["Home"]
    XCTAssertTrue(home.waitForExistence(timeout: 5))
    XCTAssertTrue(home.isSelected)
  }

  func testUnavailableCameraOffersImportsAndReturnsToInbox() {
    let app = launch("receipts-unavailable")
    app.buttons["Receipts, Scans, photos and PDFs"].tap()
    app.buttons["Scan receipt"].tap()
    XCTAssertTrue(app.staticTexts["Camera unavailable"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Choose from Photos"].exists)
    XCTAssertTrue(app.buttons["Choose from Files"].exists)
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.staticTexts["Inbox"].waitForExistence(timeout: 5))
  }

  func testActivityAddPreservesEditorAndImportChoices() {
    let app = launch()
    app.tabBars.buttons["Activity"].tap()
    let add = app.buttons["Add"].firstMatch
    XCTAssertTrue(add.waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Receipts"].exists)
    add.tap()
    XCTAssertTrue(app.buttons["Scan receipt"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Import receipt"].exists)
    app.buttons["New transaction"].tap()
    XCTAssertTrue(app.navigationBars["New transaction"].waitForExistence(timeout: 5))
    app.buttons["Cancel"].tap()
    add.tap()
    app.buttons["Import receipt"].tap()
    XCTAssertTrue(app.buttons["Choose from Photos"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Choose from Files"].exists)
  }

  func testCaptureWithoutServerDoesNotOfferATransactionWrite() {
    let app = launch("receipts-local")
    app.tabBars.buttons["Activity"].tap()
    app.buttons["Add"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Scan receipt"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Import receipt"].exists)
    XCTAssertFalse(app.buttons["New transaction"].exists)
  }

  func testPrivateReceiptCanBeFiledWithoutRevealingTheOriginal() {
    let app = launch("receipts-private")
    app.buttons["Receipts, Scans, photos and PDFs"].tap()
    let row = app.buttons["receipt-row"]
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.tap()
    XCTAssertTrue(app.staticTexts["Turn off Hide amounts to see the receipt."].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "View original")).firstMatch.exists)
    app.buttons["File without linking"].tap()
    XCTAssertTrue(app.staticTexts["Scan a receipt or import a photo or PDF."].waitForExistence(timeout: 5))
    app.buttons["Filed receipts, Linked and saved for later"].tap()
    XCTAssertTrue(row.waitForExistence(timeout: 5))
  }

  func testReviewRequiresConfirmationAndLinksFromTransaction() throws {
    let app = launch()
    let receipts = app.buttons["Receipts, Scans, photos and PDFs"]
    XCTAssertTrue(receipts.waitForExistence(timeout: 8))
    receipts.tap()
    XCTAssertTrue(app.staticTexts["Inbox"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Scan receipt"].exists)
    XCTAssertTrue(app.buttons["Import receipt"].exists)
    let sample = app.buttons["receipt-row"]
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Suggested match"))
      .firstMatch.waitForExistence(timeout: 5))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    sample.tap()
    let suggestion = app.buttons["Blue Bottle Coffee, Sure Checking · Feb 15, -$6.50"]
    XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
    suggestion.tap()
    app.buttons["Cancel"].tap()
    XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
    suggestion.tap()
    app.buttons["Link receipt"].tap()
    XCTAssertTrue(app.staticTexts["Scan a receipt or import a photo or PDF."].waitForExistence(timeout: 5))
    app.tabBars.buttons["Activity"].tap()
    app.buttons["Blue Bottle Coffee, Food & Drink, -$6.50"].tap()
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()
    XCTAssertTrue(app.buttons["Return to inbox"].waitForExistence(timeout: 5))
    app.buttons["Return to inbox"].tap()
    app.tabBars.buttons["More"].tap()
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()
    app.buttons["Delete receipt"].tap()
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.buttons["Delete receipt"].waitForExistence(timeout: 5))
    app.buttons["Delete receipt"].tap()
    app.buttons["Delete"].tap()
    XCTAssertTrue(app.staticTexts["Scan a receipt or import a photo or PDF."].waitForExistence(timeout: 5))
  }
}
